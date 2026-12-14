# Folder layout

**Names:** there are two layers, **SYSTEM** (what ships) and the **board's own folder** (yours). `BOARD` is the name these documents use for the board's own folder; on a real board it is the folder named in its `BOARD=` line (for example `GOLDEN`, `stock` or `/SD/PROD`). (The program and its tests still call that folder `LOCAL` internally; it is the same thing.) A file there is read first, then the one in `SYSTEM`. There is no third layer, and each board has its own folder (the overlay window and `SYSTEM` are shared).

> **Several boards (2026-12-07):** `BOARD` is the folder of one board. A board's folder can be anywhere (`/SD/PROD`) and holds `BBS.CFG`, `DATA` (and `OVERLAYS`, see overlay.md); the system folder (`SYSDIR`) holds `SYSTEM`. Each board has its own `BOARD`-style folder and reads it before `SYSTEM`. See install.md (the machine file) and profiles-plan.md.

> **No MODULES, no DATA (2026-12-10):** there used to be `MODULES` (screens, menus, areas) and `DATA` (what the board writes). Everything is now directly in the board's folder and in `SYSTEM`. Run `python3 scripts/migrate_layout.py <the board's folder>` once to move an old board (it merges `MODULES`, `MODULES/AREAS`, `DATA` and `DATA/BASES` into the board's folder).

Everything below the board's folder (`/FLASH/U64BBS` by default, set in setup) is split by **who owns it**, so
an upgrade replaces what is shipped and never touches what is yours. Inside each owner, every feature is a
**module** with its own folder.

```
U64BBS/
  SYSTEM/          shipped. An upgrade replaces this folder.
    OVERLAYS/*.OVL   the board's own code (overlays), made for one build of the board
    PALETTE.TXT      the stock colours
    MAIN/ GLOBAL/ LOGON/ LOGOFF/ CONSOLE/ TERMTYPE/ NEWUSER/ EDITOR/ HELP/   the default screens and menus of each module
    PFILES/ GFILES/ BOARDS/                                                    the three areas: their menu (_BBS/INDEX.MEN)
  BOARD/           yours. Never shipped, never overwritten. Back up this folder.
    BBS.CFG          the board's settings
    OVERLAYS/*.OVL   your own overlay, if you have one (see below)
    PALETTE.TXT      your colours (optional)
    MAIN/ LOGON/ ... your versions of screens and menus
    PFILES/ GFILES/ BOARDS/   the three areas: _BBS/INDEX.LST (the entries, written by the area commands), _BBS/INDEX.MEN, _BBS/ENTRY.* (the art) (see "Areas, folders, bases" below)
      <FOLDER>/ <BASE>/         every folder (AL) and message base of the area is a folder of its own inside it: PFILES/GAMES, GFILES/ANSIANIM, BOARDS/GENERAL
      (2026-12-12: no FILES folder any more: the files of file entries and the programs of PFiles are directly in the area or folder, <AREA>/<NAME>/<NAME>.PF)
      <BASE>/_BBS/              the meta of a base (2026-12-11): BASE.INF, ITEMS and <shard>/IDX, the index; nothing a sysop would drop there
      <BASE>/<shard>/M*.TXT     the posts (the content), and in a file base the uploaded files directly in <BASE>/ under their own names
    <NAME>/<NAME>.PF          a PFile named in MAIN.MEN (the main menu is the one area with no folder of its own): its program and saved records (NAME.BIN)
    USERLIST.BIN                 the accounts
    USERS/<NNN>/              one folder for each account: SECQ.SEQ, MAIL/, the *.PTR files
    SOUNDS/PAGE/PAGE.SEQ      the paging tune
    LOG/YYYYMMDD.TXT          the daily log
    MAINT.CFG                 the nightly maintenance settings, made by the sysop; optional
```

**Names.** The board's own folder holds the areas (`PFILES GFILES BOARDS`) and what the board keeps for itself: `MAIN GLOBAL LOGON LOGOFF CONSOLE TERMTYPE NEWUSER EDITOR HELP USERS LOG SOUNDS OVERLAYS` (and the files `BBS.CFG`, `PALETTE.TXT`, `USERLIST.BIN`, `MAINT.CFG`). A folder, base or PFile of an area lives **inside that area's folder** (`PFILES/GAMES`, not `GAMES`), so its name only has to be unused in that area: the area editor refuses a name that is taken ("Name in use.", asked before the title) and a name made of anything but A-Z and 0-9 (typed letters are capitalised, 8 characters at most). `scripts/migrate_layout.py` moves an older board into this shape.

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

A file is looked up in `BOARD/<module>/` first and then in `SYSTEM/<module>/`. The first one found
is used. PFiles follow the same rule (`BOARD/<area>/NAME`, then `SYSTEM/<area>/NAME`, `<area>` being the area that lists it, see below). So:

- To change a shipped screen or menu, copy it from `SYSTEM/<module>` into the same module of `BOARD` and
  edit the copy.
- To add to a shipped one without copying it all: `BOARD/<module>/MODULE.TXT` (the same name as the shipped
  file) holds only the `[NAME]` sections you change or add; the rest still comes from the shipped one. And a `NAME.MEN` in `BOARD/MAIN` (`GLOBAL.MEN` in `BOARD/GLOBAL`) holds only the command lines you add, redefine or switch off (`off`)
  that win over those of `NAME.MEN` (see [design.md](design.md)).
- The lists `NAME.LST` (the entries of an area) belong to you: the area commands (`A`, `AL`, `AT`, `K`, `ML`,
  `X`) write them to `BOARD/MAIN/`. None ship: a new board starts with empty areas, and the first `A`
  creates the list.

Overlays follow the rule too: `BOARD/OVERLAYS/REG.OVL` replaces `SYSTEM/OVERLAYS/REG.OVL`. An overlay is made for one build of the
board, so one in `BOARD` that is not for the running build is skipped (the board says so on the console and in the
log) and the shipped one is used. Replace the overlays together with `U64BBS.PRG`.

## Areas, folders, bases and PFiles (2026-12-10)

Everything an area owns is inside its folder (since 2026-12-12 without a `FILES` folder: PFile programs and the files of file entries are directly in the area or folder):

```
BOARD/PFILES/                  the P-Files area            BOARD/GFILES/ and BOARD/BOARDS/ the same way
  _BBS/INDEX.MEN  INDEX.LST    its commands and its entries (2026-12-12: fixed names in the place's own _BBS folder; the area's name is in no file name)
  _BBS/ENTRY.ANS .P80 .P40 .ASC  optional art, shown when the caller enters it
  MINES/MINES.PF               the PFiles named in INDEX.LST (the area's own), each in a folder: program, NAME.BIN (its saved records), its data
  GAMES/                       a folder made with AL: _BBS/INDEX.LST, _BBS/ENTRY.*
    WOF/WOF.PF                 the PFiles named in GAMES/_BBS/INDEX.LST (and WOF1.PF ... the parts)
```

- **Creating a folder or base makes its path at once**, with its `.LST` (`AL`, `A` in Boards); entering an area or folder makes the directory and its `FILES` folder when they are missing (a base has no `FILES`). So the place for `.ANS`, `.P80`, `.P40` and `.ASC` files exists as soon as the entry does.
- **G-Files file entries** (`ITEM ... file NAME`) are read from the area or folder itself (the list and the art are in its `_BBS`).
- **A PFile is found in** `<area>/<NAME>/<NAME>.PF` or, when the list that names it is a folder of the area, `<area>/<folder>/<NAME>/<NAME>.PF` (the area's own first, then the folders in list order). The folder is remembered for each PFile (16 bytes a slot at `$8000` of REU bank 13) and every path the PFile uses starts from it: its store, `api_show`, `api_files`, its parts. A PFile of the main menu (MAIN.MEN) is directly in the board's folder. The area editor's `A` lists the program folders that can be added from the right `FILES` folder.
- The longest path is `PFILES/FOLDER88/FILES/NAME8888/SUBFOLDR` (35 characters, `SC_DIRMAX`).

## Upgrading and backing up

- **Upgrade:** replace `U64BBS.PRG` and `SYSTEM/`. Nothing else changes; `BOARD/` is not in a release.
- **Back up:** copy `BOARD/` (with several boards: every board's folder) and the machine file `/FLASH/CONFIG/U64BBS.CFG`. That is all the site's own data.
- **Share a PFile:** zip its `NAME/` folder (`BOARD/<area>/NAME/`). Its saved records, `NAME.BIN`, are in the same folder; leave that file out when you share.

## Deleting an account

`EA n`, then `D`, flags the account (its record stays so numbers never move) and deletes its files in `BOARD/USERS/NNN`: the mail, the profile and the security question, then the folders when they are empty.

## Profiles

The profile of an account is in its 256 byte record (REU bank 1 and `PROF/USERLIST.BIN`, version 2; `docs/userlist-plan.md`): bytes 0-63 the login record, 64-99 the **username** (the real name as `First.Last`, 35 characters, letters and dots), 100-126 where he is from, 127-153 the banner. No email. The REG overlay reads and writes them (`pr_load`/`pr_save`/`pr_set`; MENU.OVL fetches the banner for WHO), so they cost no RAM while a caller is online. **The banner is 26 characters at most**: typing stops there (`line_key`), the save cuts it (`eu_enter`), and WHO shows it on the line under the handle (v123-v126, with the line end and indent in v100-v103). `EU` edits from and banner for the caller himself (handle and username are read only); `EA n` shows them for any account and the sysop edits them there. v2 (real name) of a logged-on caller is the first 16 characters of his username, his handle when there is none (loaded at logon).

## Edit screens

`EU`, `EA n` and `AT n` (the area editor) look alike: a title, the items numbered ` 1) Label : value`, then "Enter the # of the item to change, or press ENTER to continue." and a `:` prompt. A number asks for the new value (Enter keeps it; the profile lines show their text after the colon, to edit in place: Name, From and Email are required, the Banner can be deleted; Handle is read only for `EU`), then the table comes back; Enter leaves. `EU` and `EA` use two columns for callers of 80 columns and one for 40 (the screens EUTAB, EUTAB8, EAUSER, EAUSER8 of the MAIN module). `EU` shows the caller's own Handle, Name, From, Email and Banner; `EA` adds Level, Password and Delete.
