#!/usr/bin/env python3
"""The profile folder (docs/profiles-plan.md, stage 1): with dos_prof set, every path that starts with LOCAL is made below it
(LOCAL -> /SD/PROD, LOCAL/DATA/LOG -> /SD/PROD/DATA/LOG); with it empty nothing changes (the other suites run that way)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import Uci, run_scenario, check, read_labels
import boardsim

PROF = b"/SD/PROD\x00"


def main():
    ok = True
    prg = boardsim.build(2)
    lab = read_labels(prg)
    seen = []

    def step(mc):
        if not seen and mc.mpu.pc == lab["log_init"]:    # (dos_init has run: it empties dos_prof)
            seen.append(1)
            for i, b in enumerate(PROF):
                mc.mem[lab["dos_prof"] + i] = b
            uci.dirs.add("/SD")

    print("scenario 1: dos_prof = /SD/PROD: the folders and the log go there")
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"", steps=6_000_000, vfs=boardsim.systext() | {b"BBS.CFG": boardsim.CFG}, on_step=step)
    ok &= check("the profile folder was made", "/SD/PROD" in uci.dirs, sorted(uci.dirs))
    ok &= check("DATA and LOG below it", "/SD/PROD/DATA" in uci.dirs and "/SD/PROD/DATA/LOG" in uci.dirs, sorted(uci.dirs))
    ok &= check("the log is written there", any(p.startswith("/SD/PROD/DATA/LOG/") for p in uci.files), sorted(uci.files)[:8])
    ok &= check("nothing new below the board's own LOCAL", not any(d.startswith("/FLASH/U64BBS/LOCAL/DATA/") for d in uci.dirs), sorted(uci.dirs))
    print("ALL PASSED" if ok else "FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
