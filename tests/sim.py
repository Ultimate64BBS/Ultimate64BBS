#!/usr/bin/env python3
"""Runs the assembled Ultimate64 BBS programs on a 6502 simulator (py65) with a
mock Ultimate Command Interface, so the UCI layer and the node logic can be
tested without hardware.

The mock follows the register behaviour in the Ultimate documentation. The
network target is faked: sockets, scripted incoming data, a name that does not
resolve, and a "blocking read" mode for the case the documentation leaves
open (what READ does when no data is waiting).

Usage: tests/sim.py            runs all scenarios
Needs: pip install py65, and 64tass (build.sh runs it).
"""
import glob
import os
import re
import subprocess
import sys

from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts"))
from ovlnames import ovl_file      # the overlay files are NN-NAME.OVL

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

CTRL, CMD, RESP, SDAT = 0xDF1C, 0xDF1D, 0xDF1E, 0xDF1F
IDLE, BUSY, LAST, MORE = 0x00, 0x10, 0x20, 0x30


class Reu:
    """Mock REU registers at $DF00-$DF0A: DMA between the C64 and a sparse REU memory
    that wraps at its size, as a smaller REU does. banks = 0: no REU (reads give $FF)."""

    def __init__(self, banks):
        self.banks = banks
        self.mem = {}
        self.regs = [0] * 11
        self.dma = []          # (command, c64, reu, length) seen

    def read(self, addr):
        if not self.banks:
            return 0xFF
        i = addr - 0xDF00
        if i == 0:
            v = self.regs[0]
            self.regs[0] = 0
            return v
        return self.regs[i]

    def write(self, addr, val, mem):
        if not self.banks:
            return
        i = addr - 0xDF00
        self.regs[i] = val
        if i == 1 and val & 0x80:
            self.run(val, mem)

    def run(self, cmd, mem):
        r = self.regs
        c64 = r[2] | (r[3] << 8)
        reu = r[4] | (r[5] << 8) | (r[6] << 16)
        n = (r[7] | (r[8] << 8)) or 0x10000
        self.dma.append((cmd, c64, reu, n))
        size = self.banks * 0x10000
        op = cmd & 3
        for k in range(n):
            a = (c64 + k) & 0xFFFF
            b = (reu + k) % size
            if op == 0:
                self.mem[b] = mem[a]
            elif op == 1:
                mem[a] = self.mem.get(b, 0)
            elif op == 2:
                t = self.mem.get(b, 0)
                self.mem[b] = mem[a]
                mem[a] = t
            elif self.mem.get(b, 0) != mem[a]:
                r[0] |= 0x20
        r[0] |= 0x40


