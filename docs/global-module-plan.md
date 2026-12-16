# A GLOBAL module: plan (2026-12-07; built, steps 0-5 done, docs still to do)

> **Status (2026-12-16, audit):** `GLOBAL.MEN` has 20 lines now (GRID, LC, VOTE, FTNIN, TERM and CONF were added; `PW` and `SQ` are not global). The docs it asks for are in the manual.


Idea (owner): a module of its own for the global commands, with all of them moved into it. Today they are spread over MAIN
(`GLOBAL.MEN`, most texts), NEWUSER (the EU/EA table screens) and LOGOFF (`[BYE]`).

## What is global today
`GLOBAL.MEN` (in the MAIN module) has 16 commands that work at every prompt: `? H HELP`, `C CHAT`, `CC CONF`, `EU`, `EP`, `F FEEDBACK`,
`HI HIDE`, `MR`, `MS`, `MUF MUFFLE`, `O OFF Q`, `OLM`, `PW PASSWORD`, `SQ`, `WHO`, `NIGHT`. A command is looked up in the area's list
first, then in `GLOBAL.MEN`.

MAIN's `MODULE.TXT` has 151 sections, of three kinds:

| Kind | Examples | Count | Belongs to |
|---|---|---|---|
| Screens of the core (numbered `SCR_*`, module value in `mod_tab`) | HELP, HELPC, WHO, SURE, YES, NO, OLM*, ULIST, ULDET, EAMSG, EANAME, EALVL, EADEL, EAWHO, EUASK, PWOLD, PWNEW, PWAGAIN, DENIED | about 25 | global commands |
| Screens of the main menu and the logon | MAIN, PROMPT, UNKNOWN, MAINMENU, UNDERCON, LOGIN, PASSWORD, BADLOGIN, BADUSER, LOCKED, IDLEWARN, IDLEOUT, FBHINT, APO/APS/APC (prompt parts) | about 15 | stay in MAIN |
| Named sections of overlays (`#named`, `msg_which`) | MAIL* (17), ED* (16), EP* (11), EN*/EA* (account editor, ~20), PW* (6), `ZH*` help lines (8), `ZM*` (18), `ZC*` (6), CHAT*, CCCOL, AL* (area list) | about 110 | the command each belongs to |

NEWUSER holds the EU and EA table screens (`EUTAB`, `EUTAB8`, `EAUSER`, `EAUSER8`, `EAOWN`, `EAOWN8`). LOGOFF holds `[BYE]` (log off).

## The new module
`system/data/global/` with a `GLOBAL.MEN` (moved from MAIN) and a `MODULE.TXT` that holds the sections of the global commands:
HELP, HELPC, WHO, SURE/YES/NO, OLM*, ULIST/ULDET, DENIED, the EU/EA/PW screens and messages, the MAIL, ED, EP and chat sections, `ZH*`
and `ZC*`. `MAIN.MEN` and the menu/logon screens stay in MAIN. Boards override it like any module: `BOARD/GLOBAL/` or
`<board>/GLOBAL/` holds only what they change.

## What the core needs (the hard part)
Modules are fixed in the core. `MOD_COUNT` is 5 (TERMTYPE, MAIN, LOGOFF, CONSOLE, NEWUSER); LOGON is a sixth folder without a bundle.

| Change | Where | Bytes |
|---|---|---|
| a module name in the folder table (`scr_dirs`, 8 bytes each) | board.asm | +8 |
| `mod_first` entry | board.asm | +1 |
| `bund_ok`, `bund_llo`, `bund_lhi` grow with `MOD_COUNT` | board.asm | +3 |
| the module value of each moved screen in `mod_tab` | board.asm | 0 (data) |
| `cmd_load` reads `GLOBAL.MEN` from the GLOBAL folder, not MAIN's: `cl_read` needs the module as a parameter | ovl_init.asm | about +8 in INIT.OVL |
| the overlays' `msg_which` points at a screen of the GLOBAL module | each overlay | 0 |

