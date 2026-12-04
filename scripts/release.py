#!/usr/bin/env python3
"""release.py - build a release of Ultimate64 BBS: one zip.

  python3 scripts/release.py [version]

The version defaults to `git describe --tags --always`, then to today's date. Needs 64tass
(tools/64tass(.exe) in this repo, or on the PATH, or $TASS) and Python 3. Output, in release/:

  U64BBS-<version>.zip   unzip onto the Ultimate's flash or SD card:
                           U64BBS.PRG          the board
                           U64BBS/SYSTEM/...   the shipped modules and overlays (an upgrade replaces this)
                           U64BBS/LOCAL/        yours (your screens, PFiles and the board's data): nothing here is
                                                ever shipped or overwritten
                           README.txt          how to use it
  SHA256SUMS.txt         the checksum of the zip

The board is rebuilt from the sources first. Nothing in dist/ is read or changed; the work
happens in release/work/.
"""
import datetime
import hashlib
import os
import shutil
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REL = os.path.join(ROOT, "release")
WORK = os.path.join(REL, "work")
STAMP = (2026, 1, 1, 0, 0, 0)      # fixed timestamps: the same sources give the same zip


def find_tass():
    cands = [os.environ.get("TASS"),
             os.path.join(ROOT, "tools", "64tass"), os.path.join(ROOT, "tools", "64tass.exe"),
             shutil.which("64tass"), shutil.which("64tass.exe")]
    for c in cands:
        if c and os.path.isfile(c):
            return c
    raise SystemExit("64tass not found: put it on the PATH, in tools/, or set TASS")


def version():
    if len(sys.argv) > 1:
        return sys.argv[1]
    try:
        v = subprocess.run(["git", "describe", "--tags", "--always"], cwd=ROOT, capture_output=True,
                           text=True, check=True).stdout.strip()
        if v:
            return v
    except (OSError, subprocess.CalledProcessError):
        pass
    return datetime.date.today().strftime("%Y%m%d")


def assemble(tass, src, out, ver="dev"):
    """the same switches as build.sh; the build number counts up in build/buildnum"""
    os.makedirs(os.path.join(ROOT, "build"), exist_ok=True)
    bn = os.path.join(ROOT, "build", "buildnum")
    n = int(open(bn).read().strip() or 0) + 1 if os.path.exists(bn) else 1
    if os.environ.get("BUILD_NUMBER"):
        n = int(os.environ["BUILD_NUMBER"])      # CI passes its run number
    open(bn, "w").write("%d\n" % n)
    cmd = [tass, "-D", "PROMPT_HOST=0", "-D", "BUILD=%d" % n, "-D", 'BBSVER="%s"' % ver.lstrip("v"), "-D", "DEMO_NODES=4", "-D", "BOARD_NODES=4",
           "-D", "TESTCON=0", "-C", "-B", "-Wall", "-o", out, "-l", out[:-4] + ".lab", os.path.join(ROOT, "src", src)]
    r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True)
    if r.returncode:
        sys.stderr.write(r.stdout + r.stderr)
        raise SystemExit("assembling %s failed" % src)
    w = (r.stdout + r.stderr).count(": warning:")
    if w:
        print("  %s: %d assembler warnings (not errors)" % (src, w))
    return n


def run(*args):
    r = subprocess.run([sys.executable] + list(args), cwd=ROOT, capture_output=True, text=True)
    if r.returncode:
        sys.stderr.write(r.stdout + r.stderr)
        raise SystemExit("%s failed" % os.path.basename(args[0]))
    return r.stdout


def screens():
    """(path on disk, name inside the board's folder) for every screen file, upper case like
    the installer writes them"""
    base = os.path.join(ROOT, "system")
    out = []
    for dp, dn, fn in os.walk(base):
        dn.sort()
        for f in sorted(fn):
            if f.lower() == "readme.md" or f.startswith("."):
                continue
            rel = os.path.relpath(os.path.join(dp, f), base).replace(os.sep, "/")
            out.append((os.path.join(dp, f), "SYSTEM/" + rel.upper()))
    return out


