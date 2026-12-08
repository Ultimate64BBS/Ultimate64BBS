# Overlays

The board's resident core has to stay small (see [memory-map.md](memory-map.md)), so a module that is not
needed all the time is an **overlay**: a file in `SYSTEM/OVERLAYS/` (in the board's folder) that
runs in a fixed window of RAM.

## How it works

- The window is `$E000-$EFFF` (4 KB of the RAM under the KERNAL ROM). `src/ovl_<name>.asm` is assembled for
  `$E000` by `scripts/ovl.py`, which `build.sh` runs after the core. Output: `build/<core>.<name>.ovl`.
- Header: `"OV"`, the core build number (word), then `jmp entry`. `ovl_call` (A = slot) loads the overlay into
  the window and calls the entry; the entry's carry comes back.
- First use reads the file from `SYSTEM/OVERLAYS/` (the slot's name is in `ovl_names`); once the REU is known the
  image is also stashed in REU bank 15 (slot *n* at offset *n* x `$1000`). Later calls fetch from the REU:
  about 1 ms per KB, no disk access. F5 (reload) forgets what was loaded.
- The overlay uses the core's variables and routines **by name**: `scripts/ovl.py` turns the core's label
  file into `build/core-<name>.inc`. An overlay is therefore only good for the build it was made with. The
  loader compares the build number and refuses any other (message "Module missing or not for this build").
  The release carries the core and its overlays together.

## SHA is resident

`SHA.OVL` is the one exception: it is not loaded into the window. The board reads it once at start-up (and on F5)
to `$F000`, in the free RAM above the window, and keeps it there (`SHA_BASE`, `sha_load` in `ovl.asm`). Every part
of the board, an overlay included, can therefore hash a password at any time without swapping anything out
(`ur_hash` does `jmp SHA_ENTRY`). It is built for `$F000` (`ovl_sha.asm`). `scripts/ovl.py` accepts up to 4090 bytes, but the SHA variables start at `$FA00`, so the code can use `$F000-$F9FF` (2,560 bytes); it is 2,330 now.

## Rules for an overlay

- Under 3,584 bytes (INIT.OVL is 3,577 now, BEDIT 3,583, REG 3,579: every byte counts; data such as the short paging bell was moved into the core, `s_bell`): the code must end below the state page at `$EE00`. `scripts/ovl.py` only fails above 4,096 bytes, so check the file size yourself. An earlier INIT.OVL hung the boot at 3,556 and 3,562 bytes, but on 2026-12-04 INIT padded to 3,583 bytes booted and reloaded (F5) on the real board, so the size was not the cause (it is unexplained). Put the entry in the header's `jmp`.
- Run to completion like any module: no waiting for another node.
- It may use the same zero page and buffers as the core code that calls it, but must not load another
  overlay (there is one window).
- Do not read an overlay from disk while a screen or another disk read is in progress: the file system has
  one open file. So the board reads every overlay into the REU at start and on F5 (`ovl_preload`); an overlay
  that callers need (SHA) is required, and the board stops with a message when it is missing.
  A read that fails at start is tried once more. After the preload `ovl_nodisk` is set: the USERS and REG overlays are
  then never read from disk inside a caller's command. If it is not in the REU, UL and EA show the caller
  "Not available right now." and the prompt returns; F5 (or a restart) loads it again.
- An overlay must not call another overlay (one window). Put what belongs together into one overlay.

## Slots

| Slot | File | Entry | Contents |
| --- | --- | --- | --- |
| 0 | `SETUP.OVL` | `OVL_SETUP` | the console setup menu: C=0 saved, C=1 left without saving (`ovl_setup.asm`: setup menu, save, idle check). Ops: 1 the status frame, 2 the built-in status screen, 3 show a file, 4-6 the F2 View, 7 the REU check at start, 9 the clock and the uptime written in place (the status screen is not redrawn). Size 3,386 |
| 1 | `SHA.OVL` | `OVL_SHA` | SHA-256 of `sh_in`, `sh_n` bytes into `sh_out` (`ovl_sha.asm` includes `sha256.asm`; the variables stay in the core, `sha256vars.asm`). The board does not start without it |
| 2 | `USERS.OVL` | `OVL_USERS` | the sysop tools, chosen by `ovl_op`: 0 `ul_list` (one page of the user list for the `ULIST` screen: `UL`, `UL 2`; twenty users per page into v107-v126, the page and page count in v90 and v91; also op 14 `ul_keyop`, a key typed after a page, with the result in `ea_res`), 2 `ea_show` (EA n: names the account in v108/v109, or leaves a message in v108 and `ea_res`=1), 3 `ea_apply2` (sets the level typed at "New level", saves the account). Ops 8..12 (`OP_EA*`) are the EA glue the core used to hold: the field typed, the level, the handle, Delete answered Y, the new password; each ends in a screen. Missing: the command says so and nothing else happens |
| 3 | `INIT.OVL` | `OVL_INIT` | start-up work, run at start and on F5 before callers arrive: every module's `MODULE.TXT` into the REU, the menus, the lists, the area tables, the PFile parts (`ovl_init.asm`). The board stops when it is missing. Ops (`ovl_op`): 1 the lists only (menus + PFiles, F5), 2 the users file (silent), 3 screens + menus (counted for the boot console, silent), 4 the PFiles only (F5 live), 6 a board's PFiles at start, then the paging sound, 9 prints the system line of the boot console, 10 prints a board's lines (Changed / Added). The counts live in core variables (`c_scn`, `c_pfl`, `c_pfs`, `ovr_scr`, `ovr_men`, `ld_n`, `bd_cc`). Size 3,577 of 3,584 |
| 4 | `REG.OVL` | `OVL_REG` | new users, PW and the security question, chosen by `ovl_op` (`OP_REGNAME` 10 ... `OP_PWAGAIN` 15, 21-25 `OP_BADPW`..`OP_FANS`: the question at registration, at a wrong password, and SECQ): the name, password and confirmation typed after New, and PW's current/new/again. `reg_ovl` in `board.asm` starts it; the data (`rg_name`, `rg_pw`) stays in the core and the routines leave any carry (the entry clears it). Missing: registering shows the closed-to-new-users screen, PW says it is not available. Read at start (not from disk during a caller's command) |
| 5 | `TALK.OVL` | `OVL_TALK` | paging the sysop and chat between callers (`ovl_talk.asm`) |
| 6 | `ED.OVL` | `OVL_ED` | the line editor: every key of the text typed in state B_ED, and the dot commands (`ovl_ed.asm`) |
| 7 | `MAIL.OVL` | `OVL_MAIL` | mail and feedback: one file per message in `LOCAL/DATA/USERS/NNN/MAIL`, the commands `MS`, `ML`, `R` and the new-mail notice (`ovl_mail.asm`) |
| 8 | `ED2.OVL` | `OVL_ED2` | the editor's help and the further dot commands (chained from ED.OVL) |
| 9 | `ED3.OVL` | `OVL_ED3` | the editor's help screens (op 1, 4) and `.Q`, quote the last message read (op 7); chained from ED2.OVL |
| 10 | `EP.OVL` | `OVL_EP` | EP, the caller's preferences: local time (the clock moved by whole hours) and editor (ED.OVL chains here when the operand is XEP) |
| 11 | `CC.OVL` | `OVL_CC` | the conference (`CC`/`CONF`): callers chat line by line (`ovl_cc.asm`) |
| 12 | `MAINT.OVL` | `OVL_MAINT` | the nightly maintenance (`ovl_maint.asm`, see `maintenance.md`) and the multi-board services. Ops: 1 the nightly tick (once a minute from `clock_tick`), 2 the sysop command `MAINT`, 3 the paging sound, 4 the boards list at start (the machine file's `BOARD=` lines into `bd_tab`, the active ones into `bd_ai`), 5 board `bd_sel`'s settings into the core (folder and `BBS.CFG`), 6 the relay hello for every active board, 7 F1 peek during a local call, 8 the boot console's `Board N Folder` line |
| 13 | `MENU.OVL` | `OVL_MENU` | the command lists of the main menu and the global help (`ovl_menu.asm`, called by `menu_build`): the section of every command the caller's level reaches, as text or as a data row `cmd|name|description` made with the `[ROW]` section |
| 14 | `BEDIT.OVL` | `OVL_BEDIT` | the board editor and add-board screen (rows: Folder first, checked and created on request; BBS name, Color 0-15, Default, IP-Relay, Active last; then Remove or Add, and BACK) and the board's own IP-Relay screen (`ovl_bedit.asm`; size 3,583 of 3,584). The paging sound is `MAINT.OVL` op 3 |

| 15 | `BOARDS.OVL` | `OVL_BOARDS` | F3 opens it first (`ovl_boards.asm`): the host (name, system folder, IP-Relay with Test and the link state) and the list of boards (`*` default, number, BBS name, on/off), the ADD A BOARD and RUN buttons. The list is the `BOARD=folder,flags` lines of the machine file `/FLASH/CONFIG/U64BBS.CFG` (D default, Y/N active; there is no BOARDS.CFG any more). Cursor driven: Enter or the row's letter; a board row opens BEDIT.OVL, N adds a board (the same screen, button Add; only when every field is filled), RUN starts (needs an active board, else boot stays in F3). Rules: default may be inactive or removed (removing only drops the entry), at most 4 boards. Size 3,521. The boards run side by side: see `profiles-plan.md` |

No slot is free now (0-15 are used). Slots 16-31 hold the parts of PFiles (REU bank 14, `pfile.asm`).

Adding one: write `src/ovl_<name>.asm` (start it like `ovl_setup.asm`), add its name to `ovl_names` and a
`OVL_<NAME>` slot number in `src/ovl.asm`, and a line in `build.sh` and `scripts/release.py`.

## Overlays and boards (2026-12-07)

- **Overlays are shared by all boards.** The 15 overlays of the preload list are read once into REU bank 15 (not shifted per board; SHA.OVL is resident at `$F000`, not a slot), so every board runs the same code. The boot console counts them as `Overlays 15` (the 14 of the preload list plus INIT; the 16 files shipped also include SHA).
- **Per-board overrides are designed, not built** (owner agreed, 2026-12-07): a board may put its own copy of a content overlay in `<board>/OVERLAYS/NAME.OVL`; it would be read at boot and on F5 only; a refused file (old build number, too large) falls back to the shared overlay and says so on the boot screen. Overridable: REG, TALK, ED + ED2 + ED3 + ED4 (one unit), MAIL, CC, MENU. Never overridable: INIT, MAINT, SETUP, BOARDS, BEDIT (infrastructure) and SHA (resident). The boot console's `Changed Overlays` count is a fixed 0 until this exists.
- Today a file in a board's `OVERLAYS` folder is looked up by the loader (`n_places` 5, then `SYSTEM/OVERLAYS`) with the folder of the board in the core at preload time, and the result is shared by every board; do not rely on it.
- An overlay must not touch the cached state of another board: the core's per-board state is switched by `ctx_go` (see `memory-map.md`), and an overlay that adds state to the core has to add it to `ctx_tab` or it leaks between boards.
