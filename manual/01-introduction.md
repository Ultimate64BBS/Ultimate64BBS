# Introduction

Ultimate64 BBS (U64BBS) is a multinode bulletin board system that runs entirely on a C64 Ultimate. It is written in 6502
assembly language, uses the Ultimate's network interface, and keeps its accounts, mail and settings on the Ultimate's own
drive. Callers use any telnet or SSH terminal program; the board detects what the terminal can show (ANSI colour, plain
ASCII, or Commodore PETSCII at 40 or 80 columns) and shows each caller the right screens.

This manual is for the **sysop**: the person who installs, configures and runs the board. It covers what the board needs, how
to install it, how to set it up, how to run it day to day, and how to make it look like your own board.

## What you get

- **Four caller nodes** at the same time, plus node 0, the local console on the C64's own screen.
- **Accounts** with SHA-256 hashed passwords, four access levels, a lockout after repeated wrong passwords, and an optional
  security question for lost passwords.
- **Main menu and areas**, with command lists you can change, and **PFiles** (small 6502 programs) for games and tools.
- **Mail and feedback**, message bases and file bases (UD Boards, with ZMODEM), online messages, paging the sysop, a chat conference with private rooms and private chat, a news area, a voting booth, a last callers list, a BBS list, and a line editor or a visual editor.
- **Screens in plain text** that you can change: your own look goes in a folder called `BOARD` that an upgrade never touches.
- **Several boards on one Ultimate**, each with its own name, callers, accounts, mail and look (see *Running several boards*).
- **Nightly maintenance** that deletes old log files (and imports FidoNet mail if you use it).

## How the pieces fit together

```
  caller's terminal ----- telnet / SSH ----- relay (a small program on a PC or server)
                                                  |
                                      one TCP connection, all four nodes
                                                  |
                                   C64 Ultimate running U64BBS.PRG
```

The Ultimate's network target can open connections but cannot listen for them. So the board dials **out** to a small
**relay** program that listens for callers. The relay passes every caller's traffic over one connection to the board, which
numbers the callers as nodes 1 to 4. If the relay cannot be reached the board keeps running: local logon on the console
still works, and the board retries every five seconds.

## Conventions in this manual

- `Monospace` is something you type, a file name, or a setting.
- `SYSTEM` is the folder of shipped files (an upgrade replaces it). `BOARD` is yours (an upgrade never touches it): it is the folder of your board. With several boards each board has a folder of its own, and what this manual says of `BOARD` is true of each of them.
- Console keys are the keys on the C64 Ultimate's own keyboard (F1, F3, ...), not a caller's.
