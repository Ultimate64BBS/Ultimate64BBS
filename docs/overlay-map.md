# Where things are: the overlay map

`docs/overlay.md` has the slot table. This page answers the question you ask when something does not work:
**which overlay holds this command or routine, and why there?** It lists what is in an unexpected place because
of space (the 3,584-byte limit per overlay, 17 core bytes), and the headers and docs that are known to be stale.
Facts here are from the sources on 2026-12-11; when you move a routine, change this page in the same commit.

Terms: a *routine* is a labelled piece of code (`jsr` / `rts`); an *op* is the number in `ovl_op` that tells an
overlay which of its routines to run (every overlay has one entry that dispatches on it); a *chain* is an overlay
asking the core (`ov_chain`: overlay, op) to load another one next. An overlay never calls another, it chains.

## Slots: 53-63 are free

37 overlays. Slots 0-15 (bank 15) and 32-47 (bank 64) are taken, so are 48 (AREADEL), 49 (BOARDRT), 50 (SYSUI) 51 (XFER), 52 (STATUS), 53 (NETS), 54 (FTNIN), 55 (FTNW) and 56 (NMAIL); 16-31 are the PFile parts (bank 14); **57-63 (bank 65)
are free** (2026-12-11: `OVL_SLOTS` is 64; `ovl_inreu`, `ovl_llo` and `ovl_lhi` are 64 bytes each at `$BE00-$BEBF`,
`src/bss.inc`, outside the program, which gave the core 95 bytes back). A new overlay: the next free `OVL_` number in
`src/ovl.asm`, a line in `ovl_names2` (8 bytes, 7 letters at most), the overlay lists in `build.sh` and
`scripts/release.py`. Past 64 the tables need more room ($BEC0-$BEF3 is the last of it; `bd_tab` is at `$BEF4`).
(The "slots 43-46 are free" in older notes is wrong: ZSEND 43, ZRECV 44, ADOPT 45, GRID 46, AREAED3 47.)

## Command -> overlay and op

Command tables are `system/<area>/<AREA>.MEN`; `entry X` runs the routine named X in the core, which loads the overlay.

| Command (level) | Where | Notes |
| --- | --- | --- |
| `L`, `S`, `<`, `>`, `#` in Boards | AREALST (op 24 list, 25 pick, `as_move` for `<` `>`) -> MSGS op 28 in a base | AREALST hands over to MSGS when the caller is in a base |
| `R`, `N` (`CR`, `CN`) | MSGS5 | reading with the Respond or Pass key; CC chains here too (op 40) |
| `P`, `RES` (`CP`, `CPR`) | MSGS2 op 29 | checks the write level (`rg_pw+7`); MAIL's `W` and MSGS5's `R` start it |
| `E n` (`CE`) | MSGS3 ops 32/33 | then ED / VISED, then MAIL `deliver`, then MSGS2 op 9, then MSGS3 33 writes the file |
| `M n BASE` (`BASE M`) | MSGS3 | the number or name is checked by AREALST `as_mnum` first |
| `D`, `UD` (`BASE D`, `BASE U`) | AREALST hands over straight to MSGS4 (ops 30/31, `ms_del`) | one hop now; it was AREALST -> MSGS2 -> MSGS4 -> MSGS |
| `RB` (`BASE Z`) | MSGS4 | MSGS op 28 hands over when the letter is Z |
| `DL`, `U` (`DL`, `DU`) | XFER (`ms_dl`, `ms_up`, op 32; `dl_start` in board.asm) -> ZSEND / ZRECV | `U` checks the write level; the description after an upload goes through the editor and MSGS2 |
| `A` in a file base | AREAED hands to ADOPT (op 1) | in a base `A` is not an area-editor command |
| `A`, `AL`, `AT`, `AD` | AREAED + AREAED3 ops 4-6 | questions in AREAED, the title and "Are you sure?" step in AREAED3 |
| `KL`, `K` | AREAED stub (`ae_kill`) -> AREADEL op 1 (all of it: one entry, a set, the files, the whole tree) | AREADEL op 2 is the key of "Delete files too?" |
| `ML` | AREAED stub -> AREAED2 op 10 | moved 2026-12-11 for space |
| `AO`, `X` | AREAED2 | |
| `UL` | USERS op 0 | |
| `C` (`TALK`) | TALK | also the paging tune ticks (MAINT op 3) |
| `CC`, `J` (`CONF`) | CC | |
| `F`, `MR`, `MS` | MAIL | |
| `PW` | REG | `SECQ` is REG too |
| `EP` (`XEP`) | ED op 1 sees `XEP` and chains to EP op 8 | |
| `NIGHT` | MAINT op 2 | the nightly run is op 1; the palette is op 11 |
| the boards at start, board select, relay hello | BOARDRT ops 4, 5, 6, 8 | (they were MAINT ops, split 2026-12-12) |
| the paging tune, the F1 peek, the area prompt | SYSUI ops 3, 7, 12 | (also were MAINT) |
| `?`, `H` (`MENU`, `screen HELP`) | MENU (command lists) -> HELP (the `Help:` prompt) | |
| the main menu grid | GRID, then MAIL op 13 (the new-mail notice) | |
| F3 | BOARDS, BEDIT | F1-F8 on the console are core |
| the console status screen, F2 View, `{*n f}` file screens | STATUS ops 1, 2, 3, 9, 4-6 | split from SETUP 2026-12-12 |
| F3 board editor, Networks row: the four networks of a board (`FTN1.CFG`..`FTN4.CFG`) | NETS (BEDIT returns ovl_op 9, `setup_ui` calls NETS then BEDIT) | 2026-12-12 |
| the settings files, the REU check | SETUP ops 8, 7 | |
| start, F5 | INIT | |

