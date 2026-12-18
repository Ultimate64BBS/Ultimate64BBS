#!/usr/bin/env python3
"""Runs build/board on the simulator against the mock relay, with the real skin
files from system served as the SoftIEC drive."""
import os, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import check, ROOT
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import modstrip                  # (comment lines of a MODULE.TXT)
from muxsim import run, stop
import sim
import usersim


def build(nodes=2):
    env = dict(os.environ, PROG="board", VERSION=f"sim{nodes}", DEMO_NODES=str(nodes), BOOTSECS="0")
    subprocess.check_call(["sh", os.path.join(ROOT, "build.sh")], env=env, stdout=subprocess.DEVNULL)
    return os.path.join(ROOT, "build", f"U64BBS-sim{nodes}.prg")


MODULES = {"MODULE.TXT": None}


def P(name, module=None):
    return f"SYSTEM/{module or MODULES[name]}/{name}".encode()


CFG = b"NAME=Test\r\nSYSOP=Sysop\r\nHOST=192.168.1.2\r\nPORT=6400\r\n"


def user_rec(name, pw, flags=1, level=1, calls=0, username=b"", frm=b"", banner=b""):
    """one 256 byte record of the USERS file (see src/users.asm, version 2): the 64 byte login record (salted SHA-256 of salt + password),
    then the username (64), from (100) and banner (127)"""
    import hashlib
    salt = bytes((7 * i + len(name)) & 255 for i in range(1, 9))
    rec = bytes([flags, level]) + name.ljust(16, b"\0") + salt + hashlib.sha256(salt + pw.upper()).digest() + bytes([calls & 255, calls >> 8]) + b"\0" * 4
    return rec + username.ljust(36, b"\0") + frm.ljust(27, b"\0") + banner.ljust(27, b"\0") + b"\0" * 102


def users_file(*recs):
    return b"U64U" + bytes([2, 0, len(recs), 0]) + b"".join(recs)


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
    """the real systext files, served as SYSTEM/<module>/<file> on the mock drive"""
    d = os.path.join(ROOT, "system")
    fs = {}
    for mod in os.listdir(d):
        if os.path.isdir(os.path.join(d, mod)):
            for f in os.listdir(os.path.join(d, mod)):
                if os.path.isfile(os.path.join(d, mod, f)):       # (the shipped PFiles, SYSTEM/<AREA>/<NAME>/, are not screens)
                    fs[P(f, mod.upper())] = modstrip.read(os.path.join(d, mod, f))      # (a MODULE.TXT without its comment lines)
    fs[b"SYSTEM/PALETTE.TXT"] = open(os.path.join(d, "PALETTE.TXT"), "rb").read()      # (the board-wide palette)
    fs[P("MODULE.TXT", "TERMTYPE")] = (                  # (a fixed copy: the tests do not depend on how the sysop words these notices)
        b"[ANSI]\r\n\x19n2\x19c6ANSI terminal detected.\x19n1\x19c7Colors and cursor control are on.\x19n2\x19q1\r\n\r\n"
        b"[ANSIM]\r\n\x19n2\x19c6ANSI music terminal detected.\x19n1\x19c7Colors, cursor control and music are on.\x19n2\x19q1\r\n\r\n"
        b"[ASCII]\r\n\x19n2ASCII terminal detected.\x19n1Plain text only, no colors.\x19n1\x19q1\r\n\r\n"
        b"[CGFX]\r\n\x19n2\x19c6Commodore graphics terminal detected.\x19n1\x19c7PETSCII colors are on.\x19n1\x19q1\r\n")
    fs[b"BBS.CFG"] = CFG
    fs[b"LOCAL/USERS"] = users_file(user_rec(b"Bob", b"secret"), user_rec(b"Amy", b"secret"))     # the callers of the scenarios
    return fs


ANSI_REPLY = b"\x1b[24;80R"


def pet(b):
    return bytes((c + 0x80 if 0x41 <= c <= 0x5A else c - 0x20 if 0x61 <= c <= 0x7A else c) for c in b)


IDN = [0, 0, 0, 0]             # (extra Main: prompts login() adds: none now)


def login(n, name=b"bob", ask=lambda b: b):
    """steps: the user name prompt, then the password prompt (any password is accepted)"""
    IDN[n] = 0
    steps = [
        (lambda r: ask(b"Handle") in r.data_for(n), lambda r, mc: r.send(0, n, name + b"\r\n")),
        (lambda r: ask(b"Password") in r.data_for(n), lambda r, mc: r.send(0, n, b"secret\r\n")),
    ]
    return steps


BUNDLES = [P("MODULE.TXT", m) for m in ("TERMTYPE", "MAIN", "LOGOFF", "CONSOLE", "NEWUSER", "GLOBAL", "BOARDS", "UDBOARDS", "AREAED")]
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
    prompts = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).count(b"Main: ") - IDN[1]
    ok = True
    for who, level in ((b"Bob", 1), (b"Boss", 3)):
        print(f"scenario access: {who.decode()} (level {level}): LOW needs 1, HIGH needs 2")
        vfs = dict(fs)
        vfs[P("MAIN.MEN", "MAIN")] = men
        vfs[b"LOCAL/USERS"] = users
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
    """UL (MAIN.MEN, level 1): the user list in pages of twenty from the USERS overlay; UL alone shows the next page; a level 0 caller does not get it"""
    men = b"UL 1 entry UL\r\n"
    names = [b"Boss", b"Bob"] + [b"User%02d" % i for i in range(3, 26)]
    ok = True
    for who, level in ((b"Bob", 1), (b"Zed", 0)):
        print(f"scenario UL: {who.decode()} (level {level})")
        recs = [user_rec(b"Boss", b"secret", 1, 3), user_rec(b"Bob", b"secret")] + [user_rec(n, b"secret") for n in names[2:]]
        if who == b"Zed":
            recs.append(user_rec(b"Zed", b"secret", 1, 0))
        vfs = dict(fs)
        vfs[P("MAIN.MEN", "MAIN")] = men
        vfs[b"LOCAL/USERS"] = users_file(*recs)
        prompts = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).count(b"Main: ") - IDN[1]
        pages = lambda r, t: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).count(t)
        script = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1, who) + [
            (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"ul\r")),
        ] + ([
            (lambda r: pages(r, b"Page 1 of 2") >= 1, lambda r, mc: r.send(0, 1, b">")),
            (lambda r: pages(r, b"Page 2 of 2") >= 1, lambda r, mc: r.send(0, 1, b">")),
            (lambda r: pages(r, b"Page 1 of 2") >= 2, lambda r, mc: r.send(0, 1, b"<")),
            (lambda r: pages(r, b"Page 2 of 2") >= 2, lambda r, mc: r.send(0, 1, b"q")),
            (lambda r: prompts(r) >= 2, stop),
        ] if level >= 1 else [
            (lambda r: prompts(r) >= 2, lambda r, mc: r.send(0, 1, b"ul\r")),
            (lambda r: prompts(r) >= 3, stop),
        ])
        mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
        d = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
        ok &= check(f"{who.decode()}: finished", done and finished, d[-200:])
        if level >= 1:
            pg = d.split(b"Page 1 of 2")
            ok &= check("UL page 1: twenty users, Boss at level 3, Page 1 of 2, then < > Q", re.search(rb"  1 Boss +3 +\d+", d) is not None and len(pg) >= 2 and b" 20 User20" in pg[0] and b" 21 User21" not in pg[0] and b"prev" in d, d[-500:])
            ok &= check("> shows page 2: users 21 to 25", b"Page 2 of 2" in d and b" 21 User21" in pg[1] and b" 25 User25" in d, d[-300:])
            ok &= check("> after the last page wraps to page 1; < from page 1 goes to the last page; Q returns to the prompt", d.count(b"Page 1 of 2") == 2 and d.count(b"Page 2 of 2") == 2, d[-300:])
        else:
            ok &= check("level 0: UL says Sorry, you have not been cleared to use that command", d.count(b"Sorry, you have not been cleared to use\r\nthat command.") == 2 and b"Unknown command" not in d and b"Page 1" not in d, d[-300:])
    return ok


def netmail_scenario(prg, fs, visual=False):
    """MS to an address (zone:net/node): the packet goes to FTN/OUT, the copy is mail to the sender (visual: written in the visual editor, which keeps its cursor in the state page)"""
    print("scenario NETMAIL: MS to an address" + (" (visual editor)" if visual else ""))
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"W 1 entry WRITEMAIL\r\nEP 1 entry XEP\r\n"
    vfs[b"LOCAL/FTN1.CFG"] = b"NET=FIDONET\r\nADR=1:387/9999\r\nON=Y\r\nORG=Test\r\n"
    vfs[b"LOCAL/FTN2.CFG"] = b"NET=COMMODORENET\r\nADR=64:500/87\r\nON=Y\r\nORG=Test\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    seen = lambda t, n=1: (lambda r: strip(r).count(t) >= n)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"bob") + ([
        (lambda r: prompts(r) >= 1, send(b"ep\r")),
        (seen(b"to continue."), send(b"1")),
        (seen(b"Visual editor"), send(b"\r")),
        (lambda r: prompts(r) >= 2, send(b"w\r")),
    ] if visual else [
        (lambda r: prompts(r) >= 1, send(b"w\r")),
    ]) + [
        (seen(b"To (account"), send(b"enlightener@64:500/1\r")),  # longer than 16 characters: the slash is past the name copy
        (seen(b"Subject:"), send(b"Hello ROF\r")),   # the name came with the address: no "To name" question
    ] + ([
        (seen(b"Ultimate64BBS Visual Editor"), send(b"hi gary\x18s")),
    ] if visual else [
        (seen(b"Line Editor"), send(b"hi gary\r.s\r")),
    ]) + [
        (seen(b"Mail sent."), None),
        (lambda r: prompts(r) >= (3 if visual else 2), stop),
    ]
    script = [(a, b if b else (lambda r, mc: None)) for a, b in script]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-600:])
    files = getattr(uci, "files", {})
    pk = [k for k in files if "/FTN/OUT/" in k and k.endswith(".PKT")]
    ok &= check("a packet is in FTN/OUT", len(pk) == 1, sorted(files))
    data = bytes(files[pk[0]]) if pk else b""
    ok &= check("the packet is for 64:500/1 and has the text and the CommodoreNet sender 64:500/87", b"hi gary" in data and b"enlightener" in data and data[0:4] == bytes([87, 0, 1, 0]) and data[34:36] == bytes([64, 0]), data[:60].hex())
    cp = [k for k in files if "/USERS/" in k and "/MAIL/M" in k]
    mine = b"".join(bytes(files[k]) for k in cp)
    ok &= check("the copy is in the sender's mail with the subject and the text", b"Subj: Hello ROF" in mine and b"hi gary" in mine, str(sorted(cp)))
    ok &= check("the copy says who and where: Netmail to enlightener at 64:500/1", b"Netmail to enlightener at 64:500/1" in mine, repr(mine[-120:]))
    return ok


def ftn_packet(msgs, zone=64):
    """a type 2+ packet 64:500/1 -> 64:500/87 with netmails: msgs = [(to, from, subject, text)]"""
    import struct
    h = bytearray(58)
    struct.pack_into("<HHHHHHHHHH", h, 0, 1, 87, 2026, 11, 13, 22, 17, 0, 0, 2)     # nodes, date, baud, type 2
    struct.pack_into("<HH", h, 20, 500, 500)
    struct.pack_into("<HH", h, 34, zone, zone)
    struct.pack_into("<HH", h, 46, zone, zone)
    out = bytes(h)
    for to, frm, subj, text in msgs:
        out += struct.pack("<HHHHHHH", 2, 1, 87, 500, 500, 1, 0) + b"13 Dec 26  22:17:25\0"
        out += to + b"\0" + frm + b"\0" + subj + b"\0" + b"\x01INTL 64:500/87 64:500/1\r" + text + b"\0"
    return out + b"\0\0"


def ftnin_scenario(prg, fs):
    """FTNIN: a netmail to a caller's name goes into his mail; a name nobody has goes to the sysop's mail"""
    print("scenario FTNIN: netmail into the mail of the caller (unknown names: the sysop)")
    vfs = dict(fs)
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3), user_rec(b"Amy", b"secret"), user_rec(b"Bob", b"secret"))
    vfs[b"LOCAL/FTN1.CFG"] = b"NET=COMMODORENET\r\nADR=64:500/87\r\nON=Y\r\nORG=Test\r\n"
    vfs[b"LOCAL/FTN/IN/00000001.PKT"] = ftn_packet([(b"amy", b"Gary McCulloch", b"Welcome", b"hello amy\r"),
                                                    (b"Nobody", b"Gary McCulloch", b"Lost", b"who is this\r")])
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"boss") + [
        (lambda r: prompts(r) >= 1, send(b"ftnin\r")),
        (lambda r: prompts(r) >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-500:])
    ok &= check("two messages imported", b"Imported 2" in d, d[-300:])
    files = getattr(uci, "files", {})
    amy = bytes(files.get("/FLASH/U64BBS/LOCAL/USERS/002/MAIL/M00001.TXT", b""))
    ok &= check("Amy's mail: From, Subj and the text", amy.startswith(b"From: Gary McCulloch\r") and b"Subj: Welcome\r" in amy and b"hello amy" in amy and b"To:" not in amy, str(amy))
    boss = bytes(files.get("/FLASH/U64BBS/LOCAL/USERS/001/MAIL/M00001.TXT", b""))
    ok &= check("the sysop gets the message for Nobody, marked", b"(netmail for Nobody)" in boss and b"who is this" in boss, str(boss))
    nx = bytes(files.get("/FLASH/U64BBS/LOCAL/USERS/002/MAIL/NEXT", b""))
    ok &= check("NEXT is 2 in Amy's mail", nx == b"00002\r", str(nx))
    return ok


def mailread_scenario(prg, fs):
    """R: the first new message is shown, N moves on, R answers it (Re: subject), D deletes it; the pointer file keeps what was read"""
    print("scenario MAILREAD: read, reply, delete")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"W 1 entry WRITEMAIL\r\nR 1 entry READMAIL\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    seen = lambda t, n=1: (lambda r: strip(r).count(t) >= n)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"bob") + [
        (lambda r: prompts(r) >= 1, send(b"r\r")),
        (seen(b"You have no mail."), None),
        (lambda r: prompts(r) >= 2, send(b"w\r")),
        (seen(b"To (account"), send(b"1\r")),
        (seen(b"Subject:"), send(b"Note\r")),
        (seen(b"Line Editor"), send(b"remember the milk\r.s\r")),
        (seen(b"Mail sent."), None),
        (lambda r: prompts(r) >= 3, send(b"zz\r")),
        (seen(b"You have new mail."), None),
        (lambda r: prompts(r) >= 4, send(b"r\r")),
        (seen(b"[N]ext", 1), send(b"r")),
        (seen(b"Line Editor", 2), send(b".q\r")),
        (seen(b"Quoted."), send(b"ok\r.s\r")),
        (seen(b"Mail sent.", 2), None),
        (lambda r: prompts(r) >= 5, send(b"r\r")),
        (seen(b"Message 2 of 2"), send(b"d")),
        (seen(b"Deleted."), None),
        (lambda r: prompts(r) >= 6, send(b"r\r")),
        (seen(b"Message 1 of 1", 2), send(b"q")),
        (seen(b"Quit"), None),
        (lambda r: prompts(r) >= 7, stop),
    ]
    script = [(a, b if b else (lambda r, mc: None)) for a, b in script]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-600:])
    ok &= check("message 1 shown with header and text", b"Message 1 of 1" in d and b"From: Bob" in d and b"Subj: Note" in d and b"remember the milk" in d, d[-900:])
    ok &= check(".Q quoted the message read into the reply", b"Bob wrote:" in d and b"> remember the milk" in d, d[-900:])
    ok &= check("the reply is titled Re: Note and comes first as new (message 2 of 2)", b"Subj: Re: Note" in d and b"Message 2 of 2" in d, d[-900:])
    files = getattr(uci, "files", {})
    base = "/FLASH/U64BBS/LOCAL/USERS/001/MAIL/"
    ok &= check("D removed the second file, the first stays", base + "M00001.TXT" in files and base + "M00002.TXT" not in files, sorted(files))
    ok &= check("the pointer file says 00002", bytes(files.get(base + "PTR", b"")) == b"00002\r", str(files.get(base + "PTR")))
    return ok


def mail_scenario(prg, fs):
    """W and F: the account and the subject are asked, the editor collects the text, .S delivers one file per message"""
    print("scenario MAIL: write mail and feedback")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"W 1 entry WRITEMAIL\r\nF 1 entry FEEDBACK\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    seen = lambda t, n=1: (lambda r: strip(r).count(t) >= n)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"bob") + [
        (lambda r: prompts(r) >= 1, send(b"w\r")),
        (seen(b"To (account"), send(b"nobody\r")),
        (lambda r: prompts(r) >= 2, send(b"w\r")),
        (seen(b"To (account", 2), send(b"amy\r")),
        (seen(b"Subject:"), send(b"Hello Amy\r")),
        (seen(b"Line Editor"), send(b"hi amy\rsecond\r.s\r")),
        (seen(b"Mail sent."), None),
        (lambda r: prompts(r) >= 3, send(b"f\r")),
        (seen(b"(y/N) "), send(b"y")),
        (seen(b"Line Editor", 2), send(b"it works\r.s\r")),
        (seen(b"Mail sent.", 2), None),
        (lambda r: prompts(r) >= 4, stop),
    ]
    script = [(a, b if b else (lambda r, mc: None)) for a, b in script]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-400:])
    ok &= check("an unknown handle is refused", b"No such user." in d, d[-500:])
    files = getattr(uci, "files", {})
    f1 = bytes(files.get("/FLASH/U64BBS/LOCAL/USERS/002/MAIL/M00001.TXT", b""))
    ok &= check("W: a file for account 2, header and text", f1.startswith(b"From: Bob\rDate: ") and b"\rSubj: Hello Amy\r\rhi amy\rsecond\r" in f1, str(f1))
    f2 = bytes(files.get("/FLASH/U64BBS/LOCAL/USERS/001/MAIL/M00001.TXT", b""))
    ok &= check("F: a file for account 1 titled Feedback", b"Subj: Feedback\r\rit works\r" in f2, str(f2))
    nx = bytes(files.get("/FLASH/U64BBS/LOCAL/USERS/001/MAIL/NEXT", b"")) + bytes(files.get("/FLASH/U64BBS/LOCAL/USERS/002/MAIL/NEXT", b""))
    ok &= check("NEXT counts on, one for each account", nx == b"00002\r00002\r", str(nx))
    return ok


def palette_scenario(prg, fs):
    """the palette: the roles g-z of ^Yc / ^Yz are the colours of the board's PALETTE section (stock: the shipped SYSTEM/PALETTE.TXT);
    a board's own LOCAL MODULE.TXT with a PALETTE section recolours the stock screens (here WARNING = yellow, SECOND = red) without copying them"""
    print("scenario PALETTE: the colour roles")
    roles = [(b"g", b"PRIMARY", 6), (b"h", b"SECOND", 5), (b"i", b"THIRD", 3), (b"j", b"TEXT", 7), (b"k", b"INFO", 6), (b"l", b"SUCCESS", 2),
             (b"m", b"WARNING", 3), (b"n", b"ERROR", 1), (b"o", b"DISABLED", 8), (b"p", b"UNKNOWN", 7), (b"q", b"PROMPT", 6)]
    mine = {n: v for _, n, v in roles}
    mine[b"WARNING"] = 5
    mine[b"PROMPT"] = 3
    mine[b"SECOND"] = 1
    sec = lambda d: b"".join(l + b"=" + b"%x " % d[n] + n + b"\n" for l, n, _ in roles)
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    def run_o(vfs):
        script = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1, b"bob") + [
            (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"o\r")),
            (lambda r: strip(r).count(b"Are you sure") >= 1, lambda r, mc: r.send(0, 1, b"n")),
            (lambda r: prompts(r) >= 2, stop),
        ]
        mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
        raw = relay.data_for(1)
        i = raw.find(b"Are you sure")
        return done and finished, raw[i - 8:i + 60]
    ok_, seg = run_o(dict(fs))
    ok = check("stock palette: Are you sure is cyan (PROMPT), the ? magenta (SECOND), (y/N) white (TEXT)", ok_ and seg.startswith(b"\x1b[22;36mAre you sure\x1b[22;35m? \x1b[22;37m(y/N)"), str(seg))
    vfs = dict(fs)
    vfs[b"LOCAL/PALETTE.TXT"] = b"[PALETTE]\n" + sec(mine) + b"\n[PALETTEP]\n" + sec(mine) + b"\n"
    ok_, seg = run_o(vfs)
    ok &= check("a board's own PALETTE section recolours the stock screen: PROMPT yellow, SECOND red", ok_ and seg.startswith(b"\x1b[22;33mAre you sure\x1b[22;31m? \x1b[22;37m(y/N)"), str(seg))
    return ok


def help_scenario(prg, fs):
    """HELP <topic>: SYSTEM/HELP/<TOPIC>.TXT, the sysop's LOCAL/HELP one wins, an unknown topic is told, a bad name too"""
    print("scenario HELP: HELP <topic>")
    vfs = dict(fs)
    vfs[b"SYSTEM/HELP/MAIL.TXT"] = b"Stock mail help\nsecond line\n"
    vfs[b"SYSTEM/HELP/PW.TXT"] = b"Stock pw help\n"
    vfs[b"LOCAL/HELP/PW.TXT"] = b"Sysop pw help\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    helps = lambda r: len(re.findall(rb"Help(?:/\w+)?: ", strip(r)))
    def send(text):
        return lambda r, mc: r.send(0, 1, text)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"bob") + [
        (lambda r: prompts(r) >= 1, send(b"help mail\r")),
        (lambda r: helps(r) >= 1, send(b"\r")),
        (lambda r: prompts(r) >= 2, send(b"HELP pw\r")),
        (lambda r: helps(r) >= 2, send(b"\r")),
        (lambda r: prompts(r) >= 3, send(b"help nosuch\r")),
        (lambda r: helps(r) >= 3, send(b"\r")),
        (lambda r: prompts(r) >= 4, send(b"help ../x\r")),
        (lambda r: helps(r) >= 4, send(b"\r")),
        (lambda r: prompts(r) >= 5, send(b"help\r")),
        (lambda r: helps(r) >= 5, send(b"\r")),
        (lambda r: prompts(r) >= 6, send(b"h\r")),
        (lambda r: helps(r) >= 6, send(b"\r")),
        (lambda r: prompts(r) >= 7, send(b"help mail\r")),
        (lambda r: helps(r) >= 7, send(b"\r")),
        (lambda r: prompts(r) >= 8, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-400:])
    ok &= check("HELP alone shows the topic MENU", d.count(b"To abort any text, press the SPACE") == 2, d[-600:])
    ok &= check("HELP MAIL shows the stock file, again after other help commands (no stale folder)", d.count(b"Stock mail help") == 2 and b"second line" in d, d[-600:])
    ok &= check("the sysop's own file wins", b"Sysop pw help" in d and b"Stock pw help" not in d, d[-600:])
    raw = relay.data_for(1)
    ok &= check("the shipped topics are coloured: the title on the purple bar, keys in white, no stray marker", b"\x1b[45mHELP: how it works" in raw and b"\x1b[22;37mSPACE" in raw and b"\\+" not in raw and b"\\c" not in raw, str(raw[-300:]))
    ok &= check("an unknown topic and a bad name are told", d.count(b"No such topic") == 2, d[-600:])
    ok &= check("the prompt comes back after each, no question", prompts(relay) >= 5 and b"Want to see more" not in d, d[-400:])
    return ok


def editor_scenario(prg, fs):
    """XED (the line editor): typed lines, word wrap, .L .R .D .E .I .N, .S writes the file"""
    print("scenario ED: the line editor")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"XED 1 entry XED\r\n"
    vfs[P("HELP.TXT", "EDITOR")] = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "system", "editor", "HELP.TXT"), "rb").read().replace(b"\n", b"\r\n")
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    long = b"alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigma tau upsilon"
    def send(text):
        return lambda r, mc: r.send(0, 1, text)
    def seen(txt):
        return lambda r: txt in strip(r)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"bob") + [
        (lambda r: prompts(r) >= 1, send(b"xed\r")),
        (seen(b"Line Editor"), send(b"hello world\rsecond line\r" + long + b"\r")),
        (seen(b"upsilon"), send(b".l\r")),
        (lambda r: strip(r).count(b"1: hello world") >= 1, send(b".d2\r.r\r")),
        (lambda r: strip(r).count(b"Deleted.") >= 1, send(b".e1\rHELLO\r.i1\rfirst\r\r.l\r")),
        (lambda r: strip(r).count(b"1: first") >= 1 and strip(r).count(b"2: HELLO") >= 1, send(b".h\r")),
        (seen(b"Read range (*) selection info [No]?"), send(b"y")),
        (seen(b"ALL lines"), send(b"y")),
        (seen(b"Unindent remove"), send(b"y")),
        (seen(b"Backspace deletes"), send(b".?\r")),
        (lambda r: strip(r).count(b"Read range (*) selection info [No]?") >= 2, send(b"n.x.s\r")),
        (seen(b"Saved."), None),
        (lambda r: prompts(r) >= 2, stop),
    ]
    script = [(a, b if b else (lambda r, mc: None)) for a, b in script]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-300:])
    ok &= check("the lines are listed with numbers", b"1: hello world" in d and b"2: second line" in d, d[-600:])
    ok &= check("a long line wraps at the margin", b"3: alpha beta" in d or b"4: " in d, d[-600:])
    ok &= check("D, E, I, an unknown dot command", b"Deleted." in d and b"2: HELLO" in d and b"1: first" in d and b"Delete 2" in d and b"List" in d and b"Save" in d, d[-700:])
    ok &= check("H and ? show the help file page by page, N ends it", d.count(b"Command: Help") == 2 and b"Read editing tips [No]?" in d and b"LAST line" in d and b"Backspace deletes" in d and d.count(b"Command: No") == 0, d[-900:])
    ok &= check("a period in the first column answers Command: (the period is not echoed)", d.count(b"Command: ") >= 5 and b"Command: ." not in d, d[-500:])
    f = getattr(uci, "files", {}).get("/FLASH/U64BBS/LOCAL/EDITOR.TXT")
    f = bytes(f) if f is not None else None
    ok &= check("S wrote the text, a CR after each line", f is not None and f.startswith(b"first\rHELLO\r") and f.count(b"\r") >= 4, str(f))
    return ok


