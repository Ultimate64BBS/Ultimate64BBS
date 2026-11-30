#!/usr/bin/env python3
"""Runs build/board on the simulator against the mock relay, with the real skin
files from system served as the SoftIEC drive."""
import os, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import check, ROOT
from muxsim import run, stop
import sim
import usersim


def build(nodes=2):
    env = dict(os.environ, PROG="board", VERSION=f"sim{nodes}", DEMO_NODES=str(nodes))
    subprocess.check_call(["sh", os.path.join(ROOT, "build.sh")], env=env, stdout=subprocess.DEVNULL)
    return os.path.join(ROOT, "build", f"U64BBS-sim{nodes}.prg")


MODULES = {"CACHED.ASC": None}


def P(name, module=None):
    return f"SYSTEM/MODULES/{module or MODULES[name]}/{name}".encode()


CFG = b"NAME=Test\r\nSYSOP=Sysop\r\nHOST=192.168.1.2\r\nPORT=6400\r\n"


def user_rec(name, pw, flags=1, level=1, calls=0):
    """one 64 byte record of the USERS file (see src/users.asm): salted SHA-256 of salt + password"""
    import hashlib
    salt = bytes((7 * i + len(name)) & 255 for i in range(1, 9))
    return bytes([flags, level]) + name.ljust(16, b"\0") + salt + hashlib.sha256(salt + pw).digest() + bytes([calls & 255, calls >> 8]) + b"\0" * 4


def users_file(*recs):
    return b"U64U" + bytes([1, 64, len(recs), 0]) + b"".join(recs)


def screen_ram(mc, rows=25):
    """what is in screen memory ($0400): the status screen draws there, not through the console routine.
    Screen codes of the lower case character set, read back as text (reverse video dropped)."""
    out = []
    for r in range(rows):
        line = []
        for c in range(40):
            v = mc.mem[0x0400 + r * 40 + c] & 0x7F
            line.append(chr(v + 96) if 1 <= v <= 26 else chr(v) if 0x20 <= v <= 0x5F else " ")
        out.append("".join(line).rstrip())
    return "\n".join(out)


def systext():
    """the real systext files, served as SYSTEM/MODULES/<module>/<file> on the mock drive"""
    d = os.path.join(ROOT, "system", "modules")
    fs = {}
    for mod in os.listdir(d):
        if os.path.isdir(os.path.join(d, mod)):
            for f in os.listdir(os.path.join(d, mod)):
                if os.path.isfile(os.path.join(d, mod, f)):       # (the shipped PFiles, SYSTEM/MODULES/PFILES/<NAME>/, are not screens)
                    fs[P(f, mod.upper())] = open(os.path.join(d, mod, f), "rb").read()
    fs[b"BBS.CFG"] = CFG
    fs[b"LOCAL/DATA/USERS"] = users_file(user_rec(b"Bob", b"secret"), user_rec(b"Amy", b"secret"))     # the callers of the scenarios
    return fs


ANSI_REPLY = b"\x1b[24;80R"


def pet(b):
    return bytes((c + 0x80 if 0x41 <= c <= 0x5A else c - 0x20 if 0x61 <= c <= 0x7A else c) for c in b)


def login(n, name=b"bob", ask=lambda b: b):
    """steps: the user name prompt, then the password prompt (any password is accepted)"""
    return [
        (lambda r: ask(b"Handle") in r.data_for(n), lambda r, mc: r.send(0, n, name + b"\r\n")),
        (lambda r: ask(b"Password") in r.data_for(n), lambda r, mc: r.send(0, n, b"secret\r\n")),
    ]


BUNDLES = [P("CACHED.ASC", m) for m in ("TERMTYPE", "MAIN", "LOGOFF", "CONSOLE")]
ALL_SCREENS = BUNDLES


def tries(uci, name):
    """how often the board asked the DOS target to open a file of this name (found or not)"""
    return sum(1 for c in uci.log if c[:2] == b"\x01\x02" and bytes(c[3:]).rstrip(b"\0") == name)


def probed(n):
    return lambda r: b"\x1b[6n" in r.data_for(n)


def console_text(mc):
    """the console output read back in the mixed case character set"""
    out = []
    for b in bytes(mc.out):
        out.append(chr(b - 0x80) if 0xC1 <= b <= 0xDA else chr(b + 0x20) if 0x41 <= b <= 0x5A else chr(b))
    return "".join(out).replace("\r", "\n")


CAP = []

def access_scenario(prg, fs):
    """commands in MAIN.MEN with an access level: a caller below it gets Unknown command, one at or above runs it"""
    men = b"LOW 1 screen WHO\r\nHIGH 2 screen WHO\r\n"
    users = users_file(user_rec(b"Bob", b"secret"), user_rec(b"Boss", b"secret", 1, 3))
    prompts = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).count(b"Main: ")
    ok = True
    for who, level in ((b"Bob", 1), (b"Boss", 3)):
        print(f"scenario access: {who.decode()} (level {level}): LOW needs 1, HIGH needs 2")
        vfs = dict(fs)
        vfs[P("MAIN.MEN", "MAIN")] = men
        vfs[b"LOCAL/DATA/USERS"] = users
        script = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1, who) + [
            (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"low\r")),
            (lambda r: prompts(r) >= 2, lambda r, mc: r.send(0, 1, b"high\r")),
            (lambda r: prompts(r) >= 3, stop),
        ]
        mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
        d = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
        ok &= check(f"{who.decode()}: finished", done and finished, d[-160:])
        ok &= check(f"{who.decode()}: LOW (needs 1) runs", d.count(b"Port") >= 1, d[-200:])
        ok &= check(f"{who.decode()}: HIGH (needs 2) " + ("runs" if level >= 2 else "is unknown"), d.count(b"Unknown command") == 0 and d.count(b"not been cleared to use") == (0 if level >= 2 else 1) and d.count(b"Port") == (4 if level >= 2 else 2), (d.count(b"Port"), d.count(b"not been cleared")))
    return ok


