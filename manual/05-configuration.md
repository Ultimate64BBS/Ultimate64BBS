# Configuration

There are three places to configure the board: the **setup menu** (settings of the board itself), the files in **`LOCAL`**
(what callers see), and the **maintenance settings** file.

## The setup menu

The setup menu runs on the Ultimate's own screen. It opens at the first start, and with **F3** while the board runs (setup
waits until no caller is online). It has five items and saves them to `/FLASH/CONFIG/U64BBSCFG.SEQ` (always that path).
The file is plain text, one `KEY=value` line each, so you can also edit it on a PC.

| Key | Setup item | Default | Meaning |
| --- | --- | --- | --- |
| `NAME` | BBS name | Ultimate64 BBS | The name of the board, shown on screens. |
| `HOST` | Relay host | 192.168.1.2 | The address of the machine running the relay. |
| `PORT` | Relay port | 6400 | The relay's port for the board. |
| `BBSDIR` | BBS folder | /FLASH/U64BBS | The folder that holds `SYSTEM` and `LOCAL`. If the board lives on the SD card, use `/SD/U64BBS` (or wherever you unzipped the `U64BBS` folder). |
| `LOCAL` | Use LOCAL (Y, N or P) | Y | `Y`: everything in `LOCAL` is used. `N`: a stock board (the board ignores `LOCAL`; useful to see how it looks as shipped). `P`: the stock look, but your PFiles, command lists, overlays and the PFILES module's own files come from `LOCAL`. |

Saving restarts the link to the relay with the new host and port. A change to `LOCAL` needs a restart of the board.

## Making the board your own: LOCAL

Everything the sysop changes lives in `LOCAL`; `SYSTEM` holds what ships. A file in `LOCAL` hides the file of the same name
in `SYSTEM`:

| What | Put it in | Instead of |
| --- | --- | --- |
| Screens (`NAME.ANS`, `.P80`, `.P40`, `.ASC`) | `LOCAL/MODULES/<module>/` | `SYSTEM/MODULES/<module>/` |
| Text and prompts (sections of `MODULE.TXT`) | `LOCAL/MODULES/<module>/MODULE.TXT`, found first, section by section | the shipped `MODULE.TXT` |
| Command lists (`MAIN.MEN`, `GLOBAL.MEN`) | `LOCAL/MODULES/MAIN/` (only your lines: add a command, redefine one, or switch a shipped one off with `off`) | the shipped lists |
| PFiles (games and tools) | `LOCAL/MODULES/PFILES/<NAME>/` | `SYSTEM/MODULES/PFILES/<NAME>/` |

`LOCAL/DATA` (accounts, logs, mail, stores) is the board's data, not an override: it is always used. **Back up `LOCAL` and
`/FLASH/CONFIG`** and you have your whole board.

The shipped screens are plain text with a few control codes. `^Y` (byte 0x19) starts a command such as a colour (`^Yc6` is
cyan) and `^Q` (byte 0x11) starts a variable (`^Qv1}` is the caller's handle). Edit them with any text editor that keeps
control bytes. Customising screens, menus, colours and area banners is covered in a later chapter.

## The command lists

Each command is one line of a `.MEN` file: `names  level  action  operand`. The levels are 0 new, 1 user, 2 assistant
sysop and 3 sysop. For example, in `GLOBAL.MEN`:

```
MAINT, NIGHT 3  entry NIGHT
WOF          1  pfile WOF
```

A `LOCAL` copy needs only your lines. A name you list replaces the shipped command of that name; `SQ  0  off` switches a
shipped command off; a new name adds a command.

## Maintenance settings

The nightly maintenance reads `LOCAL/DATA/MAINT.CFG` (optional; without it the defaults apply):

```
HOUR=4          the hour (0-23) the run starts; default 4
LOGDAYS=30      log files older than this many days are deleted; default 30, at least 7
```
