#!/usr/bin/env python3
"""Unit tests for src/mci.asm: runs the interpreter on py65 against screen files.
Usage: tests/mcisim.py [SysText-folder]   (default: tests/systext if present)"""
import os, re, subprocess, sys

from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sim

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SENT = 0xFFF0
ST = dict(IDLE=0, RUN=1, KEY=2, YN=3, WAIT=4, DONE=5, PF=6, FILE=7)
ANSI, PET, ASCII = 1, 2, 0


def build():
    os.makedirs(os.path.join(ROOT, "build"), exist_ok=True)
    prg = os.path.join(ROOT, "build", "mcitest.prg")
    lab = os.path.join(ROOT, "build", "mcitest.lab")
    subprocess.check_call(["64tass", "-C", "-B", "-Wall", "-o", prg, "-l", lab,
                           os.path.join(ROOT, "tests", "mcitest.asm")], stdout=subprocess.DEVNULL)
    labels = {}
    for line in open(lab):
        m = re.match(r"(\S+)\s*=\s*\$([0-9a-fA-F]+)", line)
        if m:
            labels[m.group(1)] = int(m.group(2), 16)
    return prg, labels


class Box:
    vfs = {}
    def __init__(self):
        self.vfs_ = {}
        prg, self.L = build()
        mem = ObservableMemory()
        self.m = MPU(memory=mem)
        self.mem = mem
        d = open(prg, "rb").read()
        a = d[0] | (d[1] << 8)
        for i, b in enumerate(d[2:]):
            mem[a + i] = b
        self.clock = 0
        self.uci = sim.Uci()
        sim.seed_dos(self.uci, {})
        mem.subscribe_to_read(range(sim.CTRL, sim.SDAT + 1), lambda a: self.uci.read(a))
        mem.subscribe_to_write(range(sim.CTRL, sim.SDAT + 1), lambda a, v: self.uci.write(a, v))

    SYS = "/FLASH/U64BBS/SYSTEM/MODULES/TEST/"

    @property
    def vfs(self):
        return self.vfs_

    @vfs.setter
    def vfs(self, files):
        """the files of the test module folder on the mock DOS target"""
        self.vfs_ = files
        for k in [k for k in self.uci.files if k.startswith(self.SYS)]:
            del self.uci.files[k]
        self.uci.dirs.update(["/FLASH/U64BBS/SYSTEM", "/FLASH/U64BBS/SYSTEM/MODULES", self.SYS.rstrip("/")])
        for name, data in files.items():
            self.uci.files[self.SYS + name.decode()] = bytearray(data)

    @property
    def opens(self):
        return sum(1 for c in self.uci.log if len(c) > 1 and c[0] == 1 and c[1] == 2)

    @opens.setter
    def opens(self, v):
        self.uci.log.clear()

    def call(self, name, a=0, x=0, y=0, limit=5_000_000):
        m, mem = self.m, self.mem
        m.a, m.x, m.y = a, x, y
        m.sp = 0xF0
        ret = SENT - 1
        mem[0x1F1] = ret & 255
        mem[0x1F2] = ret >> 8
        m.sp = 0xF0
        m.pc = self.L[name]
        for _ in range(limit):
            if m.pc == SENT:
                return
            if m.pc == 0xFFDE:                      # RDTIM
                self.clock += 7
                m.a, m.x, m.y = self.clock & 255, (self.clock >> 8) & 255, 0
                m.sp = (m.sp + 1) & 255
                lo = mem[0x100 + m.sp]; m.sp = (m.sp + 1) & 255
                hi = mem[0x100 + m.sp]
                m.pc = ((hi << 8) | lo) + 1
                continue
            m.step()
        raise RuntimeError("call did not return: " + name)

    def var(self, name, node=0):
        return self.mem[self.L[name] + node]

    def setvar(self, name, node, v):
        self.mem[self.L[name] + node] = v

    def feed_keys(self, node, data):
        """put typed characters into the node's input ring (as mux.asm would)"""
        page = self.L["RING_HI"] + node
        t = self.mem[self.L["ring_tail"] + node]
        for b in data:
            self.mem[page * 256 + t] = b
            t = (t + 1) & 255
        self.mem[self.L["ring_tail"] + node] = t

    def load_screen(self, data, at=0x4000):
        for i, b in enumerate(data):
            self.mem[at + i] = b
        self.mem[at + len(data)] = 0
        self.mem[self.L["ms_lo"]] = at & 255
        self.mem[self.L["ms_hi"]] = at >> 8
        self.mem[self.L["ms_len_lo"]] = len(data) & 255
        self.mem[self.L["ms_len_hi"]] = len(data) >> 8

    def run_screen(self, data, term, answers=b"", node=1, max_passes=400, flags=0):
        """runs a screen to the end (or until it needs an answer that is not left);
        returns (bytes out, final state, passes)"""
        self.load_screen(data)
        self.mem[self.L["ring_head"] + node] = 0
        self.mem[self.L["ring_tail"] + node] = 0
        self.call("mci_start", x=node)
        self.call("mci_term_set", a=term, x=node)
        if flags:
            self.mem[self.L["mc_flags"] + node] |= flags     # (the board sets 128 for the sections of a MODULE.TXT)
        keys = bytearray(answers)
        out = bytearray()
        for p in range(max_passes):
            self.call("mci_run", x=node)
            n = self.var("mc_olen", node)
            base = (self.L["OBUF_HI"] + node) * 256
            out += bytes(self.mem[base + i] for i in range(n))
            self.setvar("mc_olen", node, 0)
            st = self.var("mc_state", node)
            if st == ST["DONE"]:
                return bytes(out), st, p + 1
            if st in (ST["KEY"], ST["YN"]):
                if not keys:
                    return bytes(out), st, p + 1
                self.feed_keys(node, bytes([keys.pop(0)]))
            elif st == ST["WAIT"]:
                self.clock += 300                   # time passes
            elif st in (ST["PF"], ST["FILE"]):
                self.setvar("mc_state", node, ST["RUN"])    # {#0 NAME}: the board runs the PFile; the screen goes on when it leaves
        return bytes(out), self.var("mc_state", node), max_passes


