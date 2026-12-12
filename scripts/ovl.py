#!/usr/bin/env python3
"""Assemble an overlay against a core build.

    python3 scripts/ovl.py setup build/U64BBS.lab build/U64BBS.setup.ovl 24

The overlay source is src/ovl_<name>.asm. The core's labels (the .lab file of the core build) are turned into
build/core.inc, leaving out the names the overlay defines itself, and the overlay is assembled with the
core's build number (the header carries it: the board refuses an overlay made for another build).
"""
import os, re, subprocess, sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    name, lab, out, build = sys.argv[1:5]
    src = os.path.join(root, "src", f"ovl_{name}.asm")
    text = open(src).read()
    defs = set()

    def scan(txt):                                  # what the overlay defines, in the files it includes too
        defs.update(re.findall(r"^([A-Za-z][A-Za-z0-9_]*)", txt, re.M))
        for inc in re.findall(r'\.include\s+"([^"]+)"', txt):
            ip = os.path.join(root, "src", inc)
            if os.path.exists(ip):
                scan(open(ip).read())

    scan(text)
    lines = []
    for l in open(lab):
        m = re.match(r"(\S+)\s*=\s*(\$[0-9a-fA-F]+|[0-9]+)\s*$", l)     # (64tass lists small constants in decimal)
        if not m:
            continue
        n, v = m.groups()
        if n in defs or n.startswith("_") or "." in n or n in ("BUILD", "BBSVER"):
            continue
        lines.append(f"{n} = {v}")
    os.makedirs(os.path.join(root, "build"), exist_ok=True)
    inc = os.path.join(root, "build", f"core-{name}.inc")
    open(inc, "w").write("\n".join(lines) + "\n")
    tass = os.environ.get("TASS")
    if not tass:
        for c in ("tools/64tass", "tools/64tass.exe"):
            if os.access(os.path.join(root, c), os.X_OK):
                tass = os.path.join(root, c)
                break
        else:
            tass = "64tass"
    # the include is looked up next to the source: write a one-line wrapper that pulls in both
    wrap = os.path.join(root, "build", f"ovl_{name}_wrap.asm")
    open(wrap, "w").write(f'        .include "core-{name}.inc"\n        .include "../src/ovl_{name}.asm"\n')
    r = subprocess.run([tass, "-b", "-C", "-B", "-Wall", "-D", f"BUILD={build}", "-o", out, "-L", out + ".lst", wrap],
                       capture_output=True, text=True)
    errs = [l for l in r.stderr.splitlines() + r.stdout.splitlines() if "error" in l.lower()]
    if r.returncode or errs:
        print("\n".join(errs) or r.stderr, file=sys.stderr)
        sys.exit(1)
    size = os.path.getsize(out)
    # sha sits at $F000, below the vectors at $FFFA. Every other overlay must end below the state page at $EE00
    # (3,584 bytes: ED_ST, XS, MB there, EOB at $EF00; docs/overlay.md)
    limit = 0xFFA if name == "sha" else 0xE00
    if size > limit:
        print(f"overlay {name} is {size} bytes: it may hold {limit}", file=sys.stderr)
        sys.exit(1)
    print(f"built {out} ({size} bytes)")


main()