Total about **12 core bytes** and about **8 INIT.OVL bytes**. Today the core has 5 bytes of headroom (2 on CI) and INIT.OVL has 7.
So the first step is freeing space: about 20 core bytes (for example the five zero-stores in `ea_table`, cold strings moved to the REU)
and a few INIT.OVL bytes (INIT can give up code to the core only if the core has room, so trim INIT itself).

## Compatibility
A board that customised MAIN's `MODULE.TXT` (the Golden Temple has 143 sections there, many styled) would lose every moved section: it
is looked up in GLOBAL now. Options:
1. `scripts/migrate_board.py` moves the sections and `GLOBAL.men` from `<board>/MAIN` to `<board>/GLOBAL` once (recommended).
2. Fall back: when GLOBAL's bundle lacks a section, try MAIN's board copy (costs core bytes and keeps two places for one thing).
Either way the version notes tell the sysop. Tests that seed `DATA/MAIN/GLOBAL.MEN` (cmdsim, cfgsim, boardsim) change their paths.

## Steps
0. Free core and INIT bytes (no behaviour change; tests as usual).
1. Add the module with an empty bundle; preload, F5 reload and `BOARD`/board override work for it (cfgsim, a new scenario).
2. Move `GLOBAL.MEN`; `cmd_load` reads it from the new folder; fall back to MAIN's for old boards for one release.
3. Point the moved screens at the module (`mod_tab`) and move their sections.
4. Move the overlays' named sections (`msg_which`) command by command: EP, then PW, EU/EA, mail, editor, chat.
5. `migrate_board.py` for existing boards; migrate the Golden Temple (a copy first).
6. Docs: `layout.md`, `design.md`, `areas.md`, manual chapters 5, 8, 12, 13; `release.py` zip; CI lists.

## Open questions for the owner
- Does the **registration** (NEWUSER) stay as it is? It is not a global command, so this plan leaves it.
- Do the EU/EA **table screens** move from NEWUSER to GLOBAL (this plan: yes, they are global commands)?
- Do `[BYE]` and the log-off question move together into GLOBAL (this plan: the question yes, `[BYE]` stays in LOGOFF, which is also shown at a hang-up)?
- The name: `GLOBAL` (folder `global`).
- Version notes: is a one-release fallback for old boards enough, or is a clean break fine (the board is not in production)?

## Status (2026-12-07, build 668)
- Step 0: `bd_tab` moved out of the core image to `$BEF4-$BFFF`; `CMD_END = $BE` (command tables end below `$BE00`). Core headroom 260 bytes after the module work.
- Steps 1-4: module 5 = GLOBAL (LOGON is 6, `MOD_COUNT` 6); `GLOBAL.MEN` is read from GLOBAL (`cl_bm` in INIT.OVL; **no fallback to MAIN**: a clean break, `scripts/migrate_global.py` moves a board's files);
  the screens HELP, HELPC, WHO, SURE/YES/NO, OLM*, ULIST/ULDET, DENIED, EA*, PW*, EUASK, EUTAB* are module 5; the sections of the editor, EP, mail, chat, account editor, EU, PW and the help lines (ZH*, ZC*) moved with them.
  The overlays set `MSG_DEF = SCR_DENIED` before `msg.inc` (REG.OVL too; BADLOGIN is MAIN's). `[ROW]` is in both MAIN and GLOBAL.
- Step 5: the Golden Temple (live PROD and the GoldenTempleBBS repo) is migrated with `migrate_global.py`.
- GLOBAL's shipped bundle is 8.5 KB of the 9,216-byte buffer: a board's own copy plus the shipped one must fit (a full styled copy does not: the shipped tail is cut).
- Left: manual chapters 5, 8, 12, 13, `layout.md`, `design.md`, `areas.md`, a boardsim scenario for the GLOBAL override, `release.py` check.