def ul_scenario(prg, fs):
    """UL (MAIN.MEN, level 1): the user list in pages of ten from the USERS overlay; a level 0 caller does not get it"""
    men = b"UL 1 entry UL\r\n"
    names = [b"Boss", b"Bob"] + [b"User%02d" % i for i in range(3, 13)]
    ok = True
    for who, level in ((b"Bob", 1), (b"Zed", 0)):
        print(f"scenario UL: {who.decode()} (level {level})")
        recs = [user_rec(b"Boss", b"secret", 1, 3), user_rec(b"Bob", b"secret")] + [user_rec(n, b"secret") for n in names[2:]]
        if who == b"Zed":
            recs.append(user_rec(b"Zed", b"secret", 1, 0))
        vfs = dict(fs)
        vfs[P("MAIN.MEN", "MAIN")] = men
        vfs[b"LOCAL/DATA/USERS"] = users_file(*recs)
        prompts = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).count(b"Main: ")
        script = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1, who) + [
            (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"ul\r")),
            (lambda r: prompts(r) >= 2, lambda r, mc: r.send(0, 1, b"ul 2\r")),
            (lambda r: prompts(r) >= 3, stop),
        ]
        mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
        d = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
        ok &= check(f"{who.decode()}: finished", done and finished, d[-200:])
        if level >= 1:
            ok &= check("UL page 1: ten users, Boss at level 3, Page 1 of 2", re.search(rb"  1 Boss +3 +\d+", d) is not None and b"Page 1 of 2" in d and b" 10 User10" in d and b" 11 User11" not in d.split(b"Page 1 of 2")[0], d[-500:])
            ok &= check("UL 2: users 11 and 12, Page 2 of 2", b"Page 2 of 2" in d and b" 11 User11" in d.split(b"Page 1 of 2")[1] and b" 12 User12" in d, d[-300:])
        else:
            ok &= check("level 0: UL says Sorry, you have not been cleared to use that command", d.count(b"Sorry, you have not been cleared to use\r\nthat command.") == 2 and b"Unknown command" not in d and b"Page 1" not in d, d[-300:])
    return ok


def initmiss_scenario(prg, fs):
    """INIT.OVL unusable (wrong build): the board says so and stops, instead of running without screens"""
    print("scenario INIT: INIT.OVL cannot be loaded")
    vfs = dict(fs)
    vfs[b"SYSTEM/OVERLAYS/INIT.OVL"] = b"XX\x00\x00\x4c\x00\xe0\x60"
    mc, done, relay, uci, finished = run(prg, [], vfs=vfs)
    txt = console_text(mc) + screen_ram(mc)
    ok = check("the board stopped by itself", done, txt[-200:])
    ok &= check("with the module message", "init.ovl is not for this build" in txt.lower(), txt[-300:])
    return ok


def ovlmiss_scenario(prg, fs):
    """USERS.OVL unusable (wrong build): UL and EA tell the caller and the prompt returns; no file is read in the command"""
    men = b"UL 1 entry UL\r\nEA 3 entry EA\r\n"
    prompts = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).count(b"Main: ")
    print("scenario OVL: USERS.OVL cannot be loaded")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = men
    vfs[b"LOCAL/DATA/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3), user_rec(b"Bob", b"secret"))
    vfs[b"SYSTEM/OVERLAYS/USERS.OVL"] = b"XX\x00\x00\x4c\x00\xe0\x60"      # not an overlay of this build
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"ul\r")),
        (lambda r: prompts(r) >= 2, lambda r, mc: r.send(0, 1, b"ea 2\r")),
        (lambda r: prompts(r) >= 3, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    ok = check("finished: the prompt came back after UL and EA", done and finished, d[-200:])
    ok &= check("both commands said they are not available", d.count(b"Not available right now.") == 2, d[-300:])
    return ok



def pfile_scenario(prg, fs):
    """a PFile (examples/hello.asm): MAIN.MEN names it, the caller types its command, talks to it, Q leaves; the visit
    counter is in the store, which the board writes to LOCAL/DATA/STORE/HELLO.BIN"""
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-o", os.path.join(ROOT, "build", "HELLO.PF"),
                           os.path.join(ROOT, "examples", "hello.asm")], stdout=subprocess.DEVNULL)
    pf = open(os.path.join(ROOT, "build", "HELLO.PF"), "rb").read()
    men = b"HI 1 pfile HELLO\r\nUL 1 entry UL\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    print("scenario PFile: hello")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = men
    vfs[b"LOCAL/MODULES/PFILES/HELLO/HELLO.PF"] = pf
    vfs[b"LOCAL/DATA/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"hi\r")),
        (lambda r: b"> " in strip(r).split(b"Visit number")[-1], lambda r, mc: r.send(0, 1, b"abc\r")),
        (lambda r: b"You said: abc" in strip(r), lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: prompts(r) >= 2, lambda r, mc: r.send(0, 1, b"hi\r")),
        (lambda r: strip(r).count(b"Visit number") >= 2, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: prompts(r) >= 3, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-400:])
    ok &= check("the PFile greets", b"Hello from a PFile" in d, d[-400:])
    ok &= check("visit number 1, then 2", b"Visit number 1" in d and b"Visit number 2" in d, d[-400:])
    ok &= check("a line is echoed back by the PFile", b"You said: abc" in d, d[-400:])
    ok &= check("Q leaves: Bye! and the main prompt again", b"Bye!" in d and prompts(relay) >= 3, d[-300:])
    store = getattr(uci, "files", {}).get("/FLASH/U64BBS/LOCAL/DATA/STORE/HELLO.BIN")
    ok &= check("the store was written to disk (2048 bytes, record 0 = 1, count 2)", store is not None and len(store) == 2048 and store[0] == 1 and store[1] == 2, repr(store[:8]) if store else "no file")
    return ok

