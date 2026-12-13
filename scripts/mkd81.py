#!/usr/bin/env python3
"""mkd81.py - build the 1581 disk image (.d81) of Ultimate64 BBS: INSTALL and the packs.

  python3 scripts/mkd81.py [out.d81] [prg] [systext-folder]

Defaults: dist/U64BBS.d81 from dist/INSTALL.prg and dist/PACK*.prg (see mkpak.py).
"""
import os
import sys

TRACKS, SPT = 80, 40
DIRT = 40
ID = b"BB"
SEQ, PRG = 0x81, 0x82


def pet(s):
    return s.upper().encode("ascii")[:16].ljust(16, b"\xa0")


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "dist", "U64BBS.d81")
    prg = sys.argv[2] if len(sys.argv) > 2 else os.path.join(root, "dist", "U64BBS.prg")
    sysd = sys.argv[3] if len(sys.argv) > 3 else os.path.join(root, "system")
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import modstrip, tempfile                       # (the MODULE.TXT files go to the disk without their comment lines)
    stg = tempfile.mkdtemp(); modstrip.stage(sysd, stg); sysd = stg

    dist = os.path.dirname(prg)
    files = []
    inst = os.path.join(dist, "INSTALL.prg")
    if os.path.exists(inst):                         # first on the disk: LOAD"INSTALL",8
        files.append((PRG, "INSTALL", open(inst, "rb").read()))
    packs = sorted((f for f in os.listdir(dist) if f.upper().startswith("PACK") and f.lower().endswith(".prg")),
                   key=lambda f: int(f[4:-4]))
    for f in packs:                                  # PACK1, PACK2, ... (scripts/mkpak.py)
        files.append((PRG, f[:-4].upper(), open(os.path.join(dist, f), "rb").read()))
    if not packs:
        raise SystemExit("no dist/PACK*.prg: run scripts/mkpak.py first")
    names = [n.upper() for _, n, _ in files]
    if len(set(names)) != len(names):
        raise SystemExit("duplicate names")

    img = bytearray(TRACKS * SPT * 256)
    used = {(DIRT, s) for s in range(4)}            # header, 2 BAM sectors, the first directory sector

    def off(t, s):
        return ((t - 1) * SPT + s) * 256

    order = [t for t in range(1, TRACKS + 1) if t != DIRT]
    pos = [0, 0]                                     # index into order, sector

    def alloc():
        while True:
            if pos[0] >= len(order):
                raise SystemExit("disk full")
            t = order[pos[0]]
            s = pos[1]
            pos[1] += 1
            if pos[1] >= SPT:
                pos[1] = 0
                pos[0] += 1
            return (t, s)

    ents = []
    for typ, name, data in files:
        chunks = [data[i:i + 254] for i in range(0, len(data), 254)] or [b""]
        sec = [alloc() for _ in chunks]
        for i, c in enumerate(chunks):
            used.add(sec[i])
            o = off(*sec[i])
            if i + 1 < len(chunks):
                img[o], img[o + 1] = sec[i + 1]
            else:
                img[o], img[o + 1] = 0, len(c) + 1
            img[o + 2:o + 2 + len(c)] = c
        ents.append((typ, name, sec[0], len(sec)))
    nds = (len(ents) + 7) // 8
    if nds > 35:
        raise SystemExit("too many files for the directory track")
    for k in range(nds):
        used.add((DIRT, 3 + k))
        o = off(DIRT, 3 + k)
        if k + 1 < nds:
            img[o], img[o + 1] = DIRT, 4 + k
        else:
            img[o], img[o + 1] = 0, 0xFF
        for j, (typ, name, ts, n) in enumerate(ents[k * 8:(k + 1) * 8]):
            e = o + j * 32
            img[e + 2] = typ
            img[e + 3], img[e + 4] = ts
            img[e + 5:e + 21] = pet(name)
            img[e + 0x1E], img[e + 0x1F] = n & 255, n >> 8

    # header 40/0
    o = off(DIRT, 0)
    img[o], img[o + 1] = DIRT, 3
    img[o + 2] = ord("D")
    img[o + 3] = 0xBB
    img[o + 4:o + 20] = pet("U64BBS")
    img[o + 0x14:o + 0x16] = b"\xa0\xa0"
    img[o + 0x16:o + 0x18] = ID
    img[o + 0x18] = 0xA0
    img[o + 0x19] = ord("3")
    img[o + 0x1A] = ord("D")
    img[o + 0x1B:o + 0x1D] = b"\xa0\xa0"

    # BAM 40/1 (tracks 1-40) and 40/2 (tracks 41-80)
    for k in range(2):
        o = off(DIRT, 1 + k)
        if k == 0:
            img[o], img[o + 1] = DIRT, 2
        else:
            img[o], img[o + 1] = 0, 0xFF
        img[o + 2] = ord("D")
        img[o + 3] = 0xBB
        img[o + 4:o + 6] = ID
        img[o + 6] = 0xC0
        for t in range(1 + 40 * k, 41 + 40 * k):
            b = o + 0x10 + (t - 1 - 40 * k) * 6
            free = [s for s in range(SPT) if (t, s) not in used]
            img[b] = len(free)
            for s in free:
                img[b + 1 + s // 8] |= 1 << (s % 8)

    with open(out, "wb") as f:
        f.write(img)
    total = sum(1 for t in range(1, TRACKS + 1) for s in range(SPT) if (t, s) not in used)
    print("wrote %s: %d bytes, %d files, %d blocks free" % (out, len(img), len(ents), total))


if __name__ == "__main__":
    main()
