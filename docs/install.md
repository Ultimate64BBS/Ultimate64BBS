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
U64BBS/SYSTEXT/LOGOFF/CACHED.ASC
U64BBS/SYSTEXT/LOGON/LOGON.ASC
U64BBS/SYSTEXT/MENU/CACHED.ASC
U64BBS/SYSTEXT/STATUS/CACHED.ASC
U64BBS/SYSTEXT/TERMINAL/CACHED.ASC
README.txt
```

1. Unzip it onto the Ultimate's flash (`/flash`) or SD card (`/sd`), for example to `/flash/U64BBS.PRG`
   and `/flash/U64BBS/SYSTEXT/...`. Use any way to get files there: FTP, USB, the SD card in a PC.
   Upper case names are what a C64 file system expects; `tools/deploy.ps1` does that for you.
2. Run `U64BBS.PRG` from the Ultimate's file browser, or `LOAD"U64BBS",8,1` and `RUN`.
3. The first run has no settings file and opens the setup menu (below). Save, and the board starts.

The board creates `SYSDATA` (the accounts) and `LOG` (the daily log) in its folder by itself.

## Settings

The setup menu runs on the C64U's own screen (F3 or C while the board runs, or at the first start). It has six
items and saves them to `/FLASH/CONFIG/U64BBSCFG.SEQ`, always that path. The file is plain text, one
`KEY=value` line each, so it can be edited on a PC:

| Key | Setup item | Default |
| --- | --- | --- |
| `NAME` | BBS name | Ultimate64 BBS |
| `HOST` | Relay host | 192.168.1.2 |
| `PORT` | Relay port | 6400 |
| `IDLEWRN` | Idle warning, minutes | 5 |
| `IDLEOUT` | Idle log off, minutes | 6 |
| `BBSDIR` | BBS folder | /FLASH/U64BBS |

`0` for the idle times switches them off. If the board lives on the SD card, set `BBSDIR` to
`/SD/U64BBS` (or wherever you unzipped the `U64BBS` folder). Saving restarts the link to the relay with the
new host and port. Setup (and F5 reload) wait until no caller is online.

## Autostart (optional)

The board needs nothing from BASIC or the KERNAL once it runs, but something has to load it at power-on.
The author uses a patched HyperKernal ROM (not part of this repository) whose boot screen reads
"ULTIMATE64 BBS AUTOSTART" and, after a short countdown, loads a program by name from device 8:

- In the ROM image the file name sits at `$FC31` (copied to `$02DE`; this board uses `U64BBS`) and the
  length of the name is the byte after `A9` at `$FC15` (6 for `U64BBS`).
- Device 8 has to be the SoftIEC drive: in the Ultimate's Drive settings, enable the **IEC Drive** on bus 8
  (not "UCI only") and make its partition 1 the flash root, so `U64BBS.PRG` in `/flash` is `U64BBS` on
  device 8.
- Any other way to run a PRG at start-up (an Ultimate menu autostart, a cartridge or a disk) works as well.

## Quitting

RUN/STOP + RESTORE quits the board and returns to BASIC. RUN/STOP alone does nothing to the board (in a
local call it ends the call).

## Updating

Replace `U64BBS.PRG`. The settings (`/FLASH/CONFIG`), the accounts (`SYSDATA`) and your edited screens
stay as they are, so when you unzip a new release over an old one, leave your own `SYSTEXT` files alone
or merge them (F5 reloads the screens without restarting).