def cterm_scenario(prg, fs):
    """terminal detection: after the cursor report the board sends ESC[c; an answer that starts ESC[=67;84;101;114;109; (CTerm) gets the notice
    [ANSIM] and sets bit 7 of dstate (ANSI music possible); a plain VT answer, no answer, or a board without the section get [ANSI]"""
    print("scenario CTERM: the CTerm check at the terminal detection")
    labels = sim.read_labels(prg)
    strip = lambda r: re.sub(rb"\x1b\[[0-9;=?]*[A-Za-z]", b"", r.data_for(1))
    ok = True
    cases = (("a CTerm answers", b"\x1b[=67;84;101;114;109;1;326c", True, True),
             ("a CTerm answers in single bytes", [bytes([c]) for c in b"\x1b[=67;84;101;114;109;1;326c"], True, True),
             ("a plain VT answers ESC[?1;2c", b"\x1b[?1;2c", False, True),
             ("an answer that starts like CTerm but is not (ESC[=67;84;101;114;108;)", b"\x1b[=67;84;101;114;108;1;1c", False, True),
             ("no answer", None, False, True),
             ("a CTerm answers but TERMTYPE has no ANSIM section", b"\x1b[=67;84;101;114;109;1;326c", True, False))
    for name, answer, cterm, has_sect in cases:
        vfs = dict(fs)
        if not has_sect:
            tb = vfs[P("MODULE.TXT", "TERMTYPE")]
            i = tb.index(b"[ANSIM]"); j = tb.index(b"[ASCII]")
            vfs[P("MODULE.TXT", "TERMTYPE")] = tb[:i] + tb[j:]
        def reply(r, mc, answer=answer):
            for chunk in (answer if isinstance(answer, list) else [answer]):
                r.send(0, 1, chunk)
        script = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + ([(lambda r: b"\x1b[c" in r.data_for(1), reply)] if answer is not None else []) + [
            (lambda r: strip(r).count(b"terminal detected.") >= 1 and b"Handle" in strip(r), stop),
        ]
        mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
        d = relay.data_for(1)
        t = strip(relay)
        ok &= check(f"{name}: finished", done and finished, t[-200:])
        ok &= check(f"{name}: ESC[c is sent right after the cursor report", d.find(b"\x1b[6n") == 0 and d.find(b"\x1b[c") > d.find(b"\x1b[6n"), d[:20])
        want = b"ANSI music terminal detected." if cterm and has_sect else b"ANSI terminal detected."
        ok &= check(f"{name}: the notice is '{want.decode()}'", want in t and (b"music terminal" not in t or want.startswith(b"ANSI music")), t[:160])
        ok &= check(f"{name}: dstate bit 7 (CTerm) is {'set' if cterm else 'clear'} for the node", (mc.mem[labels["dstate"] + 1] & 0x80 != 0) == cterm, hex(mc.mem[labels["dstate"] + 1]))
        ok &= check(f"{name}: no Backspace or columns question for an ANSI caller", b"BACKSPACE" not in d and b"COLUMNS" not in d)
    return ok


def ep_scenario(prg, fs):
    """EP (entry XEP, EP.OVL): the caller's preferences. Local time: the board's clock moved by the caller's hours, set with = and -
    (days, months, years and leap years roll over); editor: line or visual. Both are kept in the spare bytes of his user record."""
    print("scenario EP: preferences")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"EP 1 entry XEP\r\nXED 1 entry XED\r\n"
    labels = sim.read_labels(prg)
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    def at(clock, text):
        def f(r, mc):
            for i, c in enumerate(clock):
                mc.mem[labels["clk_buf"] + i] = c
            r.uci.time_text = bytes(clock)                  # (the board reads the clock again every second: it gets this one too)
            mc.mem[labels["clk_ok"]] = 1
            mc.mem[labels["clk_last"]] = mc.mem[0xA2]       # (the board reads the clock again a second from now: not before the keys are handled)
            r.send(0, 1, text)
        return f
    def seen(txt, n=1):
        return lambda r: strip(r).count(txt) >= n
    caps = {}
    A = b"Mon 2026/12/07 19:14:12"
    B = b"Thu 2026/12/31 22:14:12"
    C = b"Wed 2028/03/01 01:14:12"
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY + b"\x1b[=67;84;101;114;109;1;326c")),     # (a CTerm: bit 7 of dstate)
    ] + login(1, b"bob") + [
        (lambda r: prompts(r) >= 1, at(A, b"ep\r")),
        (seen(b"to continue."), at(A, b"5")),
        (seen(b"Press RETURN if the time is correct."), at(A, b"-")),
        (seen(b"6:14p  (-1 hours)"), at(A, b"=" * 6)),
        (seen(b"Tue  8-Dec-2026  12:14a  (+5 hours)"), at(B, b"=")),
        (seen(b"Fri  1-Jan-2027  4:14a  (+6 hours)"), at(C, b"-" * 8)),
        (seen(b"Tue 29-Feb-2028  11:14p  (-2 hours)"), at(C, b"\r")),
        (seen(b"to continue.", 2), at(C, b"1")),
        (seen(b"Visual editor"), at(C, b"2")),
        (seen(b"Letters"), lambda r, mc: (caps.__setitem__("off", mc.mem[labels["dstate"] + 1]), r.send(0, 1, b"4"))),
        (seen(b"Enabled"), lambda r, mc: (caps.__setitem__("on", mc.mem[labels["dstate"] + 1]), caps.__setitem__("stub", bytes(mc.mem[0xFC54:0xFC5D])), r.send(0, 1, b"\r"))),
        (lambda r: prompts(r) >= 2, send_xed := (lambda r, mc: r.send(0, 1, b"xed\r"))),
        (seen(b"Ultimate64BBS Visual Editor"), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-300:])
    ok &= check("EP clears the screen and shows the table with the local time", b"Edit Preferences" in d and re.search(rb"5\) Loc Time\s*: Mon  7-Dec-2026  7:14p  \(\+0 hours\)", d) is not None and re.search(rb"1\) Editor\s*: Line editor", d) is not None and b"\x1b[2J" in relay.data_for(1), d[-600:])
    rows = d[d.index(b"Edit Preferences"):].split(b"\r\n")
    r1 = next((x for x in rows if b"1) Editor" in x), b""); r2 = next((x for x in rows if b"3) Grid" in x), b""); r5 = next((x for x in rows if b"5) Loc Time" in x), b"")
    ok &= check("two columns at 80: 1 and 2 on a row, 3 and 4 on the next, 5 alone; the right column starts at column 42 (index, 1 based 43) and its colon is at column 54 on both rows (inside 80 columns)",
                b"2) Main menu" in r1 and b"4) Music" in r2 and b"2)" not in r2 and b"4)" not in r1 and r1.index(b"2)") == 42 and r2.index(b"4)") == 42 and r1.index(b"u:") + 1 == 54 and r2.index(b":", 41) == 54 and len(r1) <= 80 and len(r2) <= 80 and b"3)" not in r5 and b"(+0 hours)" in r5, repr((r1, r2, r5)))
    ok &= check("= and - move the time by an hour, past midnight into the next day", b"Mon  7-Dec-2026  6:14p  (-1 hours)" in d and b"Tue  8-Dec-2026  12:14a  (+5 hours)" in d, d[-900:])
    ok &= check("the year rolls over, and a leap day is found", b"Fri  1-Jan-2027  4:14a  (+6 hours)" in d and b"Tue 29-Feb-2028  11:14p  (-2 hours)" in d, d[-900:])
    ok &= check("Enter keeps the hours, the table shows them; 1 switches the editor", d.count(b"(-2 hours)") >= 3 and re.search(rb"1\) Editor\s*: Visual editor", d) is not None, d[-900:])
    f = [v for k, v in getattr(uci, "files", {}).items() if k.endswith("/USERLIST.BIN")]
    f = bytes(f[0]) if f else b""
    recs = [f[8 + i * 64: 8 + (i + 1) * 64] for i in range((len(f) - 8) // 64)] if len(f) > 8 else []
    mine = [r for r in recs if r[2:5].lower() == b"bob"]
    ok &= check("the user record has the timezone (-2) and the editor (1) in bytes 60 and 61", len(mine) == 1 and mine[0][60] == 254 and mine[0][61] == 1, str([r[58:64].hex() for r in recs]))
    ok &= check("item 2 is the main menu: numbered first, 2 switches to letters (byte 62 = 1)", re.search(rb"2\) Main menu\s*: Numbered", d) is not None and re.search(rb"2\) Main menu\s*: Letters", d) is not None and len(mine) == 1 and mine[0][62] & 1 == 1, d[-500:])
    ok &= check("api_caps: INIT wrote the routine at $FC54 (ldx cur, lda dstate,x, and #$40, rts); a CTerm caller on ANSI: the music bit (bit 6 of dstate) is clear while EP Music is Disabled and set at once when EP enables it (bit 7, the CTerm, stays)", caps.get("off") == 0x80 and caps.get("on") == 0xC0 and caps["stub"][-3:] == bytes([0x29, 0x40, 0x60]) and caps["stub"][0] in (0xA6, 0xAE), repr(caps))
    ok &= check("item 4 is Music: Disabled by default, 4 switches it to Enabled (byte 62 bit 3), the menu and grid bits stay (byte 62 = 9)", re.search(rb"4\) Music\s*: Disabled", d) is not None and re.search(rb"4\) Music\s*: Enabled", d) is not None and len(mine) == 1 and mine[0][62] == 9, d[-500:])
    ok &= check("with the visual editor chosen, XED starts the visual one", d.count(b"Ultimate64BBS Visual Editor") >= 1 and d.count(b"Line Editor") == 0, d[-300:])
    return ok


def vised_scenario(prg, fs):
    """VISED.OVL: the visual ANSI editor (chosen in EP): typing, arrows, Home/End/Delete, Enter, Backspace, Ctrl-Y, Ctrl-P, Ctrl-X S"""
    print("scenario VISED: the visual editor")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"EP 1 entry XEP\r\nXED 1 entry XED\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    def send(text):
        return lambda r, mc: r.send(0, 1, text)
    def seen(txt, n=1):
        return lambda r: strip(r).count(txt) >= n
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"bob") + [
        (lambda r: prompts(r) >= 1, send(b"ep\r")),
        (seen(b"to continue."), send(b"1")),
        (seen(b"Visual editor"), send(b"\r")),
        (lambda r: prompts(r) >= 2, send(b"xed\r")),
        (seen(b"Ultimate64BBS Visual Editor"), send(b"helo\x1b[D\x1b[Dl\x1b[F\rworld!\x7f\x19b\x11c\x1b[H\x1b[3~W")),
        (lambda r: b"World" in strip(r), send(b"\x10")),
        (lambda r: b"hello\r\nWorld" in strip(r), send(b"x")),
        (lambda r: strip(r).count(b"Ultimate64BBS Visual Editor") >= 2, send(b"\x1b[F\r" + b"word " * 30)),
        (lambda r: strip(r).count(b"word word") >= 2, send(b"\x18l")),
        (seen(b"Line editor: 3 lines.  .S to Save, .H for Help."), send(b"x\x19y\x11z\r.l\r")),
        (lambda r: strip(r).count(b"1: hello") >= 1, send(b".v\r")),
        (lambda r: strip(r).count(b"Ultimate64BBS Visual Editor") >= 3, send(b"\x18s")),
        (seen(b"Saved."), None),
        (lambda r: prompts(r) >= 3, stop),
    ]
    script = [(a, b if b else (lambda r, mc: None)) for a, b in script]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-400:])
    ok &= check("the header, the bar, the preview and the redraw", d.count(b"Ultimate64BBS Visual Editor") >= 2 and b"A: Abort    S: Save" in d, d[-600:])
    ok &= check("the preview keeps the line breaks", b"hello\r\nWorld" in d, d[-600:])
    f = getattr(uci, "files", {}).get("/FLASH/U64BBS/LOCAL/EDITOR.TXT")
    f = bytes(f) if f is not None else None
    ok &= check("S wrote the text edited with the cursor keys", f == b"hello\rWorld\x19b\x11c\r" + b"word " * 30 + b"\rx\\y{z\r", str(f))
    ok &= check("the line editor takes ^Y and ^Q as \\ and {", b"4: x\\y{z" in d, d[-600:])
    return ok


def pscreen(data, cols=40, rows=25):
    """a PETSCII terminal: what is on its screen after the bytes (home, clear, cursor keys, CR, printable; lower/upper case set)"""
    scr = [[" "] * cols for _ in range(rows)]
    r = c = 0
    for b in data:
        if b == 0x13: r = c = 0
        elif b == 0x93: scr = [[" "] * cols for _ in range(rows)]; r = c = 0
        elif b == 0x11: r = min(r + 1, rows - 1)
        elif b == 0x91: r = max(r - 1, 0)
        elif b == 0x1D: c = min(c + 1, cols - 1)
        elif b == 0x9D: c = max(c - 1, 0)
        elif b == 0x0D: c = 0; r = min(r + 1, rows - 1)
        elif b < 0x20 or 0x80 <= b < 0xA0: pass
        else:
            ch = chr(b - 0x80) if 0xC1 <= b <= 0xDA else chr(b + 0x20) if 0x41 <= b <= 0x5A else chr(b)
            scr[r][c] = ch
            c += 1
            if c >= cols: c = 0; r = min(r + 1, rows - 1)
    return ["".join(x).rstrip() for x in scr]


def visedp_scenario(prg, fs):
    """VISEDP.OVL: the visual editor on a PETSCII caller (40 columns): typing, cursor keys, INST/DEL, wrap, Ctrl-P, Ctrl-X L, .V, Ctrl-X S"""
    print("scenario VISEDP: the visual editor for PETSCII")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"EP 1 entry XEP\r\nXED 1 entry XED\r\n"
    def send(text):
        return lambda r, mc: r.send(0, 2, text)
    def seen(txt, n=1):
        return lambda r: r.data_for(2).count(pet(txt)) >= n
    prompts = lambda r: r.data_for(2).count(pet(b"Main"))
    script = [
        (lambda r: r.count(3, 2) == 1, lambda r, mc: r.send(1, 2, b"\x00" + b"10.0.0.8")),
        (lambda r: b"PRESS BACKSPACE" in r.data_for(2), lambda r, mc: r.send(0, 2, b"\x14")),
        (lambda r: b"40 OR 80" in r.data_for(2), lambda r, mc: r.send(0, 2, b"4")),
    ] + login(2, b"bob", pet) + [
        (lambda r: prompts(r) >= 1, send(pet(b"ep\r"))),
        (seen(b"to continue."), send(b"1")),
        (seen(b"Visual editor"), send(b"\r")),
        (lambda r: prompts(r) >= 2, send(pet(b"xed\r"))),
        (seen(b"Visual Editor  F4 Menu  F3 Preview"), send(pet(b"helo") + b"\x9d\x9d" + pet(b"l") + b"\x1d\x1d\r" + pet(b"world!") + b"\x14\x19" + pet(b"b") + b"\x9d" * 7 + b"\x94" + pet(b"W"))),
        (lambda r: pet(b"World") in r.data_for(2), send(b"\x10")),
        (lambda r: r.data_for(2).count(pet(b"hello")) >= 2, send(b"x")),
        (lambda r: r.data_for(2).count(pet(b"Visual Editor  F4 Menu  F3 Preview")) >= 2, send(b"\x1d\x1d\x1d\x1d\x1d\x1d\r" + pet(b"word ") * 30)),
        (lambda r: r.data_for(2).count(pet(b"word word")) >= 2, send(b"\x18" + pet(b"l"))),
        (seen(b"Line editor: 3 lines.  .S to Save, .H for Help."), send(pet(b"xy\r.l\r"))),
        (seen(b"4: xy"), send(pet(b".v\r"))),
        (lambda r: r.data_for(2).count(pet(b"Visual Editor  F4 Menu  F3 Preview")) >= 3, send(b"\x18" + pet(b"s"))),
        (seen(b"Saved."), None),
        (lambda r: prompts(r) >= 3, stop),
    ]
    script = [(a, b if b else (lambda r, mc: None)) for a, b in script]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = relay.data_for(2)
    ok = check("finished", done and finished, str(d[-300:]))
    f = getattr(uci, "files", {}).get("/FLASH/U64BBS/LOCAL/EDITOR.TXT")
    f = bytes(f) if f is not None else None
    ok &= check("S wrote the text edited with the PETSCII keys", f == b"hello\rWorld\x19b\r" + b"word " * 30 + b"\rxy\r", str(f))
    # the screen after the first edit: the text rows 2 and 3
    i = d.find(pet(b"World"))
    scr = pscreen(d[:i + 40])
    ok &= check("the screen shows the header and the text rows", scr[0].startswith(" Visual Editor  F4 Menu  F3 Preview") and scr[2] == "hello" and scr[3] == "World" + chr(92) + "b", str(scr[:5]))
    return ok


def editor2_scenario(prg, fs):
    """XED: .F .M .C .$ .J .> .K (ED2.OVL)"""
    print("scenario ED2: find, read, copy, search/replace, justify, margin, replace")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"XED 1 entry XED\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ")
    def send(text):
        return lambda r, mc: r.send(0, 1, text)
    def seen(txt, n=1):
        return lambda r: strip(r).count(txt) >= n
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"bob") + [
        (lambda r: prompts(r) >= 1, send(b"xed\r")),
        (seen(b"Line Editor"), send(b"the cat sat\ron the mat\rdog\r.f\r")),
        (seen(b"Find: "), send(b"THE\r")),
        (seen(b"2: on the mat"), send(b".f\rzzz\r")),
        (seen(b"Not found."), send(b".m2\r")),
        (seen(b"Read 2"), send(b".c1\r")),
        (seen(b"Insert before line"), send(b"3\r")),
        (seen(b"Copied."), send(b".$\r")),
        (seen(b"Search for: "), send(b"cat\r")),
        (seen(b"Replace with: "), send(b"bird\r")),
        (seen(b"2 replaced."), send(b".l\r")),
        (seen(b"3: the bird sat"), send(b".>\r")),
        (seen(b"Right margin"), send(b"20\r")),
        (seen(b"Margin 20"), send(b".j\r")),
        (seen(b"nindent: "), send(b"r")),
        (seen(b"R\r"), send(b".j2\r")),
        (seen(b"nindent: ", 2), send(b"e")),
        (seen(b"E\r"), send(b".j1\r")),
        (seen(b"nindent: ", 3), send(b"p")),
        (seen(b"P\r"), send(b".l\r")),
        (seen(b"4:                  dog"), send(b".o\r")),
        (seen(b"Line numbers on."), send(b".r\r")),
        (seen(b"4:                  dog", 2), send(b".k\r")),
        (seen(b"Replace"), send(b"last\r.l\r")),
        (seen(b"4: last"), send(b".a\r")),
        (seen(b"Are you sure? (y/N) "), send(b"n")),
        (seen(b"No\r"), send(b".a\r")),
        (seen(b"Are you sure? (y/N) ", 2), send(b"y")),
        (lambda r: prompts(r) >= 2, stop),
    ]
    script = [(a, b if b else (lambda r, mc: None)) for a, b in script]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs, steps=int(os.environ.get("STEPS", 500_000_000)))
    d = strip(relay)
    ok = check("finished", done and finished, d[-300:])
    ok &= check(".M 2 shows line 2 through MCI, without its number", re.search(rb"Read 2\r\n+on the mat\r\n", d) is not None, d[-900:])
    ok &= check("find, read, copy and search/replace", b"1: the cat sat\r\n2: on the mat" in d and b"Not found." in d and b"Read 2" in d and b"Copied." in d and b"2 replaced." in d and b"3: the bird sat" in d, d[-900:])
    ok &= check("margin and justify echo the choice", b"Margin 20" in d and d.count(b"R\r") >= 1 and b"E\r" in d and b"P\r" in d and bool(re.search(rb"2: on {2,}the {2,}mat", d)), d[-900:])
    ok &= check("K replaced the last line", b"4: last" in d, d[-500:])
    ok &= check(".A asks, N stays, Y leaves", d.count(b"Are you sure? (y/N) ") == 2 and b"Yes\r" in d, d[-400:])
    return ok


def page_scenario(prg, fs):
    """C (entry TALK): the reason is asked and typed, "Now paging the Sysop!", the node pages (pg_on, pg_any); while the sysop is away it is refused"""
    men = b"C 1 entry TALK\r\n"
    labels = sim.read_labels(prg)
    ok = True
    for away in (0, 1):
        print("scenario PAGE: sysop %s" % ("away" if away else "available"))
        vfs = dict(fs)
        vfs[P("MAIN.MEN", "MAIN")] = men
        prompts = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).count(b"Main: ") - IDN[1]
        got = {}

        def setaway(r, mc):
            mc.mem[labels["sysop_away"]] = away
            r.send(0, 1, b"c\r")

        def snap(r, mc):
            got["on"] = mc.mem[labels["pg_on"] + 1]
            got["any"] = mc.mem[labels["pg_any"]]
            got["reason"] = bytes(mc.mem[labels["omsg"] + 48:labels["omsg"] + 60])

        script = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1, b"bob") + [
            (lambda r: prompts(r) >= 1, setaway),
        ]
        if away:
            script += [
                (lambda r: b"Leave a message" in r.data_for(1), lambda r, mc: r.send(0, 1, b"call me\r")),
                (lambda r: b"Mail sent." in r.data_for(1), None),
                (lambda r: prompts(r) >= 2, stop),
            ]
            script = [(a, b if b else (lambda r, mc: None)) for a, b in script]
        else:
            script += [
                (lambda r: b"wanting to chat." in r.data_for(1), lambda r, mc: r.send(0, 1, b"need help\r")),
                (lambda r: prompts(r) >= 2, lambda r, mc: (snap(r, mc), r.send(0, 1, b"x\r"))),
                (lambda r: prompts(r) >= 3, stop),
            ]
        mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
        d = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
        ok &= check("finished", done and finished, d[-200:])
        if away:
            ok &= check("away: not available, no page, the reason is left as mail", b"not available for chat" in d and b"wanting to chat" not in d and b"Mail sent." in d, d[-300:])
            f = [v for k, v in getattr(uci, "files", {}).items() if "/USERS/001/MAIL/M" in k]
            ok &= check("the mail to account 1 holds the reason, subject Sysop page", len(f) == 1 and b"Subj: Sysop page" in bytes(f[0]) and b"call me" in bytes(f[0]), str(f))
        else:
            ok &= check("asks the reason, then Now paging the Sysop!", b"Enter a reason for wanting to chat." in d and b"Now paging the Sysop!" in d, d[-300:])
            ok &= check("node 1 pages: pg_on, pg_any, the reason is kept", got.get("on") == 1 and got.get("any") == 1 and got.get("reason", b"").startswith(b"need help\0"), str(got))
    return ok


def initmiss_scenario(prg, fs):
    """INIT.OVL unusable (wrong build): the board says so and stops, instead of running without screens"""
    print("scenario INIT: INIT.OVL cannot be loaded")
    vfs = dict(fs)
    vfs[b"SYSTEM/OVERLAYS/03-INIT.OVL"] = b"XX\x00\x00\x4c\x00\xe0\x60"
    mc, done, relay, uci, finished = run(prg, [], vfs=vfs, steps=30_000_000)
    txt = console_text(mc) + screen_ram(mc)
    ok = check("the board waits for a key instead of quitting (the boot ROM would start it again)", not done and "press a key" in txt.lower(), txt[-200:])
    ok &= check("with the module message", "03*.ovl is not for this build" in txt.lower(), txt[-300:])
    return ok


