#!/usr/bin/env python3
"""Runs build/muxdemo on the simulator against a mock relay speaking the
mux protocol (docs/mux-protocol.md)."""
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sim
from sim import Uci, run_scenario, check, ROOT


def build(nodes):
    env = dict(os.environ, PROG="muxdemo", VERSION=f"sim{nodes}", DEMO_NODES=str(nodes), BOOTSECS="0")
    subprocess.check_call(["sh", os.path.join(ROOT, "build.sh")], env=env, stdout=subprocess.DEVNULL)
    return os.path.join(ROOT, "build", f"muxdemo-sim{nodes}.prg")


class Relay:
    """The relay's side of socket 1: parses what the BBS wrote, lets a script react."""

    def __init__(self, uci, max_nodes=4):
        self.uci = uci
        self.max_nodes = max_nodes
        self.seen = 0
        self.helloed = False
        self.hello = b""
        self.frames = []                     # (type, node, payload) from the BBS
        self.pending = bytearray()

    def sock(self):
        return self.uci.sockets.get(1)

    def send(self, typ, node, payload=b""):
        self.sock()["inbox"] += bytes([(typ << 4) | node, len(payload)]) + payload

    def pump(self):
        s = self.sock()
        if not s:
            return
        w = s["written"]
        new = bytes(w[self.seen:])
        self.seen = len(w)
        self.pending += new
        n = self.hello_len()
        if not self.helloed and n and len(self.pending) >= n:
            self.hello = bytes(self.pending[:4])
            self.hello_full = bytes(self.pending[:n])
            boards = self.pending[4]
            del self.pending[:n]
            self.helloed = True
            nodes = min(self.hello[3], self.max_nodes)
            s["inbox"] += bytes([0xFF, 0x03, 2, nodes, boards] + [0] * boards)    # version 2: every board registered
        while self.helloed and len(self.pending) >= 2 and len(self.pending) >= 2 + self.pending[1]:
            ctl, n = self.pending[0], self.pending[1]
            self.frames.append((ctl >> 4, ctl & 15, bytes(self.pending[2:2 + n])))
            del self.pending[:2 + n]

    def hello_len(self):
        """the length of the version 2 hello at the start of pending (0 until all of it is there): FF 03 02 nodes boards, the host name, then each board"""
        p = self.pending
        if len(p) < 6 or len(p) < 6 + p[5]:
            return 0
        o = 6 + p[5]
        for _ in range(p[4]):
            o += 4
            for _ in range(3):                # name, busy, offline: a length byte and the text
                if len(p) <= o:
                    return 0
                o += 1 + p[o]
        return o if len(p) >= o else 0

    def data_for(self, node):
        return b"".join(p for t, n, p in self.frames if t == 0 and n == node)

    def count(self, typ, node):
        return sum(1 for t, n, p in self.frames if t == typ and n == node)


def machine(vfs):
    """the simulators were written when BBS.CFG held everything: give the board the machine file (U64BBS.CFG) and its own
    BBS.CFG (in the LOCAL board folder) made from it, so it starts the way it does on the real board"""
    vfs = dict(vfs or {})
    if b"U64BBS.CFG" in vfs or b"BBS.CFG" not in vfs:
        return vfs
    keep = []
    for ln in vfs[b"BBS.CFG"].split(b"\n"):
        k = ln.split(b"=")[0].strip().upper()
        if k in (b"HOST", b"PORT", b"RELAY", b"HOSTNAME"):
            keep.append(ln.strip())
    vfs[b"U64BBS.CFG"] = (b"SYSDIR=/FLASH/U64BBS" + b"\r\n" + b"PROFILE=/FLASH/U64BBS/LOCAL" + b"\r\n" + b"\r\n".join(keep) + b"\r\n" +
                          b"BOARD=/FLASH/U64BBS/LOCAL,YD" + b"\r\n")
    vfs[b"LOCAL/BBS.CFG"] = vfs[b"BBS.CFG"]
    return vfs


class Stalled(Exception):
    pass


# A scenario that waits for text that never comes would run to its step limit (hundreds of millions of instructions, many minutes):
# it stops after STALL instructions without the script moving on one step, and says where it waits.
STALL = int(os.environ.get("STALL", 60_000_000))


import collections
HIST = collections.deque(maxlen=300)

def run(prg, script, nodes_cap=4, steps=int(os.environ.get("STEPS", 150_000_000)), vfs=None, uci_args=None):
    vfs = machine(vfs)
    uci = Uci(**(uci_args or {}))
    sim.seed_dos(uci, vfs)
    relay = Relay(uci, nodes_cap)
    state = {"i": 0, "mc": None, "at": 0}

    tick = [0]

    def step(mc):
        tick[0] += 1
        HIST.append(mc.mpu.pc)
        if tick[0] & 63:                    # look at the relay every 64 instructions: the conditions rescan the caller's whole output
            return
        state["mc"] = mc
        relay.pump()
        if state["i"] < len(script):
            cond, act = script[state["i"]]
            if cond(relay):
                act(relay, mc)
                state["i"] += 1
                state["at"] = tick[0]
            elif tick[0] - state["at"] > STALL:
                raise Stalled()
        elif tick[0] - state["at"] > STALL:
            raise Stalled()                  # (the script is done but the board never ended: the last step should stop it)

    try:
        mc, done = run_scenario(prg, uci, b"", steps=steps, on_step=step, vfs=vfs)
    except Stalled:
        mc, done = state["mc"], False
        tail = b"".join(relay.data_for(n)[-80:] for n in range(1, 3))
        print("  STALLED: step %d of %d did not happen within %d instructions (set STALL=n to wait longer); the callers' last output: %r"
              % (state["i"] + 1, len(script), STALL, tail))
    return mc, done, relay, uci, state["i"] == len(script)