class Uci:
    """Mock UCI register block plus a fake network target."""

    def __init__(self, present=True, block_reads=False, busy_polls=2, block_size=100, reu_banks=256):
        self.present = present
        self.reu = Reu(reu_banks)
        self.block_reads = block_reads
        self.busy_polls = busy_polls
        self.block_size = block_size
        self.state = IDLE
        self.error = False
        self.cmd = bytearray()
        self.blocks = []          # remaining response blocks: (data, status)
        self.resp = bytearray()
        self.stat = bytearray()
        self.busy_left = 0
        self.blocked = False
        self.sockets = {}         # handle -> dict(host, written, closed, inbox)
        self.fail_opens = 0       # the next this many OPEN_TCP commands fail (the relay is not there yet)
        self.next_handle = 1
        self.log = []             # commands seen
        self.aborts = 0
        self.errors_seen = 0
        self.max_open = 0

    # ---- register access -------------------------------------------------
    def read(self, addr):
        if addr == CMD:
            return 0xC9 if self.present else 0xFF
        if addr == CTRL:
            if self.state == BUSY:
                if not self.blocked:
                    if self.busy_left > 0:
                        self.busy_left -= 1
                    else:
                        self._next_block()
            v = self.state
            if self.state in (LAST, MORE):
                if self.resp:
                    v |= 0x80
                if self.stat:
                    v |= 0x40
            if self.error:
                v |= 0x08
            if self.cmd_pending:
                v |= 0x01
            return v
        if addr == RESP:
            return self.resp.pop(0) if self.resp else 0
        if addr == SDAT:
            return self.stat.pop(0) if self.stat else 0
        return 0

    cmd_pending = False

    def write(self, addr, val):
        if addr == CMD:
            self.cmd.append(val)
        elif addr == CTRL:
            if val & 0x08:
                self.error = False
            if val & 0x04:
                self.aborts += 1
                self.state = IDLE
                self.blocked = False
                self.blocks = []
                self.resp.clear()
                self.stat.clear()
                self.cmd.clear()
            if val & 0x02:
                if self.state in (LAST, MORE):
                    self.resp.clear()
                    self.stat.clear()
                    if self.blocks:
                        self.state = BUSY
                        self.busy_left = self.busy_polls
                    else:
                        self.state = IDLE
            if val & 0x01:
                if self.state != IDLE:
                    self.error = True
                    self.errors_seen += 1
                else:
                    self._execute(bytes(self.cmd))
                    self.cmd.clear()
        return None

    # ---- response plumbing ----------------------------------------------
    def _next_block(self):
        data, status = self.blocks.pop(0)
        self.resp = bytearray(data)
        self.stat = bytearray(status)
        self.state = MORE if self.blocks else LAST

    def _reply(self, data=b"", status=b"00,OK"):
        chunks = [data[i:i + self.block_size] for i in range(0, len(data), self.block_size)] or [b""]
        self.blocks = [(c, b"") for c in chunks]
        self.blocks[-1] = (chunks[-1], status)
        self.state = BUSY
        self.busy_left = self.busy_polls
        return True

    # ---- the UCI DOS target ($01) and the Software IEC GET_FATNAME ($05 $22) ----
    ROOT = "/FLASH/U64BBS"

    def _dos_path(self, name):
        p = name if name.startswith("/") else self.dos_cwd.rstrip("/") + "/" + name
        return p

    def _dos(self, c):
        if not hasattr(self, "files"):
            self.files = {}
            self.dirs = {self.ROOT}
            self.dos_cwd = "/"
            self.dos_file = None
            self.dos_pos = 0
            self.dos_log = []
            self.opened = []
            self.cds = []
        self.dos_log.append(bytes(c[:48]))
        if c[0] == 0x05:
            if c[1] != 0x22:
                return None
            name = bytes(c[3:]).split(b"\0")[0].decode("latin1")
            return self._reply((self.ROOT + "/" + name + ".???").encode(), b"00,OK")
        op = c[1]
        if op == 0x11:                                  # CHANGE_DIR
            p = self._dos_path(bytes(c[2:]).split(b"\0")[0].decode("latin1"))
            self.cds.append(p)
            if p not in self.dirs:
                return self._reply(status=b"84,PATH DOESN'T EXIST")
            self.dos_cwd = p
            return self._reply()
        if op == 0x13:                                  # OPEN_DIR: the entries of the current folder, one per READ_DIR
            base = self.dos_cwd.rstrip("/") + "/"
            ents = []
            for d in sorted(self.dirs):
                if d.startswith(base) and "/" not in d[len(base):] and d != self.dos_cwd:
                    ents.append((0x10, d[len(base):]))
            for f in sorted(self.files):
                if f.startswith(base) and "/" not in f[len(base):]:
                    ents.append((0x20, f[len(base):]))
            self.dir_ents = ents
            return self._reply(status=b"00,OK" if ents else b"01,DIRECTORY EMPTY")
        if op == 0x14:                                  # READ_DIR
            if not getattr(self, "dir_ents", None):
                return self._reply(status=b"01,DIRECTORY EMPTY")
            # as the real device: one read brings every entry (an attribute byte and its name, nothing between them), and
            # reading again starts over instead of ending
            return self._reply(b"".join(bytes([a]) + n.encode() for a, n in self.dir_ents), b"00,OK")
        if op == 0x09:                                  # DELETE_FILE
            p = self._dos_path(bytes(c[2:]).split(b"\0")[0].decode("latin1"))
            if p in self.dirs and p != self.ROOT:           # an empty folder goes too (DELETE_FILE of a folder)
                if any(f.startswith(p + "/") for f in list(self.files) + list(self.dirs)):
                    return self._reply(status=b"85,DIRECTORY NOT EMPTY")
                self.dirs.discard(p)
                return self._reply()
            if p not in self.files:
                return self._reply(status=b"83,FILE NOT FOUND")
            del self.files[p]
            return self._reply()
        if op == 0x16:                                  # CREATE_DIR
            p = self._dos_path(bytes(c[2:]).split(b"\0")[0].decode("latin1"))
            if p in self.dirs:
                return self._reply(status=b"81,EXISTS")
            self.dirs.add(p)
            return self._reply()
        if op == 0x02:                                  # OPEN_FILE
            attrib = c[2]
            p = self._dos_path(bytes(c[3:]).split(b"\0")[0].decode("latin1"))
            if p.rsplit("/", 1)[0] not in self.dirs:
                return self._reply(status=b"84,PATH DOESN'T EXIST")
            if ("*" in p or "?" in p) and not attrib & 8:      # a wildcard in the name (the overlays: NN*.OVL): the first match, in name order
                import fnmatch
                d, pat = p.rsplit("/", 1)
                hit = sorted(f for f in self.files if f.rsplit("/", 1)[0] == d and fnmatch.fnmatchcase(f.rsplit("/", 1)[1], pat))
                if not hit:
                    return self._reply(status=b"83,FILE NOT FOUND")
                p = hit[0]
            if attrib & 8:
                self.files[p] = bytearray()
            elif p not in self.files:
                return self._reply(status=b"83,FILE NOT FOUND")
            self.opened.append(p)
            self.dos_file, self.dos_pos, self.dos_mode = p, 0, attrib
            return self._reply()
        if self.dos_file is None and op in (0x03, 0x04, 0x05, 0x06):
            return self._reply(status=b"85,NO FILE OPEN") if op != 0x03 else self._reply()
        if op == 0x03:
            self.dos_file = None
            return self._reply()
        f = self.files.get(self.dos_file)
        if op == 0x04:                                  # READ_DATA
            n = c[2] | (c[3] << 8)
            data = bytes(f[self.dos_pos:self.dos_pos + n])
            self.dos_pos += len(data)
            return self._reply(data, b"00,OK")
        if op == 0x05:                                  # WRITE_DATA
            data = bytes(c[4:])
            if len(f) < self.dos_pos:
                f.extend(bytes(self.dos_pos - len(f)))
            f[self.dos_pos:self.dos_pos + len(data)] = data
            self.dos_pos += len(data)
            return self._reply()
        if op == 0x07:                                  # FILE_INFO: the size first (4 bytes, low first)
            return self._reply(len(f).to_bytes(4, "little") + bytes(8), b"00,OK")
        if op == 0x06:                                  # FILE_SEEK
            self.dos_pos = c[2] | (c[3] << 8) | (c[4] << 16) | (c[5] << 24)
            return self._reply()
        return None

    def _execute(self, c):
        self.log.append(c)
        if len(c) >= 2 and c[0] == 0x01 and c[1] == 0x26:     # DOS GET_TIME (the Ultimate's clock)
            self.time_calls = getattr(self, "time_calls", 0) + 1
            if getattr(self, "time_text", b"Sat 2026/11/28 08:46:12") is None:
                return self._reply(status=b"98,FUNCTION PROHIBITED")
            return self._reply(getattr(self, "time_text", b"Sat 2026/11/28 08:46:12"))
        if len(c) >= 2 and c[0] in (0x01, 0x05):
            r = self._dos(c)
            if r is not None:
                return r
        if len(c) < 2 or c[0] != 0x03:
            return self._reply(status=b"81,INVALID PARAMS")
        op = c[1]
        if op == 0x01:                                  # IDENTIFY
            return self._reply(b"ULTIMATE-II NETWORK INTERFACE V1.0")
        if op == 0x07:                                  # OPEN_TCP
            port = c[2] | (c[3] << 8)
            host = c[4:].split(b"\0")[0].decode("latin1")
            if host.startswith("BAD") or self.fail_opens > 0:
                self.fail_opens = max(0, self.fail_opens - 1)
                return self._reply(status=b"84,UNRESOLVED HOST")
            h = self.next_handle
            self.next_handle += 1
            self.sockets[h] = dict(host=host, port=port, written=bytearray(),
                                   closed=False, inbox=bytearray(), reads=0)
            self.max_open = max(self.max_open, sum(1 for s in self.sockets.values() if not s["closed"]))
            return self._reply(bytes([h]))
        s = self.sockets.get(c[2]) if len(c) > 2 else None
        if op == 0x11 and s is not None:                # WRITE_SOCKET
            s["written"] += c[3:]
            n = len(c) - 3
            return self._reply(bytes([n & 255, n >> 8]))
        if op == 0x10 and s is not None:                # READ_SOCKET
            s["reads"] += 1
            if self.block_reads and not s["inbox"]:
                self.state = BUSY                       # never answers
                self.blocked = True
                return
            want = c[3] | (c[4] << 8)
            if not s["inbox"]:                          # as measured on a real Ultimate
                return self._reply(b"\xff\xff", b"02,NO DATA")
            data = bytes(s["inbox"][:want])
            del s["inbox"][:want]
            return self._reply(bytes([len(data) & 255, len(data) >> 8]) + data)
        if op == 0x09 and s is not None:                # CLOSE_SOCKET
            s["closed"] = True
            return self._reply()
        return self._reply(status=b"81,INVALID PARAMS")