def ovlmiss_scenario(prg, fs):
    """USERS.OVL unusable (wrong build): UL and EA tell the caller and the prompt returns; no file is read in the command"""
    men = b"UL 1 entry UL\r\nEA 3 entry EA\r\n"
    prompts = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).count(b"Main: ") - IDN[1]
    print("scenario OVL: USERS.OVL cannot be loaded")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = men
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3), user_rec(b"Bob", b"secret"))
    vfs[b"SYSTEM/OVERLAYS/02-USERS.OVL"] = b"XX\x00\x00\x4c\x00\xe0\x60"      # not an overlay of this build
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
    counter is in the store, which the board writes to LOCAL/HELLO/HELLO.BIN (next to the program)"""
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-o", os.path.join(ROOT, "build", "HELLO.PF"),
                           os.path.join(ROOT, "examples", "hello.asm")], stdout=subprocess.DEVNULL)
    pf = open(os.path.join(ROOT, "build", "HELLO.PF"), "rb").read()
    men = b"HI 1 pfile HELLO\r\nUL 1 entry UL\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    print("scenario PFile: hello")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = men
    vfs[b"LOCAL/HELLO/HELLO.PF"] = pf
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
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
    store = getattr(uci, "files", {}).get("/FLASH/U64BBS/LOCAL/HELLO/HELLO.BIN")
    ok &= check("the store was written to disk (2048 bytes, record 0 = 1, count 2)", store is not None and len(store) == 2048 and store[0] == 1 and store[1] == 2, repr(store[:8]) if store else "no file")
    return ok

def folder_scenario(prg, fs):
    """a folder inside an area: the P-Files area lists GAMES as a folder (ITEM 0 folder GAMES Games); its list is AREAS/GAMES/_BBS/INDEX.LST; its PFile
    (HELLO) is loaded at start-up and its program is in the folder of the AREA (AREAS/PFILES/HELLO); the caller enters the folder with its number,
    starts the PFile with its number, Q goes up one level at a time"""
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-o", os.path.join(ROOT, "build", "HELLO.PF"),
                           os.path.join(ROOT, "examples", "hello.asm")], stdout=subprocess.DEVNULL)
    pf = open(os.path.join(ROOT, "build", "HELLO.PF"), "rb").read()
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario folders: an area with a folder, a PFile in it, Q up")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"PF 1 area PFILES\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"PFILES/_BBS/INDEX.MEN"] = b"TITLE 9 title P-Files\r\nQ, BACK 0 back\r\nL, S 0 entry BASE E\r\n# 0 select\r\n"
    vfs[a0 + b"PFILES/_BBS/INDEX.LST"] = b"ITEM 0 folder GAMES Card Games\r\nITEM 0 folder TOOLS Utilities\r\n"
    vfs[a0 + b"PFILES/GAMES/_BBS/INDEX.LST"] = b"TITLE 9 title Games\r\nITEM 0 pfile HELLO Hello World\r\n"
    vfs[a0 + b"PFILES/GAMES/HELLO/HELLO.PF"] = pf
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, s: strip(r).count(s)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"pf\r")),
        (lambda r: n(r, b"Card Games") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"Hello World") >= 1, lambda r, mc: r.send(0, 1, b"s\r")),
        (lambda r: n(r, b"Hello World") >= 2, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"Hello from a PFile") >= 1, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: n(r, b"Bye!") >= 1, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: n(r, b"Card Games") >= 2, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: n(r, b"Main: ") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-500:])
    ok &= check("the area lists the folder by its title", b"Card Games" in d, d[-500:])
    ok &= check("its number enters the folder: the folder's list and its PFile", b"Hello World" in d, d[-500:])
    ok &= check("the PFile of the folder runs (its program is in the area's folder)", b"Hello from a PFile" in d and b"Bye!" in d, d[-500:])
    ok &= check("Q: the PFile ends, Q leaves the folder (the area's list again), Q leaves the area (main prompt)", n(relay, b"Card Games") >= 2 and n(relay, b"Main: ") >= 2, d[-300:])
    return ok

def fileentry_scenario(prg, fs):
    """a file entry (ITEM ... file NAME) is shown when its number is typed: NAME.ANS from the FILES folder of the area, and of a folder inside it"""
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario file entries: shown from FILES of the area and of a folder")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"PF 1 area PFILES\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"PFILES/_BBS/INDEX.MEN"] = b"TITLE 9 title P-Files\r\nQ, BACK 0 back\r\nL, S 0 entry BASE E\r\n# 0 select\r\n"
    vfs[a0 + b"PFILES/_BBS/INDEX.LST"] = b"ITEM 0 folder ART Art Folder\r\nITEM 0 file TOP Top File\r\n"
    vfs[a0 + b"PFILES/TOP.ANS"] = b"TOP-ANSI-DATA\r\n"
    vfs[a0 + b"PFILES/ART/_BBS/INDEX.LST"] = b"TITLE 9 title Art\r\nITEM 0 file PIC1 Pic One\r\n"
    vfs[a0 + b"PFILES/ART/PIC1.ANS"] = b"PIC1-ANSI-DATA\r\n"
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, s: strip(r).count(s)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"pf\r")),
        (lambda r: n(r, b"Top File") >= 1, lambda r, mc: r.send(0, 1, b"2\r")),
        (lambda r: n(r, b"TOP-ANSI-DATA") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"Pic One") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"PIC1-ANSI-DATA") >= 1, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: n(r, b"Top File") >= 2, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: n(r, b"Main: ") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-500:])
    ok &= check("a file entry of the area is shown", b"TOP-ANSI-DATA" in d, d[-500:])
    ok &= check("a file entry of a folder is shown", b"PIC1-ANSI-DATA" in d, d[-500:])
    return ok

def folder_edit_scenario(prg, fs):
    """the area editor inside a folder works on the folder's list (AREAS/GAMES/_BBS/INDEX.LST): A adds an entry, K removes one, and the folder shows it at once"""
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-o", os.path.join(ROOT, "build", "HELLO.PF"),
                           os.path.join(ROOT, "examples", "hello.asm")], stdout=subprocess.DEVNULL)
    pf = open(os.path.join(ROOT, "build", "HELLO.PF"), "rb").read()
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario folder editor: K and A in a folder")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"PF 1 area PFILES\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"PFILES/_BBS/INDEX.MEN"] = (b"TITLE 9 title P-Files\r\nQ, BACK 0 back\r\nL, LST 0 list\r\n# 0 select\r\n"
                                      b"A, ADD 3 entry AREAED A\r\nK, KILL 3 entry AREAED K\r\nAD 3 entry AREAED D\r\n")
    vfs[a0 + b"PFILES/_BBS/INDEX.LST"] = b"ITEM 0 folder GAMES Card Games\r\n"
    vfs[a0 + b"PFILES/GAMES/_BBS/INDEX.LST"] = b"ITEM 0 pfile HELLO Hello World\r\n"
    vfs[a0 + b"PFILES/GAMES/HELLO/HELLO.PF"] = pf
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, s: strip(r).count(s)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"pf\r")),
        (lambda r: n(r, b"Card Games") >= 1, lambda r, mc: r.send(0, 1, b"ad newf 1 Fresh\r")),
        (lambda r: n(r, b"Added") >= 1, lambda r, mc: r.send(0, 1, b"l\r")),
        (lambda r: n(r, b"Fresh") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"Hello World") >= 1, lambda r, mc: r.send(0, 1, b"k 1\r")),
        (lambda r: n(r, b"Removed") >= 1, lambda r, mc: r.send(0, 1, b"l\r")),
        (lambda r: n(r, b"Card Games: ") >= 3, lambda r, mc: r.send(0, 1, b"a hello 2 Again\r")),
        (lambda r: n(r, b"Added") >= 2, lambda r, mc: r.send(0, 1, b"l\r")),
        (lambda r: n(r, b"Again") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    lst = getattr(uci, "files", {}).get("/FLASH/U64BBS/LOCAL/PFILES/GAMES/_BBS/INDEX.LST")
    ok = check("finished", done and finished, d[-500:])
    ok &= check("K removes the entry of the folder's list", b"Removed" in d, d[-500:])
    ok &= check("A adds one to the folder's list (not the area's)", b"Added" in d and b"Again" in d, d[-500:])
    al = getattr(uci, "files", {}).get("/FLASH/U64BBS/LOCAL/PFILES/_BBS/INDEX.LST")
    nl = getattr(uci, "files", {}).get("/FLASH/U64BBS/LOCAL/PFILES/NEWF/_BBS/INDEX.LST")
    ok &= check("AL adds a folder entry to the area's list", al is not None and b"folder NEWF Fresh" in al, repr((al, nl)))
    ok &= check("the folder's file has the new entry, the area's list is as it was", lst is not None and b"HELLO Again" in lst and b"HELLO World" not in lst, repr(lst))
    return ok

def folder_del_scenario(prg, fs):
    """K on a folder asks "Delete files too? (Y/N)": one key answers it (no Enter), Y deletes the folder's list; a second folder of the same name is refused"""
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario folder delete: K, one key answers")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"PF 1 area PFILES\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"PFILES/_BBS/INDEX.MEN"] = (b"TITLE 9 title P-Files\r\nQ, BACK 0 back\r\nL, LST 0 list\r\n# 0 select\r\n"
                                      b"AL 3 entry AREAED L\r\nAD 3 entry AREAED D\r\nK 3 entry AREAED K\r\n")
    vfs[a0 + b"PFILES/_BBS/INDEX.LST"] = b"ITEM 0 folder GAMES Card Games\r\n"
    vfs[a0 + b"PFILES/GAMES/_BBS/INDEX.LST"] = b"TITLE 9 title Games\r\n"
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, s: strip(r).count(s)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"pf\r")),
        (lambda r: n(r, b"Card Games") >= 1, lambda r, mc: r.send(0, 1, b"ad newa\r")),
        (lambda r: n(r, b"Added.") >= 1, lambda r, mc: r.send(0, 1, b"ad games\r")),
        (lambda r: n(r, b"Name in use.") >= 1, lambda r, mc: r.send(0, 1, b"ad\r")),
        (lambda r: n(r, b"Name of folder: ") >= 1, lambda r, mc: r.send(0, 1, b"games\r")),
        (lambda r: n(r, b"Name in use.") >= 2 and n(r, b"Name of folder: ") >= 2, lambda r, mc: r.send(0, 1, b"ab-c_d12345678x\r")),
        (lambda r: n(r, b"Title: ") >= 1, lambda r, mc: r.send(0, 1, b"\r")),
        (lambda r: n(r, b"Read level 0-3") >= 1, lambda r, mc: r.send(0, 1, b"\r")),
        (lambda r: n(r, b"Are you sure") >= 1, lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: n(r, b"Added.") >= 2, lambda r, mc: r.send(0, 1, b"k 2\r")),
        (lambda r: n(r, b"Delete folder?") >= 1, lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: n(r, b"Deleted.") >= 1, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    print(d[-1200:].decode("latin1"))
    files = getattr(uci, "files", {})
    ok = check("finished", done and finished, d[-500:])
    ok &= check("the second GAMES was refused", d.count(b"Name in use.") == 2 and d.count(b"Title: ") == 1, d[-400:])
    ok &= check("a name typed at the prompt: capitals, A-Z 0-9 only, 8 at most (ABCD1234)", b"Name: ABCD1234\r" in d.replace(b"\r\n", b"\r") or b"ABCD1234" in d, d[-900:])
    ok &= check("the list of NEWA was made and is deleted again", "/FLASH/U64BBS/LOCAL/PFILES/NEWA/_BBS/INDEX.LST" not in files, str(sorted(files)[:5]))
    return ok


def folder_nest_scenario(prg, fs):
    """a folder in a folder: AL inside a folder asks for the level and adds a folder (no area slot); the prompt shows the whole path; Q goes up one folder at a time"""
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario nested folders: AL in a folder, the path, Q up")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"PF 1 area PFILES\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"PFILES/_BBS/INDEX.MEN"] = (b"TITLE 9 title P-Files\r\nQ, BACK 0 back\r\nL, LST 0 list\r\n# 0 select\r\n"
                                      b"AL 3 entry AREAED L\r\nAD 3 entry AREAED D\r\n")
    vfs[a0 + b"PFILES/_BBS/INDEX.LST"] = b"ITEM 0 folder GAMES Card Games\r\n"
    vfs[a0 + b"PFILES/GAMES/_BBS/INDEX.LST"] = b"ITEM 0 folder SUB Sub Games\r\n"
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, s: strip(r).count(s)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"pf\r")),
        (lambda r: n(r, b"Card Games") >= 1, lambda r, mc: r.send(0, 1, b"al\r")),
        (lambda r: n(r, b"Name of folder: ") >= 1, lambda r, mc: r.send(0, 1, b"newa\r")),
        (lambda r: n(r, b"Title: ") >= 1, lambda r, mc: r.send(0, 1, b"\r")),
        (lambda r: n(r, b"Read level 0-3") >= 1, lambda r, mc: r.send(0, 1, b"\r")),
        (lambda r: n(r, b"Are you sure") >= 1, lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: n(r, b"Added.") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"Sub Games") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"Sub Games") >= 2, lambda r, mc: r.send(0, 1, b"al\r")),
        (lambda r: n(r, b"Name of folder: ") >= 2, lambda r, mc: r.send(0, 1, b"deep\r")),
        (lambda r: n(r, b"Title: ") >= 2, lambda r, mc: r.send(0, 1, b"\r")),
        (lambda r: n(r, b"Read level 0-3") >= 2, lambda r, mc: r.send(0, 1, b"\x7f2\r")),      # (the level is prefilled)
        (lambda r: n(r, b"Are you sure") >= 2, lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: n(r, b"Sub Games") >= 3, lambda r, mc: r.send(0, 1, b"l\r")),
        (lambda r: n(r, b"Deep (dir)") >= 1, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: n(r, b"Sub Games (dir)") >= 2, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: n(r, b"Card Games (dir)") >= 2, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: n(r, b"Main: ") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    print(d[-2500:].decode("latin1"))
    sl = getattr(uci, "files", {}).get("/FLASH/U64BBS/LOCAL/PFILES/SUB/_BBS/INDEX.LST")
    ok = check("finished", done and finished, d[-500:])
    ok &= check("AL in a folder adds a folder entry with the level asked (2) to that folder's list", sl is not None and b"ITEM  2  folder DEEP Deep" in sl, repr(sl))
    ok &= check("the prompt shows the path through both folders", b"Card Games/Sub Games" in d, d[-400:])
    return ok

def files_scenario(prg, fs):
    """api_files: folders only, then everything of a folder, and a path with a dot is refused; api_read_own is covered by SHOWOWN"""
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-I", os.path.join(ROOT, "sdk"), "-o", os.path.join(ROOT, "build", "LISTPF.PF"),
                           os.path.join(ROOT, "tests", "listpf.asm")], stdout=subprocess.DEVNULL)
    pf = open(os.path.join(ROOT, "build", "LISTPF.PF"), "rb").read()
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    print("scenario api_files: a folder listing for a PFile")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"LS 1 pfile LISTPF\r\nUL 1 entry UL\r\n"
    b0 = b"LOCAL/"
    vfs[b0 + b"LISTPF/LISTPF.PF"] = pf
    vfs[b0 + b"LISTPF/ANSI.LST"] = b"x"
    vfs[b0 + b"LISTPF/ONE.ANS"] = b"x"
    vfs[b0 + b"OTHER/OTHER.PF"] = b"x"
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"ls\r")),
        (lambda r: prompts(r) >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-400:])
    a, _, c = d.partition(b"|")
    ok &= check("folders only: LISTPF and OTHER", b"LISTPF/" in a and b"OTHER/" in a and b"PICS" not in a, d[-300:])
    ok &= check("a whole folder: its files", b"ANSI.LST/" in c and b"ONE.ANS/" in c, c[:200])
    ok &= check("a path with a dot is refused", b"REFUSED" in c, c[-100:])
    return ok

def parts_scenario(prg, fs):
    """api_part: PART.PF calls part 1 (PART1.PF, function 7, byte 3), which calls part 2; the results come back (42 and 77)
    and the caller's image is restored each time; part 3 does not exist (C=1)"""
    pfs = []
    for n in ("partpf", "partpf1", "partpf2"):
        out = os.path.join(ROOT, "build", n + ".pf")
        subprocess.check_call(["64tass", "-b", "-C", "-B", "-I", os.path.join(ROOT, "sdk"), "-o", out,
                               os.path.join(ROOT, "tests", n + ".asm")], stdout=subprocess.DEVNULL)
        pfs.append(open(out, "rb").read())
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    print("scenario api_part: parts of a PFile, nested")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"PT 1 pfile PART\r\nUL 1 entry UL\r\n"
    d0 = b"LOCAL/PART/"
    vfs[d0 + b"PART.PF"] = pfs[0]
    vfs[d0 + b"PART1.PF"] = pfs[1]
    vfs[d0 + b"PART2.PF"] = pfs[2]
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"pt\r")),
        (lambda r: b"no part 3: ok" in strip(r), lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: prompts(r) >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-400:])
    ok &= check("main, part 1 with its function and byte", b"main start" in d and b"part1 fn=7 y=3" in d, d[-400:])
    ok &= check("part 2 from inside part 1, and its result (77) comes back", b" part2 fn=9" in d and b"77 <- part2 returned" in d, d[-400:])
    ok &= check("part 1 result (42) comes back into main", b"42 <- part 1 returned, back in main" in d, d[-400:])
    ok &= check("no part 3: C=1, no crash", b"no part 3: ok" in d and b"BAD" not in d, d[-300:])
    return ok


def settled(cond, n=2000):
    """cond must hold for n looks in a row (every 64 instructions): a key sent the moment a prompt shows can arrive before the board
    is waiting for it (a PFile's prompt is printed first, then the board goes to its key state) and land in the line buffer instead"""
    st = {"k": 0}

    def f(r):
        st["k"] = st["k"] + 1 if cond(r) else 0
        return st["k"] >= n
    return f


def showown_scenario(prg, fs):
    """examples/showown.asm: reads ANSI.LST from the PFile's own folder (api_read_own), shows each picture once before any
    repeats (api_show), Y shows another, N leaves; a PETSCII caller is not shown anything"""
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-I", os.path.join(ROOT, "sdk"), "-o", os.path.join(ROOT, "build", "SHOWOWN.PF"),
                           os.path.join(ROOT, "tests", "showown.asm")], stdout=subprocess.DEVNULL)
    pf = open(os.path.join(ROOT, "build", "SHOWOWN.PF"), "rb").read()
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    print("scenario SHOWOWN: a random picture, no repeats")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"RI 1 pfile SHOWOWN\r\nUL 1 entry UL\r\n"
    d0 = b"LOCAL/SHOWOWN/"
    vfs[d0 + b"SHOWOWN.PF"] = pf
    names = [b"ALPHA", b"BRAVO2", b"CHARLIE"]
    vfs[d0 + b"ANSI.LST"] = b"\r\n".join(names) + b"\r\n"
    for n in names:
        vfs[d0 + b"IMAGES/" + n + b".ANS"] = b"<<" + n + b">>" + (b"\x1b[1;32m" + b"#" * 70 + b"\r\n") * int(os.environ.get("BIGROWS", 0))
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    asks = lambda r: strip(r).count(b"see another")
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"ri\r")),
        (settled(lambda r: asks(r) >= 1), lambda r, mc: r.send(0, 1, b"y")),
        (settled(lambda r: asks(r) >= 2), lambda r, mc: r.send(0, 1, b"\r")),
        (settled(lambda r: asks(r) >= 3), lambda r, mc: r.send(0, 1, b"x")),
        (settled(lambda r: asks(r) >= 3), lambda r, mc: r.send(0, 1, b"n")),
        (lambda r: prompts(r) >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    shown = re.findall(rb"<<(\w+)>>", d)
    ok = check("finished", done and finished, d[-400:])
    ok &= check("three pictures, each once, all of them", sorted(shown) == sorted(names), shown)
    ok &= check("the screen was cleared before each picture", relay.data_for(1).count(b"\x1b[2J\x1b[H") >= 3)
    ok &= check("N leaves: the main prompt again", prompts(relay) >= 2, d[-200:])
    return ok

WELCOME_ART = b'\x19f1\x19c7Welcome, \x11v1}!\x19n2\x19c6Check out some \x19ceArt\x19c6 (\x19cay\x19c6/\x19cbN\x19c6)? \x19cf\x19g0\x19n1\x11t70 #Y}\x11je 1}\r\n\x11ja 2}\x111}\x11#0 SHOWOWN}\x112}\x19n1'

def welcome_art_scenario(prg, fs):
    """a C-Net style WELCOME.ASC: "Welcome, name!" and "Check out some Art (y/N)?": Y runs SHOWOWN, then the screen ends at the main prompt"""
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-I", os.path.join(ROOT, "sdk"), "-o", os.path.join(ROOT, "build", "SHOWOWN.PF"),
                           os.path.join(ROOT, "tests", "showown.asm")], stdout=subprocess.DEVNULL)
    pf = open(os.path.join(ROOT, "build", "SHOWOWN.PF"), "rb").read()
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    print("scenario WELCOME.ASC: the ANSI art question")
    ok = True
    for ans in (b"y", b"n"):
        vfs = dict(fs)
        d0 = b"LOCAL/SHOWOWN/"
        vfs[d0 + b"SHOWOWN.PF"] = pf
        vfs[P("MAIN.MEN", "MAIN")] = b"RI 1 pfile SHOWOWN\r\nUL 1 entry UL\r\n"     # (a PFile is known to the board by a menu line)
        vfs[d0 + b"ANSI.LST"] = b"ONE\r\n"
        vfs[d0 + b"IMAGES/ONE.ANS"] = b"<<ONE>>"
        vfs[P("WELCOME.ASC", "LOGON")] = WELCOME_ART
        steps = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1) + [(lambda r: b"Art (y/N)?" in strip(r), lambda r, mc: r.send(0, 1, ans))]
        if ans == b"y":
            steps += [(lambda r: b"see another" in strip(r), lambda r, mc: r.send(0, 1, b"n"))]
        steps += [(lambda r: prompts(r) >= 1, stop)]
        mc, done, relay, uci, finished = run(prg, steps, vfs=vfs, steps=int(os.environ.get("KSTEPS", 300_000_000)))
        d = strip(relay)
        good = done and finished and (b"<<ONE>>" in d) == (ans == b"y") and d.count(b"Welcome, ") == 1 and d.find(b"Welcome, ") < d.find(b"Art (y/N)?")
        ok &= check("answer %s: %s" % (ans.decode(), "the picture, then the main prompt" if ans == b"y" else "no picture, the main prompt"), good, d[-300:])
    return ok

def star_scenario(prg, fs):
    """{*n f}: shows the file f (a path below the board's folder) and the screen goes on; a missing file shows nothing; the
    screen may have waited for a key before it"""
    print("scenario {*n f}: show a file")
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    ok = True
    for label, line, want_pic in (("a file in a folder", b"\x11*0 LOCAL/PIC/ONE.ANS}", True),
                                  ("a file in the board's folder", b"\x11*0 TOP.TXT}", True),
                                  ("a missing file", b"\x11*0 LOCAL/NOPE/X.ANS}", False),
                                  ("flags ORed in (64: as it is)", b"\x11*64 LOCAL/PIC/RAW.ANS}", True)):
        vfs = dict(fs)
        vfs[b"LOCAL/PIC/ONE.ANS"] = b"<<ONE>>\r\n"
        vfs[b"TOP.TXT"] = b"<<TOP>>\r\n"
        vfs[b"LOCAL/PIC/RAW.ANS"] = b"<<RAW>>\x11 \r\n"
        vfs[P("WELCOME.ASC", "LOGON")] = b"BEFORE\r\n\x19g0" + line + b"AFTER\r\n"
        steps = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1) + [(lambda r: b"BEFORE" in strip(r), lambda r, mc: r.send(0, 1, b"x")),
                        (lambda r: prompts(r) >= 1, stop)]
        mc, done, relay, uci, finished = run(prg, steps, vfs=vfs, steps=int(os.environ.get("KSTEPS", 300_000_000)))
        d = strip(relay)
        i = d.find(b"BEFORE")
        t = d[i:]
        pic = [m for m in (b"<<ONE>>", b"<<TOP>>", b"<<RAW>>") if m in t]
        good = done and finished and t.find(b"AFTER") > 0 and bool(pic) == want_pic and (not pic or t.find(pic[0]) < t.find(b"AFTER"))
        ok &= check("%s: %s" % (label, "shown, then the rest of the screen" if want_pic else "nothing shown, the screen goes on"), good, t[:200])
    return ok

def gvars_scenario(prg, fs):
    """a screen that waits for a key (G) keeps this caller's string variables v100-v126: they are one block for all nodes, so the node's copy is put
    aside in the REU when the screen waits and comes back when it goes on (another caller's screen may change the block meanwhile)"""
    print("scenario v100-v126 per node: the variables come back after a key wait")
    labels = sim.read_labels(prg)
    BG = labels["bi_gstr"] + 26 * 32                                    # v126
    vfs = dict(fs)
    k = P("MODULE.TXT", "MAIN")
    vfs[k] = vfs[k].replace(b"[UNKNOWN]\r\n", b"[UNKNOWN]\r\nBEFORE\r\n\x19g0\x11v126}END\r\n[OLDUNK]\r\n", 1).replace(b"[UNKNOWN]\n", b"[UNKNOWN]\nBEFORE\n\x19g0\x11v126}END\n[OLDUNK]\n", 1)
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    G = {}
    def mark(r, mc):
        G["mc"] = mc
        mc.mem[BG:BG + 8] = b"MARKER26"
        r.send(0, 1, b"zzz\r")
    def waiting(r):                                                       # suspended (B_SWAIT) for a while: the variables have been put aside
        if "mc" not in G or G["mc"].mem[labels["bstate"] + 1] != 43:
            return False
        G["n"] = G.get("n", 0) + 1
        return G["n"] > 200
    def other_caller(r, mc):
        mc.mem[BG:BG + 8] = b"ZZZZZZZZ"                                  # what another caller's screen would leave there
        r.send(0, 1, b"x")
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [
        (lambda r: strip(r).count(b"Main: ") >= 1, mark),
        (waiting, other_caller),
        (lambda r: b"END" in strip(r), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    i = d.find(b"BEFORE")
    ok = check("finished", done and finished, d[-200:])
    ok &= check("after the key the screen prints this node's v126, not what the other caller left", b"MARKER26END" in d[i:], d[i:i + 80])
    return ok


def bsmark_scenario(prg, fs):
    """a screen file that starts with \\+ reads \\ and { } as commands (doubled: themselves), also an .ANS override; others do not"""
    print("scenario \\+ marker")
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    ok = True
    for label, name, body, want in (("marker in WELCOME.ASC", "WELCOME.ASC", b"\\+ A\\\\B{{C\r\nEND\r\n", b"A\\B{C"),
                                    ("marker in WELCOME.ANS (raw)", "WELCOME.ANS", b"\\+ A\\\\B{{C\r\nEND\r\n", b"A\\B{C"),
                                    ("no marker: as it is", "WELCOME.ASC", b"A\\\\B{{C\r\nEND\r\n", b"A\\\\B{{C")):
        vfs = dict(fs)
        vfs[P(name, "LOGON")] = body
        steps = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1) + [(lambda r: b"END" in strip(r), stop)]
        mc, done, relay, uci, finished = run(prg, steps, vfs=vfs, steps=int(os.environ.get("KSTEPS", 300_000_000)))
        d = strip(relay)
        ok &= check(label, done and want in d, d[-120:])
    return ok

def petwelcome_scenario(prg, fs):
    """a PETSCII caller gets the whole WELCOME.ASC: the art question too, and Y runs SHOWOWN (PETS.LST, PETSCII/)"""
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-I", os.path.join(ROOT, "sdk"), "-o", os.path.join(ROOT, "build", "SHOWOWN.PF"),
                           os.path.join(ROOT, "tests", "showown.asm")], stdout=subprocess.DEVNULL)
    pf = open(os.path.join(ROOT, "build", "SHOWOWN.PF"), "rb").read()
    print("scenario WELCOME.ASC on a PETSCII caller")
    vfs = dict(fs)
    d0 = b"LOCAL/SHOWOWN/"
    vfs[d0 + b"SHOWOWN.PF"] = pf
    vfs[P("MAIN.MEN", "MAIN")] = b"RI 1 pfile SHOWOWN\r\nUL 1 entry UL\r\n"
    vfs[P("WELCOME.ASC", "LOGON")] = WELCOME_ART
    script = [
        (lambda r: r.count(3, 2) == 1, lambda r, mc: r.send(1, 2, b"\x00" + b"10.0.0.8")),
        (lambda r: b"PRESS BACKSPACE" in r.data_for(2), lambda r, mc: r.send(0, 2, b"\x14")),
        (lambda r: b"40 OR 80" in r.data_for(2), lambda r, mc: r.send(0, 2, b"4")),
    ] + login(2, b"bob", pet) + [(lambda r: pet(b"Main") in r.data_for(2) , stop)]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = relay.data_for(2)
    i = d.find(pet(b"Good to see"))
    print("   ", d[i:i + 400])
    return check("the art question is shown to a PETSCII caller", pet(b"Art") in d[i:], d[i:i+300])

