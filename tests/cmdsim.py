#!/usr/bin/env python3
"""Checks src/cmd.asm (the menu command compiler and the typed line parser) on a 6502 simulator (py65).

Usage: tests/cmdsim.py     (needs py65 and 64tass)
"""
import os
import re
import subprocess
import sys

from py65.devices.mpu6502 import MPU

HERE = os.path.dirname(os.path.abspath(__file__))
TEXT = 0x8000           # where the test puts text and lines
LINE = 0x8800
T_MENU = 0xA000
T_GLOB = 0xA400
OUT = {1: "SCREEN", 2: "MODULE", 3: "ENTRY", 4: "BACK", 5: "HANGUP", 6: "SELECT"}

MAIN = """\
; the main menu
SB          0   module BOARDS
M           0   module MAIL
G, GOODBYE  0   screen BYE
EA          50  entry EDITACCT      ; sysop only
X           99  entry SECRET
HELP, ?     0   screen HELP
"""

BOARDS = """\
L           0   entry LIST
R           0   entry READ
P           10  entry POST
Q           0   back
#           0   select
"""

GLOBAL = """\
WHO, W      0   module WHO
OLM         0   module OLM
O, OFF      0   module LOGOFF
PW          0   module PASSWORD
Q           0   module QUIT
X           0   module PUBLIC
"""


def build():
    prg, lbl = "/tmp/cmdtest.prg", "/tmp/cmdtest.lbl"
    subprocess.run(["64tass", "-a", "-B", "-l", lbl, "-o", prg, os.path.join(HERE, "cmdtest.asm")],
                   check=True, capture_output=True)
    labels = {}
    for line in open(lbl):
        m = re.match(r"(\w+)\s*=\s*\$?([0-9a-fA-F]+)", line)
        if m:
            labels[m.group(1)] = int(m.group(2), 16) if "$" in line else int(m.group(2))
    return prg, labels


class Machine:
    def __init__(self, prg, labels):
        self.L = labels
        self.mpu = MPU()
        data = open(prg, "rb").read()
        base = data[0] | (data[1] << 8)
        self.mpu.memory[base:base + len(data) - 2] = list(data[2:])

    def poke(self, addr, data):
        self.mpu.memory[addr:addr + len(data)] = list(data)

    def peek(self, addr, n=1):
        return bytes(self.mpu.memory[addr:addr + n])

    def var(self, name, n=1):
        return self.peek(self.L[name], n)

    def word(self, name):
        v = self.var(name, 2)
        return v[0] | (v[1] << 8)

    def setword(self, name, v):
        self.poke(self.L[name], bytes([v & 255, v >> 8]))

    def call(self, label, a=0, y=0, x=0):
        m = self.mpu
        m.memory[0x1F0] = 0xFE
        m.memory[0x1F1] = 0xFF
        m.sp = 0xEF
        m.a, m.x, m.y = a, x, y
        m.pc = self.L[label]
        steps = 0
        while m.pc != 0xFFFF:
            m.step()
            steps += 1
            if steps > 2_000_000:
                raise RuntimeError(f"{label} did not finish")
        return m.a, m.y, bool(m.p & 1)

    def compile(self, text, dst, limit=0xB0):
        data = text.encode("latin-1") if isinstance(text, str) else text
        self.poke(TEXT, data + b"\0")
        self.setword("cmd_dst", dst)
        self.poke(self.L["cmd_limit"], bytes([limit]))
        a, y, c = self.call("cmd_compile", a=TEXT & 255, y=TEXT >> 8)
        return c, (y << 8) | a, self.var("cmd_errs")[0]

    def records(self, addr):
        out = []
        while True:
            n = self.peek(addr)[0]
            if n == 0:
                break
            rec = self.peek(addr, n)
            nl = rec[3]
            name = rec[4:4 + nl].decode()
            op = rec[4 + nl:-1].decode()
            out.append((name, rec[1], OUT.get(rec[2], rec[2]), op))
            addr += n
        return out

    def setup(self, menu=0, glob=0, access=0):
        self.setword("cmd_menu", menu)
        self.setword("cmd_glob", glob)
        self.poke(self.L["cmd_access"], bytes([access]))

    def line(self, text):
        self.poke(LINE, text.encode("latin-1") + b"\0")
        self.call("cmd_start", a=LINE & 255, y=LINE >> 8)

    def step(self):
        a, _, _ = self.call("cmd_step")
        if a != 0:
            return a, None
        opp = self.word("cmd_opp")
        op = bytearray()
        while self.peek(opp)[0]:
            op.append(self.peek(opp)[0])
            opp += 1
        n = self.var("cmd_alen")[0]
        return 0, (OUT[self.var("cmd_act")[0]], op.decode(), self.var("cmd_bang")[0],
                   self.var("cmd_arg", n).decode())

    def run_line(self, text, switch=None):
        """all the steps of a line; switch maps an operand to the menu table to use from then on"""
        self.line(text)
        out = []
        while True:
            a, r = self.step()
            if a == 1:
                return out
            if a in (2, 3):
                out.append("UNKNOWN" if a == 2 else "DENIED")     # 2: no such command, 3: it exists but needs a higher level
                continue
            out.append(r)
            if switch and r[0] == "MODULE" and r[1] in switch:
                self.setword("cmd_menu", switch[r[1]])