LOCAL_README = """This folder is yours. An upgrade never touches it.

A file here hides the file of the same name in SYSTEM (same place): your own screens,
menus (NAME.MEN), command lines of your own (a LOCAL NAME.MEN), lists (NAME.LST) and your own MODULE.TXT sections (LOCAL/MODULES).
MODULES/ holds those, one folder per module, and MODULES/PFILES/<NAME>/ the PFiles you install
(a PFile and its PFILE.INF).
The board writes here: DATA/ (the accounts, the PFiles' stores, the daily log) and the lists you change
with the area commands (A, AT, K, ML, X). Back up this folder and nothing else (and /FLASH/CONFIG).
"""


def add(z, name, data):
    zi = zipfile.ZipInfo(name, STAMP)
    zi.compress_type = zipfile.ZIP_DEFLATED
    zi.external_attr = 0o644 << 16
    z.writestr(zi, data)


README = """Ultimate64 BBS %(ver)s (build %(build)d)

A multinode BBS for the C64 Ultimate.

Unzip onto the Ultimate's flash or SD card so that U64BBS.PRG and the U64BBS folder sit
side by side (for example /flash/U64BBS.PRG and /flash/U64BBS/SYSTEM/...).
Run U64BBS.PRG from the Ultimate's menu. The first run asks for the
settings (relay host and port, the board's folder, idle times).

Needs a REU of 1 MB or more and the Ultimate Command Interface (UCI) network target.
"""


def main():
    ver = version()
    tass = find_tass()
    shutil.rmtree(WORK, ignore_errors=True)
    os.makedirs(WORK)

    build = assemble(tass, "board.asm", os.path.join(WORK, "U64BBS.prg"), ver)

    ovls = []                                    # the overlays, made against this core build
    for name in ("setup", "sha", "users", "init", "reg", "talk", "ed", "mail", "ed2", "ed3", "ed4", "cc", "maint", "menu", "sound"):
        o = os.path.join(WORK, "%s.OVL" % name.upper())
        run(os.path.join("scripts", "ovl.py"), name, os.path.join(WORK, "U64BBS.lab"), o, str(build))
        ovls.append((o, "SYSTEM/OVERLAYS/%s.OVL" % name.upper()))

    zp = os.path.join(REL, "U64BBS-%s.zip" % ver)
    with zipfile.ZipFile(zp, "w") as z:
        add(z, "U64BBS.PRG", open(os.path.join(WORK, "U64BBS.prg"), "rb").read())
        for path, name in screens():
            add(z, "U64BBS/" + name, open(path, "rb").read())
        for path, name in ovls:
            add(z, "U64BBS/" + name, open(path, "rb").read())
        add(z, "U64BBS/LOCAL/README.TXT", LOCAL_README.replace("\n", "\r\n").encode("ascii"))
        add(z, "README.txt", (README % {"ver": ver, "build": build}).replace("\n", "\r\n").encode("ascii"))

    # a look inside what was made
    with zipfile.ZipFile(zp) as z:
        assert z.testzip() is None
        names = z.namelist()
    for need in ("U64BBS.PRG", "README.txt"):
        assert need in names, need
    assert any(n.startswith("U64BBS/SYSTEM/") for n in names), "no screens in the zip"
    for need in ("SETUP", "SHA", "INIT"):
        assert "U64BBS/SYSTEM/OVERLAYS/%s.OVL" % need in names, "no %s overlay in the zip" % need

    sums = []
    for p in (zp,):
        sums.append("%s  %s" % (hashlib.sha256(open(p, "rb").read()).hexdigest(), os.path.basename(p)))
    open(os.path.join(REL, "SHA256SUMS.txt"), "w").write("\n".join(sums) + "\n")
    shutil.rmtree(WORK, ignore_errors=True)

    print("release %s (build %d)" % (ver, build))
    for p in (zp,):
        print("  %s  %d bytes" % (os.path.relpath(p, ROOT), os.path.getsize(p)))
    print("  zip: " + ", ".join(names))


if __name__ == "__main__":
    main()
