import sys,os,time
sys.path.insert(0,'tests')
import boardsim, cfgsim
from cfgsim import *
prg=boardsim.build(2)
fs=boardsim.systext()
fs[b"U64BBS.CFG"]=b"SYSDIR=/FLASH/U64BBS\r\nPROFILE=/FLASH/U64BBS/LOCAL\r\nHOST=10.0.0.5\r\nPORT=6401\r\nRELAY=Y\r\nHOSTNAME=U64BBS\r\nBOARD=/FLASH/U64BBS/LOCAL,YD\r\n"
fs[b"LOCAL/BBS.CFG"]=b"NAME=Alpha\r\nCOLOR=2\r\n"
fs[b"LOCAL/DATA/USERS"]=boardsim.users_file(boardsim.user_rec(b"Alice",b"x"))
fs[boardsim.P("MAIN.MEN","MAIN")]=b"AAA 1 screen WHO\r\n"
uci=Uci()
sd=stop_when_dialled(uci,after=100000)
n=[0]
def st(mc):
    n[0]+=1
    if n[0]%500000==0:
        print(n[0], len(mc.out), len(uci.dos_log), len(uci.files), time.time(), flush=True)
mc,done=run_scenario(prg,uci,b"",steps=3_000_000,vfs=fs,on_step=lambda mc:(st(mc),sd(mc)))
print("done",done)
