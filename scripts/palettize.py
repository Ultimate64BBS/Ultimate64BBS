#!/usr/bin/env python3
"""palettize.py: rewrite the colour codes of a MODULE.TXT (or a help .TXT) from numbers to the palette roles.

    python3 scripts/palettize.py FILE [FILE ...]        rewrites the files in place
    python3 scripts/palettize.py --check FILE ...       only says how many codes would change

The roles are letters g-u of ^Yc and ^Yz (see the manual, "Colour roles"): the board's PALETTE section says which colour each one
is, so a board changes its look with one section and not with copies of every screen. With the stock palette every
rewritten screen looks exactly as before. The rules (a code that does not fit one stays a number):

    c6 text            -> t PTEXT       (c6 before a z5 bar: h PHEADER; c6 before a variable or column: n PNAME;
                                         c6 in the question sections (SURE, ...Q): q PASK)
    c5 separator       -> s PSEP        (c5 before a variable or column: m PTIME)
    c7 white           -> k PKEY        (c7 at the very end of a section, where the caller types: i PINPUT)
    c3 yellow          -> p PPLACE      c1 red -> r PERROR    c2 green -> o PNOTICE    c8 grey -> g PDIM
    z5 bar background  -> u PBAR

The codes are the Ctrl-Y character ($19) or, in the text form, a backslash.
"""
import re
import sys

BS = chr(92)
CMD = '(?:\x19|' + re.escape(BS) + ')'
CODE = re.compile('(' + CMD + ')([cz])([0-9a-fA-F])')
ASK_SECTIONS = {'SURE', 'HELPQ', 'HELPCQ', 'MAINMENUQ', 'MAILRQ', 'MAILFBQ', 'FORGOTQ'}


def palettize(text):
    """text -> (new text, number of codes changed)"""
    parts = re.split(r'(?m)^(\[[^\]\n]+\][ \t]*\r?\n)', text)
    out = [parts[0]]
    n = 0
    for k in range(1, len(parts), 2):
        head, body = parts[k], parts[k + 1]
        name = head.strip()[1:-1]
        new, c = palettize_body(body, name)
        out.append(head)
        out.append(new)
        n += c
    if len(parts) == 1:
        new, n = palettize_body(parts[0], '')
        return new, n
    out[0], c0 = palettize_body(parts[0], '')
    return ''.join(out), n + c0


def palettize_body(body, name):
    ask = name.rstrip('P') in ASK_SECTIONS or name in ASK_SECTIONS
    codes = list(CODE.finditer(body))
    res = []
    pos = 0
    changed = 0
    # the last c7 of the section with nothing printed after it: the colour of what the caller types
    last_c7 = None
    for m in codes:
        if m.group(2) == 'c' and m.group(3) == '7':
            tail = body[m.end():]
            rest = CODE.sub('', tail)
            rest = re.sub(r'(?:\x19|' + re.escape(BS) + r')[a-zA-Z][0-9a-fA-F]?', '', rest)
            if rest.strip(' \t\r\n') == '':
                last_c7 = m
    for m in codes:
        kind, val = m.group(2), m.group(3).lower()
        tail = body[m.end():m.end() + 6]
        new = None
        if kind == 'c':
            if val == '6':
                if re.match(CMD + 'z5', tail):
                    new = 'h'
                elif re.match(r'(%|v[0-9]|\x11v|\{v)', tail) or re.match(CMD + '?v', tail):
                    new = 'n'
                elif ask:
                    new = 'q'
                else:
                    new = 't'
            elif val == '5':
                if re.match(r'(%|v[0-9]|\x11v|\{v)', tail):
                    new = 'm'
                else:
                    new = 's'
            elif val == '7':
                new = 'i' if m is last_c7 else 'k'
            elif val == '3':
                new = 'p'
            elif val == '1':
                new = 'r'
            elif val == '2':
                new = 'o'
            elif val == '8':
                new = 'g'
        else:
            if val == '5':
                new = 'u'
        if new is not None:
            res.append(body[pos:m.start()])
            res.append(m.group(1) + m.group(2) + new)
            pos = m.end()
            changed += 1
    res.append(body[pos:])
    return ''.join(res), changed


def main(argv):
    check = '--check' in argv
    files = [a for a in argv if not a.startswith('--')]
    total = 0
    for f in files:
        raw = open(f, 'rb').read()
        text = raw.decode('latin1')
        new, n = palettize(text)
        total += n
        print('%s: %d codes' % (f, n))
        if not check and new != text:
            open(f, 'wb').write(new.encode('latin1'))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