def sketch_scenario(prg, fs):
    """SKETCH.PF (CNet-A-Sketch): arrows draw lines that merge into corners (the path is replayed), E redraws the frame, Q leaves"""
    pfsrc = os.environ.get("SKETCH_DIR", "/tmp/sk")
    if not os.path.exists(os.path.join(pfsrc, "SKETCH.PF")):
        print("scenario SKETCH: SKETCH.PF not built here, skipped")
        return True
    pf = open(os.path.join(pfsrc, "SKETCH.PF"), "rb").read()
    print("scenario SKETCH: draw, corners, erase, quit")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"SK 1 pfile SKETCH\r\nUL 1 entry UL\r\n"
    d0 = b"LOCAL/SKETCH/"
    vfs[d0 + b"SKETCH.PF"] = pf
    vfs[d0 + b"ART/FRAME.ANS"] = b"\x1b[2J\x1b[H<<FRAME>>"
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    frames = lambda r: r.data_for(1).count(b"<<FRAME>>")
    n = lambda r: len(r.data_for(1))
    mark = [0]
    def after(f):
        def g(r, mc):
            mark[0] = n(r)
            f(r, mc)
        return g
    new_out = lambda r: r.data_for(1)[mark[0]:]
    RIGHT, DOWN = b"\x1b[C", b"\x1b[B"
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"sk\r")),
        (lambda r: frames(r) >= 1, after(lambda r, mc: r.send(0, 1, RIGHT))),
        (lambda r: b"\x1b[10;40H" in new_out(r), after(lambda r, mc: r.send(0, 1, RIGHT))),
        (lambda r: b"\x1b[10;41H" in new_out(r), after(lambda r, mc: r.send(0, 1, DOWN))),
        (lambda r: b"\x1b[11;41H" in new_out(r), after(lambda r, mc: r.send(0, 1, b"e"))),
        (lambda r: frames(r) >= 2, after(lambda r, mc: r.send(0, 1, b"q"))),
        (lambda r: prompts(r) >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = relay.data_for(1)
    if os.environ.get("SKDEBUG"): print(d[d.find(b"<<FRAME"):])
    ok = check("finished", done and finished, strip(relay)[-300:])
    ok &= check("the first move draws the pen next to the start (line 10, column 39) and a line behind it", b"\x1b[10;39H" in d and b"\xc4" in d)
    ok &= check("the turn down makes a corner (a mask of W and S) at the cell above", b"\xbf" in d)
    ok &= check("the pen is a vertical line segment at the new cell", b"\xb3" in d)
    ok &= check("E showed the frame again", frames(relay) >= 2)
    ok &= check("Q left: the main prompt again", prompts(relay) >= 2, strip(relay)[-200:])
    return ok

def bases_scenario(prg, fs):
    """message bases, read side: BOARDS lists a folder, the folder lists a base (ITEM 0 base GEN General), the base shows its items newest first
    with the reply counts; R n reads item n, R n/k its k-th response, R goes on along the thread, N reads what is above the pointer (kept in the
    caller's folder); Q leaves the base"""
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    import mkbase
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario message bases: items, R, N, pointer")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"BD 1 area BOARDS\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"BOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "boards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[a0 + b"BOARDS/_BBS/INDEX.LST"] = b"ITEM 0 folder LOCALB Local boards\r\n"
    vfs[a0 + b"BOARDS/LOCALB/_BBS/INDEX.LST"] = b"ITEM 0 base GEN General talk\r\n"
    msgs = [(0, b"Boss", b"12/09 10:00", b"First post", b"Hello board one"),
            (0, b"Amy", b"12/09 11:00", b"Second post", b"Second body"),
            (1, b"Amy", b"12/09 12:00", b"Re: First post", b"Reply three"),
            (1, b"Bob", b"12/09 13:00", b"Re: First post", b"Reply four"),
            (0, b"Bob", b"12/09 14:00", b"Third post", b"Third body")]
    for rel, data in mkbase.build(msgs).items():
        vfs[b"LOCAL/BOARDS/GEN/" + rel] = data
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, s: strip(r).count(s)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"bd\r")),
        (lambda r: n(r, b"Local boards") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"General talk") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"Third post") >= 1, lambda r, mc: r.send(0, 1, b"r 1\r")),
        (lambda r: n(r, b"There has been 2 responses.") >= 1 and n(r, b"More responses. Respond, Pass, or ENTER to continue>") >= 1, lambda r, mc: r.send(0, 1, b"\r")),
        (lambda r: n(r, b"Reply three") >= 1 and n(r, b"continue>") >= 2, lambda r, mc: r.send(0, 1, b"l")),
        (lambda r: n(r, b"Reply four") >= 1 and n(r, b"End of item. Respond or Pass>") >= 1, lambda r, mc: r.send(0, 1, b"a")),
        (lambda r: n(r, b"Reply four") >= 2 and n(r, b"End of item. Respond or Pass>") >= 2, lambda r, mc: r.send(0, 1, b"?")),
        (lambda r: n(r, b"Again, Last, Pass, Quit, Respond") >= 1 and n(r, b"End of item. Respond or Pass>") >= 3, lambda r, mc: r.send(0, 1, b"p")),
        (lambda r: n(r, b"General talk: ") >= 2, lambda r, mc: r.send(0, 1, b"r 1/1\r")),
        (lambda r: n(r, b"Reply three") >= 2 and n(r, b"continue>") >= 3, lambda r, mc: r.send(0, 1, b"p")),
        (lambda r: n(r, b"General talk: ") >= 3, lambda r, mc: r.send(0, 1, b"n\r")),
        (lambda r: n(r, b"Third body") >= 1 and n(r, b"End of item. Respond or Pass>") >= 4, lambda r, mc: r.send(0, 1, b"\r")),
        (lambda r: n(r, b"General talk: ") >= 4, lambda r, mc: r.send(0, 1, b"r 9\r")),
        (lambda r: n(r, b"No such message.") >= 1, lambda r, mc: r.send(0, 1, b"r 1/5\r")),
        (lambda r: n(r, b"No such message.") >= 2, lambda r, mc: r.send(0, 1, b"n\r")),
        (lambda r: n(r, b"No new messages.") >= 1, lambda r, mc: r.send(0, 1, b"s\r")),
        (lambda r: n(r, b"Third post") >= 2, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: n(r, b"Local boards") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-600:])
    ok &= check("the base's list: threads oldest first (the newest at the bottom), replies counted", d.find(b"First post") < d.find(b"Second post") < d.find(b"Third post") and b"(+2)" in d, d[-900:])
    ok &= check("R 1 reads item one, R goes on to its responses 1/1 and 1/2 (the thread)", b"Item: 1\r\n" in d and b"Item: 1/1" in d and b"Item: 1/2" in d and b"Reply four" in d and b"More responses." in d, d[-900:])
    ok &= check("R 1/1 reads a response by its number, N reads item three (message five)", n(relay, b"Reply three") >= 2 and b"Item: 3" in d and b"Third body" in d, d[-900:])
    ok &= check("the list shows item numbers (1, 2, 3: messages 3 and 4 are responses and have none)", re.search(rb"\n1 +First post.*\n2 +Second post.*\n3 +Third post", d, re.S) is not None, d[-900:])
    ok &= check("R 9 and R 1/5 say there is no such message", n(relay, b"No such message.") >= 2, d[-300:])
    ok &= check("Q leaves the base", n(relay, b"Local boards") >= 2, d[-300:])
    return ok


def vote_scenario(prg, fs):
    """the voting booth is a message base in the area VOTING: V enters it, P asks the Voting Topic (not a Subject), the text comes from the line editor,
    then the choices are asked for (Enter ends them) and the topic is made after y; R reads it, V (the key while reading, or the command) votes,
    a vote can be changed, the results show the counts"""
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario voting: the voting base, the topic, the choices, a vote, a changed vote")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"V, VOTE 0 entry SHOWVOTE\r\nVOTING 0 entry SHOWVOTE\r\nVOTINGAREA 3 area VOTING\r\n"
    vfs[b"LOCAL/VOTING/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "voting", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[b"LOCAL/VOTING/_BBS/INDEX.LST"] = open(os.path.join(ROOT, "system", "voting", "_BBS", "INDEX.LST"), "rb").read()   # (the shipped list: the one base)
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, t: strip(r).count(t)
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, send(b"vote\r")),
        (lambda r: n(r, b"There are no voting topics.") >= 1, send(b"?\r")),
        (lambda r: n(r, b"global commands") >= 1, send(b"n")),
        (lambda r: n(r, b"Voting Booth: ") >= 2, send(b"p\r")),
        (lambda r: n(r, b"Voting Topic:") >= 1, send(b"Best colour?\r")),
        (lambda r: n(r, b"Line Editor") >= 1, send(b"Pick the one you like.\r.s\r")),
        (lambda r: n(r, b"Choice 1") >= 1, send(b"Red\r")),
        (lambda r: n(r, b"Choice 2") >= 1, send(b"Blue\r")),
        (lambda r: n(r, b"Choice 3") >= 1, send(b"\r")),
        (lambda r: n(r, b"Are you sure?") >= 1, send(b"y")),
        (lambda r: n(r, b"Voting Booth: ") >= 3, send(b"1\r")),
        (lambda r: n(r, b"Pick the one you like.") >= 1 and n(r, b"Your choice (1-2") >= 1, send(b"2")),
        (lambda r: n(r, b"Voting Booth: ") >= 4, send(b"r1\r")),
        (lambda r: n(r, b"Your Vote: Blue") >= 1, send(b"1")),
        (lambda r: n(r, b"Voting Booth: ") >= 5, send(b"v 9\r")),
        (lambda r: n(r, b"No such topic.") >= 1, send(b"v 1\r")),
        (lambda r: n(r, b"Your choice (1-2") >= 3, send(b"\r")),
        (lambda r: n(r, b"Voting Booth: ") >= 6, send(b"1\r")),
        (lambda r: n(r, b"Your choice (1-2") >= 4, send(b"e")),
        (lambda r: n(r, b"Edit (Topic") >= 1, send(b"o")),
        (lambda r: n(r, b"Options of the topic") >= 1 and n(r, b"Return when done") >= 1, send(b"a")),
        (lambda r: n(r, b"New option:") >= 1, send(b"Green\r")),
        (lambda r: n(r, b"3) Green") >= 1 and n(r, b"Return when done") >= 2, send(b"d")),
        (lambda r: n(r, b"Delete which option") >= 1, send(b"3")),
        (lambda r: n(r, b"Return when done") >= 3, send(b"c")),
        (lambda r: n(r, b"Change which option") >= 1, send(b"1")),
        (lambda r: n(r, b"New text:") >= 1, send(b"Crimson\r")),
        (lambda r: n(r, b"1) Crimson") >= 1 and n(r, b"Return when done") >= 4, send(b"\r")),
        (lambda r: n(r, b"Edit (Topic") >= 2, send(b"m")),
        (lambda r: n(r, b"Editing the text") >= 1, send(b".s\r")),
        (lambda r: n(r, b"Edit (Topic") >= 3, send(b"t")),
        (lambda r: n(r, b"New topic name: Best colour?") >= 1, send(b"\x08" * 12 + b"Best shade?\r")),
        (lambda r: n(r, b"Edit (Topic") >= 4, send(b"q")),
        (lambda r: n(r, b"Your choice (1-2") >= 5, send(b"c")),
        (lambda r: n(r, b"This topic is closed.") >= 1 and n(r, b"Delete, Open)") >= 1, send(b"o")),
        (lambda r: n(r, b"Your choice (1-2") >= 7, send(b"\r")),
        (lambda r: n(r, b"Voting Booth: ") >= 7, send(b"/\r")),
        (lambda r: n(r, b"Main: ") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-1500:])
    ok &= check("posting asks the Voting Topic (not a Subject) and the choices", b"Voting Topic:" in d and b"Subject:" not in d and b"Choice 2" in d and b"List topics." in d and b"Post new topic." in d and b"View topic." in d, d[-1500:])
    ok &= check("# shows Item, Topic, From, Date, the text and the choices; 2 votes Blue and the results show it", b"Item :" in d and b"Topic: Best colour?" in d and b"From : Boss" in d and b"Date :" in d and b"Possible Answers" in d and b"100.0 %" in d and b"2:Blue" in d, d[-1500:])
    ok &= check("the options are edited: one added and deleted again, the text of one changed, the votes stay", b"3) Green" in d and b"1:Crimson" in d and b"100.0 %" in d.split(b"1) Crimson")[-1] and b"Topic: Best shade?" in d, d[-1500:])
    ok &= check("the vote is changed: Your Vote: Blue, then 1 (Red); ENTER shows the results; no Press any key", d.count(b"Possible Answers") >= 5 and b"Press any key" not in d and d.rstrip().endswith(b"Main:"), d[-1500:])
    return ok


def vote2_scenario(prg, fs):
    """the notice after the logon: a caller who has not voted on the newest topic is offered it once (y goes to the base), and a caller who has
    voted is not asked; the vote of the first caller is in the file of the topic and the second one is counted with it"""
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    import mkbase
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario voting 2: the notice after the logon")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"V, VOTE 0 entry SHOWVOTE\r\nVOTING 0 entry SHOWVOTE\r\nVOTINGAREA 3 area VOTING\r\n"
    vfs[b"LOCAL/VOTING/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "voting", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[b"LOCAL/VOTING/_BBS/INDEX.LST"] = open(os.path.join(ROOT, "system", "voting", "_BBS", "INDEX.LST"), "rb").read()
    for rel, data in mkbase.build([(0, b"Boss", b"12/09 10:00", b"Best colour?", b"Pick the one you like.")]).items():
        vfs[b"LOCAL/VOTING/VOTING/" + rel] = data
    slot = bytearray(256)
    slot[0:4] = bytes([1, 1, 2, 0])
    slot[4:4 + 12] = b"Best colour?"
    slot[52:55] = b"Red"
    slot[76:80] = b"Blue"
    vfs[b"LOCAL/VOTING/VOTING/_BBS/V0001.VOT"] = bytes(slot) + bytes(256)
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3), user_rec(b"Amy", b"secret", 1, 1))
    n = lambda r, t: strip(r).count(t)
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    lg = lambda nm: [(lambda r: b"Handle" in r.data_for(1), lambda r, mc: r.send(0, 1, nm + b"\r")),
                     (lambda r: b"Password" in r.data_for(1), lambda r, mc: r.send(0, 1, b"secret\r"))]   # (CR alone: a LF left over would answer the question after the logon)
    connect = lambda k: [(lambda r: r.count(3, 1) == k, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
                         (lambda r: r.data_for(1).count(b"\x1b[6n") >= k, lambda r, mc: r.send(0, 1, ANSI_REPLY + b"\x1b[?1;2c"))]
    script = connect(1) + lg(b"Amy") + [
        (lambda r: n(r, b"There is a new topic to vote on:") >= 1 and n(r, b"Go and vote?") >= 1, send(b"y")),
        (lambda r: n(r, b"Voting Booth: ") >= 1, send(b"1\r")),
        (lambda r: n(r, b"Your choice (1-2") >= 1, send(b"1")),
        (lambda r: n(r, b"Voting Booth: ") >= 2, send(b"q\r")),
        (lambda r: n(r, b"Main: ") >= 1, send(b"o!\r")),
        (lambda r: r.count(2, 1) == 1 and r.count(3, 1) == 2, lambda r, mc: None),
    ] + connect(2) + [(lambda r: True, lambda r, mc: IDN.__setitem__(1, 0))] + lg(b"Amy") + [
        (lambda r: n(r, b"Main: ") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-1200:])
    ok &= check("the notice is made once (the first call), not again after the vote", d.count(b"There is a new topic to vote on:") == 1 and d.count(b"Best colour?") >= 2, d[-1200:])
    f = bytes(uci.files.get("/FLASH/U64BBS/LOCAL/VOTING/VOTING/_BBS/V0001.VOT", b""))
    ok &= check("the file of the topic: one vote for Red (the count), the account's byte in the second page", len(f) >= 512 and f[244] == 1 and f[245] == 0 and f[256 + 2] == 1, f[240:250].hex())
    return ok


def news_scenario(prg, fs):
    """the news is the message base NEWS of the area NEWS: after the logon a caller with an account who has not read it all is told how many items are unread
    (NEWS.OVL op 1) and y goes in (the art ENTRY.ANS is shown); N at the main menu goes in too; ? lists L, N, # (and P only for the sysop); the empty base says so"""
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    import mkbase
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario news: the notice after the logon, N, ?, the art")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = open(os.path.join(ROOT, "system", "main", "MAIN.MEN"), "rb").read()
    for r in (b"INDEX.MEN", b"INDEX.LST"):
        vfs[b"LOCAL/NEWS/_BBS/" + r] = open(os.path.join(ROOT, "system", "news", "_BBS", r.decode()), "rb").read()
    vfs[b"LOCAL/NEWS/_BBS/ENTRY.ANS"] = b"\x1b[1;36mwhat is going on\x1b[0m\r\n"
    for rel, data in mkbase.build([(0, b"Boss", b"12/09 10:00", b"Open Monday", b"We are open."),
                                   (0, b"Boss", b"12/09 11:00", b"Closed Friday", b"We are closed.")]).items():
        vfs[b"LOCAL/NEWS/NEWS/" + rel] = data
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3), user_rec(b"Amy", b"secret", 1, 1))
    n = lambda r, t: strip(r).count(t)
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    lg = lambda nm: [(lambda r: b"Handle" in r.data_for(1), lambda r, mc: r.send(0, 1, nm + b"\r")),
                     (lambda r: b"Password" in r.data_for(1), lambda r, mc: r.send(0, 1, b"secret\r"))]
    connect = lambda k: [(lambda r: r.count(3, 1) == k, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
                         (lambda r: r.data_for(1).count(b"\x1b[6n") >= k, lambda r, mc: r.send(0, 1, ANSI_REPLY))]
    script = connect(1) + lg(b"Amy") + [
        (lambda r: n(r, b"News: 2 unread. Read now? (y/N)") >= 1, send(b"y")),
        (lambda r: n(r, b"News: ") >= 1 and n(r, b"Closed Friday") >= 1, send(b"?\r")),
        (lambda r: n(r, b"global commands") >= 1, send(b"n")),
        (lambda r: n(r, b"News: ") >= 2 or n(r, b"News]: ") >= 1 or n(r, b"News: ") >= 1 and n(r, b"Read item.") >= 1, send(b"q\r")),
        (lambda r: n(r, b"Main: ") >= 1, send(b"news\r")),
        (lambda r: n(r, b"Open Monday") >= 2, send(b"/\r")),
        (lambda r: n(r, b"Main: ") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-1200:])
    ok &= check("the notice counts the unread items, y goes in, the art is shown", b"News: 2 unread. Read now? (y/N)" in d and b"what is going on" in d, d[-1500:])
    ok &= check("? lists List, New, Read item; Post is for the sysop only", b"List news." in d and b"Read item." in d and b"Post news." not in d, d[-1500:])
    ok &= check("the news has no responses: no Respond or Pass prompt after an item", b"Respond" not in d and b"End of item" not in d, d[-800:])
    ok &= check("N at the main menu goes in again", d.count(b"Open Monday") >= 2, d[-800:])
    return ok


def base_post_scenario(prg, fs):
    """message bases, C-Net style movement and the write side: L lists the boards of the list the base is in, > and < go to the next and previous
    base of it, S scans; P asks the subject and takes the text from the line editor (.S), RES responds to the message read last; the files
    (message, index record, thread links, BASE.INF) are written and a read goes through them; : goes to the root list"""
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    import mkbase
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario message bases: L, >, <, P, RES, S, :")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"BD 1 area BOARDS\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"BOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "boards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[a0 + b"BOARDS/_BBS/INDEX.LST"] = b"ITEM 0 folder LOCALB Local boards\r\n"
    vfs[a0 + b"BOARDS/LOCALB/_BBS/INDEX.LST"] = b"ITEM 0 base GEN General talk\r\nITEM 0 base SEC Second base\r\n"
    msgs = [(0, b"Boss", b"12/09 10:00", b"First post", b"Hello board one"),
            (0, b"Amy", b"12/09 11:00", b"Second post", b"Second body"),
            (1, b"Amy", b"12/09 12:00", b"Re: First post", b"Reply three"),
            (1, b"Bob", b"12/09 13:00", b"Re: First post", b"Reply four"),
            (0, b"Bob", b"12/09 14:00", b"Third post", b"Third body")]
    for rel, data in mkbase.build(msgs).items():
        vfs[b"LOCAL/BOARDS/GEN/" + rel] = data
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, t: strip(r).count(t)
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, send(b"bd\r")),
        (lambda r: n(r, b"Local boards") >= 1, send(b"1\r")),
        (lambda r: n(r, b"General talk") >= 1, send(b"1\r")),
        (lambda r: n(r, b"Third post") >= 1, send(b"l\r")),
        (lambda r: n(r, b"Second base") >= 1, send(b">\r")),
        (lambda r: n(r, b"There are no messages.") >= 1, send(b">\r")),
        (lambda r: n(r, b"No such board.") >= 1, send(b"<\r")),
        (lambda r: n(r, b"Third post") >= 2, send(b"p\r")),
        (lambda r: n(r, b"Subject:") >= 1, send(b"New topic\r")),
        (lambda r: n(r, b"To (optional):") >= 1, send(b"\r")),
        (lambda r: n(r, b"Line Editor") >= 1, send(b"hello world\r.s\r")),
        (lambda r: n(r, b"Posted as item 4.") >= 1, send(b"r 4\r")),
        (lambda r: n(r, b"hello world") >= 1 and n(r, b"End of item. Respond or Pass>") >= 1, send(b"r")),
        (lambda r: n(r, b"To (optional):") >= 2, send(b"\r")),
        (lambda r: n(r, b"Line Editor") >= 2, send(b"the answer\r.s\r")),
        (lambda r: n(r, b"Response posted.") >= 1, send(b"r 4/1\r")),
        (lambda r: n(r, b"the answer") >= 1 and n(r, b"End of item. Respond or Pass>") >= 2, send(b"p")),
        (lambda r: n(r, b"the answer") >= 1 and strip(r).rstrip().endswith(b"General talk:"), send(b"s\r")),
        (lambda r: n(r, b"(+1)") >= 1, send(b"k 4/1\r")),                  # (K kills for good: the file goes, there is no undelete)
        (lambda r: n(r, b"Message deleted.") >= 1, send(b"k 99\r")),
        (lambda r: n(r, b"No such message.") >= 1, send(b"root\r")),
        (lambda r: n(r, b"Local boards") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-700:])
    ok &= check("L lists the boards of the folder", d.find(b"General talk", d.find(b"Third post")) > 0 and b"Second base" in d, d[-900:])
    ok &= check("> goes to the next base (empty), a second > says there is none, < comes back", b"There are no messages." in d and b"No such board." in d, d[-900:])
    files = getattr(uci, "files", {})
    g = lambda k: bytes(files.get("/FLASH/U64BBS/LOCAL/BOARDS/GEN/" + k, b""))
    m6 = g("00/M00006.TXT")
    ok &= check("the post is a file: header, subject, text", m6.startswith(b"From: Boss\rDate: ") and b"\rSubj: New topic\r\rhello world\r" in m6, str(m6))
    idx = g("_BBS/00/IDX")
    ok &= check("the index has seven records, the new root is linked to the old one, the response to its thread", len(idx) == 7 * 64 and idx[5 * 64 + 10:5 * 64 + 12] == b"\x05\x00" and idx[5 * 64 + 7:5 * 64 + 9] == b"\x07\x00", idx[320:448].hex())
    ok &= check("K killed the response (flag 2 on, the root's count back to 0, its file is gone)", idx[6 * 64] & 2 == 2 and idx[5 * 64 + 16:5 * 64 + 18] == b"\x00\x00" and not g("00/M00007.TXT"), idx[320:448].hex())
    ok &= check("the new root is item 4 (record and ITEMS)", idx[5 * 64 + 3] == 4 and g("_BBS/ITEMS")[6:8] == b"\x06\x00", idx[320:328].hex() + " " + g("_BBS/ITEMS").hex())
    ok &= check("BASE.INF: the next number 8 and the newest root 6", g("_BBS/BASE.INF").startswith(b"00008 00006"), str(g("_BBS/BASE.INF")))
    ok &= check("S scans the new post, ROOT goes to the list of the area", b"(+1)" in d and n(relay, b"Local boards") >= 2, d[-400:])
    return ok


def base_rebuild_scenario(prg, fs):
    """RB (sysop) makes the index and BASE.INF again from the message files: the index of the base is zeroed and BASE.INF is gone; after RB the files
    equal what they were, and the reader works again"""
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    import mkbase
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario message bases: RB")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"BD 1 area BOARDS\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"BOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "boards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[a0 + b"BOARDS/_BBS/INDEX.LST"] = b"ITEM 0 folder LOCALB Local boards\r\n"
    vfs[a0 + b"BOARDS/LOCALB/_BBS/INDEX.LST"] = b"ITEM 0 base GEN General talk\r\n"
    msgs = [(0, b"Boss", b"12/09 10:00", b"First post", b"Hello board one"),
            (0, b"Amy", b"12/09 11:00", b"Second post", b"Second body"),
            (1, b"Amy", b"12/09 12:00", b"Re: First post", b"Reply three"),
            (1, b"Bob", b"12/09 13:00", b"Re: First post", b"Reply four"),
            (0, b"Bob", b"12/09 14:00", b"Third post", b"Third body")]
    built = mkbase.build(msgs)
    for rel, data in built.items():
        if rel == b"_BBS/BASE.INF":
            continue
        vfs[b"LOCAL/BOARDS/GEN/" + rel] = bytes(len(data)) if rel.endswith(b"IDX") or rel == b"_BBS/ITEMS" else data
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, t: strip(r).count(t)
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, send(b"bd\r")),
        (lambda r: n(r, b"Local boards") >= 1, send(b"1\r")),
        (lambda r: n(r, b"General talk") >= 1, send(b"1\r")),
        (lambda r: n(r, b"There are no messages") >= 1 or n(r, b"General talk: ") >= 1, send(b"rb\r")),
        (lambda r: n(r, b"Index rebuilt, messages: 5") >= 1, send(b"s\r")),
        (lambda r: n(r, b"Third post") >= 1, send(b"r 1/1\r")),
        (lambda r: n(r, b"Reply three") >= 1, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-700:])
    files = getattr(uci, "files", {})
    g = lambda k: bytes(files.get("/FLASH/U64BBS/LOCAL/BOARDS/GEN/" + k, b""))
    mask = lambda b: b"".join(b[k:k + 34] + b"\0\0" + b[k + 36:k + 64] for k in range(0, len(b), 64))   # (the rebuild finds the poster's account number: bytes 34-35)
    ok &= check("the index is what it was (the poster accounts aside)", mask(g("_BBS/00/IDX")) == mask(built[b"_BBS/00/IDX"]), g("_BBS/00/IDX").hex() + "\n" + built[b"_BBS/00/IDX"].hex())
    ok &= check("ITEMS is back: items 1, 2, 3 are the messages 1, 2, 5", g("_BBS/ITEMS") == bytes([1, 0, 2, 0, 5, 0]), g("_BBS/ITEMS").hex())
    ok &= check("BASE.INF is back: next number 6, newest root 5", g("_BBS/BASE.INF")[:11] == b"00006 00005", str(g("_BBS/BASE.INF")))
    ok &= check("S and R read through the new index", b"Third post" in d and b"Reply three" in d, d[-500:])
    return ok


