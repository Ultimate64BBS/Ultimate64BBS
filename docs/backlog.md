# Backlog

Ideas and open work, roughly in the order we expect to do them. Not a commitment.

## Core services

- Done: account lockout (5 failed logons lock the account for 10 minutes; the console logon is exempt; hardware-tested with a TESTCON build).
- Idle timeout (2026-12-17): hostwide, 60 s (`IDLE_FULL` in board.asm), enforced only while nodes 1-4 all have a caller (`bstate` of each is not 0); never in a transfer (`B_XFER`, `B_XRCV`) and not for the console. The warning (`idle_warn_s`) is still off. Not built: a per-access-level limit, a setting in `BBS.CFG`, hang up after a download.
- Done: dated system log `BOARD/LOG/YYYYMMDD.TXT` (call, logon, bad password, locked, idle, log off, relay hangup, new user, board start).
- Sysop tools: `UL` (user list, level 1) and `EA n` (set an account's level 0-3, level 3; your own account too, but not its level) are built, main menu only. Delete (`D` in `EA`) and validate (set the level: 0 new, 1 user) are built; still to do: an explicit lock flag; a level change reaches a caller who is online at his next logon.
- Node watch for the sysop: built as F2 View (watch, type into it, chat, F7 then Y logs the caller off; see the README and `design.md`).
- Account existence is visible to callers: an unknown handle gets "Invalid handle." straight away, and a locked account gets the LOCKED screen before any password prompt. Hiding it means asking for a password for every handle and answering one generic "Invalid login" (and treating a locked account the same way). Accepted as is: New registration answers "That handle is taken.", so existence is public anyway.
- REU extras: `reu_clear` exists (`reu.asm`) but nothing calls it; show the REU size on the status screen.
- Sysop-only benchmark command in the main menu (memory is tight).

## KERNAL removal

- Done: the board runs with the KERNAL and BASIC ROMs banked out (`src/kfree.asm`: console, keyboard, clock, IRQ, NMI). Files use the UCI DOS target; `$A000-$BFFF` and `$E000-$FFFF` are RAM (code image at `$A000`; the screens are kept in REU bank 2).
- Done: RUN/STOP + RESTORE quits; RUN/STOP alone only ends a local call.

## 80-column local display (CCGMS style)

Render the screen as a hires bitmap with our own 4x8 font instead of the character ROM.

- Bitmap: 8 KB at `$A000-$BFFF` in VIC bank 2. The CPU can write to RAM under the BASIC ROM, so no banking is needed. Check that the range is really unused.
- Colour matrix: 1 KB in the same VIC bank. The transient screen buffer (`$7000-$8EFF`) and the node output buffers (`$9000`+) are in that bank, so something has to move or shrink.
- Font: about 1-2 KB. Draw and scroll code: about 1-2 KB. Own RAM total: roughly 3-5 KB. It saves no memory.
- Colour is limited to two colours per 8x8 cell, so a pair of characters shares colours.
- Drawing is slow (around 100+ cycles per glyph), so use it for one watched node, not every node. Scroll with REU DMA (about 16 ms for 8 KB).
- It only matters for the local console (node watch, local editors). Callers use their own terminals.
- Do it after node watch. First step: a small prototype of the renderer and font to check legibility and speed.

## Housekeeping

- Simulator tests (`tests/`) all pass again and run in CI (`python3 tests/<name>.py`; `boardsim` takes about 6 minutes; CI runs sha, lz4sim, cmdsim, mcisim, muxsim, sim, cfgsim and boardsim; maintsim, pfadmsim (gone: no such test in `tests/`) and usersim are run by hand). Still to cover: PAL timing, the idle and lockout paths on remote nodes.

- Remove the old root `USERS.seq`, `BENCHK.DAT` in the board folder, `BENCHD.DAT` in `/SD/U64BBS`, and `FSBENCH.PRG`.
- Delete the `Tester` test account from `DATA/USERLIST.BIN` when no longer needed.
- Relay: refuse explicit port-forward requests.
- Installer (`src/install.asm`): the 25 KB board no longer fits its packs (buffers at `$C400` collide); releases are a zip only. Fix or delete.
- Tested on hardware: SSH remote caller (logon shows the handle at Main), setup save, three wrong passwords hanging up, lockout and idle on the console.
- Not yet tested: remote "New" registration, lockout and idle on remote nodes, flash-only unit (no SD card), PAL timing, log at date rollover, F2 View, the nightly maintenance, the area "no entries" message and the account editors' edit in place.

## Work queue (2026-12-06, written before the owner went to sleep)

Done and deployed: folder safety check, Folder-first add screen, BBS.CFG fill, list shows the BBS name, F1 redraw guard, start text below the frame after F3 Run, status frame title = BBS name and frame color = COLOR (build after 390; check it on the board). Committed: 3a50495. Not committed: the tests and the frame color work.

Next, in this order:
1. cfgsim: scenarios 1b (first run flow: port field must be cleared first; the board must dial after RUN), then add scenarios for the folder check (system folder, another board's folder, nesting, below the system folder is allowed) and for the add screen with a BBS.CFG fill, and the BBS name on the list. Run one scenario at a time: `python3 /tmp/runsc.py <scenario> <next>` style helper (regenerate it: it copies main()'s header and the scenario's lines into tests/_one.py), tests/_probe.py prints a screen for a key string (use MSYS_NO_PATHCONV=1 in git bash).
2. The other sims (sim, boardsim, usersim, muxsim, maintsim, pfadmsim (gone: no such test in `tests/`), cmdsim, mcisim): they start the board without a machine file (U64BBS.CFG), so it stops in F3. Give the shared helpers (tests/sim.py seed_dos / muxsim.run) a default machine file: SYSDIR=/FLASH/U64BBS, PROFILE=/FLASH/U64BBS/BOARD, BOARD=/FLASH/U64BBS/BOARD,YD, HOST/PORT from the old BBS.CFG key. Then run the whole suite with `sh scripts/rolling_tests.sh /tmp/rtN` and fix what it finds (usersim already failed before today's work).
3. Docs: done 2026-12-07.
4. The multi-board runtime: built 2026-12-07 (see below).

Rules: commit and push only when the owner says so; deploy the PRG and all overlays from one build; build with `PROG=board bash build.sh`.

## Multi-board runtime (built 2026-12-07) and what is left

Built: several boards at once (machine file `BOARD=` lines, per-board `BBS.CFG`, DATA and MODULES), board chosen at the relay, mux v2 hello for every board, per-board REU banks, `ctx_go` switching of the core caches, WHO/OLM/CC isolation, console views (F1: Host view, each board, blank), boot console with the counts, the two-board test. See `docs/profiles-plan.md`, `docs/decisions.md` and the manual chapter *Running several boards*.

Closed 2026-12-12:
1. **REU size check**: done (the REU is always 16 MB: a smaller one or none stops the start with "reu: enable it", tested in boardsim scenario H; boards beyond one per MB are dropped).
2. **F5 and the nightly maintenance for every board**: F5 reloads every board in the host view (SYSUI.OVL op 13, since 2026-12-12; one board in a board's view); the nightly maintenance runs for every board in turn (`clock_tick` switches with `ctx_go`; `mt_more` and `mt_day` are in `ctx_tab`, so each board has its own state, its own LOG and its own MAINT.CFG). `ctx_tab` also had a range that was never switched (`ar_name`: `CTX_N` was 16 for 17 ranges): fixed, `CTX_N` is 18.
3. **Isolation checks** (read through, 2026-12-12): the mail-waiting notice is per board (`mf_bd` compares the board of the mail with the board of the node), F2 View and the status screen show a board's view only its own callers (the host view all, in each board's colour), WHO/OLM/CC are filtered by board. Paging the sysop is **one flag for all boards on purpose** (the sysop is one person): the border flashes for any pager and the tune is the one of the pager's board (`sd_bk`). Not tested with live callers on two boards.

Left, roughly in this order:
4. **Per-board overlay overrides** (design in `profiles-plan.md`: content overlays only, boot and F5, fall back to the shared one) and the boot console's `Changed Overlays` and MENU counts.
5. **The board colour in the F1 frame** (done 2026-12-12: `bx_col` reads the console board's colour from `bd_cc` through `con_bd`, not `cf_col` of the board the core serves; not yet seen on the real console).
6. Maybe some day: an opt-in link between boards (`LINK=`); not planned.
7. Test on the real board: the host view, the boot countdown, two boards with callers at once, the relay board menu.