ok = True


def check(name, got, want):
    global ok
    good = got == want
    ok &= good
    print(("  PASS  " if good else "  FAIL  ") + name + ("" if good else f"\n        got  {got!r}\n        want {want!r}"))


def main():
    prg, labels = build()
    m = Machine(prg, labels)

    c, end, errs = m.compile(MAIN, T_MENU)
    check("compile main menu", (c, errs), (False, 0))
    names = [r[0] for r in m.records(T_MENU)]
    check("one record for each name", names, ["SB", "M", "G", "GOODBYE", "EA", "X", "HELP", "?"])
    check("record fields", m.records(T_MENU)[4], ("EA", 50, "ENTRY", "EDITACCT"))
    check("end of table address", end, T_MENU + sum(m.peek(a)[0] for a in _addrs(m, T_MENU)) + 1)
    m.compile(BOARDS, T_MENU + 0x200)
    m.compile(GLOBAL, T_GLOB)
    MENUS = {"BOARDS": T_MENU + 0x200}

    # stacking: go to the boards, list, select 1, read 1
    m.setup(T_MENU, T_GLOB, 0)
    got = m.run_line("SB;L;1;R1", switch=MENUS)
    check("SB;L;1;R1", got, [("MODULE", "BOARDS", 0, ""), ("ENTRY", "LIST", 0, ""),
                              ("SELECT", "", 0, "1"), ("ENTRY", "READ", 0, "1")])

    # access
    m.setup(T_MENU, T_GLOB, 100)
    check("EA6 for an access 100 caller", m.run_line("EA6"), [("ENTRY", "EDITACCT", 0, "6")])
    m.setup(T_MENU, T_GLOB, 10)
    check("EA6 refused below its level, the line is dropped", m.run_line("EA6;SB"), ["DENIED"])
    check("a command that exists only at a higher level is the global one if there is one",
          m.run_line("X"), [("MODULE", "PUBLIC", 0, "")])
    m.setup(T_MENU, T_GLOB, 99)
    check("the menu wins when the caller has the level", m.run_line("X"), [("ENTRY", "SECRET", 0, "")])

    # bang
    m.setup(T_MENU, T_GLOB, 0)
    check("O", m.run_line("O"), [("MODULE", "LOGOFF", 0, "")])
    check("O!", m.run_line("O!"), [("MODULE", "LOGOFF", 1, "")])
    check("OFF!", m.run_line("OFF!"), [("MODULE", "LOGOFF", 1, "")])
    check("lower case", m.run_line("off"), [("MODULE", "LOGOFF", 0, "")])
    check("PW", m.run_line("PW"), [("MODULE", "PASSWORD", 0, "")])
    check("an alias with a ?", m.run_line("?"), [("SCREEN", "HELP", 0, "")])
    check("two names, same command", m.run_line("goodbye;g"), [("SCREEN", "BYE", 0, "")] * 2)

    # exact matching only
    check("no prefix matching: OF", m.run_line("OF"), ["UNKNOWN"])
    check("no prefix matching: SBX", m.run_line("SBX"), ["UNKNOWN"])
    check("unknown", m.run_line("ZZZ;SB"), ["UNKNOWN"])
    check("the rest of a line after a bad command is dropped", m.run_line("ZZZ;SB;M"), ["UNKNOWN"])

    # the menu comes first, then the global table
    m.setup(T_MENU + 0x200, T_GLOB, 0)
    check("Q in the boards menu goes back", m.run_line("Q"), [("BACK", "", 0, "")])
    m.setup(T_MENU, T_GLOB, 0)
    check("Q in the main menu is the global one", m.run_line("Q"), [("MODULE", "QUIT", 0, "")])
    check("a global command in any menu", m.run_line("who"), [("MODULE", "WHO", 0, "")])
    m.setup(T_MENU + 0x200, T_GLOB, 0)
    check("SB does not exist in the boards menu", m.run_line("SB"), ["UNKNOWN"])
    check("P needs access 10", m.run_line("P"), ["DENIED"])
    m.setup(T_MENU + 0x200, T_GLOB, 10)
    check("P at access 10", m.run_line("P"), [("ENTRY", "POST", 0, "")])
    m.setup(0, 0, 0)
    check("no tables at all", m.run_line("SB"), ["UNKNOWN"])

    # the line
    m.setup(T_MENU + 0x200, T_GLOB, 0)
    check("spaces and empty commands", m.run_line("  who ;; pw  ; "), [("MODULE", "WHO", 0, ""), ("MODULE", "PASSWORD", 0, "")])
    check("an argument after a space", m.run_line("R 12"), [("ENTRY", "READ", 0, "12")])
    check("the argument loses its spaces at the end", m.run_line("R   12  "), [("ENTRY", "READ", 0, "12")])
    check("a text argument", m.run_line("R12 abc"), [("ENTRY", "READ", 0, "12 abc")])
    check("a bare number", m.run_line("12"), [("SELECT", "", 0, "12")])
    check("empty line", m.run_line(""), [])
    check("only spaces and ;", m.run_line("  ; ; "), [])
    check("a name that is too long", m.run_line("ABCDEFGHIJKLMNOP"), ["UNKNOWN"])
    check("an argument that is too long", m.run_line("R" + "1" * 41), ["UNKNOWN"])
    check("an argument of the longest size", m.run_line("R" + "1" * 40), [("ENTRY", "READ", 0, "1" * 40)])
    check("a stray character", m.run_line("@;R"), ["UNKNOWN"])

    # the compiler
    bad = "NOACCESS module X\nX 300 module M\nY 0 nothing\n0 0 back\nTOOLONGNAMEXXXXX 0 back\nOK 0 back\n"
    c, _, errs = m.compile(bad, T_MENU + 0x400)
    check("bad lines are counted and skipped", (c, errs, m.records(T_MENU + 0x400)), (False, 5, [("OK", 0, "BACK", "")]))
    c, _, errs = m.compile("A 0 back\r\nB 1 back\r\n\r\n; c\r\nC 2 hangup\r\n", T_MENU + 0x400)
    check("CR LF line ends", (errs, m.records(T_MENU + 0x400)), (0, [("A", 0, "BACK", ""), ("B", 1, "BACK", ""), ("C", 2, "HANGUP", "")]))
    c, _, errs = m.compile("A 0 back\rB 1 back\rC 2 hangup", T_MENU + 0x400)
    check("CR line ends, no end of line at the end", (errs, [r[0] for r in m.records(T_MENU + 0x400)]), (0, ["A", "B", "C"]))
    c, _, errs = m.compile("a,b , c  255   Entry   Go Here  ; note\n", T_MENU + 0x400)
    check("names, access 255, mixed case, an operand with a space, a comment",
          (errs, m.records(T_MENU + 0x400)),
          (0, [("A", 255, "ENTRY", "Go Here"), ("B", 255, "ENTRY", "Go Here"), ("C", 255, "ENTRY", "Go Here")]))
    c, _, errs = m.compile("", T_MENU + 0x400)
    check("an empty file is an empty table", (c, errs, m.records(T_MENU + 0x400)), (False, 0, []))
    c, _, errs = m.compile("A,B,C,D,E,F,G,H,I 0 back\nOK 0 back\n", T_MENU + 0x400)
    check("more than 8 names is a bad line", (errs, [r[0] for r in m.records(T_MENU + 0x400)]), (1, ["OK"]))

    # a table that does not fit still ends properly
    many = "".join(f"C{chr(65 + i // 26)}{chr(65 + i % 26)} 0 module MOD{i}\n" for i in range(40))
    c, _, errs = m.compile(many, 0xB000, limit=0xB0 + 1)    # one page
    recs = m.records(0xB000)
    check("a full table reports it and stays valid", (c, 0 < len(recs) < 40), (True, True))

    # the line: 254 byte line works through steps
    m.setup(T_MENU + 0x200, T_GLOB, 0)
    long_line = ";".join(["L"] * 60)
    check("a long stack", len(m.run_line(long_line)), 60)

    print("ALL PASSED" if ok else "FAILURES")
    return 0 if ok else 1


def _addrs(m, addr):
    out = []
    while m.peek(addr)[0]:
        out.append(addr)
        addr += m.peek(addr)[0]
    return out


if __name__ == "__main__":
    sys.exit(main())
