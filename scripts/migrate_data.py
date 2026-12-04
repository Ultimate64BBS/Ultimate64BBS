#!/usr/bin/env python3
"""One-time reorganisation of LOCAL/DATA (see docs/data-layout-plan.md).

    python3 scripts/migrate_data.py ROOT [--apply]

ROOT is a folder that holds LOCAL/ (a copy of /flash/U64BBS). Without --apply it only lists what it would do.

  DATA/PROFILE/NNN.TXT        -> DATA/USERS/NNN/PROFILE.TXT
  DATA/SECQ/NNN.SEQ           -> DATA/USERS/NNN/SECQ.SEQ
  DATA/STORE/MAIL/MAANNNNN.TXT-> DATA/USERS/AAA/MAIL/MNNNNN.TXT   (AA = account in 2 hex digits, AAA = 3 digits)
  DATA/STORE/MAIL/PAA.PTR     -> DATA/USERS/AAA/MAIL/PTR
  DATA/STORE/MAIL/NEXT        -> DATA/USERS/AAA/MAIL/NEXT         (the old global number, for every account with mail or a pointer)
  DATA/STORE/PAGE.SEQ         -> DATA/SOUNDS/PAGE/PAGE.SEQ
  DATA/STORE/NAME.BIN         -> DATA/PFILES/NAME/NAME.BIN
Empty old folders are removed. A file that already exists at the target stops the run for that file (nothing is overwritten).
"""
import os, re, shutil, sys


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    apply = "--apply" in sys.argv
    if len(args) != 1:
        sys.exit(__doc__)
    data = os.path.join(args[0], "LOCAL", "DATA")
    if not os.path.isdir(data):
        sys.exit("no LOCAL/DATA in " + args[0])
    moves = []          # (source, target)
    notes = []

    def add(src, dst):
        moves.append((src, dst))

    def listdir(*p):
        d = os.path.join(data, *p)
        return sorted(os.listdir(d)) if os.path.isdir(d) else []

    for f in listdir("PROFILE"):
        m = re.fullmatch(r"(\d{3})\.TXT", f, re.I)
        if m:
            add(os.path.join(data, "PROFILE", f), os.path.join(data, "USERS", m.group(1), "PROFILE.TXT"))
        else:
            notes.append("left alone: PROFILE/" + f)
    for f in listdir("SECQ"):
        m = re.fullmatch(r"(\d{3})\.SEQ", f, re.I)
        if m:
            add(os.path.join(data, "SECQ", f), os.path.join(data, "USERS", m.group(1), "SECQ.SEQ"))
        else:
            notes.append("left alone: SECQ/" + f)
    mail_accts = set()
    for f in listdir("STORE", "MAIL"):
        src = os.path.join(data, "STORE", "MAIL", f)
        m = re.fullmatch(r"M([0-9A-F]{2})([0-9A-F]{5})\.TXT", f, re.I)
        p = re.fullmatch(r"P([0-9A-F]{2})\.PTR", f, re.I)
        if m:
            acct = int(m.group(1), 16)
            mail_accts.add(acct)
            add(src, os.path.join(data, "USERS", "%03d" % acct, "MAIL", "M" + m.group(2).upper() + ".TXT"))
        elif p:
            acct = int(p.group(1), 16)
            mail_accts.add(acct)
            add(src, os.path.join(data, "USERS", "%03d" % acct, "MAIL", "PTR"))
        elif f.upper() != "NEXT":
            notes.append("left alone: STORE/MAIL/" + f)
    nxt = os.path.join(data, "STORE", "MAIL", "NEXT")
    if os.path.isfile(nxt):
        for acct in sorted(mail_accts):
            moves.append((nxt, os.path.join(data, "USERS", "%03d" % acct, "MAIL", "NEXT")))
    for f in listdir("STORE"):
        src = os.path.join(data, "STORE", f)
        if os.path.isdir(src):
            continue
        if f.upper() == "PAGE.SEQ":
            add(src, os.path.join(data, "SOUNDS", "PAGE", "PAGE.SEQ"))
        elif f.upper().endswith(".BIN"):
            name = f[:-4].upper()
            add(src, os.path.join(data, "PFILES", name, f))
        else:
            notes.append("left alone: STORE/" + f)

    for name in listdir("MODULES"):         # the first layout of the stores: MODULES/<NAME>/<file>
        for f in listdir("MODULES", name):
            src = os.path.join(data, "MODULES", name, f)
            if name.upper() == "PAGE" and f.upper() == "PAGE.SEQ":
                add(src, os.path.join(data, "SOUNDS", "PAGE", "PAGE.SEQ"))
            else:
                add(src, os.path.join(data, "PFILES", name, f))
    clash = [d for s, d in moves if os.path.exists(d)]
    for s, d in moves:
        print(("MOVE " if apply else "would move ") + os.path.relpath(s, args[0]) + "  ->  " + os.path.relpath(d, args[0]))
    for n in notes:
        print(n)
    print("%d file moves" % len(moves))
    if clash:
        sys.exit("stopped, these exist already: " + ", ".join(clash))
    if not apply:
        return
    copied = set()
    for s, d in moves:
        os.makedirs(os.path.dirname(d), exist_ok=True)
        shutil.copy2(s, d)
        copied.add(s)
    for s in copied:
        os.remove(s)
    for old in (("STORE", "MAIL"), ("STORE",), ("PROFILE",), ("SECQ",)) + tuple(("MODULES", n) for n in listdir("MODULES")) + (("MODULES",),):
        d = os.path.join(data, *old)
        if os.path.isdir(d) and not os.listdir(d):
            os.rmdir(d)
    print("done")


main()
