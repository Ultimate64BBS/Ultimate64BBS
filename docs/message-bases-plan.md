# Folders, message bases and file bases: plan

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
MODULES/AREAS/<AREA>/<AREA>.MEN         the commands of the area (shipped for PFILES and GFILES)
MODULES/AREAS/<AREA>/<AREA>.LST         the area's list: ITEM lines (folders, and entries that are not in a folder)
MODULES/AREAS/<AREA>/<FOLDER>/<FOLDER>.LST   the list of one folder (its own ITEM lines)
MODULES/AREAS/<AREA>/<FOLDER>/FILES/    the files of its `file` entries (NAME.ANS .P80 .P40 .ASC)
MODULES/AREAS/<AREA>/<FOLDER>/<FOLDER>.ANS (.P80 .P40 .ASC)   optional art shown above the folder's list
MODULES/AREAS/<AREA>/<NAME>/<NAME>.PF   a PFile program (kept flat in the area, whatever folder lists it: the names are unique on the board)
DATA/BASES/<NAME>/                      a message base (NEXT, INDEX, M<5 hex>.TXT)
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

- Messages: `DATA/BASES/<NAME>/M<5 hex>.TXT`, in the board's own data folder (isolated per board). Same text format as mail: `From:`, `Date:`,
  `Subj:`, optional `Reply-To:`, a blank line, the text, CR after every line. Unknown `Key:` lines are kept as they are, so a later network can add
  `Msgid:` and `Origin:` without a conversion.
- `NEXT` (the number the next message gets) and `INDEX`, fixed 48-byte records (number, from, date, subject, reply-to, flags), written when a message
  is posted, deleted or moved. `L` reads the index only; opening 10 files for a page would be slow. `X` rebuilds it from the message files.
- Read pointers: one small text file per caller, `DATA/USERS/<acct>/MSGPTR`, lines `NAME hex`, keyed by the base's name (reordering or removing
  bases never shifts anyone's pointer). An account delete (`ud_wipe`) removes it with the rest.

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
3. Sysop tools (`D`, `M`, `E`, `X`) and `K`/`ML` for bases.
4. Tests and docs (`areas.md`, `data-layout-plan.md`, manual chapters 6 and 8), the PETSCII 40-column list.
5. Downloads (descriptions, then transfer), counts of new messages at the logon, search, a network format.

## Open

- The core: 18 bytes. Stage 0 needs a per-node byte and a few instructions in `area_go`/`area_back`; measure first, then decide what to move into
  an overlay or into the console code at `$A000` (4 bytes of room there).
- Should a folder be able to hold folders (depth 2)? Not in version 1; the state would become a stack.
- Anonymous or handle posts? (`From:` is the caller's name, as in mail.)
- Quoting the message in a reply: the editor has no quote command today; skip in version 1.
- A level to read and a level to post: the entry's level is both in version 1; a separate post level is an `ITEM` field later.
