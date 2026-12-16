# Ultimate64 BBS

![Ultimate64 BBS: multiple boards with multiple nodes on one C64 Ultimate. The host and board screens on the C64U, the setup and boot screens, and what callers see.](docs/images/multiboard.png)

A multinode BBS for the Commodore 64 Ultimate: several callers at once on one machine, written in
6502 assembly (64tass). Callers reach it through the [telnet relay](https://github.com/Ultimate64BBS/Ultimate64BBSRelay)
(telnet, raw or SSH), because the Ultimate's UCI network interface can only dial out. The BBS opens
one socket to the relay and all nodes share it.

Look and feel follow the Amiga C-Net BBS: every screen is a text file with MCI codes that the sysop
edits and reloads without rebuilding anything.

## What it does

- Four caller nodes on one socket, plus node 0, the local console (F7 or F8).
- **Several boards on one C64U.** The machine file `/FLASH/CONFIG/U64BBS.CFG` lists the boards (`BOARD=folder,flags`, up to 4);
  every board has its own folder with `BBS.CFG` (name, colour, relay ports), its own accounts, mail, logs, screens, menus and
  PFiles. A caller picks the board at the relay (a menu, when there is more than one). Callers of one board never see or
  reach those of another (WHO, online messages and the conference are per board). The overlays, the nodes and the relay
  link are shared. Each board uses its own REU banks (the board needs a 16 MB REU). See the sysop manual chapter *Running several boards*.
- If the relay is unreachable the board keeps running: the status frame says "Link down: incoming calls not
  working", local logon still works, and the link is retried every 5 seconds (not during a local call).
- Logon with a handle and password (`NEW` at the prompt registers; the first account is the sysop).
  Passwords are stored as SHA-256 hashes only. Five wrong passwords lock an account for ten minutes;
  the idle warning and idle logoff are off for now (a caller idle in a PFile for 300 seconds goes back to the main menu).
- Terminal detection per call: ANSI first, else ASCII or Commodore graphics, then 40 or 80 columns.
- Screens from `SYSTEM/<module>/` (see [system/README.md](system/README.md)), cached per module,
  with per-terminal overrides, and a board's own versions in its folder (`BOARD/...` for a single board).
- A dated text log in the board's `LOG/YYYYMMDD.TXT`.
- A boot console that shows what was loaded (the system folder, then each board's own and added modules) with a short
  countdown (`BOOTSECS`; the release build has none (0), a development build waits; Enter starts at once, Space pauses).
- It runs with the KERNAL and BASIC ROMs banked out: its own console, keyboard, clock and interrupt
  (`src/kfree.asm`), which frees about 16 KB.

## Requirements

- A Commodore 64 Ultimate (C64U), firmware 1.2.1 (the version it is promised to work with), with the **Command Interface** (UCI) and its network target enabled.
- A **16 MB REU** (the board refuses to start with less; there is no fallback). Set the full 16 MB in the Ultimate's menu.
- The relay running where the C64U can reach it (default `192.168.1.2:6400`, set in setup).
- With several boards: the 16 MB REU serves up to four (each board uses 16 banks).

**Emulator (untested).** The board may be compatible with the [UE2-C64U-Emulator](https://github.com/Jondalar/UE2-C64U-Emulator), but this has not been tested yet. The supported platform is a real C64 Ultimate.

## Install

Unzip `U64BBS-<version>.zip` onto the Ultimate's flash or SD card, so that `U64BBS.PRG` and the
`U64BBS` folder sit side by side, then run `U64BBS.PRG`. The first run opens the setup menu (F3): set the host and add a board.
Details and settings: the sysop manual (chapters *Installation* and *Configuration*; `docs/install.md` in the repository). The sysop manual (`U64BBS-<version>-manual.pdf`, source in `manual/`, built by `scripts/mkmanual.py` with pandoc and WeasyPrint) is released beside the zip.

## Keys (on the C64U)

| Key | Action |
| --- | --- |
| F1 | the views of the status screen: Host view, Board 1, Board 2 (and so on), a blank screen, then the Host view again. The board starts in the Host view |
| F2 | watch a caller (next caller on each press, then back to the status screen) |
| F3 | setup (the host and its boards) |
| F4 | not used (shown as Resv, dark grey) |
| F5 | reload the screens from disk (with callers online: the override screens and PFiles, live) |
| F6 | sysop Avail or Away (is the sysop interested in chat) |
| F7 | local logon (node 0), like any caller, on the board in view |
| F8 | local logon as the sysop, no questions, on the board in view |
| RUN/STOP | end the local call (it does not stop the board) |
| RUN/STOP + RESTORE | quit the board and return to BASIC |

The **Host view** shows the title "Ultimate64 BBS", all four nodes, and each caller's row in the colour of his board (`COLOR=` in
the board's `BBS.CFG`); F7 and F8 are greyed out there. A **board view** shows the board's name and colour and names only that
board's callers (a caller of another board shows only his state). A node not yet logged on is called Guest. F2, F3, F5, F6, F7 and
F8 act on the board in view.

While a local call is on, F1 peeks at the status screen and back.

### Watching a caller (F2)

F2 shows what a caller sees, as it goes out, on the console; press it again for the next caller, and after the last one you are back at the status screen. Two rows at the bottom show the node, the user and the keys. What you type goes to the caller as if he typed it.

| Key while watching | Action |
| --- | --- |
| F2 | the next caller (after the last: the status screen) |
| F1 | back to the status screen |
| F3 | lock or unlock his keyboard (what he types is dropped) |
| F5 | chat mode on or off: his keys are echoed to him instead of going to the board, and what you type is shown on his screen |
| F7, then Y | log him off (the goodbye screen, then hang up) |

There is no history: the screen starts empty. A PETSCII caller is shown as it is; an ASCII or ANSI caller with its colors and cursor moves left out (clear screen is kept). A caller in a PFile (a game) is not shown and gets none of your keys; the line says so and waits until the PFile ends.

## PFiles and the SDK

A **PFile** is a program that runs on the board: a game, a file area, a poll, a door. It is 6502 assembly that a
sysop copies onto the board as one folder. The menu that lists them is called **P-Files**; the programs are PFiles.

| Part | Where | What it is |
| --- | --- | --- |
| The board | this repo | the BBS itself: the program, the screens, the menus and the shipped PFiles |
| The PFile SDK | `sdk/` | the build and check tools (`pfbuild.py`, `pfcheck.py`) and `u64bbs.inc`. The contract is [docs/pfile-sdk.md](docs/pfile-sdk.md); the author's guide is [sdk/README.md](sdk/README.md) |
| Sample PFiles | `examples/` | small commented PFiles that teach the SDK: `hello.asm` |
| Shipped areas | `system/pfiles/`, `gfiles/`, `boards/`, `udboards/` | the area menus (`_BBS/INDEX.MEN`) that come with the board |
| Other PFiles | [Ultimate64BBSPFiles](https://github.com/Ultimate64BBS/Ultimate64BBSPFiles) | PFiles by their authors, one folder each (for example Minesweeper, `MINES/`), each with its own README, tests and release. They build against this repo's `sdk/` |

The **ABI** is the service-table version a PFile was written for; its `PFILE.INF` states it. The board refuses a PFile
whose ABI is newer than its own.

## Building

You need [64tass](https://tass64.sourceforge.net/) on your PATH, or `64tass.exe` in a `tools` folder
here (`tools/` is ignored by git), and Python 3 for the scripts.

```
PROG=board ./build.sh      # build/U64BBS.prg
python3 scripts/release.py 1.0.0   # release/U64BBS-1.0.0.zip and SHA256SUMS.txt
```

`build.sh` counts up a build number (shown on the status screen) on every build. `release.py` rebuilds
the board and zips `U64BBS.PRG` with the `U64BBS/SYSTEM/...` folders; it never touches `dist/`.

`build/deploy.py` puts the PRG and SYSTEM on a C64U over FTP and can reset or run it.

## Layout

| Path | What |
| --- | --- |
| `src/board.asm` | The board: main loop, nodes, logon, menus, status screen. |
| `src/kfree.asm` | Console, keyboard, clock and interrupt, so the ROMs can be banked out. |
| `src/mux.asm`, `src/uci.asm` | The shared relay socket and the UCI register layer. |
| `src/dos.asm`, `src/config.asm`, `src/log.asm`, `src/users.asm`, `src/reu.asm` | Files, settings, log, accounts, REU map. |
| `src/mci.asm`, `src/screen.asm` | The screen interpreter and the screen cache. |
| `src/sha256.asm`, `src/lz4.asm` | Password hashing; LZ4 for the installer's packs. |
| `src/install.asm`, `scripts/mkpak.py`, `scripts/mkd81.py` | The old disk installer. Not part of a release (the board no longer fits its packs). |
| `src/socktest.asm`, `muxdemo`, `stattest`, `logread`, `fsbench`, `pathtest`, `probe` | Test and demo programs. |
| `src/ovl_*.asm` | The overlays (51 of them plus the resident SHA, 3,584 bytes at most each; `docs/overlay.md`, `docs/overlay-map.md`). |
| `system/` | The shipped modules: screens, menus and area menus (the board's `SYSTEM` folder). |
| `sdk/`, `examples/` | The PFile SDK (`u64bbs.inc`, `pfbuild.py`) and example PFiles (`hello.asm`). |
| `scripts/` | Build and release tools: `ovl.py` (overlays), `release.py`, `memmap.py` (the memory map), the `migrate_*.py` data migrations. |
| `tests/` | 6502 simulator tests (`pip install py65`): `python3 tests/boardsim.py`, `cfgsim.py`, `mcisim.py`, `muxsim.py`, `sim.py`, `sha.py`, `lz4sim.py`, `cmdsim.py`, `maintsim.py`, `usersim.py`, `profsim.py`, `twoboard.py` (two boards at once), `msgsim.py` (message bases), `filesim.py`, `pausesim.py`, `bootsim.py`, `zmodemsim.py` (ZMODEM, file bases and the grid; scenarios by `WHICH`). `boardsim.py` takes about 6 minutes; run everything with `sh scripts/rolling_tests.sh <dir>` (a snapshot, results in `<dir>/results/summary.log`). CI runs sha, lz4sim, cmdsim, mcisim, muxsim, sim, cfgsim, boardsim, profsim, twoboard, msgsim, usersim, maintsim, filesim, pausesim, bootsim and the zmodemsim scenarios down, up, upbad, adopt, list and grid. The simulators build with `BOOTSECS=0` (no boot countdown). |
| `docs/` | `profiles-plan.md` (the boards and the multi-board runtime), `install.md`, `design.md`, `mux-protocol.md`, `measurements.md`, `memory-map.md`, `overlay.md`, `overlay-map.md`, `areas.md`, `message-ranges.md`, `layout.md`, `pfile-sdk.md`, `socket-test.md`, `backlog.md`, `maintenance.md`, `decisions.md` (decisions and lessons learned). |
| `release/`, `build/`, `dist/` | Output; ignored by git. |
