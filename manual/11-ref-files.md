# Reference: files and folders

The program and the shipped files live in the system folder; the machine file is outside it; every board has a folder of its own
(this manual calls the folder of a single board `BOARD`).

```
/FLASH/CONFIG/U64BBS.CFG         the machine file (setup menu, F3): host settings and the list of boards; plain text, KEY=value
/FLASH/U64BBS.PRG                the board
/FLASH/U64BBS/                   the system folder (SYSDIR)
  SYSTEM/                        shipped: an upgrade replaces this folder; never edit it
    OVERLAYS/*.OVL               the board's own code, made for one build; shared by all boards
    DATA/<MODULE>/            the stock screens, menus and MODULE.TXT of each module
  BOARD/                         the folder of a board that was upgraded or made with the default name
/SD/PROD/                        another board's folder: any path, one folder for each board
  BBS.CFG                        the board's own settings: NAME, VIA, TPORT, SPORT, COLOR
  OVERLAYS/*.OVL                 (an overlay of yours: only the first board's folder is read, the overlays are shared)
  DATA/<MODULE>/              the board's versions of screens, menus and MODULE.TXT; the lists the area commands write
  DATA/<AREA>/          one folder per area: _BBS/INDEX.MEN, _BBS/INDEX.LST, and the content itself (file entries, PFile folders)
  DATA/<AREA>/<NAME>/   the P-Files that area lists
  DATA/                          written by the board
    USERLIST.BIN                    the accounts
    USERS/<NNN>/                 one folder per account: PROFILE.TXT, SECQ.SEQ, MAIL/
    PFILES/<NAME>/<NAME>.BIN     a P-File's saved records
    SOUNDS/PAGE/PAGE.SEQ         the paging tune (each board has its own; a board without one plays a short bell)
    LOG/YYYYMMDD.TXT             the daily log
    MAINT.CFG                    nightly maintenance settings (optional, made by you)
```

Back up the machine file and every board's folder. An upgrade replaces `U64BBS.PRG` and `SYSTEM` and nothing else.

## Modules

| Module | Holds |
| --- | --- |
| `MAIN` | `MODULE.TXT` (the main menu, prompts, logon and idle messages), `MAIN.MEN`, `MAIN.<ext>` (shown on arriving at the main menu) |
| `GLOBAL` | `GLOBAL.MEN` (the commands that work at every prompt), `MODULE.TXT` (the help lists, WHO, OLM, user lists, EU/EA/EP/PW, mail, chat and the editor messages) |
| `LOGON` | `LOGON.<ext>` (before the handle prompt), `WELCOME.<ext>` (after a logon) |
| `NEWUSER` | `MODULE.TXT` (sign-up and the security question), `NEWUSER.<ext>` (banner shown after a caller types `NEW`) |
| `LOGOFF`, `CONSOLE`, `TERMTYPE` | `MODULE.TXT` each (goodbye text, console messages, terminal detection notices) |
| `EDITOR` | `HELP.TXT`, the editor's help |
| `PFILES` | `PFILES.MEN` (the P-Files area), the installed P-Files; the area editor is built in (AREAED.OVL) |

`<ext>` is `ASC` (all callers), `ANS` (ANSI), `P80` and `P40` (PETSCII at 80 and 40 columns); the more specific file wins.

## Overlays

The board keeps its rarely used code in overlay files in `SYSTEM/OVERLAYS` (`SETUP`, `SHA`, `USERS`, `INIT`, `REG`, `TALK`, `ED`,
`MAIL`, `ED2`, `ED3`, `EP`, `CC`, `MAINT`, `MENU`, `BOARDS`, `BEDIT`, `VISED`). Always install `U64BBS.PRG` and all overlays from the same release.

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

`PROFILE.TXT` has four lines: where the caller is from, their banner, their real name, their email. `SECQ.SEQ` holds the
security question and the salted hash of the answer; delete it and the account has no question. Deleting an account with
`EA` removes its folder's files; the account number is never reused.
