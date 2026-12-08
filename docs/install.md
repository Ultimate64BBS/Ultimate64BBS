# Installing Ultimate64 BBS

## What you need

- A Commodore 64 Ultimate (C64U), firmware 1.2.1 (the version it is promised to work with; others are not tested).
- In the Ultimate's menu: **Command Interface** enabled, with its network target (the UCI registers
  are only mapped into I/O space when it is on).
- A **REU of 1 MB or more**, enabled (1 MB is needed for DMA file transfers; set the full 16 MB). The board refuses to start without one.
- The [telnet relay](https://github.com/Ultimate64BBS/Ultimate64BBSRelay) running where the C64U can reach it. The BBS
  dials out to it; callers connect to the relay.

## Install from the zip

A release is one zip, `U64BBS-<version>.zip`:

```
U64BBS.PRG
U64BBS/SYSTEM/MODULES/CONSOLE/MODULE.TXT
U64BBS/SYSTEM/MODULES/EDITOR/HELP.TXT
U64BBS/SYSTEM/MODULES/LOGOFF/MODULE.TXT
U64BBS/SYSTEM/MODULES/LOGON/LOGON.ASC
U64BBS/SYSTEM/MODULES/LOGON/WELCOME.ASC
U64BBS/SYSTEM/MODULES/MAIN/MODULE.TXT, MAIN.MEN
U64BBS/SYSTEM/MODULES/GLOBAL/MODULE.TXT, GLOBAL.MEN
U64BBS/SYSTEM/MODULES/NEWUSER/MODULE.TXT, NEWUSER.ASC
U64BBS/SYSTEM/MODULES/PFILES/PFILES.MEN
U64BBS/SYSTEM/MODULES/PFILES/PFADM/PFADM.PF, PFILE.INF  (the area editor)
U64BBS/SYSTEM/MODULES/TERMTYPE/MODULE.TXT
U64BBS/SYSTEM/OVERLAYS/*.OVL  (SETUP, SHA, USERS, INIT, REG, TALK, ED, MAIL, ED2, ED3, ED4, CC, MAINT, MENU, BOARDS, BEDIT)
```

1. Unzip it onto the Ultimate's flash (`/flash`) or SD card (`/sd`), for example to `/flash/U64BBS.PRG`
   and `/flash/U64BBS/SYSTEM/...`. Use any way to get files there: FTP, USB, the SD card in a PC.
   Upper case names are what a C64 file system expects; `tools/deploy.ps1` does that for you.
2. Run `U64BBS.PRG` from the Ultimate's file browser, or `LOAD"U64BBS",8,1` and `RUN`.
3. The first run has no machine file and opens the setup menu (below). Set the host, add a board, choose RUN, and the board starts (after the boot countdown, 5 seconds by default; Enter starts at once, Space pauses).

Each board creates its `DATA` folder in its own folder (`LOCAL/DATA` for the default `LOCAL`: the accounts, a folder of each account's profile, mail and security question in `DATA/USERS`, the PFiles' stores in `DATA/PFILES`, the daily log in `DATA/LOG`) by itself. See [layout.md](layout.md) for what each folder is for.

## Settings

There are two kinds of settings file. Both are plain text, one `KEY=value` line each, so they can be edited on a PC. F3 (the
setup menu) writes them; every change is saved at once.

**The machine file** `/FLASH/CONFIG/U64BBS.CFG` (always that path, under 255 bytes) holds the host settings and the list of
boards:

| Key | Meaning | Default |
| --- | --- | --- |
| `SYSDIR` | the system folder (holds `SYSTEM`) | the folder the board was found in, `/FLASH/U64BBS` |
| `PROFILE` | the default board's folder (the console starts on it). A name without `/` is below `SYSDIR` | |
| `HOST` | relay host | 192.168.1.2 |
| `PORT` | relay port | 6400 |
| `RELAY` | `Y` or `N`: dial the relay (N: a sysop-only board) | N |
| `HOSTNAME` | name of this Ultimate, sent to the relay | Ultimate64 |
| `TELNET`, `SSH` | the menu ports of the relay (the board chooser) | |
| `BOARD=folder,flags` | one line for each board, in list order (at most 4). Flags: `Y` active, `N` not, `D` default (`YD`) | |

**A board's `BBS.CFG`** (in the board's folder) holds `NAME` (the BBS name), `VIA` (`M` the relay's menu, `O` its own ports),
`TPORT` and `SPORT` (its own telnet and SSH ports) and `COLOR` (0-15, a C64 colour: the board's colour on the console).
A missing key takes its default; a missing file starts the board with the defaults.

Example, two boards (the Golden Temple on the SD card and a stock board):

```
SYSDIR=/FLASH/U64BBS
PROFILE=/SD/PROD
HOST=192.168.1.2
PORT=6400
RELAY=Y
HOSTNAME=Ultimate64
BOARD=/SD/PROD,YD
BOARD=/SD/STOCK,Y
```

An older board has `/FLASH/CONFIG/U64BBSCFG.SEQ` (`NAME`, `HOST`, `PORT`, `BBSDIR`, `LOCAL`): the first start reads it once
and writes the machine file and the board's `BBS.CFG`. `BBSDIR` becomes `SYSDIR`, and `LOCAL=Y` becomes a board with the
folder `LOCAL`; the `LOCAL=Y/N/P` switch is gone.

### Adding a board in F3

F3 opens the host and boards screen: Name, System folder and IP-Relay of the host, then the list of boards, **ADD A BOARD**
and **RUN**. The add screen asks for the Folder first (the folder is checked: not the system folder, not another board's
folder, not inside one; if it is not there the screen offers to create it), then BBS name, Color 0-15, Default, IP-Relay and
Active last; an existing `BBS.CFG` in the folder fills the fields in. A board's editor has the same rows plus Remove, and both
have a BACK row. Keys: cursor and Enter, or the key letter shown; the left arrow or RUN/STOP leaves. The default may be
inactive or removed (removing drops the entry, never the folder). RUN needs one active board, otherwise the boot stays in F3.
Setup waits until no caller is online, and the board list takes effect at the next start.

More boards: [profiles-plan.md](profiles-plan.md) (design and what is built) and the sysop manual, chapter *Running several
boards*. **REU:** every board uses banks 16 x its list position higher: 2 MB serves two boards, 4 MB four (the size is not
checked yet); set the full 16 MB.

## Quitting

RUN/STOP + RESTORE quits the board and returns to BASIC. RUN/STOP alone does nothing to the board (in a
local call it ends the call).

## Updating

Replace `U64BBS.PRG` and the `SYSTEM` folder with the ones of the new release. The machine file
(`/FLASH/CONFIG`), the accounts and logs (`DATA`) and everything of yours (`LOCAL`) are not in the release and
stay as they are. F5 reloads the screens without restarting. Never edit files in `SYSTEM`: put your version in
`LOCAL/MODULES` (same module, same name), so an upgrade can overwrite `SYSTEM` safely.
