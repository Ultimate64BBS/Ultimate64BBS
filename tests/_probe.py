import sys,os
sys.path.insert(0,'tests')
import cfgsim, boardsim
from cfgsim import *
prg=boardsim.build(2)
D,E,B=b"\x11",b"\r",b"\x5f"
keys=eval(sys.argv[1],{"D":D,"E":E,"B":B,"pet":pet}) if len(sys.argv)>1 else b""
uci=Uci()
n=[0]
def stop(mc):
    uci.dirs.add('/FLASH/ALT')
    n[0]+=1
    if n[0]==int(sys.argv[2]) if len(sys.argv)>2 else 3_000_000:
        mc.keys+=mc.quit_key
mc,done=run_scenario(prg,uci,keys,steps=8_000_000,vfs=({} if os.environ.get("EMPTY") else dict(SEED1)),on_step=stop)
print(plain(screen_text(mc)))
print(mc.vfs.get(b"U64BBS.CFG"))