def base_edit_scenario(prg, fs):
    """E n (sysop) puts the text of message n through the line editor: the file keeps its header lines and gets the new text"""
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    import mkbase
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario message bases: E")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"BD 1 area BOARDS\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"BOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "boards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[a0 + b"BOARDS/_BBS/INDEX.LST"] = b"ITEM 0 folder LOCALB Local boards\r\n"
    vfs[a0 + b"BOARDS/LOCALB/_BBS/INDEX.LST"] = b"ITEM 0 base GEN General talk\r\n"
    msgs = [(0, b"Boss", b"12/09 10:00", b"First post", b"Hello board one"),
            (0, b"Amy", b"12/09 11:00", b"Second post", b"Second body")]
    for rel, data in mkbase.build(msgs).items():
        vfs[b"LOCAL/BOARDS/GEN/" + rel] = data
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, t: strip(r).count(t)
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, send(b"bd\r")),
        (lambda r: n(r, b"Local boards") >= 1, send(b"1\r")),
        (lambda r: n(r, b"General talk") >= 1, send(b"1\r")),
        (lambda r: n(r, b"First post") >= 1, send(b"?\r")),
        (lambda r: n(r, b"Show the global commands") >= 1, send(b"n")),
        (lambda r: n(r, b"Post a new message") >= 1 and strip(r).rstrip().endswith(b"General talk:"), send(b"e 2\r")),
        (lambda r: n(r, b"Editing the text") >= 1, send(b"Added by edit\r")),
        (lambda r: n(r, b"Added by edit") >= 1, send(b".s\r")),
        (lambda r: n(r, b"Message edited") >= 1 and strip(r).rstrip().endswith(b"General talk:"), send(b"r 2\r")),
        (lambda r: n(r, b"Second body") >= 1 and n(r, b"Added by edit") >= 2 and n(r, b"End of item. Respond or Pass>") >= 1, send(b"p")),
        (lambda r: strip(r).rstrip().endswith(b"General talk:"), send(b"e 9\r")),
        (lambda r: n(r, b"No such message") >= 1, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-700:])
    files = getattr(uci, "files", {})
    f = bytes(files.get("/FLASH/U64BBS/LOCAL/BOARDS/GEN/00/M00002.TXT", b""))
    ok &= check("the file has its header and the old and new text", f.startswith(b"From: Amy") and b"Subj: Second post" in f and b"Second body" in f
                and b"Added by edit" in f, str(f))
    ok &= check("one blank line between the header and the text", f.count(b"\r\r") == 1, str(f))
    ok &= check("? in a base lists the base's commands (P is Post, not P-Files)", b"Edit a message" in d and b"P-Files" not in d, d[-900:])
    return ok


def base_move_scenario(prg, fs):
    """M n BASE (sysop) copies message n to another base as a new root (no Reply-To line) and deletes it in this one"""
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    import mkbase
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario message bases: M")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"BD 1 area BOARDS\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"BOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "boards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[a0 + b"BOARDS/_BBS/INDEX.LST"] = b"ITEM 0 folder LOCALB Local boards\r\n"
    vfs[a0 + b"BOARDS/LOCALB/_BBS/INDEX.LST"] = b"ITEM 0 base GEN General talk\r\nITEM 0 base OTH Other talk\r\n"
    msgs = [(0, b"Boss", b"12/09 10:00", b"First post", b"Hello board one"),
            (1, b"Amy", b"12/09 11:00", b"Re: First post", b"Reply two")]
    for rel, data in mkbase.build(msgs).items():
        vfs[b"LOCAL/BOARDS/GEN/" + rel] = data
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, t: strip(r).count(t)
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, send(b"bd\r")),
        (lambda r: n(r, b"Local boards") >= 1, send(b"1\r")),
        (lambda r: n(r, b"General talk") >= 1, send(b"1\r")),
        (lambda r: n(r, b"First post") >= 1, send(b"m 1/1 gen\r")),
        (lambda r: n(r, b"could not be moved") + n(r, b"Usage: M") >= 1, send(b"m 1/1 oth\r")),
        (lambda r: n(r, b"Message deleted") >= 1, send(b"m 1/1 oth\r")),
        (lambda r: n(r, b"No such message") >= 1, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-700:])
    files = getattr(uci, "files", {})
    g = lambda k: bytes(files.get("/FLASH/U64BBS/LOCAL/" + k, b""))
    f = g("BOARDS/OTH/00/M00001.TXT")
    ok &= check("the message is in the other base with its header and text", f.startswith(b"From: Amy") and b"Reply two" in f, str(f))
    ok &= check("its Reply-To line is gone", b"Reply-To" not in f, str(f))
    ok &= check("the record there is a root of its own", g("BOARDS/OTH/_BBS/00/IDX")[:3] == bytes([5, 1, 0]), g("BOARDS/OTH/_BBS/00/IDX")[:8].hex())
    ok &= check("the moved message is item 1 there (record and ITEMS)", g("BOARDS/OTH/_BBS/00/IDX")[3] == 1 and g("BOARDS/OTH/_BBS/00/IDX")[6] == 0 and g("BOARDS/OTH/_BBS/ITEMS") == bytes([1, 0]), g("BOARDS/OTH/_BBS/00/IDX")[:8].hex() + " " + g("BOARDS/OTH/_BBS/ITEMS").hex())
    ok &= check("BASE.INF of the other base: next 2, newest root 1", g("BOARDS/OTH/_BBS/BASE.INF")[:11] == b"00002 00001", str(g("BOARDS/OTH/_BBS/BASE.INF")))
    ok &= check("deleted in the first base (flag 2)", g("BOARDS/GEN/_BBS/00/IDX")[64] & 2 == 2, g("BOARDS/GEN/_BBS/00/IDX")[64:72].hex())
    return ok


def area_mkdir_scenario(prg, fs):
    """AL on a board that has no DATA folder of its own: the folders on the way are made (it said "Write failed" when only MODULES was there)"""
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario area editor: AL makes the folders on the way")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"BD 1 area BOARDS\r\nUL 1 entry UL\r\n"
    vfs[b"LOCAL/KEEP.TXT"] = b"x"
    vfs[b"SYSTEM/BOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "boards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, t: strip(r).count(t)
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, send(b"bd\r")),
        (lambda r: n(r, b"no entries") >= 1, send(b"al\r")),
        (lambda r: n(r, b"Name of folder: ") >= 1, send(b"zork\r")),
        (lambda r: n(r, b"Title") >= 1, send(b"Zork\r")),
        (lambda r: n(r, b"Read level 0-3") >= 1, send(b"\r")),
        (lambda r: n(r, b"Are you sure") >= 1, send(b"y")),
        (lambda r: n(r, b"Added.") + n(r, b"Failed.") >= 1, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-500:])
    ok &= check("Added, not Failed", b"Added." in d and b"Failed." not in d, d[-300:])
    files = getattr(uci, "files", {})
    ok &= check("BOARDS.LST is in LOCAL/BOARDS", any(k.endswith("/BOARDS/_BBS/INDEX.LST") for k in files), str(list(files)[-8:]))
    return ok


def folder_move_scenario(prg, fs):
    """< and > in a folder of G-Files go to the previous / next folder of its list (the last one stays), Q goes up"""
    strip = lambda r: re.sub(rb"\x1b[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario folders: < and > move between the folders of a list")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = open(os.path.join(ROOT, "system", "main", "MAIN.MEN"), "rb").read()
    vfs[b"SYSTEM/GFILES/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "gfiles", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[b"LOCAL/GFILES/_BBS/INDEX.LST"] = b"ITEM  0  folder ONE One\r\nITEM  0  folder TWO Two\r\nITEM  0  folder THREE Three\r\n"
    for nme in (b"ONE", b"TWO", b"THREE"):
        vfs[b"LOCAL/" + nme + b"/" + nme + b".LST"] = b"TITLE  9  title " + nme + b"\r\n"
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, t: strip(r).count(t)
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, send(b"g\r")),
        (lambda r: n(r, b"G-Files: ") >= 1, send(b"1\r")),
        (lambda r: n(r, b"G-Files/One: ") >= 1, send(b">\r")),
        (lambda r: n(r, b"G-Files/Two: ") >= 1, send(b">\r")),
        (lambda r: n(r, b"G-Files/Three: ") >= 1, send(b">\r")),
        (lambda r: n(r, b"G-Files/Three: ") >= 2, send(b"<\r")),
        (lambda r: n(r, b"G-Files/Two: ") >= 2, send(b"q\r")),
        (lambda r: n(r, b"G-Files: ") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-500:])
    ok &= check("One > Two > Three, > at the end stays, < goes back, Q goes up", d.count(b"G-Files/Three: ") == 2 and d.count(b"G-Files/Two: ") == 2 and d.rstrip().endswith(b"G-Files:"), d[-400:])
    return ok


def base_add_scenario(prg, fs):
    """the Boards tree has the same list commands as G-Files and P-Files: AL makes a folder, A makes a message base in it (kind base, no area slot),
    the new base opens empty, an AT changes its title, K takes it out; inside a base the list commands say so"""
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario base add: AL, A (a base), AT, K in the Boards tree")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"BD 1 area BOARDS\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"BOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "boards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[a0 + b"BOARDS/_BBS/INDEX.LST"] = b"ITEM 0 folder LOCALB Local boards\r\n"
    vfs[a0 + b"BOARDS/LOCALB/_BBS/INDEX.LST"] = b""
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, s: strip(r).count(s)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"bd\r")),
        (lambda r: n(r, b"Local boards") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"Local boards: ") >= 1 or n(r, b"Local boards/") >= 0 and n(r, b"no entries") >= 1, lambda r, mc: r.send(0, 1, b"a gen 1 Talk\r")),
        (lambda r: n(r, b"Added") >= 1, lambda r, mc: r.send(0, 1, b"l\r")),
        (lambda r: n(r, b"Talk") >= 2, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"no messages") >= 1, lambda r, mc: r.send(0, 1, b"kl 1\r")),
        (lambda r: n(r, b"Not in a base") >= 1, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: n(r, b"Local boards") >= 3, lambda r, mc: r.send(0, 1, b"kl 1\r")),
        (lambda r: n(r, b"Delete base? (y/N)") >= 1, lambda r, mc: r.send(0, 1, b"y")),     # (a base is asked with its own question)
        (lambda r: n(r, b"Removed") + n(r, b"Some files stay") >= 1, stop),     # (the simulated disk has no folder for the new base: its tree walk ends "Some files stay.", the entry is out of the list all the same)
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    print(d[-1800:].decode("latin1"))
    lst = getattr(uci, "files", {}).get("/FLASH/U64BBS/LOCAL/BOARDS/LOCALB/_BBS/INDEX.LST")
    ok = check("finished", done and finished, d[-500:])
    ok &= check("A in the folder added a base entry", b"Added" in d, d[-500:])
    ok &= check("the new base opens (empty)", b"no messages" in d, d[-500:])
    ok &= check("a list command inside a base is refused", b"Not in a base" in d, d[-500:])
    ok &= check("K took the entry out of the folder's list", (b"Removed" in d or b"Some files stay" in d) and (lst is None or b"base GEN" not in lst), repr(lst))
    return ok

def mainmenu_scenario(prg, fs):
    """? at the main menu: the main commands, then "global commands?"; Y shows the global ones and the ways to talk to other callers together (no clear between, no second question); N returns; O still asks "Are you sure?" """
    men = b"?, H, HELP 0 entry MENU\r\nUL 1 entry UL\r\nEA 3 entry EA\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    asks = lambda r: strip(r).count(b"global commands? (Y/n)")
    print("scenario ?: the main menu question")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = men
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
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
    first = d.split(b"global commands? (Y/n)")
    ok = check("finished", done and finished, d[-300:])
    ok &= check("the main commands (UL, EA) come before the question", b"User list" in first[0] and b"Edit acct" in first[0], d[-400:])
    ok &= check("Y: the global commands and the talking ones follow, then the prompt, no second question", len(first) > 2 and b"Yes" in first[1] and b"Global Commands" in first[1] and b"Edit info" in first[1] and b"Talking to other callers" in first[1] and b"Who is on" in first[1] and b"Main: " in first[1] and b"other callers? (Y/n)" not in d, d[-700:])
    raw = relay.data_for(1)
    seg = raw[raw.find(b"Local time, editor."):raw.find(b"Talking to other callers")]
    ok &= check("no screen clear between the global and the talking commands, a line break instead", b"\x1b[2J" not in seg and b"\r\n" in seg, str(seg[-80:]))
    ok &= check("N: back at the prompt without the global list", len(first) > 2 and b"Edit info" not in first[2].split(b"Are you sure")[0] and b"No" in first[2], d[-300:])
    ok &= check("O still asks Are you sure", b"Are you sure" in d and b"Goodbye" not in d.split(b"Are you sure")[0], d[-200:])
    return ok


def stack_scenario(prg, fs):
    """command stacking: one line, several commands separated by ;. The first runs, the rest goes back as typed-ahead text and runs at the next prompts;
    an unknown command drops the rest of its own line"""
    men = b"?, H, HELP 0 entry MENU\r\nUL 1 entry UL\r\nEA 3 entry EA\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    print("scenario ;: command stacking")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = men
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"?;n;o;n\r")),
        (lambda r: strip(r).count(b"Are you sure") >= 1 and prompts(r) >= 3, lambda r, mc: r.send(0, 1, b"zzz;o\r")),
        (lambda r: strip(r).count(b"Unknown command") >= 1, lambda r, mc: r.send(0, 1, b"\r")),
        (lambda r: prompts(r) >= 5, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-400:])
    ok &= check("?;n;o;n: the question, N, O asks Are you sure, N: four prompts and no log off", d.count(b"global commands? (Y/n)") == 1 and d.count(b"Are you sure") == 1 and b"Goodbye" not in d, d[-500:])
    ok &= check("an unknown command drops the rest of its line (zzz;o: O did not run)", d.count(b"Are you sure") == 1 and d.count(b"Unknown command") >= 1, d[-300:])
    return ok


def stackpf_scenario(prg, fs):
    """PF1;3 (the same as PF;1;3) from the main menu: typed-ahead text skips the area's art and list and the folder's list: the PFile starts, then only its prompts show"""
    print("scenario ;: P;1;3 straight into a PFile")
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-o", "build/HELLO.PF", "examples/hello.asm"], stdout=subprocess.DEVNULL)
    pf = open("build/HELLO.PF", "rb").read()
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"PF 1 area PFILES\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"PFILES/_BBS/INDEX.MEN"] = b"TITLE 9 title P-Files\r\nQ, BACK 0 back\r\nL, S 0 entry BASE E\r\n# 0 select\r\n"
    vfs[a0 + b"PFILES/_BBS/INDEX.LST"] = b"ITEM 0 folder GAMES Games\r\n"
    lst = b"TITLE 9 title Games\r\n"
    for i in range(1, 4):
        nme = b"P%02d" % i
        lst += b"ITEM 0 pfile " + nme + b" " + nme + b"\r\n"
        vfs[a0 + b"PFILES/GAMES/" + nme + b"/" + nme + b".PF"] = pf
    vfs[a0 + b"PFILES/GAMES/_BBS/INDEX.LST"] = lst
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, t: strip(r).count(t)
    H = b"Hello from a PFile"
    script = [(lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")), (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY))] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"pf1;3\r")),
        (lambda r: n(r, H) >= 1, lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: n(r, b"Games: ") >= 1, stop)]
    mc, done, relay, uci, fin = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and fin, d[-400:])
    ok &= check("the PFile ran", d.count(H) == 1, d[-400:])
    ok &= check("no list of the area or of the folder was shown (the entries P01, P02 never appear)", b"P01" not in d.split(b"pf1;3")[-1] and b"P02" not in d, d[-400:])
    return ok


def time_scenario(prg, fs):
    """{v106} in the Main prompt is the caller's own time (HH:MM)"""
    print("scenario time: {v106} in the prompt")
    hours = []
    for tz in (0, 5, 245):                          # 245 = -11 as a signed byte
        vfs = dict(fs)
        key = P("MODULE.TXT", "MAIN")
        t = vfs[key]
        i = t.index(b"[PROMPT]\n") + 9
        j = t.index(b"\n\n", i)
        Y, Q = b"\x19", b"\x11"
        vfs[key] = t[:i] + Y + b"n1" + Y + b"crMain " + Q + b"v106}" + Y + b"ch: " + Y + b"cj" + t[j:]
        rec = bytearray(user_rec(b"Boss", b"secret", 1, 3))
        rec[60] = tz
        vfs[b"LOCAL/USERS"] = users_file(bytes(rec))
        strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
        script = [(lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")), (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY))] + login(1, b"Boss") + [
            (lambda r: re.search(rb"Main \d\d:\d\d", strip(r)) is not None, stop)]
        mc, done, relay, uci, fin = run(prg, script, vfs=vfs)
        m = re.search(rb"Main (\d\d):(\d\d)", strip(relay))
        hours.append(int(m.group(1)) if m else None)
    ok = check("the prompt shows HH:MM", None not in hours, str(hours))
    if None in hours:
        return False
    ok &= check("the Main prompt shows the caller's own time (the board's clock plus his UR_TZ hours), as the areas do", hours[1] == (hours[0] + 5) % 24 and hours[2] == (hours[0] - 11) % 24, str(hours))
    return ok


def idlefull_scenario(prg, fs):
    """hostwide idle log off: a caller silent for 60 s is logged off only while all four caller nodes are in use, and never during a transfer"""
    print("scenario idle: log off after a minute, only when all four nodes are in use")
    labels = sim.read_labels(prg)
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    ok = True
    for busy, state, want in ((3, 3, True), (2, 3, False), (3, 57, False)):
        T = {}

        def arm(r, mc, busy=busy, state=state):
            for n in range(2, 2 + busy):                        # callers on nodes 2.. (they sit at the terminal detection)
                r.send(1, n, b"\x01" + b"10.0.0.%d" % (7 + n))
            T["armed"] = True

        def arm2(r, mc, state=state):
            secs = mc.mem[labels["secs"]] + 256 * mc.mem[labels["secs"] + 1]
            old = (secs - 61) & 0xFFFF
            mc.mem[labels["act_lo"] + 1] = old & 255
            mc.mem[labels["act_hi"] + 1] = old >> 8
            mc.mem[labels["bstate"] + 1] = state                # 3: at the prompt, 57: a file is on its way to him
            T["armed2"] = True
        script = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1) + [
            (lambda r: strip(r).count(b"Main: ") >= 1, arm),
            (lambda r: T.get("armed") and all(r.count(3, n) == 1 for n in range(2, 2 + busy)), arm2),
            (settled(lambda r: T.get("armed2"), 3000), stop),
        ]
        mc, done, relay, uci, finished = run(prg, script, vfs=fs)
        d = strip(relay)
        got = b"logged off for being idle" in d
        ok &= check("idle log off %s (callers on %d other nodes, state %d)" % ("happens" if want else "does not happen", busy, state), got == want, d[-150:])
    return ok


def info_scenario(prg, fs):
    """INFO at the main menu (entry SHOWINFO, LASTC.OVL op 5): MAIN/INFO.ANS for an ANSI caller, the shipped stub INFO.ASC when there is no art, then the prompt"""
    print("scenario INFO: the INFO command")
    ok = True
    for art, typed in ((True, b"i"), (True, b"inf"), (True, b"info"), (False, b"i")):
        vfs = dict(fs)
        if art:
            vfs[P("INFO.ANS", "MAIN")] = b"<<INFOART>>\r\n"
        vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Bob", b"secret", 1, 0))          # (level 0: the command is for everyone)
        strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
        script = [(lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")), (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY))] + login(1, b"bob") + [
            (lambda r: strip(r).count(b"Main: ") >= 1, lambda r, mc: r.send(0, 1, typed + b"\r")),
            (lambda r: strip(r).count(b"Main: ") >= 2, stop)]
        mc, done, relay, uci, fin = run(prg, script, vfs=vfs)
        d = strip(relay)
        ok &= check("INFO finished (%s, art=%s)" % (typed.decode(), art), done and fin, d[-300:])
        want = b"<<INFOART>>" if art else b"System Information"
        j = d.rfind(b"Main: " + typed)
        ok &= check("%s shows %s, then the prompt" % (typed.decode(), want.decode()), 0 <= j < d.find(want, j) < d.rfind(b"Main: ") and b"Unknown command" not in d[j:] and (art or b"<<INFOART>>" not in d), d[-300:])
    return ok


def menucols_scenario(prg, fs):
    """[COLS] in a MODULE.TXT: a menu of data rows goes 2 (the default), 3 or 4 to a line for callers of 80 columns"""
    print("scenario COLS: columns in the command menu")
    ok = True
    men = b"?, H, HELP 0 entry MENU\r\nUL 1 entry UL\r\nEA 3 entry EA\r\nEU 1 entry EU\r\nMR 1 entry MR\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    rows = b"[ZMUL]\r\nUL|List|x\r\n\r\n[ZMEA]\r\nEA|Edit|x\r\n\r\n[ZMEU]\r\nEU|Eusr|x\r\n\r\n[ZMMR]\r\nMR|Mail|x\r\n\r\n"
    for cols, stops in ((None, [4, 44]), (b"3", [4, 31, 58]), (b"4", [4, 24, 44, 64]), (b"1", [4])):
        vfs = dict(fs)
        vfs[P("MAIN.MEN", "MAIN")] = men
        vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
        vfs[b"LOCAL/MAIN/MODULE.TXT"] = b"[ROW]\r\n\x19c7%3c %7n\x19n1\r\n\r\n" + (b"[COLS]\r\n" + cols + b"\r\n\r\n" if cols else b"") + rows
        script = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1, b"Boss") + [
            (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"?\r")),
            (lambda r: b"global commands? (Y/n)" in strip(r), lambda r, mc: r.send(0, 1, b"n")),
            (lambda r: prompts(r) >= 2, stop),
        ]
        mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
        d = strip(relay)
        lines = d.split(b"Main: ?", 1)[-1].split(b"\r\n")        # (after the ? typed: the grid shown at logon has the names too)
        names = [b"List", b"Edit", b"Eusr", b"Mail"]
        got = []
        for ln in lines:
            for n in names:
                if n in ln:
                    got.append((names.index(n), ln.index(n)))
        want = [(i, stops[i % len(stops)]) for i in range(4)]
        label = (cols or b"default 2").decode()
        ok &= check("COLS %s: finished" % label, done and finished, d[-1200:])
        ok &= check("COLS %s: the names stand at columns %s" % (label, stops), got == want, str(got))
        per = len(stops)
        nl = len([ln for ln in lines if any(n in ln for n in names)])
        ok &= check("COLS %s: %d lines" % (label, (4 + per - 1) // per), nl == (4 + per - 1) // per, str(nl))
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
        vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3), bob)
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
            script += login(1, typed) + [(lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).count(b"Main: ") - IDN[1] >= 1, stop)]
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
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    ok = True
    for who, level in ((b"Boss", 3), (b"Bob", 1)):
        print(f"scenario EA: {who.decode()} (level {level})")
        vfs = dict(fs)
        vfs[P("MAIN.MEN", "MAIN")] = men
        vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3), user_rec(b"Bob", b"secret", 1, 8 if level == 3 else 1))
        for name in (b"PROFILE.TXT", b"SECQ.SEQ", b"MAIL/M00001.TXT", b"MAIL/NEXT", b"MAIL/PTR"):          # the files of account 2, deleted with it
            vfs[b"LOCAL/USERS/002/" + name] = b"x"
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
          fields = lambda n: (lambda r: len(re.findall(rb"to\s+continue\.", strip(r))) >= n)   # (the line wraps after an error message)
          script = head + [
            (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"ea 2\r")),
            (fields(1), lambda r, mc: r.send(0, 1, b"5\r")),
            (lambda r: strip(r).count(b"New level (0-3): ") >= 1, lambda r, mc: r.send(0, 1, b"x\r")),
            (fields(2), lambda r, mc: r.send(0, 1, b"5\r")),
            (lambda r: strip(r).count(b"New level (0-3): ") >= 2, lambda r, mc: r.send(0, 1, b"\x7f0\r")),
            (fields(3), lambda r, mc: r.send(0, 1, b"\r")),
            (lambda r: prompts(r) >= 2, lambda r, mc: r.send(0, 1, b"ea 1\r")),
            (fields(4), lambda r, mc: r.send(0, 1, b"5\r")),                      # his own account opens, but his own level is not changed
            (lambda r: strip(r).count(b"New level (0-3): ") >= 3, lambda r, mc: r.send(0, 1, b"\x7f0\r")),
            (fields(5), lambda r, mc: r.send(0, 1, b"\r")),
            (lambda r: prompts(r) >= 3, lambda r, mc: r.send(0, 1, b"ea 9\r")),
            (lambda r: prompts(r) >= 4, lambda r, mc: r.send(0, 1, b"ul\r")),
            (lambda r: strip(r).count(b"uit:") >= 1, lambda r, mc: r.send(0, 1, b"q")),
            (lambda r: prompts(r) >= 5, lambda r, mc: r.send(0, 1, b"ea 2\r")),
            (fields(6), lambda r, mc: r.send(0, 1, b"1\r")),
            (lambda r: strip(r).count(b"New handle: ") >= 1, lambda r, mc: r.send(0, 1, b"\x7f" * 16 + b"Boss\r")),
            (fields(7), lambda r, mc: r.send(0, 1, b"1\r")),
            (lambda r: strip(r).count(b"New handle: ") >= 2, lambda r, mc: r.send(0, 1, b"\x7f" * 16 + b"777\r")),
            (fields(8), lambda r, mc: r.send(0, 1, b"1\r")),
            (lambda r: strip(r).count(b"New handle: ") >= 3, lambda r, mc: r.send(0, 1, b"\x7f" * 16 + b"robert\r")),
            (fields(9), lambda r, mc: r.send(0, 1, b"x\r")),
            (fields(10), lambda r, mc: r.send(0, 1, b"d\r")),
            (lambda r: strip(r).count(b"Delete Robert? (y/N)") >= 1, lambda r, mc: r.send(0, 1, b"y")),
            (lambda r: prompts(r) >= 6, lambda r, mc: r.send(0, 1, b"ul\r")),
            (lambda r: strip(r).count(b"uit:") >= 2, lambda r, mc: r.send(0, 1, b"q")),
            (lambda r: prompts(r) >= 7, stop),
        ]
        mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
        d = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
        ok &= check(f"{who.decode()}: finished", done and finished, d[-300:])
        if level == 3:
            ok &= check("EA 2: the table shows Bob (an old level byte 8) as level ? with the fields 1, 2 and D", b"Edit Account 2" in d and re.search(rb"1\) Handle +: +Bob", d) is not None and re.search(rb"5\) Level +: +\?", d) is not None and re.search(rb"D\) Delete", d) is not None, d[:900])
            ok &= check("a bad level is refused with the table again; 0 is taken", b"The level must be 0 to 3." in d and b"Level changed." in d and re.search(rb"5\) Level +: +0", d) is not None, d[-900:])
            ok &= check("the sysop account's level is refused (the rest of the account opens), an unknown account is refused", b"Its level cannot be changed." in d and b"No such account." in d, d[-300:])
            ok &= check("UL shows Bob at level 0 now", re.search(rb"  2 Bob +0 +", d) is not None, d[-300:])
            ok &= check("a taken handle and an all-digit handle are refused", b"That handle is taken." in d and b"That handle is not allowed." in d, d[-900:])
            ok &= check("the handle is changed (first letter a capital) and shown", b"Handle changed." not in d and re.search(rb"1\) Handle +: +Robert", d) is not None, d[-900:])
            ok &= check("a field that does not exist shows the table again, without a note", b"Choose 1-7" not in d and d.count(b"Edit Account 2") >= 2, d[-500:])
            ok &= check("delete asks first, then flags the account", b"Delete Robert? (y/N)" in d and b"Account deleted." in d, d[-500:])
            ok &= check("UL lists the deleted account", re.search(rb"  2 \(deleted\) +0 +", d) is not None, d[-300:])
            left = [k for k in getattr(uci, "files", {}) if "/USERS/002/" in k]
            ok &= check("the files of the deleted account are gone (profile, question, mail)", not left, left)
        else:
            ok &= check("level 1: EA says Sorry, you have not been cleared", d.count(b"Sorry, you have not been cleared") == 1 and b"Edit Account" not in d, d.count(b"Unknown command"))
    return ok


