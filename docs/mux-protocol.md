# Mux protocol (v1)

One TCP connection between the BBS and the relay carries every node's traffic.
Decisions agreed: 2 byte header, at most 4 nodes in v1, dial-out later.
The BBS side is built (`src/mux.asm`: hello, frame parser, rings, PING/PONG, CALL, HANGUP, ERROR; `tests/muxsim.py` runs it); the relay side is in the relay repo.

## Why

Measured on a C64 Ultimate (docs/measurements.md): a read with data waiting
takes about 1.6 ms at 64 MHz, an empty read about 40 ms, and writes about 1 ms.
The UCI does one command at a time, so a socket per node means one 40 ms empty
read per node per cycle when the board is idle. One socket means one empty read
per cycle, however many nodes there are, and one read picks up input for all of
them.

## Connection

The BBS dials the relay's BBS port (6400) and sends the hello:

    FF 03 <version> <nodes>

`version` is 1. `nodes` is how many nodes the BBS runs (1 to 4). The relay
answers with the same four bytes, with `nodes` lowered if it limits them. A
relay that does not know mux mode treats the connection as a plain BBS or sees
a bad modem hello, so the BBS can tell by getting no answer in about 3 seconds (`mux_open` waits 75 reads of about 40 ms).
From then on the connection carries only frames. No byte is escaped.

The existing hellos are unchanged: `FF 02` is the modem link, no hello is a
plain BBS.

## Frames

    <ctl> <len> <payload: len bytes>

`ctl` is `tttt nnnn`: type in the high nibble, node number in the low nibble
(node 0 is the connection itself; callers use nodes 1 to 4 in v1, the field has room for 15). `len` is 0 to 255.

| Type | Name | Direction | Payload |
| --- | --- | --- | --- |
| 0 | DATA | both | Bytes for that node's caller (relay to BBS: what the caller typed; BBS to relay: what to show them). |
| 1 | CALL | relay to BBS | A caller was joined to the node. Byte 0: flags (bit 0 telnet client, bit 1 reserved). The rest: the caller's address as text, for the log. |
| 2 | HANGUP | both | The call on the node ended. Relay to BBS: the caller dropped. BBS to relay: hang up the caller. No payload. |
| 3 | READY | BBS to relay | The node is idle and can take a caller. No payload. |
| 4 | DOWN | BBS to relay | The node is out of service (sysop shut it, or it crashed). No payload. |
| 5 | PING | both | The other side answers with PONG, same payload. |
| 6 | PONG | both | |
| 15 | ERROR | relay to BBS | Payload byte 0 is a code: 1 bad frame, 2 unknown node, 3 version not supported. The relay then closes the connection. |

Node state, as the relay tracks it: DOWN, READY, IN CALL. A node starts DOWN.
The BBS sends READY when the node is ready, and again after every HANGUP. A
READY on a node that is in a call is ignored.

## Callers

- A caller connecting to the relay goes to the lowest numbered READY node. The
  relay sends CALL, then DATA as the caller types.
- No READY node: the caller gets the Busy message and is disconnected. No BBS
  connected (after the grace period): the Offline message, as today.
- The relay does the telnet negotiation with the caller and strips it, as the
  modem link does, so the BBS only sees bytes. Telnet detection and its
  settings are shared with the other modes.
- A caller disconnecting makes the relay send HANGUP. The node goes DOWN until
  the BBS sends READY.

## Flow control and limits

- The relay holds up to 16 KB for each node that the BBS has not yet read, or
  that the caller has not yet taken. Beyond that it stops reading from the
  caller (TCP pushes back) or, for output to a slow caller, hangs up the call
  and sends HANGUP.
- The BBS should read the connection every cycle and should ask for at least 255
  bytes a time. A read can end in the middle of a frame, so the BBS keeps a
  small state machine for the header and the payload.
- The relay keeps frames to 255 bytes and sends several per read when they
  are waiting.
- The BBS should send at most one DATA frame per node per cycle, and as many
  nodes in one write as it has output for.

## Failure

- The connection drops: the relay hangs up every caller, and the BBS starts over
  with the hello. A new mux connection replaces an old one, as in plain mode.
- No traffic for 60 seconds: the relay sends PING. No PONG within 10 seconds:
  it closes the connection. TCP keepalive stays on as well.
- Bad frame (node above `nodes`, unknown type): ERROR and close.

## Open questions

- Several BBS machines on one relay: each mux connection would have its own
  nodes; callers go to the lowest free node across all of them. Not in v1; a
  second connection replaces the first.
- Dial out (Image Term, mail): a DIAL frame, relay to a host. Agreed to do later.
- Character set: the relay passes bytes through. PETSCII to ASCII translation
  for telnet callers would be a CALL flag.

## Version 2 (design, 2026-12-06, not built): several boards share the nodes

With profiles (see `profiles-plan.md`) several boards can run at once on one C64 Ultimate. **The nodes belong to the host, not to a board**: any free node can take a call for any board, and a board has no node count or ceiling of its own.
A node is attached to a board for the length of one call. The board registers itself with the relay, which opens its listeners.

    BBS to relay:  FF 03 02 <nodes> <boards>
                   then, for each board:
                   <telnet port: 2 bytes, high first> <ssh port: 2 bytes, 0 = none>
                   <name length> <name> <busy length> <busy text> <offline length> <offline text>
    relay to BBS:  FF 03 02 <nodes> <boards>
                   then one status byte per board: 0 registered, 1 a port is in use, 2 the name is in use

- `nodes` is how many nodes the host runs (the physical ones, up to 4 now); `boards` is how many boards are registered, in the order of the table (board 0, 1, ...).
- **CALL gets the board.** Its payload byte 0 stays the flags; byte 1 is the board number (the index in the hello's table), then the caller's address as text. The BBS attaches the node to that board's profile (folder, accounts, screens, mail) until the HANGUP.
- **Routing by availability.** A caller on a board's port goes to the lowest READY node, whichever board that node served before. No READY node: that board's Busy text, then disconnect. Nothing limits how many nodes one board may hold.
  A board that is registered but whose listener could not open (status 1 or 2) takes no calls.
- A length of 0 for the busy or offline text means the relay's own default (`appsettings.json`, `Messages`).
- The relay opens a telnet and an SSH listener for each registered board and closes them when the connection ends. When the BBS drops, the relay keeps the last registered ports open for `ReconnectGraceSeconds` (a longer value is a
  relay setting) so a caller still sees the board's Offline text instead of a refused connection.
- A status byte other than 0 for a board: that board gets no listener and the BBS shows the reason on the console and in the log; the other boards still run.
- A relay that answers `version` 1 does not know v2: the BBS then runs only its default board, on the old hello. A BBS with one board can send the v1 hello unchanged.
- What stays in the relay's `appsettings.json`: `BbsPort`, the timeouts, tracing, logging, the default `Messages` and the SSH host key and login settings. The port numbers, names and
  messages of the boards come from each board's `BBS.CFG` (`TELNET=`, `SSH=`, `BUSY=`, `OFFLINE=`). No port allow-list or shared secret: the link is behind the sysop's firewall (owner, 2026-12-06).
- The 4-bit node field allows 15 nodes in all; the RAM of the board allows 4 for now (see profiles-plan.md, "How many nodes").
- **WHO, chat and mail stay inside one board**: a node shows only the callers attached to the same board.
- Not planned: a ceiling per board (owner), a node count per board, a reserve of nodes for a board (a busy DEV could then crowd PROD out: if that happens, a `RESERVE=` is the first thing to add), a shared port with a prompt.
