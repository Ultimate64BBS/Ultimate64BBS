#!/usr/bin/env python3
"""Move a board's own texts to the GLOBAL module (docs/global-module-plan.md).

    python3 scripts/migrate_global.py <MODULES folder of the board or of LOCAL> [--apply]

Before this version the global commands lived in MAIN (GLOBAL.MEN and most message sections) and NEWUSER (the EU/EA tables).
They are the module GLOBAL now. The script finds the sections the shipped GLOBAL module has (system/modules/global/MODULE.TXT),
takes the ones the board's MAIN and NEWUSER MODULE.TXT also have, and puts them into GLOBAL/MODULE.TXT of the board (the
board's styled copy, not the shipped one). A MAIN/GLOBAL.MEN moves to GLOBAL/GLOBAL.MEN. [ROW] stays in MAIN as well (the main
menu uses it too). Without --apply it only says what it would do. File names are matched without regard to case."""
import os, re, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))
SHIPPED = os.path.join(HERE, "..", "system", "modules", "global", "MODULE.TXT")
BOTH = {"ROW"}                 # a section both modules need: copied, not moved
SEC = re.compile(r"(?m)^(?=\[[A-Z0-9]+\]\r?$)")


def find(folder, name):
    """the file of that name in the folder, whatever its case"""
    if not os.path.isdir(folder):
        return None
    for f in os.listdir(folder):
        if f.upper() == name.upper():
            return os.path.join(folder, f)
    return None


def sections(text):
    return [p for p in SEC.split(text) if p]


def name_of(part):
    m = re.match(r"\[([A-Z0-9]+)\]", part)
    return m.group(1) if m else None


def main(argv):
    if not argv or argv[0].startswith("-"):
        print(__doc__)
        return 2
    mods, apply = argv[0], "--apply" in argv
    shipped = {name_of(p) for p in sections(open(SHIPPED, encoding="latin1", newline="").read()) if name_of(p)}
    gdir = os.path.join(mods, "GLOBAL")
    moved, copied = [], []
    for sub in ("MAIN", "NEWUSER"):
        src = find(os.path.join(mods, sub) if find(mods, sub) is None else find(mods, sub), "MODULE.TXT")
        if not src:
            continue
        text = open(src, encoding="latin1", newline="").read()
        keep, take = [], []
        for p in sections(text):
            n = name_of(p)
            if n in shipped:
                take.append(p if p.endswith("\n") else p + "\r\n")
                if n in BOTH:
                    keep.append(p)
                    copied.append(n)
                else:
                    moved.append(n)
            else:
                keep.append(p)
        if take:
            print(f"{src}: {len(take)} sections to GLOBAL")
            if apply:
                os.makedirs(gdir, exist_ok=True)
                dst = find(gdir, "MODULE.TXT") or os.path.join(gdir, "MODULE.TXT")
                old = open(dst, encoding="latin1", newline="").read() if os.path.exists(dst) else ""
                if old and not old.endswith("\n"):
                    old += "\r\n"
                have = {name_of(p) for p in sections(old)}
                add = [p for p in take if name_of(p) not in have]
                open(dst, "w", encoding="latin1", newline="").write(old + "".join(add))
                shutil.copy(src, src + ".bak")
                open(src, "w", encoding="latin1", newline="").write("".join(keep))
    men = find(find(mods, "MAIN") or mods, "GLOBAL.MEN")
    if men:
        print(f"{men} -> GLOBAL/GLOBAL.MEN")
        if apply:
            os.makedirs(gdir, exist_ok=True)
            dst = os.path.join(gdir, "GLOBAL.MEN")
            if not os.path.exists(dst):
                shutil.move(men, dst)
    if not (moved or copied or men):
        print("nothing to move")
    print("done" if apply else "dry run: nothing changed (--apply does it; the old MODULE.TXT files are kept as .bak)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
