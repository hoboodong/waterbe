import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import check_waterbe as checker
import project_status as status


class CompatibilityTests(unittest.TestCase):
    def test_local_and_wrong_permissions(self):
        checker.check('waterbe', 'local')
        def read(path):
            text = (checker.ROOT / path).read_text(encoding='utf-8')
            if path.endswith('api_catalog.json'):
                obj = json.loads(text)
                next(x for x in obj['operations'] if x['id'] == 'scale.product.change')['effect'] = 'read'
                return json.dumps(obj)
            return text
        with self.assertRaisesRegex(ValueError, 'API effect'):
            checker.validate('waterbe', read)

    def test_extra_protocol_command_rejected(self):
        def read(path):
            if path == checker.CHECKER:
                return Path(checker.__file__).read_text(encoding='utf-8')
            return '{"commands":["read_plu_by_number"]}'
        for repo in ('cascl5200', 'seacode_new'):
            with self.assertRaisesRegex(ValueError, 'caspi-v1.json mismatch'):
                checker.validate(repo, read)

    def test_store_swap_rejected(self):
        def read(path):
            return ''.join(f"'{k}': CaspiStoreConfig(appStoreId: '{k}', caspiStoreId: '{v}'),"
                           for k, v in checker.STORES.items()).replace('wangsim2', 'mapo2')
        with self.assertRaisesRegex(ValueError, 'store mapping'):
            checker.check_app(read)

    def test_caspi_store_missing(self):
        with self.assertRaisesRegex(ValueError, 'enabled stores'):
            checker.check_cas(lambda _: '{"stores":[]}')

    def test_no_execution_of_peer_sources(self):
        rows = [{"id": v, "enabled": True, "hostname": v, "department": 1}
                for v in checker.STORES.values()]
        files = {"config/stores.json": json.dumps({"stores": rows}),
                 "scale-data/tools/caspi_bluetooth.py":
                     "raise RuntimeError()\nPROTOCOL_VERSION = 1\nALLOWED_COMMANDS = {'x'}"}
        self.assertEqual(checker.check_cas(files.get), {'x'})

    def test_peer_unreachable_stops_release(self):
        with patch.object(checker, 'fetch_main', side_effect=ValueError('fetch failed')):
            with self.assertRaisesRegex(ValueError, 'fetch failed'):
                checker.check('seacode_new', 'release')

    def test_checker_drift(self):
        with self.assertRaisesRegex(ValueError, 'checker differs'):
            checker.validate('cascl5200', lambda _: 'old')

    def test_missing_and_stale_observations(self):
        op = 'system.check'
        result = {'operation': op, 'source': 'supabase', 'status': 'available', 'data': []}
        with self.assertRaisesRegex(ValueError, 'incomplete'):
            status.summarize(op, result)
        result['data'] = [{'store_id': k, 'last_seen': None, 'stale': True, 'mode': 'offline',
                           'private': 'hidden'} for k in checker.STORES]
        summary = status.summarize(op, result)
        self.assertTrue(summary['stores']['mia']['stale'])
        self.assertNotIn('hidden', json.dumps(summary))

    def test_backup_partial_is_not_success(self):
        with self.assertRaisesRegex(ValueError, 'incomplete'):
            status.summarize('backup.status', {'operation': 'backup.status', 'source': 'supabase',
                              'status': 'available', 'data': {'streams': [], 'archives': []}})
