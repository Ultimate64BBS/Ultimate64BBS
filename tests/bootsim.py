#!/usr/bin/env python3
"""Tests the boot ROM (src/boot.asm): the machine starts at its reset vector, sets the hardware up, reads
/FLASH/U64BBS.PRG through the mock UCI DOS target (in blocks), and jumps to $080D."""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory
from sim import ROOT, Uci, check, CTRL, SDAT

ROM = os.path.join(ROOT, "build", "u64bbs_kernal.bin")


def assemble():
    tass = os.environ.get("TASS") or "64tass"
    os.makedirs(os.path.dirname(ROM), exist_ok=True)       # (a fresh checkout has no build folder)
    subprocess.check_call([tass, "-b", "-Wall", "-o", ROM, os.path.join(ROOT, "src", "boot.asm")],
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def fake_prg(n):
    body = bytearray((i * 7 + 3) & 255 for i in range(n))
    code = bytes([0xA9, 0x5A, 0x8D, 0x34, 0x03, 0x4C, 0x12, 0x08])     # lda #$5A, sta $0334, jmp *
    body[0x080D - 0x0801:0x080D - 0x0801 + len(code)] = code
    return bytes([0x01, 0x08]) + bytes(body)


def run(prg, block_size=100, present=True, files=True, steps=3_000_000):
    uci = Uci(present=present, block_size=block_size)
    uci.files = {"/FLASH/U64BBS.PRG": bytearray(prg)} if files else {}
    uci.dirs = {"/FLASH"}
    uci.dos_cwd, uci.dos_file, uci.dos_pos, uci.dos_log = "/", None, 0, []
    uci.opened, uci.cds = [], []
    mem = ObservableMemory()
    mpu = MPU(memory=mem)
    mem.subscribe_to_read(range(CTRL, SDAT + 1), lambda a: uci.read(a))
    mem.subscribe_to_write(range(CTRL, SDAT + 1), lambda a, v: uci.write(a, v))
    rom = open(ROM, "rb").read()
    for i, b in enumerate(rom):
        mem[0xE000 + i] = b
    mem[0x0286] = 0x55                      # garbage the ROM clears
    mem[0x0450] = 0x41
    mem[0x00A2] = 0x77
    mpu.pc = mem[0xFFFC] | (mem[0xFFFD] << 8)
    for _ in range(steps):
        mpu.step()
        if mpu.pc == 0x0812:
            break
    return mem, mpu, uci


def main():
    assemble()
    rom = open(ROM, "rb").read()
    ok = True
    ok &= check("the ROM image is 8192 bytes with reset and IRQ vectors inside it", len(rom) == 8192 and 0xE000 <= (rom[0x1FFC] | rom[0x1FFD] << 8) < 0xFFFA and 0xE000 <= (rom[0x1FFE] | rom[0x1FFF] << 8) < 0xFFFA)
    prg = fake_prg(3000)
    mem, mpu, uci = run(prg)
    ok &= check("the program is started at $080D (the stub ran)", mpu.pc == 0x0812 and mem[0x0334] == 0x5A, hex(mpu.pc))
    loaded = bytes(mem[0x0801 + i] for i in range(len(prg) - 2))
    ok &= check("all 3000 bytes of the file are in RAM from $0801", loaded == prg[2:])
    ok &= check("the DOS calls are: change folder, open, read, then close", [c[1] for c in uci.dos_log][:2] == [0x11, 0x02] and uci.dos_log[-1][1] == 0x03 and uci.cds == ["/FLASH"], str(uci.dos_log[:4]))
    ok &= check("page 3, the cursor colour and the jiffy clock were cleared / set: nothing of the old state is left", mem[0x0286] == 14 and mem[0x00A2] == 0 and mem[0x0450] == 0x20)
    ok &= check("memory configuration $37, VIC bank 0, 60 Hz timer started, timer interrupt on", mem[1] == 0x37 and mem[0xDD00] == 0x97 and mem[0xDC0E] == 0x11 and mem[0xDC0D] == 0x81 and (mem[0xDC04] | mem[0xDC05] << 8) in (16421, 17045))
    mem2, mpu2, uci2 = run(fake_prg(1301), block_size=512)
    ok &= check("another size and block size: the file is complete too", bytes(mem2[0x0801 + i] for i in range(1301)) == fake_prg(1301)[2:] and mpu2.pc == 0x0812)
    mem3, mpu3, uci3 = run(prg, files=False, steps=400_000)
    row = bytes(mem3[0x0400 + 10 * 40 + 4 + i] for i in range(31))
    want = bytes((ord(c) - 0x60) if "a" <= c <= "z" else (ord(c) + 0x00) if "A" <= c <= "Z" else ord(c) for c in "U64BBS.PRG not found in /FLASH.")
    ok &= check("no file: a black screen says so and waits for a key, the program is not started", mpu3.pc != 0x0812 and mem3[0xD020] == 0 and mem3[0xD021] == 0 and row == want and len(uci3.dos_log) > 0, row.hex())
    print("ALL PASSED" if ok else "FAILED")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
