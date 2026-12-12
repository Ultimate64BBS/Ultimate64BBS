#!/usr/bin/env python3
"""migrate_layout.py: move a board folder from the old layouts to the current one, where everything is directly in the
board's folder (2026-12-10, docs/layout.md):

    <board>/MODULES/AREAS/<X>   ->  <board>/<X>
    <board>/MODULES/<X>         ->  <board>/<X>      (MAIN, GLOBAL, ..., PALETTE.TXT, HELP)
    <board>/DATA/BASES/<X>      ->  <board>/<X>      (a base lives in the folder of its name)
    <board>/DATA/<X>            ->  <board>/<X>      (USERS, LOG, SOUNDS, ...)
    <board>/USERS.SEQ           ->  <board>/USERLIST.BIN
    <board>/GAMES (a folder or base named in PFILES.LST, GFILES.LST, BOARDS.LST or in the list of a folder) -> <board>/PFILES/GAMES
    <board>/<AREA>/<X>/FILES/*  ->  <board>/<AREA>/<X>/*    (the files of a list's entries are next to its LST now)
    a base of BOARDS or UDBOARDS (2026-12-11, docs/meta-layout-plan.md, step 2): its meta goes into _BBS, the content stays out of it
        <base>/BASE.INF, <base>/ITEMS, <base>/<shard>/IDX  ->  <base>/_BBS/BASE.INF, _BBS/ITEMS, _BBS/<shard>/IDX
        <base>/FILES/*                                      ->  <base>/*       (the files of a file base; the posts <shard>/M*.TXT stay)

    the lists, commands and art of an area or a folder (2026-12-12, step 4 of the same plan): fixed names in the place's own _BBS
        <place>/<NAME>.LST -> <place>/_BBS/INDEX.LST,   <NAME>.MEN -> _BBS/INDEX.MEN,   <NAME>.ANS .P80 .P40 .ASC -> _BBS/ENTRY.<ext>
        (an area is PFILES GFILES BOARDS UDBOARDS; a folder is a folder of its list: the folder of an entry that has a NAME.LST)

A folder that is in both places is merged (the files of both are kept); a file that is in both places stays where it
is and the other one is left behind and reported. MODULES, AREAS, BASES and DATA are removed when empty.

    python3 scripts/migrate_layout.py ftp://192.168.1.64/flash/U64BBS/GOLDEN [--dry]
    python3 scripts/migrate_layout.py /path/to/board [--dry]       (a local folder)

Run it for every board folder (SYSTEM is replaced by the new release instead).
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

    def read(self, p):
        try:
            return open(p, "rb").read()
        except OSError:
            return None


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

    def read(self, p):
        import io
        b = io.BytesIO()
        try:
            self.f.retrbinary("RETR " + p, b.write)
        except Exception:
            return None
        return b.getvalue()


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


def move_children(fs, src, dst, dry, log):
    for n in sorted(fs.ls(src) or {}):
        merge(fs, src + "/" + n, dst + "/" + n, dry, log)
    log("rmdir %s" % src)
    if not dry:
        fs.rmdir(src)


AREAS = ("PFILES", "GFILES", "BOARDS")


def children(fs, root, area, name):
    """the folders and bases a list names: (ITEM n folder|base NAME ...)"""
    d = find(fs, root + "/" + area, name) if area else None
    txt = fs.read(root + "/" + area + "/" + d + "/" + d + ".LST") if d else None
    if txt is None and area == name:
        real = find(fs, root, area)
        txt = fs.read(root + "/" + real + "/" + real + ".LST") if real else None
    out = []
    for line in (txt or b"").decode("latin1").splitlines():
        w = line.split()
        if len(w) >= 4 and w[0].upper() == "ITEM" and w[2].lower() in ("folder", "base"):
            out.append(w[3].upper())
    return out


def into_areas(fs, root, dry, log):
    """every folder and base is a child of its area: <board>/GAMES -> <board>/PFILES/GAMES; a FILES folder is emptied into its parent"""
    for area in AREAS:
        real = find(fs, root, area)
        if not real:
            continue
        todo = children(fs, root, real, real)
        seen = set()
        while todo:
            n = todo.pop(0)
            if n in seen or n in AREAS:
                continue
            seen.add(n)
            src = find(fs, root, n)
            if src:
                merge(fs, root + "/" + src, root + "/" + real + "/" + n, dry, log)
            todo += children(fs, root, real, n) if not dry else []
    pf = find(fs, root, "PFILES")           # the program folders of PFiles (they hold NAME.PF) go into FILES: <area>/FILES/<NAME>, <area>/<folder>/FILES/<NAME>
    if pf:
        base = root + "/" + pf
        for d in [base] + [base + "/" + n for n, isdir in sorted((fs.ls(base) or {}).items()) if isdir and n.upper() != "FILES"]:
            for n, isdir in sorted((fs.ls(d) or {}).items()):
                if isdir and n.upper() != "FILES" and find(fs, d + "/" + n, n + ".PF"):
                    log("PFile %s/%s -> FILES" % (d, n))
                    if not dry:
                        if not find(fs, d, "FILES"):
                            fs.mkdir(d + "/FILES")
                        merge(fs, d + "/" + n, d + "/FILES/" + n, dry, log)


def meta(fs, d, dry, log):
    """one base folder d: BASE.INF, ITEMS and the IDX of every shard into d/_BBS; the files of d/FILES into d"""
    l = fs.ls(d) or {}
    names = {n.upper(): n for n in l}
    if "BASE.INF" not in names and "ITEMS" not in names and "FILES" not in names:
        return
    todo = [(n, names[n]) for n in ("BASE.INF", "ITEMS") if n in names]
    shards = [n for n, isdir in l.items() if isdir and len(n) == 2 and all(c in "0123456789ABCDEFabcdef" for c in n)]
    for n in sorted(shards):
        if find(fs, d + "/" + n, "IDX"):
            todo.append((n + "/IDX", n + "/" + find(fs, d + "/" + n, "IDX")))
    if todo and not dry:
        if not find(fs, d, "_BBS"):
            fs.mkdir(d + "/_BBS")
        for up, real in todo:
            if "/" in up and not find(fs, d + "/_BBS", up.split("/")[0]):
                fs.mkdir(d + "/_BBS/" + up.split("/")[0])
    for up, real in todo:
        merge(fs, d + "/" + real, d + "/_BBS/" + up, dry, log)
    if "FILES" in names:
        f = d + "/" + names["FILES"]
        for n in sorted(fs.ls(f) or {}):
            merge(fs, f + "/" + n, d + "/" + n, dry, log)
        log("rmdir %s" % f)
        if not dry:
            try:
                fs.rmdir(f)
            except Exception as e:
                log("KEPT  %s (%s)" % (f, e))


def all_bases(fs, root, dry, log):
    for area in ("BOARDS", "UDBOARDS"):
        real = find(fs, root, area)
        if not real:
            continue
        for n, isdir in sorted((fs.ls(root + "/" + real) or {}).items()):
            if isdir:
                meta(fs, root + "/" + real + "/" + n, dry, log)


ART = ("ANS", "P80", "P40", "ASC")


def place(fs, d, dry, log):
    """one area or folder d: its list, commands and art go to d/_BBS under their fixed names; then the folders of its list"""
    name = d.rsplit("/", 1)[1]
    l = fs.ls(d) or {}
    names = {n.upper(): n for n in l}
    todo = []
    for ext, new in (("LST", "INDEX.LST"), ("MEN", "INDEX.MEN")) + tuple((e, "ENTRY." + e) for e in ART):
        old = name.upper() + "." + ext
        if old in names and not l[names[old]]:
            todo.append((names[old], new))
    if todo and not dry and not find(fs, d, "_BBS"):
        fs.mkdir(d + "/_BBS")
    for old, new in todo:
        merge(fs, d + "/" + old, d + "/_BBS/" + new, dry, log)
    for n, isdir in sorted(l.items()):
        if isdir and n.upper() not in ("FILES", "_BBS") and find(fs, d + "/" + n, n + ".LST"):
            place(fs, d + "/" + n, dry, log)


def lists(fs, root, dry, log):
    for area in ("PFILES", "GFILES", "BOARDS", "UDBOARDS"):
        real = find(fs, root, area)
        if real:
            place(fs, root + "/" + real, dry, log)


def migrate(fs, root, dry=False, log=print):
    root = root.rstrip("/")
    mods = find(fs, root, "MODULES")
    if mods:
        mdir = root + "/" + mods
        areas = find(fs, mdir, "AREAS")
        if areas:
            move_children(fs, mdir + "/" + areas, root, dry, log)
        move_children(fs, mdir, root, dry, log)
    data = find(fs, root, "DATA")
    if data:
        ddir = root + "/" + data
        bases = find(fs, ddir, "BASES")
        if bases:
            move_children(fs, ddir + "/" + bases, root, dry, log)
        move_children(fs, ddir, root, dry, log)
    old = find(fs, root, "USERS.SEQ")
    if old and not find(fs, root, "USERLIST.BIN"):
        log("rename %s/%s -> USERLIST.BIN" % (root, old))
        if not dry:
            fs.rename(root + "/" + old, root + "/USERLIST.BIN")
    into_areas(fs, root, dry, log)
    all_bases(fs, root, dry, log)
    lists(fs, root, dry, log)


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
