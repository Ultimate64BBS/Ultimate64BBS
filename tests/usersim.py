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
        r = bytes([flags, level]) + name.ljust(16, b"\0") + salt + hashlib.sha256(salt + pw).digest() + bytes([calls & 255, calls >> 8]) + b"\0" * 4
        assert len(r) == 64
        return r
    sysop_salt = bytes(range(1, 9))
    fs2 = dict(fs)
    fs2[b"LOCAL/DATA/USERS"] = b"U64U" + bytes([1, 64, 1, 0]) + rec(b"Sysop", b"letmein", sysop_salt, 3, 3)
    seen_n = {}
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
    def connect(k):
        return [(lambda r: r.count(3, 1) == k, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
                (lambda r: r.data_for(1).count(b"\x1b[6n") >= k, lambda r, mc: r.send(0, 1, ANSI_REPLY))]
    script = connect(1) + [
        after(b"Handle", b"new\r\n"), after(b"Choose a handle", b"Sysop\r\n"),
        after(b"That handle is taken", b""),
        after(b"Handle", b"new\r\n"), after(b"Choose a handle", b"amy\r\n"),
        after(b"Choose a password", b"secret1\r\n"), after(b"Password again", b"secret2\r\n"),
        after(b"The passwords differ", b""),
        after(b"Choose a password", b"secret1\r\n"), after(b"Password again", b"secret1\r\n"),      # the handle stays: only the password is asked again
        after(b"You are registered.", b""), after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 1 and r.count(3, 1) == 2, lambda r, mc: None),
    ] + connect(2) + [
        after(b"Handle", b"amy\r\n"), after(b"Password", b"wrong\r\n"),
        after(b"Invalid ", b""),
        after(b"Handle", b"nobody\r\n"), after(b"Invalid handle", b""),      # an unknown handle is refused at once: no password is asked
        after(b"Handle", b"AMY\r\n"), after(b"Password", b"secret1\r\n"),
        after(b"Welcome, Amy", b""), after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 2 and r.count(3, 1) == 3, lambda r, mc: None),
    ] + connect(3) + [
        after(b"Handle", b"sysop\r\n"), after(b"Password", b"letmein\r\n"),
        after(b"Welcome, Sysop", b""), after(b"Main: ", b"o!\r"),
        (lambda r: r.count(2, 1) == 3 and r.count(3, 1) == 4, lambda r, mc: None),
    ] + connect(4) + [
        after(b"Handle", b"Sysop\r\n"), after(b"Password", b"1\r\n"),
        after(b"Invalid ", b""),
        after(b"Handle", b"Sysop\r\n"), after(b"Password", b"2\r\n"),
        after(b"Invalid ", b""),
        after(b"Handle", b"Sysop\r\n"), after(b"Password", b"3\r\n"),
        (lambda r: r.count(2, 1) == 4 and r.count(3, 1) == 5, lambda r, mc: None),
    ] + connect(5) + [
        after(b"Handle", b"new\r\n"), after(b"Choose a handle", b"bob\r\n"),
        after(b"Choose a password", b"abc\r\n"), after(b"Choose a password", b"abc\r\n"),
        after(b"Choose a password", b"abc\r\n"),                       # the third password that will not do ends the call
        (lambda r: r.count(2, 1) == 5 and r.count(3, 1) == 6, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs2, steps=int(os.environ.get("STEPS", 400_000_000)))
    d = relay.data_for(1)
    plain = re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", d)
    if os.environ.get("OPENS"): print([o for o in mc.file_opens][:60])
    ok &= check("the whole script ran", done and finished, f"done={done} script={finished} tail={plain[-300:]}")
    ok &= check("a taken handle, differing passwords and a short password are refused", b"That handle is taken" in plain and b"The passwords differ" in plain and plain.count(b"needs 4 characters") == 2)
    ok &= check("Amy registered and is welcomed; a wrong password or handle is refused; the name matches in any case", b"You are registered." in plain and plain.count(b"Invalid ") == 5 and b"Welcome, Amy" in plain and b"Welcome, Sysop" in plain)
    ok &= check("three wrong passwords hang up (no fourth try)", plain.count(b"Invalid ") == 5 and relay.count(2, 1) == 5, "calls ended: %d" % relay.count(2, 1))
    f = bytes(uci.files.get("/FLASH/U64BBS/LOCAL/DATA/USERS.SEQ", b""))
    ok &= check("the USERS file: header and two records", len(f) == 8 + 128 and f[:8] == b"U64U" + bytes([1, 64, 2, 0]), str(len(f)))
    if len(f) == 136:
        amy = f[8 + 64:]
        salt = amy[18:26]
        ok &= check("Amy: active, level 0 (new, not validated), name, salted SHA-256 of salt + password, one call", amy[0] == 1 and amy[1] == 0 and amy[2:18].rstrip(b"\0") == b"Amy" and amy[26:58] == hashlib.sha256(salt + b"secret1").digest() and amy[58] == 1, amy.hex())
        ok &= check("the salt is not the zero or a copy of the sysop's", salt != bytes(8) and salt != sysop_salt)
        ok &= check("the password is nowhere in the file", b"secret1" not in f and b"letmein" not in f)
        sy = f[8:72]
        ok &= check("the sysop's record is unchanged but for the call count", sy[:58] == rec(b"Sysop", b"letmein", sysop_salt, 3, 3)[:58] and sy[58] == 1)
        reu = bytes(uci.reu.mem.get(1 * 65536 + 64 + i, 0) for i in range(128))
        ok &= check("the REU table holds the same records", reu == f[8:], reu[:8].hex())
    fs3 = dict(fs)
    fs3.pop(b"LOCAL/DATA/USERS", None)           # a new board: nobody has registered
    seen_n.clear()
    script = connect(1) + [after(b"Handle", b"new\r\n"), after(b"has not set up the board yet", b""), after(b"Handle", b""),
                           (lambda r: False, stop)]
    mc, done, relay, uci, finished = run(prg, script[:-1] + [(lambda r: r.data_for(1).count(b"Handle") >= 2, stop)], vfs=fs3, steps=100_000_000)
    d = relay.data_for(1)
    ok &= check("no sysop yet: New is refused", b"The sysop has not set up the board yet" in d and b"Choose a handle" not in d, d[-160:])


    return ok


if __name__ == "__main__":
    import boardsim
    prg = boardsim.build(2)
    sys.exit(0 if scenario(prg, boardsim.systext()) else 1)
