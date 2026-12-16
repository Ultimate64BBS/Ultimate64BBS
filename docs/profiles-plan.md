# Plan: profiles (several BBSs on one board, data apart from the program)

> **Status (2026-12-16, audit):** the REU size check and the per-board F5 are listed as not built here; `backlog.md` ('Closed 2026-12-12') says otherwise. Check before relying on either. `DATA/USERS/000` is now `USERS/`.


Status (2026-12-07): **built**: the machine file and board folders, F3 (host, boards, board editor, IP-Relay screens), mux v2 and the multi-board runtime (several boards at once, isolation, console views). **Not built:** the boot selector (dropped), SwiftLink and user port (parked), per-board overlay overrides, the REU size check, per-board F5 and nightly maintenance. This file keeps the history of the design; where an older section disagrees with the end of the file ("Multi-board runtime: what is built", "Per-board overrides and the boot screen", "Isolation between boards", "Console views"), the end of the file and the code win. Open points are at the end.

## Why

Today `BOARD` is a yes/no/P switch and one fixed folder below the board's folder. The sysop wants:

- A live board (**PROD**: all customisations, users, PFiles, message bases) and a copy (**DEV**) to try things on, picked at start-up.
- An **EMPTY** board with no customisations and one account (the sysop) for testing the stock board.
- The program on `/FLASH` and the BBS's own data somewhere else (for example `/SD/PROD`): update the program without going near the data, back up or swap the data by copying one folder.

So `BOARD` stops being a switch and becomes a **profile**: a folder, given by a path, that holds everything that is the sysop's.
The `P` mode of the old `Use BOARD (Y/N/P)` goes away. `BOARD=Y` becomes a profile called BOARD, `N` is an empty profile.

## Layout

```
/FLASH/
  U64BBS.PRG                      the program (the boot ROM loads this)
  CONFIG/
    U64BBS.CFG                    the machine file: SYSDIR, DEFAULT, the registered profiles
  U64BBS/                         SYSDIR: the shipped part, replaced on an update
    SYSTEM/
      DATA/  (PFILES/)         shipped screens, menus, MODULE.TXT, PFiles
      OVERLAYS/                   shipped overlays

/SD/PROD/                         a profile: everything of the sysop's
    BBS.CFG                       this BBS's settings
    DATA/  (PFILES/)           own screens, menus, command lists, PFiles
    OVERLAYS/                     an overlay of the sysop's
    DATA/
      USERLIST.BIN                   the accounts
      USERS/NNN/                  per account: PROFILE.TXT, SECQ.SEQ, MAIL/
      PFILES/<NAME>/              the PFiles' stores
      LOG/                        the daily logs
      SOUNDS/                     own sound files, the paging tune
/SD/DEV/                          a clone of PROD (a copy of the folder on the PC)
/SD/EMPTY/                        the same layout, one account
```

- `SYSDIR` is the only place shipped files live; every profile reads them from there. `SYSTEM` is never edited.
- A profile is the only place anything of the sysop's lives. A backup is that folder plus the small machine file.
- `BOARD/` as a fixed name disappears; `DATA/` sits directly in the profile (this replaces the earlier idea of moving `BOARD` to `/DATA`).
- A path is absolute (`/SD/PROD`) or relative to `SYSDIR` (`PROD`).

## The machine file: `/FLASH/CONFIG/U64BBS.CFG`

Renamed from `U64BBSCFG.SEQ`. It holds only what the board needs before it can open a profile: where the shipped files are, which
profile is the default, and every registered profile (`NAME=path`, one per line, names of up to 8 upper case characters, not `SYSDIR` or `DEFAULT`).

```
SYSDIR=/FLASH/U64BBS
DEFAULT=PROD
PROD=/SD/PROD
DEV=/SD/DEV
EMPTY=/SD/EMPTY
```

## The profile's file: `<profile>/BBS.CFG`

Everything else is in the profile, so a profile is complete in itself (copy it to another C64U and its settings come along), and DEV can
use another relay port than PROD.

```
NAME=The Golden Temple
COLOR=2
HOST=192.168.1.2
PORT=6400
SWIFT=Y
SWADDR=DE00
SWBAUD=19200
```

A missing key takes its default; an empty `BBS.CFG` still starts. `MAINT.CFG` (`HOUR`, `LOGDAYS`) stays its own file in `DATA`.

## Boot selector

> **Superseded (owner, 2026-12-06):** there is no boot selector and no countdown. The board starts every active board at once; see "The final F3 flow" at the end. The text below is kept as history.

After the program loads, before the board starts:

```
 ULTIMATE64 BBS  build 142

 Starting PROD in 5...   press any key to choose
```

