# Interview questions for the sysop manual

Answer in any order, short is fine. The manual chapters are in this folder; please mark anything that is wrong.

## Requirements
1. (answered: C64U, firmware 1.2.1 promised)
2. (answered: flash, SD and USB all work from one data path; flash is said to be faster, not benchmarked)
3. (answered: 1 MB is required for DMA file transfers; recommend the full 16 MB)
4. (answered: validate with all of them, then use the one you like best)

## Relay and network
5. (answered: the sysop's decision; most use a Windows PC on the home LAN)
6. (answered: router port forwarding for telnet and/or SSH)
7. (answered: the board logs the caller off and the node is free again at once, and the board automatically reconnects to the relay)

## Installation and upgrades
8. (deferred: needs feedback from real installers; add a troubleshooting section once it arrives)
9. (answered: the only migration step is to compare the old SYSTEM with the new one and style new keys in BOARD)

## Operation
10. (answered: callers page the sysop; the sysop breaks in with F2 and F5 at will)
11. (answered: the daily log, backups of BOARD, disk space)
12. (answered: none so far)
13. (answered: EA, item 6 Level; what level 2 may do is up to the sysop, set per command in the .MEN files)

## Customising
14. (answered: test on a second instance, FTP the file to the live board, press F5)
15. (answered: a full customising chapter)

## Audience
16. (answered: people new to BBSes)
17. (answered: nothing to leave out)

## Please review (written from the source, not tested)
18. (partly answered: no fixed set, use what you want to display; still please check the codes, arguments and variable numbers)
19. Reference: commands: are the descriptions right, and (answered: J joins a conference, CC is now the private chat, `CC name [reason]` (2026-12-15); G, L, N next, then B, U, V)
20. (answered: in the files they are the real control characters; the backslash (the pound sign on a C64) is only a stand-in)

## Power and autoboot (please confirm)
21. (answered: it is in the Ultimate's power menu)
21b. (answered: the path is Commodore+RESTORE, F2, System Settings, Power, Power On After Power Loss = On)
22. (answered: any KERNAL works; the board now ships its own boot KERNAL, written from scratch: `roms/u64bbs_kernal.bin`)

## Several boards (written 2026-12-07 from the source; please check)
23. The add-board screen: the owner's note listed a "List name" row; the code (ovl_bedit.asm) has Folder, BBS name, Color, IP-Relay, Active, then Add and BACK, and the board list shows the BBS name. Is there still a separate list name?
24. Does a board show a state such as `failed: <reason>` in the F3 list? The code shows only `on` and `off`; the manual says a board with a missing folder cannot start.
25. What does F5 reload when several boards run: only the board in view, or the board in the core at that moment? (`reload` in board.asm does not switch boards first.) The manual says only that it is not done for every board.
26. Is the nightly maintenance run for the board in the core only? The manual says it is not yet run for every board.
27. Does a change in the F3 board list or active flags take effect only at the next start? The manual says so.
28. `Overlays 15` on the boot console: counted as the 14 overlays of the preload list plus INIT; SHA (resident) is not counted. Is that the intended meaning?
29. An overlay file in a board's own `OVERLAYS` folder is still looked up by the loader at preload (for the board in the core then) and shared. The manual says per-board overlays are not possible yet and shows the folder in the file reference as "only the first board's folder is read": please confirm or remove.
30. `Board N Folder` on the boot console: is N counted from 1 as in the F3 list?
31. REU size: banks of board n are 16 x n higher; the manual says 2 MB serves two boards and 4 MB four. The paging tune (bank 10) is per board since 2026-12-11 (26, 42, 58); the node banks 3-8 are shared. Confirm that nothing else (for example the board's PFile stores) outgrows 16 banks per board.
