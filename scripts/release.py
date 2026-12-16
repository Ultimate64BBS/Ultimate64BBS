#!/usr/bin/env python3
"""release.py - build a release of Ultimate64 BBS: one zip.

  python3 scripts/release.py [version]

The version defaults to `git describe --tags --always`, then to today's date. Needs 64tass
(tools/64tass(.exe) in this repo, or on the PATH, or $TASS) and Python 3. Output, in release/:

  U64BBS-<version>.zip   unzip onto the Ultimate's flash or SD card:
                           U64BBS.PRG          the board
                           roms/u64bbs_kernal.bin   the boot Kernal ROM (src/boot.asm, written from scratch)
                           U64BBS/SYSTEM/...   the shipped modules and overlays (an upgrade replaces this)
                         (no LOCAL folder: that is yours, your screens, PFiles and the board's data)
  SHA256SUMS.txt         the checksum of the zip

The board is rebuilt from the sources first. Nothing in dist/ is read or changed; the work
happens in release/work/.
"""
import datetime
import hashlib
import os
import shutil
import subprocess
import re, sys
import zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import modstrip
from ovlnames import ovl_file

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
            return re.sub(r"-(\d+)-g[0-9a-f]+$", r"+\1", v)   # v0.1.2-45-gabc1234 -> v0.1.2+45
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
           "-D", "TESTCON=0", "-D", "BOOTSECS=0", "-C", "-B", "-Wall", "-o", out, "-l", out[:-4] + ".lab", os.path.join(ROOT, "src", src)]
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


def add(z, name, data):
    zi = zipfile.ZipInfo(name, STAMP)
    zi.compress_type = zipfile.ZIP_DEFLATED
    zi.external_attr = 0o644 << 16
    z.writestr(zi, data)


def main():
    ver = version()
    tass = find_tass()
    shutil.rmtree(WORK, ignore_errors=True)
    os.makedirs(WORK)

    build = assemble(tass, "board.asm", os.path.join(WORK, "U64BBS.prg"), ver)

    ovls = []                                    # the overlays, made against this core build
    for name in ("setup", "sha", "users", "init", "reg", "talk", "ed", "mail", "ed2", "ed3", "ep", "cc", "maint", "menu", "boards", "bedit", "vised", "visedp", "areaed", "areaed2", "msgs2", "arealst", "msgs", "msgs3", "msgs4", "msgs5", "help", "zsend", "zrecv", "adopt", "grid", "areaed3", "areadel", "boardrt", "sysui", "xfer", "status", "nets", "ftnin", "ftnw", "nmail", "bbsl", "bbsm", "vote", "votev", "news", "logon", "ccr", "ccp", "ccq", "ccx", "lastc"):
        o = os.path.join(WORK, ovl_file(name))
        run(os.path.join("scripts", "ovl.py"), name, os.path.join(WORK, "U64BBS.lab"), o, str(build))
        ovls.append((o, "SYSTEM/OVERLAYS/%s" % ovl_file(name)))

    kern = os.path.join(WORK, "u64bbs_kernal.bin")     # the boot Kernal ROM (written from scratch: src/boot.asm)
    subprocess.check_call([tass, "-b", "-Wall", "-o", kern, os.path.join(ROOT, "src", "boot.asm")], stdout=subprocess.DEVNULL)

    zp = os.path.join(REL, "U64BBS-%s.zip" % ver)
    with zipfile.ZipFile(zp, "w") as z:
        add(z, "U64BBS.PRG", open(os.path.join(WORK, "U64BBS.prg"), "rb").read())
        add(z, "roms/u64bbs_kernal.bin", open(kern, "rb").read())
        for path, name in screens():
            add(z, "U64BBS/" + name, modstrip.read(path))   # (MODULE.TXT without its comment lines)
        for path, name in ovls:
            add(z, "U64BBS/" + name, open(path, "rb").read())

    # a look inside what was made
    with zipfile.ZipFile(zp) as z:
        assert z.testzip() is None
        names = z.namelist()
    assert "U64BBS.PRG" in names, "no U64BBS.PRG in the zip"
    assert not any(n.startswith("U64BBS/LOCAL") for n in names), "LOCAL is yours: it is never in the zip"
    assert any(n.startswith("U64BBS/SYSTEM/") for n in names), "no screens in the zip"
    for need in ("setup", "sha", "init"):
        assert "U64BBS/SYSTEM/OVERLAYS/%s" % ovl_file(need) in names, "no %s overlay in the zip" % need

    # the sysop manual (PDF) beside the zip; skipped when pandoc or WeasyPrint is missing, unless REQUIRE_MANUAL=1
    pdf = os.path.join(REL, "U64BBS-%s-manual.pdf" % ver)
    r = subprocess.run([sys.executable, os.path.join(ROOT, "scripts", "mkmanual.py"), ver, "--out", pdf])
    if r.returncode and os.environ.get("REQUIRE_MANUAL") == "1":
        sys.exit("the manual could not be built (REQUIRE_MANUAL=1)")
    files = [zp] + ([pdf] if r.returncode == 0 and os.path.exists(pdf) else [])

    sums = []
    for p in files:
        sums.append("%s  %s" % (hashlib.sha256(open(p, "rb").read()).hexdigest(), os.path.basename(p)))
    open(os.path.join(REL, "SHA256SUMS.txt"), "w").write("\n".join(sums) + "\n")
    shutil.rmtree(WORK, ignore_errors=True)

    print("release %s (build %d)" % (ver, build))
    for p in files:
        print("  %s  %d bytes" % (os.path.relpath(p, ROOT), os.path.getsize(p)))
    print("  zip: " + ", ".join(names))


if __name__ == "__main__":
    main()
