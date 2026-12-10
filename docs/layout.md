# Folder layout

**Names:** there are two layers, **SYSTEM** (what ships) and the **board's own folder** (yours). `BOARD` is the name these documents use for the board's own folder; on a real board it is the folder named in its `BOARD=` line (for example `GOLDEN`, `stock` or `/SD/PROD`). (The program and its tests still call that folder `LOCAL` internally; it is the same thing.) A file there is read first, then the one in `SYSTEM`. There is no third layer, and each board has its own folder (the overlay window and `SYSTEM` are shared).

> **Several boards (2026-12-07):** `BOARD` is the folder of one board. A board's folder can be anywhere (`/SD/PROD`) and holds `BBS.CFG`, `DATA` (and `OVERLAYS`, see overlay.md); the system folder (`SYSDIR`) holds `SYSTEM`. Each board has its own `BOARD`-style folder and reads it before `SYSTEM`. See install.md (the machine file) and profiles-plan.md.

> **One DATA folder (2026-12-10):** there used to be `MODULES` (screens, menus, areas) and `DATA` (what the board writes). They are one folder now, `DATA`, in `SYSTEM` and in the board's folder. Run `python3 scripts/migrate_layout.py <the board's folder>` once to move an old board (it merges `MODULES`, `MODULES/AREAS` and `DATA/BASES` into `DATA`).

Everything below the board's folder (`/FLASH/U64BBS` by default, set in setup) is split by **who owns it**, so
an upgrade replaces what is shipped and never touches what is yours. Inside each owner, every feature is a
**module** with its own folder.

```
U64BBS/
  SYSTEM/          shipped. An upgrade replaces this folder.
    OVERLAYS/*.OVL   the board's own code (overlays), made for one build of the board
    DATA/
      PALETTE.TXT      the stock colours
      MAIN/ GLOBAL/ LOGON/ LOGOFF/ CONSOLE/ TERMTYPE/ NEWUSER/ EDITOR/ HELP/   the default screens and menus of each module
      PFILES/ GFILES/ BOARDS/                                                    the three areas: their menu (NAME.MEN)
  BOARD/           yours. Never shipped, never overwritten. Back up this folder.
    BBS.CFG          the board's settings
    OVERLAYS/*.OVL   your own overlay, if you have one (see below)
    DATA/
      PALETTE.TXT      your colours (optional)
      MAIN/ LOGON/ ...  your versions of screens and menus
      PFILES/ GFILES/ BOARDS/   the three areas: NAME.LST (the entries, written by the area commands), NAME.MEN, art
      GAMES/ TOOLS/ ...         every folder you made with AL, and every message base: a folder of its own (see below)
      PFILES/<NAME>/            a PFile's program (NAME.PF) and its saved records (NAME.BIN)
      <BASE>/                   a message base: BASE.INF, ITEMS, <hex>/IDX and M<hex>.TXT
      USERS.SEQ                 the accounts
      USERS/<NNN>/              one folder for each account: PROFILE.TXT, SECQ.SEQ, MAIL/, the *.PTR files
      SOUNDS/PAGE/PAGE.SEQ      the paging tune
      LOG/YYYYMMDD.TXT          the daily log
      MAINT.CFG                 the nightly maintenance settings, made by the sysop; optional
```

**Names are used once.** Every folder, base and PFile folder of a board lives directly in `DATA`, so its name must be used only once on the
board and must not be one of the names the board keeps for itself: `MAIN GLOBAL LOGON LOGOFF CONSOLE TERMTYPE NEWUSER EDITOR HELP USERS LOG SOUNDS`.
(PFiles are the exception: a PFile's program folder is inside the folder of the area that lists it.)

`LOGON/` holds the two plain screens that are not part of a `MODULE.TXT`: `LOGON.xxx` (before the user name prompt) and
`WELCOME.xxx` (after a logon, the console's F7/F8 logon and a new user's registration, before the main menu). Each
comes as `.ASC` (all callers), `.ANS` (ANSI), `.P40` and `.P80` (PETSCII, 40 and 80 columns); the more specific one wins.
A missing `WELCOME` is skipped.
`MAIN/` may hold a `MAIN.xxx` (same extensions, or a `[MAIN]` section in `MODULE.TXT`): it is shown when the caller
arrives at the main menu, before the prompt: after the logon (after `WELCOME`), and when he comes back to it from a PFile
or from an area. Not after an empty line, and not after a command that stays at the menu (`WHO`, `?`, ...). Missing: skipped.

Words: an **overlay** is board code tied to one build (`.OVL`); a **PFile** is a program that runs on the board
through its API (`.PF`), shipped or installed by you; a **module** is a feature with a folder of its own (screens,
menus, PFiles). New features (G-files, mail, the user list) become new modules next to the existing ones.

## One rule

A file is looked up in `BOARD/DATA/<module>/` first and then in `SYSTEM/DATA/<module>/`. The first one found
is used. PFiles follow the same rule (`BOARD/DATA/<area>/NAME`, then `SYSTEM/DATA/<area>/NAME`, `<area>` being the area that lists it). So:

- To change a shipped screen or menu, copy it from `SYSTEM/DATA/<module>` into the same module of `BOARD` and
  edit the copy.
- To add to a shipped one without copying it all: `BOARD/DATA/<module>/MODULE.TXT` (the same name as the shipped
  file) holds only the `[NAME]` sections you change or add; the rest still comes from the shipped one. And a `NAME.MEN` in `BOARD/DATA/MAIN` (`GLOBAL.MEN` in `BOARD/DATA/GLOBAL`) holds only the command lines you add, redefine or switch off (`off`)
  that win over those of `NAME.MEN` (see [design.md](design.md)).
- The lists `NAME.LST` (the entries of an area) belong to you: the area commands (`A`, `AL`, `AT`, `K`, `ML`,
  `X`) write them to `BOARD/DATA/MAIN/`. None ship: a new board starts with empty areas, and the first `A`
  creates the list.

Overlays follow the rule too: `BOARD/OVERLAYS/REG.OVL` replaces `SYSTEM/OVERLAYS/REG.OVL`. An overlay is made for one build of the
board, so one in `BOARD` that is not for the running build is skipped (the board says so on the console and in the
log) and the shipped one is used. Replace the overlays together with `U64BBS.PRG`.

## Upgrading and backing up

- **Upgrade:** replace `U64BBS.PRG` and `SYSTEM/`. Nothing else changes; `BOARD/` is not in a release.
- **Back up:** copy `BOARD/` (with several boards: every board's folder) and the machine file `/FLASH/CONFIG/U64BBS.CFG`. That is all the site's own data.
- **Share a PFile:** zip its `BOARD/DATA/<area>/NAME/` folder. Its saved records are in
  `BOARD/DATA/PFILES/NAME/NAME.BIN`, which stays with your board.

## Deleting an account

`EA n`, then `D`, flags the account (its record stays so numbers never move) and deletes its files in `BOARD/DATA/USERS/NNN`: the mail, the profile and the security question, then the folders when they are empty.

## Profiles

`BOARD/DATA/USERS/NNN/PROFILE.TXT` (NNN = the account number, three digits) holds four CRLF lines: where he is from, his banner, his real name, his email. The REG overlay reads and writes them (MENU.OVL also reads line 2 for WHO), so they cost no RAM while a caller is online. **The banner is 26 characters at most**: typing stops there (`line_key`), the save cuts it (`eu_enter`), and WHO shows it on the line under the handle (v123-v126, with the line end and indent in v100-v103). `EU` edits all four for the caller himself; `EA n` shows the four of any account (rows 4-7) and the sysop edits them there. v2 (real name) of a logged-on caller is the first 16 characters of his real name, his handle when there is none (loaded at logon, refreshed when he changes it with `EU`).

## Edit screens

`EU`, `EA n` and `AT n` (the area editor) look alike: a title, the items numbered ` 1) Label : value`, then "Enter the # of the item to change, or press ENTER to continue." and a `:` prompt. A number asks for the new value (Enter keeps it; the profile lines show their text after the colon, to edit in place: Name, From and Email are required, the Banner can be deleted; Handle is read only for `EU`), then the table comes back; Enter leaves. `EU` and `EA` use two columns for callers of 80 columns and one for 40 (the screens EUTAB, EUTAB8, EAUSER, EAUSER8 of the MAIN module). `EU` shows the caller's own Handle, Name, From, Email and Banner; `EA` adds Level, Password and Delete.