def mainmenu_scenario(prg, fs):
    """? at the main menu: the main commands, then "global commands?"; Y shows them, N returns; O still asks "Are you sure?" """
    men = b"?, H, HELP 0 entry MENU\r\nUL 1 entry UL\r\nEA 3 entry EA\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    asks = lambda r: strip(r).count(b"global commands? (y/N)")
    print("scenario ?: the main menu question")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = men
    vfs[b"LOCAL/DATA/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"?\r")),
        (lambda r: asks(r) >= 1, lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: prompts(r) >= 2, lambda r, mc: r.send(0, 1, b"?\r")),
        (lambda r: asks(r) >= 2, lambda r, mc: r.send(0, 1, b"n")),
        (lambda r: prompts(r) >= 3, lambda r, mc: r.send(0, 1, b"o\r")),
        (lambda r: strip(r).count(b"Are you sure") >= 1, lambda r, mc: r.send(0, 1, b"n")),
        (lambda r: prompts(r) >= 4, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    first = d.split(b"global commands? (y/N)")
    ok = check("finished", done and finished, d[-300:])
    ok &= check("the main commands (UL, EA) come before the question", b"User list" in first[0] and b"Edit acct" in first[0], d[-400:])
    ok &= check("Y: Yes, then the global commands and the prompt", len(first) > 2 and b"Yes" in first[1] and b"Global Commands" in first[1] and b"Who is on" in first[1] and b"Main: " in first[1], d[-500:])
    ok &= check("N: back at the prompt without the global list", len(first) > 2 and b"Who is on" not in first[2].split(b"Are you sure")[0] and b"No" in first[2], d[-300:])
    ok &= check("O still asks Are you sure", b"Are you sure" in d and b"Goodbye" not in d.split(b"Are you sure")[0], d[-200:])
    return ok


def numlogin_scenario(prg, fs):
    """logon with the account number: "2" logs on as account 2; a deleted account's number does not"""
    print("scenario number logon")
    ok = True
    for typed, deleted, expect in ((b"2", False, b"Welcome, Bob!"), (b"2", True, None)):
        vfs = dict(fs)
        bob = user_rec(b"Bob", b"secret", 1, 1)
        if deleted:
            bob = bob[:0] + bytes([bob[0] | 4]) + bob[1:]
        vfs[b"LOCAL/DATA/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3), bob)
        script = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ]
        if deleted:
            script += [
                (lambda r: b"Handle" in r.data_for(1), lambda r, mc: r.send(0, 1, typed + b"\r\n")),
                (lambda r: r.data_for(1).count(b"Handle") >= 2, stop),
            ]
        else:
            script += login(1, typed) + [(lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).count(b"Main: ") >= 1, stop)]
        mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
        d = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
        if expect:
            ok &= check("number 2 logs on as Bob", expect in d, d[-300:])
        else:
            ok &= check("the number of a deleted account is turned away", b"Welcome" not in d, d[-300:])
    return ok


def ea_scenario(prg, fs):
    """EA n (MAIN.MEN, level 3): show an account, take its new level, save it; own account and unknown numbers are refused"""
    men = b"UL 1 entry UL\r\nEA 3 entry EA\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    ok = True
    for who, level in ((b"Boss", 3), (b"Bob", 1)):
        print(f"scenario EA: {who.decode()} (level {level})")
        vfs = dict(fs)
        vfs[P("MAIN.MEN", "MAIN")] = men
        vfs[b"LOCAL/DATA/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3), user_rec(b"Bob", b"secret", 1, 8 if level == 3 else 1))
        head = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1, who)
        if level < 3:
            script = head + [
                (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"ea 2\r")),
                (lambda r: prompts(r) >= 2, stop),
            ]
        else:
          fields = lambda n: (lambda r: strip(r).count(b"Field: ") >= n)
          script = head + [
            (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"ea 2\r")),
            (fields(1), lambda r, mc: r.send(0, 1, b"2\r")),
            (lambda r: strip(r).count(b"New level (0-3): ") >= 1, lambda r, mc: r.send(0, 1, b"x\r")),
            (fields(2), lambda r, mc: r.send(0, 1, b"2\r")),
            (lambda r: strip(r).count(b"New level (0-3): ") >= 2, lambda r, mc: r.send(0, 1, b"0\r")),
            (fields(3), lambda r, mc: r.send(0, 1, b"\r")),
            (lambda r: prompts(r) >= 2, lambda r, mc: r.send(0, 1, b"ea 1\r")),
            (lambda r: prompts(r) >= 3, lambda r, mc: r.send(0, 1, b"ea 9\r")),
            (lambda r: prompts(r) >= 4, lambda r, mc: r.send(0, 1, b"ul\r")),
            (lambda r: prompts(r) >= 5, lambda r, mc: r.send(0, 1, b"ea 2\r")),
            (fields(4), lambda r, mc: r.send(0, 1, b"1\r")),
            (lambda r: strip(r).count(b"New handle: ") >= 1, lambda r, mc: r.send(0, 1, b"Boss\r")),
            (fields(5), lambda r, mc: r.send(0, 1, b"1\r")),
            (lambda r: strip(r).count(b"New handle: ") >= 2, lambda r, mc: r.send(0, 1, b"777\r")),
            (fields(6), lambda r, mc: r.send(0, 1, b"1\r")),
            (lambda r: strip(r).count(b"New handle: ") >= 3, lambda r, mc: r.send(0, 1, b"robert\r")),
            (fields(7), lambda r, mc: r.send(0, 1, b"x\r")),
            (fields(8), lambda r, mc: r.send(0, 1, b"d\r")),
            (lambda r: strip(r).count(b"Delete Robert? (y/N)") >= 1, lambda r, mc: r.send(0, 1, b"y")),
            (lambda r: prompts(r) >= 6, lambda r, mc: r.send(0, 1, b"ul\r")),
            (lambda r: prompts(r) >= 7, stop),
        ]
        mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
        d = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
        ok &= check(f"{who.decode()}: finished", done and finished, d[-300:])
        if level == 3:
            ok &= check("EA 2: the table shows Bob (an old level byte 8) as level ? with the fields 1, 2 and D", b"Edit account 2" in d and re.search(rb"1 +Handle +Bob", d) is not None and re.search(rb"2 +Level \(0-3\) +\?", d) is not None and re.search(rb"D +Delete", d) is not None, d[:900])
            ok &= check("a bad level is refused with the table again; 0 is taken", b"The level must be 0 to 3." in d and b"Level changed." in d and re.search(rb"2 +Level \(0-3\) +0", d) is not None, d[-900:])
            ok &= check("own account and no such account are refused", b"Not your own account." in d and b"No such account." in d, d[-300:])
            ok &= check("UL shows Bob at level 0 now", re.search(rb"  2 Bob +0 +", d) is not None, d[-300:])
            ok &= check("a taken handle and an all-digit handle are refused", b"That handle is taken." in d and b"That handle is not allowed." in d, d[-900:])
            ok &= check("the handle is changed (first letter a capital) and shown", b"Handle changed." in d and re.search(rb"1 +Handle +Robert", d) is not None, d[-900:])
            ok &= check("a field that does not exist is refused", b"Choose 1, 2, 3 or D." in d, d[-500:])
            ok &= check("delete asks first, then flags the account", b"Delete Robert? (y/N)" in d and b"Account deleted." in d, d[-500:])
            ok &= check("UL lists the deleted account", re.search(rb"  2 \(deleted\) +0 +", d) is not None, d[-300:])
        else:
            ok &= check("level 1: EA says Sorry, you have not been cleared", d.count(b"Sorry, you have not been cleared") == 1 and b"Edit" not in d, d.count(b"Unknown command"))
    return ok


