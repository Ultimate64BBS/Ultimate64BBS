#!/usr/bin/env python3
"""dialog.py - an exploratory driver for the simulator: log a caller on, type a list of lines (each one when the previous line's prompt is back),
print what the board answered to each. Used to test the file bases and the message boards command by command (see tests/filesim.py).

    from dialog import dialog
    out = dialog(prg, vfs, ["ud", "1", "l", "q"], level=3)       # a list of (line, answer) pairs, answers stripped of the ANSI sequences

A prompt is a line that ends with ": " (or "? " / "(y/N) " / "> "); the next line is sent when output after the last one ends with one.
"""
import os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from muxsim import run, stop
from boardsim import login, probed, ANSI_REPLY, users_file, user_rec

LAST_MC = None
PAUSES = [0]
QUIET = int(os.environ.get("QUIET", "150"))
PROMPT = re.compile(rb"(: |\? |\(y/N\) |\(Y/n\) |> |\]: |continue>|paragraph\.\r?\n)$")


def strip(b):
    return re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", b)


def dialog(prg, vfs, lines, level=3, name=b"Boss", term=ANSI_REPLY, wait=None, tail=1):
    """lines: strings (sent with a carriage return) or bytes (sent as they are). Returns [(line, answer bytes)] and the run's results."""
    exps = [l[1].encode() if isinstance(l, tuple) else None for l in lines]    # a line may be (line, regex): wait for that text at the end instead of a prompt
    lines = [l[0] if isinstance(l, tuple) else l for l in lines]
    vfs = dict(vfs)
    vfs[b"LOCAL/USERS"] = users_file(user_rec(name, b"secret", 1, level), user_rec(b"Other", b"secret", 1, 1))
    st = {"mark": 0, "i": 0}
    answers = []

    quiet = {"len": -1, "n": 0, "hold": -1}

    def ready(r):                       # a prompt at the end, and nothing new for a while (a header like "From: " is not a prompt: its text follows)
        d = strip(r.data_for(1))
        if len(d) == quiet["hold"]:         # a key was sent and the board has not answered yet
            return False
        if len(d) != quiet["len"]:
            quiet["len"], quiet["n"] = len(d), 0
            return False
        quiet["n"] += 1
        if quiet["n"] >= QUIET and PAUSES[0] < 60:
            for tail, key in ((b"continue>", b"\r"), (b"Respond or Pass>", b"p")):    # reading pauses here: Enter goes on, p passes (the scenario's own lines come after)
                if d.endswith(tail):
                    PAUSES[0] += 1
                    r.send(0, 1, key)
                    quiet["len"], quiet["n"], quiet["hold"] = -1, 0, len(d)
                    return False
        e = exps[st["i"] - 1] if st["i"] > 0 else None
        if e is not None:
            return quiet["n"] >= QUIET and re.search(e, d[st["mark"]:]) is not None
        return quiet["n"] >= QUIET and len(d) > st["mark"] and PROMPT.search(d) is not None and not d.endswith(b"Password: ")

    def send(r, mc):
        d = strip(r.data_for(1))
        if st["i"] > 0:
            answers.append((lines[st["i"] - 1], d[st["mark"]:]))
        st["mark"] = len(d)
        quiet["hold"] = -1
        line = lines[st["i"]]
        st["i"] += 1
        r.send(0, 1, line if isinstance(line, bytes) else line.encode() + b"\r")

    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, term)),
    ] + login(1, name) + [(lambda r: strip(r.data_for(1)).count(b"Main: ") >= 1, lambda r, mc: st.__setitem__("mark", len(strip(r.data_for(1)))) or send(r, mc))]
    for _ in range(len(lines) - 1):
        script.append((ready, send))
    def last(r):
        return ready(r)
    def fin(r, mc):
        d = strip(r.data_for(1))
        answers.append((lines[-1], d[st["mark"]:]))
        stop(r, mc)
    script.append((last, fin))
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    global LAST_MC
    LAST_MC = mc
    return answers, (done and finished), relay, uci


def show(answers, width=110):
    for line, ans in answers:
        print(">>> %s" % (line if isinstance(line, str) else line))
        for l in ans.decode("latin1").replace("\r", "").split("\n"):
            if l.strip():
                print("    " + l[:width])
