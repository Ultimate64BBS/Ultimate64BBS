# System requirements

## Hardware

| Item | Requirement |
| --- | --- |
| Computer | A Commodore 64 Ultimate (C64U), set to **64 MHz** (the board is made for that speed), with **firmware 1.2.1**, which is the version the board is promised to work with. Other firmware versions and the Ultimate 64 are not tested. |
| REU | A **16 MB REU**, enabled in the Ultimate's menu (set the REU to its full size). The board refuses to start with less. |
| Command Interface | Enabled, with its **network target** (the Ultimate Command Interface, UCI). The board talks to the network and to its drive through it. |
| Storage | The Ultimate's flash, an SD card or a USB drive. The board runs from one data path (the BBS folder in setup), and all of them work. Flash is said to be faster but this has not been benchmarked, and since all are fast you are unlikely to notice a difference; flash is the default. All file names are FAT32 safe and there are no REL files, so put it wherever you like and move it later if needed. Back it up regularly. It needs room for the board's folder (the program and its overlays take well under 1 MB; accounts, mail and logs grow with use). |
| Network | The Ultimate connected to a network that can reach the relay. |

## Software

- The **telnet relay** (a separate program, [github.com/Ultimate64BBS/Ultimate64BBSRelay](https://github.com/Ultimate64BBS/Ultimate64BBSRelay)) running on a PC,
  server or router that your callers can reach and the Ultimate can connect to. It listens for callers and for the board.
- Callers need only a **telnet or SSH client**. Terminal programs that show ANSI colour (such as SyncTERM) give the best
  result. Every terminal type has been tested. Use all of them to check the experience your callers get, then use the one you like best yourself (SyncTERM in ANSI and in
  PETSCII mode, a real C64 terminal, PuTTY or any SSH client). A Commodore terminal program connecting at 40 or 80 columns gets PETSCII screens.

**Emulator (untested).** The board may be compatible with the [UE2-C64U-Emulator](https://github.com/Jondalar/UE2-C64U-Emulator), but this has not been tested yet. The supported platform is a real C64 Ultimate.

## Limits

| Limit | Value |
| --- | --- |
| Callers at once | 4, plus the local console (node 0) |
| Accounts | up to 255 |
| PFiles | up to 250 images per board, loaded on demand (a PFile has up to 8 parts of 4,080 bytes) |
| Areas | 8 (the main menu counts as one); folders and message bases inside an area take no slot |
| Terminal types | ANSI, ASCII, and PETSCII at 40 or 80 columns |

## What the board does not need

- No disk drive or IEC device: files live on the Ultimate's flash or SD card.
- No KERNAL or BASIC: the board switches the ROMs out and uses its own console and interrupt code.
