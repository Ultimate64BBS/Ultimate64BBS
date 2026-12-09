#!/usr/bin/env python3
"""Tests examples/pfadm.asm (the area editor) on py65 with the board's services faked."""
import os, subprocess, sys
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PF = "/tmp/pfadm_test.pf"
subprocess.check_call(["64tass", "-b", "-C", "-B", "-I", os.path.join(ROOT, "sdk"), "-o", PF,
                       os.path.join(ROOT, "examples", "pfadm.asm")], stdout=subprocess.DEVNULL)
code = open(PF, "rb").read()
TB, SCR, STATE, NAMEP = 0x7600, 0xB500, 0xCB00, 0xC000


class Box:
    def __init__(self, files, mods, area=b"ANSIGAME"):
        self.mem = ObservableMemory()
        self.m = MPU(memory=self.mem)
        for i, b in enumerate(code):
            self.mem[0xE000 + i] = b
        for i in range(256):
            self.mem[STATE + i] = 0
        self.files, self.mods, self.out, self.written = dict(files), set(mods), b"", 0
        for i, b in enumerate(area + b"\0"):
            self.mem[NAMEP + i] = b

    def cstr(self, addr):
        s = b""
        while self.mem[addr]:
            s += bytes([self.mem[addr]]); addr += 1
        return s

    def call(self, entry, a=0, y=0):
        m = self.m
        m.a, m.y, m.x, m.sp = a, y, 0, 0xFD
        # return to a trap address
        ret = 0xFFF0
        m.memory[0x1FF] = (ret - 1) >> 8
        m.memory[0x1FE] = (ret - 1) & 0xFF
        m.pc = entry
        for _ in range(3_000_000):
            if m.pc == ret:
                return m.a
            pc = m.pc
            if 0xFC00 <= pc < 0xFC00 + 72 and (pc - 0xFC00) % 3 == 0:
                self.service((pc - 0xFC00) // 3)
                lo = m.memory[0x100 + m.sp + 1]; hi = m.memory[0x100 + m.sp + 2]
                m.sp += 2
                m.pc = ((hi << 8) | lo) + 1
                continue
            m.step()
        raise RuntimeError("hang at %04x" % m.pc)

    def service(self, n):
        m = self.m
        ay = m.a | (m.y << 8)
        carry = 0
        if n == 0:
            self.out += bytes([m.a])
        elif n in (1, 2):
            self.out += self.cstr(ay)
        elif n == 15:                       # api_term
            m.a, m.x = getattr(self, "term", 0), 40
        elif n == 17:
            m.a, m.x, m.y = 1, NAMEP & 255, NAMEP >> 8
        elif n == 18:
            name = self.cstr(SCR).decode()
            if name in self.files:
                t = self.files[name]
            else:
                t, carry = b"", 1
            for i, b in enumerate(t + b"\0"):
                self.mem[TB + i] = b
            m.a, m.y = TB & 255, TB >> 8
        elif n == 19:
            name = self.cstr(SCR).decode()
            self.files[name] = self.cstr(ay)
            self.written += 1
        elif n == 20:
            carry = 0 if self.cstr(ay).decode() in self.mods else 1
        elif n == 21:                       # api_files: the folders below the folder named in PF_SCRATCH
            path = self.cstr(SCR).decode()
            names = getattr(self, "folders", {}).get(path)
            if not names:
                carry = 1
            else:
                t = b"".join(x.encode() + b"\0" for x in names) + b"\0"
                for i, b in enumerate(t):
                    self.mem[TB + i] = b
                m.a, m.y, m.x = TB & 255, TB >> 8, len(names)
                self.asked = (path, m.x)
        m.p = (m.p & ~1) | carry

    def enter(self, arg):
        for i, b in enumerate(arg.encode() + b"\0"):
            self.mem[0xC100 + i] = b
        return self.call(0xE008, 0x00, 0xC1)

    def line(self, text):
        for i, b in enumerate(text.encode() + b"\0"):
            self.mem[0xC200 + i] = b
        return self.call(0xE00B, 0x00, 0xC2)

    def text(self):
        import re
        return re.sub(rb"\x19..", b"", self.out).decode("latin1")


ok = True
def check(name, cond, detail=""):
    global ok
    print(("  PASS  " if cond else "  FAIL  ") + name + ("" if cond else "  " + str(detail)))
    ok &= bool(cond)

L = lambda *items: b"".join(i.encode() + b"\r\n" for i in items)
base = L("TITLE  9  title (1) ANSI Games", "ITEM  1  pfile MINES Minesweeper", "ITEM  1  pfile ZORK Adventure", "ITEM  2  pfile ALPHA Aardvark Run")

# the folder list at the Add-on folder prompt
b = Box({"ANSIGAME.LST": base}, {"NEWGAME"}); b.folders = {"LOCAL/MODULES/PFILES": ["NEWGAME", "OTHER"]}
b.enter("A")
check("A lists the add-on folders before it asks", "Folders: NEWGAME OTHER " in b.text() and b.text().index("Folders") < b.text().index("Add-on folder"), b.text())
b = Box({"ANSIGAME.LST": base}, {"NEWGAME"}); b.enter("A")
check("no folders: no list, the question is the same", "Folders" not in b.text() and "Add-on folder" in b.text(), b.text())
b = Box({"ANSIGAME.LST": base}, set()); b.folders = {"LOCAL/MODULES/PFILES": ["MAIN", "XYZ"]}; b.enter("AL")
check("AL lists the PFile folders", "Folders: MAIN XYZ " in b.text() and "Directory name" in b.text(), b.text())

# A: add
b = Box({"ANSIGAME.LST": base}, {"NEWGAME"})
r = b.enter("A"); check("A asks for the folder and stays", r == 0 and "Add-on folder" in b.text(), b.text())
r = b.line("nosuch"); check("a missing folder is refused", r == 1 and "no such add-on" in b.text(), b.text())
b = Box({"ANSIGAME.LST": base}, {"NEWGAME"})
b.enter("A"); b.line("newgame"); b.line("The New Game"); r = b.line("3")
t = b.files["ANSIGAME.LST"]
check("A adds the entry", r == 1 and t.endswith(b"ITEM  3  pfile NEWGAME The New Game\r\n"), t)
check("the old lines are kept", t.startswith(base), t)

# add to a list without final line break
b = Box({"ANSIGAME.LST": base[:-2]}, {"G"})
b.enter("A"); b.line("g"); b.line(""); b.line("")
check("a line break is added, the description is the name, the level 1", b.files["ANSIGAME.LST"].endswith(b"Aardvark Run\r\nITEM  1  pfile G G\r\n"), b.files["ANSIGAME.LST"])

# K
b = Box({"ANSIGAME.LST": base}, set())
r = b.enter("K 2"); t = b.files["ANSIGAME.LST"]
check("K removes entry 2", r == 1 and t == L("TITLE  9  title (1) ANSI Games", "ITEM  1  pfile MINES Minesweeper", "ITEM  2  pfile ALPHA Aardvark Run"), t)
check("K says what it removed", "Adventure" in b.text(), b.text())
b = Box({"ANSIGAME.LST": base}, set()); b.enter("K 9")
check("K with a bad number changes nothing", b.written == 0 and "No such item" in b.text(), b.text())

# ML
b = Box({"ANSIGAME.LST": base}, set()); b.enter("ML 3 1"); t = b.files["ANSIGAME.LST"]
check("ML 3 1 moves to the top", t == L("TITLE  9  title (1) ANSI Games", "ITEM  2  pfile ALPHA Aardvark Run", "ITEM  1  pfile MINES Minesweeper", "ITEM  1  pfile ZORK Adventure"), t)
b = Box({"ANSIGAME.LST": base}, set()); b.enter("ML 1 3"); t = b.files["ANSIGAME.LST"]
check("ML 1 3 moves to the end", t == L("TITLE  9  title (1) ANSI Games", "ITEM  1  pfile ZORK Adventure", "ITEM  2  pfile ALPHA Aardvark Run", "ITEM  1  pfile MINES Minesweeper"), t)
b = Box({"ANSIGAME.LST": base}, set()); b.enter("ML 1 2"); t = b.files["ANSIGAME.LST"]
check("ML 1 2 swaps", t == L("TITLE  9  title (1) ANSI Games", "ITEM  1  pfile ZORK Adventure", "ITEM  1  pfile MINES Minesweeper", "ITEM  2  pfile ALPHA Aardvark Run"), t)

# X
b = Box({"ANSIGAME.LST": base}, set()); b.enter("X"); t = b.files["ANSIGAME.LST"]
check("X alphabetizes by description", t == L("TITLE  9  title (1) ANSI Games", "ITEM  2  pfile ALPHA Aardvark Run", "ITEM  1  pfile ZORK Adventure", "ITEM  1  pfile MINES Minesweeper"), t)

# AT
b = Box({"ANSIGAME.LST": base}, set())
r = b.enter("AT 1"); check("AT shows the table: the entry, its description and level, the numbered items", r == 0 and "Minesweeper" in b.text() and "1) Folder" in b.text() and "MINES" in b.text() and "2) Title" in b.text() and "3) Level" in b.text() and "to continue." in b.text(), b.text())
b.line("2"); b.line("Mine Sweeper"); b.line("3"); b.line("2"); r = b.line(""); t = b.files["ANSIGAME.LST"]
check("AT changes description and level", r == 1 and t == L("TITLE  9  title (1) ANSI Games", "ITEM  2  pfile MINES Mine Sweeper", "ITEM  1  pfile ZORK Adventure", "ITEM  2  pfile ALPHA Aardvark Run"), t)
b = Box({"ANSIGAME.LST": base}, set()); b.enter("AT 2"); b.line("")
check("AT with Enter changes nothing", b.files["ANSIGAME.LST"] == base, b.files["ANSIGAME.LST"])

b = Box({"ANSIGAME.LST": base}, {"CGFX"}); b.enter("AT 1"); b.line("1"); b.line("nothere"); b.line("1"); b.line("cgfx"); r = b.line(""); t = b.files["ANSIGAME.LST"]
check("AT changes the folder to an add-on that exists, and refuses one that does not", r == 1 and b"ITEM  1  pfile CGFX Minesweeper" in t and "no such add-on" in b.text(), t)

b = Box({"ANSIGAME.LST": base}, {"CGFX"}); b.term = 2; b.enter("AT 1"); t = b.out
check("AT shows the folder and description in the PETSCII letters", b"\xcd\xc9\xce\xc5\xd3" in t and b"\xcdINESWEEPER" in t, t)
b = Box({"ANSIGAME.LST": base}, set()); b.term = 2; b.folders = {"LOCAL/MODULES/PFILES": ["LOGON", "MAIN", "PF"]}; b.enter("AL"); t = b.out
check("AL lists the folders once, in the PETSCII letters", t.count(b"\xcc\xcf\xc7\xcf\xce") == 1 and b"\xcd\xc1\xc9\xce" in t and b"\xd0\xc6" in t, t)

# AL
b = Box({"ANSIGAME.LST": base}, set())
b.enter("AL"); b.line("cgfx"); r = b.line("CGFX Games")
check("AL writes the new list", b.files.get("CGFX.LST") == L("TITLE  9  title (4) CGFX Games"), b.files.get("CGFX.LST"))
check("AL adds the entry to the parent", b.files["ANSIGAME.LST"].endswith(b"ITEM  1  area CGFX CGFX Games\r\n") and r == 1, b.files["ANSIGAME.LST"])
b = Box({"ANSIGAME.LST": base, "CGFX.LST": b"x"}, set()); b.enter("AL"); b.line("cgfx"); r = b.line("Again")
check("AL takes a list that is there already into the list, and leaves its file alone", r == 1 and b.files["CGFX.LST"] == b"x" and b.files["ANSIGAME.LST"].endswith(b"ITEM  1  area CGFX Again\r\n"), b.files)
b = Box({"ANSIGAME.LST": base}, {"MINES"}); b.enter("AL"); r = b.line("mines")
check("AL refuses the name of a PFile", r == 1 and "in use" in b.text(), b.text())
b = Box({"ANSIGAME.LST": base}, {"MINES"}); b.enter("AL"); r = b.line("mines")
check("AL refuses the name of an add-on", r == 1 and "in use" in b.text(), b.text())

# empty list
b = Box({}, {"G"}); b.enter("A"); b.line("g"); b.line("Game"); b.line("1")
check("A on a list that is not there", b.files["ANSIGAME.LST"] == L("ITEM  1  pfile G Game"), b.files.get("ANSIGAME.LST"))
print("ALL PASSED" if ok else "SOME FAILED")
sys.exit(0 if ok else 1)
