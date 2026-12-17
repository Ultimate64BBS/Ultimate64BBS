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
    n = int(os.environ.get("PAYLOAD", "16"))
    payload = (bytes((i * 7 + i // 251) & 255 for i in range(3000)) + bytes(range(256)) + b"\x18\x11\x13\x91\x93\x8d\r\n")[:n] if n <= 3300 else bytes(n)
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"UD 1 area UDBOARDS\r\nUL 1 entry UL\r\n"
    vfs[b"LOCAL/UDBOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "udboards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[b"LOCAL/UDBOARDS/_BBS/INDEX.LST"] = b"ITEM 0 base TESTFILE Test files\r\n"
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


ESCCTL = os.environ.get("ESCCTL", "0") == "1"     # ESCCTL=1: every control character escaped (the board no longer asks: SyncTERM then drops the CR and $8A ending the board's hex headers)

def esc(data):
    out = bytearray()
    prev = 0
    for b in data:
        cr = b in (0x0D, 0x8D) and (prev & 0x7F) == 0x40
        prev = b
        if cr:
            out += bytes([0x18, b ^ 0x40])
        elif b in (0x18, 0x10, 0x11, 0x13, 0x90, 0x91, 0x93) or (ESCCTL and (b < 0x20 or 0x80 <= b < 0xA0)):
            out += bytes([0x18, b ^ 0x40])
        elif b in (0x7F, 0xFF):
            out += bytes([0x18, 0x6C if b == 0x7F else 0x6D])
        else:
            out.append(b)
    return bytes(out)

def binhdr(t, p=(0, 0, 0, 0)):
    h = bytes([t]) + bytes(p)
    c = crc16(h)
    return b"*\x18A" + esc(h + bytes([c >> 8, c & 255]))

def subpkt(data, end):
    c = crc16(data + bytes([end]))
    return esc(data) + bytes([0x18, end]) + esc(bytes([c >> 8, c & 255]))

class Send:
    """a ZMODEM sender (CRC-16): waits for the board's ZRINIT, sends ZFILE, then the data in subpackets of SP bytes, ZEOF, ZFIN, OO"""
    def __init__(self, node, name, data, sp=512, corrupt_at=None):
        self.node, self.name, self.data, self.sp = node, name, data, sp
        self.pos, self.buf, self.st = 0, b"", "wait_rinit"
        self.done, self.err, self.hdrs = False, None, []
        self.corrupt_at, self.corrupted = corrupt_at, False
    def feed(self, r):
        d = r.data_for(self.node)
        new, self.seen = d[getattr(self, "seen", 0):], len(d)
        self.buf += new
        while True:
            i = self.buf.find(b"**\x18B")
            if i < 0 or len(self.buf) < i + 4 + 14:
                self.buf = self.buf[-4:] if i < 0 else self.buf[i:]
                return
            try:
                h = bytes.fromhex(self.buf[i + 4:i + 18].decode())
            except ValueError:
                self.err = "bad header from the board: %r" % self.buf[i:i + 40]
                self.buf = self.buf[i + 4:]
                continue
            self.buf = self.buf[i + 18:]
            self.hdrs.append(h[0])
            self.header(h[0], int.from_bytes(h[1:5], "little"), r)
    def out(self, r, b):
        ch = int(os.environ.get("CH", "200"))
        for i in range(0, len(b), ch):
            r.send(0, self.node, b[i:i + ch])
    def header(self, t, p, r):
        if t == 1 and self.st == "wait_rinit":
            self.bufl = p & 0xFFFF
            self.st = "wait_rpos"
            info = self.name + b"\0" + str(len(self.data)).encode() + b" 0 0 0 1 " + str(len(self.data)).encode() + b"\0"
            self.out(r, binhdr(4) + subpkt(info, 0x6B) + b"\x11")
        elif t == 9 and self.st in ("wait_rpos", "data", "wait_eof", "wait_ack"):
            self.pos = p
            self.st = "data"
            self.send_data(r)
        elif t == 1 and self.st == "wait_eof":
            self.st = "wait_fin"
            self.out(r, b"**\x18B" + (bytes([8, 0, 0, 0, 0]) + crc16(bytes([8, 0, 0, 0, 0])).to_bytes(2, "big")).hex().encode() + b"\r\x8a")
        elif t == 8 and self.st == "wait_fin":
            self.out(r, b"OO")
            self.st, self.done = "done", True
        elif t == 3 and self.st == "wait_ack":
            self.pos = p
            self.st = "data"
            self.send_data(r)
        elif t == 3:
            pass
        elif t in (12, 7):
            self.err = "board sent type %d" % t
    def send_data(self, r):
        n = len(self.data)
        out = binhdr(10, tuple(self.pos.to_bytes(4, "little")))
        pos = self.pos
        while True:
            chunk = self.data[pos:pos + self.sp]
            end = 0x68 if pos + len(chunk) >= n else (0x6A if os.environ.get("ZCRCQ") else 0x69)
            if end in (0x69, 0x6A) and getattr(self, "bufl", 0) and pos + len(chunk) - self.pos >= self.bufl:
                end = 0x6B                                   # the receiver's buffer is full: wait for its ack
            pk = subpkt(chunk, end)
            if self.corrupt_at is not None and not self.corrupted and pos >= self.corrupt_at:
                self.corrupted = True
                pk = pk[:5] + bytes([pk[5] ^ 0x55]) + pk[6:]       # a bad byte in this subpacket
            out += pk
            pos += len(chunk)
            if end == 0x6B:
                self.st = "wait_ack"
                self.out(r, out)
                return
            if end == 0x68:
                break
        out += binhdr(11, tuple(n.to_bytes(4, "little")))
        self.st = "wait_eof"
        self.out(r, out)

def grid_scenario(prg, fs, level=3, classic=0):
    print("scenario GRID: the command grid of the main menu, caller level %d" % level)
    vfs = dict(fs)
    ur = bytearray(user_rec(b"Boss", b"secret", 1, level))
    ur[62] = classic
    vfs[b"LOCAL/USERS"] = users_file(bytes(ur))
    vfs[b"LOCAL/UDBOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "udboards", "_BBS", "INDEX.MEN"), "rb").read()      # (the title of the area in the prompt)
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    n = lambda r, s: strip(r).count(s)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"2\r")),
        (lambda r: n(r, b"UD Boards: ") >= 1 or n(r, b"Unknown command") >= 1, lambda r, mc: r.send(0, 1, b"q\r" if n(r, b"UD Boards: ") else b"99\r")),
        (lambda r: n(r, b"Main: ") >= 2 and (n(r, b"UD Boards: ") >= 1 or classic), lambda r, mc: r.send(0, 1, b"99\r") if not classic else None),
        (lambda r: n(r, b"Unknown command") >= (2 if classic else 1) and n(r, b"Main: ") >= (2 if classic else 3), lambda r, mc: None),
        (lambda r: True, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    raw = relay.data_for(1)
    d = strip(relay)
    i = max(d.rfind(b"Welcome"), 0)
    print(d[-900:].decode("latin1").replace("\r", ""))
    ok = check("finished", done and finished, d[-300:])
    for t in (b"Boards", b"UD Boards", b"P-Files", b"G-Files", b"User List", b"Chat Sysop", b"Feedback", b"Edit Info", b"More Cmds", b"Log Off", b"News", b"Voting Booth", b"BBS List"):
        ok &= check("the grid lists %s" % t.decode(), t in d[i:], "")
    ok &= check("Join is not listed (J still works, unlisted: no ZGJ section)", b"Join" not in d[i:], "")
    ok &= check("Mail Read only from level 1", (b"Mail Read" in d[i:]) == (level >= 1), "")
    ok &= check("News is a live command (not grey)", b"\x1b[1;30mNews" not in raw, "")
    ok &= check("the Main and Global headings", b"Main" in d[i:] and b"Global" in d[i:], "")
    ok &= check("numbers %s" % ("off" if classic else "on"), (b"  1   Boards" in d[i:]) == (not classic), "")
    ok &= check("Global is never numbered", b"  C   Chat Sysop" in d[i:] or b"  C   Chat" in d[i:], "")
    if classic:
        ok &= check("a number is unknown for a classic caller", n(relay, b"UD Boards: ") == 0 and n(relay, b"Unknown command") >= 1, "")
    else:
        ok &= check("2 enters the second command (UD Boards)", n(relay, b"UD Boards: ") >= 1, "")
        ok &= check("99 is unknown", n(relay, b"Unknown command") >= 1, "")
    return ok

def list_scenario(prg, fs, cols=80):
    print("scenario LIST: a numbered list in %d columns" % cols)
    vfs = dict(fs)
    ur = bytearray(user_rec(b"Boss", b"secret", 1, 3))
    vfs[b"LOCAL/USERS"] = users_file(bytes(ur))
    names = ["Art", "Bbsadds", "Circuit", "Factory", "Fido", "Finearts", "Fireworks", "Fireworks2", "Fishfood", "Fishy", "Leavesfall", "Netmail", "Newsflash", "Nitebefore", "Oldman1", "Pacman", "A Very Long Title 1", "Vampire"]
    vfs[b"LOCAL/GFILES/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "gfiles", "_BBS", "INDEX.MEN"), "rb").read()      # (the title of the area in the prompt)
    vfs[b"LOCAL/GFILES/_BBS/INDEX.LST"] = "".join("ITEM 0 folder F%02d %s\r\n" % (i, t) for i, t in enumerate(names)).encode()
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    n = lambda r, s: strip(r).count(s)
    reply = b"\x1b[24;%dR" % cols
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, reply)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: (mc.mem.__setitem__(0x33e1 + 1, cols - 1), r.send(0, 1, b"g\r"))),
        (lambda r: n(r, b"G-Files: ") >= 1, lambda r, mc: None),
        (lambda r: True, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    i = d.rfind(b"G-Files: ")
    j = d.rfind(b"Main: ")
    print(d[j:].decode("latin1").replace("\r", ""))
    return done and finished


def adopt_scenario(prg, fs):
    print("scenario ADOPT: A in a file base adopts a file that was put in its folder")
    data = bytes((i * 7) & 255 for i in range(1234))
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"UD 1 area UDBOARDS\r\nUL 1 entry UL\r\n"
    vfs[b"LOCAL/UDBOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "udboards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[b"LOCAL/UDBOARDS/_BBS/INDEX.LST"] = b"ITEM 0 base NEWFILES New files\r\n"
    vfs[b"LOCAL/UDBOARDS/NEWFILES/Hand.bin"] = data
    vfs[b"LOCAL/UDBOARDS/NEWFILES/Other.dat"] = b"x" * 10
    ur = bytearray(user_rec(b"Boss", b"secret", 1, 3))
    vfs[b"LOCAL/USERS"] = users_file(bytes(ur))
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    n = lambda r, s: strip(r).count(s)
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"ud\r")),
        (lambda r: n(r, b"New files") >= 1, lambda r, mc: r.send(0, 1, b"?\r")),
        (lambda r: n(r, b"Add or adopt.") >= 1 and n(r, b"Add a folder.") >= 1 and n(r, b"Download a file (D n).") >= 1 and n(r, b"Remove base or folder.") >= 1, lambda r, mc: r.send(0, 1, b"n")),
        (lambda r: n(r, b"UD Boards: ") >= 2, lambda r, mc: r.send(0, 1, b"a\r")),
        (lambda r: n(r, b"Name of base:") >= 1, lambda r, mc: r.send(0, 1, b"\r")),       # (an empty name cancels)
        (lambda r: n(r, b"Cancelled.") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"New files: ") >= 1, lambda r, mc: r.send(0, 1, b"a\r")),
        (lambda r: n(r, b"Files without a post:") >= 1 and n(r, b"2 Other.dat") >= 1, lambda r, mc: r.send(0, 1, b"a hand.bin\r")),
        (lambda r: n(r, b"Line Editor") >= 1, lambda r, mc: r.send(0, 1, b".a\r")),
        (lambda r: n(r, b"(y/N)") >= 1, lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: n(r, b"Not saved.") >= 1, lambda r, mc: r.send(0, 1, b"a 1\r")),
        (lambda r: n(r, b"Line Editor") >= 2, lambda r, mc: r.send(0, 1, b"adopted file\r.s\r")),
        (lambda r: n(r, b"Posted as item 1.") >= 1, lambda r, mc: r.send(0, 1, b"s\r")),
        (lambda r: re.search(rb"Hand\.bin +1234", strip(r)) is not None, lambda r, mc: r.send(0, 1, b"a\r")),
        (lambda r: n(r, b"Files without a post:") >= 2 and n(r, b"1 Other.dat") >= 1, lambda r, mc: r.send(0, 1, b"d1\r")),
        (lambda r: n(r, b"Start your ZMODEM") >= 1, lambda r, mc: None),
        (lambda r: True, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    ok = check("finished", done and finished, d[-600:])
    got = [bytes(v) for k, v in uci.files.items() if k.upper().endswith("/NEWFILES/HAND.BIN")]
    ok &= check("the adopted file is still there, untouched", bool(got) and got[0] == data, "%s" % ([len(g) for g in got],))
    txt = [bytes(v) for k, v in uci.files.items() if k.upper().endswith("/M00001.TXT")]
    ok &= check("the post has File:, Size: and the description", bool(txt) and b"File: Hand.bin" in txt[0] and b"Size: 1234 bytes" in txt[0] and b"adopted file" in txt[0], str(txt[:1])[:300])
    return ok

def upload_scenario(prg, fs, corrupt=False):
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    print("scenario ZMODEM upload: U in a file base%s" % (", one subpacket damaged" if corrupt else ""))
    n_ = int(os.environ.get("UPLOAD", "1300"))
    payload = bytes((i * 13 + (i >> 8) * 5 + 0x18 * (i % 97 == 0)) & 255 for i in range(n_))
    if os.environ.get("RANDOMDATA"):
        import random
        payload = random.Random(7).randbytes(n_)
    if os.environ.get("FILE"):
        payload = open(os.environ["FILE"], "rb").read()[:n_]
    vfs = dict(fs)
    vfs[P("MAIN.MEN", "MAIN")] = b"UD 1 area UDBOARDS\r\nUL 1 entry UL\r\n"
    vfs[b"LOCAL/UDBOARDS/_BBS/INDEX.MEN"] = open(os.path.join(ROOT, "system", "udboards", "_BBS", "INDEX.MEN"), "rb").read()
    vfs[b"LOCAL/UDBOARDS/_BBS/INDEX.LST"] = b"ITEM 0 folder VINTAGE Vintage Adult\r\n" if os.environ.get("FOLDER") else b"ITEM 0 base NEWFILES New files\r\n"
    vfs[b"LOCAL/UDBOARDS/VINTAGE/_BBS/INDEX.LST"] = b"ITEM 0 base TEST Test\r\n"
    ur = bytearray(user_rec(b"Boss", b"secret", 1, 3))
    if os.environ.get("VISUAL"):
        ur[61] = 1                                         # the visual editor (what the board's own callers use)
    vfs[b"LOCAL/USERS"] = users_file(bytes(ur))
    strip = lambda r: re.sub(rb"\x1b\[[0-9;]*[A-Za-z]", b"", r.data_for(1))
    n = lambda r, s: strip(r).count(s)
    sd = Send(1, b"UP.BIN", payload, sp=int(os.environ.get("SP", "512")), corrupt_at=600 if corrupt else None)
    dup2 = []
    def pump(r):
        sd.feed(r)
        return sd.done or sd.err is not None
    script = [
        (lambda r: r.count(3, 1) == 1, lambda r, mc: r.send(1, 1, b"\x01" + b"10.0.0.7")),
        (probed(1), lambda r, mc: r.send(0, 1, ANSI_REPLY)),
    ] + login(1, b"Boss") + [
        (lambda r: n(r, b"Main: ") >= 1, lambda r, mc: r.send(0, 1, b"ud\r")),
    ] + ([
        (lambda r: n(r, b"Vintage Adult") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"Vintage Adult: ") >= 1, lambda r, mc: r.send(0, 1, b"d1\r")),
        (lambda r: n(r, b"Not in a base.") >= 1, lambda r, mc: r.send(0, 1, b"u\r")),
        (lambda r: n(r, b"Not in a base.") >= 2, lambda r, mc: r.send(0, 1, b"l\r")),
        (lambda r: n(r, b"Test") >= 2, lambda r, mc: None),
        (lambda r: True, stop),
    ] if os.environ.get("FOLDER") else []) + [
        (lambda r: n(r, b"New files") >= 1, lambda r, mc: r.send(0, 1, b"1\r")),
        (lambda r: n(r, b"New files: ") >= 1, lambda r, mc: r.send(0, 1, b"u\r")),
        (lambda r: n(r, b"Start your ZMODEM upload") >= 1, lambda r, mc: None),
        (pump, lambda r, mc: None),
        (lambda r: n(r, b"Visual Editor" if os.environ.get("VISUAL") else b"Line Editor") >= 1, lambda r, mc: r.send(0, 1, (b"\x18a" if os.environ.get("VISUAL") else b".a\r") if os.environ.get("ABORT") else (b"\x18s" if os.environ.get("VISUAL") else b".s\r") if os.environ.get("EMPTY") else (b"a test upload\x18s" if os.environ.get("VISUAL") else b"a test upload\r.s\r"))),
    ] + ([
        (lambda r: n(r, b"Abort and throw" if os.environ.get("VISUAL") else b"(y/N)") >= 1, lambda r, mc: r.send(0, 1, b"y")),
        (lambda r: n(r, b"Not saved.") >= 1, lambda r, mc: r.send(0, 1, b"s\r")),
        (lambda r: n(r, b"There are no files.") >= 2, lambda r, mc: None),
        (lambda r: False if os.environ.get("IDLE") else True, stop),
    ] if os.environ.get("ABORT") else []) + (dup2 if os.environ.get("DUP") else []) + [
        (lambda r: n(r, b"Posted as item 1.") >= 1, lambda r, mc: r.send(0, 1, b"s\r")),
        (lambda r: re.search(rb"UP\.BIN +%d" % n_, strip(r)) is not None, lambda r, mc: r.send(0, 1, b"rb\r")),
        (lambda r: n(r, b"Index rebuilt") >= 1, lambda r, mc: r.send(0, 1, b"s\r")),
        (lambda r: len(re.findall(rb"UP\.BIN +%d +Boss" % n_, strip(r))) >= 2, lambda r, mc: None),
        (lambda r: True, stop),
    ]
    mc, done, relay, uci, finished = run(prg, script, vfs=vfs)
    d = strip(relay)
    if os.environ.get("FOLDER"):
        print("  DUMP bstate", [mc.mem[0x33c3 + i] for i in range(5)], "ovl_cur %02x ovl_op %02x chain %02x %02x" % (mc.mem[0x6630], mc.mem[0x662d], mc.mem[0x2d45], mc.mem[0x2d46]), "pc %04x" % mc.mpu.pc)
    if os.environ.get("FOLDER"):                # (the script stops in the folder: no upload to look for)
        ok = check("finished the folder part", done, d[-500:])
        ok &= check("DL and U in a folder: Not in a base.", d.count(b"Not in a base.") >= 2, d[-500:])
        ok &= check("L in the folder lists the base in it", d.count(b"Test") >= 2, d[-500:])
        return ok
    ok = check("finished", done and (finished or os.environ.get("ABORT")), d[-500:])      # (the abort script stops before the steps of a saved upload)
    print("  sender saw", sd.hdrs, "err", sd.err, "state", sd.st, "pc %04x" % mc.mpu.pc)
    xs = bytes(uci.reu.mem.get(103 * 65536 + 256 * 1 + i, 0) for i in range(64))
    print("  XS", xs.hex(" "))
    img = open(os.path.join(ROOT, "build", "U64BBS-sim2.zrecv.ovl"), "rb").read()
    ram = bytes(mc.mem[0xE000:0xE000 + len(img)])
    dif = [i for i in range(len(img)) if ram[i] != img[i]]
    print("  CODEDIFF", len(dif), dif[:8], ram[dif[0]:dif[0] + 8].hex(" ") if dif else "")
    import muxsim
    print("  HIST", " ".join("%04x" % a for a in list(muxsim.HIST)[-120:]))
    print("  DBG", bytes(uci.reu.mem.get(103 * 65536 + 256 * 1 + 200 + i, 0) for i in range(12)).hex(" "))
    if "payload" in dir():
        wn = bytes(uci.reu.mem.get(104 * 65536 + 32 * 256 + i, 0) for i in range(len(payload)))
        # the window holds the zfile subpacket first, then the data again from 0 after ZDATA: compare from the start
        d_ = next((i for i in range(len(payload)) if wn[i] != payload[i]), None)
        print("  FIRSTDIFF", d_, "window", wn[(d_ or 0):(d_ or 0) + 12].hex(" ") if d_ is not None else "", "payload", payload[(d_ or 0):(d_ or 0) + 12].hex(" ") if d_ is not None else "")
    print("  WIN", bytes(uci.reu.mem.get(104 * 65536 + 32 * 256 + i, 0) for i in range(48)).hex(" "))
    got = None
    got = [v for k, v in uci.files.items() if k.upper().endswith("/NEWFILES/UP.BIN")]
    if os.environ.get("ABORT"):
        return check("the aborted upload's file is gone", not got, "%s" % ([len(bytes(g)) for g in got],)) and ok
    ok &= check("the file is in the base's folder under its own name, byte for byte", bool(got) and bytes(got[0]) == payload, "%s" % ([len(bytes(g)) for g in got],))
    txt = [bytes(v) for k, v in uci.files.items() if k.upper().endswith("/M00001.TXT")]
    ok &= check("the post has the File: and Size: lines and the description", txt and b"File: UP.BIN" in txt[0] and (b"Size: %d bytes" % n_) in txt[0] and (os.environ.get("EMPTY") or b"a test upload" in txt[0]), str(txt[:1])[:300])
    return ok

if __name__ == "__main__":
    fs = boardsim.systext() if hasattr(boardsim, "systext") else {}
    prg = boardsim.build(2)
    which = os.environ.get("WHICH", "down")
    if which == "list":
        sys.exit(0 if list_scenario(prg, fs, int(os.environ.get("COLS", "80"))) else 1)
    if which == "grid":
        sys.exit(0 if grid_scenario(prg, fs, int(os.environ.get("LEVEL", "3")), int(os.environ.get("CLASSIC", "0"))) else 1)
    if which == "adopt":
        sys.exit(0 if adopt_scenario(prg, fs) else 1)
    if which == "up":
        sys.exit(0 if upload_scenario(prg, fs) else 1)
    if which == "upbad":
        sys.exit(0 if upload_scenario(prg, fs, True) else 1)
    sys.exit(0 if zmodem_scenario(prg, fs) else 1)
