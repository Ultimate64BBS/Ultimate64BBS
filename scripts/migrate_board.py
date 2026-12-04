#!/usr/bin/env python3
"""Migrate LOCAL/DATA of the board over FTP to the new layout (see docs/data-layout-plan.md).

    python3 scripts/migrate_board.py HOST [--apply]

Copies /flash/U64BBS/LOCAL/DATA to a temporary folder, runs scripts/migrate_data.py on the copy and, with --apply, uploads
the new files and deletes the old ones on the board. The copy is kept in the temporary folder as the backup (its path is printed).
Without --apply nothing on the board changes."""
import ftplib, os, shutil, subprocess, sys, tempfile

BASE = "/flash/U64BBS/LOCAL/DATA"
HERE = os.path.dirname(os.path.abspath(__file__))


def walk(ftp, path):
    """[(path, is_dir)] below path (the Ultimate's FTP server has no MLSD: the LIST lines are read)"""
    lines = []
    ftp.retrlines("LIST " + path, lines.append)
    out = []
    for ln in lines:
        parts = ln.split(None, 8)
        if len(parts) < 9 or parts[8] in (".", ".."):
            continue
        p = path + "/" + parts[8]
        if ln.startswith("d"):
            out.append((p, True))
            out += walk(ftp, p)
        else:
            out.append((p, False))
    return out


def tree(root):
    out = set()
    for d, dirs, files in os.walk(root):
        for f in files:
            out.add(os.path.relpath(os.path.join(d, f), root).replace(os.sep, "/"))
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    apply = "--apply" in sys.argv
    if len(args) != 1:
        sys.exit(__doc__)
    ftp = ftplib.FTP(args[0], timeout=30)
    ftp.login()
    work = tempfile.mkdtemp(prefix="u64bbs-data-")
    old = os.path.join(work, "old", "LOCAL", "DATA")
    new = os.path.join(work, "new", "LOCAL", "DATA")
    os.makedirs(old)
    entries = walk(ftp, BASE)
    for p, is_dir in entries:
        rel = p[len(BASE) + 1:]
        if is_dir:
            os.makedirs(os.path.join(old, rel), exist_ok=True)
        else:
            with open(os.path.join(old, rel), "wb") as f:
                ftp.retrbinary("RETR " + p, f.write)
    shutil.copytree(old, new)
    print("copy of the board data:", os.path.join(work, "old"))
    r = subprocess.run([sys.executable, os.path.join(HERE, "migrate_data.py"), os.path.join(work, "new")] + (["--apply"] if True else []))
    if r.returncode:
        sys.exit("the migration of the copy failed, the board is untouched")
    before, after = tree(old), tree(new)
    gone = sorted(before - after)
    added = sorted(after - before)
    print("%d files to upload, %d to delete" % (len(added), len(gone)))
    if not apply:
        print("dry run: nothing changed on the board")
        return
    made = set()

    def mkdirs(path):
        parts = path.strip("/").split("/")
        for i in range(1, len(parts) + 1):
            d = "/" + "/".join(parts[:i])
            if d not in made:
                try:
                    ftp.mkd(d)
                except ftplib.error_perm:
                    pass
                made.add(d)
    for rel in added:
        mkdirs((BASE + "/" + rel).rsplit("/", 1)[0])
        with open(os.path.join(new, rel), "rb") as f:
            ftp.storbinary("STOR " + BASE + "/" + rel, f)
    for rel in gone:
        ftp.delete(BASE + "/" + rel)
    for p, is_dir in sorted(entries, key=lambda e: -len(e[0])):
        rel = p[len(BASE) + 1:]
        if is_dir and not os.path.isdir(os.path.join(new, rel)):
            try:
                ftp.rmd(p)
            except ftplib.error_perm as e:
                print("folder not removed:", p, e)
    print("done")


main()
