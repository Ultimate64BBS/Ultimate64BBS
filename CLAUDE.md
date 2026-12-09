# Ultimate64 BBS (U64BBS): notes for Claude Code

Multinode BBS for the C64 Ultimate, written in 6502 assembly (64tass) by Christopher Painter.
Read these first: `docs/decisions.md` (decisions, **lessons learned**, open items), `docs/overlay.md` (overlay
slots and limits), `docs/memory-map.md`, `docs/maintenance.md`, `docs/pfile-sdk.md`, `README.md`.

## Standing instructions from the owner
- Choose the order of work and go as far as possible without asking; deploy, restart and test at will.
- **Commit to git only when told, and push every commit** (owner, 2026-12-06). Commit as the author already in the history.
- Keep file names stable when rebuilding (the build number is printed inside the program).
- RAM is the constraint: keep the core small and put features in overlays. Check free core bytes before adding a hook.
- The board is not production yet (owner, 2026-12-03): deploy without waiting for the test suite (run it alongside and fix
  what it finds), and do not worry about who is logged on: deploy and reboot whenever needed.
- Plan big features (for example Wheel of Fortune) with the owner before building them.

## Build, test, deploy (details in `docs/decisions.md`, "Lessons learned")
- Build: `PROG=board bash build.sh`. Core must end below `$7600` (headroom 273 bytes on 2026-12-07 after bd_tab moved to $BEF4); each overlay must be under 3,584 bytes (an earlier INIT.OVL hung the boot at 3,556 and 3,562 bytes; on 2026-12-04 INIT padded to 3,583 bytes booted and reloaded with F5 on the real board, and REG ran at 3,583 too, so the hang was not the size. Sizes on 2026-12-07: INIT 3,577, BEDIT 3,583, REG 3,579, ED2 3,546, MAIL 3,522, BOARDS 3,521)
  (`scripts/ovl.py` only fails above 4,096 bytes: the 3,584 limit has no build check, look at the file size). Console code is assembled at `$A000` (`src/kfcode.asm`).
- Tests: `python3 tests/boardsim.py` (about 6 minutes) plus `cfgsim mcisim cmdsim usersim muxsim maintsim sim sha lz4sim`. CI runs sha, lz4sim, cmdsim, mcisim, muxsim, sim, cfgsim, boardsim, profsim and twoboard (two boards at once); the screens the tests load are `system/modules/` (no tests/systext, no C-Net files in this repo).
  Run the suite as `sh scripts/rolling_tests.sh <dir>`: it copies the tree to a snapshot and tests there, so building and deploying in the repo while it runs is fine (results in `<dir>/results/summary.log`). Running the tests directly in the repo is the old way: then do not run `build.sh`. `muxsim` prints a harmless PASS line containing "FAIL".
- Deploy to the real C64U (`/flash/U64BBS.prg`, overlays in `/flash/U64BBS/SYSTEM/OVERLAYS`) through the
  `c64bridge-local` MCP tools; always deploy the PRG and all overlays from the same build. The owner tests with SyncTERM.
- Boot ROM: `src/boot.asm` is a Kernal ROM written from scratch (build/u64bbs_kernal.bin, 8 KB) that loads and starts /FLASH/U64BBS.PRG through the UCI; installed as /Flash/roms/u64bbs_kernal.bin, picked as the Kernal ROM in the C64U settings (`tests/bootsim.py`). Verified on the real board 2026-12-05: it boots the board by itself. A new Kernal file needs a cold start (`machine:reboot`, not just a reset). Lesson: write `$01` before `$00` (the direction register), or the ROM banks switch off under the running code and the CPU dies. Debug aid: stage numbers in `$0110` (stack page)..
- Adding an overlay: `src/ovl.asm` (the `OVL_` constant, the name table, the `pl_tab` preload table), the overlay lists in `build.sh` and `scripts/release.py`. (`dist/` is not in the repo: nothing reads it.)

