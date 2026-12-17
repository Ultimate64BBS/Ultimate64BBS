# Installation

## What a release contains

A release has these files:

| File | What it is |
| --- | --- |
| `U64BBS-<version>.zip` | the board: unzip it onto the Ultimate's drive |
| `U64BBS-<version>-manual.pdf` | this manual |
| `SHA256SUMS.txt` | the checksums of the release files |

The zip holds `U64BBS.PRG` (the program), `roms/u64bbs_kernal.bin` (the boot ROM) and the folder `U64BBS/SYSTEM` (shipped screens, menus, overlays and the area
editor). It holds no `BOARD` folder: that is yours.

## Installing

1. **Prepare the Ultimate.** In its menu enable the **Command Interface** with its network target, and enable a **16 MB REU**
   (set the full size; the board refuses to start with less). Make sure the Ultimate has a network address.
2. **Unzip the release** onto the Ultimate's flash (`/flash`) or SD card (`/sd`) so that `U64BBS.PRG` and the `U64BBS`
   folder sit side by side: `/flash/U64BBS.PRG` and `/flash/U64BBS/SYSTEM/...`. Any way of getting the files there works:
   FTP, USB, or the SD card in a PC. A C64 file system expects upper case names.
3. **Run the program.** Start `U64BBS.PRG` from the Ultimate's file browser (or `LOAD"U64BBS",8,1` and `RUN`).
4. **Set it up.** The first run has no machine file and opens the setup menu on the C64's own screen. Set the relay, add your
   first board (its folder, name and colour; a folder next to `SYSTEM` such as `/FLASH/U64BBS/BOARD` is safe, an upgrade only replaces `SYSTEM`), switch IP-Relay **Enabled** to `Y` and choose RUN (see *Configuration*, and *Adding a board* in the chapter on several boards for the screens in order). The release build starts at once.
5. **Start the relay** and connect with a terminal program. The first account to register becomes the sysop.

Each board makes what it needs in its own folder the first time it is needed: the accounts (`USERLIST.BIN`), one folder for each account under `USERS` (profile, mail and security question), the PFiles' stores next to their programs, and the daily log in `LOG`. There is no `DATA` folder.

## The first caller is the sysop

At the logon prompt type `NEW`. The first account created gets level 3 (sysop); every later account starts at level 1 (user) at once; set it to 0 with `EA` to hold an account back (see *Accounts and security*). You can also log on at the console with F8, which logs
on as the sysop without questions once an account exists. Before any account exists F8 lets you register at the console, which is the way in while the relay is not up yet. A new account is level 1 and can use the board at once: `UL` lists the accounts and `EA`, item 5, changes a level; level 0 can read the news, vote, see `WHO`, the user list and the last callers, and send feedback, and level 1 adds mail and posting (level 0 is for an account you want to hold back).

## Updating to a new release

**Back up first.** Back up your machine regularly, and always before you make any change, an upgrade included (at least `BOARD`, every board's folder, and the machine file; see *Backup* in the chapter *Operation*).

Then log everyone off and stop the board, delete `SYSTEM/OVERLAYS` (the overlays are named `NN-NAME.OVL` by slot: an old file in a slot would load beside the new one), and replace `U64BBS.PRG` and the `SYSTEM` folder with those of the new release. Start the program again: the build number on the boot screen shows the new version. Your settings (`/FLASH/CONFIG`), the accounts
and logs (`BOARD`) and everything of yours (`BOARD`) are not in the release and stay as they are. F5 on the console
reloads the screens without restarting; a new program or overlay needs a restart. Never edit files in `SYSTEM`: put your
version in the same place under `BOARD`, so an upgrade can replace `SYSTEM` safely.

**The one migration step:** before you replace `SYSTEM`, keep a copy of the old one. After the upgrade, compare the old `SYSTEM` with the new `SYSTEM` (a file comparison tool such as WinMerge or `diff` is enough) and look for new keys: sections added to a `MODULE.TXT`, new screens and new menu lines. A new section shows in the stock style until you write your own version of it in `BOARD`, so a board with its own look should style each new one to match. Nothing else needs converting: accounts and data are not changed by an upgrade.

Always replace the program and **all** the overlays together from the same release: an overlay is made for one build of the
board and is refused by another.

## Power and unattended running

A board is most useful when it is up all the time, so plan for power cuts and reboots.

- **Use a UPS if you can.** Put the Ultimate, the PC that runs the relay, and your router and modem on an uninterruptible
  power supply. A short outage then does not drop callers or the board, and a long one gives you time to shut down
  cleanly.
- **Auto power on.** Configure the Ultimate's firmware to power on by itself after power is restored, so the board
  comes back after an outage without you being there. On the C64 Ultimate press **Commodore + RESTORE** (the Ultimate's menu),
  then **F2** (the settings), and choose *System Settings*, *Power*, and set *Power On After Power Loss* to **On**.
- **Start the board automatically.** After power-on the Ultimate shows its menu, so something has to start `U64BBS.PRG`.
  The board comes with a small **boot KERNAL**, `roms/u64bbs_kernal.bin` (8 KB). It was written from scratch for this
  board (its source is `src/boot.asm`), so it contains no Commodore code and can be shared freely. At reset it sets the
  hardware up, reads `/FLASH/U64BBS.PRG` through the Ultimate Command Interface, and starts the board, with no one at the
  keyboard and no countdown. The board switches the KERNAL and BASIC ROMs off as soon as it starts, so it does not need
  anything from them. To use it:
  1. Copy `u64bbs_kernal.bin` to the `roms` folder of the Ultimate's flash (unzipping the release does this).
  2. In the Ultimate's menu, *C64 and Cartridge Settings*, set *Kernal ROM* to `u64bbs_kernal.bin`.
  3. Do a **cold start** (power off and on, or reboot the Ultimate): a plain reset does not load a new KERNAL file.
  If the program cannot be read (for example the file is missing), the border flashes red and the read is tried again.
  If the board quits, the boot KERNAL starts it again. You can still use any other KERNAL and start the board by hand.
- **Do not use a cartridge (`.crt`) image for this.** A cartridge image takes over the machine in a way that blocks the
  Ultimate Command Interface (UCI), and the board needs UCI for the network and the file system. A custom KERNAL does not
  have that problem.
- Run the relay as a service (it is, by default) so it also comes back by itself, and give the PC power-on-after-failure
  in its own firmware.
- Test the whole chain once: pull the power, restore it, and watch the board come up and a caller connect.

## Quitting and restarting

The board does not write to any file while nobody is logged on, so in practice a hard reboot (power off and on, or a reset of the Ultimate) is safe at those times. If callers are online, wait until they have left, or accept that you will cut them off, and the file a caller was in the middle of saving may be lost.

**Avoid rebooting during the maintenance hour** (04:00 unless you changed `HOUR` in `MAINT.CFG`; see *Operation*): the nightly maintenance deletes old log files then, and a reboot in the middle of it is best avoided.

RUN/STOP + RESTORE quits the board and returns to BASIC. RUN/STOP alone does not stop the board (during a local call it ends
the call).
