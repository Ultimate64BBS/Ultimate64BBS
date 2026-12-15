"""ovlnames.py - the file name of an overlay: NN-NAME.OVL, NN the slot in two decimal digits (2026-12-15).

The board opens the pattern NN*.OVL (src/ovl.asm, ovl_pat), so only the number counts and the rest of the name is for people;
the core holds no table of names. The slot of each overlay is its OVL_<NAME> constant in src/ovl.asm."""
import os, re

_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def slots():
    out = {}
    for line in open(os.path.join(_ROOT, "src", "ovl.asm"), encoding="latin1"):
        m = re.match(r"OVL_([A-Z0-9]+)\s*=\s*(\d+)\b", line)
        if m:
            out[m.group(1)] = int(m.group(2))
    return out


def ovl_file(name):
    """'init' -> '03-INIT.OVL'"""
    n = name.upper()
    return "%02d-%s.OVL" % (slots()[n], n)


if __name__ == "__main__":
    import sys
    for a in sys.argv[1:]:
        print(ovl_file(a))
