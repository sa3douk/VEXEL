#!/usr/bin/env python3
"""Tests for the duplicate-key checker.

The checker guards a launch crash (findings AUD-028), so it is tested against
the shapes that fooled the first version: comments, braces and quotes inside
strings, multi-line and raw strings, nested dictionaries, and arrays that are
not dictionaries at all.
"""
import importlib.util
import pathlib
import sys
import tempfile

HERE = pathlib.Path(__file__).parent
spec = importlib.util.spec_from_file_location('dupcheck', HERE / 'check-duplicate-keys.py')
dupcheck = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dupcheck)

CASES = [
    # (name, source, expected number of duplicate keys)
    ('plain duplicate', '''
let t: [String: String] = [
    "one": "1",
    "two": "2",
    "one": "uno",
]
''', 1),
    ('nested duplicate', '''
let t: [String: [String: String]] = [
    "en": [
        "a": "1",
        "a": "2",
    ],
    "ar": [
        "a": "1",
    ],
]
''', 1),
    ('same key in two different literals is fine', '''
let a: [String: String] = ["x": "1"]
let b: [String: String] = ["x": "2"]
''', 0),
    ('comments are not keys', '''
// "one": "1",
/* "one": "2", */
let t: [String: String] = [
    "one": "1",
    /* "one": "dup", */
]
''', 0),
    ('braces and quotes inside values', '''
let t: [String: String] = [
    "a": "{ not a literal }",
    "b": "a \\"quoted\\" key: value",
]
''', 0),
    ('multi-line string content is not a key', '''
let t: [String: String] = [
    "a": """
        "a": "fake"
        """,
]
''', 0),
    ('raw string keys still count', '''
let t: [String: String] = [
    #"raw "quoted" key"#: "v",
    #"raw "quoted" key"#: "v2",
]
''', 1),
    ('array is not a dictionary', '''
let a = ["a", "b", "a"]
''', 0),
    ('empty literal', '''
let t: [String: String] = [:]
''', 0),
]

failures = 0
for name, source, expected in CASES:
    with tempfile.NamedTemporaryFile('w', suffix='.swift', delete=False) as fh:
        fh.write(source)
        path = pathlib.Path(fh.name)
    got = len(dupcheck.check(path))
    path.unlink()
    if got != expected:
        print(f'FAIL {name}: expected {expected} duplicate(s), got {got}')
        failures += 1
    else:
        print(f'ok   {name}')

if failures:
    print(f'{failures} test(s) failed')
    sys.exit(1)
print('all duplicate-key checker tests passed')
