#!/usr/bin/env python3
"""chkmsg.py - every message an overlay names (#named "NAME") must be a section of the shipped module file it is said from.
The module is the one of the overlay's MSG_DEF (SCR_DENIED: global, SCR_PROMPT: main, SCR_MBD: boards, SCR_MUD: udboards, SCR_MGF: gfiles,
SCR_MPF: pfiles, SCR_MAE: areaed); names starting UD are said from udboards (the file version of a base's message).  Exit 1 on a missing name."""
import re, glob, os, sys
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import modstrip
MOD = {'SCR_DENIED': 'global', 'SCR_PROMPT': 'main', 'SCR_MBD': 'boards', 'SCR_MUD': 'udboards', 'SCR_MGF': 'gfiles',
       'SCR_MPF': 'pfiles', 'SCR_MAE': 'areaed'}
def sections(mod):
    p = os.path.join(root, 'system', mod, 'MODULE.TXT')
    if not os.path.exists(p): return set()
    return set(re.findall(r'^\[([^\]\r\n]+)\]', open(p, encoding='latin-1').read(), re.M))
cache, bad = {}, 0
for f in sorted(glob.glob(os.path.join(root, 'src', '*.asm'))):
    t = open(f, encoding='latin-1').read()
    names = re.findall(r'#named\s+"([^"]+)"', t)
    if not names: continue
    m = re.search(r'^MSG_DEF\s*=\s*(\w+)', t, re.M)
    if not m:
        print(f"{os.path.basename(f)}: #named without MSG_DEF"); bad += 1; continue
    mod = MOD.get(m.group(1))
    if not mod:
        print(f"{os.path.basename(f)}: MSG_DEF {m.group(1)} has no module"); bad += 1; continue
    for n in names:
        mm = 'udboards' if n.startswith('UD') and mod == 'boards' else mod
        if mm not in cache: cache[mm] = sections(mm)
        if n not in cache[mm]:
            print(f"{os.path.basename(f)}: {n} is not a section of system/{mm}/MODULE.TXT"); bad += 1
# the area editor names its messages as plain strings (put_ae): .null "AExxx" in its overlays
ae = sections('areaed')
for f in sorted(glob.glob(os.path.join(root, 'src', 'ovl_area*.*')) + [os.path.join(root, 'src', 'ovl_grid.asm')]):
    for n in re.findall(r'\.null\s+"(AE[A-Z0-9]+)"', open(f, encoding='latin-1').read()):
        if n not in ae:
            print(f"{os.path.basename(f)}: {n} is not a section of system/areaed/MODULE.TXT"); bad += 1
# size: MAIN and GLOBAL have a 9,216-byte slot but a module over about 8,950 bytes is not loaded at all (every screen of it says
# SCREEN FILE MISSING; measured 2026-12-13: 8,937 loads, 8,962 does not), so the build stops above 8,940
for mod in ('main', 'global'):
    p = os.path.join(root, 'system', mod, 'MODULE.TXT')
    if os.path.exists(p) and len(modstrip.read(p)) > 8940:      # (the comment lines are not shipped)
        print(f"system/{mod}/MODULE.TXT is {len(modstrip.read(p))} bytes without its comments: more than 8,940 is not loaded"); bad += 1
# every section has a comment line above it (the description of what it says and where it is used; modstrip.py takes comments out when shipping)
for p in sorted(glob.glob(os.path.join(root, 'system', '*', 'MODULE.TXT'))):
    prev = ''
    for ln in open(p, encoding='latin-1').read().splitlines():
        if re.match(r'\[[A-Z0-9]+\]$', ln) and not prev.startswith(';'):
            print(f"{os.path.relpath(p, root)}: {ln} has no comment line above it"); bad += 1
        prev = ln
# BDPFn: the digit is patched in the overlay
print("chkmsg:", "FAIL" if bad else "ok", f"({bad} problems)")
sys.exit(1 if bad else 0)
