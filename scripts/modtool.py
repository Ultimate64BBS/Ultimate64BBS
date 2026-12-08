#!/usr/bin/env python3
"""modtool.py: keep MODULE.TXT files diff friendly, and compare a board's file with the shipped one.

    python3 scripts/modtool.py fmt FILE [FILE ...]        sort the sections by name, LF line ends, one blank line between sections
    python3 scripts/modtool.py dedupe STOCK PROD          remove from PROD every section that STOCK has with the same text

A MODULE.TXT is a list of sections, "[NAME]" on a line of its own and the text up to the next one. The board finds a section by its
name (the first one in the board's own file, else the one in the shipped file), so the order of the sections does not matter and a
section of yours that is the same as the shipped one can go. (The board's file and the shipped one are read into one buffer of
9,216 bytes, the board's first: if PROD + STOCK are longer than that, the end of STOCK is not used, so dedupe only where the two
together fit.) Line ends do not matter either (CR LF and LF are the same). Bytes are kept as they are (Ctrl-Y codes and all).
"""
import re
import sys


def parse(raw):
    text = raw.decode('latin1').replace('\r\n', '\n')
    parts = re.split(r'(?m)^\[([^\]\n]+)\][ \t]*\n', text)
    pre = parts[0]
    secs = []
    for i in range(1, len(parts), 2):
        secs.append((parts[i], parts[i + 1]))
    return pre, secs


def body_key(b):
    return b.rstrip('\n')


def fmt(secs):
    out = []
    for name, body in sorted(secs, key=lambda s: s[0]):
        out.append('[%s]\n%s\n' % (name, body_key(body)))
    return '\n'.join(out).encode('latin1')


def main(a):
    if len(a) >= 2 and a[0] == 'fmt':
        for f in a[1:]:
            pre, secs = parse(open(f, 'rb').read())
            if pre.strip():
                print(f, ': text before the first section, not touched')
                continue
            names = [n for n, _ in secs]
            if len(set(names)) != len(names):
                print(f, ': duplicate section names, not touched')
                continue
            open(f, 'wb').write(fmt(secs))
            print(f, len(secs), 'sections')
        return 0
    if len(a) == 3 and a[0] == 'dedupe':
        _, ssecs = parse(open(a[1], 'rb').read())
        _, psecs = parse(open(a[2], 'rb').read())
        stock = {n: body_key(b) for n, b in ssecs}
        keep = [(n, b) for n, b in psecs if stock.get(n) != body_key(b)]
        print('%s: %d of %d sections kept, %d removed' % (a[2], len(keep), len(psecs), len(psecs) - len(keep)))
        open(a[2], 'wb').write(fmt(keep))
        return 0
    print(__doc__)
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
