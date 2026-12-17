#!/usr/bin/env python3
"""The user table, registration and logon checks on the board simulator.
Run alone (tests/usersim.py) or as scenario I of tests/boardsim.py."""
import os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import check
from muxsim import run, stop

ANSI_REPLY = b"\x1b[24;80R"


def scenario(prg, fs):
    ok = True

    print("scenario I: the user table: the sysop from the USERS file, New registers, passwords are checked, three wrong tries hang up")
    import hashlib
    def rec(name, pw, salt, flags, level, calls=0, un=b""):
        r = bytes([flags, level]) + name.ljust(16, b"\0") + salt + hashlib.sha256(salt + pw.upper()).digest() + bytes([calls & 255, calls >> 8]) + b"\0" * 4
        assert len(r) == 64
        return r + un.ljust(192, b"\0")
    sysop_salt = bytes(range(1, 9))
    fs2 = dict(fs)
    fs2[b"SYSTEM/LOGON/WELCOME.ASC"] = b"WELCOMEFILE Welcome, \x11v1}!\r\n"          # shown after a registration and after every logon
    fs2[b"LOCAL/VOTING/_BBS/INDEX.MEN"] = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "system", "voting", "_BBS", "INDEX.MEN"), "rb").read()   # (the commands of the area VOTING)
    fs2[b"LOCAL/VOTING/_BBS/INDEX.LST"] = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "system", "voting", "_BBS", "INDEX.LST"), "rb").read()   # (its one base)
    fs2[b"SYSTEM/BBSLIST/BBSLIST.LST"] = (b"TEST BBS ONE|one.example.org:6400|Springfield, USA|Image|C64|1||||new|A test board.\n"   # (the seed list: the repo ships none)
                                          b"TEST BBS TWO|two.example.org:6400|Shelbyville, USA|Color 64|C64|||www.example.org|||Another.\n"
                                          b"TEST BBS THREE|three.example.org:23|Capital City, USA|Amiga BBS|Amiga|||||||\n")
    fs2[b"LOCAL/USERS"] = b"U64U" + bytes([2, 0, 1, 0]) + rec(b"Sysop", b"letmein", sysop_salt, 3, 3)
    seen_n = {}
    snap = {}
    def after(text, send, node=1):
        """wait for the next occurrence of text in the node's output, then send"""
        def cond(r):
            return re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(node)).count(text) >= seen_n.get(text, 0) + 1
        def act(r, mc):
            seen_n[text] = seen_n.get(text, 0) + 1
            if os.environ.get("VERBOSE"):
                print("  node %d saw %r, sending %r" % (node, text, send), flush=True)
            if send:
                r.send(0, node, send)
        return (cond, act)
    def tbl(send):
        """the EU/EA table is waiting for an item number"""
        return (lambda r: (lambda t: t.endswith(b": ") and re.search(rb"to\s+continue\.", t[-90:]) is not None)(re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))), lambda r, mc: (print("  tbl sending %r" % send, flush=True) if os.environ.get("VERBOSE") else None, r.send(0, 1, send)))
    def prm(send):
        """an EU item is waiting for its new value"""
        return (lambda r: re.search(rb"\n(From|Banner|Username): [^\n]*$", re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))) is not None, lambda r, mc: (print("  prm sending %r" % send[-20:], flush=True) if os.environ.get("VERBOSE") else None, r.send(0, 1, send)))
    def ends(text, node=1):
        return lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(node)).endswith(text)
    def connect(k):
        return [(lambda r: r.count(3, 1) == k, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
                (lambda r: r.data_for(1).count(b"\x1b[6n") >= k, lambda r, mc: r.send(0, 1, ANSI_REPLY + b"\x1b[?1;2c"))]
    script = connect(1) + [
        after(b"Handle", b"new\r\n"), after(b"Choose a Handle", b"Sysop\r\n"),
        after(b"That Handle is taken", b""),      # (the handle is asked again: the caller stays in New)
        after(b"Choose a Handle", b"amy\r\n"),
        after(b"real first and last name", b"\r\n"), after(b"real first and last name", b"Amy\r\n"), after(b"real first and last name", b"Amy Jones\r\n"),      # the username comes before the password
        after(b"Choose a Password", b"secret12\r\n"), after(b"Password again", b"secret22\r\n"),
        after(b"The Passwords differ", b""),
        after(b"Choose a Password", b"secret12\r\n"), after(b"Password again", b"secret12\r\n"),      # the handle stays: only the password is asked again
        after(b"Security question", b"Mother's name?\r\n"), after(b"Mother", b""), after(b"Answer", b"Rex\r\n"), after(b"Answer again", b"Rey\r\n"), after(b"differ", b"Rex\r\n"), after(b"Answer again", b"Rex\r\n"),
        after(b"Where are you from", b"bonn\r\n"), after(b"Is this correct", b"n"),      # the review: N goes through the question, the answer and where from again
        after(b"go through it again", b"Mother's name?\r\nRex\r\nRex\r\n"),
        after(b"Where are you from", b"austin, tx\r\n"), after(b"Is this correct", b"y"),
        after(b"Main: ", b"eu\r\n"), tbl(b"3\r\n"), prm(b"\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7fRound Rock, TX\r\n"), tbl(b"4\r\n"), prm(b"\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7fHello there from Amy, a banner of 44 chars!\r\n"), tbl(b"9\r\n"), tbl(b"0\r\n"), tbl(b"\r\n"),   # EU: the caller edits his profile
        after(b"Main: ", b"eu\r\n"), tbl(b"3\r\n"), prm(b"\r\n"), tbl(b"4\r\n"), prm(b"\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\r\n"), tbl(b"2\r\n"), tbl(b"1\r\n"), tbl(b"\r\n"),   # Enter keeps, an emptied banner is cleared, an emptied email is kept
        after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 1 and r.count(3, 1) == 2, lambda r, mc: None),
    ] + connect(2) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"wrong\r\n"),
        after(b"Invalid ", b""),                                                 # (the first wrong try: no word about a security question)
        after(b"Handle", b"nobody\r\n"), after(b"Invalid handle", b""),      # an unknown handle is refused at once: no password is asked
        after(b"Handle", b"AMY\r\n"), after(b"Password", b"SeCReT12\r\n"),
        after(b"Welcome, Amy", b""), after(b"Main: ", b"term\r\n"), after(b"Terminal for this call", b"a"),   # TERM: ANSI (80 columns, no question), nothing saved
        after(b"Main: ", b"l\r\n"), after(b"#bbs", b"1\r\n"), after(b"Software :", b""), after(b"next Quit", b">"), after(b"next Quit", b"q"),   # BBS list: a page, entry 1 by its number, the next entry, back
        after(b"#bbs", b"a"), after(b"Name of the BBS (Enter cancels)", b"\r\n"),     # a new account is level 1 (since 2026-12-17): A starts the add, Enter cancels it (the confirm and delete screens were run once)
        after(b"#bbs", b"c"),
        after(b"Computer: C64", b"q"),
        # the voting booth is the message base VOTING in the area VOTING: VOTE goes into the base (no topics yet), its prompt, the ? menu, S (scan: still empty), Q back to the area, Q to the main menu
        # (Amy is level 1 from her registration)
        after(b"Main: ", b"vote\r\n"), after(b"There are no voting topics", b""), after(b"Voting Booth: ", b"?\r\n"), after(b"List topics", b""), after(b"global commands", b"n"),
        after(b"Voting Booth: ", b"s\r\n"), after(b"Voting Booth: ", b"q\r\n"),
        after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 2 and r.count(3, 1) == 3, lambda r, mc: None),
    ] + connect(3) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"wrong\r\n"), after(b"Invalid ", b""),
        after(b"Handle", b"amy\r\n"), after(b"Password", b"wrong\r\n"), after(b"Invalid ", b""),
        after(b"Handle", b"amy\r\n"), after(b"Password", b"wrong\r\n"),         # the third wrong try: the offer
        after(b"Forgot your Password", b"y"), after(b"Enter to cancel", b"cat\r\n"),        # a wrong answer: the question again
        after(b"Enter to cancel", b"rex\r\n"),                                  # the right answer (capitals do not matter): a new password
        after(b"New password", b"newpw123\r\n"), after(b"Again", b"newpw123\r\n"),
        after(b"Welcome, Amy", b""), after(b"Main: ", b"o!\r"),                  # (and he is logged on)
        (lambda r: r.count(2, 1) == 3 and r.count(3, 1) == 4, lambda r, mc: None),
    ] + connect(4) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"bad\r\n"),
        after(b"Invalid ", b""),                                                 # one wrong try: the logon again, no security question
        after(b"Handle", b"AMY\r\n"), after(b"Password", b"NewPw123\r\n"),
        after(b"Welcome, Amy", b""), after(b"Main: ", b"eu\r\n"), after(b"Enter the # of the item", b"5\r\n"),             # SECQ: the question is changed
        after(b"delete it all", b"\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7fPet?\r\n"), after(b"Pet", b""), after(b"Answer", b"Tom\r\n"), after(b"Answer again", b"Tom\r\n"),
        after(b"Enter the # of the item", b"\r\n"), after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 4 and r.count(3, 1) == 5, lambda r, mc: snap.update(q=bytes(r.uci.files.get("/FLASH/U64BBS/LOCAL/USERS/002/SECQ.SEQ", b"")))),
    ] + connect(5) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"newpw123\r\n"),
        after(b"Welcome, Amy", b""), after(b"Main: ", b"eu\r\n"), after(b"Enter the # of the item", b"5\r\n"),
        after(b"delete it all", b"\x7f\x7f\x7f\x7f\r\n"), after(b"Enter the # of the item", b"\r\n"), after(b"Main: ", b"o!\r"),    # deleting the shown question (Pet?) removes it
        (lambda r: r.count(2, 1) == 5 and r.count(3, 1) == 6, lambda r, mc: None),
    ] + connect(6) + [
        after(b"Handle", b"sysop\r\n"), after(b"Password", b"letmein\r\n"),
        after(b"Welcome, Sysop", b""), after(b"Main: ", b"ea 1\r\n"), tbl(b"5\r\n"), after(b"New level", b"\x7f0\r\n"), after(b"level cannot be changed", b""),
        tbl(b"1\r\n"), after(b"New handle", b"\x7f" * 16 + b"Sysman\r\n"),
        tbl(b"2\r\n"), prm(b"Sys Op\r\n"), tbl(b"\r\n"),   # EA edits his real name too   # his own handle may change (here only its capitals, so the later logons still match)   # the sysop may edit himself, but not his own level
        after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 6 and r.count(3, 1) == 7, lambda r, mc: None),
    ] + connect(7) + [
        after(b"Handle", b"sysman\r\n"), after(b"Password", b"1\r\n"),
        after(b"Invalid ", b""),
        after(b"Handle", b"sysman\r\n"), after(b"Password", b"2\r\n"),
        after(b"Invalid ", b""),
        after(b"Handle", b"sysman\r\n"), after(b"Password", b"3\r\n"),
        (lambda r: r.count(2, 1) == 7 and r.count(3, 1) == 8, lambda r, mc: None),
    ] + connect(8) + [
        after(b"Handle", b"new\r\n"), after(b"Choose a Handle", b"bob\r\n"), after(b"real first and last name", b"bob smith\r\n"),
        after(b"Choose a Password", b"abc\r\n"), after(b"Choose a Password", b"abc\r\n"),
        after(b"Choose a Password", b"abc\r\n"), after(b"Choose a Password", b"abc\r\n"),
        after(b"Choose a Password", b"abc\r\n"),                       # the fifth try that will not do ends the call
        (lambda r: r.count(2, 1) == 8 and r.count(3, 1) == 9, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs2, steps=int(os.environ.get("STEPS", 400_000_000)))
    d = relay.data_for(1)
    plain = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", d)
    if os.environ.get("OPENS"): print([o for o in mc.file_opens][:60])
    ok &= check("the whole script ran", done and finished, f"done={done} script={finished} tail={plain[-300:]}")
    ok &= check("a taken handle, differing passwords and a short password are refused", b"That Handle is taken" in plain and b"The Passwords differ" in plain and plain.count(b"needs 8 characters") == 4)
    ok &= check("Amy registered and is welcomed; a wrong password or handle is refused; the name matches in any case", b"You are registered." in plain and plain.count(b"Invalid ") == 10 and b"Welcome, Amy" in plain and b"Welcome, Sysop" in plain)
    ok &= check("New: the banner NEWUSER.ASC is shown once, before the first Choose a Handle; a taken handle asks the handle again", plain.count(b"You will be asked for") == 2 and plain.find(b"You will be asked for") < plain.find(b"Choose a Handle") and plain.count(b"Choose a Handle") == 3, str(plain.count(b"You will be asked for")) + " " + str(plain.count(b"Choose a Handle")))
    ok &= check("L shows the BBS list: a page, an entry's detail page and the computer filter", b"BBS List" in plain and b"Page 1 of" in plain and b"Software :" in plain and b"Computer: C64" in plain and b"Name of the BBS (Enter cancels)" in plain)
    ok &= check("TERM asks for the terminal type of this call (no columns question for ANSI) and returns to the prompt", b"Terminal for this call: (A)NSI, A(S)CII or (P)ETSCII?" in plain and b"Columns: (4) 40 or (8) 80?" not in plain)
    ok &= check("a sysop has his own level at once (EA refuses to change the sysop account's level)", b"level cannot be changed" in plain and b"not been cleared" not in plain)
    ok &= check("WELCOME.ASC: shown after the registration of Amy and after each of the three logons, before the main menu", plain.count(b"WELCOMEFILE") == 6 and plain.find(b"You are registered.") < plain.find(b"WELCOMEFILE") < plain.find(b"Main: "), str(plain.count(b"WELCOMEFILE")))
    ok &= check("three wrong passwords hang up (no fourth try)", plain.count(b"Invalid ") == 10 and relay.count(2, 1) == 8, "calls ended: %d" % relay.count(2, 1))
    ok &= check("the security question is offered only after the third wrong password, once", plain.count(b"Forgot your Password") == 1 and plain.find(b"Forgot your Password") > plain.rfind(b"Invalid password", 0, plain.find(b"Forgot your Password")) > 0)
    f = bytes(uci.files.get("/FLASH/U64BBS/LOCAL/USERLIST.BIN", b""))
    amy_r = f[8 + 256:8 + 512] if len(f) >= 8 + 512 else bytes(256)
    sys_r = f[8:8 + 256] if len(f) >= 8 + 256 else bytes(256)
    ok &= check("where the new user is from is kept in his record in the USERS file (bytes 100; the banner at 127 was emptied by the second EU), and the username (64): a typed space is a dot, the capitals stay as typed", amy_r[100:127].rstrip(b"\0") == b"Round Rock, TX" and amy_r[127:154] == bytes(27) and amy_r[64:100].rstrip(b"\0") == b"Amy.Jones", repr(amy_r[64:154]))
    ok &= check("no PROFILE.TXT is written any more", not any(k.endswith("/PROFILE.TXT") for k in uci.files))
    ok &= check("EA on his own account: the handle changes at once (no note, the table shows it)", b"Handle changed." not in plain and re.search(rb"1\) Handle +: +Sysman", plain) is not None)
    ok &= check("EA on his own account edits his username (a space is a dot)", sys_r[64:100].rstrip(b"\0") == b"Sys.Op" and re.search(rb"Username +: +Sys\.Op", plain) is not None, repr(sys_r[64:100]))
    ok &= check("EU: the table shows the current values (Username, From, Banner, no Email), Enter keeps one, an emptied banner is cleared, the username is read only", re.search(rb"3\) From +: +Austin, tx", plain) is not None and re.search(rb"4\) Banner +:\s+Hello there from Amy, a ba", plain) is not None and b"Email" not in plain and re.search(rb"Username +: +Amy\.Jones", plain) is not None)
    ok &= check("the account is made after the review: the question, the username and where from come first, then 'You are registered.' and the welcome", plain.find(b"real first and last name") < plain.find(b"Choose a Password") < plain.find(b"Where are you from") < plain.find(b"Is this correct") < plain.find(b"You are registered.") < plain.find(b"WELCOMEFILE"))
    q = snap.get("q", b"")
    ok &= check("the security question: the question as typed, its own salt, and a hash of salt + ?ANSWER (not the answer)", len(q) == 64 and q[:4] == b"Pet\x00" and q[4:40] == bytes(36) and q[48:64] == hashlib.sha256(q[40:48] + b"?TOM").digest()[:16] and b"Tom" not in q and b"TOM" not in q, q.hex())
    sq = bytes(uci.files.get("/FLASH/U64BBS/LOCAL/USERS/002/SECQ.SEQ", b""))
    ok &= check("SECQ with a minus removes the question: the file is all zeros", sq == bytes(64), sq.hex())
    ok &= check("the USERS file: header and two records of 256 bytes", len(f) == 8 + 512 and f[:8] == b"U64U" + bytes([2, 0, 2, 0]), str(len(f)))
    if len(f) == 8 + 512:
        amy = f[8 + 256:]
        salt = amy[18:26]
        ok &= check("Amy: active, level 1 (a new account is a user at once), name, salted SHA-256 of salt + password (the new one: set after the security question), four calls", amy[0] == 1 and amy[1] == 1 and amy[2:18].rstrip(b"\0") == b"Amy" and amy[26:58] == hashlib.sha256(salt + b"NEWPW123").digest() and amy[58] == 4, amy.hex())
        ok &= check("the salt is not the zero or a copy of the sysop's", salt != bytes(8) and salt != sysop_salt, salt.hex())
        ok &= check("the password is nowhere in the file", b"secret12" not in f and b"letmein" not in f)
        sy = f[8:72]
        orig = rec(b"Sysop", b"letmein", sysop_salt, 3, 3)
        ok &= check("the sysop's record is unchanged but for the call count and the capitals of his handle (EA on himself: Sysop itself is reserved, so he is renamed)", sy[:2] + sy[18:58] == orig[:2] + orig[18:58] and sy[2:18].rstrip(b"\0") == b"Sysman" and sy[58] == 1)
        reu = bytes(uci.reu.mem.get(1 * 65536 + 256 + i, 0) for i in range(512))
        ok &= check("the REU table holds the same records", reu == f[8:], reu[:8].hex())
    fs3 = dict(fs)
    fs3.pop(b"LOCAL/USERS", None)           # a new board: nobody has registered
    seen_n.clear()
    script = connect(1) + [after(b"Handle", b"new\r\n"), after(b"has not set up the board yet", b""), after(b"Handle", b""),
                           (lambda r: False, stop)]
    mc, done, relay, uci, finished = run(prg, script[:-1] + [(lambda r: r.data_for(1).count(b"Handle") >= 2, stop)], vfs=fs3, steps=100_000_000)
    d = relay.data_for(1)
    ok &= check("no sysop yet: New is refused", b"The sysop has not set up the board yet" in d and b"Choose a Handle" not in d, d[-160:])


    print("scenario I2: EA sets a blank password with a minus, and the account then logs on with Enter alone")
    fs4 = dict(fs)
    fs4[b"LOCAL/USERS"] = b"U64U" + bytes([2, 0, 2, 0]) + rec(b"Sysop", b"letmein", sysop_salt, 3, 3) + rec(b"Amy", b"secret12", bytes(range(11, 19)), 1, 1)
    seen_n.clear()
    script = connect(1) + [
        after(b"Handle", b"sysop\r\n"), after(b"Password", b"letmein\r\n"),
        after(b"Welcome, Sysop", b""), after(b"Main: ", b"ea 2\r\n"), tbl(b"6\r\n"), (lambda r: True, lambda r, mc: r.send(0, 1, b"ab\r\n")),
        after(b"At least 8 characters", b""),
        tbl(b"6\r\n"), (lambda r: True, lambda r, mc: r.send(0, 1, b"-\r\n")), tbl(b"\r\n"),
        after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 1 and r.count(3, 1) == 2, lambda r, mc: None),
    ] + connect(2) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"\r\n"),
        after(b"Welcome, Amy", b""), after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 2 and r.count(3, 1) == 3, lambda r, mc: None),
    ] + connect(3) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"secret12\r\n"),
        after(b"Invalid ", b""),
        (lambda r: True, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs4, steps=int(os.environ.get("STEPS", 400_000_000)))
    plain = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    ok &= check("EA: a short password is refused, a minus makes the password blank", done and b"At least 8 characters" in plain, plain[-300:])
    ok &= check("Amy logs on with an empty password, and her old password no longer works", b"Welcome, Amy" in plain and b"Invalid " in plain, plain[-300:])

    print("scenario I3: usernames: the rules, a taken one, Sysop reserved, logon by username, a hard delete frees the names")
    fs5 = dict(fs)
    fs5[b"SYSTEM/LOGON/WELCOME.ASC"] = b"WELCOMEFILE Welcome, \x11v1}!\r\n"
    fs5[b"LOCAL/USERS"] = b"U64U" + bytes([2, 0, 2, 0]) + rec(b"Boss", b"letmein", sysop_salt, 3, 3, 0, b"Boss.Man") + rec(b"Amy", b"secret12", bytes(range(11, 19)), 1, 1, 1, b"Amy.Jones")
    seen_n.clear()
    script = connect(1) + [
        after(b"Handle", b"new\r\n"), after(b"Choose a Handle", b"SYSOP\r\n"), after(b"That Handle is taken", b""),      # Sysop is nobody's handle
        after(b"Choose a Handle", b"amy.jones\r\n"), after(b"That Handle is taken", b""),                     # a username is taken as a handle too
        after(b"Choose a Handle", b"bobby\r\n"),
        after(b"real first and last name", b"Bob\r\n"), after(b"real first and last name", b"bob smith2\r\n"), after(b"real first and last name", b"Amy  jones\r\n"), after(b"already taken", b""),   # one word, a digit, taken (case and spaces do not matter)
        after(b"real first and last name", b"bob   Smith  \r\n"),
        after(b"Choose a Password", b"secret12\r\n"), after(b"Password again", b"secret12\r\n"),
        after(b"Security question", b"\r\n"), after(b"Where are you from", b"Ulm\r\n"), after(b"Is this correct", b"y"),
        after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 1 and r.count(3, 1) == 2, lambda r, mc: None),
    ] + connect(2) + [
        after(b"Handle", b"BOB SMITH\r\n"), after(b"Password", b"secret12\r\n"),                                 # the username, typed with a space
        after(b"Welcome, Bobby", b""), after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 2 and r.count(3, 1) == 3, lambda r, mc: None),
    ] + connect(3) + [
        after(b"Handle", b"3\r\n"), after(b"Password", b"secret12\r\n"),                                          # the userid
        after(b"Welcome, Bobby", b""), after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 3 and r.count(3, 1) == 4, lambda r, mc: None),
    ] + connect(4) + [
        after(b"Handle", b"boss\r\n"), after(b"Password", b"letmein\r\n"),
        after(b"Welcome, Boss", b""), after(b"Main: ", b"ea 3\r\n"), tbl(b"D\r\n"), after(b"(y/N)", b"y"),
        after(b"Account deleted", b""), after(b"Main: ", b"ea 3\r\n"), tbl(b"D\r\n"), after(b"frees its names", b""), after(b"(y/N)", b"y"),
        after(b"Names freed", b""), tbl(b"\r\n"),
        after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 4 and r.count(3, 1) == 5, lambda r, mc: None),
    ] + connect(5) + [
        after(b"Handle", b"new\r\n"), after(b"Choose a Handle", b"bobby\r\n"),                                    # the handle is free again
        after(b"real first and last name", b"bob smith\r\n"),
        after(b"Choose a Password", b"secret12\r\n"), after(b"Password again", b"secret12\r\n"),
        after(b"Security question", b"\r\n"), after(b"Where are you from", b"Ulm\r\n"),
        after(b"Is this correct", b"y"), after(b"You are registered", b""), after(b"You are registered", b""), (lambda r: True, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs5, steps=int(os.environ.get("STEPS", 400_000_000)))
    plain = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    f = bytes(uci.files.get("/FLASH/U64BBS/LOCAL/USERLIST.BIN", b""))
    ok &= check("the script ran: Sysop and a taken username are refused as handles; one word, a digit and a taken username are asked again", done and plain.count(b"That Handle is taken") == 2 and plain.count(b"real first and last name") >= 5, plain[-300:])
    ok &= check("Bob registered with spaces, runs of spaces and the ends cleaned, logs on by username and by userid; after the hard delete the same names register again (new account 4)", b"Welcome, Bobby" in plain and len(f) >= 8 + 1024 and f[8 + 768 + 64:8 + 768 + 100].rstrip(b"\0") == b"bob.smith" and f[8 + 768 + 100:8 + 768 + 127].rstrip(b"\0") == b"Ulm" and f[8 + 768 + 2:8 + 768 + 18].rstrip(b"\0") == b"Bobby", repr(f[8 + 768:8 + 768 + 130]))
    ok &= check("a deleted account keeps its names until the second delete: then the handle is free again", b"Account deleted" in plain and b"Names freed" in plain and plain.count(b"That Handle is taken") == 2 and plain.count(b"real first and last name") >= 5, plain[-300:])
    ok &= check("the hard delete cleared handle and username of account 3 (the number stays)", len(f) >= 8 + 768 and f[8 + 512 + 2:8 + 512 + 18] == bytes(16) and f[8 + 512 + 64:8 + 512 + 100] == bytes(36) and f[8 + 512] & 4 == 4)


    return ok


if __name__ == "__main__":
    import boardsim
    prg = boardsim.build(2)
    sys.exit(0 if scenario(prg, boardsim.systext()) else 1)
