# Folders, message bases and file bases: plan

> **Status (2026-12-16, audit):** built (stages 1 and 2, 2026-12-10; later stages in `decisions.md`). History in the text: MSGS2 is slot 36 and MSGS3 slot 39, the `DATA/` paths are gone (`layout.md`), and the 'Downloads (later)' section is superseded by UD Boards.


Status: plan, 2026-12-09, for the owner to approve. Nothing built. Follows `area-types-plan.md`, `areas.md` and `gfiles-plan.md`; reuses the mail
pieces (`ovl_mail.asm`, the line editor ED.OVL, `data-layout-plan.md`).

## Decisions so far (owner, 2026-12-09)

- Areas stay few and simple: **P-Files, G-Files, Boards, Downloads** (plus MAIN). No growth into hundreds of areas.
- Message bases come first, file bases (upload/download) later, text only at first: no binary transfer protocol yet.
- One file per message in the base's folder (easy to back up and edit over FTP).
- Version 1 of the bases: public bases (read, post, reply) and sysop tools (delete, move, edit). The message format stays open for a network
  (FidoNet and the like) later; nothing is built for it.

## The idea: an area is a type, a folder is data

An **area** is a type: a command set and a kind of entry. It takes a slot in the area table (8 slots on a board, MAIN counts as one). The board
has five: MAIN, PFILES, GFILES, BOARDS, DOWNLOADS. That count does not grow.

A **folder** is a named list inside an area: a group of entries with a title. It takes **no area slot**. The caller's current folder is one value
per node; the prompt shows the path as it does now (`[G-Files/ANSI Animation]:`), `Q` goes up one level. Depth is one: an area holds folders and
entries, a folder holds entries.

```
Boards                       G-Files                    P-Files
  Local                        ANSI Animation             Games
    General  (base)              ART  (file)                Minesweeper (pfile)
    For Sale (base)              ...                        Wheel Of Fortune
  FidoNet                      Text Files                 Tools
    Texas    (base)              ...                        ...
    Commodore
```

An entry kind is one of: `pfile`, `file`, `base` (messages), `folder`. An area's own list can mix folders and entries (the folder lines first).

## Files

```
DATA/<AREA>/<AREA>.MEN         the commands of the area (shipped for PFILES and GFILES)
DATA/<AREA>/<AREA>.LST         the area's list: ITEM lines (folders, and entries that are not in a folder)
DATA/<AREA>/<FOLDER>/<FOLDER>.LST   the list of one folder (its own ITEM lines)
DATA/<AREA>/<FOLDER>/FILES/    the files of its `file` entries (NAME.ANS .P80 .P40 .ASC)
DATA/<AREA>/<FOLDER>/<FOLDER>.ANS (.P80 .P40 .ASC)   optional art shown above the folder's list
DATA/<AREA>/<NAME>/<NAME>.PF   a PFile program (kept flat in the area, whatever folder lists it: the names are unique on the board)
DATA/<NAME>/                      a message base (NEXT, INDEX, M<5 hex>.TXT)
```

Folder names are unique on a board, like areas and PFiles (8 letters and digits), so the editor and the lists need no path.

## Messages

An entry `ITEM  0  base GENERAL General discussion` opens the base: prompt `[Boards/Local/General]:` and

| Command | Does |
| --- | --- |
| `L` | list the headers, 10 to a page: number, from, date, subject |
| `N` | read the messages new since this caller last read the base (the pointer moves on) |
| `R n` | read message `n`; `R` alone reads the next |
| `P` | post: asks the subject, then the line editor (ED.OVL); saved on `.S` |
| `A` | reply to the message just read: subject `Re: ...`, header `Reply-To: n` |
| `Q` | back to the folder |
| sysop: `D n`, `M n BASE`, `E n`, `X` | delete, move to another base, edit (back into the line editor), rebuild the index |

- Messages: `DATA/<NAME>/M<5 hex>.TXT`, in the board's own data folder (isolated per board). Same text format as mail: `From:`, `Date:`,
  `Subj:`, optional `Reply-To:`, a blank line, the text, CR after every line. Unknown `Key:` lines are kept as they are, so a later network can add
  `Msgid:` and `Origin:` without a conversion.
