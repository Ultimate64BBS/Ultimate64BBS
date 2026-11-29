# Backlog

Ideas and open work, roughly in the order we expect to do them. Not a commitment.

## Core services

- Done: account lockout (5 failed logons lock the account for 10 minutes; the console logon is exempt; hardware-tested with a TESTCON build).
- Done: idle timeout (warn at 5, log off at 6 minutes, set in setup items 5 and 6, 0 = off; console exempt; hardware-tested).
- Done: dated system log `LOG/YYYYMMDD.TXT` (call, logon, bad password, locked, idle, log off, new user, board start).
- Sysop tools: edit, delete and validate users, access levels.
- Node watch for the sysop: pick a node, watch the session, type into it, break into chat, log it off.
- LOCKED screen: it is shown only for an existing account, so it reveals that the account exists; use the normal bad-password path instead.
- Autostart ROM patch: keep the procedure (and a patch script) in the repo; today it is described only in `docs/install.md`.
- REU extras: `reu_clear`, show the REU size on the status screen.
- Sysop-only benchmark command in the main menu (memory is tight).

## KERNAL removal

- Done: the board runs with the KERNAL and BASIC ROMs banked out (`src/kfree.asm`: console, keyboard, clock, IRQ, NMI). Files use the UCI DOS target; `$A000-$BFFF` and `$E000-$FFFF` are RAM (code image at `$A000`, screen cache at `$A800-$B5FF`).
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

- Remove the old root `USERS.seq`, `BENCHK.DAT` in the board folder, `BENCHD.DAT` in `/SD/U64BBS`, and `FSBENCH.PRG`.
- Delete the `Tester` test account from `SYSDATA/USERS.SEQ` when no longer needed.
- Re-run the simulator scenarios (`tests/`). Scenario I (user table) never finished a full run. They also need updating for the DOS file access, the new menu text, the lockout, idle and log paths, and the KERNAL-free build.
- Relay: refuse explicit port-forward requests.
- Installer (`src/install.asm`): the 25 KB board no longer fits its packs (buffers at `$C400` collide); releases are a zip only. Fix or delete.
- Tested on hardware: SSH remote caller (logon shows the handle at Main), setup save, three wrong passwords hanging up, lockout and idle on the console.
- Not yet tested: remote "New" registration, lockout and idle on remote nodes, flash-only unit (no SD card), PAL timing, log at date rollover, `node watch (F2 View)`.
