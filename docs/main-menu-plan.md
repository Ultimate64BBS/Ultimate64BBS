# Plan: the main menu grid is generated (2026-12-11, not built)

Owner's decisions (2026-12-11): the command grid leaves `MAIN.ANS` / `.P40` / `.P80`; the system puts it on the screen from the
commands the caller's level reaches, like `?` does. The label is the **title of the entry** (one title everywhere: grid, list,
prompt `[Title]:`); a command that is not an area has no entry and keeps the title of its `ZM<name>` help line. Commands that
are not built yet (`screen UNDERCON`: News, Vote, BBS List) are shown **grey**. **Stage 1 is the grid alone**; the numbered root
(C-Net 4 style) and the `EP` "Main menu" choice come later and reuse the same code.

## How the screen is shown today

- `main_top` (`board.asm`) starts `SCR_MAIN` with `B_RDS`, `n_wel` = 2: the module MAIN's art (`MAIN.ANS`, `.P40`, `.P80`, `.ASC`
  or `[MAIN]`) runs to its end, then `run_screen` -> `welcome_next` (`_w2`) clears the flags and goes to the new-mail check and the prompt.
- `?` (`SCR_MAINMENU`) goes through `tb_find` -> `cmd_mset` -> `menu_build` -> MENU.OVL `mb_run` (op 3): walks the table
  `cmd_menu`, keeps what `n_level` reaches, finds each name's `ZM<name>` section and prints it with the `[ROW]` template
  (`bm_row`, two columns at 80). A command with no section is not listed; aliases are not (one section per name).
- The art ends with the grid, so the generated grid can simply **follow** the art: nothing has to be spliced into the middle of it.

## Design

1. **Art:** the grid lines are removed from the three art files (the banner and the "Main Menu" heading stay).
2. **A grid screen after the art:** at `welcome_next` `_w2` (the MAIN screen was shown), before the prompt, start a second screen
   once (`n_wel` 6 = the grid was shown): the grid, built by a new MENU.OVL op (29) from the same walk as `mb_run`, with its own
   layout section in `MODULE.txt` (`[GRIDROW]` etc., so colours and spacing are the sysop's). 80 columns: four columns of 20;
   40 columns (PETSCII): two columns of 20 (the title is cut to 17 characters).
3. **Row content:** letter(s) in the key colour, title in the text colour (`%c`, `%n` of `[ROW]`; here `%t` = the title).
   Source of the title: the `ITEM` entry whose area the command opens (`area NAME` in `MAIN.MEN` -> `ITEM 0 item NAME title`; the same
   text as `ar_get`/`bi_name` use for the prompt), else the name field of its `ZM` section. Colour: grey when the action is
   `screen UNDERCON`.
4. **Order:** the order of `MAIN.MEN`, then `GLOBAL.MEN` (what has a section). The sysop arranges the grid by arranging the files.
5. **Levels:** exactly `mb_run`'s test (`n_level` >= the command's level); the dispatcher already refuses the rest.
6. **PETSCII:** `[ROWP]` first, as `bm_row` does for the `?` list.
7. **Sysop overrides:** a BOARD `MAIN.MEN` (shadow/`off` rules, `menu-override-plan.md`) works unchanged, as it is the same table.
   A board with no grid section still shows the art as before.

## Costs and risks

- **Core:** 4 free bytes. The hook at `_w2` (`cmp`/`bne`/`start_screen SCR_MAINGRID`) and a new screen constant with its
  `mod_tab`/`scr_where` entries need more than that: free bytes first (candidates in `docs/memory-map.md`), or reuse `SCR_MAINMENU`
  with a flag so no new screen number is needed. Decide when the code is read, before building.
- **MENU.OVL** is 3,559 of 3,584 bytes: the grid walk shares `mb_run`'s loop, but the title lookup needs room; if it does not fit,
  the grid op moves to a new overlay (slot 46) that chains from MENU.OVL op 29.
- **Titles** are cut to the column width; the entry title can be 20 characters.
- A caller who has to wait at a key (a `^Yg` in the art) gets the grid after it, as the art goes first.

## Tests

`boardsim`/`cmdsim`: level 0 and level 3 callers see different grids; an `UNDERCON` command is grey; a retitled entry changes the
label and the prompt; a PETSCII caller gets two columns; a board with a local `[GRIDROW]` uses it. `zmodemsim` and the main-menu
screens in `tests/` that read "More Cmds" etc. from the art need the new text.

## Later stages

2. EP item "Main menu": classic (art + letters) or numbered (the areas as a numbered directory, a number at `Main:` enters the area).
3. Editing the root with the area editor (add, move, kill areas without editing `MAIN.MEN`).

## Lesson (2026-12-11)

A `;` comment in a `MODULE.TXT` is not a comment to the board: a section runs to the next `[marker]`, so a comment written
after a section is part of that section and is shown to the caller (the comment I put in front of the `[ZG...]` sections
printed under "Unknown command" and "Yes"). Keep notes out of MODULE.TXT (put them in the docs); text before the first marker is ignored.

