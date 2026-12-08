# Advanced: overlays

This chapter is for sysops who want to understand how the board is put together, and for developers who change the
board's own code. You do not need it to run a board.

## Why overlays exist

The C64 has 64 KB of RAM. The part of the board that must always be in memory, the **core**, has to stay small, so a
feature that is not needed all the time is an **overlay**: a file in `SYSTEM/OVERLAYS/` that is brought into one fixed
4 KB window of RAM (`$E000-$EFFF`) when it is needed and swapped out when something else needs the window.

Almost everything a sysop sees is an overlay: the setup menu, the user list and account editor, new-user sign-up, chat,
the full-screen editor, mail, the nightly maintenance, the command lists and the paging sound.

## How an overlay is loaded

1. At start (and on F5) the board reads every overlay file into the **REU**, so no overlay is ever read from disk in the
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
| 0 | `SETUP.OVL` | the setup menu on the console (F3) |
| 1 | `SHA.OVL` | SHA-256, used for passwords and the security answer (required, stays at `$F000`) |
| 2 | `USERS.OVL` | the user list (`UL`) and the account editor (`EA`) |
| 3 | `INIT.OVL` | start-up and F5 work: loads every `MODULE.TXT`, the menus, the area tables and the P-File parts (required) |
| 4 | `REG.OVL` | new-user sign-up, password change, the security question, profile editing |
| 5 | `TALK.OVL` | paging the sysop and chat between callers |
| 6 | `ED.OVL` | the line editor |
| 7 | `MAIL.OVL` | mail and feedback |
| 8-9 | `ED2.OVL`, `ED3.OVL` | the editor's further commands, help screens and quoting |
| 10 | `EP.OVL` | the `EP` command: the caller's preferences |
| 11 | `CC.OVL` | the conference (`CC`, `J`) |
| 12 | `MAINT.OVL` | the nightly maintenance |
| 13 | `MENU.OVL` | builds the command lists of the menu and help |
| 13 | `MENU.OVL` | builds the command lists of the menu and help |
| 14 | `BEDIT.OVL` | the board editor (F3) |
| 15 | `BOARDS.OVL` | the host and the list of boards (F3) |
| 16-29 | | the parts of P-Files (see *Advanced: the P-File SDK*) |
| 30 | `VISEDP.OVL` | the visual editor for PETSCII callers (pet40, pet80); same REU bank and 2 MB rule as slot 31 |
| 31 | `VISED.OVL` | the visual editor (ANSI); it lives in its own REU bank and needs a REU of 2 MB or more |

## Replacing an overlay of your own

`LOCAL/OVERLAYS/<NAME>.OVL` replaces the shipped overlay of the same name, but **only when it was made for the running
build**. One made for another build is skipped, with a message on the console and in the log, and the shipped one is used.
After you install a new release, rebuild or remove your own overlays.

## Writing or changing an overlay (developers)

You need the board's source, the 64tass assembler and Python 3 (see the repository's `README.md`). The rules:

- **Size:** an overlay must be smaller than 3,584 bytes (the code ends below the state page at `$EE00`). The build tool
  only fails above 4,096 bytes, so check the file size yourself.
- **Run to completion:** no waiting for another node or a key; do what the event needs and return.
- **One window:** an overlay must not load another overlay. Put what belongs together into one overlay, or chain them from
  the core.
- **No disk reads inside a caller's command:** the board reads files into the REU at start and on F5; an overlay uses
  what was loaded.
- **Carry:** a set carry on return from an overlay operation means failure.

To add an overlay: write `src/ovl_<name>.asm` (start it like `ovl_setup.asm`), add its name to the name table and a slot
constant `OVL_<NAME>` in `src/ovl.asm`, and add its name to the overlay lists in `build.sh` and `scripts/release.py`.
Build with `PROG=board bash build.sh`; the core must also stay below `$7600`. The memory layout is in the repository's
`docs/memory-map.md` (generated by `scripts/memmap.py`).

Most features that a sysop adds do not need a new overlay: a P-File (next chapter) is the supported way to add programs,
and screens, menus and text are changed through `LOCAL`.
