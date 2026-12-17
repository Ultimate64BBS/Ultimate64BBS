# Decisions and lessons learned

A log of what was decided, and why, and what went wrong on the way, so the next session does not repeat it.
Newest first inside each section. Dates are the day the decision was made.

## Decisions

### Several boards on one C64U (2026-12-06/07)
- **One host, several boards, shared nodes.** One machine file (`/FLASH/CONFIG/U64BBS.CFG`: `SYSDIR`, `PROFILE`, `HOST`, `PORT`, `RELAY`, `HOSTNAME`, one `BOARD=folder,flags` per board, flags Y/N active and D default). Each board folder has its own `BBS.CFG` (NAME, VIA, TPORT, SPORT, COLOR), `DATA` (users, logs, PFile stores) and `MODULES`. A board is chosen by the caller at the relay (a lower case menu; none with one board). The relay hello (mux v2) lists every active board and each CALL carries the board number in payload byte 1 (`node_board`, mux.asm).
- **REU: a bank offset per board** (16 x its list position), so 2 MB serves two boards and 4 MB four; banks 1, 2, 9, 11-14 shift, banks 0, 3-8, 10 and 15 do not (see `memory-map.md`). The core's per-board caches are switched by `ctx_go`/`ctx_leave` with the table `ctx_tab` (14 ranges, bank 9). The main loop switches to a node's board with `node_ctx`; the console's board is `con_bd`.
- **Isolation is paramount** (owner): callers of one board never see or reach another board's callers. WHO (`hid_chk` in ovl_menu), online messages (`olm_same` in ovl_talk) and the conference (`cc_same` in ovl_cc) are filtered by board; a caller of another board shows as "Waiting" in WHO. Accounts, mail and logs are separate files. The mail-waiting notice leaked (a user of the same number on the other board was told) and was fixed 2026-12-07 (`m_flag` compares boards); the owner verified it. Not yet checked for leaks: paging the sysop (F6), F2 View.
- **A link between boards** (a `LINK=` line in the machine file, per feature WHO/messages/chat, symmetrical, off by default) is only a "maybe some day" idea: not built, not planned.
- **Console (supersedes the F4 plan):** F1 cycles Host view -> Board 1 -> Board 2 -> blank screen -> Host view; the start is the Host view; F4 is unused again ("Resv"). The Host view has a neutral title, all four nodes, each caller's row in his board's colour (`bd_cc`), and F7 and F8 disabled and greyed out. A board view shows that board's name and colour and only its own callers. F2, F3, F5, F6, F7 and F8 act on the board in view. Not logged on = "Guest".
- **Boot console:** banner, `Host Settings`, `System Folder` with the system's counts (`Overlays 15 Modules 6 Menus 2`), then for each board `Board N Folder` with `Changed Overlays/Modules/Menus` and `Added Modules`. Changed means what the board overrides of the system's; Added means PFiles of its own that the system does not ship. The overlay override count is a fixed 0 until per-board overlays exist. A `Loading` line gets one dot per step. `Enter skips, Space pauses` and `Starting in 05`: the wait is the build constant `BOOTSECS` (default 0: no wait; build with 5 for the countdown). A "module" is what the sysop thinks of as a feature (a folder under `MODULES`, with screens and menu text and perhaps a PFile); "PFile" stays the developer's word for the program inside.
- **Per-board overlay overrides: design only** (agreed, not built): a board may put its own copy of a content overlay in `<board>/OVERLAYS/NAME.OVL`, read at boot and on F5 only; a refused file (old build number, too large) falls back to the shared overlay and says so on the boot screen. Overridable: REG, TALK, ED+ED2+ED3+ED4 (one unit), MAIL, CC, MENU. Never: INIT, MAINT, SETUP, BOARDS, BEDIT, and SHA (resident at `$F000`, not a slot). Today one set of overlays is read once into REU bank 15 (not shifted) and shared by all boards.
- **Tests:** `tests/twoboard.py` (two boards, hello with both boards, node 1 on board 1, node 2 on board 0) joined the suite (`sh scripts/rolling_tests.sh <dir>`; CI runs sha, lz4sim, cmdsim, mcisim, muxsim, sim, cfgsim, boardsim, profsim and twoboard). The simulators build with `BOOTSECS=0`.
- **Ops now:** INIT.OVL 1 lists only, 2 users file, 3 screens + menus (counts, silent), 4 PFiles only (F5 live), 6 a board's PFiles then the paging sound, 9 the system line, 10 a board's lines. MAINT.OVL 1 nightly tick, 2 MAINT command, 3 paging sound, 4 boards list, 5 a board's settings into the core (`bd_sel`), 6 the relay hello for every board, 7 F1 peek during a local call, 8 the boot console's board line. SETUP.OVL 1 frame, 2 built-in status, 3 show file, 9 clock and uptime tick. INIT.OVL is 3,577 of 3,584 bytes, core headroom 43 bytes (`python3 scripts/memmap.py`).

### Nightly maintenance (2026-12-02)
- The board cleans up by itself once a day, like C-Net's auto-maintenance. **Version 1 deletes only old log files**
  (`BOARD/LOG/YYYYMMDD.TXT`). Sysop's rule: "logs can be pruned but nothing else": no mail, user or message is
  ever deleted by maintenance. BBSs do not see the activity they once did.
- 04:00 by default, 30 days by default (`BOARD/MAINT.CFG`: `HOUR=`, `LOGDAYS=`, at least 7 days).
- **Nobody is kicked off and sign-ins stay open.** Deleting a few files takes a moment; the first design (send
  callers away, block sign-ins) was dropped once the job was only log pruning.
- Ten files per minute (`MT_MAX`), `mt_more` carries a backlog over to the next minute. Only the first page of the
  folder listing is read per slice (names sort oldest first).
- Sysop command `NIGHT` (like C-Net; `MAINT` was the first name, dropped 2026-12-07; level 3) runs it now. Details: `docs/maintenance.md`.
- The core only checks the clock once a minute and calls `MAINT.OVL` (slot 12). Everything else is in the overlay.
- Verified on the real C64U (2026-12-07, the `NIGHT` command): the UCI DOS command numbers used (`$09` delete file,
  `$13`/`$14` open and read a folder listing) list the log folder and delete an old `YYYYMMDD.TXT`. The name may end in .TXT or .txt (the match ignores case). Before 2026-12-07 it had to end in
  capital `.TXT`. Still unverified: the 04:00 trigger from the clock; look for `MAINT OLD LOGS DELETED` in that day's log.

### New mail while idle (2026-12-02)
- A caller sitting at the main prompt is told about new mail at the **next idle moment** (nothing being typed),
  not only after the next command. The flag is `n_newm`, set by `m_flag` in `ovl_mail.asm`; the core's `_kk` (the
  B_KEY branch of the main loop) shows it through `MAIL.OVL` op 12 and the prompt comes back.
- `m_flag` now covers node 0 (the sysop console). Before, it started at node 1, so mail to the sysop who was on the
  console (for example feedback he left himself) never produced a notice.

### Logon: echo Enter first (2026-12-02)
- Pressing Enter after the password echoes CR/LF at once, before the password is checked (SHA-256 and the account
  file take about a second). Without it the cursor sat on the password line and the board felt hung. Pasting
  user name and password is also processed in one go (the `_e` loop in the typed-character echo), not one key per node
  per pass.

