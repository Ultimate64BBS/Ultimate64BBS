# Overlays

The board's resident core has to stay small (see [memory-map.md](memory-map.md)), so a module that is not
needed all the time is an **overlay**: a file in `SYSTEM/OVERLAYS/` (in the board's folder) that
runs in a fixed window of RAM.

## How it works

- The window is `$E000-$EFFF` (4 KB of the RAM under the KERNAL ROM). `src/ovl_<name>.asm` is assembled for
  `$E000` by `scripts/ovl.py`, which `build.sh` runs after the core. Output: `build/<core>.<name>.ovl`.
- Header: `"OV"`, the core build number (word), then `jmp entry`. `ovl_call` (A = slot) loads the overlay into
  the window and calls the entry; the entry's carry comes back.
- First use reads the file from `SYSTEM/OVERLAYS/` (the file is `NN-NAME.OVL`, see below); once the REU is known the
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

- Under 3,584 bytes (sizes on 2026-12-13: INIT 3,469, REG 3,569, VISED 3,583, MENU 3,552, ED 3,579, MAIL 3,578, MSGS5 3,572, BEDIT 3,518: every byte counts; data such as the short paging bell was moved into the core, `s_bell`): the code must end below the state page at `$EE00`. `scripts/ovl.py` fails the build above 3,584 bytes (since 2026-12-12). An earlier INIT.OVL hung the boot at 3,556 and 3,562 bytes, but on 2026-12-04 INIT padded to 3,583 bytes booted and reloaded (F5) on the real board, so the size was not the cause (it is unexplained). Put the entry in the header's `jmp`.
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
| 0 | `SETUP.OVL` | `OVL_SETUP` | the settings files written (op 8, the first start after an update converts the old file) and the REU check at start-up (op 7); `ovl_setup.asm`, 978 bytes. The console status screen and the F2 View are STATUS.OVL (slot 52) |
| 1 | `SHA.OVL` | `OVL_SHA` | SHA-256 of `sh_in`, `sh_n` bytes into `sh_out` (`ovl_sha.asm` includes `sha256.asm`; the variables stay in the core, `sha256vars.asm`). The board does not start without it |
| 2 | `USERS.OVL` | `OVL_USERS` | the sysop tools, chosen by `ovl_op`: 0 `ul_list` (one page of the user list for the `ULIST` screen: `UL`, `UL 2`; twenty users per page into v107-v126, the page and page count in v90 and v91; also op 14 `ul_keyop`, a key typed after a page, with the result in `ea_res`), 2 `ea_show` (EA n: names the account in v108/v109, or leaves a message in v108 and `ea_res`=1), 3 `ea_apply2` (sets the level typed at "New level", saves the account). Ops 8..12 (`OP_EA*`) are the EA glue the core used to hold: the field typed, the level, the handle, Delete answered Y, the new password; each ends in a screen. Missing: the command says so and nothing else happens |
| 3 | `INIT.OVL` | `OVL_INIT` | start-up work, run at start and on F5 before callers arrive: every module's `MODULE.TXT` into the REU, the menus, the lists, the area tables, the PFile parts (`ovl_init.asm`). The board stops when it is missing. Ops (`ovl_op`): 1 the lists only (menus + PFiles, F5), 2 the users file (silent), 3 screens + menus (counted for the boot console, silent), 4 the PFiles only (F5 live), 6 a board's PFiles at start, then the paging sound, 9 prints the system line of the boot console, 10 prints a board's lines (Changed / Added). The counts live in core variables (`c_scn`, `c_pfl`, `c_pfs`, `ovr_scr`, `ovr_men`, `ld_n`, `bd_cc`). Op 7 is the lists after MENU.OVL op 27 (`preload` lives there now); `ai_fold` compiles the entries of the area's folders. Size 3,469 of 3,584 on 2026-12-13 |
| 4 | `REG.OVL` | `OVL_REG` | new users, PW and the security question, chosen by `ovl_op` (`OP_REGNAME` 10 ... `OP_PWAGAIN` 15, 21-25 `OP_BADPW`..`OP_FANS`: the question at registration, at a wrong password, and SECQ): the name, password and confirmation typed after New, and PW's current/new/again. `reg_ovl` in `board.asm` starts it; the data (`rg_name`, `rg_pw`) stays in the core and the routines leave any carry (the entry clears it). Missing: registering shows the closed-to-new-users screen, PW says it is not available. Read at start (not from disk during a caller's command) |
| 5 | `TALK.OVL` | `OVL_TALK` | paging the sysop and chat between callers (`ovl_talk.asm`) |
| 6 | `ED.OVL` | `OVL_ED` | the line editor: every key of the text typed in state B_ED, and the dot commands (`ovl_ed.asm`) |
| 7 | `MAIL.OVL` | `OVL_MAIL` | mail and feedback: one file per message in `BOARD/USERS/NNN/MAIL`, the commands `MS`, `ML`, `R` and the new-mail notice (`ovl_mail.asm`) |
| 8 | `ED2.OVL` | `OVL_ED2` | the editor's help and the further dot commands (chained from ED.OVL) |
| 9 | `ED3.OVL` | `OVL_ED3` | the editor's help screens (op 1, 4) and `.Q`, quote the last message read (op 7); chained from ED2.OVL |
| 10 | `EP.OVL` | `OVL_EP` | EP, the caller's preferences: local time (the clock moved by whole hours) and editor (ED.OVL chains here when the operand is XEP) |
| 11 | `CC.OVL` | `OVL_CC` | the conference (`CC`/`CONF`): callers chat line by line (`ovl_cc.asm`) |
| 12 | `MAINT.OVL` | `OVL_MAINT` | the nightly maintenance (op 1 the tick, op 2 the `MAINT` command, see `maintenance.md`) and the palette (op 11); `ovl_maint.asm`, 1,375 bytes; op 12 is the FidoNet import at the nightly run. The boards services are BOARDRT.OVL (49), the paging sound, F1 peek and the area prompt SYSUI.OVL (50) |
| 13 | `MENU.OVL` | `OVL_MENU` | the command lists of the main menu and the global help (`ovl_menu.asm`, called by `menu_build`): the section of every command the caller's level reaches, as text or as a data row `cmd|name|description` made with the `[ROW]` section |
| 14 | `BEDIT.OVL` | `OVL_BEDIT` | the board editor and add-board screen (rows: Folder first, checked and created on request; BBS name, Color 0-15, Default, IP-Relay, Active last; then Remove or Add, and BACK) and the board's own IP-Relay screen (`ovl_bedit.asm`; size 3,518 of 3,584 on 2026-12-13). The paging sound is `MAINT.OVL` op 3 |

