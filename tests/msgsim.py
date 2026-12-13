#!/usr/bin/env python3
"""msgsim.py - exercises the message boards (BOARDS) command by command with dialog.py and prints the board's answers.

    python3 tests/msgsim.py [scenario ...]       scenarios: basic, levels, edge, delete  (default: all)
"""
import os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts"))
from sim import check, ROOT
import boardsim
from boardsim import P
from dialog import dialog, show, strip
import mkbase


def boardvfs(fs, extra_bases=True):
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"BD 1 area BOARDS\r\nUL 1 entry UL\r\n"
    vfs[b"LOCAL/BOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "boards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[b"LOCAL/BOARDS/_BBS/INDEX.LST"] = b"ITEM 0 base GEN General\r\nITEM 0 base OTH Other\r\n"
    msgs = [
        (0, b"Boss", b"12/10 09:00", b"Welcome", b"Welcome to the board.\nBe nice."),
        (1, b"Alice", b"12/10 09:30", b"Re: Welcome", b"Thanks, glad to be here."),
        (1, b"Bob", b"12/10 10:00", b"Re: Welcome", b"Hello all."),
        (0, b"Alice", b"12/10 11:00", b"Second thread", b"A question about the C64."),
        (0, b"Bob", b"12/11 08:00", b"Third thread", b"Line one\nLine two\nLine three"),
    ]
    for rel, data in mkbase.build(msgs).items():
        vfs[b"LOCAL/BOARDS/GEN/" + rel] = data
    for rel, data in mkbase.build([]).items():
        vfs[b"LOCAL/BOARDS/OTH/" + rel] = data
    return vfs


def run_dialog(prg, vfs, lines, level=3, title=""):
    print("\n##### %s (level %d)" % (title, level))
    answers, ok, relay, uci = dialog(prg, vfs, lines, level)
    show(answers)
    if not ok:
        print("  !! the dialog did not finish")
    return answers, ok, uci


def basic(prg, fs):
    vfs = boardvfs(fs)
    answers, ok, uci = run_dialog(prg, vfs, ["bd", "1", "l", "s", "r 1", "r 4", "r 99", "n", ">", "<", "q", "q"], 3, "basic")
    A = [x[1] for x in answers]
    ok &= check("finished", ok)
    ok &= check("a base is entered from the list and shows its threads", b"Third thread" in A[1] and b"Welcome (+2)" in A[1])
    ok &= check("L lists the boards", b"1 General" in A[2] and b"2 Other" in A[2])
    ok &= check("S scans the threads", b"Second thread" in A[3])
    ok &= check("R 1 reads the thread with its two responses", b"Item: 1/1" in A[4] and b"Item: 1/2" in A[4] and b"Hello all." in A[4] and b"End of item" in A[4])
    ok &= check("R of a number past the last: No such message.", b"No such message." in A[5] and b"No such message." in A[6])
    ok &= check("N reads the next message", b"Item: 2" in A[7] and b"A question about the C64." in A[7])
    ok &= check("> goes to the next board (empty)", b"There are no messages." in A[8] and b"(2) Other" in A[8])
    ok &= check("< goes back", b"Third thread" in A[9])
    return ok


def post(prg, fs):
    vfs = boardvfs(fs)
    answers, ok, uci = run_dialog(prg, vfs, ["bd", "1", "p", "My new topic", (b"This is the body.\r.s\r", "General: $"), "s", "r 4", "res", (b"A reply to it.\r.s\r", "General: $"),
                                             "s", "d 4", "s", "ud 4", "s", "rb", "s"], 3, "post")
    A = [x[1] for x in answers]
    ok &= check("finished", ok)
    ok &= check("P: subject, text, saved as the next item", b"Posted as item 4." in A[4])
    ok &= check("the new thread is first in S", b"4    My new topic" in A[5])
    ok &= check("R 4 shows it", b"This is the body." in A[6])
    ok &= check("RES answers the message read", b"Response posted." in A[8] and b"My new topic (+1)" in A[9])
    ok &= check("D 4 hides the thread", b"Message deleted." in A[10] and b"My new topic" not in A[11])
    ok &= check("UD 4 brings it back with its response", b"Message restored." in A[12] and b"My new topic (+1)" in A[13])
    ok &= check("RB rebuilds and the list is the same", b"Index rebuilt" in A[14] and b"My new topic (+1)" in A[15] and b"Welcome (+2)" in A[15])
    return ok


def txt(answers, line):
    return b"".join(a for l, a in answers if l == line)


def move(prg, fs):
    vfs = boardvfs(fs)
    answers, ok, uci = run_dialog(prg, vfs, ["bd", "1", "m 2 9", "s", "m 2 1", "m 2", "m 2 2", "s", ">", "s", "<", "m 1/1 oth", "s", ">", "s", "m 1 nosuch", "s"], 3, "move")
    A = [x[1] for x in answers]
    ok &= check("finished", ok)
    ok &= check("M n <a number past the list>: No such board., nothing moved", b"No such board." in A[2] and b"Second thread" in A[3])
    ok &= check("M n <this board's own number>: usage", b"Usage: M n BASE" in A[4])
    ok &= check("M n alone: usage", b"Usage: M n BASE" in A[5])
    ok &= check("M n <board number>: copied, gone from here", b"Copied to the other base." in A[6] and b"Second thread" not in A[7])
    ok &= check("the thread is in board 2", b"Second thread" in A[9])
    stray = [k for k in uci.files if "/BOARDS/" in k.upper() and "/BOARDS/GEN/" not in k.upper() and "/BOARDS/OTH/" not in k.upper() and not k.upper().endswith(".LST") and not k.upper().endswith(".MEN")]
    ok &= check("no folder was made for a number", not stray, str(stray)[:200])
    ok &= check("M n <name> still works (a response goes as a new thread)", b"Copied to the other base." in A[11] and b"Welcome (+1)" in A[12])
    ok &= check("the second thread there keeps its own From, Date and Subject (not the last thread's)", b"Re: Welcome" in A[14] and b"09:30" in A[14])
    ok &= check("M n <a name that no list has>: No such board., no folder made", b"No such board." in A[15] and not [k for k in uci.files if "NOSUCH" in k.upper()], A[15][-80:])
    return ok


def levels(prg, fs):
    vfs = boardvfs(fs)
    answers, ok, uci = run_dialog(prg, vfs, ["bd", "1", "d 1", "ud 1", "e 1", "m 1 oth", "rb", "a", "kl", "at", "x", "res", "r 1/9", "r 1/2", "p", "", "q"], 1, "levels")
    A = [x[1] for x in answers]
    ok &= check("finished", ok)
    ok &= check("a level 1 caller is refused D UD E M RB A KL AT X", all(b"not been cleared" in A[i] for i in range(2, 11)))
    ok &= check("RES before reading a message: read first", b"Read a message first" in A[11])
    ok &= check("R 1/9: No such message.", b"No such message." in A[12])
    ok &= check("R 1/2 reads a response", b"Hello all." in A[13])
    ok &= check("P with an empty subject cancels", b"Cancelled." in A[15])
    return ok


def writelv(prg, fs):
    vfs = boardvfs(fs)
    vfs[b"LOCAL/BOARDS/_BBS/INDEX.LST"] = b"ITEM 1/2 base GEN General\r\nITEM 0 base OTH Other\r\n"
    answers, ok, uci = run_dialog(prg, vfs, ["bd", "1", "r 1", "p", "q", "q"], 1, "writelv level 1")
    A = [x[1] for x in answers]
    ok &= check("level 1 reads a base of write level 2 but may not post", b"Welcome" in A[2] and b"may not write" in A[3], A[3][-120:])
    answers, ok2, uci = run_dialog(prg, vfs, ["bd", "1", "p", "", "q", "q"], 2, "writelv level 2")
    A = [x[1] for x in answers]
    ok &= check("level 2 may post (Subject asked, empty cancels)", b"Cancelled." in A[3] and b"may not" not in A[2], A[2][-100:])
    return ok and ok2


def remove(prg, fs):
    """KL (AREADEL.OVL): a set goes at once, a single base asks Delete files too? and takes its folder"""
    vfs = boardvfs(fs)
    vfs[b"LOCAL/BOARDS/_BBS/INDEX.LST"] = b"ITEM 0 base AA One\r\nITEM 0 base BB Two\r\nITEM 0 base CC Three\r\nITEM 0 base DD Four\r\n"
    vfs[b"LOCAL/BOARDS/AA/_BBS/ITEMS"] = b"0\r\n"
    answers, ok, uci = run_dialog(prg, vfs, ["bd", "kl 2-3", "l", ("kl 1", "Delete files too"), ("y", "Deleted"), "l", "kl 9", "q"], 3, "remove")
    A = [x[1] for x in answers]
    ok &= check("finished", ok)
    ok &= check("KL 2-3 removes two entries at once", b"Removed 2 entries" in A[1] and b"Two" not in A[2] and b"Three" not in A[2] and b"One" in A[2] and b"Four" in A[2], A[1][-80:] + A[2][-160:])
    ok &= check("KL 1 asks Delete files too? and Y says Deleted.", b"Deleted." in A[4], A[4][-100:])
    ok &= check("One is gone from the list and its folder too", b"One" not in A[5] and not any(str(k).upper().startswith("/FLASH/U64BBS/LOCAL/BOARDS/AA") for k in uci.files), A[5][-100:])
    ok &= check("KL 9: No item.", b"No item." in A[6], A[6][-80:])
    return ok


def edge(prg, fs):
    vfs = boardvfs(fs)
    answers, ok, uci = run_dialog(prg, vfs, ["bd", "1", "d 99", "ud 1", "d 1/1", "s", "ud 1/1", "d x", "d", "e 99", ("e 1/1", "Editing the text"), (b".a\r", "y/N"), b"y",
                                             "res", "r 3", ("res", "paragraph"), (b".a\r", "y/N"), b"y", "s", "r 0", "r x", "q", "q"], 3, "edge")
    A = [x[1] for x in answers]
    ok &= check("finished (E 99 gives the prompt back)", ok)
    ok &= check("D 99, UD of a message that is not deleted, D x, D: No such message.", all(b"No such message." in A[i] for i in (2, 3, 7, 8)))
    ok &= check("D 1/1 deletes a response", b"Message deleted." in A[4] and b"Welcome (+1)" in A[5])
    ok &= check("UD 1/1 restores it", b"Message restored." in A[6])
    ok &= check("E 99: No such message. and the prompt", b"No such message." in A[9] and A[9].rstrip().endswith(b"General:"))
    ok &= check("E 1/1 opens the editor and .A leaves it", b"Editing the text" in A[10] and b"Yes" in A[12])
    ok &= check("RES before reading", b"Read a message first" in A[13])
    ok &= check("R 3 then RES opens the editor, aborted", b"Line three" in A[14] and b"Line Editor" in A[15] and b"Yes" in A[17])
    ok &= check("nothing changed after all that", b"Welcome (+2)" in A[18] and b"Third thread" in A[18])
    ok &= check("R 0 and R x: No such message.", b"No such message." in A[19] and b"No such message." in A[20])
    return ok


def prompts(prg, fs):
    vfs = boardvfs(fs)
    answers, ok, uci = run_dialog(prg, vfs, ["bd", "a", "", "al", "", ("al", "Name of folder"), ("NEWF", "Title:"), ("Some", "Read level 0-3"), ("2", "Are you sure"), ("n", "Cancel"), "l",
                                             ("a", "Name of base"), ("NEWB", "Title:"), ("ome", "Read level 0-3"), ("9", "Level 0-3."), ("0", "Write level 0-3 .keeps 1"), ("2", "Are you sure"), ("y", "Added"), "l",
                                             ("at 3", "Title:"), ("T", "Read level 0-3"), ("1", "Write level 0-3 .keeps 2"), ("3", "Are you sure"), ("n", "Cancel"), "l",
                                             ("at 3", "Title:"), ("X", "Read level 0-3"), ("1", "Write level 0-3 .keeps 2"), ("3", "Are you sure"), ("y", "Changed"), "l",
                                             ("at 2", "Title:"), ("T", "Read level 0-3"), ("2", "Write level"), ("2", "Are you sure"), ("y", "Changed"), "l"], 3, "prompts")
    A = [x[1] for x in answers]
    ok &= check("finished", ok)
    ok &= check("A in Boards asks for the name of a base, AL for the name of a folder", b"Name of base:" in A[1] and b"Name of folder:" in A[3], (A[1] + A[3])[-120:])
    ok &= check("nothing is made before Are you sure? is answered Y", b"Cancelled." in A[9] and b"NEWF" not in A[10], A[10][-100:])
    ok &= check("a bad level is asked again; a base asks Read level then Write level (read 0 keeps write 1)", b"Level 0-3." in A[14] and b"keeps 1" in A[15] and b"NEWB Added." in A[17], (A[14] + A[15] + A[17])[-160:])
    ok &= check("AT asks everything first, then Are you sure?: N changes nothing", b"Cancelled." in A[23] and b"NewbomeT" not in A[24], A[24][-100:])
    ok &= check("AT of a base asks Write level too; Y changes the title and the levels", b"Changed." in A[29] and b"NewbomeX" in A[30], A[30][-100:])
    lst = [v for k, v in uci.files.items() if str(k).upper().endswith("BOARDS/_BBS/INDEX.LST")]
    ok &= check("the list has ITEM 1/3 for NEWB and 2/2 for OTH", lst and b"ITEM  1/3  base NEWB" in lst[0] and b"ITEM  2  base OTH" in lst[0], lst[0][-120:] if lst else b"")
    return ok


if __name__ == "__main__":
    fs = boardsim.systext()
    prg = boardsim.build(2)
    which = sys.argv[1:] or ["basic", "post", "move", "levels", "edge", "prompts", "writelv", "remove"]
    bad = 0
    for w in which:
        if globals()[w](prg, fs) is False:
            bad += 1
    sys.exit(1 if bad else 0)