def pw_scenario(prg, fs):
    """PW: wrong current password, short and mismatching new ones are refused, a good change works (checked by PW again);
    EA 3: the sysop sets Bob's password and Bob logs on with it, and not with the old one"""
    print("scenario PW")
    men = b"UL 1 entry UL\r\nEA 3 entry EA\r\n"
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = men
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3), user_rec(b"Bob", b"secret", 1, 1))
    st = lambda r, n: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(n))
    pr = lambda n, k: (lambda r: st(r, n).count(b"Main: ") - IDN[n] >= k)
    seen = lambda n, t, k=1: (lambda r: st(r, n).count(t) >= k)
    cont = lambda n, k: (lambda r: len(re.findall(rb"to\s+continue\.", st(r, n))) >= k)
    snd = lambda n, t: (lambda r, mc: r.send(0, n, t))
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"boss") + login(2, b"bob") + [
        (lambda r: pr(1, 1)(r) and pr(2, 1)(r), snd(2, b"eu\r")),
        (seen(2, b"Enter the # of the item", 1), snd(2, b"7\r")),
        (seen(2, b"Current password: "), snd(2, b"wrong\r")),
        (seen(2, b"That is not your password."), snd(2, b"\r")),
        (pr(2, 2), snd(2, b"eu\r")),
        (seen(2, b"Enter the # of the item", 2), snd(2, b"7\r")),
        (seen(2, b"Current password: ", 2), snd(2, b"secret\r")),
        (seen(2, b"New password: "), snd(2, b"abc\r")),
        (seen(2, b"At least 8 characters."), snd(2, b"\r")),
        (pr(2, 3), snd(2, b"eu\r")),
        (seen(2, b"Enter the # of the item", 3), snd(2, b"7\r")),
        (seen(2, b"Current password: ", 3), snd(2, b"secret\r")),
        (seen(2, b"New password: ", 2), snd(2, b"newpw123\r")),
        (seen(2, b"Again: "), snd(2, b"newpw2\r")),
        (seen(2, b"The two do not match."), snd(2, b"\r")),
        (pr(2, 4), snd(2, b"eu\r")),
        (seen(2, b"Enter the # of the item", 4), snd(2, b"7\r")),
        (seen(2, b"Current password: ", 4), snd(2, b"secret\r")),
        (seen(2, b"New password: ", 3), snd(2, b"newpw123\r")),
        (seen(2, b"Again: ", 2), snd(2, b"newpw123\r")),
        (seen(2, b"Password changed."), snd(2, b"\r")),
        (pr(2, 5), snd(2, b"eu\r")),
        (seen(2, b"Enter the # of the item", 5), snd(2, b"7\r")),
        (seen(2, b"Current password: ", 5), snd(2, b"newpw123\r")),
        (seen(2, b"New password: ", 4), snd(2, b"\r")),
        (pr(2, 6), snd(1, b"ea 2\r")),
        (cont(1, 1), snd(1, b"6\r")),
        (seen(1, b"New password: "), snd(1, b"zork9999\r")),
        (seen(1, b"Again: "), snd(1, b"zork9999\r")),
        (seen(1, b"Password changed."), snd(1, b"\r")),
        (cont(1, 2), snd(1, b"\r")),
        (pr(1, 2), snd(2, b"o!\r")),
        (lambda r: r.count(2, 2) == 1, lambda r, mc: r.send(1, 2, b"\x01" + b"10.0.0.3")),
        (lambda r: r.count(3, 2) == 2, lambda r, mc: None),
        (lambda r: probed(2)(r) and r.data_for(2).count(b"\x1b[6n") >= 2, snd(2, ANSI_REPLY)),
        (lambda r: st(r, 2).count(b"your Handle or") >= 2, snd(2, b"bob\r\n")),
        (lambda r: st(r, 2).count(b"Password: ") >= 2, snd(2, b"newpw123\r\n")),
        (lambda r: st(r, 2).count(b"your Handle or") >= 3, snd(2, b"bob\r\n")),
        (lambda r: st(r, 2).count(b"Password: ") >= 3, snd(2, b"zork9999\r\n")),
        (lambda r: st(r, 2).count(b"Welcome, Bob!") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=vfs)
    d2 = st(relay, 2)
    ok = check("PW finished", done and finished, d2[-400:])
    ok &= check("the wrong current password is refused", b"That is not your password." in d2)
    ok &= check("a short new password is refused", b"At least 8 characters." in d2)
    ok &= check("two different new passwords are refused", b"The two do not match." in d2)
    ok &= check("a good change is accepted and the new password is then the current one", b"Password changed." in d2 and d2.count(b"New password: ") >= 4)
    ok &= check("the passwords show as stars", b"newpw123" not in d2 and b"zork9999" not in d2 and b"secret" not in d2)
    ok &= check("EA 3 sets the password of another account", b"Password changed." in st(relay, 1))
    ok &= check("Bob logs on with the password the sysop set, not with the old one", d2.count(b"Welcome, Bob!") >= 2 and d2.count(b"your Handle or") >= 3, d2[-300:])
    return ok


def wait_scenario(prg, fs):
    """W in a screen that runs at once (a section of a bundle): the board waits the seconds out, then the screen goes on"""
    print("scenario W: the wait command in a screen read on demand")
    labels = sim.read_labels(prg)
    vfs = dict(fs)
    vfs[P("MODULE.TXT", "TERMTYPE")] = b"[ANSI]\r\n\x19f1ZZ\x19w2QQ\r\n\r\n[ASCII]\r\nx\r\n"
    T = {}
    jif = lambda mc: mc.mem[0xA0] * 65536 + mc.mem[0xA1] * 256 + mc.mem[0xA2]

    def cp(r, mc):                      # (the sim does not run kf_boot: the clock routine goes to $A000 as it does on the C64)
        a = labels["kf_store"]
        mc.mem[0xA000:0xA000 + 0x4A6] = bytes(mc.mem[a:a + 0x4A6])
    script = [
        (lambda r: True, cp),
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        (lambda r: b"ZZ" in r.data_for(1), lambda r, mc: T.__setitem__("zz", jif(mc))),
        (lambda r: b"QQ" in r.data_for(1), lambda r, mc: (T.__setitem__("qq", jif(mc)), stop(r, mc))),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=200_000_000, vfs=vfs)
    ok = check("W 2: QQ comes after the wait, not at once", finished and T.get("qq", 0) - T.get("zz", 0) >= 60, T)   # (2 s = 120 jiffies; the gap shifts a little with the digits of the build number; no wait at all would be near 0
    return ok


def keywait_scenario(prg, fs):
    """G in a screen of a module (WELCOME.ASC): the board waits for the key, the screen goes on from there, the answer
    decides the path; the other node is served while the first waits"""
    print("scenario K: a screen that waits for a key")
    vfs = dict(fs)
    vfs[P("WELCOME.ASC", "LOGON")] = b"Art? \x19g0\x11t70 #Y}\x11je 1}NOPE\r\n\x11ja 2}\x111}YESPATH\r\n\x112}AFTER\r\n"
    ok = True
    for key, want, other in ((b"y", b"YESPATH", b"NOPE"), (b"n", b"NOPE", b"YESPATH")):
        script = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1) + [
            (lambda r: b"Art? " in r.data_for(1), lambda r, mc: r.send(1, 2, b"\x01" + b"10.0.0.8")),
            (lambda r: b"Art? " in r.data_for(1) and r.count(3, 2) == 1, lambda r, mc: None),
            (lambda r: probed(2)(r), lambda r, mc: r.send(0, 2, ANSI_REPLY)),
            (lambda r: b"Handle" in r.data_for(2), lambda r, mc: r.send(0, 1, key)),
            (lambda r: b"Main: " in re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).split(b"AFTER")[-1], stop),
        ]
        mc, done, relay, uci, finished = run(prg, script, vfs=vfs, steps=int(os.environ.get("KSTEPS", 300_000_000)))
        d = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
        i = d.find(b"Art? ")
        ok &= check("G waits (%s): the screen went on after the key, the right path ran, the main menu followed" % key.decode(),
                    done and finished and i >= 0 and want in d[i:] and other not in d[i:] and d.find(b"AFTER") < d.find(b"Main: ", i), d[i:i + 200])
        ok &= check("the other node was served while the first waited (%s)" % key.decode(), b"Handle" in relay.data_for(2))
    return ok


def manypf_scenario(prg, fs):
    """40 PFiles (the first ten with three parts: 70 images, the old limit was 16) in a folder, and one that no list named at start: the
    list gets its line later (the caller entering the folder reads it) and the board loads that PFile when it is picked (INIT.OVL op 5)"""
    print("scenario MANYPF: 40 PFiles, then one loaded on demand")
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-o", "build/HELLO.PF", "examples/hello.asm"], stdout=subprocess.DEVNULL)
    pf = open("build/HELLO.PF", "rb").read()
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"PF 1 area PFILES\r\nUL 1 entry UL\r\n"
    a0 = b"LOCAL/"
    vfs[a0 + b"PFILES/_BBS/INDEX.MEN"] = b"TITLE 9 title P-Files\r\nQ, BACK 0 back\r\nL, S 0 entry BASE E\r\n# 0 select\r\nREL 3 entry PFREL\r\n"
    vfs[a0 + b"PFILES/_BBS/INDEX.LST"] = b"ITEM 0 folder GAMES Games\r\n"
    lst = b"TITLE 9 title Games\r\n"
    for i in range(1, 41):
        nme = b"P%02d" % i
        lst += b"ITEM 0 pfile " + nme + b" " + nme + b"\r\n"
        vfs[a0 + b"PFILES/GAMES/" + nme + b"/" + nme + b".PF"] = pf
        if i <= 10:
            for k in range(1, 4):
                vfs[a0 + b"PFILES/GAMES/" + nme + b"/" + nme + b"%d.PF" % k] = pf
    vfs[a0 + b"PFILES/GAMES/ZZZ/ZZZ.PF"] = pf
    vfs[a0 + b"PFILES/GAMES/_BBS/INDEX.LST"] = lst
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, t: strip(r).count(t)
    send = lambda t: (lambda r, mc: r.send(0, 1, t))
    H = b"Hello from a PFile"

    def late(r, mc):
        u = mc.uci
        path = u.ROOT + "/LOCAL/PFILES/GAMES/_BBS/INDEX.LST"
        u.files[path] = bytearray(bytes(u.files[path]) + b"ITEM 0 pfile ZZZ Late one\r\n")
        r.send(0, 1, b"pf\r")
    def gone(r, mc):
        u = mc.uci
        for k in [k for k in u.files if "/PFILES/GAMES/P05/" in k]:
            del u.files[k]
        r.send(0, 1, b"rel 5\r")
    script = [(lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")), (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY))] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, late),
        (lambda r: n(r, b"Games") >= 1, send(b"1\r")),
        (lambda r: n(r, b"P01") >= 1, send(b"1\r")),
        (lambda r: n(r, H) >= 1, send(b"q\r")),
        (lambda r: n(r, b"Games: ") >= 2, send(b"40\r")),
        (lambda r: n(r, H) >= 2, send(b"q\r")),
        (lambda r: n(r, b"Games: ") >= 3, send(b"20\r")),
        (lambda r: n(r, H) >= 3, send(b"q\r")),
        (lambda r: n(r, b"Games: ") >= 4, send(b"41\r")),
        (lambda r: n(r, H) >= 4 or n(r, b"Unknown command") >= 1, send(b"q\r")),
        (lambda r: n(r, b"Games: ") >= 5, send(b"rel 41\r")),                # REL: a loaded PFile is read again (it was the last image)
        (lambda r: n(r, b"Reloaded.") >= 1, send(b"41\r")),
        (lambda r: n(r, H) >= 5, send(b"q\r")),
        (lambda r: n(r, b"Games: ") >= 6, send(b"rel 3\r")),                 # one in the middle: its images stay as dead space, the new ones go to the end
        (lambda r: n(r, b"Reloaded.") >= 2, send(b"3\r")),
        (lambda r: n(r, H) >= 6, send(b"q\r")),
        (lambda r: n(r, b"Games: ") >= 7, gone),                             # its file is gone: REL drops it
        (lambda r: n(r, b"Not loaded.") >= 1, send(b"5\r")),
        (lambda r: n(r, b"Unknown command") >= 1, stop)]
    mc, done, relay, uci, fin = run(prg, script, vfs=vfs, steps=400_000_000)
    d = strip(relay)
    ok = check("PFiles 1, 40 and 20 of 40 run (70 images in the REU)", d.count(H) >= 3, str(d.count(H)))
    ok &= check("the PFile no list named at start is loaded when it is picked", d.count(H) >= 4, str(d.count(H)))
    ok &= check("REL n loads a PFile again (the last one, and one in the middle), both run afterwards", d.count(b"Reloaded.") == 2 and d.count(H) == 6, str((d.count(b"Reloaded."), d.count(H))))
    ok &= check("REL n of a PFile whose file is gone drops it: Not loaded, then Unknown command", d.count(b"Not loaded.") == 1 and d.count(b"Unknown command") == 1, str((d.count(b"Not loaded."), d.count(b"Unknown command"))))
    return ok


def runpf_scenario(prg, fs):
    """{#0 NAME} in WELCOME.ASC: after G and a Y the PFile runs, and the screen goes on when it leaves (or at once when
    there is no such PFile)"""
    print("scenario #: a screen runs a PFile")
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-o", os.path.join(ROOT, "build", "HELLO.PF"),
                           os.path.join(ROOT, "examples", "hello.asm")], stdout=subprocess.DEVNULL)
    pf = open(os.path.join(ROOT, "build", "HELLO.PF"), "rb").read()
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    ok = True
    for target, present in ((b"PFILES:HELLO/Hello.rexx", True), (b"NOSUCH", False)):
        vfs = dict(fs)
        vfs[P("MAIN.MEN", "MAIN")] = b"HI 1 pfile HELLO\r\nUL 1 entry UL\r\n"
        vfs[b"LOCAL/HELLO/HELLO.PF"] = pf
        vfs[P("WELCOME.ASC", "LOGON")] = b"Go? \x19g0\x11t70 #Y}\x11je 1}NOGO\r\n\x11ja 2}\x111}\x11#0 " + target + b"}BACK\r\n\x112}END\r\n"
        steps = [
            (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
            (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        ] + login(1) + [(lambda r: b"Go? " in strip(r), lambda r, mc: r.send(0, 1, b"y"))]
        if present:
            steps += [
                (lambda r: b"Visit number" in strip(r) and b"> " in strip(r).split(b"Visit number")[-1], lambda r, mc: r.send(0, 1, b"q\r")),
            ]
        steps += [(lambda r: b"Main: " in strip(r).split(b"END")[-1], stop)]
        mc, done, relay, uci, finished = run(prg, steps, vfs=vfs, steps=int(os.environ.get("KSTEPS", 300_000_000)))
        d = strip(relay)
        i = d.find(b"Go? ")
        tail = d[i:]
        good = done and finished and tail.find(b"BACK") < tail.find(b"END") < tail.find(b"Main: ") and b"NOGO" not in tail
        if present:
            good = good and b"Hello from a PFile" in tail and tail.find(b"Bye!") < tail.find(b"BACK")
        else:
            good = good and b"Hello from a PFile" not in tail
        ok &= check("{#0 %s}: %s" % (target.decode(), "the PFile ran, then the screen went on" if present else "no such PFile: the screen went on at once"), good, tail[:300])
    return ok


def textform_scenario(prg, fs):
    """\\ and { } as commands (doubled: the characters) in the sections of a MODULE.TXT, and only there"""
    print("scenario text form: MODULE.TXT sections only")
    vfs = dict(fs)
    vfs[P("MODULE.TXT", "TERMTYPE")] = b"[ANSI]\r\n\\n1\\c6Hi \\\\ {{ {c1}x\r\n\r\n[ASCII]\r\nx\r\n"
    vfs[P("LOGON.ASC", "LOGON")] = b"B\\c6{{E\r\n"
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        (lambda r: b"Handle" in r.data_for(1), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = relay.data_for(1)
    ok = check("a MODULE.TXT section: \\n1 \\c6 {c1} are commands, \\\\ and {{ are characters", b"\r\n\x1b[22;36mHi \\ { \x1b[22;31mx" in d, d[:200])
    ok &= check("another file (the logon banner) is printed as it is", b"B\\c6{{E" in d, d[-300:])
    return ok


def isolation_scenario(prg, fs):
    """nothing of one call reaches the next: every per-node variable of node 1 is filled with junk, a call starts
    on node 1, and all of it is zero by the time the board probes the terminal (node 2 keeps its junk)"""
    print("scenario isolation: a new call starts with a clean node")
    labels = sim.read_labels(prg)
    one = ["n_ean", "n_ea", "n_ask", "n_area", "n_level", "n_wel", "n_uidx", "olm_from", "olm_to", "tries", "warned", "llen",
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


def scroll_scenario(prg, fs):
    """the console's scroll (kfree.asm, run for real): all 25 rows move up by one with kv_last 24 and 22 rows with kv_last 22,
    the last row it owns is cleared, the rows under it are left alone"""
    from py65.devices.mpu6502 import MPU
    print("scenario console scroll: kv_last 24 and 22 (the F2 View keeps two rows)")
    lab = sim.read_labels(prg)
    data = open(prg, "rb").read()
    base = data[0] | (data[1] << 8)
    ok = True
    for last, chunk in ((24, 240), (22, 220)):
        m = MPU()
        m.memory[base:base + len(data) - 2] = list(data[2:])
        for i in range(1280):                                       # what kf_boot copies to $A000
            m.memory[0xA000 + i] = m.memory[lab["kf_store"] + i]
        for r in range(25):
            for c in range(40):
                m.memory[0x0400 + r * 40 + c] = (r * 7 + c) & 0xFF   # every row different
                m.memory[0xD800 + r * 40 + c] = r & 15
        m.memory[0x0355], m.memory[0x0356] = last, chunk
        m.memory[0x0286] = 5                                         # the ink of the cleared row
        m.memory[0x1F0], m.memory[0x1F1] = 0xFE, 0xFF
        m.sp = 0xEF
        m.pc = lab["scroll"]
        n = 0
        while m.pc != 0xFFFF and n < 200000:
            m.step()
            n += 1
        good = m.pc == 0xFFFF
        for r in range(25):
            want = [((r + 1) * 7 + c) & 0xFF for c in range(40)] if r < last else [0x20] * 40 if r == last else [(r * 7 + c) & 0xFF for c in range(40)]
            got = [m.memory[0x0400 + r * 40 + c] for c in range(40)]
            wcol = ((r + 1) & 15) if r < last else 5 if r == last else r & 15
            gcol = [m.memory[0xD800 + r * 40 + c] for c in range(40)]
            if got != want or gcol != [wcol] * 40:
                good = False
                print("   row", r, got[:6], want[:6], gcol[:3], wcol)
                break
        ok &= check("scroll with the last row %d" % last, good)
    return ok


def view_scenario(prg, fs):
    """F2 View: F2 shows the caller on the console (as it goes out), the sysop's keys go to him, F3 locks his keyboard, F5 chat,
    F7 + Y logs him off; a PFile is not shown"""
    print("scenario F2 View")
    L = sim.read_labels(prg)
    M = []
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    mem = lambda name: M[0].mem[L[name]]
    mark = []
    cnt = [0]

    def wait(n):
        c = [0]

        def f(r):
            c[0] += 1
            return c[0] >= n
        return f

    def after(mc):
        return console_text(mc)[mark[0]:]

    def press(keys):
        return lambda r, mc: mc.keys.extend(keys)

    F1, F2, F3, F5, F7 = b"\x85", b"\x89", b"\x86", b"\x87", b"\x88"
    steps = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: (M.append(mc), r.send(1, 1, b"\x01" + b"10.0.0.7"))),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [
        (lambda r: b"Main: " in strip(r), lambda r, mc: (mark.append(len(console_text(mc))), mc.keys.extend(F2))),
        (lambda r: mem("view_node") == 1, lambda r, mc: r.send(0, 1, b"\r\n")),
        (lambda r: strip(r).count(b"Main: ") >= 2 and "Main: " in after(M[0]), lambda r, mc: mc.keys.extend(b"X\r")),
        (lambda r: b"Unknown command" in strip(r), lambda r, mc: mc.keys.extend(F3)),
        (lambda r: mem("view_lock") == 1, lambda r, mc: r.send(0, 1, b"?\r")),
        (wait(4000), lambda r, mc: None),
        (lambda r: True, lambda r, mc: cnt.append(strip(r).count(b"global commands"))),
        (lambda r: True, lambda r, mc: mc.keys.extend(F3)),
        (lambda r: mem("view_lock") == 0, lambda r, mc: r.send(0, 1, b"?\r")),
        (lambda r: b"global commands? (Y/n)" in strip(r), lambda r, mc: r.send(0, 1, b"n")),
        (lambda r: strip(r).count(b"Main: ") >= 3, lambda r, mc: mc.keys.extend(F5)),
        (lambda r: b"*** SYSOP CHAT ***" in strip(r), lambda r, mc: r.send(0, 1, b"hi\r")),
        (lambda r: strip(r).count(b"hi") >= 1 and strip(r).split(b"*** SYSOP CHAT ***")[-1].count(b"hi") >= 1, lambda r, mc: mc.keys.extend(b"YO\r")),
        (lambda r: strip(r).split(b"*** SYSOP CHAT ***")[-1].count(b"yo") >= 1, lambda r, mc: mc.keys.extend(F5)),
        (lambda r: b"*** CHAT ENDED ***" in strip(r), lambda r, mc: mc.keys.extend(F7)),
        (lambda r: mem("view_conf") == 1, lambda r, mc: mc.keys.extend(b"Y")),
        (lambda r: b"Goodbye, Bob" in strip(r) and r.count(2, 1) == 1, lambda r, mc: None),
        (lambda r: mem("view_node") == 0, stop),
    ]
    mc, done, relay, uci, finished = run(prg, steps, vfs=dict(fs), steps=int(os.environ.get("KSTEPS", 300_000_000)))
    d = strip(relay)
    txt = console_text(mc)[mark[0]:] if mark else ""
    rows = screen_ram(mc).split("\n")
    ok = check("finished", done and finished, d[-300:])
    ok &= check("the caller's output is on the console (ANSI stripped, letters right)", "Main: " in txt and "\x1b" not in txt, txt[:200])
    ok &= check("a key of the sysop reaches him as if he typed it", b"Unknown command" in d)
    ok &= check("locked: what he types is dropped, unlocked: it works again", cnt[-1] == 0 and d.count(b"global commands") >= 1, cnt)
    ok &= check("chat: his keys are echoed to him and not taken by the node (still one Unknown command)", d.count(b"Unknown command") == 1 and d.split(b"*** SYSOP CHAT ***")[-1].count(b"hi") >= 1)
    ok &= check("chat: the sysop's keys show on his screen, the chat notices are sent", d.split(b"*** SYSOP CHAT ***")[-1].count(b"yo") >= 1 and b"*** CHAT ENDED ***" in d)
    ok &= check("chat typing is shown on the console too", "yo" in re.sub("[\x9e\x9f\x9b]", "", txt) and "hi" in re.sub("[\x9e\x9f\x9b]", "", txt), txt[-200:])
    raw = bytes(mc.out)[mark[0]:]
    ok &= check("chat colours on the console: his keys cyan, the sysop's yellow, then the normal colour again", b"\x9f\x48\x9b" in raw and b"\x9e\x59\x9b" in raw, raw[:300])
    ok &= check("F7 Y: goodbye and hang up", b"Goodbye, Bob" in d and relay.count(2, 1) == 1)
    ok &= check("the view ended itself and the console is back to 25 rows", mem("view_node") == 0 and mc.mem[0x0355] == 24 and mc.mem[0x0356] == 240, (mem("view_node"), mc.mem[0x0355]))

    # a PFile is not shown, and the sysop's keys do not reach it
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-o", os.path.join(ROOT, "build", "HELLO.PF"),
                           os.path.join(ROOT, "examples", "hello.asm")], stdout=subprocess.DEVNULL)
    pf = open(os.path.join(ROOT, "build", "HELLO.PF"), "rb").read()
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"HI 1 pfile HELLO\r\nUL 1 entry UL\r\n"
    vfs[b"LOCAL/HELLO/HELLO.PF"] = pf
    M.clear()
    mark.clear()
    steps = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: (M.append(mc), r.send(1, 1, b"\x01" + b"10.0.0.7"))),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [
        (lambda r: b"Main: " in strip(r), lambda r, mc: r.send(0, 1, b"hi\r")),
        (lambda r: b"Visit number" in strip(r) and b"> " in strip(r).split(b"Visit number")[-1], lambda r, mc: (mark.append(len(console_text(mc))), mc.keys.extend(F2))),
        (lambda r: mem("view_node") == 1 and mem("vw_pf") == 1, lambda r, mc: mc.keys.extend(b"ABC\r" + F3 + F5)),
        (wait(4000), lambda r, mc: None),
        (lambda r: True, lambda r, mc: (cnt.append((mem("view_lock"), mem("view_chat"))), r.send(0, 1, b"q\r"))),
        (lambda r: b"Bye!" in strip(r) and strip(r).count(b"Main: ") >= 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, steps, vfs=vfs, steps=int(os.environ.get("KSTEPS", 300_000_000)))
    d = strip(relay)
    txt = console_text(mc)[mark[0]:] if mark else ""
    rows = screen_ram(mc).split("\n")
    ok &= check("PFile: finished", done and finished, (done, finished, d[-300:]))
    ok &= check("in a PFile: its output is not on the console, the sysop's keys do not reach it, lock and chat are ignored", "Bye!" not in txt and b"You said" not in d and cnt[-1] == (0, 0), (txt[:100], cnt[-1]))
    ok &= check("in a PFile: the line says so", any("IN A GAME" in r for r in rows[22:]), rows[22:])
    ok &= check("the PFile ended: what comes after it is shown again", "Main: " in txt, txt[-80:])
    return ok


def viewcycle_scenario(prg, fs):
    """F2 cycles through the callers like Alt+Tab: node 1, node 2, then back to the status screen; with nobody on, F2 does nothing;
    a caller hanging up ends the view"""
    print("scenario F2 View: cycling")
    L = sim.read_labels(prg)
    M = []
    mem = lambda name: M[0].mem[L[name]]
    F2 = b"\x89"
    seen = []
    steps = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (M.append(mc), mc.keys.extend(F2))),
        (lambda r: True, lambda r, mc: seen.append(("nobody", mem("view_node")))),
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (lambda r: r.count(3, 2) == 1, lambda r, mc: r.send(1, 2, b"\x01" + b"10.0.0.8")),
        (lambda r: b"\x1b[6n" in r.data_for(2), lambda r, mc: mc.keys.extend(F2)),
        (lambda r: mem("view_node") == 1, lambda r, mc: (seen.append(("first", mem("view_node"))), mc.keys.extend(F2))),
        (lambda r: mem("view_node") == 2, lambda r, mc: (seen.append(("next", mem("view_node"))), mc.keys.extend(F2))),
        (lambda r: mem("view_node") == 0, lambda r, mc: (seen.append(("end", mc.mem[L["kv_last"]] if "kv_last" in L else 24)), mc.keys.extend(F2))),
        (lambda r: mem("view_node") == 1, lambda r, mc: r.send(2, 1)),
        (lambda r: mem("view_node") == 0, stop),
    ]
    mc, done, relay, uci, finished = run(prg, steps, vfs=dict(fs), steps=int(os.environ.get("KSTEPS", 300_000_000)))
    ok = check("finished", done and finished, (done, finished, seen))
    ok &= check("with nobody on, F2 shows nothing", seen[:1] == [("nobody", 0)], seen)
    ok &= check("F2 goes node 1, node 2, and back to the status screen; the next F2 starts again at node 1", [x[:2] for x in seen[1:4]] == [("first", 1), ("next", 2), ("end", 24)] or [x[0] for x in seen[1:4]] == ["first", "next", "end"], seen)
    ok &= check("the caller hung up: the view ended itself", mem("view_node") == 0 and mc.mem[0x0355] == 24)
    return ok


