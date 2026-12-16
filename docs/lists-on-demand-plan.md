> Status 2026-12-09: built. The lists are in REU bank 100 (LST_BANK), AREALST.OVL is slot 37, GFILE.OVL slot 36; file items are not compiled (cmd_compile drops them).

> **Status (2026-12-16, audit):** the G-Files list is part of AREALST, not 'GFILE.OVL slot 36' (36 is MSGS2). Only MAIN and GLOBAL command tables are resident now: each area's table is in REU bank 102 (`CLAUDE.md`, 'Command tables').


# Area lists on demand (plan, 2026-12-08)

## The problem

Every menu and every area list is compiled at start-up into one table in fixed RAM, `$B600-$BDFF` (2,048 bytes, `CMD_END`).
`ar_tab[area]` points into it. The table holds MAIN, GLOBAL, the `.MEN` commands of each area (a sub-area without a `.MEN` gets
its **own copy** of its parent's commands: `PFILES.MEN` is about 150 bytes) and every `ITEM` of every list.

With three areas (G-Files, P-Files, ANSI Animations with 15 entries) the table is full. The fourth area (Games) is not registered:
`cmd_compile` returns "tables full", INIT drops the area without a word, and `1` in P-Files says "Unknown command". Seen on the
real board on 2026-12-08 (`ar_cnt` = 4, GAMES missing from `ar_name`). The limit is about 40 list entries in all, which is far
too few for G-Files (the owner has 22 files in one folder, and wants dozens more).

## What reads the table

- `area_select` (board.asm): a number typed in an area: walks the records, counts the visible ones (`level <= n_level`), takes the
  n-th, copies the name into `it_nm`, dispatches on the kind (`CA_ITEM | CA_AREA / CA_PFILE / CA_FILE`).
- `area_list` (MENU.OVL op 24, `ovl_arealist.inc`): prints the visible entries, two columns on 80 columns.
- The command parser: it only needs the commands of the `.MEN`, not the items.
- INIT (`ovl_init.asm`): registers the child areas (`ai_reg`, for `area` items) and the PFiles (for `pfile` items) by scanning the
  compiled items.
- `ovl_maint.asm` (1282) uses `ar_par`; the editor (AREAED) already works on the **text** of the list (`ae_load`, `ae_index`), not on
  the table.

## The design: items stay text, in the REU

1. **Storage.** At start-up INIT reads each `NAME.LST` and keeps its text in the REU (a bank of its own, per board: the board's
   REU offset already exists for the other per-board data). A small table `ar_lst[area]` = REU offset (3 bytes) and length (2 bytes);
   8 areas = 40 bytes, switched with the board (`ctx_tab`). **No `ITEM` is compiled into `$B600` any more.**
2. **One reader.** A new overlay `AREALST.OVL` (slot 37) with two operations on the entries of the area of the node:
   - list: print the visible entries (the code of `ovl_arealist.inc`, moved);
   - select: the n-th visible entry -> `it_nm`, its kind, and the title; the core then dispatches as it does now.
   Both fetch the text by DMA in 512-byte windows and parse lines; a line that crosses the window is fetched again from its
   start. No size limit but the REU (the editor still caps a list at 60 entries and 9,216 bytes: raised later, see below).
3. **Menus only in the table.** The compiled table then holds only commands. A sub-area **shares** the table of the area it takes
   its commands from (`ar_tab[sub] = ar_tab[src]`, `ar_src` is there already). That alone frees about 150 bytes per sub-area.
4. **INIT registers from the text.** `ai_reg` and the PFile registration scan the `ITEM` lines of the list text (INIT has the text
   in hand: `cl_read` returns it) instead of the compiled records. Same rules as now (kind `area`: the area exists even without a
   file; kind `pfile`: loaded; kind `file`: nothing).
5. **Editor.** Unchanged: it writes the list file with `pa_mwr`, which sets `pf_rl`, and the core calls `pf_rebuild` (INIT op 1,
   "lists only"). That pass now only re-reads the `.LST` files into the REU and re-registers: cheap, and it no longer recompiles.

## Core bytes

`area_select` (about 90 bytes in the core) becomes a call into the overlay, so the core **gains** headroom (it has 8 bytes now)
and MENU.OVL gains the room of `ovl_arealist.inc`. `ar_ct` stays for the commands.

## Stages (each one deployable)

1. REU store and `ar_lst`; AREALST op "list" and "select"; the core calls them; the compile still includes the `ITEM`s (so the
   old and the new agree, which makes the change easy to check on the board).
2. INIT registers areas and PFiles from the text; then drop the `ITEM`s from the compile; sub-areas share the menu table.
3. Raise the editor's limits (`MAXI`, the `TBL` arrays) if wanted; paging for long lists (the list is long: ask for a page size).
4. Docs (`docs/areas.md`, `docs/memory-map.md`, `docs/overlay.md`), `boardsim`/`cfgsim` checks for a board with several areas and
   many entries, release lists (`build.sh`, `scripts/release.py`, `ovl.asm` slot 37).

## Risks and open questions

- Where INIT registers PFiles from compiled items must be read first (not yet traced); if it is deeper than the area scan the
  PFile part can stay on the compiled items for one more stage.
- The window buffer for the text: a 512-byte area in RAM that is free during a command (the PFile scratch page is the
  candidate; it is only valid during one event, which is enough here).
- `docs/decisions.md` lists the 9,216-byte buffer as the limit of a list for the editor (`pa_mrd`): that stays.
- Several boards: the REU offsets of the lists follow the board's bank offset like the other REU data.

## Not part of this

Streaming of big G-Files is done (GFILE.OVL, 2026-12-08). Files and Messages areas, the palette editor and the area-type work
(`docs/area-types-plan.md`) come after.
