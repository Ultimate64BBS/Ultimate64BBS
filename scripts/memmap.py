#!/usr/bin/env python3
"""Memory map of the board, read from the 64tass listing and label file.

    python3 scripts/memmap.py            print the map as markdown
    python3 scripts/memmap.py --check    also exit 1 if a block overlaps another or the program is too big

Needs build/U64BBS.lst and build/U64BBS.lab (PROG=board ./build.sh).
"""
import os
import re
import sys

LST = "build/U64BBS.lst"
LAB = "build/U64BBS.lab"
NODES = 4                       # BOARD_NODES of the build (build.sh DEMO_NODES default)

# fixed areas that are not .virtual blocks: (name, first, last)
FIXED = [
    ("transient screen buffer", 0x7600, 0x99FF),
    ("node output buffers", 0x9A00, 0x9A00 + 0x100 * (NODES + 1) - 1),
    ("console, keyboard, IRQ code (in the program file, kfcode.asm)", 0xA000, 0xA4FF),
    ("MCI string variables v100-v126 (mci.asm bi_gstr; cleared at start); v130-v189 are views of the rows v107-v126: number, handle, level+calls", 0xA500, 0xA85F),
    ("MCI numeric variables v90-v95 (mci.asm bi_gnum; cleared at start)", 0xCF80, 0xCF8B),
    ("F2 View buffers: caller keys in chat, the two rows (view.asm)", 0xCF8C, 0xCFFB),
    ("node input rings", 0xC700, 0xC700 + 0x100 * NODES - 1),
    ("command parser variables", 0x9F00, 0x9FFF),
    ("command tables of MAIN and GLOBAL (CMD_END: the areas' tables are in REU bank 102)", 0xB600, 0xB8FF),
    ("CMD_P: the slot the table of an area is fetched into (ar_get), 1,280 bytes at most", 0xB900, 0xBDFF),
    ("PFile tables (pfile.asm)", 0xB400, 0xB4FF),
    ("PFile scratch (pfile.asm)", 0xB500, 0xB5FF),
    ("PFile state block (pfile.asm)", 0xCB00, 0xCBFF),
    ("MCI registers (64 bytes per node, mci.asm RG_HI)", 0xCE00, 0xCF7F),
    ("SHA-256 workspace (sha256vars.asm)", 0xFA00, 0xFBBF),
    ("screen cache names (screen.asm sc_dname, sc_ddir)", 0xFC60, 0xFE5F),
    ("menu text (MENU_BUF)", 0xA860, 0xAFFF),
    ("per-node text buffers (omsg, inbox, lbuf, rg_name, rg_pw; cleared at start)", 0xB000, 0xB3FF),
    ("overlay window (overlays are assembled for $E000)", 0xE000, 0xEFFF),
]
# where each .virtual block may live: the area the design table (docs/design.md) gives it
ALLOWED = {
    "uci": (0xC000, 0xC3FF),
    "mux": (0xC400, 0xC6FF),
    "mci": (0xCC00, 0xCDFF),
    "sha256": (0xFA00, 0xFBBF),
}


def labels():
    syms = {}
    for line in open(LAB):
        m = re.match(r"(\S+)\s*=\s*\$([0-9a-fA-F]+)", line)
        if m:
            syms[m.group(1)] = int(m.group(2), 16)
    return syms


def listing():
    """bytes per source file, from the addresses in the listing (the listing shows only a few bytes of
    each .fill or .text line, so counting bytes would undercount)"""
    segs = []                   # (file, first address, next address)
    cur = None
    stack = []
    prev = None
    for line in open(LST, errors="replace"):
        m = re.match(r";\*+\s+Processing (?:input )?file: (\S+)", line)
        if m:
            stack.append(m.group(1))
            cur = stack[-1]
            continue
        if re.match(r";\*+\s+Return to file: (\S+)", line):
            if stack:
                stack.pop()
            cur = stack[-1] if stack else cur
            continue
        f = line.split("\t")
        if not re.match(r"^[.>][0-9a-f]{4}$", f[0]):
            continue
        addr = int(f[0][1:], 16)
        if addr >= 0xC000:      # variables in .virtual blocks take no room in the program
            continue
        if prev is not None and prev[0] == cur:
            prev[2] = addr
        else:
            prev = [cur, addr, addr]
            segs.append(prev)
    # the last line of a segment is as long as the gap to the next segment's first line
    files = {}
    for i, (name, a, b) in enumerate(segs):
        if i + 1 < len(segs) and segs[i + 1][1] >= b and segs[i + 1][1] - b < 0x4000:
            b = segs[i + 1][1]
        files[name] = files.get(name, 0) + max(0, b - a)
    return files


def virtual_blocks(syms):
    """each .virtual block of the sources: the labels declared in it give its extent"""
    blocks = []
    for name in ("mux", "mci", "uci", "sha256", "screen", "reu", "dos", "users", "log", "register", "config", "kfree"):
        path = f"src/{name}.asm"
        try:
            lines = open(path).read().split("\n")
        except OSError:
            continue
        inside = False
        found = []
        for ln in lines:
            if re.search(r"\.virtual\b", ln):
                inside = True
                found = []
                continue
            if inside and re.search(r"\.endv(irtual)?\b", ln):
                inside = False
                addrs = [syms[x] for x in found if x in syms]
                if addrs:
                    blocks.append((name, min(addrs), max(addrs)))
                continue
            if inside:
                m = re.match(r"([A-Za-z_][A-Za-z0-9_]*)\b", ln)
                if m:
                    found.append(m.group(1))
    return blocks


SHA_OVL = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build", "U64BBS.sha.ovl")


