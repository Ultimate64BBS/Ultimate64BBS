#!/usr/bin/env python3
"""mkudart.py OUTDIR - writes UDBOARDS.ASC .ANS .P40 .P80, the art of the UD Boards area (file bases), in the style of BOARDS.*"""
import os, sys
BIG = {  # 6 wide, 5 high (ANSI)
 'U': ["██  ██","██  ██","██  ██","██  ██"," ████ "],
 'D': ["█████ ","██  ██","██  ██","██  ██","█████ "],
 ' ': ["   "]*5,
 'F': ["██████","██    ","█████ ","██    ","██    "],
 'I': ["██","██","██","██","██"],
 'L': ["██    ","██    ","██    ","██    ","██████"],
 'E': ["██████","██    ","█████ ","██    ","██████"],
 'S': [" █████","██    "," ████ ","    ██","█████ "]}
SMALL = {  # 3 wide (PETSCII)
 'U': ["█ █","█ █","█ █","█ █","███"],
 'D': ["██ ","█ █","█ █","█ █","██ "],
 ' ': ["  "]*5,
 'F': ["███","█  ","██ ","█  ","█  "],
 'I': ["█"]*5,
 'L': ["█  ","█  ","█  ","█  ","███"],
 'E': ["███","█  ","██ ","█  ","███"],
 'S': ["███","█  ","███","  █","███"]}
TEXT = "UD FILES"
def rows(font):
    return [" ".join(font[c][r] for c in TEXT) for r in range(5)]

def asc():
    fig = [r" _   _ ____    _____ _ _           ",
           r"| | | |  _ \  |  ___(_) | ___  ___ ",
           r"| | | | | | | | |_  | | |/ _ \/ __|",
           r"| |_| | |_| | |  _| | | |  __/\__ \ ",
           r" \___/|____/  |_|   |_|_|\___||___/ "]
    w = 38
    out = "\x19f1\x19c9 ." + "-" * w + ".\r\n"
    for col, l in zip("bcdea", fig):
        out += "\x19c9 |\x19c" + col + l.ljust(w) + "\x19c9|\r\n"
    out += "\x19c9 |" + " " * w + "|\r\n"
    out += "\x19c9 |\x19c7" + "  file bases: uploads, downloads".ljust(w) + "\x19c9|\r\n"
    out += "\x19c9 '" + "-" * w + "'\r\n\x19q1"
    return out.encode("latin1")

def ans():
    inner = 58
    cols = ["1;33", "1;32", "1;36", "1;35", "1;34"]
    top = b"\xc9" + b"\xcd" * inner + b"\xbb"
    bot = b"\xc8" + b"\xcd" * inner + b"\xbc"
    pad = " " * 10
    out = b"\x19f1" + pad.encode() + b"\x1b[1;34m" + top + b"\x1b[0m\r\n"
    side = lambda body, c="": pad.encode() + b"\x1b[1;34m\xba" + c.encode() + body + b"\x1b[1;34m\xba\x1b[0m\r\n"
    out += side(b" " * inner)
    for c, r in zip(cols, rows(BIG)):
        s = r.encode("cp437", "replace")
        n = (inner - len(r)) // 2
        out += side(b" " * n + s + b" " * (inner - len(r) - n), "\x1b[" + c + "m")
    out += side(b" " * inner)
    sub = b"upload and download files"
    n = (inner - len(sub)) // 2
    out += side(b" " * n + sub + b" " * (inner - len(sub) - n), "\x1b[0;37m")
    out += pad.encode() + b"\x1b[1;34m" + bot + b"\x1b[0m\r\n"
    return out

def pet(indent):
    cols = [0x9e, 0x99, 0x9f, 0x9c, 0x9a]
    inner = 36
    sp = b" " * indent
    out = b"\x93\x0e" + sp + b"\x9a" + b"\xa4" * (inner + 2) + b"\r"
    edge = lambda body: sp + b"\x9a\xa5" + body + b"\xa7\r"
    out += edge(b" " * inner)
    for c, r in zip(cols, rows(SMALL)):
        n = (inner - len(r)) // 2
        body = bytes([c]) + b" " * 0
        s = b""
        rev = False
        for ch in " " * n + r + " " * (inner - len(r) - n):
            want = ch == "█"
            if want != rev:
                s += b"\x12" if want else b"\x92"; rev = want
            s += b" "
        if rev: s += b"\x92"
        out += sp + b"\x9a\xa5" + bytes([c]) + s[:0] + s + b"\x9a\xa7\r"
    out += edge(b" " * inner)
    sub = b"FILE BASES: UPLOADS AND DOWNLOADS"      # (upper case ASCII shows as lower case in this set)
    n = (inner - len(sub)) // 2
    out += sp + b"\x9a\xa5" + b" " * n + b"\x9b" + sub + b" " * (inner - len(sub) - n) + b"\x9a\xa7\r"
    out += sp + b"\x9a" + b"\xa3" * (inner + 2) + b"\r\x9b"
    return out

if __name__ == "__main__":
    d = sys.argv[1]
    os.makedirs(d, exist_ok=True)
    for n, b in (("UDBOARDS.ASC", asc()), ("UDBOARDS.ANS", ans()), ("UDBOARDS.P40", pet(1)), ("UDBOARDS.P80", pet(21))):
        open(os.path.join(d, n), "wb").write(b)
        print(n, len(b))
