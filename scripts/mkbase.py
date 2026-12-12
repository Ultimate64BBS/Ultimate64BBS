#!/usr/bin/env python3
"""mkbase.py - make a message base (docs/message-bases-plan.md, "Scale design") from a list of messages.

    python3 scripts/mkbase.py OUTDIR NAME < messages.txt

writes OUTDIR/NAME/_BBS/BASE.INF, OUTDIR/NAME/_BBS/ITEMS (item n -> the number of its root message, two bytes each), OUTDIR/NAME/_BBS/<shard>/IDX and OUTDIR/NAME/<shard>/M<5 hex>.TXT, ready to be copied to
<board folder>/DATA/ on the Ultimate. messages.txt: one message to a block, blocks separated by a line of three dashes:

    parent: 0            (0 = a new thread, else the number of the message it answers; numbers are 1, 2, 3 ... in order)
    from: Boss
    date: 12/09 10:00
    subj: First post
    <blank line>
    the text

build() is also used by tests/boardsim.py."""
import os, sys

def hex5(n):
    return b"%05X" % n

MON = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

def stamp(date):
    """date "MM/DD HH:MM" (any text without one: none) -> (binary year - 2000, month, day, hour, minute, the file's Date: text)"""
    import datetime, re
    m = re.match(rb"(\d\d)/(\d\d) (\d\d):(\d\d)", date or b"")
    if not m:
        return bytes(5), b""
    mo, d, h, mi = (int(x) for x in m.groups())
    w = datetime.date(2026, mo, d).strftime("%a").encode()
    return bytes([26, mo, d, h, mi]), b"%s %02d-%s-2026 %02d:%02d" % (w, d, MON[mo - 1].encode(), h, mi)

def build(msgs):
    """msgs: list of (parent, from, date, subject, text) as bytes (text with plain newlines); returns {relative path: bytes}"""
    recs = {}
    last_root = 0
    tail = {}
    root_of = {}
    items = []
    for n, (parent, frm, date, subj, text, *extra) in enumerate(msgs, 1):
        root = n if parent == 0 else root_of[parent]
        root_of[n] = root
        r = bytearray(64)
        r[0] = 1 | (4 if parent == 0 else 0)
        r[1:3] = (root).to_bytes(2, "little")
        r[4:6] = parent.to_bytes(2, "little")
        r[18:30] = frm[:11].ljust(12, b"\0")
        r[30:35] = stamp(date)[0]
        r[41:63] = subj[:21].ljust(22, b"\0")
        if extra:                                 # a file base: the size in digits at the subject's byte 13 (the list shows it)
            r[54:54 + len(extra[0])] = extra[0][:8]
        recs[n] = r
        if parent == 0:
            items.append(n)                       # item number = the place in ITEMS (1, 2, ...): bytes 3 and 6 of a root's record
            r[3] = len(items) & 255
            r[6] = len(items) >> 8
            r[10:12] = last_root.to_bytes(2, "little")
            last_root = n
        else:
            t = tail.get(root, root)
            recs[t][7:9] = n.to_bytes(2, "little")
            tail[root] = n
            rr = recs[root]
            rr[13:15] = n.to_bytes(2, "little")
            cnt = int.from_bytes(rr[16:18], "little") + 1
            rr[16:18] = cnt.to_bytes(2, "little")
    out = {b"_BBS/BASE.INF": hex5(len(msgs) + 1) + b" " + hex5(last_root) + b"\r\n"}
    out[b"_BBS/ITEMS"] = b"".join(m.to_bytes(2, "little") for m in items)
    shards = {}
    for n, r in recs.items():
        s = (n - 1) >> 9
        idx = shards.setdefault(s, bytearray())
        off = ((n - 1) & 511) * 64
        if len(idx) < off + 64:
            idx.extend(bytes(off + 64 - len(idx)))
        idx[off:off + 64] = r
    for s, idx in shards.items():
        out[b"_BBS/%02X/IDX" % s] = bytes(idx)
    for n, (parent, frm, date, subj, text, *extra) in enumerate(msgs, 1):
        body = b"From: " + frm + b"\r\nDate: " + stamp(date)[1] + b"\r\nSubj: " + subj + b"\r\n"
        if parent:
            body += b"Reply-To: " + str(parent).encode() + b"\r\n"
        body += b"\r\n" + text.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n") + b"\r\n"
        out[b"%02X/M" % ((n - 1) >> 9) + hex5(n) + b".TXT"] = body
    return out

def parse(text):
    msgs = []
    for block in text.split(b"\n---"):
        block = block.strip(b"\r\n")
        if not block:
            continue
        head, _, body = block.replace(b"\r\n", b"\n").partition(b"\n\n")
        f = {}
        for line in head.split(b"\n"):
            k, _, v = line.partition(b":")
            f[k.strip().lower()] = v.strip()
        msgs.append((int(f.get(b"parent", b"0")), f.get(b"from", b"?"), f.get(b"date", b""), f.get(b"subj", b""), body))
    return msgs

if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    outdir, name = sys.argv[1], sys.argv[2]
    for rel, data in build(parse(sys.stdin.buffer.read())).items():
        p = os.path.join(outdir, name, rel.decode())
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "wb").write(data)
    print("made", os.path.join(outdir, name))
