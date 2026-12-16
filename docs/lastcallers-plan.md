# Last Callers (built 2026-12-15)

> **Status (2026-12-16, audit):** built; the sections above 'As built' are the original PFile design. LASTC.OVL is slot 24 (slot 63 is CCR).


The PFile `Utilities/LastCallers` (`Ultimate64BBSPFiles/Utilities/LastCallers/LASTCALL.ASM`) is a placeholder ("under construction"). This is what the owner decided in an interview
on 2026-12-15.

## What a caller sees
- The 10 most recent calls on this board, newest first, one row each, with a header row. Columns: **Handle**, **From** (the "where from" line of the profile; blank if the caller has none),
  **On** (the logon date and time), **Time** (minutes online: `12 min`, `under 1 min`, `online now`).
- **Online now:** a caller who is on right now is in the list with `online now` as the time. **A hidden caller (HI) shows as well**: hide only affects WHO.
- **Every call is a line**: two calls by the same person are two lines.
- **Counts as a call:** a successful logon with an account, and a new registration. Not counted: a wrong password, a hang-up before the logon completes.
- **The sysop:** no repeats in a row: if the sysop was the previous caller, a new sysop logon updates that line (its time) and does not add another.
- 80 columns: one row, about 62 columns (handle 16, from 20, on 16, time 6). 40 column PETSCII gets a shorter form (to be designed: two rows per caller if one row does not fit).
- **Per board**: each board has its own list; a caller of another board never shows (the isolation rule).

## Where the data comes from
A small file the core writes, which the PFile reads: **not** the daily log (its format is not a promise) and not the user list (one line per account, not per call).
- File: `<board>/LOG/LASTCALL.BIN` (the board's own folder, so per board is free). A fixed-size ring: a header (the next slot, the count) and 10 records. A record: the handle (16),
  from (20), logon time (a date and a minute, 5 bytes), the minutes online (2 bytes, `$FFFF` while the call runs), the node (1) and a flags byte (sysop).
- **Written by the core**: at the logon (a new record, minutes `$FFFF`) and at the log off or hang-up (the minutes are filled in). The sysop rule is applied when the record is made.
  The hook is the place where the log writes `LOGON` and `LOGOFF` lines (src/log.asm), so the data already exists there. This costs core bytes: **the headroom was 440 bytes on 2026-12-15; the
  hook must stay under about 60**, the rest goes to an overlay (a free slot: 63, or the logon overlay's room).
- **Read by the PFile** through the SDK: `docs/pfile-sdk.md` has file calls (to be checked: a PFile can open a file of the board, read-only), and the PFile asks for the node's own board.

## The PFile
`LASTCALL.PF` reads the file, draws the list in the caller's terminal (ANSI or PETSCII, 80 or 40 columns: `api_term`, `api_cols`), and returns `PF_LEAVE`. No state of its own.

## Tests
`boardsim`: three callers log on and off; the list shows them newest first, `online now` for the one still on, the sysop line updated instead of repeated, a registration counted, a wrong password not,
and a second board's callers not shown.

## Open
- The exact 40 column form.
- Whether a PFile may read `LOG/` today (SDK check before building).
- Whether the profile has a "where from" for every caller (EU has it; callers who never filled it in show blank).

## As built (2026-12-15)
- **Not a PFile:** a PFile "never opens a file" (`docs/pfile-sdk.md`), so the list is a built-in command: **`LC`** at the main menu (`entry SHOWLAST`, GRID op 3 chains to LASTC op 3), with a grid cell `ZGLC`.
  The owner agreed to this on 2026-12-15 (the PFile `LASTCALL` of the Utilities folder stays a placeholder and can be dropped from the lists).
- **One overlay, LASTC.OVL, slot 24** (`src/ovl_lastc.asm`): op 1 a record at the logon, op 2 the minutes at the log off, op 3 the list.
- **The file is `PROF/LASTCALL.BIN`** (the board's profile folder, so a list per board): a 2 byte header (next slot, count) and 10 records of 52 bytes (handle 16, from 20, `MM/DD HH:MM` 11, spare, minutes word `$FFFF` while the call runs, node, flags bit 0 sysop). Not `LOG/`.
- **Core hooks (about 40 bytes):** `lc_on` after the password was accepted and after a registration (before `to_welcome`), `lc_off` from `node_wipe` and from the relay hang-up path (`_nh`): it only runs when `n_in` is set, so a wrong password or a hang-up before the logon counts for nothing.
- **Rules:** the minutes are the clock difference (over midnight +1440); a record still `$FFFF` whose node has another caller or none shows `--`; the sysop (account 1) after the sysop updates his record instead of adding one; a hidden caller shows.
- **Texts:** `LCHEAD`, `LCHEAD4`, `LCNONE` in the BOARDS `MODULE.TXT`. 80 columns one row (handle 16, from 20, logon 11, time); 40 columns two rows a caller (handle and logon, then from and time).
- **Test:** `boardsim` scenario LC (two callers, one logs off). Not tested: the sysop rule, a registration, PETSCII 40 columns, `from` text.
- **Art (2026-12-15):** `LOGON/LASTCALL.ANS`, `.P80`, `.P40`, `.ASC` (the board's own folder first, then SYSTEM) replace the heading when present, chosen by terminal as for the news art. LC is a global command (`GLOBAL.MEN`).
- **In a screen (2026-12-15):** `{#1 LC}` (WELCOME.ASC and other screens) shows the list inside the screen: `mci.asm` keeps the number (`mc_runk`), `sw_runpf` calls GRID.OVL op 5, which chains to LASTC op 4 (the state page is left alone, the screen goes on afterwards). More names go into GRID op 5. Test: boardsim LC2.
