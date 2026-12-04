# Installing Ultimate64 BBS

## What you need

- A C64 Ultimate (U64 or C64U).
- In the Ultimate's menu: **Command Interface** enabled, with its network target (the UCI registers
  are only mapped into I/O space when it is on).
- A **REU of 1 MB or more**, enabled. The board refuses to start without one.
- The [telnet relay](https://github.com/chrpai/relay) running where the C64U can reach it. The BBS
  dials out to it; callers connect to the relay.

## Install from the zip

A release is one zip, `U64BBS-<version>.zip`:

```
U64BBS.PRG
U64BBS/SYSTEM/MODULES/LOGOFF/MODULE.TXT
U64BBS/SYSTEM/MODULES/LOGON/LOGON.ASC
U64BBS/SYSTEM/MODULES/LOGON/WELCOME.ASC
U64BBS/SYSTEM/MODULES/MAIN/MODULE.TXT
U64BBS/SYSTEM/MODULES/CONSOLE/MODULE.TXT
U64BBS/SYSTEM/MODULES/TERMTYPE/MODULE.TXT
U64BBS/SYSTEM/MODULES/PFILES/PFADM/...  (the area editor)
U64BBS/SYSTEM/OVERLAYS/SETUP.OVL  (and the other overlays)
U64BBS/LOCAL/README.TXT
README.txt
```

1. Unzip it onto the Ultimate's flash (`/flash`) or SD card (`/sd`), for example to `/flash/U64BBS.PRG`
   and `/flash/U64BBS/SYSTEM/...`. Use any way to get files there: FTP, USB, the SD card in a PC.
   Upper case names are what a C64 file system expects; `tools/deploy.ps1` does that for you.
2. Run `U64BBS.PRG` from the Ultimate's file browser, or `LOAD"U64BBS",8,1` and `RUN`.
3. The first run has no settings file and opens the setup menu (below). Save, and the board starts.

The board creates `LOCAL` and `LOCAL/DATA` (the accounts, a folder of each account's profile, mail and security question in `DATA/USERS`, the PFiles' stores in `DATA/PFILES`, the daily log in `DATA/LOG`) by itself. See [layout.md](layout.md) for what each folder is for.

## Settings

The setup menu runs on the C64U's own screen (F3 while the board runs, or at the first start). It has six
items and saves them to `/FLASH/CONFIG/U64BBSCFG.SEQ`, always that path. The file is plain text, one
`KEY=value` line each, so it can be edited on a PC:

| Key | Setup item | Default |
| --- | --- | --- |
| `NAME` | BBS name | Ultimate64 BBS |
| `HOST` | Relay host | 192.168.1.2 |
| `PORT` | Relay port | 6400 |
| `BBSDIR` | BBS folder | /FLASH/U64BBS |

If the board lives on the SD card, set `BBSDIR` to
`/SD/U64BBS` (or wherever you unzipped the `U64BBS` folder). Saving restarts the link to the relay with the
new host and port. Setup (and F5 reload) wait until no caller is online.

## Quitting

RUN/STOP + RESTORE quits the board and returns to BASIC. RUN/STOP alone does nothing to the board (in a
local call it ends the call).

## Updating

Replace `U64BBS.PRG` and the `SYSTEM` folder with the ones of the new release. The settings
(`/FLASH/CONFIG`), the accounts and logs (`DATA`) and everything of yours (`LOCAL`) are not in the release and
stay as they are. F5 reloads the screens without restarting. Never edit files in `SYSTEM`: put your version in
`LOCAL/MODULES` (same module, same name), so an upgrade can overwrite `SYSTEM` safely.