- `NEXT` (the number the next message gets) and `INDEX`, fixed 48-byte records (number, from, date, subject, reply-to, flags), written when a message
  is posted, deleted or moved. `L` reads the index only; opening 10 files for a page would be slow. `X` rebuilds it from the message files.
- Read pointers: one small text file per caller, `DATA/USERS/<acct>/MSGPTR`, lines `NAME hex`, keyed by the base's name (reordering or removing
  bases never shifts anyone's pointer). An account delete (`ud_wipe`) removes it with the rest.

## Scale design (owner, 2026-12-10): many sub-boards, many posts each, many replies each, loaded as they are shown

The rule: **nothing is held in RAM or the REU in proportion to the number of messages**. Every command seeks into the files and reads what it shows
(a record is 64 bytes, a window 256 bytes), so a base of 50,000 messages costs the same to open as one of 5. The only per-caller state is a few
numbers (current base, the page cursor, the message last read) in the node's state page in the REU (as mail keeps the editor's state).

**Sub-boards.** Folders already scale: a list is read from the disk each time it is shown (60 entries to a list, a folder in the area's list, a
base in a folder's list), so BOARDS can hold 60 folders of 60 bases (3,600 bases) with no table in the core. A base's name is 8 letters and digits,
unique on the board.

**One base on disk** (`DATA/<NAME>/`, 512 messages to a shard because `dos_seek` addresses 64 KB):

```
BASE.INF            NEXT (hex 5), LASTROOT (hex 5), title; small, rewritten on a post
<hex3>/             shard number = (message number - 1) / 512
  IDX               512 records of 64 bytes: record i is at i * 64 (a seek, no scan)
  M<5 hex>.TXT      the message text (From:, Date:, Subj:, Reply-To:, blank line, text), as the mail format
```

**The 64-byte index record** (so listing never opens a message file): flags (1: deleted, root), root (3), parent (3), next in thread (3), previous
root (3, roots only), last reply (3, roots only), reply count (2, roots only), from (12), date ("12/09 14:32", 11), subject (22, zero ended).

**Threads are chains, so every page is a handful of seeks:**
- `L` (list the threads): start at `LASTROOT`, follow `previous root` ten times, newest first, each line shows number, from, date, subject and `(+n)`
  replies. `L` again continues with the next ten (the cursor is in the state page), `L <number>` starts at that root.
- `R <n>` reads message n (opens `M<n>.TXT`, streams it in 256-byte windows through the node's output, Space stops it; the header is built from the
  record). `R` alone reads the next message of the thread (the `next in thread` link), and when the thread ends, the next root.
- (`T`, a thread list, was dropped 2026-12-10: C-Net has no such command; `R` follows the thread.)
- `N` reads what is new: messages with a number above the caller's pointer, oldest first, in number order (the thread header shows when a reply is
  read out of its thread). The pointer moves as messages are read.
- A post writes the file, then the record in its shard (a seek and a write), then links it: a root sets `previous root` and `LASTROOT`; a reply sets
  `next` of the thread's last message, and the root's `last reply` and `reply count`. A new shard folder is made when the number crosses 512.
- Read pointers: `DATA/USERS/<acct>/MSGPTR`, lines `NAME hex5` (one line per base the caller has read), read and rewritten on a read or a post.
- Delete only sets the flag and unlinks it (`X` rebuilds the index and links from the message files if something goes wrong); no shifting, no
  renumbering.

**What does the work:** MSGS.OVL (slot 38: enter, `L`, `R`, `T`, `N`), MSGS2.OVL (slot 39: post, reply, the sysop tools). The base is entered as a
folder-like entry (`n_fold` = 2 for a base), the prompt shows `[Boards/Local/General]:`, the list view is MSGS.OVL (AREALST op 24 hands over), and
`R`, `N`, `T` are `entry BASE R` lines in BOARDS.MEN (one core hook for the letter B). The core change is about 7 bytes.

