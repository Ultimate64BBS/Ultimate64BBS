#!/usr/bin/env python3
"""mkpak.py - pack the board's files for the installer (dist/PACK1.prg, PACK2.prg, ...).

  python3 scripts/mkpak.py [outdir] [prg] [systext-folder]

Defaults: dist, dist/U64BBS.prg, systext. Every file is LZ4 compressed on its own and the
files are filled into packs that each fit the installer's memory (a pack is loaded whole,
then its files are unpacked one by one). Any number of files and folders is fine; the
installer loads PACK1, PACK2, ... until one is missing. README.md files are left out.

A pack is a PRG that loads at $7800. Records, one after the other:
  type byte (nonzero)  folder (zero ended, "" = the board's folder)  name (zero ended)
  raw length (2)  packed length (2)  packed data
and a 0 byte ends the pack.
"""
import os
import struct
import sys

LOAD = 0x7800
LIMIT = 0xC000 - LOAD - 64      # packed bytes per pack (record headers included)
RAWMAX = 0x7800 - 0x1800 - 16   # the largest file the installer can unpack


def lz4_block(data):
    """greedy LZ4 block (window 65535, matches of 4 or more); ends with literals"""
    n = len(data)
    out = bytearray()
    heads = {}
    i = 0
    lit0 = 0
    last = max(n - 5, 0)        # the last 5 bytes stay literals

    def emit(lit_end, mlen, off):
        nonlocal lit0
        ll = lit_end - lit0
        tok = (min(ll, 15) << 4) | (min(mlen - 4, 15) if mlen else 0)
        out.append(tok)
        if ll >= 15:
            r = ll - 15
            while r >= 255:
                out.append(255)
                r -= 255
            out.append(r)
        out.extend(data[lit0:lit_end])
        if mlen:
            out.extend(struct.pack("<H", off))
            if mlen - 4 >= 15:
                r = mlen - 4 - 15
                while r >= 255:
                    out.append(255)
                    r -= 255
                out.append(r)

    while i < last:
        key = data[i:i + 4]
        best, boff = 0, 0
        for j in reversed(heads.get(key, [])[-48:]):
            if i - j > 65535:
                break
            m = 0
            while i + m < last and data[j + m] == data[i + m]:
                m += 1
            if m > best:
                best, boff = m, i - j
        if best >= 4:
            emit(i, best, boff)
            for k in range(i, i + best):
                heads.setdefault(data[k:k + 4], []).append(k)
            i += best
            lit0 = i
        else:
            heads.setdefault(key, []).append(i)
            i += 1
    emit(n, 0, 0)
    return bytes(out)


def lz4_decode(src, rawlen):
    out = bytearray()
    i = 0
    while i < len(src):
        tok = src[i]
        i += 1
        ll = tok >> 4
        if ll == 15:
            while True:
                b = src[i]
                i += 1
                ll += b
                if b != 255:
                    break
        out += src[i:i + ll]
        i += ll
        if i >= len(src):
            break
        off = src[i] | (src[i + 1] << 8)
        i += 2
        ml = tok & 15
        if ml == 15:
            while True:
                b = src[i]
                i += 1
                ml += b
                if b != 255:
                    break
        ml += 4
        for _ in range(ml):
            out.append(out[-off])
    assert len(out) == rawlen
    return bytes(out)


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    outdir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "dist")
    prg = sys.argv[2] if len(sys.argv) > 2 else os.path.join(root, "dist", "U64BBS.prg")
    sysd = sys.argv[3] if len(sys.argv) > 3 else os.path.join(root, "systext")

    files = [("", "U64BBS.PRG", prg)]
    for dp, dn, fn in os.walk(sysd):
        dn.sort()
        for f in sorted(fn):
            if f.lower() == "readme.md" or f.startswith("."):
                continue
            rel = os.path.relpath(dp, sysd).replace(os.sep, "/")
            folder = "SYSTEXT" + ("" if rel == "." else "/" + rel.upper())
            files.append((folder, f.upper(), os.path.join(dp, f)))

    mods = os.path.join(os.path.dirname(prg), "MODULES")      # the overlays (made for the same build as the PRG)
    if os.path.isdir(mods):
        for f in sorted(os.listdir(mods)):
            if f.upper().endswith(".OVL"):
                files.append(("MODULES", f.upper(), os.path.join(mods, f)))

    packs, cur, size = [], [], 0
    for folder, name, path in files:
        raw = open(path, "rb").read()
        if len(raw) > RAWMAX:
            raise SystemExit("%s is %d bytes: the installer unpacks %d at most" % (name, len(raw), RAWMAX))
        z = lz4_block(raw)
        assert lz4_decode(z, len(raw)) == raw, name
        rec = b"\x01" + folder.encode() + b"\0" + name.encode() + b"\0" + struct.pack("<HH", len(raw), len(z)) + z
        if len(rec) > LIMIT:
            raise SystemExit("%s packs to %d bytes: more than one pack holds" % (name, len(rec)))
        if size + len(rec) > LIMIT:
            packs.append(cur)
            cur, size = [], 0
        cur.append(rec)
        size += len(rec)
    if cur:
        packs.append(cur)

    for old in os.listdir(outdir):
        if old.upper().startswith("PACK") and old.lower().endswith(".prg"):
            os.remove(os.path.join(outdir, old))
    total = 0
    for k, recs in enumerate(packs, 1):
        body = struct.pack("<H", LOAD) + b"".join(recs) + b"\0"
        with open(os.path.join(outdir, "PACK%d.prg" % k), "wb") as f:
            f.write(body)
        total += len(body)
        print("PACK%d.prg: %d files, %d bytes" % (k, len(recs), len(body)))
    print("%d files, %d bytes raw, %d bytes packed" % (
        len(files), sum(os.path.getsize(p) for _, _, p in files), total))


if __name__ == "__main__":
    main()
