# Running several boards

One C64 Ultimate can serve several boards at the same time. Each board has its own name, colour, callers, accounts, mail,
screens, menus and PFiles. The Ultimate, the program, the four caller nodes and the link to the relay are shared. A
board is not a copy of the program: it is a **folder** with a few files in it.

You do not need this chapter for a single board. A board with one folder works as it always did.

## What is shared and what is separate

| Shared by all boards on the Ultimate | Separate for each board |
| --- | --- |
| The program `U64BBS.PRG` and the overlays (`SYSTEM/OVERLAYS`) | The accounts and the user list |
| The four caller nodes: any free node takes a caller for any board | Mail and feedback |
| The shipped screens, menus and PFiles (`SYSTEM/MODULES`) | The daily logs and the nightly maintenance settings |
| The link to the relay, and the machine file | The board's name, colour and relay ports (`BBS.CFG`) |
| The REU (each board uses its own part of it, see *REU size*) | Its own screens, menus and PFiles, and what the PFiles store |

Callers of one board never see or reach callers of another board. `WHO` lists only the callers of your own board (a caller
of another board shows as "Waiting for caller"), online messages and the conference (`CC`) reach only your own board, and
accounts, mail and logs are never mixed. Two boards can have an account with the same handle: they are different accounts.

The overlays are shared: every board runs the same code. A board cannot have its own overlay yet (see *Overrides*).

## The files

```
/FLASH/CONFIG/U64BBS.CFG         the machine file: the host and the list of boards
/FLASH/U64BBS.PRG                the program
/FLASH/U64BBS/                   the system folder (SYSDIR): shipped, replaced on every upgrade
  SYSTEM/OVERLAYS/*.OVL
  SYSTEM/MODULES/<MODULE>/
/SD/PROD/                        a board's folder (any path; it can be on flash or SD)
  BBS.CFG                        the board's own settings
  MODULES/<MODULE>/              the board's own screens, menus and PFiles (all optional)
  DATA/                          written by the board: accounts, mail, logs, PFile stores
/SD/STOCK/                       a second board, the same layout
```

**The machine file** `/FLASH/CONFIG/U64BBS.CFG` is plain text, one `KEY=value` per line, and must stay under 255 bytes.
F3 writes it; you can also edit it on a PC.

| Key | Meaning |
| --- | --- |
| `SYSDIR` | the system folder, for example `/FLASH/U64BBS` |
| `PROFILE` | the folder of the first active board (F3 writes it; the console's board views start with it). A name without a leading `/` is a folder below the system folder |
| `HOST`, `PORT` | the relay's address and the port the board dials (6400) |
| `RELAY` | `Y` or `N`: is the relay link used |
| `HOSTNAME` | the name of this Ultimate (shown to the relay; useful when several Ultimates share one relay) |
| `TELNET`, `SSH` | the ports of the relay's board menu (for the callers who choose a board) |
| `BOARD=folder,flags` | one line for each board, in the order shown in F3. Flags: `Y` active, `N` not active (an old `D` after the `Y` is ignored: there is no default board) |

An example for two boards:

```
SYSDIR=/FLASH/U64BBS
PROFILE=/SD/PROD
HOST=192.168.1.2
PORT=6400
RELAY=Y
HOSTNAME=Ultimate64
BOARD=/SD/PROD,Y
BOARD=/SD/STOCK,Y
```

**A board's `BBS.CFG`** (in the board's folder) holds the settings of that board:

| Key | Meaning |
| --- | --- |
| `NAME` | the board's name, shown on screens, in the board list of F3 and at the relay's menu |
| `VIA` | `M`: callers come through the relay's menu (they choose a board); `O`: the board has its own ports |
| `TPORT`, `SPORT` | the board's own telnet and SSH port (only with `VIA=O`) |
| `COLOR` | 0 to 15, a C64 colour: the board's colour on the console |

A key that is missing takes its default, and a board without a `BBS.CFG` still starts.

The machine file also holds the host's relay settings, which are shared by all boards. The board's own file never
changes them.

## Adding a board

1. Press F3. The first screen shows the host (name, system folder, IP-Relay) and the list of boards. Move with the
   cursor keys; Enter acts on a row, and the arrow key (left arrow) or RUN/STOP goes back. Every change is saved at once.
