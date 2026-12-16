# Design notes

## Decisions

- **Platform:** Commodore 64 Ultimate, several nodes in one program on one machine.
- **Language and tools:** 6502 assembly, 64tass.
- **Connectivity:** the board dials out to the relay over one UCI socket that carries every node
  (see "One socket for all nodes" below and [mux-protocol.md](mux-protocol.md)). The
  UCI network target documents open, read, write and close only; there is no
  listen or accept.
- **Node identity:** (built, in the mux frames: each frame names its node; this was the plan when each node had its own
  connection.) The relay needs to know which node a connection is, so a
  rebooted node replaces itself rather than a neighbour. Plan: extend the
  modem hello from `$FF $02` to `$FF $02 n` (n = node number) and have the
  relay replace by node number. Fallback: one relay port per node.

## One socket for all nodes (built; the reasoning, from the measurements)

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

## Growth: modules, menus and boards (agreed 2026-11-29; built since: overlays, the command parser, menus, access levels, the REU tables)

The board will get many features (boards, mail, user list, file transfers, voting, help, preferences, doors,
sysop tools) and callers will use different ones at the same time. The core had about 2.8 KB of headroom when this was written (it has 75 bytes on 2026-12-04, see
[memory-map.md](memory-map.md)), so features cannot all be resident.

### What the measurements say (docs/measurements.md, 2026-11-29)

- Loading an overlay from the REU costs about 1 ms per KB at 1 MHz (4 KB: 4.4 ms, 8 KB: 8.8 ms).
- The DOS target has **one open file at a time**; opening a second replaces the first. Opening costs about
  14 ms, and a seek and a 64 byte read on an open file about 2 ms. So every file access is open, work,
  close inside one handler, and anything read often is cached in the REU.
- Free RAM for a code window: `$E000-$FFF9` (8186 bytes, unused), `$B600-$BFFF` (2560). (`$9E00-$9FFF` is not free: `$9A00-$9EFF` holds the node output buffers and `$9F00-$9FFF` the command parser variables.)

### Modules

- A small resident core (relay link, node scheduler, screen interpreter, UCI, DOS, REU, console, overlay
  loader). Each feature is a module held in the REU and loaded into a shared code window on demand.
- A module is an event handler, not a loop: it gets the node's new input, updates the node's state in its REU
  context, queues output and returns. It never waits, never holds a file open between events, and works in
  slices when a job is long (rules above).
- One handler runs at a time and finishes before the next, so shared data (users, counters, post ids)
  needs no locks. A post is appended in one handler step.
- The scheduler serves every waiting node in the module that is loaded before it swaps, so callers in
  different modules do not make the window thrash. Output to the relay is shared round robin in small
  chunks, so one download cannot starve the others.
- A module ships a menu file and its own screens, and a service table (print, get key, file, user info)
  that doors written for the board can also use. Doors are native modules or MCI scripts; arbitrary C64
  programs cannot run per node.

### Menus as text files