**Stage 1 is built (2026-12-10):** `MSGS.OVL` (slot 38) with `L`, `R`, `T`, `N`; the `base` entry kind (`ITEM 0 base NAME title`, in an area's list or a folder's); BOARDS area (`system/data/boards/BOARDS.MEN`, main menu `B`); message numbers are 16 bit (65,535 to a base), a message is streamed from its file as read; the pointer is `DATA/USERS/<acct>/<NAME>.PTR`. `scripts/mkbase.py` makes a base (BASE.INF, IDX, messages) from a text file, to be copied to `DATA/`. Not yet: posting, replies, the sysop tools, the base editor (bases are listed by hand in the list file), colours in the message header.

**Stage 2 (write side) and C-Net style movement are built (2026-12-10).** Modelled on the C-Net help and menus (`D:/SysText/help/base`, `scan`, `read`, `ranges`; `menu/base`): **L lists the boards** (the list the base is in, the caller stays in the base), **S scans the items** (the threads), `<` and `>` (PREV, NEXT) go to the previous and next *base* of that list (folders are passed over; "No such board." at the ends), a number goes to that board of the list (the prompt shows "(n)title"), Q (BACK) to the list the base is in, RN (the same as N) reads what is new. Posting: `P` (POST) asks the subject, `RES` (RESPOND) answers the message read last (subject "Re: ..." and a `Reply-To: n` line); both run through the line editor (or the visual one) and `.S`. The pieces: BOARDS.MEN `entry CP` / `entry CPR` (CC.OVL op 1 sees the `P` and chains to MSGS2.OVL op 29, CC.OVL had room), MSGS2.OVL (slot 36: ask the subject, op 3; deliver, op 9), MAIL.OVL's deliver forwards to MSGS2 when `e_pur` is 2 (the editor chains to MAIL when `e_ovl` was cleared by a help or abort question). A post writes the message file, the index record (a new shard folder when needed), the thread links (the thread's last message, the root's last reply and reply count, the previous root for a new root), BASE.INF, and moves the caller's pointer when he had read everything. `mslib.asm` is the code MSGS.OVL and MSGS2.OVL share (paths, index records, pointer, output). The command names `<` and `>` need the core's `cmd_isname` to accept them (+4 bytes of core). Not built yet: the sysop tools (delete, move, edit), `SN` (scan new), `RA`/`SA` (all boards), DROP/JOIN, the base editor.

**Stages (replaces the list above for bases):** 1 read side with `L`, `R`, `T`, `N`, the shards, links and pointers (a base is made by a script or the
sysop tool; messages by the test helper); 2 post and reply; 3 sysop tools; 4 tests and docs.

## Downloads (later, the same shape)

`ITEM ... file` entries in folders of DOWNLOADS, with a description file per entry; the caller can read the description and, in a later step,
transfer. Upload goes to a holding folder the sysop approves. Not planned in detail until the bases work.

## How the board keeps it

- At start-up INIT reads every list (areas and folders) into the REU, as it does for areas now (`ai_stash`, bank `LST_BANK`, 8 pages of 256 bytes
  per list). Lists are numbered per board: areas 0-7, then folders. A board gets **32 lists** at first (5 areas + up to 27 folders); more is a
  question of REU banks, not of RAM: the table is read from the REU, not held in the core. (REU is 16 MB.)
- A list stays at 2,047 bytes and 60 entries. A folder of 60 bases or 60 files is the normal size of a BBS list.
- The caller's current folder: one byte per node (`n_fold`, 0 = the area's own list), reset when the area is left. AREALST.OVL shows the list of
  the area or of the folder (op 24) and selects an entry (op 25), as now; a `folder` entry sets `n_fold` and shows the folder's list.