2. Choose **ADD A BOARD**. The screen asks, in this order: the **Folder** first, then the **BBS name**, the **Color**
   (0 to 15), **IP-Relay** (the board's own settings, see *The relay*) and **Active**
   last. Then **Add this board**, or **BACK** to give up.
3. The folder is checked when you type it. If it does not exist, the board offers to create it. A folder that is the
   system folder, another board's folder, or inside another board's folder is refused ("Folder is in use"). A folder below
   the system folder is allowed.
4. If the folder already holds a `BBS.CFG`, the name and colour are filled in from it.
5. Choose **RUN** at the bottom of the board list to start. RUN is only offered when at least one board is active.
   Without an active board the boot stops in F3.

The list shows the number, the board's name and `on` or `off`. Choosing a board opens its
editor: Folder, BBS name, Color, IP-Relay, Active, then **Remove this board** and **BACK**.

Rules:

- At most 4 boards. Up to 4 can be active.
- Any board may be switched off or removed; removing only drops the entry from the machine file and never touches
  the folder or its data.
- The order of the list is the order callers see at the relay's menu.
- A change to the list or to the active flags takes effect when the board is started again (RUN, or a reboot).

To make a second board from an existing one (a test copy of your real board, for example), copy the board's folder on a
PC, then add the copy in F3. The Ultimate cannot copy a folder itself. Give the copy its own name, and its own relay
port if it uses `VIA=O`: two boards with the same port would take each other's callers.

## The console

The console's status screen shows one board at a time, or the whole host. **F1** goes through the views:

```
Host view  ->  Board 1  ->  Board 2  ->  (blank screen)  ->  Host view
```

The board starts in the Host view.

| View | What you see |
| --- | --- |
| Host view | "Ultimate64 BBS" and the version in a neutral colour; all four nodes. Each caller's row is painted in the colour of that caller's board. F7 and F8 are greyed out: there is no board to log on to |
| A board's view | the board's name and colour in the frame; only that board's callers are named (a caller of another board shows only his state) |
| Blank screen | nothing at all on the screen |

A node that is not logged on yet is called **Guest**.

The function keys act on the board in view: **F2** watch a caller, **F3** setup, **F5** reload, **F6** Avail or Away,
**F7** local logon, **F8** sysop logon. **F4** is not used (it shows as "Resv" in dark grey). During a local call F1 still
peeks at the status screen and back.

The status screen redraws when a node's state or module changes, and the clock and the uptime tick in place.

## What the boot screen says

At start the console prints what it found, line by line. Example with two boards:

```
         Ultimate64 BBS v1.0 build 527
Host Settings: /FLASH/CONFIG/U64BBS.CFG
System Folder: /FLASH/U64BBS
  Overlays 15 Modules 6 Menus 2
Board 1 Folder: /SD/PROD
  Changed Overlays 0 Modules 4 Menus 1
  Added   Modules 4
Board 2 Folder: /SD/STOCK
  Changed Overlays 0 Modules 0 Menus 0
  Added   Modules 0
Enter skips, Space pauses
Starting in 05
```

| Line | Meaning |
| --- | --- |
| banner | the program name, version and build number, centred |
| `Host Settings` | the machine file that was read |
| `System Folder` | the system folder, and below it what the system folder supplied: `Overlays` (the overlay files loaded; SHA stays in memory and is not counted), `Modules` (screen bundles and shipped PFiles), `Menus` (menu areas) |
| `Board N Folder` | the folder of board number N, as in the F3 list |
| `Changed` | what this board has of its own that replaces what the system supplies: `Modules` (its own screens and its own copy of a shipped PFile such as PFADM) and `Menus` (its own menu files). `Overlays` is always 0 for now: a board cannot have its own overlays yet |
| `Added Modules` | PFiles of its own that the system does not ship |
| `Loading ....` | one dot for every step finished; the line is erased before the counts are shown |
| `Enter skips, Space pauses` | the start waits a few seconds so you can read the screen. Enter starts now. Space pauses (the word Paused shows); Space again resumes |
| `Starting in 05` | counts down to 0 (only in a build made with `BOOTSECS=5`; the default build has no wait), then the board starts |

A "module" here is what you think of as a feature: a folder under `MODULES` with its screens and menu text and, perhaps, a
PFile program. For example PFADM, the shipped PFile admin tool, is a module in `system/modules/pfiles/PFADM`.

The length of the wait is set when the program is built (`BOOTSECS`, default 0: no wait; a build with 5 shows the countdown); it cannot be changed in a menu.

## How callers choose a board

A caller connects to the relay. With one board registered the relay connects the caller to it at once. With several,
the relay shows a menu, all in lower case (it does not know the caller's terminal yet):

```
select a board:

  1  the golden temple
  2  stock ultimate64

number:
```

The caller types the number. The relay then picks the lowest free node of the Ultimate and tells the board which board the
caller wants. If a board has its own ports (`VIA=O`) callers who connect to that port skip the menu. See the chapter
*The relay and your network*.

## Overrides: your own look for one board

Every board reads its files from its own folder first, then from the system folder. This is the same rule as ever, now
per board:

| What | Put it in | Falls back to |
| --- | --- | --- |
| Screens and `MODULE.TXT` sections | `<board folder>/MODULES/<module>/` | `SYSTEM/MODULES/<module>/` |
| Menu files (`MAIN.MEN`, `GLOBAL.MEN`, area lists) | `<board folder>/MODULES/MAIN/` (`GLOBAL.MEN`: `.../MODULES/GLOBAL/`) | the shipped lists |
| PFiles (games and tools) | `<board folder>/MODULES/PFILES/<NAME>/` | `SYSTEM/MODULES/PFILES/<NAME>/` |

A PFile in a board's folder with the name of a shipped one replaces it for that board (counted as **Changed** on the boot
screen). A PFile the system does not ship counts as **Added**. A PFile is only run by the board whose folder holds it, and
a PFile's saved data (`DATA/PFILES`) belongs to the board too.

**Not possible yet: overlays of your own for one board.** The overlays are read once at start into the Ultimate's REU and
shared by all boards. A per-board overlay is planned for the content overlays only (REG, TALK, the editor, MAIL, CC, MENU);
the infrastructure ones (INIT, MAINT, SETUP, BOARDS, BEDIT) and SHA will always be shared.

## REU size

Each board uses its own part of the REU (its own banks for the user list, the screens and the PFiles, and its own copy of the
board's memory). Board 1 uses the first part, board 2 the next 16 banks (1 MB), and so on. A 2 MB REU is therefore enough for
**two** boards and a 4 MB REU for four. Set the REU to the full 16 MB to be safe.

The board does not check this yet: with a REU that is too small for the number of active boards, a board can fail in
strange ways (for example empty lists, or errors while loading). If a second board does not work, check the REU size first.

## Not yet done for several boards

- F5 (reload) is not done for every board: it reloads one board, not all of them. After a reload, check the other board.
- The nightly maintenance (`NIGHT`) runs against the board that is in memory at that moment, not for every board.
- Paging the sysop (F6, a caller's `C`), the F2 watch and the "new mail" notice have not been checked for leaks between
  boards.
- A caller of one board can be seen on the console in the Host view with his board's colour; boards cannot be linked.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| The board's PFiles menu is empty after a start | Press F5 on the console with that board in view. If it stays empty, the board's folder has no `MODULES/PFILES/...` and the system folder has none either, or the REU is too small for the number of boards |
| Callers get "all systems are currently offline" | No board of this Ultimate is connected to the relay: is the Ultimate on, is `HOST` the relay's address, is the board past its boot countdown? See *The relay and your network* |
| A second board is not in the relay's menu | It is not active (F3), or the start has not finished, or the relay's menu ports clash with another Ultimate's. The relay refuses a board whose name or port is already in use by another registration |
| The second board starts with strange errors or empty lists | The REU is too small for the number of boards (see *REU size*) |
| Boot stops in F3 | No board is active, or the machine file could not be read. Add a board, make it active and choose RUN |
| A board's folder is missing (an SD card out?) | The board cannot start. Fix the folder and start again |
| Both boards show the same accounts | They have the same folder. Give each board its own folder |
