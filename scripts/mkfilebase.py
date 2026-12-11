#!/usr/bin/env python3
"""mkfilebase.py - make a file base for UDBOARDS (docs/udboards-plan.md): a message base whose posts are files.

    python3 scripts/mkfilebase.py OUTDIR NAME FILESDIR [--from WHO] [--date "MM/DD HH:MM"]

Every file of FILESDIR becomes one post (the files in name order, post 1, 2, ...). The post is the description the caller reads (`R n`): the lines
`File: <name>` and `Size: <bytes>`, a blank line, then the text of FILESDIR/<name>.DES when there is one. The file itself is stored next to the post as
M<5 hex>.BIN in the same shard folder (UDBOARDS/NAME/<hex2>/). The index, ITEMS and BASE.INF are made by mkbase.build, so RB in the base rebuilds them from the
post headers. Run it on the PC, copy OUTDIR/NAME to <board folder>/UDBOARDS/ (FTP) and add `ITEM 0 base NAME title` to UDBOARDS.LST (or `A NAME` in the area)."""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mkbase

def make(files, who=b"Sysop", date=None):
    """files: list of (name bytes, data bytes, description bytes); returns {relative path: bytes} for the base"""
    date = date or time.strftime("%m/%d %H:%M").encode()
    msgs = []
    for name, data, des in files:
        text = b"File: " + name + b"\r\nSize: " + str(len(data)).encode() + b" bytes\r\n\r\n" + des.strip()
        msgs.append((0, who, date, name[:12], text, str(len(data)).encode()))
    out = mkbase.build(msgs)
    for n, (name, data, des) in enumerate(files, 1):
        out[b"%02X/M" % ((n - 1) >> 9) + mkbase.hex5(n) + b".BIN"] = data
    return out

if __name__ == "__main__":
    a = sys.argv[1:]
    who, date = b"Sysop", None
    for opt in ("--from", "--date"):
        if opt in a:
            i = a.index(opt)
            v = a[i + 1].encode()
            if opt == "--from": who = v
            else: date = v
            del a[i:i + 2]
    if len(a) != 3:
        sys.exit(__doc__)
    outdir, name, src = a
    files = []
    for fn in sorted(os.listdir(src)):
        if fn.upper().endswith(".DES"):
            continue
        p = os.path.join(src, fn)
        if not os.path.isfile(p):
            continue
        des = os.path.join(src, fn + ".DES")
        files.append((fn.upper().encode(), open(p, "rb").read(), open(des, "rb").read() if os.path.exists(des) else b""))
    for rel, data in make(files, who, date).items():
        p = os.path.join(outdir, name, rel.decode())
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "wb").write(data)
    print("made", os.path.join(outdir, name), len(files), "files")