- The prompt text comes from the TITLE line of the folder's list; the path is built by the overlay.
- The area editor (`A`, `AL`, `AT`, `K`, `ML`, `X`, `AO`) works on the list in view (the folder's if inside one). A new `AF NAME title` adds a
  folder: it makes `<FOLDER>/` and `FILES/`. `K` on a folder entry offers to delete its list and files (as it does for a file entry's files).

## Code and size

| Piece | Where | Risk |
| --- | --- | --- |
| `folder` and `base` kinds in `nx_item`, the list view, the select | AREALST.OVL (672 bytes: room) | small |
| `n_fold` per node, the path in the prompt, `Q` goes up a level | core (**18 bytes of headroom**) + MENU.OVL | tight: free some core first, or keep the level in the area table's spare bytes |
| `ai_stash` for folders (a list per folder) and a folder table (name -> list number) | INIT.OVL (3,517 of 3,584 bytes) | tight: part of the table can live in the REU |
| MSGS.OVL (new slot 38): enter, `L`, `N`, `R`, pointer, index | overlay | about 3.5 KB; a second overlay for the sysop tools |
| The post: ED.OVL hands to MSGS on save (a new purpose next to mail's, `e_pur`) | ED.OVL (3,576 of 3,584) + MSGS.OVL | a few bytes may move to ED2 |
| The area editor: `AF`, folder-aware `A`/`K` | AREAED/AREAED2 (3,536 and 3,534) | tight: new overlay slot for the folder commands |
| MCI: prompt with the base's name; the "new in base" count (later) | core, later | |
| Tests | `boardsim`: folder enter and `Q`, post, list, read, pointer, delete, move; `cmdsim`: the new kinds | |

## Stages

**Stage 0 is built (2026-12-09)**, with one change from the text below: the folder's list, art and files are flat in `AREAS/<FOLDER>/` (not under the area), and the PFile programs of a folder are in the folder of the **area** (`AREAS/PFILES/<NAME>`). The folder's list is read from the disk each time it is shown (REU bank 101, per node), INIT compiles the folder's entries into the area's table. Games and ANSI Animation are folders on the Golden Temple board.

0. **Folders for what exists.** `folder` kind, `n_fold`, the prompt path, `Q` up; the editor's `AF`; ANSI Animation and Games become folders of
   G-Files and P-Files (their lists move to `<AREA>/<FOLDER>/<FOLDER>.LST`; the PFile programs move from `AREAS/GAMES/<NAME>` to `AREAS/PFILES/<NAME>`;
   `AL` stays for a real sub-area if one is ever wanted). Frees two area slots at once: **3 of 8 used, MAIN, PFILES, GFILES**.
1. **Boards, read side.** The `base` kind and the BOARDS area; MSGS.OVL with `L`, `R`, `N`, `Q`, the index and the pointer; `A` in a folder adds a
   base; one base made by hand over FTP for the first test.
2. Posting and replying through the line editor.
3. Sysop tools (`D`, `M`, `E`, `X`) and `K`/`ML` for bases. **`D n` / `UD n` built 2026-12-10** (MSGS2.OVL ops 30/31, `entry BASE D` / `U` in BOARDS.MEN, AREALST `as_list` hands over; flag 2 in the index record, the root's reply count follows); **`RB` (the plan's `X`) built 2026-12-10** (MSGS.OVL `ms_rebuild`; `lnk_rep`/`inf_put` moved to mslib; boardsim `base_rebuild_scenario`: zeroed IDX and no BASE.INF come back byte for byte); **`E n` built 2026-12-10** (MSGS3.OVL, slot 39; `entry CE` through CC.OVL; MAIL.OVL deliver -> MSGS2 op 9 -> MSGS3 op 33 writes the file; boardsim `base_edit_scenario`); **`M n BASE` built 2026-12-10** (MSGS3.OVL op 34: copy as a root, Reply-To dropped, then MSGS2 op 30 deletes; boardsim `base_move_scenario`). Stage 3 is done.
4. Tests and docs (`areas.md`, `data-layout-plan.md`, manual chapters 6 and 12), the PETSCII 40-column list. **Done 2026-12-10** for what is built (boardsim `bases_scenario`, `base_post_scenario`, `base_add_scenario`; the scan drops author and date below 60 columns); the docs gain the sysop tools when stage 3 is built.
5. Downloads (descriptions, then transfer), counts of new messages at the logon, search, a network format.

## Open

- The core: 18 bytes. Stage 0 needs a per-node byte and a few instructions in `area_go`/`area_back`; measure first, then decide what to move into
  an overlay or into the console code at `$A000` (4 bytes of room there).
- Should a folder be able to hold folders (depth 2)? Not in version 1; the state would become a stack.
- Anonymous or handle posts? (`From:` is the caller's name, as in mail.)
- Quoting the message in a reply: the editor has no quote command today; skip in version 1.
- A level to read and a level to post: the entry's level is both in version 1; a separate post level is an `ITEM` field later.
