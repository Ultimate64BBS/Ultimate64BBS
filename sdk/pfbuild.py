#!/usr/bin/env python3
"""pfbuild.py - assemble a PFile with 64tass, check it, and lay out the package folder.

  python3 sdk/pfbuild.py examples/hello.asm HELLO [--out addons] [--title "Hello"]

Writes <out>/<NAME>/<NAME>.PF and PFILE.INF (title, ABI, size, CRC-32), and prints the ITEM line for the
area file.  Copy the <NAME> folder into the area (or folder) that lists it, for example BOARD/PFILES/<NAME>/, and add the line to that place's _BBS/INDEX.LST."""
import argparse, os, subprocess, sys, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pfcheck

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("source")
    ap.add_argument("name", help="up to 8 letters and digits")
    ap.add_argument("--out", default="addons")
    ap.add_argument("--title", default=None)
    ap.add_argument("--author", default="")
    ap.add_argument("--version", default="1")
    a = ap.parse_args()
    name = a.name.upper()
    if not (1 <= len(name) <= 8 and name.isalnum()):
        sys.exit("name: 1-8 letters and digits")
    folder = os.path.join(a.out, name)
    os.makedirs(folder, exist_ok=True)
    pf = os.path.join(folder, name + ".PF")
    r = subprocess.run(["64tass", "-b", "-C", "-B", "-I", os.path.dirname(os.path.abspath(__file__)), "-o", pf, a.source], capture_output=True, text=True)
    sys.stdout.write(r.stdout)
    sys.stderr.write(r.stderr)
    if r.returncode:
        sys.exit("64tass failed")
    data = open(pf, "rb").read()
    errs, warns = pfcheck.check(data)
    for w in warns:
        print("warning:", w)
    if errs:
        for e in errs:
            print("ERROR:", e)
        sys.exit(1)
    title = a.title or name
    with open(os.path.join(folder, "PFILE.INF"), "w", newline="\r\n") as f:
        f.write("TITLE %s\nABI %d\nVERSION %s\nAUTHOR %s\nSIZE %d\nCRC %08X\n"
                % (title, data[2] | data[3] << 8, a.version, a.author, len(data), zlib.crc32(data) & 0xFFFFFFFF))
    print("%s: %d bytes, CRC %08X" % (pf, len(data), zlib.crc32(data) & 0xFFFFFFFF))
    print("area line:  ITEM  1  pfile %s %s" % (name, title))
if __name__ == "__main__":
    main()
