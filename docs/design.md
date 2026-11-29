# Design notes

## Decisions

- **Platform:** Commodore 64 Ultimate, several nodes in one program on one machine.
- **Language and tools:** 6502 assembly, 64tass.
- **Connectivity:** every node dials out to the relay over UCI sockets. The
  UCI network target documents open, read, write and close only; there is no
  listen or accept.
- **Node identity:** the relay needs to know which node a connection is, so a
  rebooted node replaces itself rather than a neighbour. Plan: extend the
  modem hello from `$FF $02` to `$FF $02 n` (n = node number) and have the
  relay replace by node number. Fallback: one relay port per node.

## One socket for all nodes (proposed, from the measurements)

Hardware shows that an empty READ_SOCKET takes about 40 ms (25 a second),
while identify and 1 byte writes take about a millisecond or less
(docs/measurements.md). The UCI runs one command at a time, so with one socket
per node an idle board spends its time on N slow empty reads per cycle, and
every node's latency grows with the node count.

Instead, the BBS opens **one** socket to the relay and the relay multiplexes
all callers over it in small frames: node number, length, bytes. Each cycle of
the main loop does one read (frames for every node that has input) and one
write (frames for every node that has output). Cost is one slow read and one cheap write per
cycle whatever the node count, so 8 nodes see the same ~40 ms read cycle as 1.
It also settles node identity: the node number is in every frame, so the
relay needs no per-node ports and no hello change.

Needed on the relay side: a mux mode alongside the plain and modem-link modes
(chosen by a new hello), caller-to-node assignment, and per-node
connect/hangup control frames.

## Rules for node code

The CPU has one thread, so nodes are state machines run from one main loop.

1. Nothing waits. A handler does a bounded amount of work and returns. Every
   UCI wait has a timeout (`uci_timeout`) and aborts the command on expiry.
2. Per-node data lives in a context record. Code is shared by all nodes; only
   the context differs, so the active node's record can be swapped in from
   the REU.
3. Long jobs (file transfers, screen redraws) are written as states that
   yield after each block.
4. Disk and message access goes through one queue, because the drive is shared.

## Open questions (hardware needed)

- Answered: 8 sockets open at once (no limit found yet). An empty
  `READ_SOCKET` does not block; it answers status `$02` with count `$FFFF`.
- Measured: ~25 UCI commands a second total, independent of socket count (see
  docs/measurements.md). Still to measure: whether writes and big reads cost
  the same as an empty read, and the effect of turbo speed.
- Whether the IRQ completion option (control bit 5, firmware 3.15 and later)
  can replace polling for the reply to a command.
- REU size available on the C64U for per-node contexts.

## Relay work this implies

- Node-numbered hello and per-node replace in the relay's modem-link mode.
- Caller assignment to the lowest free node; `Busy` only when all are in use.
- Waiting-caller list instead of a single slot, for the reconnect grace period.

## Screen variants (built)

Every screen has one plain source, `NAME.ASC`: ASCII text plus MCI commands,
edited on a PC. There is no ASCII-specific variant. A plain ASCII caller gets
`NAME.ASC` as it is, and any MCI command that needs more than ASCII (colors,
cursor movement, clear screen, graphics) is ignored for that caller.

Optional overrides, looked up first and shown raw (no MCI), for art that text
cannot express:

| Caller | Override | Falls back to |
| --- | --- | --- |
| ANSI (always 80 columns) | `NAME.ANS` | `NAME.ASC` |
| PETSCII, 40 columns | `NAME.P40` | `NAME.ASC` |
| PETSCII, 80 columns | `NAME.P80`, then `NAME.P40` | `NAME.ASC` |

`NAME.P40` is the plain PETSCII screen (written for 40 columns, so it also fits
an 80-column caller when there is no `NAME.P80`). `NAME.P80` is only for 80-column
callers; it is never used for a 40-column caller (it would wrap). Order of lookup:
the override file, then `[NAME]` in the module's `CACHED.ASC`, then `NAME.ASC`;
if none exists the caller sees "(SCREEN FILE MISSING)".

Why ASCII is the source and PETSCII is not: ASCII to PETSCII is lossless for
text, PETSCII to ASCII is not (graphics, charset-dependent letters), and
`^Q` ($11) is PETSCII cursor-down, so MCI commands and raw PETSCII cannot
share a file.

The screen cache holds 16 entries (about 20 KB); the preload should read
only variants that exist, and the entry limit may have to grow.

## Memory without the ROMs

With `$01 = $35` the board has RAM at `$A000-$BFFF` and `$E000-$FFFF` and I/O at `$D000`. `kf_boot`
copies the code image (assembled with `.logical $A000`) into place while the ROMs are still visible, then
banks them out; `kf_exit` brings them back. Interrupts and RESTORE go to our own `irq_hw` and `nmi_hw`
through the RAM vectors at `$FFFA/$FFFE`. KERNAL-compatible zero page and key queue addresses are kept
so shared code (uci, mci) works unchanged. RUN/STOP + RESTORE sets a quit flag that `con_getin` reports as `$FD`.

REU: bank 0 system, bank 1 users (256 x 64 bytes), bank 2 screens, bank 3 and up node contexts.

Fixed RAM areas above the program (each library declares its own with `.virtual`, so check for overlaps when adding one):

| Range | Use |
| --- | --- |
| `$7600-$99FF` | transient screen buffer (screens read on demand) |
| `$9A00-$9EFF` | node output buffers (`OBUF_HI`, one page per node) |
| `$A000-$A7FF` | the console, keyboard and interrupt code (kfree.asm) |
| `$A800-$B5FF` | the screen cache (the CACHED.ASC bundles) |
| `$C000-$C3FF` | UCI variables and the response buffer |
| `$C400-$C6FF` | relay link variables, frame buffer, transmit buffer |
| `$C700-$CBFF` | the node input rings (`RING_HI`, one page per node, node 0 first) |
| `$CC00-$CDFF` | screen interpreter variables |
| `$CE00-$CFFF` | SHA-256 workspace |

The SHA-256 workspace used to sit at `$C800`, on top of the rings of nodes 1 and 2: two callers logging on at once could corrupt each other's typing. It is at `$CE00` now.
