#!/usr/bin/env python3
"""Two boards on one host (docs/profiles-plan.md, multi-board runtime): the hello registers both, a call for board 1 on node 1 and a call
for board 0 on node 2 run side by side, and each caller can only log on with a name of his own board."""
import os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import check
import boardsim
from boardsim import P, user_rec, users_file, login, probed, ANSI_REPLY, systext
from muxsim import run, stop

MACH = (b"SYSDIR=/FLASH/U64BBS\r\nPROFILE=/FLASH/U64BBS/LOCAL\r\nHOST=10.0.0.5\r\nPORT=6401\r\nRELAY=Y\r\nHOSTNAME=U64BBS\r\n"
        b"BOARD=/FLASH/U64BBS/LOCAL,YD\r\nBOARD=/FLASH/U64BBS/DEV,Y\r\n")
ANSI = re.compile(rb"\x1b\[[0-9;]*[A-Za-z]")


def files():
    fs = systext()
    fs[b"U64BBS.CFG"] = MACH
    fs[b"LOCAL/BBS.CFG"] = b"NAME=Alpha\r\nCOLOR=2\r\n"
    fs[b"DEV/BBS.CFG"] = b"NAME=Beta\r\nCOLOR=7\r\n"
    fs[b"LOCAL/DATA/USERS"] = users_file(user_rec(b"Alice", b"secret"))
    fs[b"DEV/DATA/USERS"] = users_file(user_rec(b"Bob", b"secret"))
    fs[P("MAIN.MEN", "MAIN")] = b"AAA 1 screen WHO\r\n"
    return fs


def text(relay, n):
    return ANSI.sub(b"", relay.data_for(n))


def main():
    ok = True
    prg = boardsim.build(2)
    fs = files()
    prompts = lambda r, n: text(r, n).count(b"Main: ")
    calls = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01\x01" + b"10.0.0.7")),
        (lambda r: r.count(3, 2) == 1, lambda r, mc: r.send(1, 2, b"\x01\x00" + b"10.0.0.8")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
        (probed(2), lambda r, mc: r.send(0, 2, ANSI_REPLY)),
    ]
    print("scenario two boards: hello with both boards, node 1 on board 1 (Bob), node 2 on board 0 (Alice)")
    script = calls + login(1, b"bob") + login(2, b"alice") + [
        (lambda r: prompts(r, 1) >= 1 and prompts(r, 2) >= 1, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs)
    h = relay.hello_full
    ok &= check("the hello registers two boards", h[4] == 2, h[:12].hex())
    ok &= check("the hello names Alpha then Beta", h.find(b"Alpha") != -1 and h.find(b"Beta") > h.find(b"Alpha"), h)
    ok &= check("finished", done and finished, (text(relay, 1)[-120:], text(relay, 2)[-120:]))
    ok &= check("node 1 (board Beta): Bob logged on", prompts(relay, 1) >= 1, text(relay, 1)[-200:])
    ok &= check("node 2 (board Alpha): Alice logged on", prompts(relay, 2) >= 1, text(relay, 2)[-200:])

    print("scenario two boards: a name of one board is refused on the other (Alice on board 1 = Beta, Bob on board 0 = Alpha)")
    script = calls + [
        (lambda r: b"Handle" in r.data_for(1) and b"Handle" in r.data_for(2),
         lambda r, mc: (r.send(0, 1, b"alice\r\n"), r.send(0, 2, b"bob\r\n"))),
        (lambda r: text(r, 1).count(b"Invalid handle") >= 1 and text(r, 2).count(b"Invalid handle") >= 1, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=fs)
    ok &= check("finished", done and finished, (text(relay, 1)[-100:], text(relay, 2)[-100:]))
    ok &= check("Alice is refused on board Beta", text(relay, 1).count(b"Invalid handle") >= 1 and prompts(relay, 1) == 0, text(relay, 1)[-150:])
    ok &= check("Bob is refused on board Alpha", text(relay, 2).count(b"Invalid handle") >= 1 and prompts(relay, 2) == 0, text(relay, 2)[-150:])
    print("ALL PASSED" if ok else "FAILED")
    return ok


if __name__ == "__main__":
    sys.exit(0 if main() else 1)