def pw_scenario(prg, fs):
    """PW: wrong current password, short and mismatching new ones are refused, a good change works (checked by PW again);
    EA 3: the sysop sets Bob's password and Bob logs on with it, and not with the old one"""
    print("scenario PW")
    men = b"UL 1 entry UL\r\nEA 3 entry EA\r\n"
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = men
    vfs[b"LOCAL/DATA/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3), user_rec(b"Bob", b"secret", 1, 1))
    st = lambda r, n: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(n))
    pr = lambda n, k: (lambda r: st(r, n).count(b"Main: ") >= k)
    seen = lambda n, t, k=1: (lambda r: st(r, n).count(t) >= k)
    snd = lambda n, t: (lambda r, mc: r.send(0, n, t))
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"boss") + login(2, b"bob") + [
        (lambda r: pr(1, 1)(r) and pr(2, 1)(r), snd(2, b"pw\r")),
        (seen(2, b"Current password: "), snd(2, b"wrong\r")),
        (seen(2, b"That is not your password."), snd(2, b"\r")),
        (pr(2, 2), snd(2, b"pw\r")),
        (seen(2, b"Current password: ", 2), snd(2, b"secret\r")),
        (seen(2, b"New password: "), snd(2, b"abc\r")),
        (seen(2, b"At least 4 characters."), snd(2, b"\r")),
        (pr(2, 3), snd(2, b"pw\r")),
        (seen(2, b"Current password: ", 3), snd(2, b"secret\r")),
        (seen(2, b"New password: ", 2), snd(2, b"newpw1\r")),
        (seen(2, b"Again: "), snd(2, b"newpw2\r")),
        (seen(2, b"The two do not match."), snd(2, b"\r")),
        (pr(2, 4), snd(2, b"pw\r")),
        (seen(2, b"Current password: ", 4), snd(2, b"secret\r")),
        (seen(2, b"New password: ", 3), snd(2, b"newpw1\r")),
        (seen(2, b"Again: ", 2), snd(2, b"newpw1\r")),
        (seen(2, b"Password changed."), snd(2, b"\r")),
        (pr(2, 5), snd(2, b"pw\r")),
        (seen(2, b"Current password: ", 5), snd(2, b"newpw1\r")),
        (seen(2, b"New password: ", 4), snd(2, b"\r")),
        (pr(2, 6), snd(1, b"ea 2\r")),
        (seen(1, b"Field: "), snd(1, b"3\r")),
        (seen(1, b"New password: "), snd(1, b"zork99\r")),
        (seen(1, b"Password changed."), snd(1, b"\r")),
        (seen(1, b"Field: ", 2), snd(1, b"\r")),
        (pr(1, 2), snd(2, b"o!\r")),
        (lambda r: r.count(2, 2) == 1, lambda r, mc: r.send(1, 2, b"\x01" + b"10.0.0.3")),
        (lambda r: r.count(3, 2) == 2, lambda r, mc: None),
        (lambda r: probed(2)(r) and r.data_for(2).count(b"\x1b[6n") >= 2, snd(2, ANSI_REPLY)),
        (lambda r: st(r, 2).count(b"your Handle: ") >= 2, snd(2, b"bob\r\n")),
        (lambda r: st(r, 2).count(b"Password: ") >= 2, snd(2, b"newpw1\r\n")),
        (lambda r: st(r, 2).count(b"your Handle: ") >= 3, snd(2, b"bob\r\n")),
        (lambda r: st(r, 2).count(b"Password: ") >= 3, snd(2, b"zork99\r\n")),
        (lambda r: st(r, 2).count(b"Welcome, Bob!") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=vfs)
    d2 = st(relay, 2)
    ok = check("PW finished", done and finished, d2[-400:])
    ok &= check("the wrong current password is refused", b"That is not your password." in d2)
    ok &= check("a short new password is refused", b"At least 4 characters." in d2)
    ok &= check("two different new passwords are refused", b"The two do not match." in d2)
    ok &= check("a good change is accepted and the new password is then the current one", b"Password changed." in d2 and d2.count(b"New password: ") >= 4)
    ok &= check("the passwords show as stars", b"newpw1" not in d2 and b"zork99" not in d2 and b"secret" not in d2)
    ok &= check("EA 3 sets the password of another account", b"Password changed." in st(relay, 1))
    ok &= check("Bob logs on with the password the sysop set, not with the old one", d2.count(b"Welcome, Bob!") >= 2 and d2.count(b"your Handle: ") >= 3, d2[-300:])
    return ok


def isolation_scenario(prg, fs):
    """nothing of one call reaches the next: every per-node variable of node 1 is filled with junk, a call starts
    on node 1, and all of it is zero by the time the board probes the terminal (node 2 keeps its junk)"""
    print("scenario isolation: a new call starts with a clean node")
    labels = sim.read_labels(prg)
    one = ["n_ean", "n_ea", "n_ask", "n_area", "n_level", "n_uidx", "olm_from", "olm_to", "tries", "warned", "llen",
           "dstate", "node_where", "pf_nslot", "bi_area_hi", "bi_item_lo", "bi_item_hi", "bi_acct_lo", "bi_acct_hi"]
    sl = [("lbuf", 17), ("rg_name", 17), ("rg_pw", 17), ("omsg", 48), ("inbox", 48), ("olm_time", 6)]
    spans = {}
    for n in (1, 2):
        for name in one:
            spans[(name, n)] = (labels[name] + n, 1)
        for name, w in sl:
            spans[(name, n)] = (labels[name] + n * w, w)
        spans[("registers", n)] = (0xCE00 + n * 64, 64)
    spans[("bi_area_lo", 1)] = (labels["bi_area_lo"] + 1, 1)
    spans[("bi_area_lo", 2)] = (labels["bi_area_lo"] + 2, 1)
    spans[("sh_in", 1)] = (labels["sh_in"], 64)           # (shared by all nodes: the last password typed)
    spans[("ur_pw", 1)] = (labels["ur_pw"], 17)
    seen = {}

    def dirty(r, mc):
        for (a, w) in spans.values():
            for i in range(w):
                mc.mem[a + i] = 0x55
        r.send(1, 1, b"\x01" + b"10.0.0.7")

    def look(r, mc):
        for k, (a, w) in spans.items():
            seen[k] = bytes(mc.mem[a:a + w])

    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, dirty),
        (probed(1), look),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs, steps=60_000_000) if "steps" in run.__code__.co_varnames else run(prg, script, vfs=fs)
    ok = check("the call was started and probed", bool(seen))
    ok &= check("v48 (the sub board number) is back to its start-up value, 1", seen.get(("bi_area_lo", 1)) == b"\x01")
    bad = [k for k, v in seen.items() if k[1] == 1 and k[0] != "bi_area_lo" and any(v)]
    ok &= check("node 1 is clean: " + ", ".join(sorted(set(k[0] for k in bad))) if bad else "node 1 is clean when a call starts", not bad, bad)
    other = [k for k, v in seen.items() if k[1] == 2 and v != bytes([0x55]) * len(v)]
    ok &= check("node 2 is not touched", not other, other)
    return ok


