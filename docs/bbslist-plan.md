# Plan: the BBS list (2026-12-14, not built)

> **Status (2026-12-16, audit):** built 2026-12-14/15 as BBSL.OVL (57) and BBSM.OVL (58), with the board's own list `PROF/BBSLIST.LST` (the 125 board seed data is not shipped: it is The Golden Temple's own asset, in the GoldenTempleBBS repo, `GOLDEN/PROF/BBSLIST.LST` and `scripts/bbslist_import.py`; the overlays still read a shipped `SYSTEM/BBSLIST/BBSLIST.LST` when one exists) (see the header of `src/ovl_bbsl.asm`). The stages below (a message base, no new code) are superseded; so are the free-slot and headroom figures.


Owner's decisions (2026-12-14): a BBS list the callers keep themselves. **Level 0 reads, level 1 contributes. The sysop does not
approve entries.** Today `L` / `LIST` at the main menu is `screen UNDERCON` (greyed in the grid) and BBS List is one of the
stub areas.

## Stage 1: a message base, no new code (nearly)

The list is an ordinary message base of the Boards area, with the read and write levels the base format already has
(`ITEM 0/1 base BBSLIST BBS List`: read 0, write 1; `docs/areas.md`). One entry = one message:

- Subject = the BBS name. Text = address and port (telnet / SSH), software, sysop, phone or notes (a template shows in the
  editor so the entries look alike).
