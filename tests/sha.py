#!/usr/bin/env python3
"""Checks src/sha256.asm against hashlib on a 6502 simulator (py65).

Usage: tests/sha.py     (needs py65 and 64tass)
"""
import hashlib
import os
import random
import re
import subprocess
import sys

from py65.devices.mpu6502 import MPU

HERE = os.path.dirname(os.path.abspath(__file__))


def build():
    prg, lbl = "/tmp/shatest.prg", "/tmp/shatest.lbl"
    subprocess.run(["64tass", "-a", "-l", lbl, "-o", prg, os.path.join(HERE, "shatest.asm")], check=True, capture_output=True)
    labels = {}
    for line in open(lbl):
        m = re.match(r"(\w+)\s*=\s*\$?([0-9a-fA-F]+)", line)
        if m:
            labels[m.group(1)] = int(m.group(2), 16) if "$" in line else int(m.group(2))
    return prg, labels


def run(prg, labels, msg):
    mpu = MPU()
    data = open(prg, "rb").read()
    base = data[0] | (data[1] << 8)
    mpu.memory[base:base + len(data) - 2] = list(data[2:])
    for i, b in enumerate(msg):
        mpu.memory[labels["sh_in"] + i] = b
    mpu.memory[labels["sh_n"]] = len(msg)
    mpu.memory[0x1F0] = 0xFE            # return to $FFFF
    mpu.memory[0x1F1] = 0xFF
    mpu.sp = 0xEF
    mpu.pc = labels["sha256_one"]
    steps = cycles = 0
    while mpu.pc != 0xFFFF:
        mpu.step()
        steps += 1
        if steps > 5_000_000:
            raise RuntimeError("did not finish")
    return bytes(mpu.memory[labels["sh_out"]:labels["sh_out"] + 32]), mpu.processorCycles


def main():
    prg, labels = build()
    random.seed(7)
    cases = [b"", b"a", b"abc", b"message digest", b"x" * 55, b"x" * 54, bytes(range(32)),
             hashlib.sha256(b"abc").digest(), b"salt1234password"]
    cases += [bytes(random.randrange(256) for _ in range(n)) for n in (1, 7, 8, 31, 32, 40, 55)]
    ok = True
    worst = 0
    for m in cases:
        got, cyc = run(prg, labels, m)
        worst = max(worst, cyc)
        want = hashlib.sha256(m).digest()
        good = got == want
        ok &= good
        print(("  PASS  " if good else "  FAIL  ") + f"len {len(m):2d}  {want.hex()[:16]}" + ("" if good else f" got {got.hex()[:16]}"))
    print(f"slowest: {worst} cycles = {worst / 985248:.2f} s at 1 MHz (PAL)")
    print("ALL PASSED" if ok else "FAILURES")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