### Console code lives at `$A000` in the program file (2026-12-02)
- The console, keyboard, clock and IRQ code (`src/kfcode.asm`, 1,250 bytes) used to be stored in the core and copied
  to `$A000` by `kf_boot`. It is now assembled at `$A000` and loaded there with the program (the RAM under the BASIC
  ROM is loaded, the ROMs are switched off later). The gap between the core and `$A000` is zeros in the file.
- Result: the core ends at about `$71A3` instead of `$75FC`, **about 1,150 bytes free** below `TR_BASE` (`$7600`),
  the program file is 40 KB instead of 34 KB. The filler costs only load time, no RAM.
- `kf_store` is kept as an alias of `KF_ADDR` so the simulators still work.

### Zero-filled buffers moved out of the program image: src/bss.inc (2026-12-02)
- Buffers that were zero-filled in the core now have fixed addresses in pockets of RAM that are free: `$FE60-$FFBF`,
  `$F91A-$F9FF` (behind SHA.OVL), `$C433-$C4FF` and `$B372-$B3DF`. `bss_clear` zeroes them at start (the first thing
  `start` does). 15 of the 46 candidates fit (922 bytes); the rest stay in the image. Headroom: 19 bytes before, **736 after**.
- The build fails if the mux variables, the per node text buffers or the screen cache names grow into a pocket (`.cerror` in board.asm after the include).
- LESSONS (2026-12-02/03):
  1. The assembler listing shows only 8 bytes for a `.fill N, 0` row, so sizes read from it are wrong. Sizes must be
     evaluated from the `.fill` expression (scratchpad bss_move2.py did this). The first version undersized about 15
     buffers (ov_ev 28 -> 8) and the bad-overlay scenario of boardsim caught it.
  2. **Node 4's output buffer is page `$9E`** (`OBUF_HI + n`, nodes 0-4 use `$9A00-$9EFF`). The parser variables
     (`CMD_VARS`) were at `$9E00`, so the first caller on port 4 overwrote `cmd_glob` with `ESC [` and every global
     command vanished. It had never shown because port 4 had not been used. `CMD_VARS` is now `$9F00`; `$9F00-$9FFF` is
     the parser's, and no bss pocket lies in `$9E00-$9EFF`.
  3. A pocket must not end at `$B400`: `sc_dosname` placed at `$B3ED` made the api_show path fail (showown scenario).
     The cause was not found (probably a zero terminator expected after the buffer); the pocket now ends at `$B3E0`.
- The earlier "slack" figures of memory-map.md (969 bytes after the uci labels, 722 after the mux labels) were wrong:
  the last label of those blocks is a buffer (`uci_resp`) or a second block follows. The real free pockets are the ones above.
- Not done, on purpose: a table of the cold strings in the REU (about 190 small strings, about 1 KB, but every print
  site changes) and moving SHA.OVL out of its resident place (needs overlays that can call an overlay and come back).
  Do them when the headroom is below about 500 bytes again.

