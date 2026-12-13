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
    def rec(name, pw, salt, flags, level, calls=0):
        r = bytes([flags, level]) + name.ljust(16, b"\0") + salt + hashlib.sha256(salt + pw.upper()).digest() + bytes([calls & 255, calls >> 8]) + b"\0" * 4
        assert len(r) == 64
        return r
    sysop_salt = bytes(range(1, 9))
    fs2 = dict(fs)
    fs2[b"SYSTEM/LOGON/WELCOME.ASC"] = b"WELCOMEFILE Welcome, \x11v1}!\r\n"          # shown after a registration and after every logon
    fs2[b"LOCAL/USERS"] = b"U64U" + bytes([1, 64, 1, 0]) + rec(b"Sysop", b"letmein", sysop_salt, 3, 3)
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
        return (lambda r: re.search(rb"\n(From|Banner|Real name|Email): [^\n]*$", re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))) is not None, lambda r, mc: (print("  prm sending %r" % send[-20:], flush=True) if os.environ.get("VERBOSE") else None, r.send(0, 1, send)))
    def ends(text, node=1):
        return lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(node)).endswith(text)
    def connect(k):
        return [(lambda r: r.count(3, 1) == k, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
                (lambda r: r.data_for(1).count(b"\x1b[6n") >= k, lambda r, mc: r.send(0, 1, ANSI_REPLY))]
    script = connect(1) + [
        after(b"Handle", b"new\r\n"), after(b"Choose a Handle", b"Sysop\r\n"),
        after(b"That Handle is taken", b""),      # (the handle is asked again: the caller stays in New)
        after(b"Choose a Handle", b"amy\r\n"),
        after(b"Choose a Password", b"secret1\r\n"), after(b"Password again", b"secret2\r\n"),
        after(b"The Passwords differ", b""),
        after(b"Choose a Password", b"secret1\r\n"), after(b"Password again", b"secret1\r\n"),      # the handle stays: only the password is asked again
        after(b"Security question", b"Mother's name?\r\n"), after(b"Mother", b""), after(b"Answer", b"Rex\r\n"), after(b"Answer again", b"Rey\r\n"), after(b"differ", b"Rex\r\n"), after(b"Answer again", b"Rex\r\n"),
        after(b"Your real name", b"amy jones\r\n"), after(b"Where are you from", b"bonn\r\n"), after(b"Is this correct", b"n"),      # the review: N goes through the question, the answer and where from again
        after(b"go through it again", b"Mother's name?\r\nRex\r\nRex\r\n"),
        after(b"Your real name", b"\r\n"), after(b"Your real name", b"Amy Jones\r\n"), after(b"Where are you from", b"austin, tx\r\n"), after(b"Is this correct", b"y"),
        after(b"Main: ", b"eu\r\n"), tbl(b"3\r\n"), prm(b"\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7fRound Rock, TX\r\n"), tbl(b"7\r\n"), prm(b"\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7fHello there from Amy, a banner of 44 chars!\r\n"), tbl(b"2\r\n"), prm(b"\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7fAmy Smith\r\n"), tbl(b"4\r\n"), prm(b"\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7famy@example.org\r\n"), tbl(b"\r\n"),   # EU: the caller edits his profile
        after(b"Main: ", b"eu\r\n"), tbl(b"3\r\n"), prm(b"\r\n"), tbl(b"7\r\n"), prm(b"\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\r\n"), tbl(b"2\r\n"), prm(b"\r\n"), tbl(b"4\r\n"), prm(b"\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\r\n"), tbl(b"\r\n"),   # Enter keeps, an emptied banner is cleared, an emptied email is kept
        after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 1 and r.count(3, 1) == 2, lambda r, mc: None),
    ] + connect(2) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"wrong\r\n"),
        after(b"Invalid ", b""),                                                 # (the first wrong try: no word about a security question)
        after(b"Handle", b"nobody\r\n"), after(b"Invalid handle", b""),      # an unknown handle is refused at once: no password is asked
        after(b"Handle", b"AMY\r\n"), after(b"Password", b"SeCReT1\r\n"),
        after(b"Welcome, Amy", b""), after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 2 and r.count(3, 1) == 3, lambda r, mc: None),
    ] + connect(3) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"wrong\r\n"), after(b"Invalid ", b""),
        after(b"Handle", b"amy\r\n"), after(b"Password", b"wrong\r\n"), after(b"Invalid ", b""),
        after(b"Handle", b"amy\r\n"), after(b"Password", b"wrong\r\n"),         # the third wrong try: the offer
        after(b"Forgot your Password", b"y"), after(b"Enter to cancel", b"cat\r\n"),        # a wrong answer: the question again
        after(b"Enter to cancel", b"rex\r\n"),                                  # the right answer (capitals do not matter): a new password
        after(b"New password", b"newpw1\r\n"), after(b"Again", b"newpw1\r\n"),
        after(b"Welcome, Amy", b""), after(b"Main: ", b"o!\r"),                  # (and he is logged on)
        (lambda r: r.count(2, 1) == 3 and r.count(3, 1) == 4, lambda r, mc: None),
    ] + connect(4) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"bad\r\n"),
        after(b"Invalid ", b""),                                                 # one wrong try: the logon again, no security question
        after(b"Handle", b"AMY\r\n"), after(b"Password", b"NewPw1\r\n"),
        after(b"Welcome, Amy", b""), after(b"Main: ", b"eu\r\n"), after(b"Enter the # of the item", b"5\r\n"),             # SECQ: the question is changed
        after(b"delete it all", b"\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7f\x7fPet?\r\n"), after(b"Pet", b""), after(b"Answer", b"Tom\r\n"), after(b"Answer again", b"Tom\r\n"),
        after(b"Security question saved", b""), after(b"Enter the # of the item", b"\r\n"), after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 4 and r.count(3, 1) == 5, lambda r, mc: snap.update(q=bytes(r.uci.files.get("/FLASH/U64BBS/LOCAL/USERS/002/SECQ.SEQ", b"")))),
    ] + connect(5) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"newpw1\r\n"),
        after(b"Welcome, Amy", b""), after(b"Main: ", b"eu\r\n"), after(b"Enter the # of the item", b"5\r\n"),
        after(b"delete it all", b"\x7f\x7f\x7f\x7f\r\n"), after(b"Security question removed", b""), after(b"Enter the # of the item", b"\r\n"), after(b"Main: ", b"o!\r"),    # deleting the shown question (Pet?) removes it
        (lambda r: r.count(2, 1) == 5 and r.count(3, 1) == 6, lambda r, mc: None),
    ] + connect(6) + [
        after(b"Handle", b"sysop\r\n"), after(b"Password", b"letmein\r\n"),
        after(b"Welcome, Sysop", b""), after(b"Main: ", b"ea 1\r\n"), tbl(b"5\r\n"), after(b"New level", b"\x7f0\r\n"), after(b"level cannot be changed", b""),
        tbl(b"1\r\n"), after(b"New handle", b"\x7f" * 16 + b"SYSop\r\n"),
        tbl(b"2\r\n"), prm(b"Sys Op\r\n"), tbl(b"\r\n"),   # EA edits his real name too   # his own handle may change (here only its capitals, so the later logons still match)   # the sysop may edit himself, but not his own level
        after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 6 and r.count(3, 1) == 7, lambda r, mc: None),
    ] + connect(7) + [
        after(b"Handle", b"Sysop\r\n"), after(b"Password", b"1\r\n"),
        after(b"Invalid ", b""),
        after(b"Handle", b"Sysop\r\n"), after(b"Password", b"2\r\n"),
        after(b"Invalid ", b""),
        after(b"Handle", b"Sysop\r\n"), after(b"Password", b"3\r\n"),
        (lambda r: r.count(2, 1) == 7 and r.count(3, 1) == 8, lambda r, mc: None),
    ] + connect(8) + [
        after(b"Handle", b"new\r\n"), after(b"Choose a Handle", b"bob\r\n"),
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
    ok &= check("a taken handle, differing passwords and a short password are refused", b"That Handle is taken" in plain and b"The Passwords differ" in plain and plain.count(b"needs 4 characters") == 4)
    ok &= check("Amy registered and is welcomed; a wrong password or handle is refused; the name matches in any case", b"You are registered." in plain and plain.count(b"Invalid ") == 10 and b"Welcome, Amy" in plain and b"Welcome, Sysop" in plain)
    ok &= check("New: the banner NEWUSER.ASC is shown once, before the first Choose a Handle; a taken handle asks the handle again", plain.count(b"New account") == 2 and plain.find(b"New account") < plain.find(b"Choose a Handle") and plain.count(b"Choose a Handle") == 3, str(plain.count(b"New account")) + " " + str(plain.count(b"Choose a Handle")))
    ok &= check("a sysop has his own level at once (EA refuses to change the sysop account's level)", b"level cannot be changed" in plain and b"not been cleared" not in plain)
    ok &= check("WELCOME.ASC: shown after the registration of Amy and after each of the three logons, before the main menu", plain.count(b"WELCOMEFILE") == 6 and plain.find(b"You are registered.") < plain.find(b"WELCOMEFILE") < plain.find(b"Main: "), str(plain.count(b"WELCOMEFILE")))
    ok &= check("three wrong passwords hang up (no fourth try)", plain.count(b"Invalid ") == 10 and relay.count(2, 1) == 8, "calls ended: %d" % relay.count(2, 1))
    ok &= check("the security question is offered only after the third wrong password, once", plain.count(b"Forgot your Password") == 1 and plain.find(b"Forgot your Password") > plain.rfind(b"Invalid password", 0, plain.find(b"Forgot your Password")) > 0)
    prof = bytes(uci.files.get("/FLASH/U64BBS/LOCAL/USERS/002/PROFILE.TXT", b""))
    ok &= check("where the new user is from is kept in the profile file of account 2 (lines: from, banner, real name, email)", prof == b"Round Rock, TX\r\n\r\nAmy Smith\r\namy@example.org\r\n", repr(prof))
    ok &= check("EA on his own account: the handle changes at once (no note, the table shows it)", b"Handle changed." not in plain and re.search(rb"1\) Handle +: +SYSop", plain) is not None)
    p1 = bytes(uci.files.get("/FLASH/U64BBS/LOCAL/USERS/001/PROFILE.TXT", b""))
    ok &= check("EA on his own account edits his real name (line 3 of his profile file)", p1 == b"\r\n\r\nSys Op\r\n\r\n" and re.search(rb"2\) Name +: +Sys Op", plain) is not None, repr(p1))
    ok &= check("EU: the table shows the current values (Name, From, Email, Banner), Enter keeps one, an emptied banner is cleared, an emptied required line is kept", re.search(rb"3\) From +: +Austin, tx", plain) is not None and re.search(rb"7\) Banner +: +Hello there from Amy, a ba", plain) is not None and re.search(rb"4\) Email +: +amy@example\.org", plain) is not None and re.search(rb"2\) Name +: +Amy Smith", plain) is not None)
    ok &= check("the account is made after the review: the question, the real name and where from come first, then 'You are registered.' and the welcome", plain.find(b"Your real name") < plain.find(b"Where are you from") < plain.find(b"Is this correct") < plain.find(b"You are registered.") < plain.find(b"WELCOMEFILE"))
    q = snap.get("q", b"")
    ok &= check("the security question: the question as typed, its own salt, and a hash of salt + ?ANSWER (not the answer)", len(q) == 64 and q[:4] == b"Pet\x00" and q[4:40] == bytes(36) and q[48:64] == hashlib.sha256(q[40:48] + b"?TOM").digest()[:16] and b"Tom" not in q and b"TOM" not in q, q.hex())
    sq = bytes(uci.files.get("/FLASH/U64BBS/LOCAL/USERS/002/SECQ.SEQ", b""))
    ok &= check("SECQ with a minus removes the question: the file is all zeros", sq == bytes(64), sq.hex())
    f = bytes(uci.files.get("/FLASH/U64BBS/LOCAL/USERLIST.BIN", b""))
    ok &= check("the USERS file: header and two records", len(f) == 8 + 128 and f[:8] == b"U64U" + bytes([1, 64, 2, 0]), str(len(f)))
    if len(f) == 136:
        amy = f[8 + 64:]
        salt = amy[18:26]
        ok &= check("Amy: active, level 0 (new, not validated), name, salted SHA-256 of salt + password (the new one: set after the security question), four calls", amy[0] == 1 and amy[1] == 0 and amy[2:18].rstrip(b"\0") == b"Amy" and amy[26:58] == hashlib.sha256(salt + b"NEWPW1").digest() and amy[58] == 4, amy.hex())
        ok &= check("the salt is not the zero or a copy of the sysop's", salt != bytes(8) and salt != sysop_salt)
        ok &= check("the password is nowhere in the file", b"secret1" not in f and b"letmein" not in f)
        sy = f[8:72]
        orig = rec(b"Sysop", b"letmein", sysop_salt, 3, 3)
        ok &= check("the sysop's record is unchanged but for the call count and the capitals of his handle (EA on himself)", sy[:2] + sy[18:58] == orig[:2] + orig[18:58] and sy[2:18].rstrip(b"\0") == b"SYSop" and sy[58] == 1)
        reu = bytes(uci.reu.mem.get(1 * 65536 + 64 + i, 0) for i in range(128))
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
    fs4[b"LOCAL/USERS"] = b"U64U" + bytes([1, 64, 2, 0]) + rec(b"Sysop", b"letmein", sysop_salt, 3, 3) + rec(b"Amy", b"secret1", bytes(range(11, 19)), 1, 1)
    seen_n.clear()
    script = connect(1) + [
        after(b"Handle", b"sysop\r\n"), after(b"Password", b"letmein\r\n"),
        after(b"Welcome, Sysop", b""), after(b"Main: ", b"ea 2\r\n"), tbl(b"6\r\n"), (lambda r: True, lambda r, mc: r.send(0, 1, b"ab\r\n")),
        after(b"At least 4 characters", b""),
        tbl(b"6\r\n"), (lambda r: True, lambda r, mc: r.send(0, 1, b"-\r\n")), tbl(b"\r\n"),
        after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 1 and r.count(3, 1) == 2, lambda r, mc: None),
    ] + connect(2) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"\r\n"),
        after(b"Welcome, Amy", b""), after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 2 and r.count(3, 1) == 3, lambda r, mc: None),
    ] + connect(3) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"secret1\r\n"),
        after(b"Invalid ", b""),
        (lambda r: True, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs4, steps=int(os.environ.get("STEPS", 400_000_000)))
    plain = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", relay.data_for(1))
    ok &= check("EA: a short password is refused, a minus makes the password blank", done and b"At least 4 characters" in plain, plain[-300:])
    ok &= check("Amy logs on with an empty password, and her old password no longer works", b"Welcome, Amy" in plain and b"Invalid " in plain, plain[-300:])


    return ok


if __name__ == "__main__":
    import boardsim
    prg = boardsim.build(2)
    sys.exit(0 if scenario(prg, boardsim.systext()) else 1)
