# Hardware measurements

Commodore 64 Ultimate, socktest against the relay (modem-link hello on each
socket). `READ_SOCKET` asks for 255 bytes; nothing was waiting.

## 2026-11-27, socket concurrency

| Nodes | Polls | Empty | Jiffies | Timeouts |
| --- | --- | --- | --- | --- |
| 2 | 250 | 250 | 600 | 0 |
| 4 | 252 | 252 | 605 | 0 |
| 8 | 256 | 256 | 615 | 0 |

- 8 sockets were open at once without any failure.
- An empty read does not block. It answers status `$02` with a count of `$FFFF`.
- Total polls per second did not change with the node count: about one UCI
  command every 2.4 jiffies (about 40 ms on NTSC), roughly 25 commands per second
  in total. The cost is per command, not per socket.

## Consequence

Every node shares one budget of about 25 UCI commands a second, reads and
writes together. Per-node polling spends it badly (8 nodes means each socket is
read every ~320 ms and every write competes with the reads). See
docs/design.md, "One socket for all nodes".

## 2026-11-27, cost of single commands (300 jiffies each, back to back)

| Nodes | Identify (no socket) | 1 byte writes, round robin |
| --- | --- | --- |
| 2 | 21689 | 11102 |
| 4 | 21640 | 8824 |
| 8 | 21578 | 4928 |

- Identify is about 4300 commands a second and does not depend on the node
  count, so the UCI itself is fast.
- An empty read (earlier table) is about 25 a second, so it is the slow
  command, not commands in general. Probable cause: the firmware waits a short
  interval for data before answering "nothing waiting" (not confirmed).
- Writes slow down as sockets are added (about 2200, 1800 and 1000 a second).
  The UCI is not the limit there; likely TCP or the relay receiving a stream of
  1 byte segments. Not yet investigated.
- Still to measure: the cost of a read when data is waiting (use
  scripts/stream_server.py in place of the relay and read the POLLS, RX KB
  and JIFFIES figures).

## 2026-11-27, reads with data waiting

1 node against scripts/stream_server.py at full speed (255 byte reads).

| Polls | Empty | Jiffies | RX KB | Timeouts | Identify (300 j) | Writes (300 j) |
| --- | --- | --- | --- | --- | --- | --- |
| 6226 | 0 | 600 | 1550 | 0 | 21717 | 12325 |

- About 620 reads a second (1.6 ms each), 158 KB/s. A read with data is fast;
  an empty read is about 40 ms, so the wait is for data, not command overhead.
- The CPU was evidently in turbo: copying 257 bytes through the response
  register costs about 23000 cycles, so 620 reads a second needs 15 MHz or more.
  Record the turbo setting with future runs; every figure depends on it.
- Cross-check: 6226 x 255 = 1587630 bytes = 1550 KB, and modulo 65536 that is
  14766, which is what RX BYTES showed.

## 2026-11-27, same stream test at 1 MHz (build 20, byte at a time copy)

| Polls | Empty | Jiffies | RX KB | Timeouts | Identify (300 j) | Writes (300 j) |
| --- | --- | --- | --- | --- | --- | --- |
| 451 | 0 | 600 | 112 | 0 | 1418 | 4167 |

- At 1 MHz the CPU is the limit: about 22000 cycles a read, 11 KB/s. At 64 MHz
  the same test was UCI bound (6226 polls). The simulator predicted 489 here.
- The response copy loop cost about 86 cycles a byte. Build 25 replaces it with
  a tight loop (`bit` on the status register, store through a pointer, about
  20 cycles a byte). In the simulator the same stream test went from 489 to
  1510 polls. To be confirmed on hardware.

## 2026-11-27, stream test at 1 MHz, build 25 (fast copy loop)

| Polls | Empty | Jiffies | RX KB | Timeouts | Identify (300 j) | Writes (300 j) |
| --- | --- | --- | --- | --- | --- | --- |
| 1424 | 0 | 600 | 354 | 0 | 3162 | 4329 |

- 3.2 times the reads and bytes of build 20 (the simulator predicted 3.1).
  About 35 KB/s and 7 ms a read at 1 MHz, so turbo is not needed for throughput.
- Writes are unchanged (+4%): their cost is command overhead, not the copy.
