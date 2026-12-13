# Configuration

There are three places to configure the board: the **setup menu** (the host and its boards), the files in the **board's folder**
(`BOARD` on a board with one folder; what callers see), and the **maintenance settings** file.

## The setup menu (F3)

The setup menu runs on the Ultimate's own screen. It opens at the first start (when there is no machine file yet), and with
**F3** while the board runs (setup waits until no caller is online). It is moved with the cursor keys: Enter acts on the
row, the left arrow or RUN/STOP goes back, and every change is saved at once.

The first screen has two parts:

- **HOST**: the settings of this Ultimate, shared by all boards: the **Name** of the host, the **System folder** (the folder
  that holds `SYSTEM`), and the **IP-Relay** screen (Enabled, the relay's host name or address, its registration port 6400
  and the menu ports, with a Test button and the state of the link).
- **BOARDS**: the list of boards, with **ADD A BOARD** and **RUN**. Choosing a board opens its editor (name, colour,
  folder, its own relay settings, active). See the chapter *Running several boards*.

The host settings are saved in the machine file `/FLASH/CONFIG/U64BBS.CFG` (always that path); each board's own settings
are saved in `BBS.CFG` in the board's folder. Both are plain text, one `KEY=value` line each, so you can also edit them
on a PC.

| Key | Where | Setup item | Default | Meaning |
| --- | --- | --- | --- | --- |
| `SYSDIR` | machine file | System folder | where the board was found, `/FLASH/U64BBS` | The folder that holds `SYSTEM` (overlays and shipped modules). If the board lives on the SD card, use `/SD/U64BBS` (or wherever you unzipped the `U64BBS` folder) |
| `PROFILE` | machine file | (written by F3) | | The folder of the first active board. A name without a leading `/` is a folder below the system folder |
| `BOARD` | machine file | the list of boards | | One line `BOARD=folder,flags` for each board: `Y` active, `N` not active (an old `D` after the `Y` is ignored) |
| `HOST` | machine file | IP-Relay: host | 192.168.1.2 | The address of the machine running the relay |
| `PORT` | machine file | IP-Relay: registration port | 6400 | The relay's port for the board |
| `RELAY` | machine file | IP-Relay: Enabled | N | `Y`: the board dials the relay. `N`: a sysop-only board (console and local calls) |
| `HOSTNAME` | machine file | Name | Ultimate64 | The name of this Ultimate (sent to the relay) |
| `CLICK` | machine file | Disk clicks | 1 | 1: the Ultimate ticks like a disk drive now and then when the board reads or writes files; 0: silent. F3 host screen, row Disk clicks |
| `TELNET`, `SSH` | machine file | IP-Relay: menu ports | | The ports of the relay's board menu |
| `NAME` | `BBS.CFG` | BBS name | | The name of the board, shown on screens |
| `COLOR` | `BBS.CFG` | Color (0-15) | | The board's colour on the console (a C64 colour number) |
| `VIA`, `TPORT`, `SPORT` | `BBS.CFG` | the board's IP-Relay screen | M | How callers reach the board: through the relay's menu (`M`) or on its own telnet and SSH ports (`O`) |

Saving restarts the link to the relay with the new host and port. The file must stay under 255 bytes.

An older board (before the machine file existed) has `/FLASH/CONFIG/U64BBSCFG.SEQ`: the first start reads it once and writes
the new files. The old `Use BOARD (Y, N or P)` setting is gone; the folder of your files is simply the board's folder
(`BOARD` below the system folder on a board that was upgraded).

## Making the board your own: BOARD

Everything the sysop changes lives in the board's own folder, called `BOARD` in this manual (on a board with its own folder
such as `/SD/PROD` read `BOARD` as that folder); `SYSTEM` holds what ships. A file in `BOARD` hides the file of the same name
in `SYSTEM`. With several boards each board has its own `BOARD`, so one board can look different from another:

| What | Put it in | Instead of |
| --- | --- | --- |
| Screens (`NAME.ANS`, `.P80`, `.P40`, `.ASC`) | `BOARD/<module>/` | `SYSTEM/<module>/` |
| Text and prompts (sections of `MODULE.TXT`) | `BOARD/<module>/MODULE.TXT`, found first, section by section | the shipped `MODULE.TXT` |
| Command lists (`MAIN.MEN`; `GLOBAL.MEN`) | `BOARD/MAIN/`; `BOARD/GLOBAL/` (only your lines: add a command, redefine one, or switch a shipped one off with `off`) | the shipped lists |
| An area's commands, entries and art (`INDEX.MEN`, `INDEX.LST`, `ENTRY.ANS` `.P80` `.P40` `.ASC`) | `BOARD/<AREA>/_BBS/` (`PFILES`, `GFILES`, `BOARDS`, `UDBOARDS`) | `SYSTEM/<AREA>/_BBS/` |
| Colours (the 16 palette roles, letters `g` to `v`) | `BOARD/PALETTE.TXT` | `SYSTEM/PALETTE.TXT` |
| PFiles (games and tools) | `BOARD/<AREA>/<NAME>/` | `SYSTEM/<AREA>/<NAME>/` |

`BOARD` (accounts, logs, mail, stores) is the board's data, not an override: it is always used. **Back up `BOARD` (every
board's folder) and `/FLASH/CONFIG`** and you have your whole board.

The shipped screens are plain text with a few control codes. `^Y` (byte 0x19) starts a command such as a colour (`^Yc6` is
cyan) and `^Q` (byte 0x11) starts a variable (`^Qv1}` is the caller's handle). Edit them with any text editor that keeps
control bytes. Customising screens, menus, colours and area banners is covered in a later chapter.

## The command lists

Each command is one line of a `.MEN` file: `names  level  action  operand`. The levels are 0 new, 1 user, 2 assistant
sysop and 3 sysop. For example, in `GLOBAL.MEN`:

```
NIGHT        3  entry NIGHT
WOF          1  pfile WOF
```

A `BOARD` copy needs only your lines. A name you list replaces the shipped command of that name; `HI  0  off` switches a
shipped command off; a new name adds a command.

## Maintenance settings

The nightly maintenance reads `BOARD/MAINT.CFG` (optional; without it the defaults apply):

```
HOUR=4          the hour (0-23) the run starts; default 4
LOGDAYS=30      log files older than this many days are deleted; default 30, at least 7
```
