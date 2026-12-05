#!/usr/bin/env python3
"""lz4sim.py - runs src/lz4.asm (the installer's decoder) on a 6502 simulator against
scripts/mkpak.py's compressor, for every file in the repo that is not too big."""
import os, re, subprocess, sys
from py65.devices.mpu6502 import MPU
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import mkpak
tass = next((t for t in ("tools/64tass", "64tass") if subprocess.call(["which", t.split("/")[-1]] if "/" not in t else ["test", "-x", os.path.join(ROOT, t)], stdout=subprocess.DEVNULL) == 0), "64tass")
subprocess.check_call([tass, "-C", "-B", "-o", "/tmp/lz4test.prg", "-l", "/tmp/lz4test.lbl", os.path.join(ROOT, "tests", "lz4test.asm")])
lbl = dict((m.group(1), int(m.group(2), 16)) for m in re.finditer(r"^(\w+)\s*=\s*\$([0-9a-fA-F]+)", open("/tmp/lz4test.lbl").read(), re.M))
prg = open("/tmp/lz4test.prg", "rb").read()
n = bad = 0
paths = []
for dp, dn, fn in os.walk(ROOT):
    if ".git" in dp or "__pycache__" in dp or "/build" in dp.replace(os.sep, "/") or "/release" in dp.replace(os.sep, "/"):
        continue
    for f in fn:
        paths.append(os.path.join(dp, f))
for p in paths:
    data = open(p, "rb").read()
    if len(data) > 12000 and not p.endswith("U64BBS.prg"):
        continue
    z = mkpak.lz4_block(data)
    m = MPU()
    mem = m.memory
    for i, b in enumerate(prg[2:]):
        mem[0x800 + i] = b
    SRC, DST = 0x3000, 0x8000
    for i, b in enumerate(z):
        mem[SRC + i] = b
    for name, val in (("lz4_src", SRC), ("lz4_end", SRC + len(z)), ("lz4_dst", DST)):
        a = lbl[name]
        mem[a], mem[a + 1] = val & 255, val >> 8
    m.pc = lbl["lz4"]
    m.sp = 0xFD
    mem[0x1FF], mem[0x1FE] = 0x07, 0xFF          # the rts at the end lands on $0800
    steps = 0
    while m.pc != 0x0800 and steps < 3000000:
        m.step()
        steps += 1
    got = bytes(mem[DST + i] for i in range(len(data)))
    end = mem[lbl["lz4_dst"]] | (mem[lbl["lz4_dst"] + 1] << 8)
    n += 1
    if got != data or end != DST + len(data):
        bad += 1
        print("FAIL", os.path.relpath(p, ROOT), len(data), len(z))
print("%d files, %d failed" % (n, bad))
sys.exit(1 if bad else 0)