- One command file per menu or context in `SYSTEM/MAIN/` (`MAIN.MEN`, a module's own file), plus
  `GLOBAL.MEN` (in `SYSTEM/GLOBAL/`, the module of the commands that work everywhere) (`WHO`, `OLM`, `O`, `O!`).
- A line is: key or word, minimum access level, action (`screen`, `module`, `entry`, `back`, `hangup`).
- Four access levels (`UL_*` in `src/users.asm`, stored in the user record): **0** new (registered, the sysop has not
  validated him yet), **1** user, **2** assistant sysop, **3** sysop. A command's level is the lowest level that may
  use it. The first account is the sysop (3), everyone who registers after that starts at 0. A level above 3 (older
  records used 10 and 255) simply passes every check. The board keeps the level of the user on each node
  (`n_level`) and gives it to the parser (`cmd_access`) before every command.
- Lookup: the current menu's file first, then `GLOBAL.MEN`, so a menu can override a global key. A command
  listed only in `MAIN.MEN` (for example the boards module) does not exist in any other menu; a command
  listed only in a module's file (for example list boards) exists only there.
- Parsed into a compact table in the REU at start and on F5 reload, so a keypress never opens a file.
- Menus take typed lines, ended with Enter. A line is one or more commands separated by `;` (command stacking).
- A command is a word (the letters at the start) and an argument (what follows, with or without a
  space): `R1` is `R` with argument 1, and a bare number such as `1` selects item 1 of the last list shown.
- Each line of a `.MEN` file lists every name the command answers to (`O, OFF`). Names match exactly, never
  by prefix, so adding a module cannot change what an existing short name does.
- A trailing `!` is a modifier, not part of the name: the parser strips it and passes the action a "no
  confirmation" flag. `O` asks "are you sure?", `O!` and `OFF!` log off now. Any command can honour it.
- A caller without the access level gets the same reply as for an unknown command.

### Command stacking

`SB;L;1;R1` goes to the subboards, lists them, selects subboard 1 and reads its first post.

- The pending commands wait in the node's context (a line buffer in the REU). They run one at a time; each is
  looked up when its turn comes, in the menu the previous command left the caller in. `SB` moves into the
  boards menu, so `L` is found in `BOARDS.MEN`.
- A command finishes when its handler returns with its output queued, so the next one starts without waiting
  for the caller's screen to drain.
- Stacking stops and the rest is dropped, with a message, if a command is unknown, denied or fails, or the
  caller presses Ctrl-C or RUN/STOP. Running the wrong thing from a half-understood stack is worse than
  stopping.
- A bare number selects from the numbering of the last list in that context, so the node keeps the ids of the
  list it last showed.
- **Open:** when a stacked command needs input (a confirmation, an editor), pause the stack and resume it
  afterwards, or feed the rest of the line to the prompt as typed text. Pausing is the safer default, and `!`
  already lets a stack skip a confirmation.

### Boards

- Hierarchy: directories, directories, subboard, posts, replies. Each node keeps its path (a stack of ids,
  a few levels deep) in its REU context. The menu comes from the type of the node the caller stands in
  (`DIR.MEN`, `SUB.MEN`, `POST.MEN`).
- Scale planned for: a few dozen subboards (limit 64) with thousands of posts (16 bit ids, up to 65535 a
  subboard).
- The tree (32 byte records) lives in the REU, loaded at start from an index file. Each subboard has an
  append-only text file and a fixed-record index (16 bytes a post: id, offset, length, author, date,
  parent post, flags). A reply is a post whose parent field names another post.
- Read new: every user has a last-read post id per subboard, in an REU table (256 users x 64 subboards x
  2 bytes = 32 KB). A scan compares each subboard's newest id (in the tree record) with the caller's, in
  memory, with no disk access. Reading opens the subboard's index and seeks to the next post.
- The pointer table is written to disk at log off and reloaded at start, because the REU is lost at power off.

### Command parser (built: src/cmd.asm, tests/cmdsim.py)

- `cmd_compile` turns a `.MEN` text file into a table of records (one per name); `cmd_step` takes the next
  command off a typed line and finds it in the current menu's table, then in the global one. The tests
  cover stacking (`SB;L;1;R1`), arguments (`EA6`, `R 12`, a bare number), `!` (`O`, `O!`, `OFF!`), aliases,
  exact matching, menu-over-global lookup, access levels, spaces and empty commands, over-long names and
  arguments, bad and over-long files, CR and CRLF line ends, and a full table.
- Size: about 1.1 KB of code and tables, and 240 bytes of variables (set with `CMD_VARS` = `$9F00`). The parser is part of the core; INIT.OVL compiles the menus into it.
- It works on ASCII text, whatever encoding the includer uses. A caller on a PETSCII terminal has its letters
  converted before the line reaches the parser (still to be wired in).
- It uses `$F9-$FC` as scratch pointers, so it is called between handlers, not while a screen runs.
- Wired into the board: `do_command` calls `cmd_step`, and `MAIN.MEN` and `GLOBAL.MEN` drive the main menu.

### Order of work

1. Overlay loader (built, [overlay.md](overlay.md)): `SYSTEM/OVERLAYS/*.OVL` in a window at `$E000`, cached in REU bank 15,
   with the F3 setup screen as the first overlay. Overlays use the core by name and are made for one build, so
   there is no service table yet; add a jump table when third-party modules need a stable interface.
2. Menu command table and parser (built and tested; `GLOBAL.MEN` and `MAIN.MEN` are read at start and on F5 and run
   the main menu). Stacking, access levels, the tables in the REU and per-module menus are built.
3. Sysop tools as the first real module (built: UL, EA, MAINT).
4. Boards, mail and the rest, one module at a time (mail, areas, PFiles and the line editor are built).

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
the override file, then `[NAME]` in the module's `MODULE.TXT`, then `NAME.ASC`;
if none exists the caller sees "(SCREEN FILE MISSING)".

Why ASCII is the source and PETSCII is not: ASCII to PETSCII is lossless for
text, PETSCII to ASCII is not (graphics, charset-dependent letters), and
`^Q` ($11) is PETSCII cursor-down, so MCI commands and raw PETSCII cannot
share a file.

The screen cache holds 16 entries (about 20 KB); the preload should read
only variants that exist, and the entry limit may have to grow.


### Screens that wait and run PFiles (built)

Screens follow the C-Net script a screen may carry, so a sysop can paste a C-Net `sys.welcome` nearly as it is:
`^Q g0}` (G) waits for a key and puts it in register 0; `T70 #Y}`, `J<label> n}` and `?` ask and branch. A screen
that waits does not hold the node: the board keeps only the place it reached, goes back to the node's main loop and
loads the same screen again when the key (or the caller's answer) arrives. `^Q #0 NAME}` (C-Net's
`#0 PFILES:Name/Name.rexx`: the part after the last `/` and the extension are dropped) runs the PFile NAME and the
screen goes on where it was when the PFile leaves; with no such PFile the command does nothing. `^Q *n f}` (C-Net's "display file f, n ORed with the MCI environment")
shows the file f, a path below the board's folder (for example `*64 BOARD/GAMES/MYPFILE/IMAGES/ALPHA.ANS}`;
upper-cased, up to 47 characters, name up to 16), with n ORed into the flags (64 shows it as it is), then the screen
goes on; a missing file shows nothing. The loading is done by STATUS.OVL (op 3) with the screen put aside as for
`{#0}`, so it works in the screens that may wait (WELCOME and the module screens) and is ignored in a screen a PFile
started. The built-in
`WELCOME` screen (`LOGON/WELCOME.ASC`, shown after a logon, F8 and a registration) is the usual place for this:
the sample in `system/data/logon/WELCOME.ASC` greets the caller, and a sysop's own copy replaces it.

PFiles that read their own folder or list a folder (`api_read_own`, `api_files`, `api_show`, see `pfile-sdk.md`) can
show a random picture, list add-on folders (PFADM does) and so on. The board itself ships no pictures: the RANDIMG
add-on (a random ANSI picture, never one twice until all were shown) is part of the Golden Temple BBS repo.


### Your own screens and help: BOARD/<module>/MODULE.TXT

Your own `MODULE.TXT` goes in the same module folder of `BOARD` (`BOARD/MAIN/MODULE.TXT` next to the shipped
`SYSTEM/MAIN/MODULE.TXT`). Put only the sections you change in it: a `[NAME]` section there replaces the
section of the same name in the shipped file, a section that exists only in yours is added, and everything else
still comes from the shipped one, so an upgrade can overwrite `SYSTEM` without losing anything. End the file with a
line break. Both files are read at start-up and by F5.

## Memory without the ROMs

With `$01 = $35` the board has RAM at `$A000-$BFFF` and `$E000-$FFFF` and I/O at `$D000`. The console code is
assembled at `$A000` (`kfcode.asm`) and loaded there with the program file; `kf_boot` only sets the vectors and
banks the ROMs out; `kf_exit` brings them back. Interrupts and RESTORE go to our own `irq_hw` and `nmi_hw`
through the RAM vectors at `$FFFA/$FFFE`. KERNAL-compatible zero page and key queue addresses are kept
so shared code (uci, mci) works unchanged. RUN/STOP + RESTORE sets a quit flag that `con_getin` reports as `$FD`.

REU: bank 0 system, bank 1 users (256 x 256 bytes, user list v2), bank 2 screens, bank 3 and up node contexts; bank 10 the paging tune (per board: bank 10 + the board's offset)
(SOUND.OVL), bank 11 the override screens (`RB_OVR`), bank 12 the PFile state blocks, banks 13 and 14 free, bank 15 the overlays (64-66 more overlays; docs/memory-map.md has the full table).

Fixed RAM areas above the program (each library declares its own with `.virtual`). `python3 scripts/memmap.py` prints the live map from a build, with the free space, and `--check` (run by CI) fails on an overlap or when the program outgrows its space; the generated map is in [memory-map.md](memory-map.md):

| Range | Use |
| --- | --- |
| `$7600-$99FF` | transient screen buffer (screens read on demand) |
| `$9A00-$9EFF` | node output buffers (`OBUF_HI`, one page per node) |
| `$A000-$A4FF` | the console, keyboard and interrupt code (kfcode.asm, loaded with the program file) |
| `$A500-$A85F` | MCI string variables v100-v126 (`bi_gstr`, cleared at start); v130-v189 address three parts of the user list rows v107-v126 |
| `$A860-$B5FF` | menu text (`MENU_BUF`) and the other buffers (the screens live in REU bank 2; a MODULE.TXT bundle is fetched into the transient buffer when a screen starts); `bi_gnum` (v90-v95) is at `$CF80` |
| `$C000-$C3FF` | UCI variables and the response buffer |
| `$C400-$C6FF` | relay link variables, frame buffer, transmit buffer |
| `$C700-$CBFF` | the node input rings (`RING_HI`, one page per node, node 0 first) |
| `$CC00-$CDFF` | screen interpreter variables |
| `$CE00-$CF7F` | the MCI registers, 64 bytes per node (node n at `$CE00 + (n/4)*256 + (n and 3)*64`) |
| `$FA00-$FBBF` | SHA-256 workspace (below the PFile service table at `$FC00`, above SHA.OVL at `$F000`) |

The SHA-256 workspace used to sit at `$C800`, on top of the rings of nodes 1 and 2: two callers logging on at once could corrupt each other's typing. It sat at `$CE00` for a while, which is where the MCI registers of the nodes live (a hash on one node cleared another node's registers); it is at `$FA00` now.

### Your own commands: a BOARD NAME.MEN

A command file `NAME.MEN` (`MAIN.MEN`, `GLOBAL.MEN` in `BOARD/GLOBAL`, an area's) in `BOARD/<module>` holds only the lines the sysop
changes, in the same format as the shipped one. When the file read comes from BOARD, `cl_stock` (INIT.OVL) reads the shipped
file of that name as well (SYSTEM alone) and compiles it behind the BOARD lines. A shipped command whose name a BOARD line
also has is shadowed (name length 0, level `$FF`: `cmd_scan` never matches it and the help list skips it), so a BOARD line
adds a name, or redefines it at any level (a caller below the new level is refused, he does not fall back to the shipped
line). The action `off` (`SQ  0  off`) hides the name: it is unknown and not listed. Names the BOARD file does not
mention stay as shipped. A BOARD file with no shipped one behind it is a sysop's own area. An area that uses the commands
of another (no `.MEN`, only a `.LST`) uses that one's `.MEN`. Keep a `TITLE` of yours in the area's `.LST`: the one that
comes last wins. Read at start-up and by F5, like the other menu files. (This replaces the old `NAME.LOC` files.)

## F2 View (built)

The sysop watches a caller on the console (F2 cycles through the callers, see the README). The pieces:

- **The tap** (`view_mirror` in `src/view.asm`, called from `mux_frame`): the data going to the shown node is also written to the console
  with CHROUT. A PETSCII caller as it is, an ASCII or ANSI one with escape sequences removed (`view_char`). A node in a PFile (`B_PF`) is not shown.
- **The caller's keys** (`view_rx`, called from `rx_byte`): dropped while the keyboard is locked, kept in `vc_buf` in chat mode (nothing is
  sent from inside a relay read: the loop echoes them).
- **The loop's side** (`view_key`, resident): every pass while a node is shown it checks that the caller is still there and whether a PFile started or
  ended, and calls the overlay only for a key, a change on the two rows or a caller's key in chat. The goodbye screen of F7 + Y is started from
  here after the overlay returns, because a screen may load overlays.
- **The overlay side** (`src/viewui.asm`, part of STATUS.OVL, `ovl_op` 4 keys, 5 F2, 6 leave): keys, the two rows, chat. It runs from the loop, never
  inside a PFile's event, so it may use the window.
- **The console** (`kfree.asm`): `kv_last` (24, or 22 in the view) is the last row the cursor reaches and `kv_chunk` (240 or 220) the size of a quarter
  of a scroll; the two rows below are the view's own.

