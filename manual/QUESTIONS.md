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
9. (answered: the only migration step is to compare the old SYSTEM with the new one and style new keys in LOCAL)

## Operation
10. (answered: callers page the sysop; the sysop breaks in with F2 and F5 at will)
11. (answered: the daily log, backups of LOCAL, disk space)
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
19. Reference: commands: are the descriptions right, and (answered: J joins a conference, CC is an alias that may become user-to-user chat; G, L, N next, then B, U, V)
20. (answered: in the files they are the real control characters; the backslash (the pound sign on a C64) is only a stand-in)

## Power and autoboot (please confirm)
21. (answered: it is in the Ultimate's power menu)
21b. (answered: the path is Commodore+RESTORE, F2, System Settings, Power, Power On After Power Loss = On)
22. (answered: any KERNAL works; the board now ships its own boot KERNAL, written from scratch: `roms/u64bbs_kernal.bin`)
