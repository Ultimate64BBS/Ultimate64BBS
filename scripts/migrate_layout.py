#!/usr/bin/env python3
"""migrate_layout.py: move a board (or SYSTEM) folder from the old layout to the one with a single DATA folder
(2026-12-10, docs/layout.md):

    <board>/MODULES/AREAS/<X>   ->  <board>/DATA/<X>
    <board>/MODULES/<X>         ->  <board>/DATA/<X>      (MAIN, GLOBAL, ..., PALETTE.TXT, HELP)
    <board>/DATA/BASES/<X>      ->  <board>/DATA/<X>      (a base lives in the folder of its name)

A folder that is in both places is merged (the files of both are kept); a file that is in both places stays where it
is in DATA and the one in MODULES is left behind and reported. MODULES, AREAS and BASES are removed when empty.

    python3 scripts/migrate_layout.py ftp://192.168.1.64/flash/U64BBS/GOLDEN [--dry]
    python3 scripts/migrate_layout.py /path/to/board [--dry]       (a local folder)

Run it for every board folder and for SYSTEM (or just replace SYSTEM with the new release).
"""
import os
import sys
from ftplib import FTP
from urllib.parse import urlparse


class Local:
    def __init__(self):
        pass

    def ls(self, p):
        try:
            return {n: os.path.isdir(os.path.join(p, n)) for n in os.listdir(p)}
        except OSError:
            return None

    def rename(self, a, b):
        os.rename(a, b)

    def rmdir(self, p):
        os.rmdir(p)

    def mkdir(self, p):
        os.makedirs(p, exist_ok=True)


class Ftp:
    def __init__(self, host):
        self.f = FTP(host, timeout=30)
        self.f.login()

    def ls(self, p):
        try:
            return {n: x["type"] == "dir" for n, x in self.f.mlsd(p) if n not in (".", "..")}
        except Exception:
            return None

    def rename(self, a, b):
        self.f.rename(a, b)

    def rmdir(self, p):
        self.f.rmd(p)

    def mkdir(self, p):
        self.f.mkd(p)


def find(fs, d, name):
    """the real spelling of name in folder d (the Ultimate ignores the case), or None"""
    l = fs.ls(d)
    if l is None:
        return None
    for n in l:
        if n.upper() == name.upper():
            return n
    return None


def merge(fs, src, dst, dry, log):
    """move src (a file or a folder) to dst; folders that exist in both are merged"""
    dd, dn = dst.rsplit("/", 1)
    real = find(fs, dd, dn)
    sl = fs.ls(src)
    if real is None:
        log("move  %s -> %s" % (src, dst))
        if not dry:
            fs.rename(src, dst)
        return
    dst = dd + "/" + real
    if sl is None or fs.ls(dst) is None:
        log("KEPT  %s (a file of that name is in %s already)" % (src, dst))
        return
    for n, isdir in sorted(sl.items()):
        merge(fs, src + "/" + n, dst + "/" + n, dry, log)
    log("rmdir %s" % src)
    if not dry:
        try:
            fs.rmdir(src)
        except Exception as e:
            log("KEPT  %s (%s)" % (src, e))


def migrate(fs, root, dry=False, log=print):
    root = root.rstrip("/")
    data = find(fs, root, "DATA")
    if data is None:
        log("mkdir %s/DATA" % root)
        if not dry:
            fs.mkdir(root + "/DATA")
        data = "DATA"
    ddir = root + "/" + data
    mods = find(fs, root, "MODULES")
    if mods:
        mdir = root + "/" + mods
        areas = find(fs, mdir, "AREAS")
        if areas:
            for n in sorted(fs.ls(mdir + "/" + areas) or {}):
                merge(fs, mdir + "/" + areas + "/" + n, ddir + "/" + n, dry, log)
            log("rmdir %s/%s" % (mdir, areas))
            if not dry:
                fs.rmdir(mdir + "/" + areas)
        for n in sorted(fs.ls(mdir) or {}):
            merge(fs, mdir + "/" + n, ddir + "/" + n, dry, log)
        log("rmdir %s" % mdir)
        if not dry:
            fs.rmdir(mdir)
    bases = find(fs, ddir, "BASES") if not dry or fs.ls(ddir) else None
    if bases:
        bdir = ddir + "/" + bases
        for n in sorted(fs.ls(bdir) or {}):
            merge(fs, bdir + "/" + n, ddir + "/" + n, dry, log)
        log("rmdir %s" % bdir)
        if not dry:
            fs.rmdir(bdir)


def main():
    a = [x for x in sys.argv[1:] if not x.startswith("--")]
    dry = "--dry" in sys.argv
    if len(a) != 1:
        raise SystemExit(__doc__)
    u = urlparse(a[0])
    if u.scheme == "ftp":
        fs, root = Ftp(u.hostname), u.path
    else:
        fs, root = Local(), a[0].replace(os.sep, "/")
    migrate(fs, root, dry)


if __name__ == "__main__":
    main()