def strip_ansi(b):
    return re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", b)


def line_widths_ansi(b):
    t = strip_ansi(b).replace(b"\r\n", b"\n").replace(b"\r", b"\n")
    return [len(l) for l in t.split(b"\n")]


def check(name, cond, detail=""):
    print(("  PASS  " if cond else "  FAIL  ") + name + (("  " + str(detail)) if detail and not cond else ""))
    return bool(cond)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "tests", "systext")
    ok = True
    box = Box()

    print("display codes")
    out, st, _ = box.run_screen(b"\x19f1\x19c6Hello\x19n2\x19c1red\x19q1", ANSI)
    ok &= check("ANSI: clear, color, text, newlines, reset",
                out == b"\x1b[2J\x1b[H\x1b[22;36mHello\r\n\r\n\x1b[22;31mred\x1b[0m", out)
    ok &= check("finishes in DONE", st == ST["DONE"])
    out, st, _ = box.run_screen(b"a\x1b[3;3H\x19cfX\x19P3ab\x19q1\x1b[?25lz", ANSI)
    ok &= check("raw ESC sequences pass through; print direction down", out.startswith(b"a\x1b[3;3H") and b"\x1b[B\x1b[D" in out and out.endswith(b"\x1b[?25lz"), out)
    out, st, _ = box.run_screen(b"\x19f1\x19c6Hello World\x19n1\x19z2x\x19z0", PET)
    ok &= check("PETSCII: clear, color, letters swapped to PETSCII, light shade bar via reverse for background",
                out == bytes([0x93, 0x9F]) + bytes([0xC8, 0x45, 0x4C, 0x4C, 0x4F, 0x20, 0xD7, 0x4F, 0x52, 0x4C, 0x44, 0x0D, 0x99, 0x12, 0x58, 0x92, 0x9F]), out.hex())
    out, st, _ = box.run_screen(b"a\x11c1}b\x11n2}c\x11h2}", ASCII)
    ok &= check("brace form, ASCII drops colors", out == b"ab\r\n\r\nc\x08\x08", out)
    print("text form (MODULE.TXT): \\ and { } as ^Y and ^Q, doubled they are the character")
    t = b"a\\\\b{{c}\\n1d\\c6e{c1}f"
    out, st, _ = box.run_screen(t, ANSI, flags=128)
    ok &= check("text form: \\\\ and {{ are characters, \\n1 a newline, \\c6 and {c1} colors", out == b"a\\b{c}\r\nd\x1b[22;36me\x1b[22;31mf", out)
    out, st, _ = box.run_screen(t, ANSI)
    ok &= check("without the flag (every file but MODULE.TXT) the same text is printed as it is", out == t, out)
    out, st, _ = box.run_screen(b"a\x19c6b\x11c1}c\\d", ANSI, flags=128)
    ok &= check("text form: the control codes still work, a lone \\ at the end does nothing harmful", out.startswith(b"a\x1b[22;36mb\x1b[22;31mc"), out)
    out, st, _ = box.run_screen(b"abcdefg \\c6hijkl {{mn \\\\op", ANSI, flags=128 | 0)
    ok &= check("text form: word wrap counts the characters, not the commands", b"\r\n" not in out, out)
    out, st, _ = box.run_screen(b"{@1}a\\b{{c", ANSI, flags=128)
    ok &= check("text form: {@1} still prints everything as it is", out == b"a\\b{{c", out)
    out, st, _ = box.run_screen(b"\x19k112\x19k0" + b"3", PET)
    ok &= check("kolorific on PETSCII: K1 starts at white then red, K0 stops it", out == bytes([0x05, 0x31, 0x1C, 0x32]) + b"3", out.hex())
    out, st, _ = box.run_screen(b"\x19ko12\x11kj}9", PET)
    ok &= check("kolorific: Ko starts at light gray and wraps to 1 (black skipped); the brace form takes Kj", out == bytes([0x9B, 0x31, 0x05, 0x32, 0x96, 0x39]), out.hex())
    out, st, _ = box.run_screen(b"\x19k11 2", PET)
    ok &= check("kolorific: a space takes its turn in the colors", out == bytes([0x05, 0x31, 0x20, 0x1C, 0x32]) or out == bytes([0x05, 0x31, 0x20, 0x9F, 0x32]), out.hex())
    out, st, _ = box.run_screen(b"\x19k112\x19k03", ANSI)
    ok &= check("kolorific on ANSI: its own colors, off again with K0", out == b"\x1b[1;37m1\x1b[22;31m2" + b"3", out)
    out, st, _ = box.run_screen(b"\x19k112", ASCII)
    ok &= check("kolorific on ASCII prints no color", out == b"12", out)
    out, st, _ = box.run_screen(b"x\x11.10}y", ASCII)
    ok &= check("tab to column", out == b"x" + b" " * 9 + b"y", out)

    print("word wrap and indentation")
    txt = b"Base       \x19:2" + b"The public message base and discussion area for everyone who calls" + b"\x19:0\n"
    out, st, _ = box.run_screen(txt, PET)
    lines = [l for l in out.split(b"\r") if l]
    ok &= check("PET: wrapped lines fit in 39 columns", all(len(l) <= 39 for l in lines), [len(l) for l in lines])
    ok &= check("PET: continuation lines are indented to the description column",
                len(lines) > 1 and lines[1].startswith(b" " * 11) and not lines[1].startswith(b" " * 12), lines)
    out, st, _ = box.run_screen(b"\x11@2}" + b"word " * 30 + b"\n", ASCII)
    ok &= check("@2 turns wrapping off", max(line_widths_ansi(out)) > 79, line_widths_ansi(out))

    print("script tier")
    out, st, _ = box.run_screen(b"Q? \x19?1\x11t70 #0}\x11je 10}yes-path\n\x11ja 11}\x11" + b"10}no-path\n\x11" + b"11}end", ASCII, answers=b"n")
    ok &= check("answer n -> jumps to label 10", b"no-path" in out and b"yes-path" not in out and out.count(b"No") == 1, out)
    out, st, _ = box.run_screen(b"Q? \x19?1\x11t70 #0}\x11je 10}yes-path\n\x11ja 11}\x11" + b"10}no-path\n\x11" + b"11}end", ASCII, answers=b"y")
    ok &= check("answer y -> falls through, then jumps over label 10", b"yes-path" in out and b"no-path" not in out and out.endswith(b"end"), out)
    out, st, _ = box.run_screen(b"Q? \x19?0\x11t70 #0}\x11je 5}Z\x11" + b"5}done", ASCII, answers=b"\r")
    ok &= check("ENTER takes the default (?0 = no)", b"No" in out and out.endswith(b"done") and b"Z" not in out, out)
    out, st, _ = box.run_screen(b"press: \x19g0\x11v70}.\x11t70 #X}\x11je 3}no\x11" + b"3}", ASCII, answers=b"x")
    ok &= check("G stores the key, V shows it, T compares without case", out == b"press: x.", out)
    out, st, _ = box.run_screen(b"a\x11ja 99}b", ASCII)
    ok &= check("a jump to a missing label ends the screen", st == ST["DONE"] and out == b"a", out)
    out, st, _ = box.run_screen(b"a\x19w1b", ASCII)
    ok &= check("W waits and then continues", out == b"ab" and st == ST["DONE"], out)
    out, st, _ = box.run_screen(b"a\x19g0b", ASCII)
    ok &= check("G with no key is left waiting", st == ST["KEY"] and out == b"a", st)

    print("built-in variables")
    n = 1
    box.load_screen(b"")
    for nm, v in (("bi_area_lo", 7), ("bi_area_hi", 0), ("bi_item_lo", 12), ("bi_item_hi", 0)):
        box.setvar(nm, n, v)
    for i, b in enumerate(b"General\0"):
        box.mem[box.L["bi_name"] + n * 17 + i] = b
    out, st, _ = box.run_screen(b"(\x11v48}) \x11v49} #\x11v81}", ASCII)
    ok &= check("v48 number, v49 name, v81 item", out == b"(7) General #12", out)

    for i, b in enumerate(b"Zed\0"):
        box.mem[box.L["bi_handle"] + n * 17 + i] = b
    for i, b in enumerate(b"Zed Smith\0"):
        box.mem[box.L["bi_real"] + n * 17 + i] = b
    box.setvar("bi_acct_lo", n, 3)
    box.setvar("bi_acct_hi", n, 1)
    out, st, _ = box.run_screen(b"\x11v1} / \x11v2} / \x11v11}", ASCII)
    ok &= check("v1 handle, v2 real name, v11 account", out == b"Zed / Zed Smith / 259", out)

    print("screen loader and cache")
    box.call("dos_init")
    for i, b in enumerate(b"TEST"):
        box.mem[box.L["sc_dir"] + i] = b
    box.mem[box.L["sc_dlen2"]] = 4

    def get(name):
        for i in range(16):
            box.mem[box.L["sc_name"] + i] = 0
        for i, b in enumerate(name):
            box.mem[box.L["sc_name"] + i] = b
        box.mem[box.L["sc_nlen"]] = len(name)
        box.call("scr_get")
        return box.m.p & 1
    box.vfs = {b"MAIN": b"Hello\x19n1World", b"SECOND": b"two", b"EMPTY": b"", b"BIG": b"x" * 30000}
    box.call("scr_init")
    box.opens = 0
    c = get(b"MAIN")
    ok &= check("load a screen from disk", c == 0 and box.opens == 1, (c, box.opens))
    box.load_screen  # (interpreter inputs were set by scr_get)
    box.call("mci_start", x=1)
    box.call("mci_term_set", a=ASCII, x=1)
    box.call("mci_run", x=1)
    n = box.var("mc_olen", 1)
    got = bytes(box.mem[(box.L["OBUF_HI"] + 1) * 256 + i] for i in range(n))
    ok &= check("the loaded screen runs", got == b"Hello\r\nWorld", got)
    c = get(b"MAIN")
    ok &= check("second request is served from the cache", c == 0 and box.opens == 1, (c, box.opens))
    c = get(b"SECOND")
    ok &= check("another file gets its own entry", c == 0 and box.opens == 2)
    c = get(b"MAIN")
    ok &= check("first one is still cached", c == 0 and box.opens == 2)
    c = get(b"NOSUCH")
    ok &= check("missing file reports an error", c == 1)
    c = get(b"EMPTY")
    ok &= check("empty file reports an error", c == 1)
    c = get(b"BIG")
    ok &= check("file that does not fit reports an error, cache stays usable", c == 1 and get(b"SECOND") == 0)
    box.call("scr_init")
    o = box.opens
    get(b"MAIN")
    ok &= check("reload (scr_init) empties the cache", box.opens == o + 1)

    # LOCAL beats SYSTEM: a file of the same name in LOCAL/MODULES/<module> is the one that is read
    box.uci.dirs.update(["/FLASH/U64BBS/LOCAL", "/FLASH/U64BBS/LOCAL/MODULES", "/FLASH/U64BBS/LOCAL/MODULES/TEST"])
    box.uci.files["/FLASH/U64BBS/LOCAL/MODULES/TEST/MAIN"] = bytearray(b"mine")
    box.call("scr_init")
    c = get(b"MAIN")
    base = box.mem[box.L["ms_lo"]] | (box.mem[box.L["ms_hi"]] << 8)
    n = box.mem[box.L["ms_len_lo"]] | (box.mem[box.L["ms_len_hi"]] << 8)
    got = bytes(box.mem[base + i] for i in range(n))
    ok &= check("a file in LOCAL hides the one in SYSTEM", c == 0 and got == b"mine", (c, got))
    c = get(b"SECOND")
    n = box.mem[box.L["ms_len_lo"]] | (box.mem[box.L["ms_len_hi"]] << 8)
    ok &= check("a file only in SYSTEM is still found", c == 0 and n == 3, (c, n))

    print("buffering: a screen bigger than one buffer arrives in pieces, nothing lost")
    big = (b"0123456789 " * 40) + b"\n"
    out, st, passes = box.run_screen(big, ASCII)
    ok &= check("long text complete over several passes",
                strip_ansi(out).replace(b"\r\n", b" ").split() == big.split(), (passes, len(out)))
    ok &= check("it took several passes", passes > 2, passes)

    if os.path.isdir(root):
        print(f"real C-Net screens from {root}")
        main_path = os.path.join(root, "menu", "main")
        data = open(main_path, "rb").read()
        out, st, _ = box.run_screen(data, ANSI, answers=b"n")
        txt = strip_ansi(out).decode("latin1")
        ok &= check("menu/main: answering No at the first prompt ends after page 1",
                    "Places to go from the Main command prompt:" in txt and "Additional commands" not in txt and st == ST["DONE"], txt[-120:])
        out, st, _ = box.run_screen(data, ANSI, answers=b"yyyn")
        txt = strip_ansi(out).decode("latin1")
        ok &= check("menu/main: Yes, Yes, Yes shows pages 2-4",
                    all(s in txt for s in ("Additional commands available", "Ways to communicate", "Other miscellaneous commands")), txt[-120:])
        out, st, _ = box.run_screen(data, PET, answers=b"n")
        lines = [l for l in out.replace(b"\x93", b"").split(b"\r")]
        vis = [re.sub(rb"[\x05\x1c\x1e\x1f\x81\x90\x96-\x9f\x12\x92]", b"", l) for l in lines]
        ok &= check("menu/main on a 40 column PETSCII terminal: no line longer than 39",
                    max(len(l) for l in vis) <= 39, max(len(l) for l in vis))
        # every file in the folder: runs to the end or waits, never hangs, never overruns the width
        bad = []
        files = 0
        for dp, _, fs in os.walk(root):
            for f in fs:
                p = os.path.join(dp, f)
                d = open(p, "rb").read()
                if len(d) > 24000 or d.count(b"\x1b[") > 20:
                    continue                          # ANSI art is shown raw, not wrapped
                files += 1
                for term in (ANSI, PET):
                    out, st, passes = box.run_screen(d, term, answers=b"y" * 60 + b"n" * 5, max_passes=300)
                    if passes >= 300:
                        bad.append((p, term, "did not finish"))
                        continue
                    if term == PET:
                        v = re.sub(rb"[\x05\x1c\x1e\x1f\x81\x90\x96-\x9f\x12\x92\x93\x13]", b"", out)
                        w = max((len(l) for l in v.split(b"\r")), default=0)
                        if w > 40 and b"\x11@2" not in d and b"\x19@2" not in d and "vde" not in p:
                            bad.append((p, term, f"width {w}"))
        ok &= check(f"{files} screens run on ANSI and PETSCII without hanging, none overruns 40 columns on PETSCII", not bad, bad[:5])
    print("ALL PASSED" if ok else "FAILURES")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
