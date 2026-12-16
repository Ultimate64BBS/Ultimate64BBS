# G-Files (General Files): plan

> **Status (2026-12-16, audit):** built (`system/gfiles/_BBS`, `gfile_part.asm`, AREALST). The text about no free slot, 205 bytes of headroom and PFADM is history.


Status: draft for the owner, 2026-12-09. Nothing is built. Next areas after this one: Files (uploads and downloads), Messages.

## What it is

An area of the board (`G` at the main menu, today "under construction") where callers **read** general text files: rules,
FAQs, art, bulletins. No downloads. The files are ANSI, PETSCII or plain ASCII. The sysop puts them on the board over FTP
for now.

## Decisions so far (owner, 2026-12-09)

- Content: ANSI, PETSCII, ASCII. Read only, no download.
- Location: the board's own folder, `<board>/GFILES/`. Filled over FTP for now.
- Admin tools (area editor) are not a PFile: they become built-in, shared by every area (see the last section).
- The limit of 8 areas per board stays.

## Layout on the board

```
<board>/GFILES/
  GFILES.MEN          the area (commands, as P-Files: ?, Q, L, #)
  GFILES.LST          its entries (written by the area editor later; by hand now)
  RULES.ANS           one entry, one file per terminal:
  RULES.P80           PETSCII 80 columns
  RULES.P40           PETSCII 40 columns
  RULES.ASC           ASCII, and the fallback for anything else
  NEWS/               a sub-area: NEWS.MEN or NEWS.LST in the same folder (as Games under P-Files)
```

The terminal picks the variant, the same order the area banners already use (`ab_run`): ANSI callers `.ANS`, PETSCII
`.P80` then `.P40` (40 columns: `.P40` only), else `.ASC`. A missing variant falls back to `.ASC`; no file at all gives
a short "not available" message.

## How an entry is shown

A new entry kind, `file`, next to `pfile` and `area`: `ITEM  0  file RULES Board rules`. Choosing it shows the file with
the board's `{*0 path}` command (the same way `HELP <topic>` shows its file), so Space aborts and Ctrl-S holds. After the
text the area's list and prompt come back. The level before `file` is the lowest level that sees the entry.

## Changes needed

1. `src/cmd_const.asm` and the area compiler: the `file` entry kind (an `ITEM` whose name has no `.MEN` and no PFile). The
   decision today is "area if `NAME.MEN` exists, else PFile"; it needs a way to say "file".
2. The code that runs an entry: pick the file name by terminal and build the `{*0 ...}` text (reuse `hp_try`'s way).
3. `system/data/main/MAIN.MEN`: `G, GFILES  0  area GFILES` instead of the "under construction" screen, plus a shipped
   `GFILES.MEN` in `system/data/gfiles/` (empty list, art).
4. A `[ZM...]` help row for the area's commands, the module text (`MODULE.TXT`) for the messages.
5. Tests: a scenario in `tests/boardsim.py` for each terminal (ANSI, PETSCII 80, PETSCII 40, ASCII) and the fallback.

## Limits to check before building

- **A board holds 8 areas** (the main menu counts as one). The owner thinks 8 is still fine (2026-12-09). Main, P-Files, Games,
  G-Files, Files and Messages are six, so G-Files, Files and Messages together leave room for two sub-areas on a board.
  Every sub-area (a folder made with `AL`) takes an area slot too; keep this in mind when planning the categories.
- **No free overlay slot** (0 to 15 used), core headroom is 205 bytes. The `file` entry code should fit in the core's
  existing area code or an existing overlay; check `docs/overlay.md` for whether slots above 15 can be used.
- **Name length**: entry names are 8 letters and digits (the file base name too).
- **File size**: confirm that `{*0}` streams a file of any size and does not stop at the 9,216-byte screen buffer.
- Everything per board: the area's tables go through `ctx_tab` (the area names are saved there since 2026-12-08).

## Area editor (not a PFile)

Today `A`, `AL`, `AT`, `K`, `ML`, `X` are PFADM, a PFile. All the new areas need them, so they should become built-in: an
overlay that works on the `.LST` of any area and knows the entry kinds (`pfile`, `area`, `file`, later `base`). Until then
G-Files is filled by FTP and by editing `GFILES.LST` by hand.

## Order

1. The `file` entry kind and `GFILES`. 2. The built-in area editor. 3. Files, then Messages.
