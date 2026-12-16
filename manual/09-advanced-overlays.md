# Advanced: overlays

This chapter is for sysops who want to understand how the board is put together, and for developers who change the
board's own code. You do not need it to run a board.

## Why overlays exist

The C64 has 64 KB of RAM. The part of the board that must always be in memory, the **core**, has to stay small, so a
feature that is not needed all the time is an **overlay**: a file in `SYSTEM/OVERLAYS/` that is brought into one fixed
4 KB window of RAM (`$E000-$EFFF`) when it is needed and swapped out when something else needs the window.

Almost everything a sysop sees is an overlay: the setup menu, the user list and account editor, new-user sign-up, chat,
the editors, mail, the nightly maintenance, the command lists, the help prompt, the area editor, the message bases and file
transfers (ZMODEM).

## How an overlay is loaded

1. At start (and on F5) the board reads every overlay file into the **REU** (the REU is always 16 MB; the overlays of slots 0-15 are in bank 15, 32-47 in bank 64, 48-63 in bank 65), so no overlay is ever read from disk in the
   middle of a caller's command (the file system can have only one file open at a time).
2. When a caller does something that needs an overlay, the board copies it from the REU into the window (about 1 ms per
   KB) and calls its entry point. It runs to the end and returns.
3. If an overlay is missing from the REU, the command tells the caller "Not available right now." and the prompt
   returns. F5 or a restart loads it again. A few overlays (`SHA`, `INIT`) are required: the board will not start
   without them and says so on the console.

`SHA.OVL` is the exception: it is read once to `$F000` and stays there, so every part of the board can hash a password
without swapping anything out.

## An overlay belongs to one build

An overlay uses the core's variables and routines by name, and the core's addresses change with every build. Each
overlay therefore carries the build number of the core it was made for, and the board refuses any other, with the
message "Module missing or not for this build".

**The rule: always install `U64BBS.PRG` and all overlays together from the same release.** Never mix files from two
releases.

## What each overlay does

| Slot | File | Purpose |
| --- | --- | --- |
| 0 | `SETUP.OVL` | the settings files and the REU check at start |
| 1 | `SHA.OVL` | SHA-256, used for passwords and the security answer (required, stays at `$F000`) |
| 2 | `USERS.OVL` | the user list (`UL`) and the account editor (`EA`) |
| 3 | `INIT.OVL` | start-up and F5 work: loads every `MODULE.TXT`, the menus, the area tables and the P-File parts (required) |
| 4 | `REG.OVL` | new-user sign-up, the security question, profile editing (`EU`) |
| 5 | `TALK.OVL` | paging the sysop and chat between callers |
| 6 | `ED.OVL` | the line editor |
| 7 | `MAIL.OVL` | mail and feedback |
| 8-9 | `ED2.OVL`, `ED3.OVL` | the editor's further commands, help screens and quoting |
| 10 | `EP.OVL` | the `EP` command: the caller's preferences |
| 11 | `CC.OVL` | the conference (`J`, `CONF`); the private chat `CC name` is in CCR (63) |
| 12 | `MAINT.OVL` | the nightly maintenance and the palette |
| 13 | `MENU.OVL` | builds the command lists of the menu and help |
| 14 | `BEDIT.OVL` | the board editor (F3) |
| 15 | `BOARDS.OVL` | the host and the list of boards (F3) |
| 16, 17, 18 | `CCP.OVL`, `CCQ.OVL`, `CCX.OVL` | the conference: private rooms, `/IN` `/UN` `/PA` `/CO` `/PE`, the `/XR` room menu |
| 24 | `LASTC.OVL` | the last callers (`LC`) |
| 19-23, 25-31 | | free |
| 32-33 | `VISEDP.OVL`, `VISED.OVL` | the visual editor for PETSCII and for ANSI callers |
| 34, 35, 47, 48 | `AREAED.OVL`, `AREAED2.OVL`, `AREAED3.OVL`, `AREADEL.OVL` | the area editor: add and change, arrange and adopt, the questions after the name, removing |
| 36-41 | `MSGS2.OVL`, `AREALST.OVL`, `MSGS.OVL`, `MSGS3.OVL`, `MSGS4.OVL`, `MSGS5.OVL` | message bases: posting, the list of an area, reading, `E` and `M`, `RB`, the reading prompt |
| 42 | `HELP.OVL` | the `Help:` prompt (topics by name or number) and terminal detection |
| 43-44 | `ZSEND.OVL`, `ZRECV.OVL` | ZMODEM send and receive |
| 45 | `ADOPT.OVL` | adopt a file put into a file base's folder |
| 46 | `GRID.OVL` | the command grid of the main menu |
| 49-50 | `BOARDRT.OVL`, `SYSUI.OVL` | the boards at start and the relay hello; the paging sound, the F1 peek and the area prompt |
| 51 | `XFER.OVL` | `D` and `U` in a file base (then ZSEND or ZRECV) |
| 52 | `STATUS.OVL` | the console status screen and the F2 View |
| 53 | `NETS.OVL` | the networks of a board (F3) |
| 54-55 | `FTNIN.OVL`, `FTNW.OVL` | the FidoNet importer (`FTNIN` and the nightly run) |
| 56 | `NMAIL.OVL` | netmail out (`NM`) |
| 57-58 | `BBSL.OVL`, `BBSM.OVL` | the BBS list (`L`) and its editor |
| 59-60 | `VOTE.OVL`, `VOTEV.OVL` | the voting booth |
| 61 | `NEWS.OVL` | the news (`N`) |
| 62 | `LOGON.OVL` | the user name and password of a logon |
| 63 | `CCR.OVL` | the conference: `/?` `/WH` `/MU` `/HI` `/OLM` `/CC`, and the private chat `CC name` |

No slot between 32 and 63 is free; 19-23 and 25-31 (REU bank 66) are.

`docs/overlay-map.md` in the repository says which command runs in which overlay.

## Replacing an overlay of your own

`BOARD/OVERLAYS/<NAME>.OVL` replaces the shipped overlay of the same name, but **only when it was made for the running
build**, and the overlays are shared by all boards, so it is not one board's own look (see *Running several boards*). One made for another build is skipped, with a message on the console and in the log, and the shipped one is used.
After you install a new release, rebuild or remove your own overlays.

## Writing or changing an overlay (developers)

You need the board's source, the 64tass assembler and Python 3 (see the repository's `README.md`). The rules:

- **Size:** an overlay must not be larger than 3,584 bytes (the code ends below the state page at `$EE00`). The build tool
  fails above that.
- **Run to completion:** no waiting for another node or a key; do what the event needs and return.
- **One window:** an overlay must not load another overlay. Put what belongs together into one overlay, or chain them from
  the core.
- **No disk reads inside a caller's command:** the board reads files into the REU at start and on F5; an overlay uses
  what was loaded.
- **Carry:** a set carry on return from an overlay operation means failure.

To add an overlay: write `src/ovl_<name>.asm` (start it like `ovl_setup.asm`), add a slot
constant `OVL_<NAME>` to `src/ovl.asm` and an entry to its `pl_tab` preload table, and add its name to the overlay lists in `build.sh` and `scripts/release.py`. The file is called `NN-NAME.OVL` (NN is the slot in two digits; `scripts/ovlnames.py`).
Each overlay costs the core 1 byte for that. Build with `PROG=board bash build.sh`; the core must also stay below `$7600`. The memory layout is in the repository's
`docs/memory-map.md` (generated by `scripts/memmap.py`).

Most features that a sysop adds do not need a new overlay: a P-File (next chapter) is the supported way to add programs,
and screens, menus and text are changed through `BOARD`.
