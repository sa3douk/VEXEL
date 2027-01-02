#!/usr/bin/env python3
"""Fail the build when a Swift dictionary literal repeats a key.

A duplicate key in a literal is a runtime trap, not a compiler error, so it only
surfaces when that static is first initialised. It cost us a launch crash in the
English interface (findings AUD-028), so this check runs before every build.

This is a small lexer, not a line regex: it walks the source character by
character, drops comments, tracks every string literal including escaped quotes,
raw strings and multi-line strings, follows bracket depth, and only compares keys
that sit directly inside the same dictionary literal.
"""
import sys
import pathlib

KEYWORDS_BEFORE_STRING = True


def lex(src):
    """Yield (kind, value, offset) with kind in {'str', 'punct', 'ident'}.

    Comments are dropped. Strings come back unescaped enough to compare keys.
    """
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        # line comment
        if c == '/' and i + 1 < n and src[i + 1] == '/':
            j = src.find('\n', i)
            i = n if j < 0 else j + 1
            continue
        # block comment (nesting allowed in Swift)
        if c == '/' and i + 1 < n and src[i + 1] == '*':
            depth, i = 1, i + 2
            while i < n and depth:
                if src.startswith('/*', i):
                    depth += 1; i += 2
                elif src.startswith('*/', i):
                    depth -= 1; i += 2
                else:
                    i += 1
            continue
        # raw string  #"..."#  or #"""..."""#
        if c == '#':
            j, hashes = i, 0
            while j < n and src[j] == '#':
                hashes += 1; j += 1
            if j < n and src[j] == '"':
                closing = '"' + '#' * hashes
                start = j + 1
                triple = src.startswith('"""', j)
                if triple:
                    start = j + 3
                    closing = '"""' + '#' * hashes
                k = src.find(closing, start)
                if k < 0:
                    k = n
                yield ('str', src[start:k], i)
                i = k + len(closing)
                continue
        # multi-line string
        if src.startswith('"""', i):
            k = i + 3
            while k < n:
                if src.startswith('"""', k) and src[k - 1] != '\\':
                    break
                k += 1
            yield ('str', src[i + 3:k], i)
            i = k + 3
            continue
        # plain string
        if c == '"':
            k, out = i + 1, []
            while k < n:
                ch = src[k]
                if ch == '\\' and k + 1 < n:
                    out.append(src[k:k + 2]); k += 2; continue
                if ch == '"':
                    break
                out.append(ch); k += 1
            yield ('str', ''.join(out), i)
            i = k + 1
            continue
        if c.isalnum() or c == '_':
            k = i
            while k < n and (src[k].isalnum() or src[k] == '_'):
                k += 1
            yield ('ident', src[i:k], i)
            i = k
            continue
        if c in '[]{}(),:=<>':
            yield ('punct', c, i)
            i += 1
            continue
        i += 1


def line_of(src, offset):
    return src.count('\n', 0, offset) + 1


def dictionary_literals(src):
    """Yield (start, end) offsets of literal bodies that look like dictionaries.

    A literal counts when its first non-trivial element is `"key" :`.
    """
    toks = list(lex(src))
    for idx, (kind, val, off) in enumerate(toks):
        if kind != 'punct' or val != '[':
            continue
        # the first meaningful token inside decides
        depth = 1
        j = idx + 1
        body = []
        while j < len(toks):
            k2, v2, o2 = toks[j]
            if k2 == 'punct' and v2 in '[{(':
                depth += 1
            elif k2 == 'punct' and v2 in ']})':
                depth -= 1
                if depth == 0:
                    break
            body.append((k2, v2, o2, depth))
            j += 1
        # first token at depth 1 must be a string followed by ':'
        inner = [t for t in body if t[3] == 1]
        if len(inner) >= 2 and inner[0][0] == 'str' and inner[1][0] == 'punct' and inner[1][1] == ':':
            yield body, off


def check(path):
    src = path.read_text()
    problems = []
    for body, open_off in dictionary_literals(src):
        seen = {}
        expect_key = True
        for kind, val, off, depth in body:
            if depth != 1:
                continue
            if kind == 'punct' and val == ',':
                expect_key = True
                continue
            if kind == 'punct' and val == ':':
                expect_key = False
                continue
            if kind == 'str' and expect_key:
                seen.setdefault(val, []).append(line_of(src, off))
        for key, lines in seen.items():
            if len(lines) > 1:
                problems.append((lines[0], key, lines))
    return problems


def main(argv):
    roots = [pathlib.Path(a) for a in argv[1:]] or [pathlib.Path('VEXEL')]
    files = []
    for r in roots:
        files.extend(sorted(r.rglob('*.swift')) if r.is_dir() else [r])
    bad = 0
    for f in files:
        for first, key, lines in check(f):
            print(f'{f}:{first}: duplicate key {key!r} at lines {lines}')
            bad += 1
    if bad:
        print(f'FAIL: {bad} duplicate dictionary key(s)')
        return 1
    print(f'OK: no duplicate dictionary keys in {len(files)} file(s)')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
