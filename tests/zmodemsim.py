#!/usr/bin/env python3
"""ZMODEM download (UDBOARDS stage 2): a caller types DL 1 in a file base and a Python ZMODEM receiver (CRC-16, hex and binary headers,
subpackets, ZRPOS, ZEOF, ZFIN, OO) takes the file from the board over the mock relay; the bytes must be the file's."""
import os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sim import check, ROOT
from muxsim import run, stop
import boardsim
from boardsim import P, login, probed, ANSI_REPLY, users_file, user_rec

ZDLE = 0x18

def crc16(data, c=0):
    for b in data:
        c ^= b << 8
        for _ in range(8):
            c = ((c << 1) ^ 0x1021) & 0xFFFF if c & 0x8000 else (c << 1) & 0xFFFF
    return c

def hexhdr(t, p=(0, 0, 0, 0)):
    h = bytes([t]) + bytes(p)
    c = crc16(h)
    return b"**\x18B" + h.hex().encode() + b"%04x" % c + b"\r\x8a\x11"

class Recv:
    def __init__(self, node):
        self.node, self.pos, self.buf = node, 0, b""
        self.st, self.name, self.size, self.data = "hunt", None, 0, b""
        self.fin, self.done, self.err, self.sub = False, False, None, b""
        self.hdrs, self.crcs, self.zrpos_at = [], 0, None
    def feed(self, r):
        d = r.data_for(self.node)
        new, self.pos = d[self.pos:], len(d)
        self.buf += new
        while self.parse(r):
            pass
    def unesc(self, b, i):
        """one byte at i: returns (value, is_end, next) or None when more is needed"""
        if i >= len(b): return None
        if b[i] != ZDLE: return b[i], 0, i + 1
        if i + 1 >= len(b): return None
        c = b[i + 1]
        if 0x68 <= c <= 0x6B: return c, 1, i + 2
        return c ^ 0x40, 0, i + 2
    def parse(self, r):
        b = self.buf
        if self.st == "data":
            i, out = 0, bytearray()
            while True:
                u = self.unesc(b, i)
                if u is None:
                    return False                          # (nothing consumed: the subpacket is scanned again when more has come)
                v, end, i = u
                if not end:
                    out.append(v); continue
                crc = []
                for _ in range(2):
                    u = self.unesc(b, i)
                    if u is None: return False
                    crc.append(u[0]); i = u[2]
                break
            if crc16(bytes(out) + bytes([v])) != (crc[0] << 8 | crc[1]):
                self.err = "bad data CRC"; self.done = True; return False
            self.buf = b[i:]
            self.crcs += 1
            if self.name is None:                         # the ZFILE subpacket: name, then the size in digits
                nm, rest = bytes(out).split(b"\0", 1)
                self.name, self.size = nm, int(rest.split(b" ")[0].split(b"\0")[0])
                self.st = "hunt"
                r.send(0, self.node, hexhdr(9, (0, 0, 0, 0)))
            else:
                self.data += bytes(out)
                if v == 0x68: self.st = "hunt"            # ZCRCE: a header follows
            return True
        i = b.find(b"*\x18")
        if i < 0:
            self.buf = b[-3:]; return False
        if i + 2 >= len(b): self.buf = b[i:]; return False
        kind = b[i + 2]
        if kind == ord("B"):
            if len(b) < i + 3 + 14: self.buf = b[i:]; return False
            hx = b[i + 3:i + 3 + 14].decode()
            if hx != hx.lower(): self.err = 'upper case hex header'
            h = bytes.fromhex(hx)
            self.buf = b[i + 3 + 14:]
            if crc16(h[:5]) != (h[5] << 8 | h[6]):
                self.err = "bad hex header CRC"; return False
            return self.header(h[0], h[1:5], r, binary=False)
        if kind == ord("A"):
            j, h = i + 3, bytearray()
            while len(h) < 7:
                u = self.unesc(b, j)
                if u is None: self.buf = b[i:]; return False
                h.append(u[0]); j = u[2]
            self.buf = b[j:]
            if crc16(bytes(h[:5])) != (h[5] << 8 | h[6]):
                self.err = "bad binary header CRC"; return False
            return self.header(h[0], bytes(h[1:5]), r, binary=True)
        self.buf = b[i + 1:]; return True
    def header(self, t, p, r, binary):
        self.hdrs.append(t)
        if t == 0:   r.send(0, self.node, hexhdr(1, (0, 0, 0, 0x23)))          # ZRQINIT -> ZRINIT
        elif t == 4: self.st, self.name = "data", None; self.sub = b""         # ZFILE: its subpacket follows
        elif t == 10: self.st = "data"; self.sub = b""                         # ZDATA
        elif t == 11:                                                          # ZEOF
            r.send(0, self.node, hexhdr(1, (0, 0, 0, 0x23)))
        elif t == 8:
            r.send(0, self.node, hexhdr(8)); self.fin = True
        return True

def zmodem_scenario(prg, fs):
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    import mkfilebase
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    print("scenario ZMODEM download: DL 1 in a file base")
    payload = bytes((i * 7 + i // 251) & 255 for i in range(3000)) + bytes(range(256)) + b"\x18\x11\x13\x91\x93\x8d\r\n"
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"UD 1 area UDBOARDS\r\nUL 1 entry UL\r\n"
    vfs[b"LOCAL/UDBOARDS/UDBOARDS.MEN"] = open(os.path.join(ROOT, "system", "udboards", "UDBOARDS.MEN"), "rb").read()
    vfs[b"LOCAL/UDBOARDS/UDBOARDS.LST"] = b"ITEM 0 base TESTFILE Test files\r\n"
    for rel, data in mkfilebase.make([(b"RANDOM.BIN", payload, b"A test file")], b"Sysop", b"12/11 10:00").items():
        vfs[b"LOCAL/UDBOARDS/TESTFILE/" + rel] = data
    vfs[b"LOCAL/USERS"] = users_file(user_rec(b"Boss", b"secret", 1, 3))
    n = lambda r, s: strip(r).count(s)
    rx = Recv(1)
    def pump(r):
        rx.feed(r)
        return rx.fin and b"Transfer complete" in strip(r) or rx.err is not None
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"ud\r")),
        (lambda r: n(r, b"Test files") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"RANDOM.BIN") >= 1, lambda r, mc: r.send(0, 1, b"d 1\r")),
        (pump, lambda r, mc: None),
        (lambda r: True, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    print("  receiver saw headers", rx.hdrs, "buf", rx.buf[:40])
    ok = check("finished", done and finished, d[-400:])
    ok &= check("no receiver error", rx.err is None, str(rx.err))
    ok &= check("file name and size announced", rx.name == b"RANDOM.BIN" and rx.size == len(payload), "%r %r" % (rx.name, rx.size))
    ok &= check("the bytes arrived intact", rx.data == payload, "%d of %d bytes" % (len(rx.data), len(payload)))
    ok &= check("ZFIN and the caller is back at the prompt", rx.fin and b"Transfer complete" in d, d[-300:])
    return ok

if __name__ == "__main__":
    fs = boardsim.systext() if hasattr(boardsim, "systext") else {}
    prg = boardsim.build(2)
    sys.exit(0 if zmodem_scenario(prg, fs) else 1)