## Routines in places you would not expect

| Routine | Lives in | Why |
| --- | --- | --- |
| `ML` (move an entry) | AREAED2 op 10 (stub in AREAED) | AREAED was full |
| the confirmation of an add and of `AT` (stash the title, the levels, the key) | AREAED3 ops 4, 5, 6 | AREAED was full; the title waits in REU bank 101, page `bk_off*4+48+node`, byte 200 |
| `preload` (every MODULE.TXT into the REU) | MENU op 27, hands back to INIT op 7 | INIT is at its limit |
| terminal detection (ANSI probe, 40/80 columns) | HELP op 2 | freed 225 core bytes |
| user table read at start (`ur_load`) | HELP op 3 | INIT op 2 hands over |
| the G-Files display (`gfile_part`) | AREALST op 21 | GFILE.OVL's slot became MSGS2 |
| `.Q` quote and editor help | ED3 (ED2 chains to it) | the editor was split twice |
| the write-level check | MSGS2 (`P`, `RES`), MSGS4 (`U`) | the level itself is `rg_pw+7` of the node, set by AREALST `as_nb` |

## The area editor (since 2026-12-12)

One topic per overlay; each includes `ovl_areaed.inc` (the shared helpers), so the shared code is paid for once in each.

| Overlay | Topic | Ops |
| --- | --- | --- |
| AREAED (34) | add and change: `A`, `AL`, `AD`, `AT` and the prompt engine (`ae_prompt`, `ae_inp`, the arguments) | 0 the command, 4 prompt, 5 run after the confirmation, 7 AT dry read, 9 a key |
| AREAED3 (47) | the questions after the name: title kept in the REU, levels, "Are you sure? (y/N)" | 4, 5, 6 |
| AREADEL (48) | removing: `K`, `KL`, a set (`K 2-5`, `K *`), the files, the whole tree of a folder or base | 1 K, 2 the key of "Delete files too?" |
| AREAED2 (35) | arranging and adopting: `ML`, `X`, `AO`, the lists of what can be added, the message after a change | 0 X / AO, 3 folders, 5 files, 6 title, 8 message, 10 ML |

## Message bases (since 2026-12-12)

| Overlay | Topic | Ops |
| --- | --- | --- |
| MSGS (38) | read side: the thread list, `T`; AREALST hands over | 28 |
| MSGS5 (41) | reading with the Respond or Pass key: `R n`, `N` (CC chains here) | 40, 41 |
| MSGS2 (36) | posting: `P`, `RES`, the subject, the editor saved | 29, 3, 9 |
| MSGS3 (39) | sysop edit and move: `E n`, `M n BASE` | 32, 33, 34 |
| MSGS4 (40) | sysop work on a base: `D`, `UD` (30, 31), `RB` (the rebuild) | 30, 31, other = RB |
| XFER (51) | file bases: `DL n`, `U` (then ZSEND / ZRECV) | 32 |

## MAINT, split (2026-12-12)

| Overlay | Topic | Ops |
| --- | --- | --- |
| MAINT (12) | the nightly maintenance and the palette | 1 nightly tick, 2 `MAINT`, 11 palette |
| BOARDRT (49) | the boards of one C64U | 4 list at start, 5 select, 6 relay hello, 8 boot console line |
| SYSUI (50) | console and prompt services | 3 paging sound, 7 F1 peek, 12 area prompt |

## Not split on purpose

- **REG (3,569 bytes):** registration, PW, the profile and the security question call each other (`sq_*`, `ky_set`, the pending-signup page, about 30 symbols); a split needs the shared helpers duplicated in both overlays. Left as it is (owner, 2026-12-12).
- **INIT, MENU, MAIL, ED, USERS:** one topic each.

## Costs

- `ovl.asm` pl_tab and the `ovl_names2` table are in the core: each overlay costs 9 core bytes (8 for the name, 1 for the preload list).