## Where things stand (2026-12-07)
- **Multi-board runtime is built.** One C64U serves several boards at once (tested with two: The Golden Temple "PROD" and "STOCK" Ultimate64): the machine file `/FLASH/CONFIG/U64BBS.CFG` lists them (`BOARD=folder,flags`), each folder has its own `BBS.CFG`, `DATA` and `MODULES`; the caller picks the board at the relay; mux v2 hello for every board; per-board REU bank offset (16 x list position; boards beyond one per MB of REU are dropped at start); core caches switched by `ctx_go` (`ctx_tab`, a variable that belongs to a board must be in it); WHO, OLM and CC are filtered by board. Console: F1 cycles Host view -> boards -> blank screen, F4 is unused, F7/F8 are off in the Host view. Boot console with counts and the `BOOTSECS` countdown (simulators build with 0). Read `docs/profiles-plan.md` (end), `docs/decisions.md` and the manual chapter `manual/07-multiple-boards.md`.
- Slots 0-15 are used (MAINT is 12, MENU 13, BEDIT 14, BOARDS 15): none is free; **slots 32 and up live in REU bank 64 and up (the REU is always 16 MB; 2026-12-09): VISEDP.OVL is 32, VISED.OVL 33, AREAED.OVL 34, AREAED2.OVL 35, GFILE.OVL 36, AREALST.OVL 37; MSGS.OVL (message bases, read side) is 38; slots 39-47 are free for new overlays (16 per bank, `ovl_bk` in `src/ovl.asm`), PFile parts take slots 31 down.** **Core headroom is 8 bytes (2026-12-10, with message bases stage 1; the console code at $A000 has 4 bytes of room, kfcode.asm holds pa_files helpers)** (`python3 scripts/memmap.py`): new features go into overlays. INIT.OVL is 3,580 of 3,584 bytes (its `preload` moved to MENU.OVL op 27, which hands back to INIT op 7), MENU.OVL 3,386, AREAED 3,581. **Folders (stage 0 of `docs/message-bases-plan.md`, built 2026-12-09):** an entry `ITEM 0 folder NAME title` in an area's list is a list inside the area that takes no area slot (`n_fold` per node, name in `rg_name`, title in `bi_name`; list `AREAS/NAME/NAME.LST`, art and files in that folder; PFile programs stay in the folder of the AREA, `AREAS/<AREA>/<PFILE>`). INIT compiles the folders' entries into the area's table (`ai_fold`), AREALST op 26 reads the folder list from disk into REU bank 101 (page `bk_off*4 + node*8`) before every show; `AD` in the area editor adds a folder; Q leaves the folder first. F5 reloads the PFiles live (no logoff needed) and reports failures; PFiles can have up to 7 parts (`api_part`).
- Left to do for several boards: REU size check, nightly maintenance for every board, isolation checks for paging the sysop, F2 View and the mail notice, per-board overlay overrides (design only), the board colour in the F1 frame per node (list in `docs/backlog.md`).
- **Unverified on real hardware:** only the 04:00 trigger of the nightly maintenance (look for "MAINT OLD LOGS DELETED" in
  the log the morning after a log file has gone stale). On 2026-12-07 the owner ran the `NIGHT` command on the real board (the folder
  listing worked and an old `20251204.TXT` was deleted: UCI DOS calls $13/$14/$09 verified; the `.TXT` match ignores case) and saw the
  idle new-mail notice for self-feedback ("you have new mail. Type MR to read it").
  The multi-board runtime was tested on the real board by the owner on 2026-12-07 (F1 views, host view colours, F7/F8 off in the host view,
  boot countdown pause and resume, isolation with two live callers, the relay board menu).
- Open items are listed at the end of `docs/decisions.md`.
- Related repo: GoldenTempleBBS (this board's own content, private). The Wheel of Fortune PFile (private) lives in its own repo, D:\GitHub\WheelOfFortune; the plan is in its
  `PLAN.md`; Dotoran must approve the quality before anything is published.
