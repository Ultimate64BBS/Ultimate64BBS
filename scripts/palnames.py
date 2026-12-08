#!/usr/bin/env python3
"""palnames.py: read and write the colour roles of a MODULE.TXT (or a help .TXT) by name.

    python3 scripts/palnames.py --expand  FILE [FILE ...]   \\ct  becomes  \\c<PTEXT>   (to read and edit)
    python3 scripts/palnames.py --compact FILE [FILE ...]   \\c<PTEXT>  becomes  \\ct   (what the board reads)

The board only knows the letter (a role is a letter g-z in ^Yc or ^Yz, see the manual, "Colour roles"); the names are
for people. The names and letters come from the PALETTE section of system/modules/PALETTE.TXT (lines like
"t=6 PTEXT") or of the file given with --palette. The command character (Ctrl-Y, or a backslash in the text form) is
left as it is. A role letter the palette does not name stays a letter. Files are rewritten in place; a file that has
no role in it is left alone.
"""
import os
import re
import sys

BS = chr(92)
CMD = '(?:\x19|' + re.escape(BS) + ')'
HERE = os.path.dirname(os.path.abspath(__file__))
STOCK = os.path.join(HERE, '..', 'system', 'modules', 'PALETTE.TXT')


def load_palette(path):
    """letter -> NAME, from the PALETTE section"""
    text = open(path, 'rb').read().decode('latin1')
    m = re.search(r'(?m)^\[PALETTE\][ \t]*\r?\n(.*?)(?=^\[|\Z)', text, re.S)
    roles = {}
    if m:
        for line in m.group(1).splitlines():
            r = re.match(r'\s*([g-zG-Z])=[0-9a-fA-F]\s+(\S+)', line)
            if r:
                roles[r.group(1).lower()] = r.group(2)
    return roles


def expand(text, roles):
    pat = re.compile('(' + CMD + ')([cz])([g-z])')
    return pat.subn(lambda m: m.group(1) + m.group(2) + '<' + roles[m.group(3)] + '>' if m.group(3) in roles else m.group(0), text)


def compact(text, roles):
    names = {v.upper(): k for k, v in roles.items()}
    pat = re.compile('(' + CMD + ')([cz])<([A-Za-z0-9]+)>')

    def one(m):
        k = names.get(m.group(3).upper())
        if k is None:
            raise SystemExit('unknown role name <%s>' % m.group(3))
        return m.group(1) + m.group(2) + k
    return pat.subn(one, text)


def main(argv):
    mode = None
    pal = STOCK
    files = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ('--expand', '--compact'):
            mode = a[2:]
        elif a == '--palette':
            i += 1
            pal = argv[i]
        else:
            files.append(a)
        i += 1
    if mode is None or not files:
        print(__doc__)
        return 1
    roles = load_palette(pal)
    if not roles:
        print('no PALETTE section in', pal)
        return 1
    for f in files:
        text = open(f, 'rb').read().decode('latin1')
        new, n = (expand if mode == 'expand' else compact)(text, roles)
        if n:
            open(f, 'wb').write(new.encode('latin1'))
        print('%s: %d codes' % (f, n))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