def statusname_scenario(prg, fs):
    """the console's status screen (and WHO) show a handle only after the password was right"""
    print("scenario status: no handle before the password")
    M = []
    seen = []
    c = [0]

    def wait(n):
        k = [0]

        def f(r):
            k[0] += 1
            return k[0] >= n
        return f
    steps = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: (M.append(mc), r.send(1, 1, b"\x01" + b"10.0.0.7"))),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        (lambda r: b"Handle" in r.data_for(1), lambda r, mc: r.send(0, 1, b"bob\r\n")),
        (lambda r: b"Password" in r.data_for(1), lambda r, mc: None),
        (wait(3000), lambda r, mc: seen.append(console_text(mc)[-600:])),
        (lambda r: True, lambda r, mc: r.send(0, 1, b"secret\r\n")),
        (lambda r: b"Welcome, Bob" in r.data_for(1), lambda r, mc: None),
        (wait(3000), lambda r, mc: seen.append(console_text(mc)[-600:])),
        (lambda r: True, stop),
    ]
    mc, done, relay, uci, finished = run(prg, steps, vfs=dict(fs), steps=int(os.environ.get("KSTEPS", 300_000_000)))
    ok = check("finished", done and finished, (done, finished))
    ok &= check("password prompt: the status screen shows no name yet", len(seen) == 2 and "Bob" not in seen[0] and "Logn" in seen[0], seen[:1])
    ok &= check("logged on: it shows Bob", len(seen) == 2 and "Bob" in seen[1], seen[1:])
    return ok


def localmodule_scenario(prg, fs):
    """LOCAL/<module>/MODULE.TXT: its sections replace the same sections of the shipped MODULE.TXT, the others stay"""
    print("scenario LOCAL MODULE.TXT: your own sections in front of the shipped ones")
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    vfs = dict(fs)
    vfs[b"LOCAL/MAIN/MODULE.TXT"] = b"[PROMPT]\n\x19n1Mine> \x19c7\n"
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [(lambda r: b"Mine> " in strip(r), stop)]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs, steps=int(os.environ.get("KSTEPS", 300_000_000)))
    d = strip(relay)
    ok = check("finished", done and finished, (done, finished))
    ok &= check("the prompt is the one of the LOCAL MODULE.TXT", b"Mine> " in d and b"Main: " not in d.split(b"Mine> ")[0][-200:], d[-200:])
    ok &= check("the other sections still come from the shipped one (the logon question)", b"Your Handle: " in d or b"your Handle or" in d, d[-300:])
    return ok


def localmen_scenario(prg, fs):
    """LOCAL/GLOBAL/GLOBAL.MEN: its lines add to the shipped GLOBAL.MEN, redefine a name (even at a higher level) and
    switch one off; the commands it does not mention stay"""
    print("scenario LOCAL GLOBAL.MEN: add XY, redefine PW (level 3), switch WHO off, MR stays")
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    vfs = dict(fs)
    vfs[b"LOCAL/GLOBAL/GLOBAL.MEN"] = b"; mine\r\nXY   0  screen WHO\r\nPW   3  entry PW\r\nWHO  0  off\r\n"
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [
        (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"xy\r")),
        (lambda r: prompts(r) >= 2, lambda r, mc: r.send(0, 1, b"who\r")),
        (lambda r: prompts(r) >= 3, lambda r, mc: r.send(0, 1, b"pw\r")),
        (lambda r: prompts(r) >= 4, lambda r, mc: r.send(0, 1, b"mr\r")),
        (lambda r: prompts(r) >= 5, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs, steps=int(os.environ.get("KSTEPS", 300_000_000)))
    d = strip(relay)
    ok = check("finished", done and finished, (done, finished))
    ok &= check("XY (only in LOCAL) shows the WHO list", d.count(b"Port") >= 1, d[-300:])
    ok &= check("WHO is off: Unknown command (once)", d.count(b"Unknown command") == 1, d.count(b"Unknown command"))
    ok &= check("PW needs level 3 now: the caller (level 1) is not cleared, not unknown", d.count(b"not been cleared to use") == 1, d[-300:])
    ok &= check("MR (not mentioned) still works: no second Unknown command", d.count(b"Unknown command") == 1 and d.count(b"Main: ") - IDN[1] >= 5, d[-200:])
    return ok


def localglobal_scenario(prg, fs):
    """LOCAL/GLOBAL/MODULE.TXT: the sections of the global commands are read from the GLOBAL module (its own sections win over the
    shipped ones); the same section in LOCAL/MAIN (where they were before) is not used any more"""
    print("scenario LOCAL GLOBAL MODULE.TXT: DENIED comes from GLOBAL, not from MAIN")
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    prompts = lambda r: strip(r).count(b"Main: ") - IDN[1]
    vfs = dict(fs)
    vfs[b"LOCAL/GLOBAL/GLOBAL.MEN"] = b"PW   3  entry PW\r\n"
    vfs[b"LOCAL/GLOBAL/MODULE.TXT"] = b"[DENIED]\r\n\x19n1Global says no.\x19n1\x19q1\r\n"
    vfs[b"LOCAL/MAIN/MODULE.TXT"] = b"[DENIED]\r\n\x19n1Main says no.\x19n1\x19q1\r\n"
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [
        (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"pw\r")),
        (lambda r: b"Global says no." in strip(r), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs, steps=int(os.environ.get("KSTEPS", 300_000_000)))
    d = strip(relay)
    ok = check("finished", done and finished, (done, finished))
    ok &= check("the refusal is the DENIED of LOCAL/GLOBAL", b"Global says no." in d, d[-200:])
    ok &= check("the DENIED of LOCAL/MAIN is not shown (the section moved)", b"Main says no." not in d, d[-200:])
    ok &= check("the shipped wording is not shown either", b"not been cleared to use" not in d, d[-200:])
    return ok


