# Reference: files and folders

The program and the shipped files live in the system folder; the machine file is outside it; every board has a folder of its own
(this manual calls the folder of a single board `BOARD`).

```
/FLASH/CONFIG/U64BBS.CFG         the machine file (setup menu, F3): host settings and the list of boards; plain text, KEY=value
/FLASH/U64BBS.PRG                the board
/FLASH/U64BBS/                   the system folder (SYSDIR)
  SYSTEM/                        shipped: an upgrade replaces this folder; never edit it
    OVERLAYS/*.OVL               the board's own code, made for one build; shared by all boards
    PALETTE.TXT                  the stock colours (the palette roles)
    <MODULE>/                    the stock screens, menus and MODULE.TXT of each module (see below)
/SD/PROD/                        a board's folder: any path, one folder for each board
  BBS.CFG                        the board's own settings: NAME, VIA, TPORT, SPORT, COLOR
  PALETTE.TXT                    your colours (optional; used instead of the shipped one, as a whole)
  PROF/LASTCALL.BIN              the last callers: 10 records, written by the board (one list for each board)
  PROF/BBSLIST.LST               the board's BBS list: `L` shows it (the release ships no list: the sysop's own data; callers add to it, the sysop edits and deletes)
  PROF/FTN/IN/  PROF/FTN/OUT/    FidoNet packets: in (imported by `FTNIN` and the nightly run) and out (written by `NM` and by mail to a netmail address)
  FTN1.CFG .. FTN8.CFG           the networks of the board (F3, Networks row: one file each, up to eight)
  USERS/<NNN>/*.PTR              each caller's read pointers
  OVERLAYS/*.OVL                 (not yet: the overlays are shared by all boards)
  <MODULE>/                      your versions of screens, menus and MODULE.TXT (a MODULE.TXT holds only the sections you change)
  PFILES/ GFILES/ BOARDS/ UDBOARDS/ NEWS/ VOTING/   the areas; each has _BBS/INDEX.MEN (its commands), _BBS/INDEX.LST (its entries, written by the
                                 area commands), _BBS/ENTRY.* (optional art)
    <FOLDER>/ <BASE>/            a folder (AL) or a base (A) of the area is a folder of its own, with its own _BBS
    <NAME>/<NAME>.PF             a PFile of the area: its program, its saved records (NAME.BIN) and its data
    <BASE>/_BBS/                 the meta of a message base (BASE.INF, ITEMS, the index); its posts are <BASE>/<shard>/M*.TXT, the files of a
                                 file base are directly in <BASE>/
  USERLIST.BIN                   the accounts
  USERS/<NNN>/                   one folder per account: SECQ.SEQ, MAIL/
  SOUNDS/PAGE/PAGE.SEQ           the paging tune (each board has its own; a board without one plays a short bell)
  LOG/YYYYMMDD.TXT               the daily log
  MAINT.CFG                      nightly maintenance settings (optional, made by you)
```

Back up the machine file and every board's folder. An upgrade replaces `U64BBS.PRG` and `SYSTEM` and nothing else.

## Modules

A file is looked up in the board's folder first and then in `SYSTEM`. Every `MODULE.TXT` in the shipped files has a comment line above each
section that says what the section is (the board does not read comments; do not put any in your own copy).

| Module | Holds |
| --- | --- |
| `MAIN` | `MODULE.TXT` (the main prompt, the area prompt, the menu grid, the `?` lists, logon and idle messages, the line editor's messages `ED...`), `MAIN.MEN`, `MAIN.<ext>` (shown on arriving at the main menu) |
| `GLOBAL` | `GLOBAL.MEN` (the commands that work at every prompt), `MODULE.TXT` (the help lists, WHO, OLM, user lists, EU/EA/EP/PW, mail, chat, HIDE and MUF) |
| `BOARDS`, `UDBOARDS` | `MODULE.TXT` of the message bases (reading, posting, netmail) and of the file bases (transfers); the area's `_BBS/INDEX.MEN` |
| `AREAED` | `MODULE.TXT` of the area editor (`A`, `AL`, `AT`, `K`, `ML`, `X`) |
| `LOGON` | `LOGON.<ext>` (before the handle prompt), `WELCOME.<ext>` (after a logon) |
| `NEWUSER` | `MODULE.TXT` (sign-up and the security question), `NEWUSER.<ext>` (banner shown after a caller types `NEW`) |
| `LOGOFF`, `CONSOLE`, `TERMTYPE` | `MODULE.TXT` each (goodbye text, console messages, terminal detection notices: `[ANSI]`, `[ANSIM]` for an ANSI terminal that is a CTerm (SyncTERM) and so can play ANSI music, `[ASCII]`, `[CGFX]`) |
| `EDITOR` | `HELP.TXT`, the editor's help |
| `HELP` | the help topics (`<TOPIC>.TXT`), shown by `HELP <topic>` |
| `PFILES`, `GFILES` | the areas: the P-Files and G-Files lists, the installed P-Files |

`<ext>` is `ASC` (all callers), `ANS` (ANSI), `P80` and `P40` (PETSCII at 80 and 40 columns); the more specific file wins.

## Overlays

The board keeps its rarely used code in overlay files in `SYSTEM/OVERLAYS` (about 50 files named `NN-NAME.OVL`, NN the slot: chapter 9 lists them). Always install `U64BBS.PRG` and all overlays from the same release.

## Machine file keys (`/FLASH/CONFIG/U64BBS.CFG`)

| Key | Meaning |
| --- | --- |
| `SYSDIR` | the system folder |
| `PROFILE` | the folder of the first active board (a name without `/` is below the system folder) |
| `HOST`, `PORT` | the relay's address and port |
| `RELAY` | `Y` or `N` |
| `HOSTNAME` | the name of this Ultimate |
| `TELNET`, `SSH` | the menu ports of the relay |
| `BOARD=folder,flags` | one line for each board; flags `Y` active, `N` not active |

## Board file keys (`<board folder>/BBS.CFG`)

| Key | Meaning |
| --- | --- |
| `NAME` | the board's name |
| `VIA` | `M` through the relay's menu, `O` its own ports |
| `TPORT`, `SPORT` | its own telnet and SSH port |
| `COLOR` | 0 to 15: the board's colour on the console |

## Account files

A caller's username, where they are from and their banner are in their 256 byte record of `USERLIST.BIN`, not in a file. `SECQ.SEQ` holds the
security question and the salted hash of the answer; delete it and the account has no question. Deleting an account with
`EA` removes its folder's files; the account number is never reused.
