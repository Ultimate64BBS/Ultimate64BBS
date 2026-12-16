## Ultimate64 BBS 0.6.0

A conference with rooms and private chat, Last Callers, News, a Voting booth, a BBS list, a new user list (usernames, no email), PFiles loaded on demand, and a documentation audit.

### Upgrading from 0.5.0
- **The user list changed format (version 2).** Accounts are 256-byte records with a username (`First.Last`, the real name) and no email; there is no `PROFILE.TXT` any more. **The old `USERLIST.BIN` is not read: delete the accounts first** and register again (`docs/userlist-plan.md`).
- **Overlay files are named `NN-NAME.OVL`** (NN is the slot). **Delete `SYSTEM/OVERLAYS` before copying the new release**, or an old file in a slot would load beside the new one. The core holds no overlay names any more.
- **FidoNet packets are in `PROF/FTN/IN` and `PROF/FTN/OUT`.** The F3 Networks page takes up to eight networks (`FTN1.CFG` to `FTN8.CFG`; `D` deletes one) and the importer reads all eight.
- A board's own `MODULE.TXT` for MAIN, GLOBAL, BOARDS and AREAED may need the new sections (conference, `LC`, News, Voting, `TERM`); copy only the sections you change.
- Deploy the PRG and **all** overlays from the same release, then do a cold start. The overlays are shared by all boards; there are no per-board overlays yet.

### New
- **Conference (`J`, `CONF`):** rooms (the lobby, up to three of the sysop's rooms in `[CCROOMS]`, and private rooms made with `/R`), `/L /R /W /WH /Q /?`, whisper, address, yell and action lines (`-name`, `+name`, `!`, `=`), `/MU` and `/HI`, `/OLM`, `/X` (your own settings), `/XR` (the room menu: topic, names, access, doors, capacity, chaos, lurk timeout, entry and exit messages), `/IN` and `/UN` (also for an account that is not on), `/PA`, `/NA`, and `/CO` and `/PE` for the sysop. An idle caller in a private room moves to the lobby.
- **Private chat:** `CC name [reason]` pages a caller and puts you both in a room of two.
- **Last Callers:** `LC` shows the last ten calls (handle, from, logon, minutes online); art in `LOGON/LASTCALL.*`, and `{#1 LC}` shows the list inside any screen.
- **News (`N`):** one message base in the area `NEWS` (the sysop posts), with an unread count after the logon.
- **Voting booth (`V`, `VOTE`):** topics are messages, two to eight choices, results, a vote can be changed; one base in the area `VOTING`.
- **BBS list (`L`, `BBSLIST`):** a list of boards callers can add to, 20 to a page, search, and the sysop can add, edit and delete. The entries are your own (`PROF/BBSLIST.LST`). This zip contains a seed list in `SYSTEM/BBSLIST/` by mistake: it is the Golden Temple's own data, not part of the product, and later releases leave it out. Delete that folder if you do not want the entries.
- **User list v2:** a username (`First.Last`), handle or username at the logon and in mail, hard delete (`D` twice), no email.
- **PFiles:** up to 250 per board, loaded on demand (the 16 slot limit is gone); `REL n` reads one from the card again without an F5; `api_mode` 2 for real-time games.
- **Netmail through `MS` and `MR`:** an address in `MS` sends netmail; `RN=` sends the username.
- **`TERM`:** the terminal type and columns for one call.
- **Under the hood:** 52 overlay files (slots 16-18 and 24 are in bank 66, 19-23 and 25-31 are free), core headroom 192 bytes. The manual has chapters on the conference, Last Callers and FidoNet; the docs were audited against the code (every overlay slot, bank and size).

### Fixed
- `/?` in the conference printed nothing; the `/X` texts showed literal control codes; "NEWB  Added." had two spaces; the K confirmation screen went missing when an unstripped `MODULE.TXT` overflowed its slot.

### Not verified on real hardware
- Private rooms with a second real caller (only tried in the simulator), the 04:00 trigger of the nightly maintenance, and the 40 column PETSCII form of Last Callers.

The manual is `U64BBS-0.6.0-manual.pdf`; checksums are in `SHA256SUMS.txt`.