class Machine:
    def __init__(self, prg, uci, keys=b""):
        self.uci = uci
        self.out = bytearray()
        self.keys = bytearray(keys)
        mem = ObservableMemory()
        self.mpu = MPU(memory=mem)
        if os.environ.get("JUNK"):                      # RAM that is not zero at power-on, as on the real machine: a variable the board forgot to initialise shows up
            import random
            rnd = random.Random(int(os.environ["JUNK"]))
            for i in range(0x0200, 0xD000):
                mem[i] = rnd.randrange(256)
        data = open(prg, "rb").read()
        addr = data[0] | (data[1] << 8)
        for i, b in enumerate(data[2:]):
            mem[addr + i] = b
        mem.subscribe_to_read(range(CTRL, SDAT + 1), lambda a: uci.read(a))
        mem.subscribe_to_write(range(CTRL, SDAT + 1), lambda a, v: uci.write(a, v))
        mem.subscribe_to_read(range(0xDF00, 0xDF0B), lambda a: uci.reu.read(a))
        mem.subscribe_to_write(range(0xDF00, 0xDF0B), lambda a, v: uci.reu.write(a, v, mem))
        self.mem = mem
        mem[0xD020] = 0x0E
        mem[0xD021] = 0x06
        mem[0x0286] = 0x0E
        self.vfs = {}
        self.mpu.pc = 0x080D                            # where SYS 2061 lands
        self.mpu.sp = 0xF0

    @property
    def file_opens(self):
        """the files the board opened on the DOS target, as names below its folder (the settings file as BBS.CFG)"""
        out = []
        for p in getattr(self.uci, "opened", []):
            if p == "/FLASH/CONFIG/U64BBSCFG.SEQ":
                out.append(b"BBS.CFG")
            else:
                out.append(p.replace(Uci.ROOT + "/", "", 1).encode())
        return out

    @property
    def dos_log(self):
        return getattr(self.uci, "dos_log", [])

    def jiffies(self):
        return (self.mpu.processorCycles // 17000) & 0xFFFFFF

    def _rts(self):
        m, mem = self.mpu, self.mem
        m.sp = (m.sp + 1) & 0xFF
        lo = mem[0x100 + m.sp]
        m.sp = (m.sp + 1) & 0xFF
        hi = mem[0x100 + m.sp]
        m.pc = ((hi << 8) | lo) + 1

    def text(self):
        t = bytes(self.out).replace(b"\x93", b"").replace(b"\r", b"\n")
        return t.decode("latin1")


def build(version, prompt="0"):
    env = dict(os.environ, VERSION=version, PROMPT=prompt, BOOTSECS="0")   # no wait at the end of the boot text
    subprocess.check_call(["sh", os.path.join(ROOT, "build.sh")], env=env, stdout=subprocess.DEVNULL)
    return os.path.join(ROOT, "build", f"socktest-{version}.prg")


def seed_dos(uci, vfs):
    """the files of the UCI DOS target: the board's folder is /FLASH/U64BBS. BBS.CFG and USERS are
    stored as BBS.CFG.SEQ and LOCAL/USERLIST.BIN (the SoftIEC adds .seq to sequential files)"""
    uci.files = {}
    uci.dirs = {Uci.ROOT, Uci.ROOT + "/LOCAL", Uci.ROOT + "/LOCAL"}
    uci.dos_cwd, uci.dos_file, uci.dos_pos, uci.dos_log = "/", None, 0, []
    uci.opened = []
    uci.cds = []
    for key, data in (vfs or {}).items():
        name = key.decode("latin1")
        if name == "BBS.CFG":
            uci.dirs.add("/FLASH/CONFIG")
            uci.files["/FLASH/CONFIG/U64BBSCFG.SEQ"] = bytearray(data)
            continue
        if name == "U64BBS.CFG":
            uci.dirs.add("/FLASH/CONFIG")
            uci.files["/FLASH/CONFIG/U64BBS.CFG"] = bytearray(data)
            continue
        if name == "BOARDS.CFG":
            uci.dirs.add("/FLASH/CONFIG")
            uci.files["/FLASH/CONFIG/BOARDS.CFG"] = bytearray(data)
            continue
        elif name.endswith("/USERS"):          # (the board folders: LOCAL, DEV, ...)
            name = name[:-5] + "USERLIST.BIN"
        path = Uci.ROOT + "/" + name
        uci.files[path] = bytearray(data)
        d = path.rsplit("/", 1)[0]
        while len(d) > len(Uci.ROOT):
            uci.dirs.add(d)
            d = d.rsplit("/", 1)[0]


def read_labels(prg):
    """the label file build.sh writes beside the program (empty when there is none)"""
    lab = os.path.splitext(prg)[0] + ".lab"
    out = {}
    if os.path.exists(lab):
        for line in open(lab):
            m = re.match(r"(\S+)\s*=\s*\$([0-9a-fA-F]+)", line)
            if m:
                out[m.group(1)] = int(m.group(2), 16)
    return out


def run_scenario(prg, uci, keys, steps=150_000_000, on_step=None, vfs=None):
    mc = Machine(prg, uci, keys)
    mc.vfs = dict(vfs or {})
    import glob
    for ovl in glob.glob(prg[:-4] + ".*.ovl"):       # the overlays made with this build: SYSTEM/<NAME>.OVL
        mc.vfs.setdefault(("SYSTEM/OVERLAYS/" + ovl_file(ovl.rsplit(".", 2)[-2])).encode(), open(ovl, "rb").read())
    labels = read_labels(prg)
    # the board has its own console, keyboard and number printing (kfree.asm) in place of the KERNAL's
    traps = {labels[k]: k for k in ("con_putc", "con_getin", "print_dec") if k in labels}
    mc.quit_key = b"\xfd" if traps else b"\x03"      # RUN/STOP + RESTORE ends the board; RUN/STOP ended the test programs
    seed_dos(uci, mc.vfs)
    # The program ends with RTS to BASIC; put a sentinel return address on the stack.
    mc.mem[0x100 + 0xF1] = 0xFE
    mc.mem[0x100 + 0xF2] = 0xFF
    mc.mpu.sp = 0xF0
    done = False
    m = mc.mpu
    for _ in range(steps):
        if m.pc == 0xFFFF:
            done = True
            break
        pc = m.pc
        if pc in traps:
            k = traps[pc]
            if k == "con_putc":
                mc.out.append(m.a)
            elif k == "con_getin":
                m.x, m.y = 0x31, 0x41
                m.a = mc.keys.pop(0) if mc.keys else 0
                m.p = (m.p & ~0x02) | (0x02 if m.a == 0 else 0)
                m.p = (m.p & ~0x80) | (0x80 if m.a & 0x80 else 0)
            else:                                        # print_dec: A = high byte, X = low byte
                mc.out += str((m.a << 8) | m.x).encode()
            m.processorCycles += 12
            mc._rts()
            continue
        if pc in (0xFFD2, 0xFFE4, 0xFFDE, 0xBDCD):
            if pc == 0xFFD2:
                mc.out.append(m.a)
                m.x, m.y = 0x55, 0xAA            # CHROUT: do not rely on X/Y
            elif pc == 0xFFE4:
                m.x, m.y = 0x31, 0x41            # GETIN clobbers X and Y
                m.a = mc.keys.pop(0) if mc.keys else 0
                m.p = (m.p & ~0x02) | (0x02 if m.a == 0 else 0)
                m.p = (m.p & ~0x80) | (0x80 if m.a & 0x80 else 0)
            elif pc == 0xFFDE:
                j = mc.jiffies()
                m.a, m.x, m.y = j & 255, (j >> 8) & 255, (j >> 16) & 255
            elif pc == 0xBDCD:
                mc.out += str((m.a << 8) | m.x).encode()
                m.x, m.y = 0x77, 0x88
            m.processorCycles += 12
            mc._rts()
            continue
        m.step()
        if on_step:
            on_step(mc)
        if not (_ & 1023):                              # the KERNAL's jiffy clock ($A0-$A2)
            j = mc.jiffies()
            mc.mem[0xA0], mc.mem[0xA1], mc.mem[0xA2] = (j >> 16) & 255, (j >> 8) & 255, j & 255
    for key, path in ((b"BBS.CFG", "/FLASH/CONFIG/U64BBSCFG.SEQ"), (b"U64BBS.CFG", "/FLASH/CONFIG/U64BBS.CFG"), (b"BOARDS.CFG", "/FLASH/CONFIG/BOARDS.CFG"), (b"PROFILE/BBS.CFG", "/FLASH/U64BBS/LOCAL/BBS.CFG"), (b"LOCAL/BBS.CFG", "/FLASH/U64BBS/LOCAL/BBS.CFG"), (b"DEV/BBS.CFG", "/FLASH/U64BBS/DEV/BBS.CFG"), (b"LOCAL/USERS", "/FLASH/U64BBS/LOCAL/USERLIST.BIN")):
        if path in uci.files:
            mc.vfs[key] = bytes(uci.files[path])
    return mc, done


def check(name, cond, detail=""):
    print(("  PASS  " if cond else "  FAIL  ") + name + (("  " + str(detail)) if detail and not cond else ""))
    return cond


def main():
    prg = build("simprompt", "1")       # typed host[:port]
    prg_fixed = build("simfixed")                      # the shipped behaviour
    ok = True

    print("scenario 0: shipped build uses 192.168.1.2:6400 with no host prompt")
    uci = Uci()
    mc, done = run_scenario(prg_fixed, uci, b"2")
    got = [(s["host"], s["port"]) for s in uci.sockets.values()]
    ok &= check("finished", done)
    ok &= check("two sockets to 192.168.1.2:6400", got == [("192.168.1.2", 6400)] * 2, str(got))
    ok &= check("no host prompt shown", "RELAY HOST" not in mc.text())
    ok &= check("banner shows a build number", re.search(r"TEST BUILD \d+", mc.text()) is not None, mc.text()[:80])
    ok &= check("colors restored", mc.mem[0xD020] == 0x0E and mc.mem[0xD021] == 0x06 and mc.mem[0x0286] == 0x0E)
    ok &= check("target shown", "RELAY 192.168.1.2:6400" in mc.text(), mc.text()[:120])

    print("scenario 1: 3 nodes, default host, data arrives on node 2")
    uci = Uci()
    injected = []

    def inject(mc):
        s = uci.sockets.get(2)
        if s and not injected and s["reads"] >= 3:
            s["inbox"] += b"HI"
            injected.append(1)

    mc, done = run_scenario(prg, uci, b"\r3", on_step=inject)
    t = mc.text()
    ok &= check("program returned to BASIC", done)
    ok &= check("three sockets open at once", uci.max_open == 3, f"max_open={uci.max_open}")
    ok &= check("all opened to default host:6400",
                all(s["host"] == "192.168.1.2" and s["port"] == 6400 for s in uci.sockets.values()))
    ok &= check("hello $FF $02 sent on each", all(bytes(s["written"]).startswith(b"\xff\x02") and set(bytes(s["written"])[2:]) <= {0} for s in uci.sockets.values()))
    ok &= check("all sockets closed at the end", all(s["closed"] for s in uci.sockets.values()))
    ok &= check("saw 2 bytes received", "RX BYTES 2" in t, t[-200:])
    ok &= check("RX KB reported", re.search(r"RX KB\s+0", t) is not None, t[-200:])
    m = re.search(r"POLLS\s+(\d+)", t)
    polls = int(m.group(1)) if m else 0
    ok &= check("polled many times", polls > 100, f"polls={polls}")
    m = re.search(r"EMPTY\s+(\d+)", t)
    empty = int(m.group(1)) if m else -1
    ok &= check("empty polls counted apart from data", 0 < empty <= polls and empty >= polls - 3, f"empty={empty} polls={polls}")
    ok &= check("last status $02", "LAST ST  $02" in t or "LAST ST  $00" in t, t[-120:])
    ok &= check("no timeouts", "TIMEOUTS 0" in t)
    m = re.search(r"ID CMDS\s+(\d+) IN (\d+)", t)
    ok &= check("identify phase ran", m is not None and int(m.group(1)) > 50 and 300 <= int(m.group(2)) < 330, t[-160:])
    m = re.search(r"WRITES\s+(\d+) IN (\d+)", t)
    ok &= check("write phase ran", m is not None and int(m.group(1)) > 50 and 300 <= int(m.group(2)) < 330, t[-160:])
    nwrites = [len(s["written"]) for s in uci.sockets.values()]
    ok &= check("writes spread over all 3 sockets", min(nwrites) > 20 and max(nwrites) - min(nwrites) <= 2 + 0, str(nwrites))
    ok &= check("no UCI errors (pushed while busy)", uci.errors_seen == 0, f"errors={uci.errors_seen}")
    print(f"        polls={polls} in the 600 jiffy window with 3 nodes (mock UCI, not hardware)")

    print("scenario 2: host that does not resolve")
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"BAD.HOST\r2")
    t = mc.text()
    ok &= check("finished", done)
    ok &= check("reports FAILED with ST=$84", "FAILED" in t and "ST=$84" in t, t[-160:])

    print("scenario 2b: typed host reaches the socket intact, DEL edits, echo shown")
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"RELAYX\x14.EXAMPLE.COM\r1")
    ok &= check("host string correct", [s["host"] for s in uci.sockets.values()] == ["RELAY.EXAMPLE.COM"],
                str([s["host"] for s in uci.sockets.values()]))
    ok &= check("typed text echoed", "RELAYX" in mc.text() and ".EXAMPLE.COM" in mc.text())

    print("scenario 2c: host:port")
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"MYBOX.LAN:7000\r1")
    got = [(s["host"], s["port"]) for s in uci.sockets.values()]
    ok &= check("host and port split", got == [("MYBOX.LAN", 7000)], str(got))
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"MYBOX.LAN:\r1")
    got = [(s["host"], s["port"]) for s in uci.sockets.values()]
    ok &= check("empty port falls back to 6400", got == [("MYBOX.LAN", 6400)], str(got))
    uci = Uci()
    mc, done = run_scenario(prg, uci, b"MYBOX.LAN:70X\r1")
    got = [(s["host"], s["port"]) for s in uci.sockets.values()]
    ok &= check("bad port falls back to 6400", got == [("MYBOX.LAN", 6400)], str(got))

    print("scenario 3: UCI absent")
    uci = Uci(present=False)
    mc, done = run_scenario(prg, uci, b"")
    ok &= check("says NO UCI FOUND", "NO UCI FOUND" in mc.text())

    print("scenario 4: reads block when no data is waiting")
    uci = Uci(block_reads=True)
    mc, done = run_scenario(prg, uci, b"\r2")
    t = mc.text()
    ok &= check("finished (no hang)", done)
    ok &= check("reports that reads block", "READS BLOCK" in t, t[-200:])
    ok &= check("aborted the stuck read", uci.aborts >= 1)
    ok &= check("sockets still closed afterwards", all(s["closed"] for s in uci.sockets.values()))

    print("scenario 5: multi-block responses (Data More)")
    uci = Uci(block_size=1)
    uci.sockets  # touch
    injected2 = []

    def inject2(mc):
        s = uci.sockets.get(1)
        if s and not injected2 and s["reads"] >= 2:
            s["inbox"] += b"ABCDEFGH"
            injected2.append(1)

    mc, done = run_scenario(prg, uci, b"\r1", steps=80_000_000, on_step=inject2)
    ok &= check("finished", done)
    ok &= check("8 bytes received across 1-byte blocks", "RX BYTES 8" in mc.text(), mc.text()[-160:])

    print("scenario 6: 24 bit counter and KB for a big stream")
    uci = Uci()
    fed = []

    def feed(mc):
        s = uci.sockets.get(1)
        if s and len(s["inbox"]) < 4096 and sum(fed) < 400 * 1024:
            s["inbox"] += b"A" * 4096
            fed.append(4096)

    mc, done = run_scenario(prg, uci, b"\r1", steps=90_000_000, on_step=feed)
    t = mc.text()
    m = re.search(r"RX KB\s+(\d+)", t)
    kb = int(m.group(1)) if m else -1
    ok &= check("finished", done)
    pm = re.search(r"POLLS\s+(\d+)", t)
    expect = int(pm.group(1)) * 255 // 1024 if pm else -1
    ok &= check("past 64 KB, so the 24 bit counter is exercised", kb > 64, f"kb={kb}")
    ok &= check("RX KB equals polls x 255 bytes / 1024", abs(kb - expect) <= 1, f"kb={kb} expect={expect}")

    print("\nALL PASS" if ok else "\nFAILURES")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
