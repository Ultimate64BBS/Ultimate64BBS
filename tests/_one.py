import sys,os
sys.path.insert(0,'tests')
import boardsim
from boardsim import *
prg=boardsim.build(2)
fs=boardsim.systext()
vfs=dict(fs)
vfs[b"SYSTEM/OVERLAYS/03-INIT.OVL"] = b"XX\x00\x00\x4c\x00\xe0\x60"
mc, done, relay, uci, finished = run(prg, [], vfs=vfs, steps=30_000_000)
print("done",done,"pc",hex(mc.pc) if hasattr(mc,'pc') else '?')
print(console_text(mc)[-300:])
