# Ultimate64 BBS

**A multinode BBS for the Commodore 64 Ultimate, modeled after C-Net Amiga and modernized for ease of operation.**
Several boards with several nodes on one C64 Ultimate. Telnet and SSH callers. Open source (MIT).

![Ultimate64 BBS: multiple boards with multiple nodes on one C64 Ultimate](https://raw.githubusercontent.com/Ultimate64BBS/Ultimate64BBS/main/docs/images/multiboard.png)

## Projects

| Repository | What it is |
| --- | --- |
| [**Ultimate64BBS**](https://github.com/Ultimate64BBS/Ultimate64BBS) | The BBS itself. Several boards on one C64U, four caller nodes, C-Net style screens with MCI commands, an autobooting Kernal ROM, and the P-File SDK. Written entirely in 6502 assembly (64tass). |
| [**Ultimate64BBSRelay**](https://github.com/Ultimate64BBS/Ultimate64BBSRelay) | The telnet and SSH relay. The C64U can only dial out, so the BBS connects to the relay and callers connect to the relay. Windows service with an installer. |
| [**Ultimate64BBSPFiles**](https://github.com/Ultimate64BBS/Ultimate64BBSPFiles) | P-Files for the board. Minesweeper is the first. |
| [**Issues**](https://github.com/Ultimate64BBS/Issues) | Bug reports and ideas. |

## Get started

1. Install the [relay](https://github.com/Ultimate64BBS/Ultimate64BBSRelay/releases/latest) on a machine the C64U can reach.
2. Unzip the [BBS release](https://github.com/Ultimate64BBS/Ultimate64BBS/releases/latest) onto the C64 Ultimate and run `U64BBS.PRG`. The first run opens the F3 setup, where you set the host and add a board.
3. Read the sysop manual that comes with the release (`U64BBS-<version>-manual.pdf`).

You need a Commodore 64 Ultimate (firmware 1.2.1) with UCI enabled and a REU of 1 MB or more. With several boards, plan one MB of REU per board.

## What you get

- **Multiple boards, multiple nodes.** Every board has its own accounts, mail, screens, menus and modules, and its own name and colour. Boards never see each other.
- **Sysop-friendly.** Screens are plain text files with MCI commands; edit them and reload with F5, no rebuild.
- **Any terminal.** ANSI, ASCII or PETSCII at 40 or 80 columns, detected per call.
- **Fast.** Runs at up to 64 MHz, with the REU doing the heavy lifting.
- **P-File SDK.** Write your own games and programs for the board.

All of it is MIT licensed. Issues and pull requests are welcome.
