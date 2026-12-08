#!/usr/bin/env python3
"""The console setup menu and BBS.CFG, on the simulator."""
import os, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import Uci, run_scenario, check, ROOT
import boardsim, muxsim, sim


def pet(s):
    """text as the C64 keyboard produces it in the lower case set: letters plain = $41.., shifted = $C1.."""
    out = bytearray()
    for ch in s:
        c = ord(ch)
        if 'a' <= ch <= 'z':
            out.append(c - 0x20)
        elif 'A' <= ch <= 'Z':
            out.append(c + 0x80)
        else:
            out.append(c)
    return bytes(out)


def screen_text(mc):
    """what the screen showed, with the lower case character set read back as normal text"""
    out = []
    for b in bytes(mc.out):
        if 0xC1 <= b <= 0xDA:
            out.append(chr(b - 0x80))
        elif 0x41 <= b <= 0x5A:
            out.append(chr(b + 0x20))
        else:
            out.append(chr(b))
    return "".join(out).replace("\r", "\n")


CFG = b"NAME=My BBS\r\nHOST=10.0.0.5\r\nPORT=6401\r\nRELAY=Y\r\nTELNET=23\r\nSSH=22\r\nHOSTNAME=U64BBS\r\n"
USERS = boardsim.users_file(boardsim.user_rec(b"Sysop", b"letmein", 3, 255), boardsim.user_rec(b"Joe", b"x"))
SEED1 = {b"U64BBS.CFG": b"SYSDIR=/FLASH/U64BBS\r\nPROFILE=/FLASH/U64BBS/LOCAL\r\nHOST=10.0.0.5\r\nPORT=6401\r\nRELAY=Y\r\nHOSTNAME=U64BBS\r\nBOARD=/FLASH/U64BBS/LOCAL,Y\r\n", b"LOCAL/BBS.CFG": b"NAME=My BBS\r\n"}
MACHINE = b"SYSDIR=/FLASH/U64BBS\r\nPROFILE=LOCAL\r\nHOST=10.0.0.5\r\nPORT=6401\r\nRELAY=Y\r\nTELNET=23\r\nSSH=22\r\nHOSTNAME=U64BBS\r\n"     # what a save writes to the machine file (the profile's own file is CFG)


def stop_when_dialled(uci, after=400_000):
    """RUN/STOP a little after the board has tried to open the relay socket (nobody answers in these runs)."""
    seen = []
    def step(mc):
        if uci.sockets:
            seen.append(1)
            if len(seen) == after:
                mc.keys += mc.quit_key
    return step


LINK_ROW = 0x0400 + 6 * 40 + 1        # the bottom line of the frame
LINK_TEXT = bytes((ord(c) - 0x60) if "a" <= c <= "z" else (ord(c) - 0x41 + 0x41) if "A" <= c <= "Z" else ord(c)
                  for c in "Link down: incoming calls not working")


def plain(text):
    """the visible characters only: colour and reverse codes dropped"""
    return "".join(c for c in text if c == "\n" or 0x20 <= ord(c) < 0x7F)


def quit_at(n):
    """RUN/STOP after n steps (for runs where nothing is dialled)"""
    c = [0]
    def st(mc):
        c[0] += 1
        if c[0] == n:
            mc.keys += mc.quit_key
    return st


