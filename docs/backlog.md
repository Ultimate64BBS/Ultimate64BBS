# Backlog

Ideas and open work, roughly in the order we expect to do them. Not a commitment.

## Core services

- Done: account lockout (5 failed logons lock the account for 10 minutes; the console logon is exempt; hardware-tested with a TESTCON build).
- Done: idle timeout (warn at 5, log off at 6 minutes, set in setup items 5 and 6, 0 = off; console exempt; hardware-tested).
- Done: dated system log `LOG/YYYYMMDD.TXT` (call, logon, bad password, locked, idle, log off, new user, board start).
- Sysop tools: edit, delete and validate users, access levels.
- Node watch for the sysop: pick a node, watch the session, type into it, break into chat, log it off.
- First-install flow: open the setup menu when there is no `BBS.CFG`, show the detected board folder, create `SYSDATA`, drop the redundant sysop-name field.
- REU extras: `reu_clear`, show the REU size on the status screen.
- Sysop-only benchmark command in the main menu (memory is tight).

## KERNAL removal

- Done: `BBS.CFG`, the user table and the screens use the UCI DOS target.
- Left: one `CD//` in `dos_init` (SoftIEC), then clock, keyboard and console, then bank out the ROMs for about 16 KB.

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
- README and docs are partly stale (files now go through the DOS target; file names carry `.SEQ`).
- Re-run the simulator scenarios with the `.SEQ` names. Scenario I (user table) never finished a full run.
- Relay: refuse explicit port-forward requests.
- Tested on hardware: `BBS.CFG` save, three wrong passwords hanging up.
- Not yet tested: remote "New" registration over telnet, lockout and idle on remote nodes (needs the relay), PAL timing, log at date rollover.
- Simulator scenarios (`tests/`) still need updating for the DOS file access, the new menu text and the lockout, idle and log paths.
- Nothing is committed to git yet.
