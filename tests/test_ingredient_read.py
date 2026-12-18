import base64
import hashlib
import json
import unittest
from types import SimpleNamespace
from unittest.mock import patch

from scripts.cloud import ingredient_read as reader


def require(condition):
    if not condition:
        raise ValueError("guard")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def canon(obj):
    return json.dumps(obj, sort_keys=True).encode()


class TestIngredientScan(unittest.TestCase):
    def setUp(self):
        self.calls = []
        self.fail = {4}
        self.error = 'text_unknown_data_e95'
        self.mutate = lambda v: None

    def cli(self, wire):
        self.assertEqual(wire['command'], 'read_text')
        self.assertEqual(wire['store_id'], 'demo')
        number = wire['text_number']
        self.calls.append(number)
        if number in self.fail and self.error == 'text_next_number':
            return dict(status='failed', error_code=self.error, receipt_hash='f' * 64,
                        text_evidence=dict(text_number=number, text_type=wire['text_type'],
                                           response_number=59, payload_sha256='a' * 64))
        if number in self.fail:
            return dict(status='failed', error_code=self.error, receipt_hash='f' * 64)
        payload = bytes([number])
        v = dict(text_type=wire['text_type'], text_number=number, response_number=number, exists=True,
                 text='test', payload_base64=base64.b64encode(payload).decode(),
                 payload_sha256=sha(payload), bcc=number, bcc_valid=True)
        self.mutate(v)
        return dict(status='succeeded', result=v)

    def run_scan(self, kind='ingredient'):
        return reader.scan(kind, 'stamp', store='demo', cli=self.cli, require=require,
                           canon=canon, sha=sha, snapshot=SimpleNamespace(_xor_bcc=lambda b: b[0]))

    def test_unknown_does_not_mean_missing_or_stop_later_reads(self):
        result = self.run_scan()
        self.assertEqual(self.calls, list(range(1, 11)))
        self.assertEqual(result['entries'][3], dict(number=4, presence='unverified',
                         error_code=self.error, receipt_hash='f' * 64))
        self.assertEqual(result['entries'][9]['content'], 'test')
        self.assertEqual(result['snapshot_hash'], sha(canon(result['entries'])))

    def test_only_confirmed_absence_is_missing(self):
        self.fail.clear()
        self.mutate = lambda v: v.update(exists=False, error_code='0x99', response_number=None,
                                           payload_base64=base64.b64encode(b'R31:E99'), payload_sha256=sha(b'R31:E99'))
        self.assertEqual(self.run_scan()['entries'][3]['presence'], 'missing')
        self.mutate = lambda v: v.update(exists=False, error_code='0x95')
        with self.assertRaises(ValueError):
            self.run_scan()

    def test_no_bypass(self):
        self.error = 'text_next_number'
        self.fail = set(range(1, 11))
        ads = self.run_scan('advertising')['entries']
        self.assertTrue(all(e['response_number']==59 and e['presence']=='unverified' and 'content' not in e for e in ads))
        self.error = 'text_unknown_data_e95'
        self.fail = set(range(1, 11))
        with self.assertRaises(ValueError):
            self.run_scan()
        self.error = 'timeout'
        with self.assertRaises(ValueError):
            self.run_scan()
        self.fail.clear()
        for change in (dict(bcc_valid=False), dict(bcc=0), dict(payload_sha256='bad'),
                       dict(text_number=2), dict(response_number=11), dict(response_number=None), dict(text_type='advertising')):
            self.mutate = lambda v: v.update(change)
            with self.assertRaises(ValueError):
                self.run_scan()

    def test_offline_builder_rejects_drift_and_preserves_surrounding_code(self):
        sample = b'PI="demo"\ndef text_snapshot(kind,stamp): pass\ndef records(): pass\n'
        with self.assertRaises(ValueError):
            reader.build(sample)
        with patch.object(reader, 'BASE', sha(sample)):
            data = reader.build(sample)
        self.assertTrue(data.startswith(b'PI="demo"'))
        self.assertTrue(data.endswith(b'def records(): pass\n'))
        self.assertEqual(data.count(b'def text_snapshot('), 1)
