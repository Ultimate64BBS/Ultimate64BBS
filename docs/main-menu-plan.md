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
