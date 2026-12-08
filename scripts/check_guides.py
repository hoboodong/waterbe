"""Read-only guide graph check. Standard library only; no network or business calls."""
import argparse
from collections import Counter, deque
from datetime import datetime, timezone
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
import unicodedata
from urllib.parse import unquote, urlsplit


ENTRY_POINTS = ('README.md', 'AGENTS.md', 'WATERBE_GUIDE.md')
MAX_TEXT_BYTES = 2 * 1024 * 1024


def git(root, *args):
    result = subprocess.run(
        ['git', '-C', str(root), *args], capture_output=True, timeout=60,
    )
    if result.returncode:
        # Never echo Git stderr, source text or credentials into the report.
        raise RuntimeError('git_read_failed')
    return result.stdout


def without_fences(text):
    lines, fence = [], None
    for line in text.splitlines():
        match = re.match(r'^\s{0,3}(`{3,}|~{3,})', line)
        if fence:
            if re.match(r'^\s{0,3}' + re.escape(fence[0]) + '{' + str(len(fence)) + r',}\s*$', line):
                fence = None
            lines.append('')
        elif match:
            fence = match.group(1)
            lines.append('')
        else:
            lines.append(line)
    return '\n'.join(lines)


def headings(text):
    anchors, used = set(), set()
    lines = without_fences(text).splitlines()
    for index, line in enumerate(lines):
        match = re.match(r'^\s{0,3}#{1,6}\s+(.+?)\s*#*\s*$', line)
        title = match.group(1) if match else None
        if index and re.match(r'^\s{0,3}(?:=+|-+)\s*$', line) and lines[index - 1].strip():
            title = lines[index - 1].strip()
        if title is None:
            continue
        title = re.sub(r'\[([^\]]+)\]\([^)]*\)', r'\1', title)
        title = re.sub(r'<[^>]+>', '', title).lower()
        slug = ''.join(c for c in title if c in ' -_' or unicodedata.category(c)[0] in 'LNM')
        slug = slug.replace(' ', '-')
        candidate, suffix = slug, 0
        while candidate in used:
            suffix += 1
            candidate = f'{slug}-{suffix}'
        used.add(candidate)
        anchors.add(candidate)
    anchors.update(re.findall(r'<(?:a|span)\b[^>]*\bid=["\']([^"\']+)', text, re.I))
    return anchors


def links(text):
    """Inline/reference Markdown links, with balanced destination parentheses."""
    clean = re.sub(r'(`+).*?\1', '', without_fences(text))
    references = {}
    normalize = lambda value: ' '.join(value.split()).casefold()
    definition = re.compile(r'^\s{0,3}\[([^\]]+)\]:\s*(<[^>]+>|\S+)', re.M)
    for match in definition.finditer(clean):
        references[normalize(match.group(1))] = match.group(2).strip('<>')
    clean = definition.sub('', clean)
    pattern = re.compile(r'!?\[[^\]\n]*\]\(')
    for match in pattern.finditer(clean):
        start = match.end()
        cursor, depth, angle = start, 1, False
        while cursor < len(clean):
            char = clean[cursor]
            if char == '\\':
                cursor += 2
                continue
            if char == '<' and cursor == start:
                angle = True
            elif char == '>' and angle:
                angle = False
            elif not angle and char == '(':
                depth += 1
            elif not angle and char == ')':
                depth -= 1
                if depth == 0:
                    value = clean[start:cursor].strip()
                    value = value[1:value.index('>')] if value.startswith('<') and '>' in value else re.split(r'\s+["\']', value)[0]
                    yield clean.count('\n', 0, match.start()) + 1, value
                    break
            if char == '\n':
                break
            cursor += 1
    for match in re.finditer(r'!?\[([^\]\n]+)\](?:\[([^\]\n]*)\])?(?!\()', clean):
        name = normalize(match.group(2) or match.group(1))
        if name in references:
            yield clean.count('\n', 0, match.start()) + 1, references[name]


class Repository:
    def __init__(self, root, ref=None):
        self.root = Path(root).resolve()
        self.ref = None
        if ref:
            self.ref = git(self.root, 'rev-parse', '--verify', '--end-of-options', ref + '^{commit}').decode().strip()
            raw = git(self.root, 'ls-tree', '-r', '--name-only', '-z', self.ref)
            self.tracked = set(raw.decode('utf-8').split('\0')) - {''}
            self.files = self.tracked.copy()
        else:
            self.tracked = set(git(self.root, 'ls-files', '-z', '--cached').decode('utf-8').split('\0')) - {''}
            raw = git(self.root, 'ls-files', '-z', '--cached', '--others', '--exclude-standard')
            self.files = set(raw.decode('utf-8').split('\0')) - {''}
        self.cache = {}

    def exists(self, path):
        if self.ref:
            return path in self.files or any(p.startswith(path.rstrip('/') + '/') for p in self.files)
        resolved = (self.root / path).resolve()
        return resolved.is_relative_to(self.root) and resolved.exists()

    def directory(self, path):
        if self.ref:
            return path not in self.files and any(p.startswith(path.rstrip('/') + '/') for p in self.files)
        return (self.root / path).is_dir()

    def read(self, path):
        if path not in self.cache:
            if self.ref:
                size = int(git(self.root, 'cat-file', '-s', self.ref + ':' + path))
                if size > MAX_TEXT_BYTES:
                    raise ValueError('document_too_large')
                raw = git(self.root, 'show', self.ref + ':' + path)
            else:
                resolved = (self.root / path).resolve()
                if not resolved.is_relative_to(self.root):
                    raise ValueError('outside_repository')
                if resolved.stat().st_size > MAX_TEXT_BYTES:
                    raise ValueError('document_too_large')
                raw = resolved.read_bytes()
            self.cache[path] = raw.decode('utf-8-sig')
        return self.cache[path]


