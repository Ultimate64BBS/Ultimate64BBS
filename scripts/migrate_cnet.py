#!/usr/bin/env python3
"""Migrate a C-Net user file (bbs.udata4, 672-byte records) to the U64BBS user table and profile files.

usage: migrate_cnet.py bbs.udata4 OUTDIR

Writes OUTDIR/USERLIST.BIN (version 2: 256 byte records, put it in LOCAL/DATA; the username is the real name with its spaces turned into
dots, A-Z a-z and . only; from and banner are in the record, there is no email any more). The first record becomes the
sysop (level 3), the others level 1. Passwords are taken as stored (C-Net keeps them in clear text) and saved as salted
SHA-256 of the capitals (C-Net did not tell capitals from small letters, nor does the board).
Record layout used (offsets in the 672 byte record): 4 handle (21), 25 real name (26), 82 city and state (31), 164 email (35),
149 password (15), 494 plan line (shown as the banner unless it is C-Net's default)."""
import hashlib, os, re, sys

R = 672
DEFAULT_PLAN = "Be nice to me, I'm new! :)"


def field(r, a, b):
    return r[a:b].split(b"\0")[0].decode("latin1").strip()


def main(src, out):
    d = open(src, "rb").read()
    assert len(d) % R == 0, "not a multiple of %d bytes" % R
    recs, profiles, seen = [], [], set()
    for i in range(len(d) // R):
        r = d[i * R:(i + 1) * R]
        name = field(r, 4, 25)
        if not name:
            continue
        name = name[0].upper() + name[1:]
        assert 3 <= len(name) <= 16 and not name.isdigit() and name.lower() not in seen and name.lower() != "new", name
        seen.add(name.lower())
        pw = r[149:164].split(b"\0")[0].upper()   # passwords do not tell capitals from small letters (as on C-Net)
        assert 4 <= len(pw) <= 16, (name, len(pw))
        n = len(recs) + 1
        salt = os.urandom(8)
        level, flags = (3, 3) if n == 1 else (1, 1)
        rec = bytes([flags, level]) + name.encode().ljust(16, b"\0") + salt + hashlib.sha256(salt + pw).digest() + bytes(2) + bytes(4)
        assert len(rec) == 64
        plan = field(r, 494, 541)
        if plan == DEFAULT_PLAN:
            plan = ""
        real = re.sub(r"[^A-Za-z.]+", ".", field(r, 25, 51)).strip(".")[:35]
        if "." not in real:
            real = ""                      # not first and last: the sysop sets it (EA)
        rec += real.encode().ljust(36, b"\0") + field(r, 82, 113)[:26].encode("latin1").ljust(27, b"\0") + plan[:26].encode("latin1").ljust(27, b"\0") + bytes(102)
        assert len(rec) == 256
        recs.append(rec)
        profiles.append((n, [real, rec[100:127].rstrip(b"\0").decode("latin1"), rec[127:154].rstrip(b"\0").decode("latin1")]))
    os.makedirs(out, exist_ok=True)
    open(os.path.join(out, "USERLIST.BIN"), "wb").write(b"U64U" + bytes([2, 0, len(recs), 0]) + b"".join(recs))
    for n, lines in profiles:
        print(n, recs[n - 1][2:18].rstrip(b"\0").decode(), lines)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