## Stage 2 plan (2026-12-11, decided with the owner, not built)

Decisions: the grid is two tables, **Main** (numbered) and **Global** (never numbered); the numbering is a **per-user choice** (EP "Main menu":
classic or numbered; new users get numbered); the screen is **two headed blocks**, Main first, then Global, each in the 20-column cells.

- **Main table** = `MAIN.MEN` (what the caller's level reaches, in file order). Numbered: `1 Boards  2 UD Boards ...`; classic: the key letters as today.
- **Global table** = `GLOBAL.MEN`, always the keys (`C Chat  MR Read mail  ?  O Log off`), under its own heading.
- **Typing a number** at the Main prompt runs the Nth command of the caller's own Main list (numbers are assigned per caller after the level filter, so
  a level-0 caller's 3 is a different command from a level-3 caller's 3). The letters still work for everyone.
- **Code:** GRID.OVL gets op 2 (number -> command) and the heading/numbering in `gr_walk`; the EP choice is a profile bit (check the profile
  flags in `docs/decisions.md`); the number-to-command hook sits where an unknown command is handled (core has 4 free bytes: reuse the unknown path
  with a chain into GRID, or free bytes first). Headings are sections in MODULE.TXT (`[ZGHMAIN]`, `[ZGHGLOB]`) so the sysop can restyle them.
- **Open before building:** where the unknown-command path can chain (read `cmd_*` in `src/board.asm`); whether a number must also work inside an area
  (areas have their own entry numbers: Main numbers apply only at the Main prompt); the profile bit; PETSCII 40-column headings.
- **Tests:** numbered vs classic grid, level 0 vs 3 numbering differs, a number runs the right command, Global is never numbered, the EP switch persists.

- **A third menu type may come later (owner, 2026-12-11).** So the choice is a **style number** (0 classic, 1 numbered, room for 2, 3...), not a
  yes/no bit: a profile field of a few bits, `EP` cycles through the styles the board offers, and GRID.OVL picks its layout routine from a
  small table indexed by the style (an unknown style falls back to classic). The headings and cell layout of each style are MODULE.TXT sections
  (`[ZGH...]`), so a new style is a new section set plus one table entry, not a change to the dispatcher.
- **Style 2 = cursor / enter driven (owner, 2026-12-11):** a lightbar menu: the cursor keys move a highlight over the grid, Enter runs the command.
  This differs from styles 0 and 1: it **replaces the line prompt** with a key loop, so a style has two parts: *draw* (the grid) and *input*
  (what a key does). Needs: cursor keys per terminal (ANSI `ESC [ A/B/C/D`, PETSCII `$91/$11/$1D/$9D`, ASCII none, so it falls back to numbered),
  a highlight (reverse video / a colour bar) redrawn per move by cursor positioning, not a full redraw (cheap on a slow link), and the
  letters/numbers still working as a shortcut jump. Lives in its own overlay (slot 47) chained from GRID. Moves across the grid in two dimensions
  (left/right in a row, up/down between rows).
- **Correction (owner, 2026-12-11): the lightbar is a separate flag, not a third style.** Two independent profile settings: **labels** (classic
  letters / numbered; a field, room for more) and **input** (typed / cursor + Enter, one bit). Any labels style can be driven by the cursor: the
  highlight moves over the cells and Enter runs the command; the shortcut (letter or number) still works. `EP` gets two items. GRID.OVL draws by
  the labels style; the key loop (overlay, slot 47) is chosen by the input bit. An ASCII caller has no cursor keys, so the bit is ignored for them.

## Stage 2 built (2026-12-11)

- GRID.OVL draws two headed blocks: `[ZGHMAIN]` / `[ZGHGLOB]` (both sections are in **MAIN's** MODULE.TXT: GLOBAL's file is full) and numbers the main block
  (`1  Boards`) unless the caller chose letters. Global keeps its keys.
- **EP item 3, "Main menu"**: user record byte 62 (`UR_MENU`), bit 0 set = letters, clear = numbers (the default, so existing accounts are numbered too).
  The sections `EPL3`, `EPNUM`, `EPCLS` are in GLOBAL's MODULE.TXT.
- **A number at the main prompt** (it reaches `area_select` through the `#` select entry, whose `area_unk` is now `GRID.OVL` op 2): op 2 counts the commands of the
  main block the way the grid draws them (same walk, find mode, `gr_find`), puts the key into `cmd_line` and re-enters `do_command` at `dc_run` (the overlay drops its
  return address into `ov_run` first, so the command's own end returns to whoever called `do_command`). Not at the main menu, a classic caller, or no such number: the unknown screen.
- **Lesson: GLOBAL's MODULE.TXT may be about 8,960 bytes (9,216 minus 256), not 9,216**: at 8,973 its last sections (ZGC, ZGF, ...) were cut and the grid lost its Global block. To get EP's three
  sections in, blank lines after one-line sections were dropped in the first part of the file (a section needs no blank line after it).
- The cursor / Enter input (style 3) is still to do: its own flag (user byte 63, bit 0 is free), an overlay in slot 47.
