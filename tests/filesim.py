#!/usr/bin/env python3
"""filesim.py - exercises the file bases (UDBOARDS) command by command with dialog.py and prints the board's answers, with a few checks.

    python3 tests/filesim.py [scenario]       scenarios: basic, levels, many, edge  (default: all)
"""
import os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts"))
from sim import check, ROOT
import boardsim
from boardsim import P
from dialog import dialog, show, strip
import mkfilebase


def filevfs(fs, nfiles=3, base=b"TESTFILE", title=b"Test files", extra=()):
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"UD 1 area UDBOARDS\r\nUL 1 entry UL\r\n"
    vfs[b"LOCAL/UDBOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "udboards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[b"LOCAL/UDBOARDS/_BBS/INDEX.LST"] = b"ITEM 0 base " + base + b" " + title + b"\r\n" + b"".join(extra)
    files = [(b"FILE%02d.BIN" % i, bytes((i * 31 + j) & 255 for j in range(100 + i)), b"Description of file %d" % i) for i in range(1, nfiles + 1)]
    for rel, data in mkfilebase.make(files, b"Sysop", b"12/11 10:00").items():
        vfs[b"LOCAL/UDBOARDS/" + base + b"/" + rel] = data
    return vfs


def run_dialog(prg, vfs, lines, level=3, title=""):
    print("\n##### %s (level %d)" % (title, level))
    answers, ok, relay, uci = dialog(prg, vfs, lines, level)
    show(answers)
    if not ok:
        print("  !! the dialog did not finish")
    return answers, ok, uci


def basic(prg, fs):
    vfs = filevfs(fs, 3)
    return run_dialog(prg, vfs, ["ud", "1", "l", "s", "r 1", "r 99", "r 0", "dl 99", "dl 0", "dl x", "dl", "n", "?", "q", "q"], 3, "basic")


def levels(prg, fs):
    vfs = filevfs(fs, 3)
    for lv in (0, 1):
        run_dialog(prg, vfs, ["ud", "1", "l", "u", "d 1", "k 1", "e 1", "m 1 OTHER", "rb", "a", "kl 1", "p", "q", "q"], lv, "levels")


def many(prg, fs):
    vfs = filevfs(fs, 40)
    run_dialog(prg, vfs, ["ud", "1", "l", "s", "n", "r 40", "r 41", "q", "q"], 3, "many files")


def edge(prg, fs):
    vfs = filevfs(fs, 3)
    run_dialog(prg, vfs, ["ud", "1", "k 2", "l", "r 2", "dl 2", "ud 2", "l", "k 9", "ud 9", "k", "ud", "q", "q"], 3, "delete / undelete")


def killtree(prg, fs):
    """KL on a base answered Y takes its whole folder tree (posts, index, files), so the name can be added again; N keeps the data"""
    vfs = filevfs(fs, 3)
    vfs[b"LOCAL/UDBOARDS/TESTFILE/EXTRA/DEEP/x.txt"] = b"deep"          # a folder inside a folder
    answers, ok, relay, uci = dialog(prg, vfs, ["ud", "kl 1", b"y", "a testfile 1 Again", "l", "q", "q"], 3)
    show(answers)
    files = getattr(uci, "files", {})
    left = sorted(k for k in files if "/UDBOARDS/TESTFILE/" in k)
    print("  left of the tree after Y and the re-add:", left)
    r = check("finished", ok)
    r &= check("Deleted. shown", any(b"Deleted." in a for _, a in answers), "")
    r &= check("re-add said Added.", any(b"Added." in a for _, a in answers), "")
    r &= check("none of the old data is left", not any("FILE01" in k or "EXTRA" in k or "00/" in k for k in left), str(left))
    return r


def adoptbase(prg, fs):
    """KL answered N takes the entry out of the list but keeps the folder; A with the same name adopts it again: the base opens with its posts"""
    vfs = filevfs(fs, 3)
    answers, ok, relay, uci = dialog(prg, vfs, ["ud", "kl 1", b"n", "a testfile 1 Again", "1", "l", "q", "q", "q"], 3)
    show(answers)
    files = getattr(uci, "files", {})
    r = check("finished", ok)
    r &= check("the adopt said Added.", any(b"Added." in a for _, a in answers), "")
    r &= check("the base opens with its three files", any(b"FILE03.BIN" in a for _, a in answers), "")
    r &= check("the data was never touched", "/FLASH/U64BBS/LOCAL/UDBOARDS/TESTFILE/FILE02.BIN" in files, "")
    return r


if __name__ == "__main__":
    fs = boardsim.systext()
    prg = boardsim.build(2)
    which = sys.argv[1:] or ["basic", "levels", "many", "edge", "killtree", "adoptbase"]
    for w in which:
        globals()[w](prg, fs)

