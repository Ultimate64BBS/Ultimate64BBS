#!/usr/bin/env python3
"""pfcheck.py - check a built PFile (NAME.PF) against the contract of docs/pfile-sdk.md.

  python3 sdk/pfcheck.py LOCAL/MODULES/AREAS/PFILES/HELLO/HELLO.PF

Errors (exit 1): bad id, ABI newer than this SDK, bigger than 4080 bytes, entry points that do not jump
into the window.  Warnings: a JSR/JMP, found by following the code from the two entry points, that leaves the window
and is not a service table entry."""
import sys

ABI_MAX = 1
API = 0xFC00
API_ENTRIES = 28          # 0..27, entries are only ever added at the end
WIN_LO, WIN_HI = 0xE000, 0xEFFF

def oplen(op):
    """Length of an official 6502 opcode (unofficial ones count 1)."""
    if op in (0x00, 0x40, 0x60): return 1
    if op == 0x20: return 3
    cc, bbb = op & 3, (op >> 2) & 7
    if cc == 1:
        return 1 if op == 0x89 else (3 if bbb in (3, 6, 7) else 2)
    if cc == 2:
        if bbb == 2: return 1
        if bbb == 6: return 1
        return 3 if bbb in (3, 7) else 2
    if cc == 0:
        if bbb == 2 or bbb == 6: return 1
        if bbb == 4: return 2
        return 3 if bbb in (3, 7) else 2
    return 1

def check(data):
    errs, warns = [], []
    if len(data) < 16 or data[:2] != b"PF":
        return ["not a PFile: the header must start with \"PF\""], warns
    abi = data[2] | data[3] << 8
    if abi < 1 or abi > ABI_MAX:
        errs.append("ABI %d: this SDK knows 1..%d" % (abi, ABI_MAX))
    if len(data) > 4080:
        errs.append("%d bytes: a part is 4080 bytes at most (the board refuses 4096 and more) (code + header)" % len(data))
    for off, name in ((8, "pf_enter"), (11, "pf_input")):
        if data[off] != 0x4C:
            errs.append("%s: byte %d must be a JMP" % (name, off))
            continue
        t = data[off + 1] | data[off + 2] << 8
        if not (WIN_LO + 16 <= t <= WIN_HI):
            errs.append("%s jumps to $%04X, outside $E010-$EFFF" % (name, t))
    # follow the code from the two entry points (strings and tables are never walked)
    seen, todo, bad = set(), [8, 11], set()
    while todo:
        i = todo.pop()
        while 0 <= i < len(data) and i not in seen:
            seen.add(i)
            op = data[i]
            n = oplen(op)
            if i + n > len(data):
                break
            tgt = data[i + 1] | data[i + 2] << 8 if n == 3 else None
            if op in (0x20, 0x4C):
                if WIN_LO <= tgt <= WIN_HI:
                    todo.append(tgt - WIN_LO)
                elif not (API <= tgt < API + 3 * API_ENTRIES and (tgt - API) % 3 == 0) and (i, tgt) not in bad:
                    bad.add((i, tgt))
                    warns.append("$%04X: %s $%04X is not in the window or a service table entry"
                                 % (WIN_LO + i, "JSR" if op == 0x20 else "JMP", tgt))
                if op == 0x4C:
                    break
            elif n == 2 and op & 0x1F == 0x10:      # a branch
                todo.append(i + 2 + (data[i + 1] - 256 if data[i + 1] > 127 else data[i + 1]))
            elif op in (0x60, 0x40, 0x00, 0x6C):
                break
            i += n
    return errs, warns

def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    data = open(sys.argv[1], "rb").read()
    errs, warns = check(data)
    for w in warns:
        print("warning:", w)
    for e in errs:
        print("ERROR:", e)
    if not errs:
        print("%s: %d bytes, ABI %d, ok%s" % (sys.argv[1], len(data), data[2] | data[3] << 8,
                                            " (%d warnings)" % len(warns) if warns else ""))
    return 1 if errs else 0

if __name__ == "__main__":
    sys.exit(main())
