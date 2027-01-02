#!/usr/bin/env python3
"""Fails the build when a Swift dictionary literal has the same key twice.

A duplicate key in a literal is a runtime trap, not a compiler error, so it
only shows up when that static is first initialised. It cost us a launch crash
in the English interface; this check makes the same mistake loud instead.
"""
import re
import sys
import collections
import pathlib

BLOCK = re.compile(r'^\s*(?:static\s+let|let)\s+\w+\s*:\s*\[[^\]]*\]\s*=\s*\[|^\s*static\s+let\s+\w+\s*=\s*\[')
KEY = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*:\s*"')
OPEN = re.compile(r'^\s*(?:static\s+let\s+\w+.*=\s*\[|\w+\s*:\s*\[[^\]]*\]\s*=\s*\[)')

bad = 0
files = sorted(pathlib.Path('VEXEL').rglob('*.swift'))
for path in files:
    lines = path.read_text().splitlines()
    starts = [i for i, line in enumerate(lines) if OPEN.match(line)]
    if not starts:
        continue
    starts.append(len(lines))
    for a, b in zip(starts, starts[1:]):
        block = lines[a:b]
        keys = [m.group(1) for line in block if (m := KEY.match(line))]
        dups = {k: n for k, n in collections.Counter(keys).items() if n > 1}
        for key, n in dups.items():
            where = [a + i + 1 for i, line in enumerate(block) if KEY.match(line) and KEY.match(line).group(1) == key]
            print(f'{path}:{where[0]}: duplicate key {key!r} appears {n} times (lines {where})')
            bad += 1

if bad:
    print(f'FAIL: {bad} duplicate dictionary key(s) - each one is a runtime trap.')
    sys.exit(1)
print('OK: no duplicate dictionary keys')