- **No key in 5 seconds: the default starts.** An unattended restart (power cut) brings the live board up by itself.
- **Any key opens the list** (`1 PROD /SD/PROD (default)`, `2 DEV`, ...; `N` new BBS, `Q` quit to BASIC; Enter = the default).
  A number starts that profile **for this run only**; `DEFAULT` is not changed, so a visit to DEV cannot leave PROD down after the next
  power cut. `D` before starting writes `DEFAULT=`.
- With one registered profile there is no countdown and no selector (a fresh install behaves as it does today).
- If the default's folder is missing, the list opens straight away with that entry marked `(missing)`.
- **Create a BBS** (`N`, and the prompt for a missing folder): asks for a name and a path, makes the folder, registers it in
  `U64BBS.CFG`, can make it the default. A profile without `DATA/USERLIST.BIN` starts the existing first-time registration (the first
  account becomes the sysop).

## F3 setup (the C64U's own screen, 40 columns)

> **Superseded** by "The final F3 flow" at the end.

Settings of the running profile (`S` writes them to that profile's `BBS.CFG`; the title names the profile being edited):

```
 SETUP - PROD (/SD/PROD)

 1 BBS name   The Golden Temple
 2 Relay      Y
 3  Host      192.168.1.2
 4  Port      6400
 5 SwiftLink  Y
 6  Address   $DE00
 7  Baud      19200

 NODES: 1-4 relay, 5 SwiftLink

 P profiles   S save   Esc leave
```

`P`, the profiles:

```
 PROFILES                 default: PROD

 1 PROD   /SD/PROD        running
 2 DEV    /SD/DEV
 3 EMPTY  /SD/EMPTY

 Number to switch (restarts the board)
 D default  N new  R remove  Esc back
```

- Host and Port are hidden when Relay is N; Address and Baud when SwiftLink is N. The NODES line is read-only.
- `R` only removes the registration line; the folder and its data are never touched.
- As today, setup, switching and removing wait until no caller is online. `BBSDIR` and `Use BOARD` are gone from setup.

## SwiftLink and the user port: parked (owner, 2026-12-06)

Out of scope for now. The settings, screens and stages below that mention a SwiftLink (the `SWIFT=`, `SWADDR=`, `SWBAUD=` keys, the SwiftLink rows of F3 and of the board editor, the "Modem: answers the SwiftLink" setting, start-up check 9, stage 6) are kept as notes only and are not built.
What was worked out is kept for later: the emulated 6551 at `$DE00`/`$DF00`/`$D700`, one serial line is one node numbered after the relay's nodes, polled from the scheduler (not NMI), an overlay with a small transport hook in the core, and only one board may answer the modem.
The user port (bit-banged RS-232 on CIA 2, 2400 baud at best, level converter needed) is planned for the future too, not now. F3 shows both as read-only "future use" lines.
A board whose callers come by relay "off" is then a sysop-only board (console and local calls).

## What changes in the code

- `BOARD` is hard-coded in about 15 path strings (core and overlays: `log.asm`, `users.asm`, `pfile.asm`, `screen.asm`'s places table, `ovl_ed*`, `ovl_mail`,
  `ovl_maint`, `ovl_menu`, `ovl_reg`, `ovl_users`, `ovl_init`) and `BOARD/...` in the tests.
- Every file access must say whether it is under `SYSDIR` (places 1, 4, 6: shipped) or the profile (places 0, 2, 3, 5: the sysop's). Paths get
  longer, so the 32-byte slots of the places table need to grow (or a limit of about 24 characters).
- The overlays' fixed strings (`DATA/USERS/000`, ...) are built from the profile root, set once at start-up, instead of fixed text.
- The setup (F3) and the install code (`install.asm`, `config.asm`, `ovl_setup.asm`) move from one `BBSDIR`/`BOARD` pair to the machine file plus the profile's `BBS.CFG`.
- The selector and the create prompt are used only at start-up: put them in an overlay.
- **Migration** of an existing board: read the old `U64BBSCFG.SEQ` once, write `U64BBS.CFG` (SYSDIR = the old `BBSDIR`, one profile for `BOARD`, default it) and a
  `BBS.CFG` in `BOARD`; `BOARD` moves to `BOARD` unchanged (it already is below the profile). `BOARD=N` becomes an empty profile.

## Open points

- Check on the real board that the UCI changes freely between `/FLASH` and `/SD` while running (`BBSDIR=/SD/...` suggests yes; two roots at once is untested).
- Name of the profile config file (`BBS.CFG` assumed), and whether an old config is migrated or a clean break.
- Path length limit and the places-table slot size.
- Where the selector's code lives (an overlay slot: only slot 15 is free) and what the core hook costs.
- Whether the BBS name shown on the F3 title and in screens reads from the profile only (yes, agreed).

## Later stage (idea, 2026-12-06): two profiles at once

The owner's idea: run PROD and DEV (or a second sysop's board) on the same C64U at the same time; the relay asks the caller, or its port says, which one to visit.
Not planned to be built now, but **design rule: the profile root is a per-node value from the start** (every node holds the running profile's root; the
"under SYSDIR or under the profile" choice of every file access reads it). Then two at once is an addition, not a rewrite.

What it would add:

- **The mux call frame carries a board number**; the relay picks it (a menu, or one relay port per profile: 6400 PROD, 6401 DEV, which needs the least relay work).
- **Loaded state per profile:** the command lists, screens, menus, `MODULE.TXT` overrides and PFiles that INIT puts into the REU are different per profile, so two sets; the user table, mail, PFile stores and logs are
  addressed through the node's profile. The REU has room; the loading and lookup code is the work.
- **Nodes:** shared (any caller takes any free node) or split per profile (PROD 1-3, DEV 4): to decide.
- **Overlays of a profile's own `OVERLAYS`** would have to coexist with another profile's in the same slots: to decide (probably: shipped overlays only when two profiles run).
- **Core RAM:** the per-node lookup must cost almost nothing in the core (75 bytes free).
- Main use: DEV with real callers beside PROD; hosting a second board.

**Console keys (checked in `board.asm`, 2026-12-06):** F1 status screen, F2 watch a caller, F3 setup, F5 reload, F6 Avail/Away, F7 local logon, F8 sysop logon,
RUN/STOP + RESTORE quit. **F4 is the only free function key**: it would cycle the console between the running profiles (two at once); with one profile at a time a profile is switched in F3, `P`.

> **Superseded (2026-12-07):** F1 now cycles the views (Host view, each board, a blank screen) and F4 is unused again ("Resv"). See "Console views" at the end.

**The status screen names the board it shows** (owner, 2026-12-06). It is drawn from the `[STATUS]` section of `CONSOLE/MODULE.TXT` (built-in fallback), so the profile
name is one more field on it: always in the title line, and with two profiles at once a `BOARD: PROD  /SD/PROD   (F4: DEV)` line, listing the nodes of the profile
the console watches. A colour per profile (for example red for PROD) on the title line of the status screen and of F3 makes a mix-up hard. The same name shows in the
F1 peek during a local call. A sysop's own `[STATUS]` section gets a new code for the name; one without it still works.
The colour is a profile setting, `COLOR=` (a C64 colour number 0-15, in `BBS.CFG`, also set in F3; default light grey). Decided 2026-12-06.

## Safety rules (added 2026-12-06)

- **Cloning.** A copied profile carries the relay port, the SwiftLink settings and every real account of the original. F3 gets a *Clone* item
  (copy the folder, then ask for a new name and relay port; an option to leave the accounts out). Whether the board can copy a folder through the UCI is **not
  checked**; if not, the clone is a PC script in `scripts/`.
- **Port clash.** Two registered profiles with the same relay `PORT` (or the same SwiftLink address) would steal each other's callers. The selector and F3 flag a clash
  when they see one.
- **Build mismatch.** `BBS.CFG` records the build that last ran the profile (`BUILD=`); the selector warns when a profile's own `MODULES` or `OVERLAYS` were last used with
  another build ("PROD last ran on build 138").
- **Missing folder at the countdown.** A default whose folder is missing (SD card out or failed) never falls back to another profile by itself: the list opens with a clear
  message. A power cut with a bad card must not start DEV in place of PROD.
- **R (remove)** is refused for the default and for the running profile.

Not planned for now: a profile description line, a last-caller date in the selector, remote switching from a caller's terminal (it would drop everyone online).
- **Mux v2 and the relay:** each profile registers itself with the relay (name, telnet and SSH ports, its Busy and Offline texts, from its `BBS.CFG`); see `mux-protocol.md`, "Version 2". Needs a relay change (`Ultimate64BBS/Ultimate64BBSRelay`).

## First run and start-up checks (added 2026-12-06)

The "Christmas morning" case: a new C64 Ultimate, `U64BBS.PRG` copied to `/FLASH`, the board's Kernal ROM picked in the C64U settings, nothing else (no `/FLASH/CONFIG`).
Found by reading the code: today the board stops with an overlay-missing message and then a **wrong** "No REU" message and is back in BASIC (the second part is fixed, see below). The
supported install is the `U64BBS.d81` installer, which unpacks `SYSTEM`, the screens and the overlays; the PRG alone can never be enough.

**Rule: every prerequisite is checked in order at start-up, and a missing one says what is missing and where to fix it. Nothing is blamed on the wrong thing.**

| Order | Prerequisite | How it is found | If missing |
|---|---|---|---|
| 1 | Ultimate command interface (UCI) | `uci_detect` | Fatal: say what it is and that the "Command Interface" setting of the C64U must be on |
| 2 | The shipped files (`SYSDIR`, `SYSTEM/OVERLAYS`, the screens) | the first overlay read | Fatal: "Shipped files not found in <SYSDIR>. Run the installer (U64BBS.d81) or set SYSDIR." The file and the places looked in are named (as `ovl_say` does today) |
| 3 | The overlays belong to this build | the build number in each overlay header | Fatal for INIT and SHA, a message for the others; "reinstall the whole release" |
| 4 | REU of 1 MB or more | `reu_detect` (`SETUP.OVL` op 7) | Fatal, but the board waits: "Enable the REU on the host (C64 Ultimate settings), then press any key to try again" and tries again (it used to quit, and the boot ROM started it again in a loop) |
| 5 | The profile folder and its `BBS.CFG` | the machine file's `DEFAULT` path | Not fatal: the "create a new BBS?" prompt (see the boot selector) |
| 6 | The folder can be written (flash or SD not read-only, card present) | the first `mkdir` or file create | Fatal: name the folder and say it must be writable |
| 7 | The clock | `clock_tick` (`NOCLOCK.TXT`) | Soft: "Clock not available" on the status screen, as now; logs get no date |
| 8 | Relay reachable (only when Relay is Y) | the mux hello answer | Soft: the board runs for the console (sysop only); the status screen shows "relay: not linked" and the reason, and it retries |
| 9 | SwiftLink present (only when SwiftLink is Y) | read the 6551 status register at the set address | Soft: "no SwiftLink at $DE00: enable it in the C64U settings or set the address"; the node stays down |

- **A board with no relay is a valid setup.** Relay N (or a relay that is not there) is not an error: the console, local calls (F7, F8) and any SwiftLink node still work. The sysop-only board is a normal use.
- Each fatal message ends with the one-line fix, never with a bare "failed". The first screen after a fresh copy tells the sysop to run the installer.
- Checks 1 to 4 run before anything is written; check 6 comes before the profile is made.
- **Done now:** the wrong "No REU" message after a missing `SETUP.OVL` (`board.asm`, `_nr`): when the overlay itself failed to load, `ovl_say` has already named the file and the REU is not blamed. Checks 2, 3 and 6 are not done: with several fatal messages possible, the first-run flow needs one short "what to do" text.

## Stage 0 spike results (real board, 2026-12-06)

A test program (UCI DOS target, run in place of `U64BBS.PRG` for a minute, then removed) went to and fro between the two roots:

- **Two roots at once: works.** `CD /SD/SPIKE`, create and write a file, close, `CD /FLASH/SPIKE`, create and write another, close, then back and forth three times reading both: every read returned
  the right bytes (`SD`, `FL`, `SD`) and every status was `00`. So the board's existing way of working (a full path in every `CD`, one open file at a time) already supports a system folder on `/FLASH` and a profile on `/SD`.
  Making a folder on either root with a full path works as well.
- **Folder copy by the UCI: not usable.** `COPY` (`$01 $0B`, source, zero byte, destination) answered `FILE EXISTS` for a file (to a new name, to a folder, and across roots) even though the destination was not there,
  made an **empty** folder when given a folder, and one form made the firmware stop answering (no time-out in the test). The exact format is not known. **Decision: Clone is a PC script** (`scripts/`), not a board feature, until someone finds the right call.
- **Delete by the UCI:** `$09` on a file that an earlier copy attempt had touched answered `LOCKED`, and on its folder `ACCESS DENIED`. FTP refuses `DELE` and `RMD` on this board (the Ultimate FTP server has no delete).
  A 2 byte test file and folder are left on the card: `/SD/SPIKE/A.TXT`; delete it by hand.
- **For test programs:** the board's own Kernal ROM has no `CHROUT` and no clock (`RDTIM` at `$FFDE`): a test program that needs either must carry its own (the spike wrote its text into memory and read it back through the REST API `readmem`).

## Decision (owner, 2026-12-06): the default profile and active profiles

- **DEFAULT** is the profile the console shows first (status screen, F7, F8, F3). It is not "the only one that runs".
- **Several profiles can be active at once**, the default among them. A registered profile is either active (the board runs it, with its own nodes and relay registration) or only registered (its folder is known, nothing runs).
- The machine file says which: `DEFAULT=PROD`, `ACTIVE=PROD,DEV` and one `NAME=path` line per registered profile. The boot selector (stage 3) becomes "which profiles to run": the countdown starts the saved active set; any key opens the list, where a number
  toggles a profile in or out of the set for this run, and `D` saves the set and the default.
- F4 cycles the console through the active profiles (it was planned as the later "two at once" key). So the second-profile work (per-node profile root, a set of loaded state per profile, per-board relay registration, a node attached to a board for each call (no node ranges, no ceilings: the host's nodes are shared)) moves from "later" to a real stage after the selector.
- Stage 1 and 2 are unchanged: one profile is active, `PROFILE=` in the machine file names it and is the default.

## F3 setup: the summary and the profile editor (owner, 2026-12-06; replaces the two F3 screens above)

The machine is the **HOST**, the BBSs it runs are its **BOARDS** (the headings on the screen; the files and code still say profile).

```
Ultimate 64 BBS Setup

HOST
1 System folder : /FLASH/U64BBS

BOARDS               ACTIVE  NODES
* 2 PROD  /SD/PROD     yes   1-3
  3 DEV   /SD/DEV      yes   4
  4 EMPTY /SD/EMPTY    no

* = default (the console shows it first)

2-4 edit a board   N new board
S save and go on   Q leave
```

```
BOARD  PROD   default, active

1 List name   : PROD
2 Folder      : /SD/PROD
3 BBS name    : The Golden Temple
4 Relay host  : 192.168.1.2
5 Relay port  : 6400
6 Telnet port : 23
7 SSH port    : 2222
8 SwiftLink   : yes  $DE00  19200
9 Colour      : red

A active   D make default
C clone    R remove (unregister)
S save     Q back, no save
```

- Items 1 and 2 are the registration (the machine file); 3 to 9 are the board's own `BBS.CFG`. Several boards can be active; `D` is refused for one that is not active; `R` is refused for the default and for a running board and never touches the folder.
- `C` (clone) shows the command line of the PC script: the UCI cannot copy a folder.
- Settings that do not apply (the relay host with Relay off) are hidden. Built with the boot selector in stage 3; stage 2 has the single-profile screen (HOST: system folder and profile folder; PROFILE: name, host, port).

## How many nodes (checked 2026-12-06)

Measured and counted: the UCI is not the limit (one socket for all nodes: a read with data waits 1.6 ms, 158 KB/s; writes 1,000 to 2,000 a second). The limit is **RAM**: `MUX_MAXNODES = 4`, a 256 byte input ring per node (`$C800-$CBFF`, then the PFile state block),
64 bytes of MCI registers per node (`$CE00-$CF7F`, six slots), about 147 bytes of typing buffers and about 50 small arrays of 6 entries: roughly **500 bytes per node**, estimated from the source. `BOARD_NODES` only sets the number in the hello.
4 nodes now; 5 needs one ring moved; 8 means about 2 KB more than the core has (544 bytes of headroom), so the per-node state would have to live in the REU and be swapped in when a node runs: a project of its own, after the boards work.
Boards share the host's nodes (see mux-protocol.md, "Version 2").

## The final F3 flow (owner, 2026-12-06; replaces every earlier F3 sketch)

**Boot.** No selector, no countdown. The host starts every board marked active, with no key prompt. A board whose folder or `BBS.CFG` is missing does not stop the boot: it shows `failed: <reason>` and the others run. The start-up checks still run first. With no board defined, the "new board" prompt runs (the first-run setup).
The console shows the host view first, then F1 steps through the active boards (originally planned as F4; see "Console views" at the end). Changes made in F3 (active flag, ports) take effect at the next reboot in the first version.

**Summary** (F3):

```
Ultimate 64 BBS Setup

HOST
  Program   : /FLASH/U64BBS.PRG          (read only)
  Host file : /FLASH/CONFIG/U64BBS.CFG   (read only)
F System fldr: /FLASH/U64BBS
D Default brd: PROD        (console + local logon)
R Telnet Relay: Enabled   >
  Nodes      : 4 shared by all boards

BOARDS
  #  Name     Folder      State
* 1  PROD     /SD/PROD    active
  2  DEV      /SD/DEV     active
  3  EMPTY    /SD/EMPTY   off
  4  TEST     /SD/TEST    failed: no BBS.CFG
  (* = default board)

1-4 edit board   N new board
S save   Q quit
```

- **Default board** is one host setting: it is the board the console shows first and the only board F7 and F8 log on to (so local logon cannot multiply nodes). `D` steps through the active and off boards, skipping failed ones. The default must be active.
- State is `active`, `off` or `failed: <reason>`. Nodes are shared by all boards (no per-board column).

**Host Telnet Relay screen** (`R`). The relay link and the shared menu ports live in the machine file, `U64BBS.CFG`:

```
TELNET RELAY  (host)

E Enabled     : yes
H Relay host  : 192.168.1.10
P Relay port  : 6400

Menu ports (shared board chooser)
T Telnet port : 23
S SSH port    : 22

E on/off  H host  P port  T telnet  S ssh
V save    Q back
```

The hello (mux v2) carries the menu ports first, then each board's name, own ports and texts; the relay opens and closes its listeners to match and `appsettings.json` holds no ports. Only one host may own a menu port (a second registration of the same port is refused). The menu lists boards in registration order.

**Board editor** (a number on the summary):

```
BOARD 2  DEV     active

1 List name   : DEV
2 Folder      : /SD/DEV
  Config      : /SD/DEV/BBS.CFG
3 BBS name    : The Golden Temple (DEV)
4 Telnet Relay: Enabled   >
  SwiftLink   : future use
  User port   : future use
5 Colour      : green

A active
C clone    R remove
S save     Q back, no save
```

- Items 1 and 2 are the registration (machine file); 3 to 5 and the Telnet Relay screen are the board's own `BBS.CFG`. `Config` is read only.
- `A` is refused for the default board; `R` is refused for the default board and for a running board, and never touches the folder. To change the default, use `D` on the host group first.
- SwiftLink and User port are read-only "future use" lines with no number (both planned, neither built).
- `C` (clone) shows the command line of the PC script: the UCI cannot copy a folder.

**Board Telnet Relay screen** (item 4):

```
BOARD 2  DEV   TELNET RELAY

E Enabled    : yes
V Callers via: own ports      (menu / own ports)
T Telnet port: 6401
H SSH port   : -

  Relay      : on, linked (host setting)

E on/off   V via   T telnet   H ssh
S save     Q back
```

- Enabled no is a sysop-only board (console and local calls). A board is either in the menu or has own ports, not both. The ports show only for "own ports".
- The Relay line is the host's state, read only; with the host relay off it reads `relay off: set on the HOST screen`.

**New board** (`N`):

```
NEW BOARD

Folder : /SD/____
Name   : ________

Folder does not exist: create it? (Y/N)
```

**Stage 3** is now: the summary and board editor, the host Relay screen, board registration with the relay (mux v2), active/default in the machine file, and starting all active boards. It no longer includes a boot selector. Stage 2 (single-profile screen) is already built.

> **Not built (2026-12-07):** the console does not follow pages or logons; the sysop moves between boards with F1.

**Page switches the console (owner, 2026-12-06).** When a caller pages the sysop, the console switches to that caller's board (as F4 would) so the page, the chat and F2 view all act on the right board. The console stays on that board after the page ends (no switch back); F4 moves it on. Rules: **only when no sysop is logged on** (no F7/F8 local session, no chat, not in F3). With a sysop logged on the console never moves: the status line shows `PAGE: DEV node 3` and the sysop switches with F4 when ready. Several pages while idle: the console follows the newest.

**A user logon switches the console too (owner, 2026-12-06),** under the same rule: only when no sysop is logged on, and the console then stays on that board. Logons and pages are one kind of event: the newest one wins. With a sysop logged on, a logon changes nothing (the status line shows `LOGON: DEV node 2 Fred`).

> **Built differently (2026-12-07):** see "Console views" at the end: F1 steps through the views, the host view shows the four nodes with the colour of each caller's board, and there is no board table with counts.

**F1 is the host view (owner, 2026-12-06).** The status screen's top level shows the whole host, all boards and all nodes:

```
ULTIMATE 64 BBS  build 160          12:41
HOST  Relay: linked   Nodes: 3 of 4 in use

BOARD   STATE   NODES  CALLERS TODAY  LAST
* PROD  active  2/4        14         Fred 12:38
  DEV   active  1/4         2         Sue  11:05
  EMPTY off     -           -         -
  TEST  failed: no BBS.CFG

NODE  BOARD  USER        DOING
 1    PROD   Fred        Message bases
 2    PROD   Anne        Door: WOF
 3    DEV    Sue         Main menu
 4    -      (free)

F4 board view   F2 view node   PAGE: none
```

- The board rows show state, nodes in use, callers today and the last caller; the node rows run across all boards, each with its board name.
- F4 steps into one board's own status screen (today's flowerbox, titled with the board); each further F4 moves to the next active board and the one after the last returns to the host view. The default board's view is the first step.
- A page or logon shows on its node row and on the status line (`PAGE: DEV node 3`). Open: with the host view, logon switching of the console may be unnecessary; a page switch (only with no sysop logged on) may be all that is left.

## Stage 3 progress (2026-12-06)

- **3a, built:** F3 opens `BOARDS.OVL` (slot 15, the last free slot) first: host line, the boards, the default; D, A, N, R, S, Q, and E for the settings menu of the running board. The list is `/FLASH/CONFIG/BOARDS.CFG`; the default's folder goes to `PROFILE=` in the machine file. `cfgsave.inc` (the file writing) is shared with SETUP.OVL. Tests: cfgsim scenarios 3 to 3e.
- **Not yet (as of that day; all built by 2026-12-07):** the board editor (items 1 to 5), the host Telnet Relay screen and the board's relay screen, the F1 host view, board registration with the relay (mux v2), and running more than the default board.

- **Host name (2026-12-06):** the HOST group of the summary starts with `Name` (the machine file's `HOSTNAME=`, default `U64BBS`; `H` edits it), then the system folder, then the default board. It says which C64U this is when there are several; it is meant for the relay hello (mux v2) and the F1 host view.

- **Rename (2026-12-06):** "Telnet Relay" is **IP-Relay** on every F3 screen (the board editor item 4, the board's screen and the host's screen); the keys in the files (`RELAY`, `VIA`, `TELNET`, `SSH`) stay.

- **Stage 3 status (2026-12-06):** the machine file `U64BBS.CFG` holds everything (SYSDIR, PROFILE, HOST, PORT, RELAY, HOSTNAME and the `BOARD=` lines; BOARDS.CFG is gone; the file must stay under 255 bytes). Per board: `<folder>/BBS.CFG` (NAME, RELAY, VIA, TPORT, SPORT, COLOR 0-15). BEDIT.OVL is the editor and the add screen. Rules: default may be inactive or removed, up to 4 active, remove drops only the entry, no active board means boot stops in F3.
- **Not yet (true multi-board):** the board still serves only `PROFILE=` (a second board set active in F3 is saved but not run). Needed: register every active board in the mux v2 hello, per-call board selection by the CALL's board number, per-node board context (`dos_prof`, users, mail, logs, screens, PFiles, name, colour), status/maintenance per board. To be planned with the owner before building.
- **F1 status (2026-12-06):** `status_draw` repaints only when something other than the clock changed; once a second `status_tick` writes the clock and uptime in place (no flashing).
- **Boot log (2026-12-06):** the boot shows the settings file found, the system folder and the board folder.

## Multi-board runtime plan (2026-12-06, agreed with the owner, not built)

Decisions: the REU requirement goes up (2 MB is the minimum, use all 16 MB: banks per board); every board has fully separate users, mail, logs, screens and PFiles; the local sysop console uses the default board and cycles through the boards with a key, the board's name and color on the screen say which one it is. Boards share the host's nodes (mux v2: any free node takes a caller of any board).

Facts: every file path goes through `dos_prof` (one global profile path); the per-board REU banks are `RB_USERS` 1, `RB_SCREENS` 2, `RB_OVR` 11 and the PFile state, stores and parts 12-14 (about 19 places use a bank); some caches in core RAM belong to the board (screen cache names, the PFile service table, `pf_count`, the menu buffer, the MCI name/color variables). The relay side of mux v2 is built; the board registers one board and ignores the CALL's board number. Core has about 127 bytes free and all 16 overlay slots are used: the switching code is an overlay, so two small overlays must be merged to free a slot.

Stages: (1) the board context: a node-to-board table; a switch sets `dos_prof`, the REU bank offset (board number times the banks per board), the name and color, and swaps the core caches (about 1-2 ms, only when consecutive nodes belong to different boards); (2) registration: the hello lists every active board, CALL attaches the node to its board and switches; (3) per-board services (logon, users, mail, logs, screens, PFiles, F1/F2, nightly maintenance per board; F1 and the local console cycle boards); (4) tests: a two-board simulator run proving the boards stay apart (no user, mail or log leaks).


### Multi-board runtime: what is built (2026-12-07)
- `boot_list` (MAINT.OVL op 4) reads the machine file's `BOARD=folder,flags` lines into `bd_tab`, the active boards go to `bd_ai` (`bd_na` of them, in list order: the relay's board number n is `bd_ai[n]`); `bctx` is the board whose caches are in the core, `con_bd` the console's (the default at start).
- `reu_do` shifts the banks of a board (users 1, screens 2, bank 9 = its core caches, override screens 11, PFiles 12-14) by `bk_off` = 16 x the board's `bd_tab` index (board 0 is the map as it always was).
- `ctx_go` (core) stashes the caches of the board in the core into REU bank 9 and fetches the other board's: `ctx_tab` lists the ranges (settings, `dos_prof`, user count and header, PFile tables and state, compiled menus, command variables, screen cache directory and names, PFile service table, about 4.5 KB). The main loop calls `node_ctx` for every node that has a call, so a node is always served in the board its CALL named (`node_board`, set from the CALL's board byte).
- `boot_boards`: after the console's board is up, every other active board is set up the same way (MAINT.OVL op 5: folder and BBS.CFG; INIT.OVL ops 2 and 3: users, screens, PFiles) and its caches stashed.
- The hello (MAINT.OVL op 6, it was in board.asm) lists every active board (its own ports and name, taken from its caches); the relay's answer is 5 bytes plus one status byte per board.
- Test: `tests/twoboard.py` (two boards, two nodes on different boards at the same time, each logs on with a name of its own board).
- Not yet (when written): the REU size limit (a board needs bank offset + 15 to exist), F5 and the nightly maintenance for every board. The status screen showing the console's board and the cycling key were built the same day (see "Console views").

## Per-board overrides and the boot screen (design, 2026-12-07, owner agreed; the boot screen is built (see "Console views and the boot console"), the overlay overrides are not)

- A **module** is a folder under `MODULES` (screens and menu text, plus an optional PFile program). To the sysop voting,
  the BBS list, PFile admin and the message boards are modules like logon and main; "PFile" stays the developer's word
  for the program inside one.
- The **system folder** supplies the shipped modules, overlays and menus. A **board** may override or add its own.
- Override files: a board's `<board>/OVERLAYS/NAME.OVL` (boot and F5 only, a refused file falls back to the shared one
  and says so). Only the content overlays can be overridden: REG, TALK, ED+ED2+ED3+ED4 (one unit), MAIL, CC, MENU.
  INIT, MAINT, SETUP, BOARDS, BEDIT stay shared; SHA is resident at $F000 and is not a slot.
