import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('check_guides', ROOT / 'scripts/check_guides.py')
checker = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(checker)


class GuideChecks(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.git('init', '-q')
        self.git('config', 'user.name', 'Guide test')
        self.git('config', 'user.email', 'guide-test@example.invalid')
        self.write('README.md', '[Start](WATERBE_GUIDE.md)')
        self.write('AGENTS.md', '[Start](WATERBE_GUIDE.md)')
        self.write('WATERBE_GUIDE.md', '[Rules](docs/guides/rules.md#업무-기준)')
        self.write('docs/guides/rules.md', '# 업무 기준\n')
        self.write('config/api_catalog.json', json.dumps({'operations': [
            {'id': 'test.read', 'guide': 'docs/guides/rules.md'}]}))
        self.git('add', 'README.md', 'AGENTS.md', 'WATERBE_GUIDE.md', 'docs', 'config')
        self.git('commit', '-qm', 'Fixture')

    def git(self, *args):
        subprocess.run(['git', '-C', str(self.root), *args], capture_output=True, check=True)

    def write(self, path, content):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(content, encoding='utf-8')

    def audit(self, ref=None):
        return checker.audit(checker.Repository(self.root, ref))

    def test_clean_fixture(self):
        self.assertEqual(self.audit()['errors'], [])
        self.assertEqual(self.audit('HEAD')['errors'], [])

    def test_local_file_cannot_hide_missing_committed_dependency(self):
        self.write('WATERBE_GUIDE.md', '[Rules](docs/guides/rules.md)\n[New](docs/guides/new.md)')
        self.git('add', 'WATERBE_GUIDE.md')
        self.git('commit', '-qm', 'Incomplete change')
        self.write('docs/guides/new.md', '# New')
        self.assertEqual(self.audit()['errors'], [])
        self.assertIn('linked_file_not_tracked', [x['code'] for x in self.audit()['warnings']])
        self.assertIn('missing_target', [x['code'] for x in self.audit('HEAD')['errors']])

    def test_heading_change_and_orphan_detected(self):
        self.write('docs/guides/rules.md', '# 새 제목')
        self.write('docs/guides/orphan.md', '# Not linked')
        codes = [x['code'] for x in self.audit()['errors']]
        self.assertIn('missing_heading', codes)
        self.assertIn('unreachable_guide', codes)

    def test_ignored_original_is_distinct_from_shareable_untracked_file(self):
        self.write('.gitignore', '/originals/\n')
        self.write('originals/label.jpg', 'fixture')
        self.write('WATERBE_GUIDE.md', '[Rules](docs/guides/rules.md)\n![Label](originals/label.jpg)')
        self.assertEqual(self.audit()['warnings'], [
            {'code': 'linked_file_ignored', 'source': 'originals/label.jpg'}])

    def test_catalog_guide_must_be_reachable_from_main(self):
        self.write('WATERBE_GUIDE.md', '# No routes')
        self.assertIn('operation_guide_not_reachable', [x['code'] for x in self.audit()['errors']])

    def test_fenced_examples_are_not_real_links_or_headings(self):
        text = '```markdown\n# Fake\n[bad](missing.md)\n```\n# Real'
        self.assertEqual(list(checker.links(text)), [])
        self.assertEqual(checker.headings(text), {'real'})

    def test_unicode_duplicate_headings_and_explicit_ids(self):
        text = '# 업무 기준\n# 업무 기준\n# 업무 기준-1\n<a id="custom"></a>'
        self.assertEqual(checker.headings(text), {'업무-기준', '업무-기준-1', '업무-기준-1-1', 'custom'})

    def test_reference_links_and_parentheses(self):
        text = '[A][rules]\n[rules]: <docs/a b.md>\n[B](docs/a(b).md#제목)'
        self.assertEqual({x[1] for x in checker.links(text)}, {'docs/a b.md', 'docs/a(b).md#제목'})

    def test_no_read_outside_repo_or_external_url(self):
        self.assertIsNone(checker.target('README.md', 'https://example.invalid/file'))
        with self.assertRaises(ValueError):
            checker.target('README.md', '../private.md')
        with self.assertRaises(ValueError):
            checker.target('README.md', '/private.md')
        self.assertEqual(checker.target('docs/guides/rules.md', '../../README.md'), ('README.md', ''))

    def test_invalid_ref_is_a_failure(self):
        with self.assertRaises(RuntimeError):
            checker.Repository(self.root, 'not-a-real-commit')


if __name__ == '__main__':
    unittest.main()