def stop(relay, mc):
    mc.keys += mc.quit_key


def main():
    ok = True
    prg = build(2)

    print("scenario A: two nodes, a call on node 2, echo, Q hangs up, node ready again")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: r.send(1, 2, b"\x00" + b"10.0.0.7")),
        (lambda r: b"WELCOME TO NODE 2" in r.data_for(2), lambda r, mc: r.send(0, 2, b"ab")),
        (lambda r: r.data_for(2).endswith(b"ab"), lambda r, mc: r.send(0, 2, b"Q")),
        (lambda r: r.count(2, 2) == 1 and r.count(3, 2) == 2, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.8")),
        (lambda r: b"WELCOME TO NODE 1" in r.data_for(1), lambda r, mc: r.send(2, 1)),   # caller drops
        (lambda r: r.count(3, 1) == 2, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script)
    ok &= check("finished", done and finished, f"done={done} script={finished} frames={relay.frames[-6:]}")
    ok &= check("hello is FF 03 02 02", relay.hello == bytes([0xFF, 3, 2, 2]), relay.hello.hex())
    ok &= check("READY for nodes 1 and 2 at start", relay.count(3, 1) >= 1 and relay.count(3, 2) >= 1)
    ok &= check("greeting to node 2 only", b"WELCOME TO NODE 2" in relay.data_for(2) and b"NODE 1" not in relay.data_for(2))
    ok &= check("typed bytes echoed", b"ab" in relay.data_for(2).split(b"TYPE; Q TO LEAVE\r")[-1])
    ok &= check("Q: BYE sent, HANGUP, READY again", b"BYE" in relay.data_for(2) and relay.count(2, 2) == 1 and relay.count(3, 2) == 2)
    ok &= check("caller dropping: node 1 READY again, no HANGUP from us", relay.count(3, 1) == 2 and relay.count(2, 1) == 0)
    ok &= check("DOWN for both nodes at RUN/STOP", relay.count(4, 1) == 1 and relay.count(4, 2) == 1)
    ok &= check("colors restored", mc.mem[0xD020] == 0x0E)
    ok &= check("screen shows state and a call count", "CALLS 2" in mc.text() and "N1 " in mc.text(), mc.text()[-120:])

    print("scenario B: frames split over reads, PING answered, big caller input, relay nodes lowered")
    prg4 = build(4)
    big = bytes(b"ABCDEFGHIJKLMNOPRSTUVWXYZ"[i % 25] for i in range(300))   # no Q: that hangs up
    parts = []

    def split_call(r, mc):
        f = bytes([0x11, 9, 0]) + b"10.0.0.9"        # CALL on node 1, in two pieces
        r.sock()["inbox"] += f[:2]
        parts.append(f[2:])

    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(5, 0, b"\x01\x02\x03")),
        (lambda r: any(t == 6 for t, n, p in r.frames), split_call),
        (lambda r: True, lambda r, mc: r.sock()["inbox"].extend(parts[0])),
        (lambda r: b"WELCOME TO NODE 1" in r.data_for(1), lambda r, mc: [r.send(0, 1, big[:255]), r.send(0, 1, big[255:])]),
        (lambda r: len(r.data_for(1).split(b"TYPE; Q TO LEAVE\r")[-1]) >= 300, stop),
    ]
    mc, done, relay, uci, finished = run(prg4, script, nodes_cap=3)
    pong = [p for t, n, p in relay.frames if t == 6]
    ok &= check("finished", done and finished, f"done={done} script={finished}")
    ok &= check("hello asked for 4, relay lowered to 3: READY for 1-3 only", relay.hello[3] == 4 and relay.count(3, 3) >= 1 and relay.count(3, 4) == 0)
    ok &= check("PING got a PONG with the same payload", pong == [b"\x01\x02\x03"], str(pong))
    ok &= check("CALL split across reads still starts the call", b"WELCOME TO NODE 1" in relay.data_for(1))
    echoed = relay.data_for(1).split(b"TYPE; Q TO LEAVE\r")[-1]
    ok &= check("300 typed bytes echoed in order (one frame per batch)", echoed == big, f"{len(echoed)} bytes")

    print("scenario C: no relay answer, bad hello, relay ERROR")
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"")
    ok &= check("silent relay: MUX OPEN FAILED ERR $FE", done and "MUX OPEN FAILED ERR $FE" in mc.text(), mc.text()[-100:])

    uci = Uci()
    r = Relay(uci)

    def err(mc):
        s = uci.sockets.get(1)
        if s and not r.helloed and len(s["written"]) >= 4:
            r.helloed = True
            s["inbox"] += bytes([0xF0, 1, 3])             # ERROR 3: version
    mc, done = run_scenario(prg, uci, b"", on_step=err)
    ok &= check("relay ERROR in place of the hello: failed cleanly", done and "MUX OPEN FAILED" in mc.text())

    uci = Uci()
    r = Relay(uci)
    sent = []

    def later_err(mc):
        r.pump()
        if r.count(3, 2) >= 1 and not sent:
            sent.append(1)
            r.send(15, 0, b"\x02")                        # ERROR 2 mid-run
    mc, done = run_scenario(prg, uci, b"", on_step=later_err)
    ok &= check("ERROR frame during the run ends it with its code", done and "LINK LOST ERR $02" in mc.text(), mc.text()[-100:])

    print("all passed" if ok else "FAILURES")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