- Read: `R`, `N`, `P` (list) as in any base; ranges and the index already work (`docs/message-ranges.md`).
- A caller kills his own entry (`K n` today needs level 3: to check whether the base can let the poster kill his own; the index
  record has the poster's account).
- `L` at the main menu enters the base directly (`LIST, L  0  area BOARDS/BBSLIST`-style entry: to check that MAIN.MEN can open a
  base, not only an area) and the grid cell is no longer grey.
- Sysop only: the base is made once in `AL` / `A` (name `BBSLIST`, title "BBS List", level `0/1`).

What this costs: no core bytes, no overlay slot; the grid cell, `MAIN.MEN` line and the base are files.

## Stage 2 (if the free-text entries are not enough): a form and a table

- `A` (add) in the base asks Name, Address (host:port), Software, Sysop, Note, one line each, and writes the message itself, so the
  fields are always in the same order (the editor is not needed).
- The list view shows one row per entry (name, address), the detail view the rest, like the user list (`UL`).
- Duplicate check by address.
- This is a new overlay (about 3 KB: check the free slots, 57-63 are free) and a few core bytes for the hook (headroom 15).

## Open questions

1. Stage 1 first, or straight to the form?
2. May a caller edit or kill his own entry? (the index has the poster)
3. Where in the main grid: as it is (`L`), or also a global command `BBSLIST`?
4. Fields wanted in the form: name, telnet address and port, SSH, software, sysop, location, phone, notes, last verified?

## Source data: the Telnet BBS Guide, December 2026 (`D:\full_Dec_26.txt`, planning only, 2026-12-14)

A monthly free list (telnetbbsguide.com), 18,590 lines, 501 KB, **1,084 BBSes**, "distribute everywhere". One record each, separated by a line of dashes:

```
   NAME
   Last Updated: <date>
   Telnet: host:port    SSH:    WEB:    Email:    Location: City, ST, Country    Dial-Up:
 Software: Mystic   Total Nodes: 10   Login: NEW
   <free text, 145 bytes on average, 4,624 at most>
```

- Software: Synchronet 317, Mystic 202, Custom 71, Enigma 1/2 41, Worldgroup 39, TWGS 35, Wildcat 25, Image BBS 24, WWIV 24, AmiExpress 18, Color 64 14; 85 records mention Commodore or C64.
- **Compact form** (name, telnet address, location, software): 70,677 bytes for all 1,084 (65 bytes on average, 166 at most). With a one-line note of 60 characters about 135 KB: fits the REU, not a message base of 60 entries (`message-ranges.md`).
- Free text and the other fields (SSH 111 records, WEB 276, e-mail, dial-up) are descriptions: too much for the C64 screen as a list, fine as a detail page read from a file.

What this means for the plan:
1. A base of messages (stage 1) holds only what callers type; the 1,084 would be an **import** (a script that makes a data file), not typed.
2. A real list wants a **table file** of fixed records (name 24, host:port 32, location 24, software 12, note) read by number, with a list view (page of 10-20), a sort or filter by software (C64, Mystic, ...) and a detail view. Callers add records (level 1); the shipped list can start with this file's C64 entries (85).
3. Copyright: it is free to redistribute, but ask before shipping their text in `system/`; the guide asks entries to be reported by e-mail when down.
4. Open: import everything or only Commodore/Retro? Check whether the addresses still answer (a telnet test on the board is easy: the board has a telnet client? not known).

## Commodore and Amiga software in the Dec 2026 list (the "Software:" field, 2026-12-14)

Counts are records in `full_Dec_26.txt`. The platform is from the software's own history (marked ?) or from the record's text.

| Platform | Software (records) |
| --- | --- |
| C64 / C128 | Image BBS 24, Color 64 14, C-Base / CBase 14, Centipede 3, Centipede 128 3, `commodore` 8 (generic), EBBS 128 1, Supra 128 1, Petscii BBS 1, VIC-BBS 1, Ironbark 1 (?), UltimateBoard 1 (this board), CGBBS 1 (?), Blue Board 1 (?) |
| C64 and Amiga | C-Net 9, CNet 1, CNet Pro 3, CNet DS2 1 (C-Net DS-2: the C64 original, the Amiga and the later PC ports), `C-Net, Trapdoor` 1 |
| Amiga | AmiExpress 18, Daydream 5, Zeus 3, Excelsior 1, Amiga CBM 1, ABBS 2, NiKom 2, Hermes 2 (?), Reframe 1, HBBS 1 (?), Oasis? no (Atari) |
| Other 8-bit (not Commodore) | Atari 6, Forem ST / XE, Phorem XE, Apple II 2, GBBS Pro 3, ArmBBS 3 (Acorn), Premiere BBS (Acorn) |
| Not Commodore | Vision/3 2 (a PC BBS, Pascal, in the Renegade family), Oblivion/2, Synchronet, Mystic and the rest: they only host Commodore-themed boards |

- Records that **talk about** Commodore or Amiga but run PC software: Synchronet 11 (Commodore) and 5 (Amiga), Mystic 4 and 4, Custom 10 (home-grown software on a C64 or a PC).
- The list already has this board twice: "Golden Temple, The (C64 Ultimate Board)" (UltimateBoard) and a second record "Golden Temple, The (Amiga C-Net BBS)".
- So a Commodore filter on the field alone finds about 110 records; adding the text search (commodore, c64, c128, vic, petscii, amiga) about 160.

- Record of `system/bbslist/BBSLIST.LST` (2026-12-14, 125 Commodore and Amiga boards): `name|host:port|location|software|platform|nodes|ssh|web|phone|login|note`. **The phone column exists but is empty**: the owner chose not to import the guide's dial-up numbers (5 of the 125 have one); callers can fill it in.
- Platform values in the file: `C64`, `Amiga`, `C-Net` (family, platform not known) and `Amiga C-Net` (a C-Net board on telnet port 6800, owner's rule 2026-12-14: 6 records).
- Also `Amiga C-Net` by name: `bbs.catracing.org:6840` (Rats Den, owner 2026-12-14); kept in `AMIGA_CNET_HOSTS` of the import script.
- `C64 C-Net`: a C-Net board on telnet port 6400, 6501 or 8502 (owner's rule 2026-12-14).
- Software `CNet DS2` is `C64 C-Net` too (owner 2026-12-14: DS2 is a version of C-Net).
- Final rule (owner 2026-12-14): C-Net family on port 6400, 6501 or 8502, and software CNet DS2, are `C64 C-Net`; **every other C-Net board is `Amiga C-Net`** (the value `C-Net` no longer occurs). Platform values: `C64`, `Amiga`, `C64 C-Net`, `Amiga C-Net`.
- Owner 2026-12-14: `C64 C-Net` is merged into `C64` (the Software column still says which C-Net). Platform values now: `C64` 80, `Amiga` 36, `Amiga C-Net` 9.
- Owner 2026-12-14: the platform column is the **computer** (C64 or Amiga), not the BBS software (C-Net is software, in the Software column). `Amiga C-Net` is merged into `Amiga`: values `C64` 80, `Amiga` 45.
- Owner 2026-12-14: `C128` is a computer value of its own. Set so far: Reign of Fire III (`call.rofbbs.com:8502`, in `C128_HOSTS` of the import script). The others that look like C128 (11 found) are still `C64`.
- Owner 2026-12-14: the 5 boards that run software built for the C128 (C128BBS.DDNS.NET, Fone Company, Ramifications, Particles!, Time Warp) are `C128` too: 6 with Reign of Fire III. Itchy Butt, Lost Caverns, MadWorld, Microtown and Enterprise stay `C64` for now.
- Owner 2026-12-14: Lost Caverns BBS and MadWorld BBS are `C128` too (8 in all).
- Owner 2026-12-14: `C64U` (the C64 Ultimate) is a computer value of its own; assigned to The Golden Temple (C64 Ultimate Board, `bbs.iswix.com:6502`). Values: `C64`, `C128`, `C64U`, `Amiga`.
- Software name: the guide's `UltimateBoard` is listed as `Ultimate64BBS` (owner 2026-12-14; `SW_NAME` in the import script).
- The C64U record is named plain `THE GOLDEN TEMPLE` (owner 2026-12-14).
