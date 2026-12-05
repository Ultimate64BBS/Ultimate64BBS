# Installing Ultimate64 BBS

## What you need

- A Commodore 64 Ultimate (C64U), firmware 1.2.1 (the version it is promised to work with; others are not tested).
- In the Ultimate's menu: **Command Interface** enabled, with its network target (the UCI registers
  are only mapped into I/O space when it is on).
- A **REU of 1 MB or more**, enabled (1 MB is needed for DMA file transfers; set the full 16 MB). The board refuses to start without one.
- The [telnet relay](https://github.com/chrpai/relay) running where the C64U can reach it. The BBS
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
U64BBS/SYSTEM/MODULES/MAIN/MODULE.TXT, MAIN.MEN, GLOBAL.MEN
U64BBS/SYSTEM/MODULES/NEWUSER/MODULE.TXT, NEWUSER.ASC
U64BBS/SYSTEM/MODULES/PFILES/PFILES.MEN
U64BBS/SYSTEM/MODULES/PFILES/PFADM/PFADM.PF, PFILE.INF  (the area editor)
U64BBS/SYSTEM/MODULES/TERMTYPE/MODULE.TXT
U64BBS/SYSTEM/OVERLAYS/*.OVL  (SETUP, SHA, USERS, INIT, REG, TALK, ED, MAIL, ED2, ED3, ED4, CC, MAINT, MENU, SOUND)
```

1. Unzip it onto the Ultimate's flash (`/flash`) or SD card (`/sd`), for example to `/flash/U64BBS.PRG`
   and `/flash/U64BBS/SYSTEM/...`. Use any way to get files there: FTP, USB, the SD card in a PC.
   Upper case names are what a C64 file system expects; `tools/deploy.ps1` does that for you.
2. Run `U64BBS.PRG` from the Ultimate's file browser, or `LOAD"U64BBS",8,1` and `RUN`.
3. The first run has no settings file and opens the setup menu (below). Save, and the board starts.

The board creates `LOCAL` and `LOCAL/DATA` (the accounts, a folder of each account's profile, mail and security question in `DATA/USERS`, the PFiles' stores in `DATA/PFILES`, the daily log in `DATA/LOG`) by itself. See [layout.md](layout.md) for what each folder is for.

## Settings

The setup menu runs on the C64U's own screen (F3 while the board runs, or at the first start). It has five
items and saves them to `/FLASH/CONFIG/U64BBSCFG.SEQ`, always that path. The file is plain text, one
`KEY=value` line each, so it can be edited on a PC:

| Key | Setup item | Default |
| --- | --- | --- |
| `NAME` | BBS name | Ultimate64 BBS |
| `HOST` | Relay host | 192.168.1.2 |
| `PORT` | Relay port | 6400 |
| `BBSDIR` | BBS folder | /FLASH/U64BBS |
| `LOCAL` | Use LOCAL (Y, N or P) | Y |

If the board lives on the SD card, set `BBSDIR` to
`/SD/U64BBS` (or wherever you unzipped the `U64BBS` folder). Saving restarts the link to the relay with the
new host and port. Setup waits until no caller is online; F5 with callers online reloads the override screens and PFiles live (see [local.md](local.md) for `LOCAL`).

## Quitting

RUN/STOP + RESTORE quits the board and returns to BASIC. RUN/STOP alone does nothing to the board (in a
local call it ends the call).

## Updating

Replace `U64BBS.PRG` and the `SYSTEM` folder with the ones of the new release. The settings
(`/FLASH/CONFIG`), the accounts and logs (`DATA`) and everything of yours (`LOCAL`) are not in the release and
stay as they are. F5 reloads the screens without restarting. Never edit files in `SYSTEM`: put your version in
`LOCAL/MODULES` (same module, same name), so an upgrade can overwrite `SYSTEM` safely.
