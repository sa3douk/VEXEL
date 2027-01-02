#!/usr/bin/env python3
"""Static invariants the audit depends on. Runs in CI before every build.

Each check prints what it looked at, so a pass is evidence rather than a claim.
Exit code 1 on any violation.
"""
import re
import sys
import pathlib

ROOT = pathlib.Path('VEXEL')
SWIFT = sorted(ROOT.rglob('*.swift'))
TEXT = {p: p.read_text() for p in SWIFT}
INFO_PLIST = pathlib.Path('VEXEL/Info.plist')

failures = []
notes = []


def report(ok, name, detail):
    print(('ok   ' if ok else 'FAIL ') + name + (f' — {detail}' if detail else ''))
    if not ok:
        failures.append(name)


def lines_matching(pattern, flags=0):
    rx = re.compile(pattern, flags)
    hits = []
    for path, text in TEXT.items():
        for i, line in enumerate(text.splitlines(), 1):
            if rx.search(line):
                hits.append((path.name, i, line.strip()))
    return hits


# 1. duplicate dictionary keys (a launch crash once: AUD-028)
import importlib.util
spec = importlib.util.spec_from_file_location('dupcheck', pathlib.Path('.github/scripts/check-duplicate-keys.py'))
dup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dup)
dups = [(p.name, k, l) for p in SWIFT for _, k, l in dup.check(p)]
report(not dups, 'no duplicate dictionary keys', f'{len(dups)} found' if dups else f'{len(SWIFT)} files scanned')

# 2. every user-visible string has a translation
keys = set()
for text in TEXT.values():
    keys.update(m.group(1) for m in re.finditer(r'TR\("((?:[^"\\]|\\.)*)"\)', text))
loc = pathlib.Path('VEXEL/Core/Localization.swift').read_text()
tr = pathlib.Path('VEXEL/Core/Translations.swift').read_text()
missing = sorted(k for k in keys if f'"{k}"' not in loc and f'"{k}"' not in tr)
report(not missing, 'every TR() key is translated', f'{len(keys)} keys, {len(missing)} missing' + (f': {missing[:3]}' if missing else ''))

# 3. unsafe constructs, with the two documented exceptions pinned by count
ALLOWED = {
    'fatalError': 1,      # PlayerView: required init?(coder:) that is never called
    'as!': 1,             # PlayerView: layer as! AVPlayerLayer, layerClass is AVPlayerLayer
    'try!': 0,
    'preconditionFailure': 0,
    'unsafeBitCast': 0,
    'Unmanaged': 0,
    'unowned': 0,
}
for token, allowed in ALLOWED.items():
    hits = lines_matching(re.escape(token))
    ok = len(hits) == allowed
    detail = f'{len(hits)} occurrence(s), allowed {allowed}'
    if hits and not ok:
        detail += ' — ' + '; '.join(f'{f}:{i}' for f, i, _ in hits[:4])
    report(ok, f'{token} count is {allowed}', detail)

# 4. force unwraps: postfix ! on calls, subscripts and optionals
force = []
for path, text in TEXT.items():
    for i, line in enumerate(text.splitlines(), 1):
        code = line.split('//')[0]
        if re.search(r'(\]|\)|[A-Za-z_0-9])!\s*[\.\)\],:]', code) and '!=' not in code:
            if re.search(r'!\.|\)!|\]!', code):
                force.append((path.name, i, line.strip()))
report(not force, 'no force unwraps', f'{len(force)} found' + (' — ' + '; '.join(f'{f}:{i}' for f, i, _ in force[:4]) if force else ''))

# 5. no analytics, crash reporting or ad SDKs
SDK = ['firebase', 'amplitude', 'mixpanel', 'sentry', 'appsflyer', 'adjust', 'segment',
       'facebook', 'fbsdk', 'google-analytics', 'crashlytics', 'admob', 'unityads']
def code_lines(text):
    for i, line in enumerate(text.splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith('//'):
            continue
        yield i, line

sdk_hits = []
for path, text in TEXT.items():
    for i, line in code_lines(text):
        for name in SDK:
            if re.search(r'\b' + re.escape(name) + r'\b', line, re.I):
                sdk_hits.append((path.name, i, line.strip()))
                break
report(not sdk_hits, 'no analytics, crash-reporting or ad SDK', f'{len(sdk_hits)} reference(s)')

# 6. ATS is not weakened
plist = INFO_PLIST.read_text() if INFO_PLIST.exists() else ''
report('NSAllowsArbitraryLoads' not in plist, 'App Transport Security is not weakened',
       'Info.plist has no NSAllowsArbitraryLoads' if plist else 'no Info.plist found')

# 7. external hosts, for the privacy inventory
hosts = {}
for path, text in TEXT.items():
    for m in re.finditer(r'https?://([a-zA-Z0-9._-]+)', text):
        hosts.setdefault(m.group(1), set()).add(path.name)
print('\nexternal hosts named in the source:')
for host in sorted(hosts):
    print(f'  {host:34s} {", ".join(sorted(hosts[host]))}')

print()
if failures:
    print(f'{len(failures)} invariant(s) failed: {", ".join(failures)}')
    sys.exit(1)
print('all invariants hold')
