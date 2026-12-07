#!/usr/bin/env python3
"""The nightly maintenance: old log files are deleted at the set hour, a few at a time; MAINT.CFG; the sysop command."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import Uci, run_scenario, check
import boardsim, muxsim

CFG = b"NAME=My BBS\r\nHOST=10.0.0.5\r\nPORT=6401\r\n"
L = "LOCAL/DATA/LOG/"


def run(prg, time_text, extra, steps=14_000_000, quit_after=2_500_000):
    uci = Uci()
    uci.time_text = time_text
    relay = muxsim.Relay(uci)
    cnt = {"n": 0}
    def step(mc):
        relay.pump()
        if relay.count(3, 2) >= 1:
            cnt["n"] += 1
            if cnt["n"] == quit_after:
                mc.keys += mc.quit_key
    vfs = muxsim.machine(boardsim.systext() | {b"BBS.CFG": CFG})
    vfs.update({k.encode(): v for k, v in extra.items()})
    mc, done = run_scenario(prg, uci, b"", steps=steps, on_step=step, vfs=vfs)
    return uci, mc, done


def logs(uci):
    pre = "/FLASH/U64BBS/" + L
    return sorted(f[len(pre):] for f in uci.files if f.startswith(pre))


def main():
    prg = boardsim.build(2)
    ok = True
    base = {L + n: b"x\r\n" for n in ("20261001.TXT", "20251231.TXT", "20260101.TXT", "20261110.TXT", "20261127.TXT", "NOTES.TXT", "20250101.BAK", "20250102.txt")}
    print("maint 1: 04:00 on 2026/11/28: files older than 30 days go, the others stay")
    uci, mc, done = run(prg, b"Sat 2026/11/28 04:00:30", base)
    got = logs(uci)
    ok &= check("finished", done, "")
    ok &= check("the old logs are deleted", all(n not in got for n in ("20261001.TXT", "20251231.TXT", "20260101.TXT", "20250102.txt")), got)
    ok &= check("the recent ones, today's and other files stay", all(n in got for n in ("20261110.TXT", "20261127.TXT", "NOTES.TXT", "20250101.BAK")), got)
    ok &= check("the event is in the log", any(b"MAINT OLD LOGS DELETED" in bytes(v) for k, v in uci.files.items() if "/LOG/" in k), got)
    print("maint 2: another hour: nothing is deleted")
    uci, mc, done = run(prg, b"Sat 2026/11/28 09:00:30", base)
    got = logs(uci)
    ok &= check("all files are still there", all(n in got for n in base_names(base)), got)
    print("maint 3: MAINT.CFG: HOUR=9, LOGDAYS=10")
    cfg = dict(base)
    cfg["LOCAL/DATA/MAINT.CFG"] = b"hour=9\r\nLOGDAYS=10\r\n"
    uci, mc, done = run(prg, b"Sat 2026/11/28 09:00:30", cfg)
    got = logs(uci)
    ok &= check("18 days old is deleted now", "20261110.TXT" not in got and "20261127.TXT" in got and "NOTES.TXT" in got, got)
    print("maint 4: more than ten old files: ten a minute")
    many = {L + "2025%02d%02d.TXT" % (m, d): b"x\r\n" for m in (1, 2) for d in range(1, 10)}
    many[L + "20261127.TXT"] = b"x\r\n"
    uci, mc, done = run(prg, b"Sat 2026/11/28 04:00:30", many)
    got = logs(uci)
    ok &= check("ten were deleted in the first slice, eight stay for the next minute", sorted(n for n in got if n.startswith("2025")) == ["20250202.TXT","20250203.TXT","20250204.TXT","20250205.TXT","20250206.TXT","20250207.TXT","20250208.TXT","20250209.TXT"], got)
    print("maint 5: the sysop types NIGHT at the prompt")
    import re
    class TUci(Uci):
        time_text = b"Sat 2026/11/28 09:00:30"
    muxsim.Uci = TUci
    seen = lambda n, text: (lambda r: text in re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(n)))
    vfs = boardsim.systext()
    vfs[b"LOCAL/DATA/USERS"] = boardsim.users_file(boardsim.user_rec(b"Boss", b"secret", 1, 3), boardsim.user_rec(b"Bob", b"secret"))
    vfs.update({k.encode(): v for k, v in base.items()})
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.1")),
        (boardsim.probed(1), lambda r, mc: r.send(0, 1, boardsim.ANSI_REPLY)),
    ] + boardsim.login(1, b"boss") + [
        (seen(1, b"Main: "), lambda r, mc: r.send(0, 1, b"night\r")),
        (seen(1, b"Old logs deleted."), lambda r, mc: r.send(0, 1, b"\r")),
        (seen(1, b"Main: ") , muxsim.stop),
    ]
    mc, done, relay, uci, finished = muxsim.run(prg, script, steps=150_000_000, vfs=vfs)
    got = logs(uci)
    ok &= check("NIGHT: the sysop is told and the old logs are gone", done and finished and "20261001.TXT" not in got and "20261110.TXT" in got, got)
    print("maint 6: a caller (level 1) does not get NIGHT")
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.1")),
        (boardsim.probed(1), lambda r, mc: r.send(0, 1, boardsim.ANSI_REPLY)),
    ] + boardsim.login(1, b"bob") + [
        (seen(1, b"Main: "), lambda r, mc: r.send(0, 1, b"night\r")),
        (lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).count(b"Main: ") >= 2, muxsim.stop),
    ]
    mc, done, relay, uci, finished = muxsim.run(prg, script, steps=150_000_000, vfs=vfs)
    ok &= check("NIGHT refused for a caller: the logs stay", done and finished and "20261001.TXT" in logs(uci), logs(uci))
    print("mail 1: mail comes in for a caller who is idle at the prompt: the notice comes at once")
    from sim import Uci as _U
    lab = {}
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.1")),
        (boardsim.probed(1), lambda r, mc: r.send(0, 1, boardsim.ANSI_REPLY)),
    ] + boardsim.login(1, b"bob") + [
        (seen(1, b"Main: "), lambda r, mc: mc.mem.__setitem__(boardsim.sim.read_labels(prg)["n_newm"] + 1, 1)),
        (seen(1, b"You have new mail."), lambda r, mc: None),
        (lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1)).split(b"You have new mail.")[-1].count(b"Main: ") >= 1, muxsim.stop),
    ]
    mc, done, relay, uci, finished = muxsim.run(prg, script, steps=150_000_000, vfs=vfs)
    ok &= check("the notice came while idle, and the prompt is back after it", done and finished)
    print("logon: the Enter after the password is echoed at once")
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.1")),
        (boardsim.probed(1), lambda r, mc: r.send(0, 1, boardsim.ANSI_REPLY)),
    ] + boardsim.login(1, b"bob") + [
        (seen(1, b"Main: "), muxsim.stop),
    ]
    mc, done, relay, uci, finished = muxsim.run(prg, script, steps=150_000_000, vfs=vfs)
    d = relay.data_for(1)
    i = d.find(b"******")
    ok &= check("CR LF straight after the stars, then the welcome screen", d[i + 6:i + 8] == b"\r\n", d[i:i + 20])
    print("ALL PASSED" if ok else "FAILURES")
    sys.exit(0 if ok else 1)


def base_names(b):
    return [k[len(L):] for k in b]


main()
