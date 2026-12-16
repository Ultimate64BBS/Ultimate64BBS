#!/usr/bin/env python3
"""Pause and abort in a text screen (run_screen, src/board.asm): Ctrl-S holds the text until a key comes,
Space ends the screen and returns to the prompt. The [UNKNOWN] screen of MAIN is made long here (one line per
number), so an unknown command shows it through run_screen.
Usage: tests/pausesim.py"""
import os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import check, ROOT
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import modstrip
from boardsim import P, login, probed, systext, build, user_rec, users_file, ANSI_REPLY
from muxsim import run, stop

LINES = 400
TEXT = b"".join(b"LINE %03d\r\n" % i for i in range(1, LINES + 1))


def waiter(n):
    """a step condition that holds after n looks at the relay (every 64 instructions)"""
    c = [0]

    def cond(r):
        c[0] += 1
        return c[0] >= n
    return cond


def vfs_for():
    fs = dict(systext())
    main = modstrip.read(os.path.join(ROOT, "system", "main", "MODULE.TXT"))
    main = re.sub(rb"\[CC[A-Z0-9]*\]\r?\n.*?(?=\r?\n\[|\Z)", b"", main, flags=re.S)   # (the conference texts are not needed here: the whole module with the 4,000 bytes of text must fit the 9,216 byte screen buffer)
    i = main.index(b"[UNKNOWN]")
    j = main.find(b"\n[", i)                      # (the next section, wherever it is: the order of the sections does not matter)
    fs[P("MODULE.TXT", "MAIN")] = main[:i] + b"[UNKNOWN]\r\nSTART\r\n" + TEXT + b"END\r\n\r\n" + (main[j + 1:] if j > 0 else b"")
    fs[b"LOCAL/USERS"] = users_file(user_rec(b"Bob", b"secret"))
    return fs


def strip(r):
    return re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))


def connect():
    return [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ]


def unknown_command(r, mc):
    r.send(0, 1, b"x\r\n")


def pause_scenario(prg):
    print("scenario PAUSE: Ctrl-S holds the text, any key goes on")
    snap = {}

    def take(r, mc):
        snap["len"] = len(strip(r))

    def resume(r, mc):
        snap["held"] = len(strip(r)) - snap["len"]
        r.send(0, 1, b"x")

    script = connect() + login(1) + [
        (lambda r: b"Main" in strip(r), unknown_command),
        (lambda r: b"LINE 010" in strip(r), lambda r, mc: r.send(0, 1, b"\x13")),
        (waiter(4500), take),                # the pause has taken effect by now (the keys are looked at every 16th pass)
        (waiter(1500), resume),              # 1500 more looks: the text must not have moved
        (lambda r: b"END" in strip(r), stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs_for(), steps=300_000_000)
    t = strip(relay)
    ok = check("finished", done and finished, t[-200:])
    ok &= check("the text stopped at the pause", snap.get("held") == 0, str(snap))
    ok &= check("the rest came after the key", b"LINE 400" in t and t.find(b"END") > t.find(b"LINE 400"), t[-200:])
    return ok


def abort_scenario(prg):
    print("scenario ABORT: Space ends the text and returns to the prompt")
    script = connect() + login(1) + [
        (lambda r: b"Main" in strip(r), unknown_command),
        (lambda r: b"LINE 010" in strip(r), lambda r, mc: r.send(0, 1, b" ")),
        (lambda r: b"Main" in strip(r).split(b"LINE 010")[-1], stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs_for(), steps=300_000_000)
    t = strip(relay)
    after = t.split(b"LINE 010")[-1]
    ok = check("finished", done and finished, t[-200:])
    ok &= check("the text was cut short", b"LINE 400" not in t and b"END" not in t, t[-200:])
    ok &= check("the prompt came back after the abort", b"Main" in after, after[:200])
    raw = relay.data_for(1)
    ok &= check("Q 1 (the reset, ESC [ m) went out after the abort, before the prompt", b"\x1b[m" in raw[-120:raw.rfind(b"Main")], str(raw[-120:]))
    return ok


def main():
    prg = build(2)
    ok = pause_scenario(prg)
    ok &= abort_scenario(prg)
    print("PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