def showown_pet_scenario(prg, fs):
    """SHOWOWN for a PETSCII caller: his own clear screen ($93, no ANSI), the prompt is all lower case (readable in either
    character set) and the character set is left alone until he answers no: only then lower case ($0E)"""
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-I", os.path.join(ROOT, "sdk"), "-o", os.path.join(ROOT, "build", "SHOWOWN.PF"),
                           os.path.join(ROOT, "tests", "showown.asm")], stdout=subprocess.DEVNULL)
    pf = open(os.path.join(ROOT, "build", "SHOWOWN.PF"), "rb").read()
    print("scenario SHOWOWN, PETSCII caller")
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"RI 1 pfile SHOWOWN\r\nUL 1 entry UL\r\n"
    d0 = b"LOCAL/SHOWOWN/"
    vfs[d0 + b"SHOWOWN.PF"] = pf
    vfs[d0 + b"PETS.LST"] = b"ONE\r\n"
    vfs[d0 + b"PETSCII/ONE.P40"] = b"<<ONE>>"
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    ask = pet(b"would you like to see another")
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x00" + b"10.0.0.7")),
        (lambda r: b"PRESS BACKSPACE" in r.data_for(1), lambda r, mc: r.send(0, 1, b"\x14")),
        (lambda r: b"40 OR 80" in r.data_for(1), lambda r, mc: r.send(0, 1, b"4")),
    ] + login(1, b"Boss", pet) + [
        (lambda r: r.data_for(1).count(pet(b"Main")) >= 1, lambda r, mc: r.send(0, 1, b"ri\r")),
        (lambda r: ask in r.data_for(1), lambda r, mc: r.send(0, 1, b"n")),
        (lambda r: r.data_for(1).count(pet(b"Main")) >= 3, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = relay.data_for(1)
    ok = check("finished", done and finished, d[-300:])
    i = d.find(b"<<ONE>>"); j = d.find(ask, i)
    ok &= check("the picture, then the prompt", 0 < i < j, (i, j))
    ok &= check("PETSCII clear screen before the picture, no ANSI escape", b"\x93" in d[:i] and b"\x1b[2J" not in d[d.find(b"RI") if b"RI" in d else 0:], d[max(0, i - 40):i])
    ok &= check("the prompt is all lower case", pet(b"Would you like") not in d and j > 0)
    ok &= check("the character set is not switched between the picture and the prompt", b"\x0e" not in d[i:j], d[i:j])
    ok &= check("answering no switches to lower case ($0E)", b"\x0e" in d[j:], d[j:][:60])
    return ok


def maintop_scenario(prg, fs):
    """MAIN: a screen shown when the caller arrives at the main menu (after the logon) and when he comes back to it
    from a PFile, before the prompt; not after an empty line or an ordinary command such as WHO"""
    print("scenario MAIN: shown on arriving at the main menu and on coming back from a PFile")
    subprocess.check_call(["64tass", "-b", "-C", "-B", "-o", os.path.join(ROOT, "build", "HELLO.PF"),
                           os.path.join(ROOT, "examples", "hello.asm")], stdout=subprocess.DEVNULL)
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"HI 1 pfile HELLO\r\nUL 1 entry UL\r\n"
    vfs[b"LOCAL/HELLO/HELLO.PF"] = open(os.path.join(ROOT, "build", "HELLO.PF"), "rb").read()
    vfs[b"LOCAL/MAIN/MAIN.ASC"] = b"<<TOP>>\r\n"
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    tops = lambda r: strip(r).count(b"<<TOP>>")
    prompts = lambda r: strip(r).count(b"Main: ")
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [
        (lambda r: prompts(r) >= 1, lambda r, mc: r.send(0, 1, b"\r")),
        (lambda r: prompts(r) >= 2, lambda r, mc: r.send(0, 1, b"who\r")),
        (lambda r: prompts(r) >= 3, lambda r, mc: r.send(0, 1, b"hi\r")),
        (lambda r: b"Visit number" in strip(r) and b"> " in strip(r).split(b"Visit number")[-1], lambda r, mc: r.send(0, 1, b"q\r")),
        (lambda r: b"Bye!" in strip(r) and prompts(r) >= 4, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs, steps=int(os.environ.get("KSTEPS", 300_000_000)))
    d = strip(relay)
    ok = check("finished", done and finished, d[-300:])
    ok &= check("shown after the logon, before the first prompt", d.find(b"<<TOP>>") != -1 and d.find(b"<<TOP>>") < d.find(b"Main: "), d[-200:])
    ok &= check("not shown after an empty line or WHO; shown again when the PFile ended (2 in all)", d.count(b"<<TOP>>") == 2 and d.rfind(b"<<TOP>>") > d.find(b"Bye!"), d.count(b"<<TOP>>"))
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
        (lambda r: pl(r).count(b"global commands? (Y/n)") >= 1, lambda r, mc: r.send(0, 1, b"\r")),
        (lambda r: pl(r).count(b"Global Commands") == 1 and pl(r).count(b"Main: ") >= 3, lambda r, mc: r.send(0, 1, b"\r\n")),
        (lambda r: pl(r).count(b"Main: ") >= 4, lambda r, mc: r.send(0, 1, b"helx\x7fp\r")),
        (lambda r: len(re.findall(rb"Help(?:/\w+)?: ", pl(r))) >= 1, lambda r, mc: r.send(0, 1, b"\r")),  # plain HELP shows the MENU topic, then the Help: prompt; Enter leaves it
        (lambda r: pl(r).count(b"Main: ") >= 5, lambda r, mc: r.send(0, 1, b"who\r")),
        (lambda r: pl(r).count(b"Main: ") >= 6, lambda r, mc: r.send(0, 1, b"o\r")),
        (lambda r: b"Are you sure" in r.data_for(1), lambda r, mc: (CAP.append(console_text(mc)), r.send(0, 1, b"x"))),
        (lambda r: pl(r).count(b"Main: ") >= 7, lambda r, mc: r.send(0, 1, b"o\r")),
        (lambda r: r.data_for(1).count(b"Are you sure") == 2, lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: r.count(2, 1) == 1 and r.count(3, 1) == 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs)
    d = relay.data_for(1)
    open(os.path.join(os.environ.get("TEMP", "/tmp"), "scenA.bin"), "wb").write(d)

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
    ok &= check("? and help show the main menu with the question, Y adds the global commands (once)", plain.count(b"Main Menu") == 1 and plain.count(b"Global Commands") == 1 and b"Show this menu" not in plain and b"Log off" in plain)
    ok &= check("a level 1 caller sees UL in the menus but not EA", b"User list" in plain and b"Edit acct" not in plain)
    ok &= check("Enter shows the prompt again (CR does, the LF after it does not)", plain.count(b"Main: ") == 7 and plain.count(b"Unknown command") == 1, (plain.count(b"Main: "), plain.count(b"Unknown command")))
    ok &= check("ANSI caller: the ANSI logon banner comes after the terminal notice and before the Handle prompt", 0 < plain.find(b"ANSI terminal detected.") < plain.find(b"A multinode BBS for the Commodore 64 Ultimate.") < plain.find(b"Handle"))
    ok &= check("log on asks for the handle then the password, which shows as stars", plain.find(b"Handle") < plain.find(b"Password") < plain.find(b"Welcome, Bob!") and b"secret" not in plain and b"******" in plain and b"Bob" in plain)
    ok &= check("Backspace edits the line (help typed as hel DEL p): plain HELP shows its own topic, not the menu", b"HELP: how it works" in plain and plain.count(b"Main Menu") == 1)
    ok &= check("WHO lists the ports with the caller and the logon time", b"Port" in plain and b"Local Sysop Port" in plain and b"Idle" in plain and re.search(rb"1\s+Bob\s+(\d\d:\d\d|--:--)\s+Main", plain) is not None, plain[plain.find(b"Port")-5:plain.find(b"Port")+300])
    ok &= check("the sysop console shows the logged on handle and the module next to the node number", bool(CAP) and re.search(r"1\x05 Bob\s+Main", CAP[0]) is not None, CAP[:1])
    ok &= check("O asks Are you sure?: n returns to the prompt, y logs off", plain.count(b"Are you sure") == 2 and b"(y/N)" in plain and plain.count(b"No") >= 1 and plain.count(b"Yes") == 2)
    ok &= check("Q: goodbye, hang up, ready again", b"Goodbye, Bob" in plain and relay.count(2, 1) == 1 and relay.count(3, 1) == 2)
    opens = [o for o in mc.file_opens if o.startswith(b"SYSTEM/") and not o.endswith((b".OVL", b".LST"))]      # the screens (the settings and the user table are read too)
    ok &= check("cached bundles read once, the terminal notices come from the cache, the logon banner is read from LOGON.ASC (or an override)", all(opens.count(b) == 1 for b in BUNDLES) and all(o in BUNDLES or o.endswith((b".ANS", b".P40", b".P80", b"LOGON.ASC", b"WELCOME.ASC", b".MEN", b"PALETTE.TXT")) or o.startswith(b"SYSTEM/HELP/") for o in opens), str(opens))
    ok &= check("a missing override is probed once and remembered (the REU cache)", tries(uci, b"MAIN.ANS") >= 1 and tries(uci, b"PROMPT.ANS") == 1, str(opens))

    ok &= check("the module bundles were read before the first caller (preload)", [o for o in mc.file_opens if o.startswith(b"SYSTEM/") and not o.endswith(b".OVL")][:3] == [P("MODULE.TXT", m) for m in ("TERMTYPE", "MAIN", "LOGOFF")], str(mc.file_opens))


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
        (lambda r: b"global commands? (Y/n)" in r.data_for(1), lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: b"Log off (O" in r.data_for(1), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs)
    d = relay.data_for(1)
    body = d.split(b"40 OR 80 COLUMNS (4/8)? ", 1)[-1]
    ok &= check("finished", done and finished, f"done={done} script={finished} {d[-120:]}")
    ok &= check("ASCII detected message shown before the columns question", 0 < d.find(b"ASCII terminal detected.") < d.find(b"40 OR 80"))
    ok &= check("ASCII: plain letters, no escapes, no $93", b"\x1b" not in body and b"\x93" not in body and b"Welcome, Bob!" in body)
    ok &= check("ASCII caller gets the ASCII banner before the Handle prompt", 0 < d.find(b"A multinode BBS for the Commodore 64 Ultimate.") < d.find(b"Handle"))
    ok &= check("80 columns: long lines allowed", max(len(l) for l in body.split(b"\r\n")) > 39, [len(l) for l in body.split(b"\r\n")])
    ok &= check("80 columns: no line over 79 (the form feed that clears the screen does not count)", max(len(l.replace(b"\x0c", b"")) for l in body.split(b"\r\n")) <= 79)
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

    print("scenario CC: Bob and Amy join the conference and chat; Bob leaves")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + login(2, b"amy") + [
        (lambda r: seen(1, b"Main: ")(r) and seen(2, b"Main: ")(r), lambda r, mc: r.send(0, 1, b"conf\r")),
        (seen(1, b"/Q leaves"), lambda r, mc: r.send(0, 2, b"j\r")),
        (lambda r: seen(2, b"/Q leaves")(r) and seen(1, b"Amy joined")(r), lambda r, mc: r.send(0, 1, b"hello amy\r")),
        (seen(2, b"Bob: hello amy"), lambda r, mc: r.send(0, 2, b"hi bob\r")),
        (seen(1, b"Amy: hi bob"), lambda r, mc: r.send(0, 1, b"/q\r")),
        (lambda r: seen(2, b"Bob left")(r) and seen(1, b"Main: ", 2)(r), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=150_000_000, vfs=fs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CC finished", done and finished, f"done={done} script={finished} d1={d1[-200:]} d2={d2[-200:]}")
    ok &= check("CC: the others are told who joins and leaves", b"Amy joined" in d1 and b"Bob left" in d2, (d1[-200:], d2[-200:]))
    ok &= check("CC: lines arrive as Name: text", b"Bob: hello amy" in d2 and b"Amy: hi bob" in d1)

    print("scenario CONF: rooms: /L, /R, lines stay in their room, /R back to the lobby")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + login(2, b"amy") + [
        (lambda r: seen(1, b"Main: ")(r) and seen(2, b"Main: ")(r), lambda r, mc: r.send(0, 1, b"j\r")),
        (seen(1, b"You're here alone."), lambda r, mc: r.send(0, 2, b"j\r")),
        (lambda r: seen(2, b"Here: ")(r) and seen(1, b"Amy joined")(r), lambda r, mc: r.send(0, 2, b"/l\r")),
        (seen(2, b"(room is empty)", 2), lambda r, mc: r.send(0, 1, b"/r 1\r")),
        (lambda r: seen(1, b"conference room 1, General chat.")(r) and seen(2, b"Bob left")(r), lambda r, mc: r.send(0, 2, b"nobody hears this\r")),
        (lambda r: seen(2, b"nobody hears this\r\n")(r), lambda r, mc: r.send(0, 1, b"/r 1\r")),
        (seen(1, b"already in that room"), lambda r, mc: r.send(0, 1, b"/r 9\r")),
        (seen(1, b"no such room"), lambda r, mc: r.send(0, 1, b"/zap\r")),
        (seen(1, b"Unknown command"), lambda r, mc: r.send(0, 1, b"/r 0\r")),
        (lambda r: seen(1, b"conference room 0, Lobby.")(r) and seen(2, b"Bob joined")(r), lambda r, mc: r.send(0, 1, b"back together\r")),
        (seen(2, b"Bob: back together"), lambda r, mc: r.send(0, 2, b"/q\r")),
        (seen(2, b"Main: ", 2), lambda r, mc: r.send(0, 1, b"/q\r")),
        (seen(1, b"Main: ", 2), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=fs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CONF finished", done and finished, f"done={done} script={finished} d1={d1[-300:]} d2={d2[-300:]}")
    ok &= check("CONF: joining shows the room, who is there, the welcome and the entered notice", b"conference room 0, Lobby." in d1 and b"Welcome to the conference!" in d1 and b"has entered (" in d1, d1[:600])
    ok &= check("CONF: /L lists the lobby and the sysop's rooms with the callers", b"Room 0" in d2 and b"Room 1  General chat" in d2 and b"Room 2  Off topic" in d2 and b"(port 1)" in d2 and b"(port 2)" in d2, d2[-500:])
    ok &= check("CONF: moving out of the lobby says so, and the old room is told", b"You are now leaving the lobby." in d1 and b"Bob left" in d2, d1[-300:])
    ok &= check("CONF: a line in another room is not heard", b"nobody hears this" not in d1, d1[-300:])
    ok &= check("CONF: the same room, a missing room and an unknown command are refused", b"already in that room" in d1 and b"no such room" in d1 and b"Unknown command" in d1)
    ok &= check("CONF: /R alone returns to the lobby, the room hears it, and lines flow again", d2.count(b"Bob joined") >= 1 and b"Bob: back together" in d2, d2[-300:])

    print("scenario CONF2: - whisper, + address, ! yell, = action, /WH, /OLM")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + login(2, b"amy") + [
        (lambda r: seen(1, b"Main: ")(r) and seen(2, b"Main: ")(r), lambda r, mc: r.send(0, 1, b"j\r")),
        (seen(1, b"You're here alone."), lambda r, mc: r.send(0, 2, b"j\r")),
        (lambda r: seen(2, b"Here: ")(r) and seen(1, b"Amy joined")(r), lambda r, mc: r.send(0, 1, b"-amy psst\r")),
        (seen(2, b"Bob whispers: psst"), lambda r, mc: r.send(0, 1, b"+2 hello there\r")),
        (seen(2, b"Bob (to Amy): hello there"), lambda r, mc: r.send(0, 1, b"!look at this\r")),
        (seen(2, b"Bob yells: look at this"), lambda r, mc: r.send(0, 1, b"=waves\r")),
        (seen(2, b"*** Bob waves"), lambda r, mc: r.send(0, 1, b"-zed nobody\r")),
        (seen(1, b"No caller of that name or port is available."), lambda r, mc: r.send(0, 1, b"-amy\r")),
        (seen(1, b"There is nothing to send."), lambda r, mc: r.send(0, 1, b"/wh\r")),
        (seen(1, b"Port Handle"), lambda r, mc: r.send(0, 1, b"still here\r")),
        (seen(2, b"Bob: still here"), lambda r, mc: r.send(0, 2, b"/q\r")),
        (lambda r: seen(2, b"Main: ", 2)(r) and seen(1, b"Amy left")(r), lambda r, mc: r.send(0, 1, b"/olm amy ping\r")),
        (lambda r: seen(1, b"Message sent to Amy.")(r) and seen(2, b"Message from Bob at")(r) and seen(2, b"ping")(r), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=fs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CONF2 finished", done and finished, f"done={done} script={finished} d1={d1[-400:]} d2={d2[-300:]}")
    ok &= check("CONF2: whisper, address, yell and action reach Amy in their forms", b"Bob whispers: psst" in d2 and b"Bob (to Amy): hello there" in d2 and b"Bob yells: look at this" in d2 and b"*** Bob waves" in d2, d2[-500:])
    ok &= check("CONF2: the sender is not shown the others' forms, a missing name and no text are refused", b"whispers" not in d1 and b"No caller of that name or port is available." in d1 and b"There is nothing to send." in d1, d1[-500:])
    ok &= check("CONF2: /WH shows the WHO list and the conference goes on", b"Port Handle" in d1 and b"Bob: still here" in d2, d1[-500:])
    ok &= check("CONF2: /OLM reaches Amy at her prompt (she left the conference) and Bob is told", b"Message sent to Amy." in d1 and b"Message from Bob at" in d2 and b"ping" in d2, (d1[-300:], d2[-300:]))

    print("scenario CONF3: /MU and /HI")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + login(2, b"amy") + [
        (lambda r: seen(1, b"Main: ")(r) and seen(2, b"Main: ")(r), lambda r, mc: r.send(0, 1, b"j\r")),
        (seen(1, b"You're here alone."), lambda r, mc: r.send(0, 2, b"j\r")),
        (lambda r: seen(2, b"Here: ")(r) and seen(1, b"Amy joined")(r), lambda r, mc: r.send(0, 2, b"/mu bob\r")),
        (seen(2, b"Muffled Bob."), lambda r, mc: r.send(0, 1, b"muffled text\r")),
        (seen(1, b"muffled text\r\n"), lambda r, mc: r.send(0, 1, b"-amy whisper\r")),
        (seen(1, b"-amy whisper\r\n"), lambda r, mc: r.send(0, 2, b"mark1\r")),
        (seen(1, b"Amy: mark1"), lambda r, mc: r.send(0, 2, b"/mu bob\r")),
        (seen(2, b"Unmuffled Bob."), lambda r, mc: r.send(0, 1, b"heard text\r")),
        (seen(2, b"Bob: heard text"), lambda r, mc: r.send(0, 1, b"/hi amy\r")),
        (seen(1, b"Hidden from Amy."), lambda r, mc: r.send(0, 1, b"hidden text\r")),
        (seen(1, b"hidden text\r\n"), lambda r, mc: r.send(0, 2, b"mark2\r")),
        (seen(1, b"Amy: mark2"), lambda r, mc: r.send(0, 1, b"/hi amy\r")),
        (seen(1, b"No longer hidden from Amy."), lambda r, mc: r.send(0, 1, b"visible again\r")),
        (seen(2, b"Bob: visible again"), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=fs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CONF3 finished", done and finished, f"done={done} script={finished} d1={d1[-300:]} d2={d2[-300:]}")
    ok &= check("CONF3: a muffled caller is not heard (lines and whispers), and is heard again after the second /MU", b"muffled text" not in d2 and b"Bob whispers" not in d2 and b"Bob: heard text" in d2, d2[-500:])
    ok &= check("CONF3: a caller hidden from someone is not heard by them, and is again after the second /HI", b"hidden text" not in d2 and b"Bob: visible again" in d2, d2[-500:])

    print("scenario CONF4: CC, the private chat")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + login(2, b"amy") + [
        (lambda r: seen(1, b"Main: ")(r) and seen(2, b"Main: ")(r), lambda r, mc: r.send(0, 2, b"cc zed\r")),
        (seen(2, b"Not available."), lambda r, mc: r.send(0, 2, b"cc\r")),
        (seen(2, b"CC name [reason]"), lambda r, mc: r.send(0, 2, b"cc bob play?\r")),
        (seen(2, b"Paging Bob... /Q cancels."), lambda r, mc: None),
        (lambda r: seen(1, b"play? - type CC Amy")(r) and seen(1, b"Enter to continue")(r), lambda r, mc: r.send(0, 1, b"\r")),
        (seen(1, b"Main: ", 2), lambda r, mc: r.send(0, 1, b"cc amy\r")),
        (seen(1, b"You are in a private chat with Amy."), lambda r, mc: None),
        (seen(2, b"*** Bob joined."), lambda r, mc: r.send(0, 2, b"hello bob\r")),
        (seen(1, b"Amy: hello bob"), lambda r, mc: r.send(0, 1, b"/w\r")),
        (seen(1, b"Here: Bob, Amy"), lambda r, mc: r.send(0, 1, b"/q\r")),
        (lambda r: seen(1, b"Main: ", 2)(r) and seen(2, b"*** Bob left.")(r), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=fs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CONF4 finished", done and finished, f"done={done} script={finished} d1={d1[-400:]} d2={d2[-400:]}")
    ok &= check("CONF4: the page reaches Bob as a message, CC name answers it, the pair talks and /Q ends it", b"play? - type CC Amy" in d1 and b"Amy: hello bob" in d1 and b"*** Bob left." in d2, (d1[-300:], d2[-300:]))

    print("scenario CONF5: private rooms")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + login(2, b"amy") + [
        (lambda r: seen(1, b"Main: ")(r) and seen(2, b"Main: ")(r), lambda r, mc: r.send(0, 1, b"j\r")),
        (seen(1, b"You're here alone."), lambda r, mc: r.send(0, 2, b"j\r")),
        (lambda r: seen(2, b"Here: ")(r) and seen(1, b"Amy joined")(r), lambda r, mc: r.send(0, 2, b"/r\r")),
        (seen(2, b"You're in the private room #5. The topic here is <none>."), lambda r, mc: r.send(0, 1, b"/r 5\r")),
        (seen(1, b"Not available."), lambda r, mc: r.send(0, 2, b"/in bob\r")),
        (seen(2, b"Bob has been INVITED."), lambda r, mc: r.send(0, 1, b"/r 5\r")),
        (lambda r: seen(1, b"You're in the private room #5.")(r) and seen(2, b"*** Bob joined.")(r), lambda r, mc: r.send(0, 2, b"/xr 1 Chess\r")),
        (seen(2, b"Topic......... Chess"), lambda r, mc: r.send(0, 1, b"hi room\r")),
        (seen(2, b"Bob: hi room"), lambda r, mc: r.send(0, 2, b"/l\r")),
        (seen(2, b"Room 5  Private room  Topic: Chess"), lambda r, mc: r.send(0, 2, b"/un bob\r")),
        (lambda r: seen(2, b"Bob is no longer invited.")(r) and seen(1, b"You were removed from the room.")(r), lambda r, mc: r.send(0, 1, b"/r 5\r")),
        (seen(1, b"Not available.", 2), lambda r, mc: r.send(0, 2, b"/pe\r")),
        (seen(2, b"Not available."), lambda r, mc: r.send(0, 2, b"/r\r")),
        (seen(2, b"You're in conference room 0, Lobby."), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=fs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CONF5 finished", done and finished, f"done={done} script={finished} d1={d1[-500:]} d2={d2[-500:]}")
    ok &= check("CONF5: a private room is made by /R, refuses the uninvited, takes the invited, shows in /L, and /UN removes", b"has been INVITED" in d2 and b"Room 5  Private room" in d2, (d1[-300:], d2[-300:]))

    print("scenario CONF6: /X, the caller's own preferences")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + login(2, b"amy") + [
        (lambda r: seen(1, b"Main: ")(r) and seen(2, b"Main: ")(r), lambda r, mc: r.send(0, 2, b"j\r")),
        (seen(2, b"You're here alone."), lambda r, mc: r.send(0, 2, b"/x\r")),
        (seen(2, b"Join and leave notices: shown."), lambda r, mc: r.send(0, 2, b"/x j\r")),
        (seen(2, b"Join and leave notices: hidden."), lambda r, mc: r.send(0, 1, b"j\r")),
        (lambda r: seen(1, b"Here: ")(r) or seen(1, b"You're here"), lambda r, mc: r.send(0, 1, b"hi amy\r")),
        (seen(2, b"Bob: hi amy"), lambda r, mc: r.send(0, 2, b"/x j\r")),
        (seen(2, b"Join and leave notices: shown."), lambda r, mc: r.send(0, 2, b"/x n\r")),
        (seen(2, b"Real names in private rooms: your handle."), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=fs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CONF6 finished", done and finished, f"done={done} script={finished} d1={d1[-400:]} d2={d2[-400:]}")
    ok &= check("CONF6: /X J hides the join notice, /X J again shows it, /X N chooses the handle", b"Bob joined" not in d2 and b"Bob: hi amy" in d2, d2[-500:])

    print("scenario CONF7: /XR, the room preferences")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + login(2, b"amy") + [
        (lambda r: seen(1, b"Main: ")(r) and seen(2, b"Main: ")(r), lambda r, mc: r.send(0, 1, b"j\r")),
        (seen(1, b"You're here alone."), lambda r, mc: r.send(0, 2, b"j\r")),
        (lambda r: seen(2, b"Here: ")(r) and seen(1, b"Amy joined")(r), lambda r, mc: r.send(0, 2, b"/r\r")),
        (seen(2, b"You're in the private room #5."), lambda r, mc: r.send(0, 2, b"/xr\r")),
        (seen(2, b"Access........ 0-3"), lambda r, mc: r.send(0, 2, b"/xr 6 3\r")),
        (seen(2, b"Access........ 3-3"), lambda r, mc: r.send(0, 2, b"/xr 10\r")),
        (seen(2, b"Public room.. Yes"), lambda r, mc: r.send(0, 1, b"/r 5\r")),
        (seen(1, b"Not available."), lambda r, mc: r.send(0, 2, b"/xr 6 0\r")),
        (seen(2, b"Access........ 0-3", 2), lambda r, mc: r.send(0, 1, b"/r 5\r")),
        (lambda r: seen(1, b"You're in the private room #5.")(r) and seen(2, b"*** Bob joined.")(r), lambda r, mc: r.send(0, 2, b"/xr 12 1\r")),
        (seen(2, b"Capacity..... 1"), lambda r, mc: r.send(0, 1, b"/r 0\r")),
        (seen(1, b"You're in conference room 0, Lobby."), lambda r, mc: r.send(0, 1, b"/r 5\r")),
        (seen(1, b"Not available.", 2), lambda r, mc: r.send(0, 2, b"/xr 12 0\r")),
        (seen(2, b"Capacity..... 0", 5), lambda r, mc: r.send(0, 2, b"/xr 7\r")),
        (seen(2, b"Doors......... Closed"), lambda r, mc: r.send(0, 1, b"/r 5\r")),
        (seen(1, b"Not available.", 3), lambda r, mc: r.send(0, 2, b"/xr 7\r")),
        (seen(2, b"Doors......... Open", 7), lambda r, mc: r.send(0, 2, b"/xr 9\r")),
        (seen(2, b"Show on /L.... Yes"), lambda r, mc: r.send(0, 1, b"/l\r")),
        (seen(1, b"Room 5  Private room"), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=fs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CONF7 finished", done and finished, f"done={done} script={finished} d1={d1[-500:]} d2={d2[-500:]}")
    ok &= check("CONF7: /XR sets access, public, capacity, doors and show-on-/L, and the room enforces them", b"Show on /L.... Yes" in d2 and b"Room 5  Private room" in d1, (d1[-300:], d2[-300:]))

    print("scenario CONF8: /IN of an account that is not logged on")
    script = [
        (lambda r: r.count(3, 2) == 1, lambda r, mc: r.send(1, 2, b"\x01" + b"10.0.0.2")),
        (probed(2), lambda r, mc: r.send(0, 2, ANSI_REPLY)),
    ] + login(2, b"amy") + [
        (seen(2, b"Main: "), lambda r, mc: r.send(0, 2, b"j\r")),
        (seen(2, b"You're here alone."), lambda r, mc: r.send(0, 2, b"/r\r")),
        (seen(2, b"You're in the private room #5."), lambda r, mc: r.send(0, 2, b"/in zed\r")),
        (seen(2, b"No caller of that name or port is available."), lambda r, mc: r.send(0, 2, b"/in bob\r")),
        (seen(2, b"Bob has been INVITED."), lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.1")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"bob") + [
        (seen(1, b"Main: "), lambda r, mc: r.send(0, 1, b"j\r")),
        (seen(1, b"You're here alone."), lambda r, mc: r.send(0, 1, b"/r 5\r")),
        (seen(1, b"You're in the private room #5."), lambda r, mc: r.send(0, 2, b"/un bob\r")),
        (seen(2, b"Bob is no longer invited."), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=fs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CONF8 finished", done and finished, f"done={done} script={finished} d1={d1[-500:]} d2={d2[-500:]}")
    ok &= check("CONF8: an account that is not logged on is invited by name, enters the room later, and an unknown name is refused", b"Bob has been INVITED." in d2 and b"You're in the private room #5." in d1, (d1[-300:], d2[-300:]))

    print("scenario CONF9: /XR 11 chaos and 16 the entry message")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + login(2, b"amy") + [
        (lambda r: seen(1, b"Main: ")(r) and seen(2, b"Main: ")(r), lambda r, mc: r.send(0, 1, b"j\r")),
        (seen(1, b"You're here alone."), lambda r, mc: r.send(0, 2, b"j\r")),
        (lambda r: seen(2, b"Here: ")(r) and seen(1, b"Amy joined")(r), lambda r, mc: r.send(0, 2, b"/r\r")),
        (seen(2, b"You're in the private room #5."), lambda r, mc: r.send(0, 2, b"/xr 10\r")),
        (seen(2, b"Public room.. Yes"), lambda r, mc: r.send(0, 2, b"/xr 16 Welcome aboard\r")),
        (seen(2, b"Entry msg.... Welcome aboard"), lambda r, mc: r.send(0, 2, b"/xr 11\r")),
        (seen(2, b"Chaos....... Yes"), lambda r, mc: r.send(0, 1, b"/r 5\r")),
        (lambda r: seen(1, b"You're in the private room #5.")(r) and seen(1, b"Welcome aboard")(r), lambda r, mc: r.send(0, 2, b"hi chaos\r")),
        (seen(1, b"?: hi chaos"), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=fs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CONF9 finished", done and finished, f"done={done} script={finished} d1={d1[-500:]} d2={d2[-500:]}")
    ok &= check("CONF9: the entry message is shown to a caller who moves in, and chaos shows lines without names", b"Welcome aboard" in d1 and b"Amy: hi chaos" not in d1, (d1[-300:], d2[-300:]))

    print("scenario CONF10: /XR 13, the lurk timeout")
    script = [
        (lambda r: r.count(3, 2) == 1, lambda r, mc: r.send(1, 2, b"\x01" + b"10.0.0.2")),
        (probed(2), lambda r, mc: r.send(0, 2, ANSI_REPLY)),
    ] + login(2, b"amy") + [
        (seen(2, b"Main: "), lambda r, mc: r.send(0, 2, b"j\r")),
        (seen(2, b"You're here alone."), lambda r, mc: r.send(0, 2, b"/r\r")),
        (seen(2, b"You're in the private room #5."), lambda r, mc: r.send(0, 2, b"/xr 13 1\r")),
        (seen(2, b"Lurk (min).. 01"), lambda r, mc: None),
        (seen(2, b"You're in conference room 0, Lobby.", 2), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=900_000_000, vfs=fs)
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CONF10 finished", done and finished, f"done={done} script={finished} d2={d2[-600:]}")
    ok &= check("CONF10: a caller who types nothing in a room with a lurk timeout is moved to the lobby", d2.count(b"You're in conference room 0, Lobby.") >= 2, d2[-400:])

    print("scenario CONF11: /? and /XR 17, the exit message")
    script = [
        (lambda r: r.count(3, 2) == 1, lambda r, mc: r.send(1, 2, b"\x01" + b"10.0.0.2")),
        (probed(2), lambda r, mc: r.send(0, 2, ANSI_REPLY)),
    ] + login(2, b"amy") + [
        (seen(2, b"Main: "), lambda r, mc: r.send(0, 2, b"j\r")),
        (seen(2, b"You're here alone."), lambda r, mc: r.send(0, 2, b"/?\r")),
        (seen(2, b"Conference commands"), lambda r, mc: r.send(0, 2, b"/r\r")),
        (seen(2, b"You're in the private room #5."), lambda r, mc: r.send(0, 2, b"/xr 17 Bye now\r")),
        (seen(2, b"Exit msg..... Bye now"), lambda r, mc: r.send(0, 2, b"/r\r")),
        (seen(2, b"Bye now", 2), lambda r, mc: None),
        (seen(2, b"You're in conference room 0, Lobby.", 2), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=fs)
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("CONF11 finished", done and finished, f"done={done} script={finished} d2={d2[-600:]}")
    ok &= check("CONF11: /? lists the commands, and leaving a room with an exit message shows it", b"Conference commands" in d2 and d2.count(b"Bye now") >= 2, d2[-400:])

    print("scenario LC: Last Callers")
    vfs = dict(fs)
    vfs[b"SYSTEM/LOGON/LASTCALL.ANS"] = b"<<LCART>>\r\n"
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + login(2, b"amy") + [
        (lambda r: seen(1, b"Main: ")(r) and seen(2, b"Main: ")(r), lambda r, mc: r.send(0, 2, b"lc\r")),
        (seen(2, b"<<LCART>>"), lambda r, mc: None),
        (seen(2, b"Main: ", 2), lambda r, mc: r.send(0, 1, b"o\r")),
        (seen(1, b"Are you sure"), lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: r.count(2, 1) == 1, lambda r, mc: r.send(0, 2, b"lc\r")),
        (seen(2, b"Main: ", 3), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=vfs)
    d2 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(2))
    ok &= check("LC finished", done and finished, f"done={done} script={finished} d2={d2[-700:]}")
    first, _, second = d2.partition(b"<<LCART>>")[2].partition(b"<<LCART>>")
    ok &= check("LC: LASTCALL.ANS replaces the heading", d2.count(b"<<LCART>>") == 2 and b"Handle           From" not in d2, d2[-300:])
    ok &= check("LC: both callers listed, newest first, online now", first.find(b"Amy") < first.find(b"Bob") and first.count(b"online now") == 2, first[-400:])
    ok &= check("LC: after bob logged off his call has its minutes, amy is still on", second.count(b"online now") == 1 and b"under 1 min" in second, second[-400:])

    print("scenario LC2: {#1 LC} in WELCOME.ASC")
    vfs = dict(fs)
    vfs[b"SYSTEM/LOGON/WELCOME.ASC"] = b"\\+ Hello {v1}!\\n1{#1 LC}After the list\\n1"
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: (r.send(1, 1, b"\x01" + b"10.0.0.1"), r.send(1, 2, b"\x01" + b"10.0.0.2"))),
        (lambda r: probed(1)(r) and probed(2)(r), lambda r, mc: (r.send(0, 1, ANSI_REPLY), r.send(0, 2, ANSI_REPLY))),
    ] + login(1, b"bob") + [
        (seen(1, b"Main: "), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, steps=250_000_000, vfs=vfs)
    d1 = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    ok &= check("LC2 finished", done and finished, f"done={done} script={finished} d1={d1[-500:]}")
    ok &= check("LC2: the list comes inside the screen, the screen goes on after it, then the prompt", 0 < d1.find(b"Hello Bob!") < d1.find(b"online now") < d1.find(b"After the list") < d1.rfind(b"Main: "), d1[-500:])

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
    tb = fs2[P("MODULE.TXT", "TERMTYPE")]
    i = tb.index(b"[ANSI]"); j = tb.index(b"[ASCII]")
    fs2[P("MODULE.TXT", "TERMTYPE")] = tb[:i] + b"[ANSI]\nSysop says: hello ANSI caller\n\n" + tb[j:]
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.4")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [
        (lambda r: b"Welcome, Bob!" in r.data_for(1), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs2)
    d = relay.data_for(1)
    ok &= check("the edited [ANSI] section of TERMTYPE/MODULE.TXT is what the caller sees", done and finished and b"Sysop says: hello ANSI caller" in d and b"ANSI terminal detected" not in d, d[:120])
    fs3 = dict(fs)
    tb = fs3[P("MODULE.TXT", "TERMTYPE")]
    i = tb.index(b"[ASCII]"); j = tb.index(b"[CGFX]")
    fs3[P("MODULE.TXT", "TERMTYPE")] = tb[:i] + tb[j:]
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x00" + b"10.0.0.4")),
        (lambda r: b"PRESS BACKSPACE" in r.data_for(1), lambda r, mc: r.send(0, 1, b"\x08")),
        (lambda r: b"40 OR 80" in r.data_for(1), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs3)
    d = relay.data_for(1)
    ok &= check("missing [ASCII] section: no error text, the columns question still comes", done and finished and b"MISSING" not in d and b"40 OR 80" in d, d[-80:])
    print("scenario F: ANSI override WELCOME.ANS is shown raw; the terminal notices are cached")
    fs4 = dict(fs)
    fs4[P("WELCOME.ANS", "LOGON")] = b"\x1b[1;31m\xdb\xb2RAW \x19n1end\r\n"
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.4")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1) + [
        (lambda r: b"RAW" in r.data_for(1), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs4)
    d = relay.data_for(1)
    ok &= check("override sent untouched, only the ^Y commands are interpreted", done and finished and b"\x1b[1;31m\xdb\xb2RAW \r\nend" in d, d[-100:])
    ok &= check("the shipped WELCOME was not used", b"Welcome, Bob!" not in d)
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
    print("scenario H: the REU: size found, header written, probe bytes put back; under 16 MB or missing: refused")
    stop_ready = [(lambda r: r.count(3, 1) >= 1, stop)]
    for banks, k, mb in ((256, 7, 16),):
        mc, done, relay, uci, finished = run(prg, stop_ready, vfs=fs, uci_args={"reu_banks": banks}, steps=30_000_000)
        hdr = bytes(uci.reu.mem.get(i, 0) for i in range(8))
        ok &= check(f"{mb} MB REU: header U64B, format 1, size code {k}", done and finished and hdr[:6] == b"U64B" + bytes([1, k]), hdr.hex())
        probes = [uci.reu.mem.get(b * 65536 + 0xFFFF, 0) for b in (3, 7, 15, 31, 63, 127, 255)]
        ok &= check(f"{mb} MB REU: the bytes the size probe used are put back", probes == [0] * 7, str(probes))
    for banks in (0, 8, 16, 64):
        mc, done, relay, uci, finished = run(prg, [], vfs=fs, uci_args={"reu_banks": banks}, steps=30_000_000)
        ok &= check(f"{banks * 64} KB REU: message and wait for a key, the board does not start", "reu: enable it" in console_text(mc).lower() and "press a key" in console_text(mc).lower() and relay.count(3, 1) == 0, mc.text()[-120:])

    ok &= access_scenario(prg, fs)
    ok &= ul_scenario(prg, fs)
    ok &= page_scenario(prg, fs)
    ok &= editor_scenario(prg, fs)
    ok &= editor2_scenario(prg, fs)
    ok &= ep_scenario(prg, fs)
    ok &= cterm_scenario(prg, fs)
    ok &= vised_scenario(prg, fs)
    ok &= mail_scenario(prg, fs)
    ok &= netmail_scenario(prg, fs)
    ok &= netmail_scenario(prg, fs, visual=True)
    ok &= ftnin_scenario(prg, fs)
    ok &= mailread_scenario(prg, fs)
    ok &= ea_scenario(prg, fs)
    ok &= pw_scenario(prg, fs)
    ok &= pfile_scenario(prg, fs)
    ok &= folder_scenario(prg, fs)
    ok &= fileentry_scenario(prg, fs)
    ok &= folder_edit_scenario(prg, fs)
    ok &= folder_del_scenario(prg, fs)
    ok &= folder_nest_scenario(prg, fs)
    ok &= bases_scenario(prg, fs)
    ok &= base_post_scenario(prg, fs)
    ok &= vote_scenario(prg, fs)
    ok &= vote2_scenario(prg, fs)
    ok &= news_scenario(prg, fs)
    ok &= base_rebuild_scenario(prg, fs)
    ok &= base_edit_scenario(prg, fs)
    ok &= base_move_scenario(prg, fs)
    ok &= area_mkdir_scenario(prg, fs)
    ok &= base_add_scenario(prg, fs)
    ok &= folder_move_scenario(prg, fs)
    ok &= mainmenu_scenario(prg, fs)
    ok &= stack_scenario(prg, fs)
    ok &= stackpf_scenario(prg, fs)
    ok &= time_scenario(prg, fs)
    ok &= idlefull_scenario(build(4), fs)
    ok &= info_scenario(prg, fs)
    ok &= menucols_scenario(prg, fs)
    ok &= numlogin_scenario(prg, fs)
    ok &= ovlmiss_scenario(prg, fs)
    ok &= initmiss_scenario(prg, fs)
    ok &= hup_scenario(prg, fs)
    ok &= wait_scenario(prg, fs)
    ok &= textform_scenario(prg, fs)
    ok &= keywait_scenario(prg, fs)
    ok &= runpf_scenario(prg, fs)
    ok &= manypf_scenario(prg, fs)
    ok &= showown_scenario(prg, fs)
    ok &= parts_scenario(prg, fs)
    ok &= files_scenario(prg, fs)
    ok &= welcome_art_scenario(prg, fs)
    ok &= star_scenario(prg, fs)
    ok &= bsmark_scenario(prg, fs)
    ok &= gvars_scenario(prg, fs)
    ok &= sketch_scenario(prg, fs)
    ok &= isolation_scenario(prg, fs)
    ok &= scroll_scenario(prg, fs)
    ok &= view_scenario(prg, fs)
    ok &= viewcycle_scenario(prg, fs)
    ok &= statusname_scenario(prg, fs)
    ok &= localmodule_scenario(prg, fs)
    ok &= localmen_scenario(prg, fs)
    ok &= localglobal_scenario(prg, fs)
    ok &= showown_pet_scenario(prg, fs)
    ok &= maintop_scenario(prg, fs)
    ok &= usersim.scenario(prg, fs)
    print("ALL PASSED" if ok else "FAILURES")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