def main():
    check = "--check" in sys.argv
    syms = labels()
    files = listing()
    blocks = virtual_blocks(syms)
    bad = []

    prog_end = syms["program_end"]
    tr = 0x7600
    kf_end = syms["kf_end"]

    out = []
    out.append("# Memory map\n")
    out.append("Generated by `scripts/memmap.py` from the assembler listing of the board build. "
               "Do not edit by hand; run it again after a change.\n")
    out.append("## Program image\n")
    out.append(f"- Load address `$0801`, ends at `${prog_end:04X}` ({prog_end - 0x0801} bytes, "
               f"the {kf_end - 0xA000} byte console code is assembled at `$A000` and follows after a gap of zeros in the file; "
               f"it is not part of this size).")
    out.append(f"- Screen buffers begin at `${tr:04X}`: **{tr - prog_end} bytes of headroom** before the build fails.")
    out.append(f"- The console code at `$A000` ends at `${kf_end:04X}`: **{0xA500 - kf_end} bytes of room** before the MCI string variables.\n")
    if prog_end > tr:
        bad.append("the program has grown into the screen buffers")
    if kf_end > 0xA500:
        bad.append("the console code has grown past $A4FF")

    out.append("## Code and data emitted per source file\n")
    out.append("| File | Bytes |")
    out.append("| --- | ---: |")
    for name, n in sorted(files.items(), key=lambda kv: -kv[1]):
        out.append(f"| `{name}` | {n} |")
    out.append(f"| **total** | **{sum(files.values())}** |\n")
    out.append("Sizes are measured from addresses, so they include data tables and the padding between them. "
               "`src/kfcode.asm` is the console code that runs at `$A000` (it is in the program file; kfree.asm only boots it).\n")

    out.append("## RAM blocks (fixed addresses, not part of the program file)\n")
    out.append("| Range | Use | Declared in |")
    out.append("| --- | --- | --- |")
    used = []
    for name, a, b in FIXED:
        used.append((a, b, name))
    for src, a, b in blocks:
        key = src
        allowed = ALLOWED.get(key)
        if allowed and not (allowed[0] <= a and b <= allowed[1]):
            bad.append(f"{key}: variables ${a:04X}-${b:04X} lie outside ${allowed[0]:04X}-${allowed[1]:04X}")
        if allowed:             # the whole declared area is reserved: the last variable may be a buffer
            slack = allowed[1] - b
            used.append((allowed[0], allowed[1], f"{key} variables (last label ${b:04X}; the bytes after it are not all free: the last label may be a buffer, and src/bss.inc uses some pockets)"))
        else:
            used.append((a, b, f"{key} variables"))
    seen = set()
    merged = []
    for a, b, name in sorted(used):
        if (a, b) in seen:
            continue
        seen.add((a, b))
        merged.append((a, b, name))
    used = merged
    for a, b, name in used:
        out.append(f"| `${a:04X}-${b:04X}` | {name} | |")
    out.append("")
    for i, (a, b, n) in enumerate(used):
        for a2, b2, n2 in used[i + 1:]:
            if a2 <= b and a <= b2:
                bad.append(f"overlap: {n} ${a:04X}-${b:04X} and {n2} ${a2:04X}-${b2:04X}")
    out.append("A variable block reserves its whole declared area, because its last label may be a buffer of unknown length.\n")

    out.append("## Free RAM\n")
    out.append("| Range | Bytes | Note |")
    out.append("| --- | ---: | --- |")
    spans = [(prog_end, tr - 1, "program headroom")]
    taken = sorted((a, b) for a, b, _ in used if 0x7600 <= a < 0xD000)
    pos = 0x7600
    for a, b in taken:
        if a > pos:
            spans.append((pos, a - 1, "free"))
        pos = max(pos, b + 1)
    if pos < 0xD000:
        spans.append((pos, 0xCFFF, "free"))
    for a, b, note in spans:
        out.append(f"| `${a:04X}-${b:04X}` | {b - a + 1} | {note} |")
    out.append("")
    high = [n for n, a in syms.items() if 0xD000 <= a < 0xFFFA and not n.startswith(("UCI_", "REU_", "K_"))]
    shasz = os.path.getsize(SHA_OVL) if os.path.exists(SHA_OVL) else 0
    free_sha = 0xF000 + shasz
    out.append("`$E000-$FFF9` is RAM while the ROMs are banked out (8186 bytes): the overlay window takes `$E000-$EFFF`; "
               f"SHA-256 (SHA.OVL, {shasz} bytes) stays resident at `$F000` and may grow up to `$F9FF` (its variables start at `$FA00`). "
               f"Free there: `${free_sha:04X}-$F919` ({0xF91A - free_sha} bytes). `$F91A-$F9FF` holds the log line, DOS and user buffers, `$FA00-$FBBF` SHA's variables, "
               "`$FBC0-$FBEF` the profile folder (dos_prof) and `$FBF0-$FBFF` the name of the entry picked in a list (it_nm); `$FC00-$FC53` is the PFile service table "
               "(`$FC54-$FC5C` is api_caps, a routine INIT writes there; `$FC5D-$FC5F` free); `$FE60-$FFF9` is taken by the config buffer, the area names, the command line and the overlay tables "
               "(src/bss.inc lists every buffer: a new one goes there, by hand). "
               "The vectors at `$FFFA-$FFFF` are the board's own.\n")

    text = "\n".join(out)
    print(text)
    if bad:
        print("\nPROBLEMS:", file=sys.stderr)
        for b in bad:
            print("  " + b, file=sys.stderr)
        if check:
            sys.exit(1)


main()