| 15 | `BOARDS.OVL` | `OVL_BOARDS` | F3 opens it first (`ovl_boards.asm`): the host (name, system folder, IP-Relay with Test and the link state) and the list of boards (`*` default, number, BBS name, on/off), the ADD A BOARD and RUN buttons. The list is the `BOARD=folder,flags` lines of the machine file `/FLASH/CONFIG/U64BBS.CFG` (D default, Y/N active; there is no BOARDS.CFG any more). Cursor driven: Enter or the row's letter; a board row opens BEDIT.OVL, N adds a board (the same screen, button Add; only when every field is filled), RUN starts (needs an active board, else boot stays in F3). Rules: default may be inactive or removed (removing only drops the entry), at most 4 boards. Size 3,530. The boards run side by side: see `profiles-plan.md` |

| 32 | `VISEDP.OVL` | `OVL_VISEDP` | the visual editor for PETSCII callers, pet40 and pet80 (`ovl_visedp.asm`, about 3,100 bytes), in REU bank 64 (2026-12-09: was slot 30) |
| 33 | `VISED.OVL` | `OVL_VISED` | the visual ANSI editor (`ovl_vised.asm`, about 3,200 bytes): see the section below |
| 34 | `AREAED.OVL` | `OVL_AREAED` | the area editor, first part: `A`, `AL`, `AD`, `AT` with their prompts (state `B_AEI`; the state of a node's questions is in `rg_pw`) (`ovl_areaed.asm`) |
| 35 | `AREAED2.OVL` | `OVL_AREAED2` | the area editor, second part: `AO` (adopt orphans: files of the area's folder become entries) and `X` (alphabetize); AREAED chains to it with `ov_chain` (`ovl_areaed2.asm`). Both include `ovl_areaed.inc` |
| 36 | `MSGS2.OVL` | `OVL_MSGS2` | posting to a message base: `P`, `RES`, the subject, the editor saved (ops 29, 3, 9; `ovl_msgs2.asm`) |
| 37 | `AREALST.OVL` | `OVL_AREALST` | the list of an area (op 24) and the choice of an entry by number (op 25) (`ovl_arealst.asm`, 2,934 bytes on 2026-12-13): it reads the area's list text from the REU (bank 100, `LST_BANK`; INIT.OVL's `ai_stash` put it there) in 256 byte windows, so a list has no limit of its own except 60 entries and 2,047 bytes. Op 26 (first thing `area_show` does): for a caller in a folder the folder list is read from the disk into REU bank 101, then MENU.OVL op 22. A `folder` entry sets `n_fold` and the folder's name and title (op 25) |
| 38 | `MSGS.OVL` | `OVL_MSGS` | the message bases, read side (`ovl_msgs.asm`, 3,524 bytes on 2026-12-13; also `TAG` and `NET`): AREALST op 24 hands over (ovl_op 28) when the caller is in a base (`n_fold` = 2). `ms_req` = 0: the threads, newest first, ten to a page; `ms_req` = 1: `entry BASE R`, `N` or `T` (the letter after the entry name in `cmd_opp`). Reads the index record of a message by a seek (`IDX`, 64 bytes a record, 512 to a shard), streams the message file to the caller, keeps a pointer file per caller and base. Format and the scale design: `docs/message-bases-plan.md` |
| 39 | `MSGS3.OVL` | `OVL_MSGS3` | `E n` and `M n BASE` in a base (`ovl_msgs3.asm`); after a successful `E n` it chains to VISED op 4 for callers whose default editor is the visual one |
| 40 | `MSGS4.OVL` | `OVL_MSGS4` | the sysop's work on a base: `K n` (op 30; kills for good, no undelete since 2026-12-13; op 31 is unused) and `RB` (`ovl_msgs4.asm`) |
| 41 | `MSGS5.OVL` | `OVL_MSGS5` | the reading prompt with the Respond or Pass key (`ovl_msgs5.asm`) |
| 42 | `HELP.OVL` | `OVL_HELP` | the help prompt (`ovl_help.asm`, 873 bytes; ops 2 terminal detection and 3 the user table are here too): a topic by name or number, `?` the table, `<` `>` the neighbours, Enter back; the typed line of state `B_HLP`, see `decisions.md` (2026-12-11). |
| 43 | `ZSEND.OVL` | `OVL_ZSEND` | ZMODEM send |
| 44 | `ZRECV.OVL` | `OVL_ZRECV` | ZMODEM receive |
| 45 | `ADOPT.OVL` | `OVL_ADOPT` | `A` in a file base: a file of its folder becomes an entry |
| 46 | `GRID.OVL` | `OVL_GRID` | the command grid of the main menu |
| 47 | `AREAED3.OVL` | `OVL_AREAED3` | the questions after the name of an add or `AT`: title, levels, Are you sure? |
| 48 | `AREADEL.OVL` | `OVL_AREADEL` | removing entries: `K`, `KL`, the files, the folder tree |
| 49 | `BOARDRT.OVL` | `OVL_BOARDRT` | the boards at start, board select, the relay hello, the boot console line |
| 50 | `SYSUI.OVL` | `OVL_SYSUI` | the paging sound, the F1 peek, the area prompt |
| 51 | `XFER.OVL` | `OVL_XFER` | `DL` and `U` in a file base |
| 52 | `STATUS.OVL` | `OVL_STATUS` | the console status screen, the file screens, the F2 View |
| 53 | `NETS.OVL` | `OVL_NETS` | F3: the networks of a board (`FTN1.CFG`..`FTN8.CFG`) |
| 54 | `FTNIN.OVL` | `OVL_FTNIN` | the FidoNet importer: `FTNIN` and the nightly run |
| 55 | `FTNW.OVL` | `OVL_FTNW` | writes one imported message (called by the core between two FTNIN ops) |
| 56 | `NMAIL.OVL` | `OVL_NMAIL` | `NM`: netmail out |
| 57 | `BBSL.OVL` | `OVL_BBSL` | the BBS list (`L`, `BBSLIST`) |
| 58 | `BBSM.OVL` | `OVL_BBSM` | the BBS list editor |
| 59 | `VOTE.OVL` | `OVL_VOTE` | the voting booth (`V`, `VOTE`), `docs/voting-plan.md` |
| 60 | `VOTEV.OVL` | `OVL_VOTEV` | the voting booth: the votes |
| 61 | `NEWS.OVL` | `OVL_NEWS` | `N`: the news, and the unread count after the logon |
| 62 | `LOGON.OVL` | `OVL_LOGON` | the user name and the password of a logon (ops 1 and 2) |
| 63 | `CCR.OVL` | `OVL_CCR` | the conference: `/?` `/WH` `/MU` `/HI` `/OLM` `/CC`, and the private chat `CC name` |
| 16 | `CCP.OVL` | `OVL_CCP` | conference: private rooms (`/R n`, entering and leaving, the entry message), REU bank 66 |
| 17 | `CCQ.OVL` | `OVL_CCQ` | conference: `/IN` `/UN` `/PA` `/CO` `/PE`, REU bank 66 |
| 18 | `CCX.OVL` | `OVL_CCX` | conference: the `/XR` room menu, `/IN` `/UN` of an offline account, the room list, REU bank 66 |
| 24 | `LASTC.OVL` | `OVL_LASTC` | `LC`: the last callers (`docs/lastcallers-plan.md`), REU bank 66 |

Sizes of the others on 2026-12-13: ZSEND 2,224, ZRECV 2,813, ADOPT 2,797, GRID 1,763, AREAED3 452, AREADEL 2,057, BOARDRT 978, SYSUI 1,916, XFER 2,596, STATUS 2,599, NETS 2,070, FTNIN 2,500, FTNW 2,586, NMAIL 2,348, AREAED 3,261, AREAED2 2,883, MSGS2 3,469, MSGS3 3,184, TALK 2,160, ED2 3,547, ED3 2,578, EP 2,677, CC 2,189, USERS 3,112, VISEDP 3,253. VOTE 3,299, VOTEV 2,493, BBSM 3,128. NEWS 1,396, LOGON 248 (slot 62), LASTC 1,893 (slot 24, Last Callers). **Slot 63 is free.**

No board slot is free (0-15 are used). **Slots 16-31 (REU bank 66): 16 CCP, 17 CCQ, 18 CCX, 24 LASTC are used; 19-23 and 25-31 are free** (since 2026-12-15): the PFile images moved to their own banks (`pfile.asm`), so an overlay may use them (the three per-slot tables `ovl_inreu`, `ovl_llo`, `ovl_lhi` and `ovl_bk` already cover them).

### Slots 32 and up: the overlay banks from 64 (2026-12-09)
The board always runs on a 16 MB REU (`REU_REQ_K`, the boot refuses a smaller one), so the overlays above slot 31 need no fallback. Sixteen slots share a bank, 4 KB each, at the offset `(slot & 15) x $1000`.
`ovl_reuset` takes the bank from the table `ovl_bk` (indexed by `slot >> 4`): slots 0-15 bank 15, 16-31 bank 66 (`PF_BANK`, shared, not shifted per board), **32-47 bank 64** (`OVL_BANK3`), **48-63 bank 65**. A bank from 64 up is never shifted: four boards use the banks below 64, so one copy serves every board.
**File names (2026-12-15): `NN-NAME.OVL`**, NN the slot in two decimal digits (`03-INIT.OVL`, `62-LOGON.OVL`). The core holds no table of names: `ovl_pat` builds the pattern `NN*.OVL` from the slot and the UCI DOS target opens the first file that matches (wildcards were tested on the real board on 2026-12-15: `LAST*`, `*.INF`, `LASTCALL.P?` open the file, a pattern with no match fails). Only the number counts, the rest is for people. That freed about 320 core bytes (headroom 605). Two files with the same number would clash, so a deploy deletes the old copies (`scripts/ovlnames.py` gives the name of an overlay from its `OVL_` constant, `build/deploy.py`, `scripts/release.py` and `tests/sim.py` use it; the sim's DOS target matches wildcards too). A new overlay costs 1 byte of core (`pl_tab`). The console and the log name the pattern (`03*.OVL not found`). `OVL_SLOTS` is 64 (2026-12-13): the per-slot tables `ovl_inreu`, `ovl_llo` and `ovl_lhi` are 64 bytes each at `$BE00-$BEBF` (bss.inc, cleared at start); `ovl_bk` has the four banks 15, 14, 64, 65.
VISED (slot 33) and VISEDP (slot 32) are read at start-up like every other overlay; there is no 2 MB test any more. (They were slots 31 and 30 in bank 31 until 2026-12-09.)

### The visual editor (VISED.OVL, VISEDP.OVL)
- **PETSCII:** the caller's terminal picks the editor: VISED op 1 (and `.V`, op 3) chains to **VISEDP.OVL** (slot 32) for TERM_PET, with the same text store and keys-in-mode-3 design. Width is `ncols - 1`, the cursor is moved with HOME/down/right codes, row 24 is never written, there is no status (Ln/C). Keys are PETSCII: F4 `$8A` or Ctrl-X `$18` the bar, F3 `$86` or Ctrl-P `$10` preview, F6 `$8B` or Ctrl-R `$12` repaint (a C64 keyboard has no Ctrl-letter; the console takes F1, F2, F5 and F7), DEL `$14` backspace, INST `$94` delete, cursor keys, HOME `$13` start of the message, CLR/HOME `$93` erase all (asks), F5/F7 page up/down, Ctrl-Y `$19`; Commodore graphics (`$A0-$C0`, `$DB-$DF`) are stored as typed. Ctrl-R repaints in the ANSI editor too.
- **Start:** ED.OVL op 1 (`ed_begin`) chains to VISED op 1 when `ovl_inreu+OVL_VISED` is set (not for the operand XEP, which is EP). VISED op 1 hands back to ED.OVL **op 7** (the line editor's begin, `ed_line`) when the terminal is not ANSI, the caller has no account (the console) or his EP choice (user record byte 61, `UR_ED`) is the line editor. Otherwise it keeps the editor's state page (the mail fields from `$90` stay) and asks for every key in mode 3 (`e_ovl` = `OVL_VISED`, `e_step` = 2), so a key comes back as **op 2**.
- **Switching:** Ctrl-X then L: VISED clears the screen, shows `Line editor: n lines.  .S to Save, .H for Help.`, sets mode 0 and returns the text to the line editor as it is. `.V` in the line editor (`ed_v`, ED.OVL) chains to VISED **op 3**, which starts the visual editor with the text that is there (ANSI only).
- **Save and abort:** Ctrl-X S strips empty lines at the end, stores the text and chains to ED.OVL **op 5** (`ed_sv` calls `ed_s`: the same as `.S`, so mail is delivered by MAIL.OVL step 9 and the test file is written). Abort (A, then Y) clears the screen and calls `to_prompt`. N (then Y) erases the text.
- **The text** is the editor's own store (REU bank 12: state page at node x `$2000`, text from `+$100`, a CR after every line, at most 7,680 bytes and 250 lines), so mail, `.Q`, `.L` and the other dot commands see the same text. Every key loads the text into `TR_BASE`, changes it, stores it and draws what changed. A line is a **paragraph**: up to 240 characters, wrapped only on the screen (at the last space within 79 characters, or inside a word that is longer); no CR is put into the text, so the board can wrap it when it shows it. `^Y` (`$19`) and `^Q` (`$11`) are kept in the text and drawn as `\` and `{` (the MCI command characters of the text form).
- **Screen** (ANSI, 80 x 24): row 1 `Ultimate64BBS Visual Editor` (white on blue) with `CTRL eXit Preview` at the right; row 2 blue with `To: name  Subj: subject` for mail (the subject is cut at 24 characters) and a black block `Line: n of m  Col: c` at column 55; rows 3-24 the text (22 rows). Ctrl-X replaces row 1 by the bar `A: Abort  S: Save  N: New (erase message)  L: Line editor`. Cursor keys, Home, End, Delete, PageUp/PageDown arrive as ESC sequences (ESC [ or ESC O): a small state machine in `v_esckey`. Up and Down move by screen row.
- **Preview** (Ctrl-P): the screen is cleared and the text goes through MCI as `msg_say` does (`ms_lo/hi/len` point at `TR_BASE`, `fromb` = 1, `begin_screen`, `run_sync`): CR becomes a line feed, `^Y` and `^Q` become `\` and `{` in the copy. Any key brings the editor back (the text is loaded again).
- **State** (in the state page, which the line editor does not use in mode 3): `$D0` line, `$D1` place in the line, `$D2` first line shown, `$D3` ESC state, `$D4` ESC number, `$D5` bar (0 none, 1 bar, 2 abort question, 3 preview, 4 erase question). The wrapped line (`v_bk`, `v_nr`, `v_ll`) is computed again for every key from the text, which keeps the state small.
- **Why it does not include `edlib.asm`:** with the library the overlay was too big; VISED has its own copies of `ed_state_in/out`, `ed_load/store`, `ed_raw` and `ed_flush` (about 100 bytes).
- **Line editor changes made with it** (2026-12-08): every dot command waits for Enter (ED.OVL `ed_cmdkey` no longer runs a no-argument command at once; ED2.OVL `e2_cmd` the same); `.M` is "MCI Read": ED2.OVL chains to **ED3.OVL op 8**, which packs the lines of the range (`e_set`) to the start of `TR_BASE`, turns CR into a line feed and `^Y` `^Q` into `\` `{`, appends the MCI command `\q1` (back to the typing state) and runs MCI over it; ED.OVL turns `^Y` and `^Q` typed on a non-PETSCII terminal into `\` and `{` (`$11` is cursor down on PETSCII).
- **Size notes:** ED.OVL is 3,576 of 3,584 bytes after this, ED2.OVL 3,543, ED3.OVL 2,587; core headroom fell from 256 to 205 bytes (`ovl_nc`, the slot 31 branch in `ovl_reuset`, the preload test).

Adding one: write `src/ovl_<name>.asm` (start it like `ovl_setup.asm`), add its `OVL_` number in `ovl.asm` and its entry in `pl_tab` (the file name `NN-NAME.OVL` comes from `scripts/ovlnames.py`) and a
`OVL_<NAME>` slot number in `src/ovl.asm`, and a line in `build.sh` and `scripts/release.py`.

## Overlays and boards (2026-12-07)

- **Overlays are shared by all boards.** The overlays of `pl_tab` (51 slots, plus INIT) are read once into the REU banks 15, 64, 65 and 66 (not shifted per board; SHA.OVL is resident at `$F000`, not a slot), so every board runs the same code. The boot console prints the count as `Overlays n` (the exact number it shows is unverified; 41 files are shipped, SHA included).
- **Per-board overrides are designed, not built** (owner agreed, 2026-12-07): a board may put its own copy of a content overlay in `<board>/OVERLAYS/NAME.OVL`; it would be read at boot and on F5 only; a refused file (old build number, too large) falls back to the shared overlay and says so on the boot screen. Overridable: REG, TALK, ED + ED2 + ED3 (one unit), MAIL, CC, MENU. Never overridable: INIT, MAINT, SETUP, BOARDS, BEDIT (infrastructure) and SHA (resident). The boot console's `Changed Overlays` count is a fixed 0 until this exists.
- Today a file in a board's `OVERLAYS` folder is looked up by the loader (`n_places` 5, then `SYSTEM/OVERLAYS`) with the folder of the board in the core at preload time, and the result is shared by every board; do not rely on it.
- An overlay must not touch the cached state of another board: the core's per-board state is switched by `ctx_go` (see `memory-map.md`), and an overlay that adds state to the core has to add it to `ctx_tab` or it leaks between boards.
