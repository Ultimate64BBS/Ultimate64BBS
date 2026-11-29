# Ultimate64 BBS

A multinode BBS for the Commodore 64 Ultimate: several nodes on one machine,
written in 6502 assembly (64tass). Callers reach it through the
[telnet relay](https://github.com/chrpai/relay), because the Ultimate's UCI
network interface can only dial out.

Status: groundwork. The first piece is a socket concurrency test that answers
whether one C64 Ultimate can hold several TCP sockets at once and how fast
they can be polled. The rest of the design depends on that answer.

## Socket test

1. In the Ultimate menu, enable the **Command Interface** (the UCI registers
   are only mapped into I/O space when it is on).
2. Run the relay somewhere the C64U can reach, listening for BBS connections
   on port 6400. The test sends the relay's modem hello (`$FF $02`) on each
   socket so the relay keeps all of them instead of replacing the previous
   one.
3. Copy `dist/socktest.prg` to the Ultimate (USB or the file browser),
   `LOAD` and `RUN` it. (The file name stays the same on every build; check the date.)
4. It connects to `192.168.1.2:6400` (set in `src/socktest.asm`) and asks for
   the number of nodes, 1 to 8. To be asked for `host[:port]` instead, build
   with `PROMPT=1 ./build.sh`.

It opens that many sockets and polls all of them round robin for 600 jiffies
(10 s NTSC, 12 s PAL), then prints:

| Line | Meaning |
| --- | --- |
| `POLLS` | Total reads completed. Polls per second = `POLLS` * 60 / `JIFFIES` (NTSC) or * 50 (PAL). |
| `EMPTY` | Polls that found nothing waiting. On the Ultimate an empty read answers status `$02` with a count of `$FFFF`. |
| `ID CMDS`, `WRITES` | Commands completed in 300 jiffies back to back: identify (no socket) and 1 byte writes. They show the cost of one command. |
| `RX KB` | Kilobytes received. Use it instead of `RX BYTES` when data is flowing (`RX BYTES` wraps at 65536). |
| `RX BYTES` | Bytes the relay sent during the test (empty polls not counted). |
| `TIMEOUTS` | Non-zero means a read did not answer within a second. |
| `LAST ST` | Status code of the last read (`$00` OK, `$01` closed by host). |

If it prints **READS BLOCK**, `READ_SOCKET` waits for data when none is
waiting. The Ultimate documentation does not say which way it behaves. If it
blocks, sockets cannot be polled cooperatively and the design has to change.

Please run it with 1, 2, 4 and 8 nodes and note the `POLLS` figure for each
and whether turbo speed changes it.

## Building

You only need 64tass to rebuild; `dist/` has a prebuilt program. Get it from
https://tass64.sourceforge.net/ and put it on your PATH, or drop `64tass.exe`
into a `tools` folder here (`tools/` is ignored by git).

```
./build.sh              # build/socktest.prg (needs 64tass)
VERSION=4 ./build.sh    # build/socktest-4.prg instead
PROMPT=1 ./build.sh     # ask for host[:port] at run time
python3 tests/sim.py
```

`tests/sim.py` runs the real `.prg` on a 6502 simulator (`pip install py65`)
against a mock UCI that follows the documented register behaviour. It covers
multiple open sockets, multi-block responses, an unresolvable host, no UCI
present, and a read that never answers. It checks the logic, not the timing:
only hardware can say how fast the real UCI is.

## Layout

| Path | What |
| --- | --- |
| `src/uci.asm` | UCI register layer and Network Target commands (open, read, write, close). |
| `src/socktest.asm` | The socket concurrency test. |
| `tests/sim.py` | Simulator harness with the mock UCI. |
| `docs/design.md` | Design decisions and open questions. |
| `dist/` | Prebuilt programs. |

## Reads with data waiting

To see how fast reads are when data is always waiting, stop the relay and run
`python scripts/stream_server.py 6400` on the machine the Ultimate connects to,
then run the test with 1 node. `POLLS` and `RX KB` over the `JIFFIES` shown
give reads per second and bytes per second.