### PFile idle exit (2026-12-03)
- A caller in a PFile (`B_PF`/`B_PFK`) with no key for `PF_IDLE` (300 s) is sent back to the main menu ("No activity for
  5 minutes: leaving the door.", log `PFILE IDLE LEAVE`, `pf_idle_out` in pfile.asm, check in `idle_check`). That frees
  the exclusive door lock of WOF. The board-wide idle log off (`idle_out_s`) is still off.

### Conference, CC (2026-12-01)
- `CC.OVL` (slot 11): line by line chat between callers; `/Q` leaves, `/W` shows who; lines of other callers are
  stored in an inbox in the REU (bank 12, `$C000 + node * $100`, 240 bytes at most) and shown at the next idle moment.
  State `B_CC`. Names `CC`/`CONF` in `GLOBAL.MEN`.
- `XED` was removed from the global menu; the editor is reached through mail and messages.

### Memory: the core is full, features go in overlays (standing rule)
- The core must end below `TR_BASE` (`$7600`). Every feature is an overlay (window `$E000-$EFFF`, code below `$EE00`,
  3,584 bytes; the **file size** is the measure) and the core keeps only a tiny hook. The sysop said it plainly:
  "save the memory".
- Overlay variables do not survive a chain; the next overlay is started with `ov_ns`/`ov_no`. Overlays are read from
  disk **once at start-up** into the REU; a caller's command never reads a file. The nightly hook calls `ovl_call`
  directly (not `ov_run`) and waits until `ovl_nodisk` says the start-up reads are over.
- Deploy the program and **all** overlays from the same build; an overlay carries the build number.

### Ctrl-Y and MCI in the editor (2026-12-01, parked)
- The sysop wants Ctrl-Y MCI commands usable in the editor and in messages, **shown as a backslash `\` and
  interpreted when the text is read** (the MCI engine already treats `\` as Ctrl-Y in text form, flag 128).
  It is not just about colour: it is about MCI commands.
- SyncTERM in ANSI mode will not let the caller type Ctrl-Y at all, which is why the backslash is the way to enter it.
- It was tried and **ripped out** because the core had no room. With the core space freed (above) it can be built;
  the colour marker bytes `$80+n` in mail reading (`m_pc`) are unchanged and unrelated.

### Wheel of Fortune port (2026-12-02): see the Golden Temple repo
- Plan, converter and decisions are in `D:\GitHub\WheelOfFortune` (private; nothing is published before Dotoran,
  the author, has seen the port and approved its quality). Decisions: the shared persistent game as in the original;
  ANSI and ASCII first, 40 column PETSCII later (his version has none); puzzles are split into small text shards
  because a PFile cannot seek; `api_clock` was added to the PFile SDK for it (`docs/pfile-sdk.md`).

### The account editors, the user list and the empty area (2026-12-04)
- **Edit in place.** The security question (`SQ`, item 6 of EU) and the profile lines of `EU` and `EA` (items 2-5) are shown after
  the colon in the typing line: Backspace edits, Enter saves, an emptied question removes the question and its answer. There is no `-` to
  clear any more. Name, From and Email are required (an emptied one is kept); only the Banner and the question can be removed. In EU the
  Handle (item 1) is read only and grey; EA can still rename. (`eu_edit` in USERS.OVL; REG's `eu_save` takes the text from `omsg`; the old
  `ea_profile`, `eu_ask` and state `B_EUV` were removed from the core. A yes/no and default-text prompt overlay is only planned:
  [prompts-plan.md](prompts-plan.md).)
- **User list parts.** A row of `UL` is three parts of one string variable (`v130`-`v149` number, `v150`-`v169` handle, `v170`-`v189`
  level and calls) so the text can colour each; `v107`-`v126` now print only the number part (`mc_glob` in mci.asm). The core change
  took the headroom from 4 to 2 bytes, which broke the CI build (its version text is longer than a local one); removing the dead profile
  prompt code and the table-driven preload in `ovl.asm` gave **75 bytes** of headroom.
- **No entries.** An area whose list is empty shows the section `[ALN]` ("There are no entries.") instead of a bare header.
- `MS` takes a handle or a number (`ms 1`); the security question and its answer text can be set at registration or later.
- The release zip has no README and no `BOARD` folder (`release.py` asserts that); the tests load the stock `system/data/` and no C-Net
  screens; the PFile test fixture is `tests/showown.asm` (the RANDIMG add-on lives in the Golden Temple repo).

### Screen and prompt standards (2026-12-05)
- **Newlines.** `line_key` echoes Enter (CR LF) for every typed line except `B_LUSER`, `B_LPASS`, `B_PF`, `B_CC`, `B_PGR`; so every
  screen starts with `^Yn1` (a blank line after the echo) and a single-key state ends its own line. A prompt that follows an
  empty Enter must not add another `dc_nl`.
- **Yes/no prompts (2026-12-05):** `Question? (Y/n) ` or `(y/N) `, one key, no colon. The capital letter is the default and Enter takes it.
  Destructive or irreversible questions default to No (log off, delete, forgot password); questions that confirm what the caller
  just typed or ask for more help default to Yes (the `?` and help "Want to see more?", the registration review). `/q` is added only
  where quitting is a real third choice: `(Y/n/q)` on the review (Enter = Yes, Q leaves). The question is yellow/cyan text, the
  parenthesis and letters white; the key typed is echoed as `Yes` or `No`.
- **Other prompts.** "Enter a handle or number" style prompts put the `:` on its own line; the edit prompts (EA handle, level; EU
  lines) show the current value after the colon, in `lbuf`/`llen` and variable `v108`, so Backspace edits and Enter keeps it. The
  colon has the same colour as the prompt text, never its own. Backing out is worded one way: "(Enter to cancel)" for an
  action, "Enter skips" for an optional field.
- **Colours (GT and stock alike).** Red = error or refusal (one red: `c9` in GT), green = notice or good news (saved, deleted,
  registered, locked, idle), yellow/cyan = prompt text, white = what the caller types, grey = cannot be changed. The `<` `>` `#` `Q`
  footer of lists uses the key in the key colour and the label in the prompt colour on every list. Table headers are `^Yz2`.
- **Real name** is asked at registration (`B_RREAL`, at least one character, not masked: `line_key` masks states from `B_RA` up, so a state
  in that range needs an exception) and shown on the review screen.
- **Account 1 is the special sysop account:** its level cannot be changed (`ENSYS`, the Level row is grey in `EAOWN`); another sysop may
  demote themselves. A rename does not print "Handle changed".
- **Module size.** `MODULE.TXT` is read into the 9,216-byte buffer: a longer stock MAIN cut off its last sections ("SCREEN FILE MISSING"
  at login). **The real limit for MAIN and GLOBAL is about 8,950 bytes, not 9,216** (measured 2026-12-13: GLOBAL at 8,937 loads, at 8,962 no screen of it does, no error; `scripts/chkmsg.py` fails the build above 8,940). Check the byte count of each `MODULE.TXT` after an edit (stock MAIN is about 7,100 now; GT MAIN 7,892). A new screen needs `SCR_*`, `SCR_COUNT`, the
  `#scrname` entry, `mod_tab` and `scr_where` to grow together; if the module is nearly full, put it in another module (the EAOWN
  screens are in NEWUSER, `mod_tab` 4).

## Lessons learned

### Build and assembler (64tass)
- Branches may be long: the build uses `-B` (long branches are turned into a branch plus a jump).
- `.ifndef` does not exist the way you would expect: use `.if !SYMBOL`. `?=` is a syntax error.
- A new global label can break the scope of local (`_x`) labels after it: rename the locals.
- Character constant for a backslash: write `#92`, not `'\\'`.
- `cpx #3` then `bcs` / `bne` in a row: check which flag is meant (`cpx #0; bne` was needed, a `bne _k2` that
  always branched cost an hour).
- The bit-skip trick (`.byte $2C`) saves a few bytes in the core; each one counts when the core is at its limit.
- There is a build error for the core growing past `TR_BASE` (`program_end > TR_BASE`) and one for `kf_len`.
  Overlays have no check for the real limit: `scripts/ovl.py` only fails above 4,096 bytes, so look at the file size after every build (limit 3,584; on 2026-12-04 REG is 3,557, ED2 3,546, INIT 3,529, MAIL 3,523).

### Testing
- Full suite: `python3 tests/boardsim.py` (about 6 minutes) plus `cfgsim mcisim cmdsim pfadmsim usersim muxsim
  maintsim`. `muxsim` prints a PASS line that contains the word FAIL ("MUX OPEN FAILED"); that is correct.
- Never start `build.sh` while a suite runs: it overwrites build files (the suite builds `sim2` files, but wait anyway).
- The simulator's DOS layer knows delete, folder listing and file info; a file that exists in the virtual disk
  before the run does **not** get appended to by the log (use a new day's file when a test checks log text).
- The clock in tests: `Uci.time_text`; `muxsim.Uci` can be replaced by a subclass to run a whole login at 09:00.
- "No one is really using this board yet": shortcuts and risk are fine while building, but **run the whole suite
  before every deploy**.

### Deploying to the real C64U
1. `PROG=board bash build.sh`, copy `build/U64BBS.prg` to `dist/U64BBS.prg` (`dist/` is a local, git-ignored folder you make yourself) and each `build/U64BBS.<n>.ovl` to
   `dist/SYSTEM/OVERLAYS/<N>.OVL`.
2. Commit the files to the PC (`device_commit_files`, force). **The PC copy is often stale for 3 to 5 minutes**:
   compare `md5sum dist/U64BBS.prg dist/SYSTEM/OVERLAYS/*.OVL | sort -k2 | md5sum` on both sides; if it still
   differs, send once more and wait. Never upload a half-synced set.
3. `c64_deploy` the overlays folder to `/flash/U64BBS/SYSTEM/OVERLAYS`, the PRG to `/flash`; module text
   (`MODULE.TXT`, `MAIN.MEN`) goes to `/flash/U64BBS/SYSTEM/MAIN`, the global commands and messages (`GLOBAL.MEN`,
   `MODULE.TXT`) to `.../DATA/GLOBAL` (module 5 since 2026-12-07), `HELP.TXT` to `.../DATA/EDITOR`.
4. `c64_system reset`, wait 9 s, `c64_program run_prg /flash/U64BBS.prg`, wait about 40 s, then `read_screen`.
- Keep file names stable when rebuilding (a build number is printed inside the program instead).
- The sysop tests with SyncTERM (ANSI/CGFX). A node whose password has not been accepted shows as "Logging on" on
  the status screen; `n_in` marks a password accepted (the F8 auto logon must set it).

### Terminals and callers
- Pasting a user name and password types fast: the logon must take every waiting key per pass (the `_e` paste loop).
- Ctrl-Y cannot be typed in SyncTERM's ANSI mode; use the backslash (see above).
- Help for global commands (`?`) is built from `[ZH<name>]` sections in `system/data/global/MODULE.TXT`; keep the
  columns aligned (name padded to 3, label padded to 10) or the screen looks ragged on the caller's terminal.

### Boot ROM (src/boot.asm, 2026-12-05)
- Write `$01` (data) **before** `$00` (direction): the other way round the ROM banks switch off under the running code and the CPU dies
  on the real C64U (the simulator does not show it).
- A new Kernal file needs a cold start (`machine:reboot`), not just a reset. `$0110` (stack page) holds stage numbers for debugging.
- `tests/bootsim.py` runs the ROM against the mock UCI DOS target; it passed while the real board did not boot, so it cannot replace a test
  on the board.

### Testing without stopping work
- `sh scripts/rolling_tests.sh <dir>` copies the tree to a snapshot and runs every suite there, so building and deploying in the repo
  during a run is fine (results in `<dir>/results/summary.log`). Running tests in the repo itself broke cfgsim, usersim and maintsim
  when sources changed mid-run.

### Process
- Do not start porting or building a big feature before the plan is agreed (Wheel of Fortune: plan first).
- Commit to git only when asked.
- Check the memory map and the core's free bytes before adding a core hook; a feature that does not fit the core
  is rebuilt as an overlay, not squeezed in.

### PFile parts, F5 and blank passwords (2026-12-02)
- `api_part` (service 14) is built: NAME1.PF..NAME7.PF beside NAME.PF are read by INIT into REU slots from the top; the
  caller's image is saved on the stack side and fetched back from the REU after the part returns. Tested in the
  simulator (`parts_scenario`) and on the real board (nested call, results 77 and 42, a missing part gives C=1).
  Bug fixed on the way: `pf_cur` already holds the +16 slot, so the restore must not add 16 again.
- F5 with nobody online reloads everything (as before). With callers online it no longer waits: INIT op 4 reads only the
  PFiles again and **never** the `.BIN` stores (that would overwrite the live REU stores). A caller inside a PFile gets
  the new image on the next key. The status screen shows what was and was not reloaded, and "A PFile did not load:
  restart!" when a PFile named in a list failed (`pf_bad`, counted by INIT). F5 can be pressed from the PC by writing
  `$87` to the keyboard buffer (`$0277`, count at `$C6`) through the REST API.
- EA's Password item: a single `-` sets a blank password (logon takes Enter alone). Enter keeps, 1 to 3 characters are
  still "too short", New and PW still need 4. Meant for test accounts.
- Deploy without MCP: FTP to the C64U (anonymous) works for the PRG, the overlays and PFile files.


### Several boards (2026-12-07)
- **Do not print from boot-only memory.** Text printed during start from boot-only memory (the `boot_log` strings) is overwritten later: do not print from them in `boot_boards`. Print from strings in the core or the overlay.
- **CHROUT keeps A and X.** INIT's report code relies on it; do not change CHROUT without checking that.
- **Per-board state in the core must be in `ctx_tab`, or it leaks between boards.** The area table (`ar_cnt`, `ar_tab`) was missing from it: the default board's PFiles list was empty until it was added. Add every new per-board variable (and test with `tests/twoboard.py`).
- **A new boot wait must not run in the simulators.** The countdown uses the jiffy clock, which the simulator ticks slowly: keep it behind `BOOTSECS` and build the simulators with 0.
- **INIT.OVL size: every byte counts.** It is 3,577 of 3,584; data (the short bell, `s_bell`) was moved into the core. The core has only 43 bytes of headroom, so move code to an overlay before adding to either.
- **The status screen must put everything it shows into `status_sig`** or it shows stale text: the module a node is in (`node_where`) was missing, so a module change did not redraw.

### Boards model (2026-12-06)
- Init-section code (cfg_load, cf_roots, log_init, boot_log, cf_parse: `$78AD-$7BFF`) lives in the transient screen-buffer area: **never call it after boot** (calling cfg_load from F3 crashed the board).
- The machine file must stay under 255 bytes and is written key by key (`cfgsave.inc`: `kv_load` with retries, no overwrite when it could not be read); a first-run path without PROFILE must not loop in that guard.
- Deploy the PRG and **all** overlays from one build: an overlay of another build says "not for this build".
- Write end-of-text `$9B` after coloured messages or the colour bleeds into the next field; messages that are not errors are not red.
- Only keys typed after the screen was checked: stray keys went into HOSTNAME and toggled IP-Relay Enabled.
- The F1 screen flashed because the seconds were part of `status_sig`; now only `status_tick` rewrites the clock and uptime cells.
- (Superseded 2026-12-07: all active boards run side by side now, see "Several boards on one C64U".)

### Area lists on demand, G-Files, the editor (2026-12-09)

- **Layout:** every area is `DATA/<NAME>/` (`NAME.MEN`, `NAME.LST`, `FILES/` for the area's file entries); the PFile programs an area lists
  are folders inside it (`AREAS/GAMES/MINES/MINES.PF`; the main menu's PFiles are directly in `AREAS/<NAME>/`); PFile names are unique on the board.
  PFile data stays in `DATA/PFILES/<NAME>`. A PFile reads its own folder through `pf_own` (`area/NAME`, from `pf_ar`, the area index of each PFile).
- **Lists:** `file` entries are not compiled (cmd_compile drops them); INIT's `ai_stash` copies every area's `.LST` text (2,047 bytes at most) into REU
  bank 100 (`LST_BANK`, 8 pages of 256 bytes per area, `bk_off*4 + area*8`) and AREALST.OVL (slot 37) shows a list or picks the n-th entry from it; GFILE.OVL
  (slot 36) streams the file of a file entry. Names of file entries: 12 letters (the screen loader's names are 16 with the ending).
- **Lesson: a memory map that says "free" is a claim to check.** `$FBC0-$FBFF` was listed as free but holds `dos_prof` (the profile folder): putting a
  buffer there broke every DOS path at once (no art, "No files in folder"). `src/bss.inc` is the list of what is in use; `scripts/memmap.py` now says so.
  The same for `$F91A-$F9FF` (log line, DOS and user buffers): never put debug bytes there, in the stack page or in the cassette buffer.
- **Lesson: `set_bundle` overwrites `sc_name` and `sc_nlen`** (it sets `MODULE.TXT`, 10 letters). `pa_mrd` set the name first, then called it, and
  asked for a file name cut to 10 letters: the editor saw every list as empty and `A`/`AO` overwrote lists. Set the name after the call.
- **Lesson: a directory read can bring more than 255 bytes.** `api_files` parsed one page of a block and dropped the rest (the last files of a folder never
  showed). `pf_nxb`/`pf_used` (in kfcode.asm, which has room at `$A000`) walk the whole block with a page counter. Names are kept to 16 characters.
- **Lesson: a zero-page pointer is not yours.** `$F9/$FB/$FD` belong to the area editor between its calls (S, D, T); a core routine that used `$FB` as a
  pointer (`pf_adir`) made the board reboot while the editor asked a question. It now patches its own store address (`pf_ast`).
- **Lesson: a changed shared routine needs every caller checked.** INIT's own call of `pf_adir` still set the old pointer after the routine changed: the board
  crashed in the boot. Overlays and the PRG must be deployed from the same build (the build number is checked: "not for this build").
- **Console code at `$A000`** has room for 1,280 bytes (`kf_len`): small core helpers that are not time critical can live in kfcode.asm when the core is full.

## The visual ANSI editor (2026-12-08)
- Owner asked for a C-Net VISED style editor, chosen per caller in EP (user record byte 61), ANSI only; the line editor stays for PETSCII, ASCII and the console. Details: `docs/overlay.md`, "The visual editor".
- **Decision: a second overlay bank instead of merging overlays.** All 16 board slots were taken, so slot 31 (the top of the PFile range) lives in REU bank 31, which needs a 2 MB REU; PFile parts take slots from 30 down. More slots can be had the same way.
- **Decision: a line is a paragraph.** The editor wraps on the screen only and never puts a break into the text; the line editor's lines and the visual editor's paragraphs are the same store.
- **Decision: every dot command waits for Enter** (owner): the letter shows the command's name, Enter runs it. `.M` is "MCI Read" and ends with `\q1`.
- ED.OVL has 8 bytes left, ED2.OVL 41, VISED 385: the next editor feature goes into ED3 or VISED (VISED has no `edlib.asm`).
- Not done: the mail Date display and WHO still ignore the timezone; ED2's help text does not yet mention `.V` and the Ctrl-X keys (the visual editor has no help page); the preview does not run through the board's word wrap setting.

## Message bases: movement, posting (2026-12-10)
- C-Net's own help and menus decided the commands (`D:/SysText/help/base|scan|read|ranges`, `menu/base`): L lists the boards, S scans items, `<` `>` previous and next board, `/` the previous list (Q), a number goes to that board of the list. See `docs/message-bases-plan.md`.
- **Decision: GFILE.OVL became part of AREALST.OVL** (a file entry runs AREALST op 21; `gfile_part.asm`) to free slot 36 without costing core bytes: a new overlay needs 9 core bytes (8 in the name table, 1 in `pl_tab`), and the core had 8. MSGS2.OVL took the slot.
- **Lesson: `dos_send` clobbers `dos_dn`.** A write loop that subtracts `dos_dn` from the length after `dos_write` loops forever (the sim showed the same 512 bytes written again and again). Keep the chunk length in your own variable (mail does: `m_wc`).
- **Lesson: the editor falls back to MAIL.OVL for the deliver step** whenever `e_ovl` was cleared (the `.A` question and the help pages zero it). A post therefore sets `e_pur = 2` and MAIL.OVL's deliver forwards to MSGS2.OVL. MAIL.OVL is now 3,583 bytes.
- `cmd_isname` accepts `<` `=` `>` `?` (core headroom now 4 bytes). `:` and `/` are not name characters (`;` separates commands).
- Posting hooks into CC.OVL (`entry CP`), not MAIL.OVL: MAIL had 18 bytes of room, CC 1,400.

## Help: the chained prompt, the paging tune per board (2026-12-11)
- **`HELP` is a conversation.** After any help screen the caller is in state `B_HLP` and sees `Help: ` (drawn like the main prompt: `\n1\ct Help \cs: \ci`, text in MENU.OVL `hp_pr`). **HELP.OVL** (slot 42, `ovl_help.asm`, op 1; the core's `_eb6` in the typed-line dispatch, `B_HLP` in `lg_st` so the line goes into `omsg`) takes the line: a topic name, a number from the table, `?` (the table, topic `LIST`), `<` and `>` (the topic before and after the one shown, round the table), Enter or a lone `Q` (back to the main prompt). An unknown name says "No such topic." and asks again. MENU.OVL's `hp_try` still builds the screen (`SYSTEM/HELP/<TOPIC>.TXT`, the sysop's `PROF/HELP/<TOPIC>.TXT` first) and appends the prompt; it clears `llen` for the node (without that the first typed topic landed at offset 4 of `omsg`).
- **The numbers are the rows of `hl_tab` in `ovl_help.asm`, which is the order of the table in `system/help/LIST.TXT`.** A sysop who reorders or adds topics in their own `LIST.TXT` breaks the numbers (and the neighbours for `<` `>`: the current topic is found by name in `hl_tab`; one that is not in it makes `>` go to 1 and `<` to the last). `<` `>` find the current topic from a hash of its name that `hp_try` leaves in the node's own `n_ask` (h = h * 3 + letter over the name; HELP.OVL hashes the rows of `hl_tab` the same way): nothing is shared with another caller. (First version read `cmd_arg`, which every node shares: another caller's command could change the neighbour. Owner: callers must not have any impact on each other.)
- **Help text is not hard-wrapped.** Paragraphs are single lines and the MCI word wrap does the rest (40 columns: 39). A table that should be two columns at 80 and one at 40 is one paragraph of entries padded to 40 visible characters (`LIST.TXT`, `MAIN.TXT`): the wrap makes two to a line at 80 and one per line at 40. Every topic starts its body with `\ct` so the text uses the board's palette.
- **Tried and dropped:** a "Would you like to see the list of topics? (y/N)" question after plain `HELP` (the core's one-key `B_SURES` machinery, `n_ask` 6, echoed Yes/No; the owner changed their mind).
- **The paging tune is per board (the owner, 2026-12-11).** REU bank 10 is shifted by `bk_off` like banks 1, 2, 9, 11-14 (`reu_do`; board 1 uses bank 26, board 2 bank 42). Each board's start-up (INIT op 6, MENU op 28 `sd_load`) loads its own `SOUNDS/PAGE/PAGE.SEQ`, or the built-in bell (`s_bell`) when there is none. The core remembers the board of the caller who pages (`sd_bk`, set in TALK.OVL) and MAINT.OVL's `sd_entry` switches `bk_off` to it around its fetch. **Before this, bank 10 was shared: the second board without a tune stored the bell over the first board's tune, and the caller paging the sysop heard two beeps instead of the tune** (found on the real board by reading the bank through the REU registers: `curl .../machine:writemem` to `$DF02-$DF08` and command `$91`, then `readmem`).
- **Lesson:** a resource in a bank that is "shared" must be written by one board only, or be per board. The simulator runs one board and cannot show this.
- **Cross-node audit (2026-12-11, a read-only agent plus a check of the code).** The rule: a value that survives an input wait must be per node or re-derived; a global written and used in the same pass is safe. Everything traced was safe (screens stream to the end in one pass, command parsing, editor, mail, PFile and logon state are per node) except: (1) **the MCI string variables v100-v126 (`bi_gstr`, `$A500-$A85F`) are one block for all nodes.** A screen that waits for a key (`sw_suspend`) is read again when the key arrives, so a `v1xx` printed after the wait showed whatever another caller had left. Now `sw_suspend` stashes the block (864 bytes) into REU bank 120 at node * 1 KB (`sw_st`) and `swait_key` fetches it back before the screen goes on (`sw_fe`); a table loads the seven DMA registers, which is why `reu_len` now follows `reu_bank` directly in `reu.asm` (`bk_off` moved after them). Scenario `gvars_scenario` in boardsim (a screen with `\g0` then `{v126}`; the test overwrites the block while the node waits). (2) The main-menu table `cmd_menu` was global (set by each caller's last command) and the `?` list is rebuilt from it after a key wait: `cmd_mset` now sets it from the node's own area before every rebuild (the main `?` question turned out to use `B_SURES`, not the suspend, so this may not be reachable, but it was wrong). (3) **Not fixed:** the paging sound is one shared device (`sd_ptr`, `sd_bk`): a second pager restarts the first one's tune (audible only). Core headroom after these: 4 bytes.
- **A far call that returns was built and dropped (2026-12-10):** `ovl_far` (a REU stack, 65 core bytes) would let an overlay call a library overlay and get control back. Nothing used it, so it went; the shared header check `ovl_hdrok` stayed (core headroom +50). **Finding:** moving `mslib` into a library overlay needs its overlay-local variables (`cs`, `cm`, `pl`, `tgt`, ...) in shared memory first, because image variables are not written back; see `docs/overlay-redesign.md`.

## Area messages in module files (2026-12-12)

- Done: BOARDS (message bases), UDBOARDS (file bases: DL, U, ZSEND, ADOPT, the UD list texts), AREAED (area editor) have a `MODULE.TXT`
  each (`system/<module>/MODULE.TXT`, `scripts/chkmsg.py` checks every `#named` name in `build.sh`). GFILES and PFILES modules exist in the
  core (slots) and have no texts yet: nothing in G-Files or PFiles said anything of its own that needed moving.
- Left in code on purpose: ZRECV's four texts (the overlay's buffers start at `$EB00`: no room for `msg.inc`; chaining to XFER would
  put "Start your upload." after the ZRINIT header), ADOPT's list heading (the list of names is in the buffer a message uses),
  `s_avail`, `s_skip`, the Yes/No echoes, and BOARDS.OVL / BEDIT.OVL (the F3 host screens: the console, not a caller).
- **Lessons.** (1) A message said from an overlay fetches its module bundle into `TR_BASE`: in the list protocol (MSGS, MSGS3, MSGS4,
  AREALST) that is the buffer the core displays afterwards, so use `msg_ob`, never `msg_named`. (2) An overlay that ends in the core's
  prompt must not return into itself: the prompt's overlay (SYSUI op 12) replaces it in the window. ADOPT did (`jsr ad_main`) and the
  return ran SYSUI's code with op 0, which played the paging sound ("the gong"), then said "Not available right now."; it now
  pushes `ov_clc-1` (core `clc / rts`) and jumps. SYSUI ignores unknown ops. (3) A name returned as an error (`ae_chk`) must go
  through `put_ae` before it is shown. (4) Esc in the area editor's questions cancels (core `line_key` stores the Esc as the line,
  `ae_inp` says Cancelled.).
- **Disk clicks.** A host setting, `CLICK=` in the machine file (default on), F3 host screen row Disk clicks (key c): `dos_click` in
  `dos.asm` ticks the SID (voice 3, high noise, 6 ms decay, master volume 9) on every fourth DOS call. Core headroom 25 bytes.

## Open items
- Ctrl-key line editing in the editor (Ctrl-B/N/D/K/T/U/W/R/V/X from the CNet/5 editor help: needs a cursor inside
  the line; `HELP.TXT` page to match).
- `.B .T .*` editor commands. (`.V`, Ctrl-Y and Ctrl-Q are done: 2026-12-08.)
- `AL` duplicate-name check and speed; a pause before "Added.".
- README pages for TALK, ED, MAIL and CC.
- Hand-test `.C .$ .J .K .M .> .O .Q` and the conference on the real board.
- Relay link detection, the WHO redesign, the Etch-A-Sketch case issue.
- Wheel of Fortune: the faithful rebuild (see the Golden Temple repo, `src/WOF/PLAN.md`).
- Several boards, still to do: **the REU size check** is built in a simple form (MAINT op 4 drops boards beyond `reu_mb`: one board per MB); a DMA probe of the banks hung the real board and was dropped; **per-board overlay overrides** (design agreed, not built); **the nightly maintenance for every board** (acts on the board in the core only; F5 is done, see the entry of 2026-12-07); **isolation checks** for paging the sysop (F6), F2 View and the mail-waiting notice; **the boot console's `Changed Overlays` count** (always 0) and the MENU overrides count; **the board colour in the F1 frame per node** (the host view colours rows, the frame follows the console's board); the console following pages and logons (not built); the explicit link between boards (idea only); the paging tune (bank 10) is shared by all boards.
- Profiles: built (the boot selector was dropped); see `docs/profiles-plan.md`.
- Conference (steps a-k built, `docs/conference-plan.md`): JoinLink and `/Verify` are not built (last, by the owner's order); the private rooms were only tried with the simulator, not with a second real caller; gender, age, capture file and noise sets are not planned.
- Voting and News (built 2026-12-15, `docs/voting-plan.md`, `docs/news-plan.md`): the BOARDS `MODULE.TXT` slot is 8,192 bytes; PETSCII 40 column check on the real board is open.
- User list v2 (built 2026-12-14, `docs/userlist-plan.md`): PETSCII/ANSI check on the real board and the logon texts are open.
- Last callers (built 2026-12-15): the sysop rule, a registration and the 40 column form are untested.

- **Speed (2026-12-07):** the status screen showed `Lnnnn` (the passes of the main loop in the last second; idle it reads 25, the 40 ms empty socket read); it was taken out again the same day (owner: no display). Compare it with one board and with two, and with Minesweeper running. `node_ctx` returns at once with fewer than two active boards. The worst-case Minesweeper clear (one mine) costs the same instructions as before multi-board (1.79 million); the C64U was at CPU Speed 4 MHz (Turbo Control Manual) when the board felt slow: check the speed first (docs/measurements.md has figures at 1 and 64 MHz).
- **Do not write files into a board's folders on the SD card while the board runs (2026-12-07).** Copying a MODULE.TXT into PROD while callers were on made the other board (STOCK) print junk after its screens, ANSI and PETSCII; a reboot cleared it. Change files with the board stopped, or only use F5 afterwards; the F5 for every board is in progress.
- **F5 with several boards (owner, 2026-12-07):** the host view reloads every board, and only when nobody is online on any board; a board's view reloads that board (screens, menus, PFiles) when nobody is on it; otherwise `Callers online: no setup/reload`. The overlays (shared) are read again only when nobody is online anywhere. The report is `Data reloaded for all boards` / `for this board` (no PFile count). One board still uses the old F5 (the light PFile reload with callers online). F3 and F5 on the status screen show dark gray while callers are online, F5 stays normal with several boards. Core headroom after this: 3 bytes.
- **No default board (owner, 2026-12-07):** the Default row, the `*` in the board list and the `D` flag of `BOARD=` lines are gone (an old `,YD` is read as `Y`). The console's first board view and `PROFILE=` are the first active board of the list. Removing it freed 80 bytes in BEDIT.OVL and 68 in BOARDS.OVL. cfgsim keys changed (the editor has 7 rows: Folder, BBS name, Color, IP-Relay, Active, Remove, BACK).

### Lessons from the GLOBAL module (2026-12-07)
- A new module needs an entry in every per-module table: `scr_dirs`, `mod_first`, `bund_off` (REU offset of its bundle; a missing entry reads a random byte and the bundle lands on other modules' bundles: the build now checks it), `MOD_COUNT` in board.asm and ovl_init.asm, the test's `BUNDLES` list.
- The per-board core caches are `ctx_tab` (swapped by `ctx_go`). `bund_ok`/`bund_llo`/`bund_lhi` (the bundle lengths) are in it: before, the last board loaded decided the lengths for all, which only worked while every board's MODULE.TXT had the same size as the shipped one.
- Nothing that is not a per-board cache may sit inside a `ctx_tab` range: `bd_tab` ($BEF4-$BFFF) is above the compiled menus, whose range ends at $BDFF.
- The simulator does not catch these: it has one board layout and small files. Check the real board by reading `bund_llo` (build/U64BBS.lab) after a start.

## 2026-12-13: comments in the module files

Every `[NAME]` section of the shipped `system/<module>/MODULE.TXT` has a comment above it: lines that start with `;` say what the section
is and where it is used (`scripts/chkmsg.py` fails the build for a section without one, and measures the 8,940-byte limit without comments).
The board does **not** read comments: they are taken out when the files are shipped (`scripts/modstrip.py`: `release.py`, `mkd81.py`,
`mkdnp.py`, the tests' `systext()` and `modstrip.py put` for an FTP upload to the board). So a name can stay short (A-Z, 0-9, 10 characters at most;
families such as `ZM*`, `ZB*`, `AP*`, `RK*`, `BDPF0-5` are built in code) and the comment is the human name. A sysop's own `LOCAL`/board
`MODULE.TXT` must not have `;` lines (the board would print them as text). Upload a shipped module with
`MSYS_NO_PATHCONV=1 python3 scripts/modstrip.py put system/<module>/MODULE.TXT /SD/U64BBS/SYSTEM/<module>/MODULE.TXT` (Git Bash rewrites `/SD/...` into a Windows path otherwise).
Three sections nothing used (`RDIE`, `BDECUSE`, `ENNAMEOK`) were removed.

## 2026-12-13: the Help prompt, the reading keys and an overlay-return lesson

- **Help prompt.** The chained `Help:` prompt shows the topic like an area: `Help/WHO: `, `Help/EP: ` (`hp_prompt`, SYSUI.OVL op 14, built from the area sections `APO`, `APS`, `APC` so a board's brackets apply). A topic that does not exist leaves just `Help: `. MENU.OVL `hp_try` reaches it by a tail jump (`jmp ovl_call`): no frame of MENU.OVL is left on the stack.
- **Lesson (overlays).** `hp_prompt` saves and restores `which` (`mp_fb` sets it to the prompt screen); a routine that shares `which` with the caller must put it back or the next screen is lost.
- **Reading keys (MSGS5.OVL).** The keys of the prompt are echoed through the sections `RKA RKL RKP RKQ RKR` and the help line `RKH` (`?` maps to `H`: a section name takes A-Z, 0-9 only, `[RK?]` is not a section and was merged into the one above it); ENTER prints `RKN`. `o_ch` is `PF_SCRATCH` and overlaps the index record `REC`: never write it before the header has copied the record. MSGS5.OVL is at 3,572 of 3,584 bytes (shared `rd_clr`, `ld_mn`).
- **Palette.** Sixteen roles, see `docs/palette-standard.md`.

## 2026-12-13: the line editor and HIDE/MUF say sections

The line editor's prompts and messages (ED.OVL, ED2.OVL, ED3.OVL: Search for, Replace with, Not found, Insert before line, Right margin, Justify, No help file, No message to quote, Copied, Quoted ...) are sections `ED...` of the **MAIN** module (`MSG_DEF = SCR_PROMPT`); the 16 older `ED...` sections moved from GLOBAL to MAIN with them, because GLOBAL had 91 bytes left (it has about 600 now). ED2 and ED3 now include `msg.inc` (`ED_COLOR = 1`): ED2.OVL is 3,580 of 3,584 bytes, so five section names are short (`EDMANY EDMARG EDSRCH EDCPYQ EDCPYD`); the comment above each section says what it is.
HIDE and MUF say screens `HIDEON HIDEOFF MUFFLEON MUFFLEOFF` of the GLOBAL module (`SCR_HIDEON`..`SCR_MUFOFF` = 63-66; the area stand-ins `SCR_MBD`.. moved up to 67-71): the four texts left the core, which has **85 bytes of headroom** now (was 22).
Left in code on purpose: the command names the editor echoes after a dot (`Abort`, `Save`, `Find` ...: the editor needs their length to erase them with backspace), `Help` and `[No]? ` pieces tied to that echo, the `Not available right now.` fallback in `ovl.asm` (it runs when an overlay could not be loaded), `No such topic.` in MENU.OVL (32 bytes free there: no room for `msg.inc`), the field labels of EU in REG.OVL (they are copied into v108 for the `EUASK` prompt), the conference lines of CC.OVL (`*** name joined.`: broadcast text, not a screen of one node), console and log text, and the message-header words that are protocol (`Reply-To:`, `MSGID:`, `Netmail to`).

## 2026-12-13: eight networks in F3, D deletes one

NETS.OVL lists eight networks (`FTN1.CFG`..`FTN8.CFG`; Enter or 1-8 opens one) and a network's page has **D**: it deletes the file (DOS command `$09`, as `del_pkt` does) and empties the slot, with no question. NMAIL's `find_org` reads all eight. The page also has **R** (Names: handle or real name, `RN=Y/N` in the file, `NT_REC` 78): stored only, the packet writer does not read it yet (docs/netmail-mail-plan.md).
FTNIN.OVL reads all eight too (same day): the 256-byte PFile scratch page had no room for eight names, so it keeps only the zones (`ZN_TAB`, `PF_SCRATCH + 160`) and the on flags (`ON_TAB`, +168); the name of the network a message belongs to is read from its `FTNn.CFG` (`ld_name`) when it changes (`nf_last`, +230, caches it). Untested on a real packet: no simulator covers FTNIN.
**Netmail through MS and MR (built 2026-12-13, plan: docs/netmail-mail-plan.md).** A slash in the To line of `MS` (MAIL.OVL `ml_to`, `m_dig`) chains to NMAIL.OVL op 5; NMAIL sets `e_pur` 4, `e_ovl` and `e_to` = the sender's account and its save writes the copy as mail (MAIL.OVL op 9, `e_pur` 1) when `e_to` is not 0. The importer: FTNIN `find_acct` (`ur_find` on F_TO, else account 1 with `ft_fb`) sets `wr_on` 2; FTNW writes `USERS/NNN/MAIL/M<number>.TXT` (`ml_dir`, `ml_seq`: NEXT read and bumped, `ml_stand`: the `(netmail for NAME)` line). MAIL.OVL made room with `m_msgl` (message, then the prompt: nine places). `tests/boardsim.py`: `netmail_scenario`, `ftnin_scenario` (the first tests of the importer). **Not done:** the Names switch (RN=) is not read when the packet is made (the From name is the handle); replying to a netmail from MR does not carry the address; the transport between the C64U and binkd.
**Transport (`scripts/ftn-sync.ps1`, now in the GoldenTempleBBS repo with `binkd-poll.ps1` and `ftn-loop.ps1`, 2026-12-13).** It already existed for one network; now `-Networks 'domain,default zone,uplink[,packet password file]',...` serves every network of a board: an outbound packet (`<board>/FTN/OUT/*.PKT`) goes to the network whose uplink has the packet's destination zone (`<binkd>\\outbound\\<domain>\\<net><node>.out`, header rewritten to the uplink, the optional packet password put in at offset 26); inbound `*.pkt` and ZIP bundles go to `FTN/IN`. Default board `/SD/U64BBS/GOLDEN`. Run it where it can reach both (`-Binkd '\\\\Tardis\\d$\\binkd'` works from another PC: only `.out` files are written); `-Every 60` loops. Tested on 2026-12-13 against a throwaway board folder and a temp binkd folder (zone routing, bundle, password, a packet for an unknown zone kept). It does not start binkd: the hourly `binkd -p -P ...` loop does the calling.
binkd lesson (the mailer on tardis, `D:\binkd\binkd.cfg`): a node's host is `host:port` (a comma separates hosts), a node address must be one the remote announces (ROF's Mystic hub announces `/0`, port 24556; its Amiga mailer on 24554 does not), and a domain's other name is its own line `domain cnet alias-for commodorenet`, not a trailing word.

## 2026-12-15: PFiles without the 16 slot limit, and loaded on demand

- **Before:** a PFile's image was an overlay slot (16-31, bank 14) and its tables (names, areas, parts, store flags) were arrays of 16 in the core page `$B400`: 16 images at most, parts included (Wheel of Fortune 8, Pac-Man 4). The command tables were not the limit: only INIT read them, to find what to preload.
- **Now:** a PFile is an *image index* n: the PFile, then its parts (part k is n + k). The REU holds the images (banks 128+, 4 KB each, the first two bytes are the length), a directory of 32 byte records (name, area, number of parts, folder; read into `pf_rec`) and the 2 KB stores, all addressed from `bk_off` (so every board has its own). 250 images per board (`PF_MAX`); the core only holds `pf_rec`, `pf_il` and a few bytes. `pf_find` reads the records one at a time. Costs: 9 core bytes (net), an image is 4,094 bytes at most, a start reads the length first (two small transfers).
- **On demand:** `pf_start` calls INIT.OVL op 5 when the name is not in the directory: it looks for the PFile in the area of the node (the area's own place, then its folders, as at start) and loads it with its parts. A PFile that a sysop added to a folder's list, or put on the card, runs without a reload and nobody is dropped; the board stops for about 75 ms for each image (SD read). `tests/boardsim.py` `manypf_scenario`: 40 PFiles (70 images) and a late one.
- **Stores:** a PFile without a `.BIN` file gets an empty store at load (the `pf_sok` flag is gone), except in op 4 (F5 with callers online), which never touches the live stores.
- **Slots 16-31 of the overlay loader are free now** (bank 66, `PF_BANK`; 16, 17, 18 and 24 have been used since by the conference and Last Callers).


## 2026-12-16: the Main prompt shows the caller's own time; tests go with the change

- **Own time at Main.** `start_screen` (board.asm, the `_nap0` path of the Main prompt) calls SYSUI op 15 (`su_time`), so `{v106}` is the board's clock plus the caller's `UR_TZ` hours (`EP`), as an area's prompt already had it through op 12. The clock refresh in the core still writes the board's time into `v106` for the console. Cost: 5 core bytes; **core headroom is 0 now** (the build ends at exactly `$7600`), so the next hook must first free bytes. Checked on the real board by the owner. `tests/boardsim.py` scenario "time" expects the hours to move by the caller's offset (+5 and -11).
- **Lesson:** CI failed on the first push because that scenario asserted the old behaviour (written into its own check text). Search `tests/` for the strings and variables a change touches, update them in the same change, and read the suite result before deploying.
- **Minesweeper (PFiles repo):** a top-ten leaderboard like Pac-Man's (store records 8-17), Play again answers only to Y, N and RETURN; see `Games/Minesweeper/README.md`.

## 2026-12-17: hostwide idle log off, only when the board is full

- **Rule (owner):** a caller without a key for 60 seconds (`IDLE_FULL`, board.asm) is logged off, but only while all four caller nodes have a caller. A free node switches it off. Active uploads and downloads are exempt (`idle_check` returns for `B_XFER` and later, `B_XRCV`). The console (node 0) is exempt as before; the warning stays off (`idle_warn_s` 0). The old `idle_out_s` word is gone (2 core bytes saved; core headroom is 1 byte).
- **Test:** `idlefull_scenario` in boardsim (a 4 node build): callers on nodes 2-4, node 1 made silent for 61 s: logged off; only two other callers: not; a transfer state: not. **Lesson:** poking `bstate` of an empty node does nothing, the main loop resets it to `B_IDLE` on its next pass: use real calls.
- Not built: a limit per access level, a `BBS.CFG` setting, a "hang up after the download" choice.

## 2026-12-17: EP item 5, Music (Disabled | Enabled)
- EP has a fifth item, `4) Music`, **Disabled** by default, toggled with key 4. The same day the owner moved Loc Time to the end, so the order is 1 Editor, 2 Main menu, 3 Grid, 4 Music, 5 Loc Time, two columns on an 80 column caller, one column on a 40 column one (the code tells them apart at 60, the rule `api_show` uses; there is no other width) (1 2 / 3 4 / 5 alone: right column at column 41, colon at 54: a `.N}` tab in a section pads N spaces counted from the start of that section's own output (not an absolute column, except inside one long section such as EUTAB8), so the left values are padded to 13 (the Editor and Grid values) and `EPW3`/`EPW4` start with `.13}`; `EPW3` is the right hand "2) Main menu", `EPW4` "4) Music"), one column below that. It is bit 3 of the user record byte 62 (`UR_MENU`, shared with item 3 bit 0 and item 4 bits 1-2; the grid code masks its own bits, tested: byte 62 = 9 after Letters + Music on). Texts: `EPL5`, `EPMON`, `EPMOFF` in GLOBAL's `MODULE.TXT` (8,620 stripped bytes now, limit about 8,940). EP.OVL is 2,954 bytes.
- Nothing reads the flag yet: it is the preference a future `api_music` (SDK) and the logon music would check. ANSI only (owner, 2026-12-17: PETSCII later; a PETSCII terminal app of the owner's would need its own escape sequence and a handshake).
- Findings from the test PFile `Utilities/MusicTest` (Ultimate64BBSPFiles): SyncTERM 1.9 (CTerm revision 326) plays ANSI music with `CSI |`, `CSI N` (after `CSI = 1 M`) and `CSI M` (after `CSI = 2 M`); it does not answer `APC SyncTERM:Q;midi` (the manual describes a newer revision, 1.329 and up); it answers `CSI c` with `CSI = 67;84;101;114;109;1;326 c` ("CTerm", type 1, revision 326) and `APC SyncTERM:VER` with `SyncTERM 1.9`. Detect with `CSI c`. A PFile may send at most about 400 bytes per event (the test menu was cut by it).
- Background music works on SyncTERM 1.9 (owner, 2026-12-17: keys 8, 9 and B of the test PFile all worked): an `MB` song plays while text keeps coming, and a PFile can print a line per second under an `api_after` timer (key B, about 12.5 seconds). Notes: N12 to N71 are heard, N72 and N83 are silent on this build (the manual says the range to 83 came with revision 1.333; this one is 326), so songs stay within N0-N71 (octaves 0 to 5). Named notes in octave 6 are untested. `REL n` at the P-Files prompt reloads a PFile without a reboot (use it for PFile-only changes).
- **CTerm check at the term detection (2026-12-17).** HELP.OVL op 2 sends `ESC[c` after the cursor report (waits 0.75 s) and matches `[=67;84;101;114;109;`; bit 7 of `dstate,x` is the result (`dstate` is free once the detection is over). A CTerm sees the TERMTYPE section `[ANSIM]` ("ANSI music terminal detected!"), anyone else, or a board without that section, `[ANSI]`. 0 core bytes; boardsim scenario `cterm`. The same bit is what `n_music` will be built on (`docs/music-plan.md`). A non CTerm ANSI terminal that never answers `ESC[c` now waits 0.75 s longer at the connection.
- **Lesson (2026-12-17): `build/deploy.py` uploads whatever is in `build/`; the boardsim runs build the `sim` variants (`U64BBS-sim2.*`), not the board files.** After a source fix, run `PROG=board bash build.sh` again before `deploy.py`. The CTerm check was deployed once without its last fix (it said "ANSI music" to every ANSI caller) until a Windows `telnet.exe` caller, whose DA answer is `ESC[?1;0c`, showed it. Check with a size or byte compare of the overlay on the board against `build/` after a deploy.
- **api_caps and the music bit (2026-12-17).** `api_caps` (service entry 28 at `$FC54`) is a 9 byte routine (`ldx cur`, `lda dstate,x`, `and #$40`, `rts`) that INIT's `pf_load` writes there: 0 core bytes. Bit 6 of `dstate,x` = ANSI now + CTerm (bit 7, found at the connection) + EP Music Enabled; `mu_refresh` (`src/music.inc`) works it out in GRID.OVL at every main menu and in EP.OVL when Music is toggled or TERM is used. Music Test asks `api_caps` first and leaves with "Music is off" when it is 0. Tests: boardsim `ep` (bit 6 clear while Disabled, set at once on Enabled, the stub bytes), musicsim (caps 0 and $40), `pfcheck` knows 29 entries. Not built: `#music_play` macro, music at logon (never, by the owner's choice).
