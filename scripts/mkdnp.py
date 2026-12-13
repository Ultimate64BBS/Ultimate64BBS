#!/usr/bin/env python3
"""mkdnp.py - build a CMD native partition image (.dnp) of Ultimate64 BBS.

  python3 scripts/mkdnp.py [out.dnp] [prg] [systext-folder]

Defaults: dist/U64BBS.dnp, dist/U64BBS.prg, systext. The image holds the PRG and a
SYSTEXT folder (with its subfolders) in the root. README.md files are left out.
Layout: 256 sectors per track, T1/S1 header, T1/S2-S33 BAM, root directory from T1/S34.
"""
import os
import sys

TRACKS = 2                      # 2 tracks = 128 KB, the smallest native partition
SPT = 256
ID = b"BB"
NAME = b"U64BBS"
SEQ, PRG, DIR = 0x81, 0x82, 0x86


def pet(s):
    return s.upper().encode("ascii")[:16].ljust(16, b"\xa0")


class Image:
    def __init__(self):
        self.d = bytearray(TRACKS * SPT * 256)
        self.used = set(range(35))          # sectors 0..34 (boot, header, BAM, root dir)
        self.next = 35

    def off(self, ts):
        return (ts[0] - 1) * 65536 + ts[1] * 256

    def alloc(self):
        n = self.next
        self.next += 1
        if n >= TRACKS * SPT:
            raise SystemExit("image full: raise TRACKS")
        self.used.add(n)
        return (1 + n // SPT, n % SPT)

    def put(self, ts, data, at=0):
        o = self.off(ts) + at
        self.d[o:o + len(data)] = data

    def header(self, ts, link, own, parent, entry_ts, entry_idx):
        h = bytearray(256)
        h[0], h[1] = link
        h[2] = ord("H")
        h[4:20] = pet(NAME.decode())
        h[0x14:0x16] = b"\xa0\xa0"
        h[0x16:0x18] = ID
        h[0x18] = 0xA0
        h[0x19] = ord("1")
        h[0x1A] = ord("H")
        h[0x1B:0x1D] = b"\xa0\xa0"
        h[0x20], h[0x21] = own
        h[0x22], h[0x23] = parent
        h[0x24], h[0x25] = entry_ts
        h[0x26] = entry_idx
        self.put(ts, h)

    def write_file(self, data):
        """chain of sectors (254 data bytes each); returns (first T/S, blocks)"""
        chunks = [data[i:i + 254] for i in range(0, len(data), 254)] or [b""]
        sec = [self.alloc() for _ in chunks]
        for i, c in enumerate(chunks):
            blk = bytearray(256)
            if i + 1 < len(chunks):
                blk[0], blk[1] = sec[i + 1]
            else:
                blk[0], blk[1] = 0, len(c) + 1
            blk[2:2 + len(c)] = c
            self.put(sec[i], blk)
        return sec[0], len(sec)

    def entry(self, dirts, idx, typ, name, ts, blocks):
        e = bytearray(32)
        e[2] = typ
        e[3], e[4] = ts
        e[5:21] = pet(name)
        e[0x1E], e[0x1F] = blocks & 255, blocks >> 8
        self.put(dirts, e, idx * 32)

    def fill_dir(self, dirts, items, hdr_ts, parent_hdr):
        """items: list of (kind, name, payload); kind 'f' data bytes with type, 'd' folder path"""
        if len(items) > 8:
            raise SystemExit("directory holds more than 8 entries")
        self.put(dirts, b"\x00\xff")
        for i, (typ, name, payload) in enumerate(items):
            if typ == DIR:
                hts = self.alloc()
                dts = self.alloc()
                self.header(hts, dts, hts, hdr_ts, dirts, i + 1)
                sub = []
                for fn in sorted(os.listdir(payload)):
                    p = os.path.join(payload, fn)
                    if fn.lower() == "readme.md" or fn.startswith("."):
                        continue
                    sub.append((DIR, fn, p) if os.path.isdir(p) else (SEQ, fn, open(p, "rb").read()))
                self.entry(dirts, i, DIR, name, hts, 2)
                self.fill_dir(dts, sub, hts, hdr_ts)
            else:
                ts, blocks = self.write_file(payload)
                self.entry(dirts, i, typ, name, ts, blocks)

    def finish(self):
        # header, BAM block 1 (T1/S2) with tracks 1-7, a 1 bit is a free sector
        self.header((1, 1), (1, 34), (1, 1), (0, 0), (0, 0), 0)
        b = bytearray(256)
        b[2] = ord("H")
        b[3] = ord("H") ^ 0xFF
        b[4:6] = ID
        b[6] = 0xC0
        b[8] = TRACKS
        for t in range(1, TRACKS + 1):
            for s in range(SPT):
                if (t - 1) * SPT + s not in self.used:
                    b[0x20 + (t - 1) * 32 + s // 8] |= 1 << (s % 8)
        self.put((1, 2), b)
        return bytes(self.d)

    def free(self):
        return TRACKS * SPT - len(self.used)


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "dist", "U64BBS.dnp")
    prg = sys.argv[2] if len(sys.argv) > 2 else os.path.join(root, "dist", "U64BBS.prg")
    sysd = sys.argv[3] if len(sys.argv) > 3 else os.path.join(root, "system")
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import modstrip, tempfile                       # (the MODULE.TXT files go to the disk without their comment lines)
    stg = tempfile.mkdtemp(); modstrip.stage(sysd, stg); sysd = stg
    im = Image()
    items = [(PRG, "U64BBS", open(prg, "rb").read()), (DIR, "SYSTEM", sysd)]
    im.fill_dir((1, 34), items, (1, 1), (0, 0))
    data = im.finish()
    with open(out, "wb") as f:
        f.write(data)
    print("wrote %s: %d bytes, %d blocks free" % (out, len(data), im.free()))


if __name__ == "__main__":
    main()
