# News (built 2026-12-15: one message base, like the voting booth)

> **Status (2026-12-16, audit):** built. The 'core headroom is 0' text is history (192 bytes on 2026-12-16).


The news is the message base `NEWS`, the only entry of the area `NEWS` (`system/news/_BBS/INDEX.LST`: `ITEM 0/3 base NEWS News`, read level 0, write level 3: the
sysop posts). Owner's decisions, 2026-12-15: a message base with sysop-only posting; a notice with the **count** after the logon; `N` / `NEWS` at the main menu goes
straight into the base; `ENTRY.*` art; the empty base says "There is no news."; the BOARDS module cap was raised for the texts.

## What a caller sees
- `N` or `NEWS` at Main (`MAIN.MEN`: `N, NEWS 0 entry SHOWNEWS`, `NEWSAREA 3 area NEWS` keeps the area defined) goes into the base. The art `NEWS/_BBS/ENTRY.ANS`
  (`.P80`, `.P40`, `.ASC`; the board's own LOCAL folder first, then SYSTEM) is shown first. The prompt is `[News]:`; `Q`, `BACK` and `/` go to Main (`CQ`, VOTE.OVL op 18).
- `L`, `LIST`, `S` list the items, `#` / `R n` / `READ` read one (`CR`, MSGS5), `N` / `NEW` read what is new (`CN`). `?` lists `L List`, `N New`, `# : Read item.`
  (`ZN<name>` sections of MAIN's MODULE.TXT: the prefix `N` is chosen by MENU.OVL when the area folder starts `NE`), and `P Post` for level 3 only.
- The sysop's `P`, `E n`, `K n`, `RB` are the base's own (`INDEX.MEN`).
- After the logon (core `welcome_next`, state 2: NEWS.OVL op 1; it ends by chaining to VOTE.OVL op 11, the voting notice): a caller with an account who has unread news
  sees `News: n unread. Read now? (y/N)` (op 2 takes the key; `y` goes in). n = the newest message number (BASE.INF's next number less one) less the caller's pointer
  (`PROF/USERS/<account>/NEWS.PTR`, kept by the reader): a message killed since is counted too; 255 at most.
- An empty base says `There is no news.` (MSGS.OVL `ob_mf`: the section `[VNONE]` or `[NNONE]`, the first letter of the area folder is put in the name).

## Code
NEWS.OVL (slot 61, bank 65): op 1 the notice, op 2 its key, op 3 enter the base (same as VOTE op 8: `ar_find NEWS`, art, `area_select` with `1`). The art and
the enter code are copies of VOTE.OVL's. GRID.OVL op 3 (`SHOWNEWS`, index 4 = `N`) chains to op 3. The core's only change: the hook after the logon calls NEWS.OVL
instead of VOTE.OVL (same size); core headroom is still 0 (the new overlay's 9 bytes came from the MSGS/`ob_mf` and earlier savings).

## BOARDS module cap
The BOARDS `MODULE.TXT` bundle slot was 20 pages (5,120 bytes after comments are stripped) and the voting texts had filled it. It is now **32 pages (8,192 bytes)**:
`bund_max` for module 7 is `$20`, and `bund_off` of the modules after it (UDBOARDS, GFILES, PFILES, AREAED) moved up 12 pages (REU bank 2 is used up to page `$E8`).

## Tests
`boardsim.py` `news_scenario` (Amy: the notice with 2 unread, y, the art, `?` without Post, Q, `N` at Main again). An empty base was checked by hand (`There is no news.`).

## Not done
An unread count that ignores killed items; a notice for each caller after only the first post of the day; PETSCII art ships no `.P80`/`.P40` (the board's own LOCAL art can).
