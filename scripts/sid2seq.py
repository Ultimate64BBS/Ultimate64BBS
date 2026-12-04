#!/usr/bin/env python3
"""sid2seq.py - turn a PSID file into a register stream the board can play while it pages the sysop.

  python3 scripts/sid2seq.py PAGE.SID PAGE.SEQ [--seconds 8] [--song 1]

The tune's init and play routines run on a 6502 simulator (py65); every write to the SID ($D400-$D418) is
recorded for each 1/60 s (the board's jiffy). The file is a list of frames, one for each jiffy:
    N, then N pairs (register 0-24, value)      only the registers that changed
    $FF                                         the end: the tune starts again
At most 9000 bytes (the board reads it into its transient buffer once, at start-up)."""
import argparse, struct, sys
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("sid"); ap.add_argument("out")
    ap.add_argument("--seconds", type=float, default=8.0)
    ap.add_argument("--fps", type=float, default=50.0, help="the board's jiffy rate: 50 (PAL) or 60 (NTSC)")
    ap.add_argument("--song", type=int, default=0, help="1-based; 0 = the start song")
    a = ap.parse_args()
    d = open(a.sid, "rb").read()
    if d[:4] not in (b"PSID", b"RSID"):
        sys.exit("not a PSID file")
    ver, off, load, init, play, songs, start = struct.unpack(">HHHHHHH", d[4:18])
    speed = struct.unpack(">I", d[18:22])[0]
    data = d[off:]
    if load == 0:
        load = data[0] | data[1] << 8
        data = data[2:]
    song = (a.song or start) - 1
    pal = True
    if ver >= 2:
        flags = struct.unpack(">H", d[0x76:0x78])[0]
        pal = ((flags >> 2) & 3) != 2
    ram = ObservableMemory()
    log = []
    cia = {}
    def wr(addr, val):
        log.append((addr - 0xD400, val))
    def cw(addr, val):
        cia[addr] = val
    ram.subscribe_to_write(range(0xD400, 0xD419), wr)
    ram.subscribe_to_write([0xDC04, 0xDC05], cw)
    for i, b in enumerate(data):
        ram[load + i] = b
    mpu = MPU(memory=ram)
    mpu.memory = ram
    def call(addr, a_reg=0, limit=400000):
        # JSR addr with a return address that holds a BRK ($02FF)
        ram[0x2FF] = 0x4C; ram[0x300] = 0xFF; ram[0x301] = 0x02      # JMP $02FF
        mpu.sp = 0xFF
        mpu.memory[0x1FF] = 0x02; mpu.memory[0x1FE] = 0xFE            # return to $02FF (RTS adds 1)
        mpu.sp = 0xFD
        mpu.a = a_reg
        mpu.pc = addr
        n = 0
        while mpu.pc != 0x2FF and n < limit:
            mpu.step(); n += 1
        return n
    call(init, song)
    rate = 60.0 if speed >> song & 1 else (50.0 if pal else 60.0)
    if True:
        lat = cia.get(0xDC04, 0) | cia.get(0xDC05, 0) << 8
        if lat:
            rate = (985248.0 if pal else 1022727.0) / lat
    if not play:
        sys.exit("this tune has no play routine (it plays from its own interrupt): not supported")
    frames = int(a.seconds * a.fps)
    state = [None] * 25
    out = bytearray()
    next_play = 0.0
    for k in range(frames):
        if k:
            log.clear()                 # (frame 0 keeps what init wrote: volume, ADSR)
        t = k / a.fps
        while next_play <= t:
            call(play)
            next_play += 1.0 / rate
        ch = []
        for r, v in log:
            if r < 25:
                if state[r] != v:
                    state[r] = v
                    ch = [c for c in ch if c[0] != r] + [(r, v)]
        out.append(len(ch))
        for r, v in ch:
            out += bytes((r, v))
    out.append(0xFF)
    if len(out) > 9000:
        sys.exit("too long: %d bytes (9000 at most): use --seconds" % len(out))
    open(a.out, "wb").write(out)
    print("%s: %d frames, %d bytes, play rate %.1f Hz, load $%04X init $%04X play $%04X" % (a.out, frames, len(out), rate, load, init, play))

main()