def hup_scenario(prg, fs):
    """the relay hangs a call up: the board frees the node, logs RELAY HANGUP, and takes the next call"""
    import muxsim
    print("scenario hangup: the relay ends a call at the logon prompt")
    labels = sim.read_labels(prg)
    logged = []
    orig = muxsim.run_scenario

    def traced(prg_, uci, keys, steps=0, on_step=None, vfs=None):
        def hook(mc):
            m = mc.mpu
            if m.pc == labels["log_sys"]:               # (the mock's log file does not take a third line: look at the call)
                ad = m.a | (m.y << 8)
                logged.append((mc.mem[labels["cur"]], bytes(mc.mem[ad:ad + 24]).split(b"\0")[0]))
            on_step(mc)
        return orig(prg_, uci, keys, steps=steps, on_step=hook, vfs=vfs)

    muxsim.run_scenario = traced
    try:
        script = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
            (lambda r: b"Handle" in r.data_for(1), lambda r, mc: r.send(2, 1)),
            (lambda r: r.count(3, 1) == 2, stop),
        ]
        mc, done, relay, uci, finished = run(prg, script, vfs=dict(fs))
    finally:
        muxsim.run_scenario = orig
    ok = check("finished, the node is ready again", done and finished, relay.count(3, 1))
    ok &= check("the board logged CALL, then RELAY HANGUP, for node 1", [e for e in logged if e[1] in (b"CALL", b"RELAY HANGUP")] == [(1, b"CALL"), (1, b"RELAY HANGUP")], logged)
    return ok


