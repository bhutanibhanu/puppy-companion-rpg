#!/usr/bin/env python3
"""check_page.py [page]: every relative src/href in the art-quality preview page, and every motion strip its inlined
index names, exists on disk (relative to the page). Exit 0 and "check_page: OK n files" or exit 1 listing what is missing.
Default page: docs/features/art-quality/sample-preview.html. Pure Python, path-independent."""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
page = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', 'sample-preview.html')
base = os.path.dirname(os.path.abspath(page))
html = open(page, encoding='utf-8').read()
refs = set(re.findall(r'(?:src|href)="([^"#:]+)"', html))
m = re.search(r'const SEQ = (\{.*?\});\nconst SHEETS = (\[.*?\]);', html, re.S)
if not m:
    sys.exit('check_page: the inlined motion index or sheet list was not found')
for s in json.loads(m.group(1))['sequences']:
    for r in s['runs'].values():
        refs.add('captures/motion/' + r['file'])
for s in json.loads(m.group(2)):
    refs.add(s[1])
    refs.add(s[4])
missing = sorted(r for r in refs if not os.path.isfile(os.path.join(base, r)))
if missing:
    print('check_page: MISSING %d of %d' % (len(missing), len(refs)))
    for r in missing:
        print('  ' + r)
    sys.exit(1)
print('check_page: OK %d files' % len(refs))
