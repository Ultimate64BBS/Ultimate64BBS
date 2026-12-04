# Ultimate64 BBS (U64BBS): notes for Claude Code

Multinode BBS for the C64 Ultimate, written in 6502 assembly (64tass) by Christopher Painter.
Read these first: `docs/decisions.md` (decisions, **lessons learned**, open items), `docs/overlay.md` (overlay
slots and limits), `docs/memory-map.md`, `docs/maintenance.md`, `docs/pfile-sdk.md`, `README.md`.

## Standing instructions from the owner
- Choose the order of work and go as far as possible without asking; deploy, restart and test at will.
- **Commit to git only when told.** Never push unless asked. Commit as the author already in the history.
- Keep file names stable when rebuilding (the build number is printed inside the program).
- RAM is the constraint: keep the core small and put features in overlays. Check free core bytes before adding a hook.
- The board is not production yet (owner, 2026-12-03): deploy without waiting for the test suite (run it alongside and fix
  what it finds), and do not worry about who is logged on: deploy and reboot whenever needed.
- Plan big features (for example Wheel of Fortune) with the owner before building them.

## Build, test, deploy (details in `docs/decisions.md`, "Lessons learned")
- Build: `PROG=board bash build.sh`. Core must end below `$7600`; each overlay must be under 3,584 bytes (INIT.OVL once hung the boot at 3,562 bytes and booted at 3,551; 3,556 hung too. The menu code moved to MENU.OVL on 2026-12-03, so INIT is 3,085 bytes now: still keep it under 3,551 until the cause is known)
  (no build check: look at the file size). Console code is assembled at `$A000` (`src/kfcode.asm`).
- Tests: `python3 tests/boardsim.py` (about 6 minutes) plus `cfgsim mcisim cmdsim pfadmsim usersim muxsim maintsim`.
  Do not run `build.sh` while a suite runs. `muxsim` prints a harmless PASS line containing "FAIL".
- Deploy to the real C64U (`/flash/U64BBS.prg`, overlays in `/flash/U64BBS/SYSTEM/OVERLAYS`) through the
  `c64bridge-local` MCP tools; always deploy the PRG and all overlays from the same build. The owner tests with SyncTERM.
- Adding an overlay: `src/ovl.asm` (const, name table, preload), `build.sh`, `scripts/release.py`, `dist/`.

## Where things stand (2026-12-02)
- Slots 0-13 are used (MAINT is 12, MENU 13); 14-15 are free. Core has 12 bytes free (`python3 scripts/memmap.py`). F5 reloads the PFiles live (no logoff needed) and reports failures; PFiles can have up to 7 parts (`api_part`, `NAME1.PF`..`NAME7.PF`; parts 4-7 added 2026-12-02).
- **Unverified on real hardware:** the nightly maintenance (first run 04:00; look for "MAINT OLD LOGS DELETED" in
  the log; it uses UCI DOS calls $13/$14/$09 for listing and delete) and the idle new-mail notice for self-feedback.
- Open items are listed at the end of `docs/decisions.md`.
- Related repo: GoldenTempleBBS (this board's own content, private). The Wheel of Fortune PFile (private) lives in its own repo, D:\GitHub\WheelOfFortune; the plan is in its
  `PLAN.md`; Dotoran must approve the quality before anything is published.
