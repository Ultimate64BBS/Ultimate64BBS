#!/usr/bin/env python3
"""Migrate a C-Net user file (bbs.udata4, 672-byte records) to the U64BBS user table and profile files.

usage: migrate_cnet.py bbs.udata4 OUTDIR

Writes OUTDIR/USERS.SEQ (put it in LOCAL/DATA) and OUTDIR/USERS/NNN/PROFILE.TXT (LOCAL/DATA/USERS). The first record becomes the
sysop (level 3), the others level 1. Passwords are taken as stored (C-Net keeps them in clear text) and saved as salted
SHA-256 of the capitals (C-Net did not tell capitals from small letters, nor does the board).
Record layout used (offsets in the 672 byte record): 4 handle (21), 25 real name (26), 82 city and state (31), 164 email (35),
149 password (15), 494 plan line (shown as the banner unless it is C-Net's default)."""
import hashlib, os, sys

R = 672
DEFAULT_PLAN = "Be nice to me, I'm new! :)"
FIX_EMAIL = {1: "chrpai@yahoo.com"}      # the first byte of the sysop's email is zero in the file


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
        recs.append(rec)
        email = FIX_EMAIL.get(n) or field(r, 164, 199)
        plan = field(r, 494, 541)
        if plan == DEFAULT_PLAN:
            plan = ""
        lines = [field(r, 82, 113)[:31], plan[:47], field(r, 25, 51)[:47], email[:47]]
        profiles.append((n, lines))
    os.makedirs(out, exist_ok=True)
    open(os.path.join(out, "USERS.SEQ"), "wb").write(b"U64U" + bytes([1, 64, len(recs), 0]) + b"".join(recs))
    for n, lines in profiles:
        os.makedirs(os.path.join(out, "USERS", "%03d" % n), exist_ok=True)
        open(os.path.join(out, "USERS", "%03d" % n, "PROFILE.TXT"), "wb").write("".join(l + "\r\n" for l in lines).encode("latin1"))
    for n, lines in profiles:
        print(n, recs[n - 1][2:18].rstrip(b"\0").decode(), lines)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