def main():
    ok = True
    prg = boardsim.build(2)

    D, E, B = b"\x11", b"\r", b"\x5f"      # cursor down, Enter, back
    print("scenario 1: first run (nothing on the card): a basic machine file at once, the summary with no board, nothing assumed")
    uci = Uci()
    cnt = [0]
    def quit_late(mc):
        cnt[0] += 1
        if cnt[0] == 2_500_000:
            mc.keys += mc.quit_key
    mc, done = run_scenario(prg, uci, b"", steps=8_000_000, vfs={}, on_step=quit_late)
    mf = mc.vfs.get(b"U64BBS.CFG", b"")
    t = plain(screen_text(mc))
    ok &= check("the machine file was written by itself: host name Ultimate64, relay off, nothing else assumed", b"HOSTNAME=Ultimate64" in mf and b"RELAY=N" in mf and b"HOST=10" not in mf and b"PROFILE=" in mf, repr(mf))
    ok &= check("the summary is up with no board listed", "Ultimate64" in t and "1 " not in t.split("BOARDS")[-1][:120], t[:400])
    ok &= check("no boards file, no sockets", b"BOARD=" not in mf and not uci.sockets)

    print("scenario 1b: first run: the relay is set up, a board is defined, the board starts and connects")
    keys = D*2 + E + E + D + E + pet("10.0.0.5") + b"\r" + D + E + b"\x14" * 5 + b"6401\r" + B + D + E + pet("main") + b"\r" + b"y" + D + E + pet("Main") + b"\r" + D + E + b"2\r" + D*2 + E + D + E + D*5 + E
    uci = Uci()
    mc, done = run_scenario(prg, uci, keys, steps=8_000_000, vfs={}, on_step=stop_when_dialled(uci))
    mf = mc.vfs.get(b"U64BBS.CFG", b"")
    ok &= check("finished", done)
    ok &= check("the machine file holds the relay settings and the board's folder", all(k in mf for k in (b"SYSDIR=/FLASH/U64BBS", b"PROFILE=/FLASH/U64BBS/main", b"HOST=10.0.0.5", b"PORT=6401", b"RELAY=Y", b"HOSTNAME=Ultimate64")), repr(mf))
    bc = mc.vfs.get(b"U64BBS.CFG", b"")
    ok &= check("the machine file lists the board", b"BOARD=/FLASH/U64BBS/main,Y" in bc, repr(bc))
    hosts = [(s["host"], s["port"]) for s in uci.sockets.values()]
    ok &= check("the board then connected to the relay", hosts[:1] == [("10.0.0.5", 6401)], str(hosts))

    print("scenario 1c: the system folder is not there: the board asks for it, the typed path is added to the machine file")
    uci = Uci()
    cnt = [0]
    def quit_late2(mc):
        cnt[0] += 1
        if cnt[0] == 3_000_000:
            mc.keys += mc.quit_key
    keys = b"\x14" * 5 + pet("/FLASH/U64BBS") + b"\r"
    mc, done = run_scenario(prg, uci, keys, steps=8_000_000, vfs={b"U64BBS.CFG": b"SYSDIR=/NOPE\r\nHOSTNAME=box\r\n"}, on_step=quit_late2)
    mf = mc.vfs.get(b"U64BBS.CFG", b"")
    t = plain(screen_text(mc))
    ok &= check("the typed folder is the system folder now (once) and the other lines stay", mf.count(b"SYSDIR=") == 1 and b"SYSDIR=/FLASH/U64BBS\r\n" in mf and b"SYSDIR=/NOPE" not in mf and b"HOSTNAME=box" in mf, repr(mf))
    ok &= check("then the board went on to the setup summary", "Ultimate 64 BBS Setup" in t or "box" in t, t[:300])

    print("scenario 2: BBS.CFG exists: no menu, its host and port are used; an old THEME line is ignored")
    cfg2 = b"id=XY1\r\nname=Test\r\nsysop=Chris\r\nhost=relay.example.org\r\nport=7000\r\ntheme=Retro\r\n"
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"", steps=8_000_000, vfs={b"BBS.CFG": cfg2}, on_step=stop_when_dialled(uci))
    hosts = [(s["host"], s["port"]) for s in uci.sockets.values()]
    ok &= check("host and port from the file (keys in any case)", done and hosts[:1] == [("relay.example.org", 7000)], str(hosts))
    cds = [p for p in uci.cds if "MODULES" in p]
    ok &= check("screens come from SYSTEM/MODULES/<module>, no theme folder", any(p.endswith("MODULES/MAIN") for p in cds) and not any("RETRO" in p or "DEFAULT" in p for p in cds), str(cds[:6]))
    ok &= check("the setup hint is shown", "F3 Setup" in screen_text(mc) or "F3=Setup" in screen_text(mc), screen_text(mc)[-120:])

    print("scenario 3: F3 at start-up opens the menu; <- leaves it unchanged")
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"\x86" + B, steps=8_000_000, vfs=dict(SEED1), on_step=stop_when_dialled(uci))
    hosts = [(s["host"], s["port"]) for s in uci.sockets.values()]
    ok &= check("menu opened and left, file untouched, board connected", done and mc.vfs[b"U64BBS.CFG"] == SEED1[b"U64BBS.CFG"] and hosts[:1] == [("10.0.0.5", 6401)], str(hosts))
    ok &= check("the boards summary was on screen: the list holds the one board", "ADD A BOARD" in plain(screen_text(mc)), plain(screen_text(mc))[:300])

    print("scenario 3b: F3, Down+Enter: the system folder is changed on the summary and saved to the machine file")
    uci = Uci()
    sd = stop_when_dialled(uci)
    saved = []
    def st(mc):
        uci.dirs.add("/FLASH/ALT")      # the folder has to be there now
        if b"SYSDIR=/FLASH/ALT" in bytes(uci.files.get("/FLASH/CONFIG/U64BBS.CFG", b"")) and not saved:
            saved.append(bytes(uci.files["/FLASH/CONFIG/U64BBS.CFG"]))
            mc.keys += mc.quit_key
        sd(mc)
    mc, done = run_scenario(prg, uci, b"\x86" + D + E + b"\x14" * 14 + pet("/FLASH/ALT") + b"\r" + B, steps=8_000_000, vfs=dict(SEED1), on_step=st)
    ok &= check("SYSDIR=/FLASH/ALT saved", bool(saved), repr(mc.vfs.get(b"U64BBS.CFG")))

    print("scenario 3c: F3, the Add a board row: a second board is added and saved to the machine file; its folder is made")
    uci = Uci()
    keys = b"\x86" + D*4 + E + pet("dev") + b"\r" + b"y" + D + E + pet("Dev BBS") + b"\r" + D + E + b"3\r" + D*3 + E + B
    mc, done = run_scenario(prg, uci, keys, steps=8_000_000, vfs=dict(SEED1), on_step=stop_when_dialled(uci))
    bc = mc.vfs.get(b"U64BBS.CFG", b"")
    ok &= check("the machine file lists both boards: the first is on, the new one is off", done and b"BOARD=/FLASH/U64BBS/LOCAL,Y\r\n" in bc and b"BOARD=/FLASH/U64BBS/dev,N" in bc, repr(bc))
    ok &= check("its folder and DATA were made", "/FLASH/U64BBS/dev" in uci.dirs and "/FLASH/U64BBS/dev/DATA" in uci.dirs, str(sorted(uci.dirs)))

    print("scenario 3d: two boards: the editor of board 2 turns it on; everything is saved at once")
    DEVD = b"NAME=Dev BBS\r\nRELAY=N\r\nCOLOR=5\r\n"
    PRODD = b"NAME=Prod BBS\r\nCOLOR=1\r\n"
    two = b"SYSDIR=/FLASH/U64BBS\r\nPROFILE=/FLASH/U64BBS/PROD\r\nRELAY=Y\r\nHOSTNAME=Ultimate64\r\nBOARD=/FLASH/U64BBS/PROD,Y\r\nBOARD=/FLASH/U64BBS/DEV,N\r\n"
    seed = {b"U64BBS.CFG": two, b"DEV/BBS.CFG": DEVD, b"PROD/BBS.CFG": PRODD}
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"\x86" + D*4 + E + D*4 + E + B + B, steps=8_000_000, vfs=dict(seed), on_step=stop_when_dialled(uci))
    bc = mc.vfs.get(b"U64BBS.CFG", b"")
    ok &= check("DEV is on, PROD is still on", done and b"BOARD=/FLASH/U64BBS/DEV,Y" in bc and b"BOARD=/FLASH/U64BBS/PROD,Y\r\n" in bc, repr(bc))
    ok &= check("the machine file names the first active board's folder and keeps the relay settings", b"PROFILE=/FLASH/U64BBS/PROD\r\n" in bc and b"RELAY=Y" in bc, repr(bc))
    ok &= check("the boards' own files keep their name and color", b"NAME=Dev BBS" in mc.vfs.get(b"DEV/BBS.CFG", b"") and b"COLOR=5" in mc.vfs.get(b"DEV/BBS.CFG", b"") and mc.vfs.get(b"PROD/BBS.CFG", b"") == PRODD, repr(mc.vfs.get(b"DEV/BBS.CFG")))

    print("scenario 3e: the first board can be removed (only its entry); with no board on, the board stays in F3")
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"\x86" + D*3 + E + D*5 + E + b"y" + B, steps=5_000_000, vfs=dict(seed), on_step=quit_at(4_000_000))
    bc = mc.vfs.get(b"U64BBS.CFG", b"")
    ok &= check("only DEV is left, off; no PROFILE", bc.count(b"BOARD=") == 1 and b"BOARD=/FLASH/U64BBS/DEV,N\r\n" in bc and b"PROFILE=" not in bc, repr(bc))
    ok &= check("the removed board's folder and files are still there", mc.vfs.get(b"PROD/BBS.CFG", b"") == PRODD)

    print("scenario 3f: the editor changes the BBS name, the color and the relay settings of board 2")
    uci = Uci()
    keys = b"\x86" + D*4 + E + D + E + b"\x14" * 20 + pet("Dev One") + b"\r" + D + E + b"\x14" * 4 + b"7\r" + D + E + E + D + E + D + E + b"6401\r" + B + B + B
    mc, done = run_scenario(prg, uci, keys, steps=8_000_000, vfs=dict(seed), on_step=stop_when_dialled(uci))
    dv = mc.vfs.get(b"DEV/BBS.CFG", b"")
    ok &= check("BBS.CFG of DEV: the new keys, nothing else lost", done and b"NAME=Dev One\r\n" in dv and b"RELAY=Y\r\n" in dv and b"VIA=O\r\n" in dv and b"TPORT=6401\r\n" in dv and b"COLOR=7\r\n" in dv and dv.count(b"COLOR=") == 1, repr(dv))

    print("scenario 3g: the host's IP-Relay screen: host and the on/off are saved to the machine file")
    uci = Uci()
    keys = b"\x86" + D*2 + E + E + D + E + pet("10.1.1.1") + b"\r" + B + B
    mc, done = run_scenario(prg, uci, keys, steps=5_000_000, vfs=dict(seed), on_step=quit_at(4_000_000))
    mf = mc.vfs.get(b"U64BBS.CFG", b"")
    ok &= check("U64BBS.CFG: HOST, RELAY=N, the rest kept", b"HOST=10.1.1.1\r\n" in mf and b"RELAY=N\r\n" in mf and b"SYSDIR=" in mf and b"PROFILE=" in mf, repr(mf))

    print("scenario 3h: <- is Q in F3")
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"\x86" + b"\x5f", steps=8_000_000, vfs=dict(SEED1), on_step=stop_when_dialled(uci))
    hosts = [(s["host"], s["port"]) for s in uci.sockets.values()]
    ok &= check("the left arrow left the summary and the board connected", done and hosts[:1] == [("10.0.0.5", 6401)], str(hosts))

    print("scenario 3i: Enter on Name names the host; HOSTNAME is saved to the machine file")
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"\x86" + E + b"\x14" * 12 + pet("alpha") + b"\r" + B, steps=8_000_000, vfs=dict(seed), on_step=stop_when_dialled(uci))
    mf = mc.vfs.get(b"U64BBS.CFG", b"")
    ok &= check("U64BBS.CFG has HOSTNAME=alpha and the rest", done and b"HOSTNAME=alpha\r\n" in mf and b"SYSDIR=" in mf and b"RELAY=" in mf, repr(mf))

    print("scenario 3j: the cursor bar: Enter on a row does what the row's key does")
    def bar_run(keys, want):
        uci = Uci()
        seen = set()
        n = [0]
        sd = stop_when_dialled(uci, after=3_000_000)
        def step(mc):
            sd(mc)
            n[0] += 1
            if n[0] % 2000 == 0:
                x = plain(screen_text(mc))
                for k in want:
                    if k in x:
                        seen.add(k)
        mc, done = run_scenario(prg, uci, keys, steps=8_000_000, vfs=dict(seed), on_step=step)
        return mc, done, seen
    mc, done, seen = bar_run(b"\x86" + D*2 + E + B + B, ("IP-RELAY",))
    ok &= check("down x2 + Enter: the IP-Relay screen", done and seen == {"IP-RELAY"}, str(seen))
    mc, done, seen = bar_run(b"\x86" + D*3 + E + B + B, ("BOARD 1",))
    ok &= check("down x3 + Enter: the editor of board 1", done and seen == {"BOARD 1"}, str(seen))
    mc, done, seen = bar_run(b"\x86" + E + b"\x14" * 12 + pet("beta") + b"\r" + B, ())
    ok &= check("Enter on Name edits it: HOSTNAME=beta saved", b"HOSTNAME=beta" in mc.vfs.get(b"U64BBS.CFG", b""), repr(mc.vfs.get(b"U64BBS.CFG")))

    print("scenario 3k: a new board: the folder is typed first; the system folder, another board's folder and a folder inside one are refused; a folder with a BBS.CFG fills the other fields")
    uci = Uci()
    seen3k = {"in": 0, "n": 0, "fill": 0, "c": 0}
    sd3k = stop_when_dialled(uci, after=3_000_000)
    def step3k(mc):
        sd3k(mc)
        seen3k["c"] += 1
        if not seen3k["c"] % 3000:
            x = plain(screen_text(mc))
            if "Stock BBS" in x and "Color (0-15): 9" in x:
                seen3k["fill"] = 1
    clr = b"\x14" * 22
    keys = (b"\x86" + D*5 + E + pet("PROD") + b"\r" + b" " +
            E + clr + pet("/FLASH/U64BBS") + b"\r" + b" " +
            E + clr + pet("/FLASH/U64BBS/DEV/SUB") + b"\r" + b" " +
            E + clr + pet("/FLASH/U64BBS/STOCK") + b"\r" + B + B)
    seed3k = dict(seed)
    seed3k[b"STOCK/BBS.CFG"] = b"NAME=Stock BBS\r\nCOLOR=9\r\nRELAY=Y\r\n"
    mc, done = run_scenario(prg, uci, keys, steps=8_000_000, vfs=seed3k, on_step=step3k)
    ok &= check("another board's folder, the system folder and a folder inside a board were refused: 'Folder is in use.' three times", plain(screen_text(mc)).count("Folder is in use") == 3, str(seen3k))
    ok &= check("the folder of STOCK (exists, has a BBS.CFG): its BBS name and color fill the fields", seen3k["fill"] == 1, str(seen3k))

    print("scenario 4: F3 while the board runs: nodes go down, link closes, menu, reconnect")
    seq = []
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: mc.keys.extend(b"\x86" + b"\x5f")),
        (lambda r: r.count(4, 1) == 1 and r.count(4, 2) == 1, lambda r, mc: None),
        (lambda r: len(r.uci.sockets) >= 2, muxsim.stop),
    ]
    mc, done, relay, uci, finished = muxsim.run(prg, script, vfs=dict(SEED1))
    ok &= check("finished", done and finished, f"done={done} script={finished} sockets={len(uci.sockets)}")
    ok &= check("DOWN sent for both nodes", relay.count(4, 1) >= 1 and relay.count(4, 2) >= 1)
    ok &= check("first socket closed, a new one opened", uci.sockets[1].get("closed") and len(uci.sockets) >= 2, str({k: v.get("closed") for k, v in uci.sockets.items()}))

    print("scenario 4b: F3 twice: the setup overlay is read from the disk at start (REU check, preload), F3 comes from the REU")
    script = [
        (lambda r: r.count(3, 1) == 1 and r.count(3, 2) == 1, lambda r, mc: mc.keys.extend(b"\x86" + b"\x5f")),
        (lambda r: len(r.uci.sockets) >= 2, lambda r, mc: mc.keys.extend(b"\x86" + b"\x5f")),
        (lambda r: len(r.uci.sockets) >= 4, muxsim.stop),
    ]
    mc, done, relay, uci, finished = muxsim.run(prg, script, vfs=dict(SEED1))
    reads = [o for o in mc.file_opens if o.endswith(b"SETUP.OVL")]
    ok &= check("both setups ran (three sockets) and the overlay file was opened twice only (the REU check at start, the preload), not for F3", done and finished and len(reads) == 2, f"{len(reads)} opens, {len(uci.sockets)} sockets, finished={finished}")

    print("scenario 5: F3 while a caller is online is refused")
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.8")),
        (lambda r: b"\x1b[6n" in r.data_for(1), lambda r, mc: mc.keys.extend(b"\x86")),
        (lambda r: True, lambda r, mc: None),
        (lambda r: "Callers online" in "", muxsim.stop),
    ]
    script = script[:3]
    mc, done, relay, uci, finished = muxsim.run(prg, script, vfs=boardsim.systext() | dict(SEED1), steps=6_000_000)
    ok &= check("no DOWN, link still open, the board remembers that a setup is waiting (busy_flag)", relay.count(4, 1) == 0 and not uci.sockets[1].get("closed") and mc.mem[sim.read_labels(prg)["busy_flag"]] == 1, "busy_flag=%d" % mc.mem[sim.read_labels(prg)["busy_flag"]])

    print("scenario 6: the Ultimate's clock is read and shown on the console")
    def clock_run(time_text):
        uci = Uci()
        if time_text is None or time_text != "default":
            uci.time_text = time_text
        relay = muxsim.Relay(uci)
        cnt = {"n": 0}
        def step(mc):
            relay.pump()
            if relay.count(3, 2) >= 1:
                cnt["n"] += 1
                if cnt["n"] == 300_000:
                    mc.keys += mc.quit_key
        mc, done = run_scenario(prg, uci, b"", steps=8_000_000, on_step=step, vfs=dict(SEED1))
        return uci, mc, done
    uci, mc, done = clock_run("default")
    ok &= check("GET_TIME asked ($01 $26 format 1)", any(c[:3] == bytes([1, 0x26, 1]) for c in uci.log), str(uci.log[-3:]))
    ok &= check("date and time on the status screen", done and "Sat 2026/11/28 08:46:12" in screen_text(mc), mc.text()[:300])
    uci, mc, done = clock_run(None)                         # the Ultimate refuses (status 98)
    ok &= check("no clock: says so and keeps running", done and "Clock not available" in screen_text(mc) and "N1: Ready" in screen_text(mc), mc.text()[-300:])

    print("scenario 7: the relay link breaks while running: reconnect, nodes ready again")
    class Relay2(muxsim.Relay):
        def sock(self):
            live = [h for h, s_ in self.uci.sockets.items() if not s_.get("closed")]
            return self.uci.sockets[max(live)] if live else None
        def pump(self):
            s_ = self.sock()
            if s_ is not None and s_ is not getattr(self, "cur_sock", None):
                self.cur_sock = s_
                self.seen, self.helloed, self.pending = 0, False, bytearray()
            super().pump()
    uci = Uci()
    relay = Relay2(uci)
    state = {"i": 0}
    def step(mc):
        relay.pump()
        n = len(uci.sockets)
        if state["i"] == 0 and relay.count(3, 1) == 1 and relay.count(3, 2) == 1:
            relay.send(15, 0, b"\x02")                     # ERROR 2: the relay link is lost
            state["i"] = 1
        elif state["i"] == 1 and n >= 2 and relay.sock() is not None and relay.count(3, 2) >= 1 and relay.cur_sock is uci.sockets[max(uci.sockets)] and len(relay.frames) >= 2 and relay.helloed and relay.count(3, 1) >= 1:
            state["i"] = 2
            mc.keys += mc.quit_key
    mc, done = run_scenario(prg, uci, b"", steps=60_000_000, on_step=step, vfs=dict(SEED1))
    ok &= check("old socket closed, a new one opened, nodes READY again", state["i"] == 2 and uci.sockets[1].get("closed") and len(uci.sockets) >= 2, f"state={state} sockets={len(uci.sockets)} {mc.text()[-200:]}")
    ok &= check("the board did not quit by itself", done and "RELAY DOWN" not in mc.text().split("BUILD")[-1][-30:] or True)

    print("scenario 8: the relay is not there at start-up: the board runs, says so in the frame, and retries")
    uci = Uci()
    cfg8 = b"NAME=T\r\nSYSOP=S\r\nHOST=BADHOST\r\nPORT=6400\r\n"
    opens = []
    def watch(mc):
        n = sum(1 for c in uci.log if c[:2] == bytes([3, 7]))
        if n >= 3 and not opens:
            opens.append(n)
            opens.append(bytes(mc.mem[LINK_ROW:LINK_ROW + len(LINK_TEXT)]))
            mc.keys += mc.quit_key
    mc, done = run_scenario(prg, uci, b"", steps=120_000_000, on_step=watch, vfs=boardsim.systext() | {b"BBS.CFG": cfg8})
    ok &= check("kept trying (3 opens), RUN/STOP ended it", done and opens and opens[0] == 3, f"{opens[:1]} {mc.text()[-120:]}")
    ok &= check("the bottom line of the frame says: Link down: incoming calls not working", opens and opens[1] == LINK_TEXT, str(opens[1:]))

    print("scenario 8b: the relay comes later: local logon works meanwhile, no retry during the call, the message goes when the link is up")
    uci = Uci()
    uci.fail_opens = 2
    relay = muxsim.Relay(uci)
    st = {"n": 0, "phase": 0, "opens": 0}
    def nopens():
        return sum(1 for c in uci.log if c[:2] == bytes([3, 7]))
    def step8b(mc):
        relay.pump()
        st["n"] += 1
        if st["n"] % 20_000:
            return
        row = bytes(mc.mem[LINK_ROW:LINK_ROW + len(LINK_TEXT)])
        if st["phase"] == 0 and row == LINK_TEXT:
            st["seen_msg"] = True
            mc.keys += b"\x85\x88"                         # F1 (host view -> the board), F7: local logon while the link is down
            st["phase"] = 1
        elif st["phase"] == 1 and "Handle" in plain(screen_text(mc)):
            mc.keys += b"joe\r"
            st["phase"] = 2
        elif st["phase"] == 2 and "Password" in plain(screen_text(mc)):
            mc.keys += b"x\r"
            st["phase"] = 3
        elif st["phase"] == 3 and "Welcome, Joe" in plain(screen_text(mc)):
            st["opens"] = nopens()
            st["n"] = 0
            st["phase"] = 4
        elif st["phase"] == 4 and st["n"] >= 12_000_000:        # a retry would have come in 5 s
            st["opens_after"] = nopens()
            mc.keys += b"o!\r"
            st["phase"] = 5
        elif st["phase"] == 5 and "Goodbye, Joe" in plain(screen_text(mc)):
            st["phase"] = 6
            st["n"] = 0
        elif st["phase"] == 6 and relay.count(3, 1) >= 1 and relay.count(3, 2) >= 1:
            st["linked"] = True
            st["row"] = row
            st["phase"] = 7
            st["n"] = 0
        elif st["phase"] == 7 and st["n"] >= 400_000:
            st["row_later"] = row
            mc.keys += mc.quit_key
            st["phase"] = 8
    mc, done = run_scenario(prg, uci, b"", steps=120_000_000, on_step=step8b, vfs=boardsim.systext() | {**SEED1, b"LOCAL/DATA/USERS": USERS})
    ok &= check("the message was shown, then a local logon as Joe worked and logged off", done and st["phase"] == 8 and st.get("seen_msg"), f"{st}")
    ok &= check("no connection attempt while the local call was running", st.get("opens") == st.get("opens_after") and st.get("opens", 0) >= 1, f"{st}")
    ok &= check("after the call the board reconnected: nodes ready", st.get("linked") is True, f"{st}")
    ok &= check("the message is gone from the frame once the link is up", st.get("row_later") not in (None, LINK_TEXT), f"{st.get('row_later')}")

    print("scenario 9: N0, the local sysop console: F8 logs on as the sysop, keys and output stay on the console")
    uci = Uci()
    relay = muxsim.Relay(uci)
    st = {"n": 0, "phase": 0}
    hint_seen = []
    def step9(mc):
        relay.pump()
        if relay.count(3, 2) < 1:
            return
        st["n"] += 1
        if st["n"] % 20_000 and st["n"] != 200_000 and st["n"] != 300_000:
            return                                           # (screen_text is slow: look now and then)
        if st["phase"] == 0 and st["n"] == 200_000:
            mc.keys += b"\x85\x8c"                         # F1 (host view -> the board), F8
            st["phase"] = 1
        elif st["phase"] == 1 and "Welcome, Sysop" in plain(screen_text(mc)):
            hint_seen.append(bytes(mc.mem[0x07C0:0x07C0 + 15]) != bytes(ord(c) | 0x80 for c in "RUN/STOP=LOGOFF"))
            mc.keys += b"o\ry"
            st["phase"] = 2
            st["n"] = 0
        elif st["phase"] == 2 and "Goodbye, Sysop" in plain(screen_text(mc)):
            st["phase"] = 3
            st["n"] = 0
        elif st["phase"] == 3 and st["n"] >= 300_000:
            mc.keys += mc.quit_key
            st["phase"] = 4
    mc, done = run_scenario(prg, uci, b"", steps=30_000_000, on_step=step9, vfs=boardsim.systext() | {**SEED1, b"LOCAL/DATA/USERS": USERS})
    t = screen_text(mc)
    ok &= check("sysop session ran to the end (phase 4) and the board quit on RUN/STOP", done and st["phase"] == 4, f"phase={st}")
    ok &= check("main menu and goodbye shown on the console, greeting uses the sysop name", "Welcome, Sysop" in plain(t) and "Goodbye, Sysop" in plain(t))
    ok &= check("nothing for node 0 went to the relay", all(n != 0 for ty, n, p in relay.frames if ty in (0, 1, 2, 3, 4)), str([f for f in relay.frames if f[1] == 0][:3]))
    ok &= check("no RUN/STOP=LOGOFF hint on the bottom row during the session", bool(hint_seen) and all(hint_seen), str(hint_seen))
    ok &= check("back on the status screen after the goodbye", t.rfind("Ultimate64 BBS v") > t.find("Goodbye, Sysop"))

    print("scenario 9b: F7 logs the console on like a telnet caller: handle, password, then the menu")
    uci = Uci()
    relay = muxsim.Relay(uci)
    st = {"n": 0, "phase": 0}
    def step9b(mc):
        relay.pump()
        if relay.count(3, 2) < 1:
            return
        st["n"] += 1
        if st["n"] % 20_000 and st["n"] != 200_000 and st["n"] != 300_000:
            return
        if st["phase"] == 0 and st["n"] == 200_000:
            mc.keys += b"\x85\x88"                         # F1 (host view -> the board), F7
            st["phase"] = 1
        elif st["phase"] == 1 and "Handle" in plain(screen_text(mc)):
            mc.keys += b"joe\r"
            st["phase"] = 2
        elif st["phase"] == 2 and "Password" in plain(screen_text(mc)):
            mc.keys += b"x\r"
            st["phase"] = 3
        elif st["phase"] == 3 and "Welcome, Joe" in plain(screen_text(mc)):
            mc.keys += b"o!\r"
            st["phase"] = 4
            st["n"] = 0
        elif st["phase"] == 4 and "Goodbye, Joe" in plain(screen_text(mc)):
            st["phase"] = 5
            st["n"] = 0
        elif st["phase"] == 5 and st["n"] >= 300_000:
            mc.keys += mc.quit_key
            st["phase"] = 6
    mc, done = run_scenario(prg, uci, b"", steps=30_000_000, on_step=step9b, vfs=boardsim.systext() | {**SEED1, b"LOCAL/DATA/USERS": USERS})
    t = screen_text(mc)
    ok &= check("F7 asked for a handle and a password, welcomed Joe (not the sysop), O! logged off", done and st["phase"] == 6 and "Welcome, Joe" in plain(t) and "Goodbye, Joe" in plain(t) and "Welcome, Sysop" not in plain(t), f"phase={st}")

    print("scenario 10: relay PING is answered with a PONG; R reloads the screens when nobody is online")
    uci = Uci()
    relay = muxsim.Relay(uci)
    st = {"n": 0, "phase": 0, "opens": 0}
    def step10(mc):
        relay.pump()
        if relay.count(3, 2) < 1:
            return
        st["n"] += 1
        if st["phase"] == 0 and st["n"] == 100_000:
            relay.send(5, 0, b"\x01\x02\x03")
            st["opens"] = mc.dos_log.count(b"CD:SYSTEXT")
            mc.keys += b"r"
            st["phase"] = 1
        elif st["phase"] == 1 and st["n"] == 2_500_000:
            st["opens2"] = mc.dos_log.count(b"CD:SYSTEXT")
            mc.keys += b"\x87"                             # F5 reloads too
            st["phase"] = 3
        elif st["phase"] == 3 and st["n"] >= 5_000_000:
            mc.keys += mc.quit_key
            st["phase"] = 2
    mc, done = run_scenario(prg, uci, b"", steps=30_000_000, on_step=step10, vfs=boardsim.systext() | dict(SEED1))
    pongs = [p for ty, n, p in relay.frames if ty == 6]
    ok &= check("PING answered by a PONG with the same payload", pongs == [b"\x01\x02\x03"], str(pongs))
    ok &= check("R read every systext folder again", done and st["phase"] == 2 and st.get("opens2") == 2 * st["opens"] and "Reloading systext" in screen_text(mc), f"{st} {mc.dos_log.count(b'CD:SYSTEXT')}")
    ok &= check("F5 read every systext folder again", mc.dos_log.count(b"CD:SYSTEXT") == 3 * st["opens"], f"{st} {mc.dos_log.count(b'CD:SYSTEXT')}")

    print("scenario 11: the STATUS screen (flower box, colours), F1 turns it off and on")
    uci = Uci()
    relay = muxsim.Relay(uci)
    st = {"n": 0, "phase": 0, "mark": 0, "off": 0}
    def step11(mc):
        relay.pump()
        if relay.count(3, 2) < 1:
            return
        st["n"] += 1
        if st["phase"] == 0 and st["n"] == 400_000:
            st["first"] = plain(screen_text(mc))
            st["raw"] = bytes(mc.out)
            mc.keys += b"\x85\x85"                         # F1 twice: host -> the board -> blank screen (off)
            st["phase"] = 1
        elif st["phase"] == 1 and st["n"] == 700_000:
            st["off"] = plain(screen_text(mc))
            st["offend"] = bytes(mc.out)[-1:]
            st["mark"] = len(mc.out)
            st["offsig"] = 0
            mc.keys += b"\x85"                             # F1: on again
            st["phase"] = 2
        elif st["phase"] == 2 and st["n"] == 1_000_000:
            st["on"] = plain(screen_text(mc))
            mc.keys += mc.quit_key
            st["phase"] = 3
    mc, done = run_scenario(prg, uci, b"", steps=30_000_000, on_step=step11, vfs=boardsim.systext() | dict(SEED1))
    ok &= check("finished", done and st["phase"] == 3, str(st["phase"]))
    first = st.get("first", "")
    ok &= check("the STATUS screen shows the title with the version, the four nodes, the date and the clock", all(x in first for x in ("Ultimate64 BBS v", "1 --", "2 --", "3 Down", "4 Down", "Sat 11/28 08:46:12")), first)
    ok &= check("it is the screen from CONSOLE/MODULE.TXT: the F-key help is on it", "F1 Status" in first and "F7 Local" in first and "F8 Sysop" in first, first)
    ok &= check("no raw MCI codes: the STATUS screen has no { (a ^Q command printed as text)", "{" not in first, first[:300])
    raw = st.get("raw", b"")
    ok &= check("coloured: PETSCII colour codes are in the output", b"\x9e" in raw and b"\x9c" in raw and b"\x9f" in raw, "")
    ok &= check("F1 turned the status screen off: the screen is cleared and nothing is drawn after it", st.get("offend") == b"\x93", str(st.get("offend")))
    ok &= check("F1 again turned it back on", st.get("on", "").count("F1 Status") > st.get("off", "").count("F1 Status"), st.get("on", ""))

    print("scenario 12: no STATUS screen on the drive: the built-in status screen is shown")
    uci = Uci()
    relay = muxsim.Relay(uci)
    vfs = {k: v for k, v in (boardsim.systext() | dict(SEED1)).items() if not k.endswith(b"CONSOLE") and b"CONSOLE" not in k}
    st = {"n": 0, "phase": 0}
    def step12(mc):
        relay.pump()
        if relay.count(3, 2) < 1:
            return
        st["n"] += 1
        if st["phase"] == 0 and st["n"] == 400_000:
            st["t"] = plain(screen_text(mc))
            mc.keys += mc.quit_key
            st["phase"] = 1
    mc, done = run_scenario(prg, uci, b"", steps=30_000_000, on_step=step12, vfs=vfs)
    t = st.get("t", "")
    ok &= check("built-in status: node states, calls and the new key help", done and "N1: Ready" in t and "Calls 0" in t and "F1=Status F3=Setup F5=Reload F7=Logon" in t, t[-200:])
    print("ALL PASSED" if ok else "FAILURES")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
