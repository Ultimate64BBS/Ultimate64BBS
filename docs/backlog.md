# Backlog

Ideas and open work, roughly in the order we expect to do them. Not a commitment.

## Core services

- Done: account lockout (5 failed logons lock the account for 10 minutes; the console logon is exempt; hardware-tested with a TESTCON build).
- Idle timeout: switched off (the code stays, `idle_warn_s` and `idle_out_s` in board.asm are 0; the setup items are gone). To be rebuilt as part of the access levels.
- Done: dated system log `LOG/YYYYMMDD.TXT` (call, logon, bad password, locked, idle, log off, relay hangup, new user, board start).
- Sysop tools: `UL` (user list, level 1) and `EA n` (set an account's level 0-3, level 3; your own account too, but not its level) are built, main menu only. Still to do: lock, delete and validate in `EA`; a level change reaches a caller who is online at his next logon.
- Node watch for the sysop: pick a node, watch the session, type into it, break into chat, log it off.
- Account existence is visible to callers: an unknown handle gets "Invalid handle." straight away, and a locked account gets the LOCKED screen before any password prompt. Hiding it means asking for a password for every handle and answering one generic "Invalid login" (and treating a locked account the same way). Accepted as is: New registration answers "That handle is taken.", so existence is public anyway.
- REU extras: `reu_clear`, show the REU size on the status screen.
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

- Simulator tests (`tests/`) all pass again and run in CI (`python3 tests/<name>.py`; about 4 minutes in total). Still to cover: PAL timing, the idle and lockout paths on remote nodes, node watch.

- Remove the old root `USERS.seq`, `BENCHK.DAT` in the board folder, `BENCHD.DAT` in `/SD/U64BBS`, and `FSBENCH.PRG`.
- Delete the `Tester` test account from `DATA/USERS.SEQ` when no longer needed.
- Relay: refuse explicit port-forward requests.
- Installer (`src/install.asm`): the 25 KB board no longer fits its packs (buffers at `$C400` collide); releases are a zip only. Fix or delete.
- Tested on hardware: SSH remote caller (logon shows the handle at Main), setup save, three wrong passwords hanging up, lockout and idle on the console.
- Not yet tested: remote "New" registration, lockout and idle on remote nodes, flash-only unit (no SD card), PAL timing, log at date rollover, `node watch (F2 View)`.