def target(source, value):
    value = value.replace('\\(', '(').replace('\\)', ')')
    parsed = urlsplit(value)
    if parsed.scheme or value.startswith('//'):
        return None
    if parsed.path.startswith('/'):
        raise ValueError('absolute_local_link')
    parts = list(PurePosixPath(source).parent.parts) if parsed.path else list(PurePosixPath(source).parts)
    for part in unquote(parsed.path).replace('\\', '/').split('/') if parsed.path else []:
        if part == '..':
            if not parts:
                raise ValueError('outside_repository_link')
            parts.pop()
        elif part and part != '.':
            parts.append(part)
    return '/'.join(parts), unquote(parsed.fragment)


def audit(repo):
    errors, warnings = [], []
    queue, visited, linked = deque(ENTRY_POINTS), set(), set()
    edges = 0

    def issue(bucket, code, source, destination=None, line=None):
        item = {'code': code, 'source': source}
        if destination is not None:
            item['target'] = destination
        if line is not None:
            item['line'] = line
        bucket.append(item)

    def check_link(source, value, line=None):
        nonlocal edges
        try:
            result = target(source, value)
        except ValueError:
            issue(warnings, 'manual_link_check', source, line=line)
            return
        if result is None:
            return
        path, fragment = result
        edges += 1
        linked.add(path)
        if not repo.exists(path):
            issue(errors, 'missing_target', source, path, line)
            return
        if repo.directory(path):
            if repo.exists(path.rstrip('/') + '/README.md'):
                queue.append(path.rstrip('/') + '/README.md')
            return
        if fragment and path.lower().endswith('.md'):
            try:
                if fragment not in headings(repo.read(path)):
                    issue(errors, 'missing_heading', source, path + '#' + fragment, line)
            except (OSError, ValueError, RuntimeError):
                issue(errors, 'unreadable_target', source, path, line)
        if path.lower().endswith('.md'):
            queue.append(path)

    while queue:
        path = queue.popleft()
        if path in visited:
            continue
        visited.add(path)
        if not repo.exists(path):
            issue(errors, 'missing_entry', path)
            continue
        try:
            for line, value in links(repo.read(path)):
                check_link(path, value, line)
        except (OSError, ValueError, RuntimeError):
            issue(errors, 'unreadable_document', path)

    # Catalog is an executable-entry registry; it must point into the human guide graph.
    catalog_path = 'config/api_catalog.json'
    try:
        operations = json.loads(repo.read(catalog_path))['operations']
        ids = [entry['id'] for entry in operations]
        if len(ids) != len(set(ids)):
            issue(errors, 'duplicate_operation_id', catalog_path)
        for entry in operations:
            guide = entry.get('guide')
            if not isinstance(guide, str) or not guide:
                issue(errors, 'missing_operation_guide', catalog_path)
            else:
                check_link('WATERBE_GUIDE.md', guide)
                resolved = target('WATERBE_GUIDE.md', guide)
                if resolved is None or resolved[0] not in visited:
                    issue(errors, 'operation_guide_not_reachable', catalog_path, guide)
    except (OSError, ValueError, RuntimeError, KeyError, TypeError):
        issue(errors, 'invalid_api_catalog', catalog_path)

    for path in sorted(repo.files):
        if path.startswith('docs/guides/') and path.endswith('.md') and path not in visited:
            issue(errors, 'unreachable_guide', path)
    if not repo.ref:
        for path in sorted((linked | visited) - repo.tracked):
            if repo.exists(path) and not repo.directory(path):
                code = 'linked_file_not_tracked' if path in repo.files else 'linked_file_ignored'
                issue(warnings, code, path)
    return {
        'checked_at': datetime.now(timezone.utc).isoformat(),
        'scope': 'commit' if repo.ref else 'working_tree',
        'commit': repo.ref,
        'documents': len(visited), 'local_links': edges,
        'errors': errors, 'warnings': warnings,
        'limits': ['External links and business commands are not executed.',
                   'No operational freshness, secret or personal-data clearance is implied.'],
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument('--ref', help='Check only files in this Git commit (HEAD, origin/main, SHA).')
    parser.add_argument('--json', action='store_true', help='Emit structured results, never document contents.')
    args = parser.parse_args(argv)
    try:
        result = audit(Repository(args.root, args.ref))
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError):
        result = {'errors': [{'code': 'repository_read_failed'}], 'warnings': []}
    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print(f"Scope: {result.get('scope', 'unavailable')}; documents: {result.get('documents', 0)}; "
              f"errors: {len(result['errors'])}; warnings: {len(result['warnings'])}")
        for level in ('errors', 'warnings'):
            counts = Counter(item['code'] for item in result[level])
            if counts:
                print(f'{level}: ' + ', '.join(f'{key}={count}' for key, count in counts.items()))
            for item in result[level][:20]:
                print(f"  {item['code']}: {item.get('source', '')} "
                      f"{item.get('target', '')}".rstrip())
            if len(result[level]) > 20:
                print('  ... use --json for all paths.')
    return 1 if result['errors'] else 0


if __name__ == '__main__':
    raise SystemExit(main())
