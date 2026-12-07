import sys,os
sys.path.insert(0,'tests')
import boardsim, cfgsim
from cfgsim import *
from muxsim import run
prg=boardsim.build(2)
def boot(menu,users,name,color,extra=None):
    fs=boardsim.systext()
    fs[boardsim.P("MAIN.MEN","MAIN")]=menu
    fs[b"LOCAL/DATA/USERS"]=users
    fs[b"LOCAL/BBS.CFG"]=b"NAME="+name+b"\r\nCOLOR="+color+b"\r\n"
    fs[b"U64BBS.CFG"]=b"SYSDIR=/FLASH/U64BBS\r\nPROFILE=/FLASH/U64BBS/LOCAL\r\nHOST=10.0.0.5\r\nPORT=6401\r\nRELAY=Y\r\nHOSTNAME=U64BBS\r\nBOARD=/FLASH/U64BBS/LOCAL,YD\r\n"
    if extra: fs.update(extra)
    uci=Uci()
    mc,done=run_scenario(prg,uci,b"",steps=3_000_000,vfs=fs,on_step=stop_when_dialled(uci,after=100_000))
    return bytes(mc.mem[i] for i in range(65536)), mc, uci
print("A",flush=True)
A,_,_=boot(b"AAA 1 screen WHO\r\n",boardsim.users_file(boardsim.user_rec(b"Alice",b"x")),b"Alpha",b"2")
print("B",flush=True)
B,_,_=boot(b"BBB 1 screen WHO\r\nCCC 1 screen WHO\r\n",boardsim.users_file(boardsim.user_rec(b"Bob",b"x"),boardsim.user_rec(b"Carl",b"y")),b"Beta",b"7")
rng=[];start=None
for i in range(0x0800,0x10000):
    d=A[i]!=B[i]
    if d and start is None: start=i;last=i
    elif d: 
        if i-last>16: rng.append((start,last)); start=i
        last=i
if start is not None: rng.append((start,last))
for a,b in rng: print("%04X-%04X (%d)"%(a,b,b-a+1))
print("diff total", sum(1 for i in range(0x10000) if A[i]!=B[i]), len(A))