def main():
    ok = True
    prg = build(2)
    fs = systext()

    pl = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario A: telnet caller on node 1: log on as Bob, Main: prompt, unknown command, ?, Enter, help, who, quit")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [
        (lambda r: b"Main" in r.data_for(1), lambda r, mc: r.send(0, 1, b"x\r\n")),
        (lambda r: b"Unknown command" in r.data_for(1), lambda r, mc: r.send(0, 1, b"?\r")),
        (lambda r: pl(r).count(b"global commands? (y/N)") >= 1, lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: pl(r).count(b"Global Commands") == 1 and pl(r).count(b"Main: ") >= 3, lambda r, mc: r.send(0, 1, b"\r\n")),
        (lambda r: pl(r).count(b"Main: ") >= 4, lambda r, mc: r.send(0, 1, b"helx\x7fp\r")),
        (lambda r: pl(r).count(b"global commands? (y/N)") >= 2, lambda r, mc: r.send(0, 1, b"n")),
        (lambda r: pl(r).count(b"Main: ") >= 5, lambda r, mc: r.send(0, 1, b"who\r")),
        (lambda r: pl(r).count(b"Main: ") >= 6, lambda r, mc: r.send(0, 1, b"o\r")),
        (lambda r: b"Are you sure" in r.data_for(1), lambda r, mc: (CAP.append(console_text(mc)), r.send(0, 1, b"x"))),
        (lambda r: pl(r).count(b"Main: ") >= 7, lambda r, mc: r.send(0, 1, b"o\r")),
        (lambda r: r.data_for(1).count(b"Are you sure") == 2, lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: r.count(2, 1) == 1 and r.count(3, 1) == 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs)
    d = relay.data_for(1)
    open("/tmp/scenA.bin","wb").write(d)

    plain = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", d)
    ok &= check("finished", done and finished, f"done={done} script={finished} tail={d[-200:]}")
    ok &= check("ANSI probe ESC[6n sent first", d.startswith(b"\x1b[6n"))
    ok &= check("ANSI detected message shown before the menu", 0 < plain.find(b"ANSI terminal detected.") < plain.find(b"Welcome, Bob!"))
    ok &= check("ANSI reply: no Backspace/columns questions asked", b"BACKSPACE" not in d and b"COLUMNS" not in d)
    ok &= check("ANSI caller gets ANSI colors", b"\x1b[" in d[4:] and b"Welcome, Bob!" in plain)
    ok &= check("user name variable shown", b"Welcome, Bob!" in plain)
    ok &= check("no see-more question and no menu at logon: welcome, then the prompt", b"see more" not in plain and plain.find(b"Welcome, Bob!") < plain.find(b"Main: ") < plain.find(b"Main Menu"))
    ok &= check("prompt reads Main:", b"Main: " in plain and b"Command: " not in plain)
    ok &= check("unknown key answered", b"Unknown command" in plain and b"Press ? for help" in plain)
    ok &= check("? and help show the main menu with the question, Y adds the global commands (once)", plain.count(b"Main Menu") == 2 and plain.count(b"Global Commands") == 1 and b"Show this menu" not in plain and b"Log off" in plain)
    ok &= check("a level 1 caller sees UL in the menus but not EA", b"User list" in plain and b"Edit acct" not in plain)
    ok &= check("Enter shows the prompt again (CR does, the LF after it does not)", plain.count(b"Main: ") == 7 and plain.count(b"Unknown command") == 1, (plain.count(b"Main: "), plain.count(b"Unknown command")))
    ok &= check("ANSI caller: the ANSI logon banner comes after the terminal notice and before the Handle prompt", 0 < plain.find(b"ANSI terminal detected.") < plain.find(b"A multinode BBS for the Commodore 64 Ultimate.") < plain.find(b"Handle"))
    ok &= check("log on asks for the handle then the password, which shows as stars", plain.find(b"Handle") < plain.find(b"Password") < plain.find(b"Welcome, Bob!") and b"secret" not in plain and b"******" in plain and b"Bob" in plain)
    ok &= check("Backspace edits the line (help typed as hel DEL p)", plain.count(b"Main Menu") == 2)
    ok &= check("WHO lists the ports with the caller and the logon time", b"Port" in plain and b"Local Sysop Port" in plain and b"Waiting for caller" in plain and re.search(rb"1\s+Bob\s+(\d\d:\d\d|--:--)\s+Main", plain) is not None, plain[plain.find(b"Port")-5:plain.find(b"Port")+300])
    ok &= check("the sysop console shows the logged on handle and the module next to the node number", bool(CAP) and re.search(r"1\x05 Bob\s+Main", CAP[0]) is not None, CAP[:1])
    ok &= check("O asks Are you sure?: n returns to the prompt, y logs off", plain.count(b"Are you sure") == 2 and b"(y/N)" in plain and plain.count(b"No") >= 1 and plain.count(b"Yes") == 2)
    ok &= check("Q: goodbye, hang up, ready again", b"Goodbye, Bob" in plain and relay.count(2, 1) == 1 and relay.count(3, 1) == 2)
    opens = [o for o in mc.file_opens if o.startswith(b"SYSTEM/") and not o.endswith((b".OVL", b".LST"))]      # the screens (the settings and the user table are read too)
    ok &= check("cached bundles read once, the terminal notices come from the cache, the logon banner is read from LOGON.ASC (or an override)", all(opens.count(b) == 1 for b in BUNDLES) and all(o in BUNDLES or o.endswith((b".ANS", b".P40", b".P80", b"LOGON.ASC", b".MEN")) for o in opens), str(opens))
    ok &= check("a missing override is probed every time (no memory of missing files)", tries(uci, b"MAIN.ANS") >= 1 and tries(uci, b"PROMPT.ANS") >= 2, str(opens))

    ok &= check("the module bundles were read before the first caller (preload)", [o for o in mc.file_opens if o.startswith(b"SYSTEM/") and not o.endswith(b".OVL")][:3] == [P("CACHED.ASC", m) for m in ("TERMTYPE", "MAIN", "LOGOFF")], str(mc.file_opens))


    print("scenario B: raw caller on node 2 gets PETSCII")
    script = [
        (lambda r: r.count(3, 2) == 1, lambda r, mc: r.send(1, 2, b"\x00" + b"10.0.0.8")),
        (lambda r: b"PRESS BACKSPACE" in r.data_for(2), lambda r, mc: r.send(0, 2, b"\x14")),   # PETSCII delete
        (lambda r: b"40 OR 80" in r.data_for(2), lambda r, mc: r.send(0, 2, b"4")),
    ] + login(2, b"bob", pet) + [
        (lambda r: b"\xd7" in r.data_for(2) and pet(b"Main") in r.data_for(2), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs)
    d = relay.data_for(2)
    ok &= check("finished", done and finished, f"done={done} script={finished} len={len(d)}")
    ok &= check("no ANSI answer in 1.5 s: asked for a Backspace, then columns", b"PRESS BACKSPACE: " in d and b"40 OR 80 COLUMNS (4/8)? " in d)
    ok &= check("Commodore graphics detected message shown before the columns question", 0 < d.find(pet(b"Commodore graphics terminal detected.")) < d.find(b"40 OR 80"))
    body = d.split(b"40 OR 80 COLUMNS (4/8)? ", 1)[-1]
    ok &= check("no ANSI escapes in the menu, screen clear is $93", b"\x1b" not in body and b"\x93" in body)
    ok &= check("text in PETSCII: Welcome begins with $D7 for W", b"\xd7" in d)
    ok &= check("40 columns: no line over 39", max(len(l) for l in re.sub(rb"[\x05\x1c\x1e\x1f\x81\x90\x96-\x9f\x12\x92\x93]", b"", body).split(b"\r")) <= 39)
    ok &= check("PETSCII caller logs on and gets the prompt", pet(b"Main") in d)
    ok &= check("40 column PETSCII caller gets the logon banner, before the Handle prompt", 0 < d.find(pet(b"A multinode BBS for")) < d.find(pet(b"Handle")))
    ok &= check("the user name typed in lower case is stored with a capital first letter", pet(b"Welcome, Bob") in d, d[d.find(b"\xd7"):][:40])

    print("scenario C: no screen files on the drive")
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.9")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        (lambda r: b"SCREEN FILE MISSING" in r.data_for(1), lambda r, mc: None),
        (lambda r: r.count(2, 1) == 1 and r.count(3, 1) == 2, stop),      # hung up by itself, node ready again
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs={b"BBS.CFG": CFG})
    ok &= check("a missing screen is reported and the call is hung up, freeing the node", done and finished, f"done={done} script={finished} {relay.data_for(1)}")
    print("scenario D: ASCII caller (DEL 0x7F), 80 columns; stray keys during the probe are ignored")
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x00" + b"10.0.0.5")),
        (probed(1), lambda r, mc: r.send(0, 1, b"zz\x1b[x")),
        (lambda r: b"PRESS BACKSPACE" in r.data_for(1), lambda r, mc: r.send(0, 1, b"a")),     # not a Backspace: keep waiting
        (lambda r: True, lambda r, mc: r.send(0, 1, b"\x7f")),
        (lambda r: b"40 OR 80" in r.data_for(1), lambda r, mc: r.send(0, 1, b"x8")),             # x ignored, 8 accepted
    ] + login(1) + [
        (lambda r: b"Main" in r.data_for(1), lambda r, mc: r.send(0, 1, b"?\r\n")),
        (lambda r: b"global commands? (y/N)" in r.data_for(1), lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: b"hang up" in r.data_for(1), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs)
    d = relay.data_for(1)
    body = d.split(b"40 OR 80 COLUMNS (4/8)? ", 1)[-1]
    ok &= check("finished", done and finished, f"done={done} script={finished} {d[-120:]}")
    ok &= check("ASCII detected message shown before the columns question", 0 < d.find(b"ASCII terminal detected.") < d.find(b"40 OR 80"))
    ok &= check("ASCII: plain letters, no escapes, no $93", b"\x1b" not in body and b"\x93" not in body and b"Welcome, Bob!" in body)
    ok &= check("ASCII caller gets the ASCII banner before the Handle prompt", 0 < d.find(b"A multinode BBS for the Commodore 64 Ultimate.") < d.find(b"Handle"))
    ok &= check("80 columns: long lines allowed", max(len(l) for l in body.split(b"\r\n")) > 39, [len(l) for l in body.split(b"\r\n")])
    ok &= check("80 columns: no line over 79", max(len(l) for l in body.split(b"\r\n")) <= 79)
    print("scenario OLM: Bob sends an online message to Amy, she sees it at her next idle prompt and replies")
    def seen(n, text, k=1):
        return lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(n)).count(text) >= k
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + login(2, b"amy") + [
        (lambda r: seen(1, b"Main: ")(r) and seen(2, b"Main: ")(r), lambda r, mc: r.send(0, 1, b"olm\r")),
        (seen(1, b"Send to port"), lambda r, mc: r.send(0, 1, b"2\r")),
        (seen(1, b"Message: "), lambda r, mc: r.send(0, 1, b"hi amy\r")),
        (seen(1, b"Message to Amy at"), lambda r, mc: None),
        (lambda r: seen(2, b"Message from Bob at")(r) and seen(2, b"hi amy")(r) and seen(2, b"to reply")(r), lambda r, mc: r.send(0, 2, b"y")),
        (seen(2, b"Message: "), lambda r, mc: r.send(0, 2, b"yo bob\r")),
        (lambda r: seen(1, b"Message from Amy at")(r) and seen(1, b"yo bob")(r), lambda r, mc: r.send(0, 1, b"\r")),
        (seen(1, b"Main: ", 3), lambda r, mc: r.send(0, 1, b"olm9\r")),
        (seen(1, b"not available"), lambda r, mc: r.send(0, 1, b"OLM 2\r")),
        (seen(1, b"Message: ", 2), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=150_000_000, vfs=fs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("OLM finished", done and finished, f"done={done} script={finished} d1={d1[-200:]} d2={d2[-200:]}")
    ok &= check("OLM: the sender sees the list, then Message to Amy", d1.find(b"Send to port") < d1.find(b"Message: ") < d1.find(b"Message to Amy at"))
    ok &= check("OLM: Amy got the message with the name and a time, then the reply question", re.search(rb"Message from Bob at (\d\d:\d\d|--:--)", d2) is not None and d2.find(b"hi amy") < d2.find(b"Press Y to reply or Enter to continue"), d2[-300:])
    ok &= check("OLM: the reply reached Bob, Enter went on to the prompt", re.search(rb"Message from Amy at (\d\d:\d\d|--:--)", d1) is not None and b"yo bob" in d1, d1[-300:])
    ok &= check("OLM: a port that is not a caller is refused", b"That port is not available." in d1)

    print("scenario B2: a 40 column PETSCII caller gets LOGON.P40")
    fsq = dict(fs)
    fsq[P("LOGON.P40", "LOGON")] = b"\x1c\x12SEQBANNER\x92\r"
    script = [
        (lambda r: r.count(3, 2) == 1, lambda r, mc: r.send(1, 2, b"\x00" + b"10.0.0.8")),
        (lambda r: b"PRESS BACKSPACE" in r.data_for(2), lambda r, mc: r.send(0, 2, b"\x14")),
        (lambda r: b"40 OR 80" in r.data_for(2), lambda r, mc: r.send(0, 2, b"4")),
        (lambda r: b"SEQBANNER" in r.data_for(2) and pet(b"Handle") in r.data_for(2), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fsq)
    d = relay.data_for(2)
    ok &= check("the .P40 override is shown raw, instead of LOGON.ASC", done and finished and b"\x1c\x12SEQBANNER\x92" in d and pet(b"A multinode BBS for") not in d, d[-120:])

    print("scenario E: the sysop changes the ANSI message; a missing ASCII message is skipped")
    fs2 = dict(fs)
    tb = fs2[P("CACHED.ASC", "TERMTYPE")]
    i = tb.index(b"[ANSI]"); j = tb.index(b"[ASCII]")
    fs2[P("CACHED.ASC", "TERMTYPE")] = tb[:i] + b"[ANSI]\nSysop says: hello ANSI caller\n\n" + tb[j:]
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.4")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [
        (lambda r: b"Welcome, Bob!" in r.data_for(1), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs2)
    d = relay.data_for(1)
    ok &= check("the edited [ANSI] section of TERMTYPE/CACHED.ASC is what the caller sees", done and finished and b"Sysop says: hello ANSI caller" in d and b"ANSI terminal detected" not in d, d[:120])
    fs3 = dict(fs)
    tb = fs3[P("CACHED.ASC", "TERMTYPE")]
    i = tb.index(b"[ASCII]"); j = tb.index(b"[CGFX]")
    fs3[P("CACHED.ASC", "TERMTYPE")] = tb[:i] + tb[j:]
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x00" + b"10.0.0.4")),
        (lambda r: b"PRESS BACKSPACE" in r.data_for(1), lambda r, mc: r.send(0, 1, b"\x08")),
        (lambda r: b"40 OR 80" in r.data_for(1), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs3)
    d = relay.data_for(1)
    ok &= check("missing [ASCII] section: no error text, the columns question still comes", done and finished and b"MISSING" not in d and b"40 OR 80" in d, d[-80:])
    print("scenario F: ANSI override MAIN.ANS is shown raw; the terminal notices are cached")
    fs4 = dict(fs)
    fs4[P("MAIN.ANS", "MAIN")] = b"\x1b[1;31m\xdb\xb2RAW \x19n1end\r\n"
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.4")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [
        (lambda r: b"RAW" in r.data_for(1), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs4)
    d = relay.data_for(1)
    ok &= check("override sent untouched, only the ^Y commands are interpreted", done and finished and b"\x1b[1;31m\xdb\xb2RAW \r\nend" in d, d[-100:])
    ok &= check("the bundled MAIN was not used", b"Welcome, Bob!" not in d)
    print("scenario G: a user name is required: three empty tries log the caller off")
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.6")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        (lambda r: r.data_for(1).count(b"Handle") == 1, lambda r, mc: r.send(0, 1, b"\r\n")),
        (lambda r: r.data_for(1).count(b"Handle") == 2, lambda r, mc: r.send(0, 1, b"\r\n")),
        (lambda r: r.data_for(1).count(b"Handle") == 3, lambda r, mc: r.send(0, 1, b"\r\n")),
        (lambda r: r.count(2, 1) == 1 and r.count(3, 1) == 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs)
    d = relay.data_for(1)
    ok &= check("three empty user names: asked three times, then logged off, no password asked", done and finished and d.count(b"Handle") == 3 and b"Password" not in d and b"Welcome" not in d, d[-120:])
    ok &= check("the log on screen is just the Handle prompt", b"Type guest" not in d and b"Log on" not in d)
    print("scenario H: the REU: size found, header written, probe bytes put back; too small or missing: refused")
    stop_ready = [(lambda r: r.count(3, 1) >= 1, stop)]
    for banks, k, mb in ((256, 7, 16), (64, 5, 4), (16, 3, 1)):
        mc, done, relay, uci, finished = run(prg, stop_ready, vfs=fs, uci_args={"reu_banks": banks}, steps=30_000_000)
        hdr = bytes(uci.reu.mem.get(i, 0) for i in range(8))
        ok &= check(f"{mb} MB REU: header U64B, format 1, size code {k}", done and finished and hdr[:6] == b"U64B" + bytes([1, k]), hdr.hex())
        probes = [uci.reu.mem.get(b * 65536 + 0xFFFF, 0) for b in (3, 7, 15, 31, 63, 127, 255)]
        ok &= check(f"{mb} MB REU: the bytes the size probe used are put back", probes == [0] * 7, str(probes))
    for banks in (0, 8):
        mc, done, relay, uci, finished = run(prg, [], vfs=fs, uci_args={"reu_banks": banks}, steps=30_000_000)
        ok &= check(f"{banks * 64} KB REU: refused with a message, the board does not start", done and "no reu" in console_text(mc).lower() and relay.count(3, 1) == 0, mc.text()[-120:])

    ok &= access_scenario(prg, fs)
    ok &= ul_scenario(prg, fs)
    ok &= ea_scenario(prg, fs)
    ok &= pw_scenario(prg, fs)
    ok &= pfile_scenario(prg, fs)
    ok &= mainmenu_scenario(prg, fs)
    ok &= numlogin_scenario(prg, fs)
    ok &= ovlmiss_scenario(prg, fs)
    ok &= initmiss_scenario(prg, fs)
    ok &= hup_scenario(prg, fs)
    ok &= isolation_scenario(prg, fs)
    ok &= usersim.scenario(prg, fs)
    print("ALL PASSED" if ok else "FAILURES")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
