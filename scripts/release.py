#!/usr/bin/env python3
"""release.py - build a release of Ultimate64 BBS: a disk image and a zip.

  python3 scripts/release.py [version]

The version defaults to `git describe --tags --always`, then to today's date. Needs 64tass
(tools/64tass(.exe) in this repo, or on the PATH, or $TASS) and Python 3. Output, in release/:

  U64BBS-<version>.d81   deployment path 1: mount the image on the Ultimate, LOAD"INSTALL",8,
                         RUN, and the installer writes the board into a folder of your choice
  U64BBS-<version>.zip   deployment path 2: unzip onto the Ultimate's flash or SD card:
                           U64BBS.PRG          the board (run or autostart this)
                           U64BBS/SYSTEXT/...  the board's folder with its screens
                           README.txt          the short version of both paths
  SHA256SUMS.txt         checksums of both files

Everything is rebuilt from the sources: the board and the installer are assembled, the board
and its screens are packed (mkpak.py) and the d81 is made (mkd81.py). Nothing in dist/ is read
or changed; the work happens in release/work/.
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


def assemble(tass, src, out):
    """the same switches as build.sh; the build number counts up in build/buildnum"""
    os.makedirs(os.path.join(ROOT, "build"), exist_ok=True)
    bn = os.path.join(ROOT, "build", "buildnum")
    n = int(open(bn).read().strip() or 0) + 1 if os.path.exists(bn) else 1
    open(bn, "w").write("%d\n" % n)
    cmd = [tass, "-D", "PROMPT_HOST=0", "-D", "BUILD=%d" % n, "-D", "DEMO_NODES=4", "-D", "BOARD_NODES=4",
           "-D", "TESTCON=0", "-C", "-B", "-Wall", "-o", out, os.path.join(ROOT, "src", src)]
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
    base = os.path.join(ROOT, "systext")
    out = []
    for dp, dn, fn in os.walk(base):
        dn.sort()
        for f in sorted(fn):
            if f.lower() == "readme.md" or f.startswith("."):
                continue
            rel = os.path.relpath(os.path.join(dp, f), base).replace(os.sep, "/")
            out.append((os.path.join(dp, f), "SYSTEXT/" + rel.upper()))
    return out


def add(z, name, data):
    zi = zipfile.ZipInfo(name, STAMP)
    zi.compress_type = zipfile.ZIP_DEFLATED
    zi.external_attr = 0o644 << 16
    z.writestr(zi, data)


README = """Ultimate64 BBS %(ver)s (build %(build)d)

A multinode BBS for the C64 Ultimate. Two ways to put it on the machine:

1. Copy (this zip)
   Unzip onto the Ultimate's flash or SD card so that U64BBS.PRG and the U64BBS folder sit
   side by side (for example /flash/U64BBS.PRG and /flash/U64BBS/SYSTEXT/...).
   Run U64BBS.PRG from the Ultimate's menu, or autostart it. The first run asks for the
   settings (relay host and port, the board's folder, idle times).

2. Disk image (U64BBS-%(ver)s.d81)
   Mount the image on a drive of the Ultimate, then:  LOAD"INSTALL",8  and RUN.
   The installer asks for the folder (Enter keeps /FLASH/U64BBS) and writes the board and
   its screens there.

Needs a REU of 1 MB or more and the Ultimate Command Interface (UCI) network target.
"""


def main():
    ver = version()
    tass = find_tass()
    shutil.rmtree(WORK, ignore_errors=True)
    os.makedirs(WORK)

    build = assemble(tass, "board.asm", os.path.join(WORK, "U64BBS.prg"))
    assemble(tass, "install.asm", os.path.join(WORK, "INSTALL.prg"))

    run(os.path.join("scripts", "mkpak.py"), WORK, os.path.join(WORK, "U64BBS.prg"), os.path.join(ROOT, "systext"))
    d81 = os.path.join(REL, "U64BBS-%s.d81" % ver)
    run(os.path.join("scripts", "mkd81.py"), d81, os.path.join(WORK, "U64BBS.prg"), os.path.join(ROOT, "systext"))

    zp = os.path.join(REL, "U64BBS-%s.zip" % ver)
    with zipfile.ZipFile(zp, "w") as z:
        add(z, "U64BBS.PRG", open(os.path.join(WORK, "U64BBS.prg"), "rb").read())
        for path, name in screens():
            add(z, "U64BBS/" + name, open(path, "rb").read())
        add(z, "README.txt", (README % {"ver": ver, "build": build}).replace("\n", "\r\n").encode("ascii"))

    # a look inside what was made
    with zipfile.ZipFile(zp) as z:
        assert z.testzip() is None
        names = z.namelist()
    for need in ("U64BBS.PRG", "README.txt"):
        assert need in names, need
    assert any(n.startswith("U64BBS/SYSTEXT/") for n in names), "no screens in the zip"
    if os.path.getsize(d81) != 819200:
        raise SystemExit("the d81 is not 819200 bytes")

    sums = []
    for p in (d81, zp):
        sums.append("%s  %s" % (hashlib.sha256(open(p, "rb").read()).hexdigest(), os.path.basename(p)))
    open(os.path.join(REL, "SHA256SUMS.txt"), "w").write("\n".join(sums) + "\n")
    shutil.rmtree(WORK, ignore_errors=True)

    print("release %s (build %d)" % (ver, build))
    for p in (d81, zp):
        print("  %s  %d bytes" % (os.path.relpath(p, ROOT), os.path.getsize(p)))
    print("  zip: " + ", ".join(names))


if __name__ == "__main__":
    main()