- Boot screen: System lists Overlays, Modules, Menus loaded (once); each board lists Users loaded and, with zeros shown,
  Overlays overridden, Modules overridden / added, Menus overridden.
- Built so far (build 496): System lines for Overlays, Screens, Menus; per board Users, Screens overridden (only when
  above 0) and PFiles; INIT ops 3 (system screens and menus), 7 (the same, silent, other boards), 6 (PFiles).

## Isolation between boards, and a possible link (owner, 2026-12-07)

- **Isolation is paramount.** Boards share nothing a caller can see: WHO lists only the callers of the asker's own board
  (other boards' callers show as Waiting), online messages (OLM) cannot be sent to a port of another board, and the
  conference (CC) delivers only to callers of the same board. User lists, accounts and mail are separate per board.
  Built in WHO (ovl_menu hid_chk), OLM (ovl_talk olm_same) and CC (ovl_cc cc_same). Not looked at yet: paging the sysop and F2 View.
- **Maybe some day: an explicit link.** Sharing live interaction between boards would be opt-in only, in the machine file next
  to the BOARD= lines (for example a LINK= line naming two boards and the features: WHO, messages, chat), symmetrical, off by
  default, with the other board's name shown next to a linked caller. Accounts and mail would still never merge. Not built, not planned.


## Console views and the boot console (built, 2026-12-07)

- **F1 cycles the views:** Host view, Board 1, Board 2 (and so on), a blank screen (no text), Host view. The start is the Host view (`con_host`). **F4 is unused** again ("Resv", dark grey); it was planned as the board cycle, F1 took the job (`status_toggle`, `con_next` in board.asm).
- **Host view:** a neutral "Ultimate64 BBS vVER" title, all four nodes, each caller's row in the colour of that caller's board (`COLOR=` of its `BBS.CFG`, kept per board in `bd_cc`); F7 and F8 are disabled and greyed out (no board to log on to).
- **Board view:** the board's name and colour; only that board's callers are named (a caller of another board shows only his state). F2, F3, F5, F6, F7, F8 act on the board in view (`con_ctx`). A node not yet logged on is `Guest`. During a local call F1 still peeks at the status screen (MAINT.OVL op 7).
- **Redraw:** `status_sig` includes `node_where`, so the screen redraws when a node's state or module changes (before, a module change left stale text); the clock and uptime tick in place (SETUP.OVL op 9).
- **Boot console** (build ~510 onwards): the banner centred; `Host Settings: <path>`; `System Folder: <path>` and an indented `Overlays 15 Modules 6 Menus 2` (what the system folder supplied); for each board `Board N Folder: <path>` and indented `Changed Overlays 0 Modules 4 Menus 1` and `Added Modules 4`. Changed is what the board overrides of the system's (its own screen bundles, its own copy of a shipped PFile such as PFADM, its own menu files); Added is the PFiles of its own that the system does not ship; the overlay count is a fixed 0 (per-board overlay overrides are not built). A `Loading` line gets a dot for each finished step and is erased before the counts are shown. At the end `Enter skips, Space pauses` and `Starting in 05` (Space pauses, shows Paused, resumes; Enter starts now). The wait is the build constant `BOOTSECS` (default 0 since 2026-12-07, no wait; `build.sh` passes `-D BOOTSECS`; the simulators build with 0 because the jiffy clock runs slowly in them). INIT.OVL ops 9 and 10 print the lines, MAINT.OVL op 8 the folder line.
- A **module** is what the sysop thinks of as a feature (a folder under `MODULES`); "PFile" stays the developer's word for the program inside.
- **What is left:** the REU size check, F5 and the nightly maintenance for every board, per-board overlays, the MENU overrides count, the board colour in the F1 frame of each node (the host view paints rows; the frame itself follows the console's board), and the isolation checks for paging the sysop, F2 View and the mail-waiting notice. Details in `decisions.md` and `backlog.md`.
