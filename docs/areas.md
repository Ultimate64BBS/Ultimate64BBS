# Areas (P-Files and other sub-menus)

An **area** is a menu of its own: a numbered list of entries (games, other areas), its own prompt, and `Q` to go
back. The first one is **P-Files**, reached with `P` from the main menu; it lists **ANSI Games**, which lists the
PFiles you install (see `pfile-sdk.md`; Minesweeper, for example, is a PFile in its own repo). The shipped
P-Files area lists nothing until you add an entry (`A`). Areas are plain text files: no rebuild is needed to add one.

```
Main:  p            -> P-Files            -> 1  ANSI Games      -> 1  Minesweeper
                       prompt "P-Files:"     prompt "(1) ANSI Games:"
```

## Files

Every area has a folder of its own: **`PFILES/`, `GFILES/`, `BOARDS/`, `UDBOARDS/`** (the menu in `SYSTEM/<AREA>/_BBS/`, the rest yours in `BOARD/`, see `layout.md`). Folders and message bases made inside an area
are folders of that area (`PFILES/GAMES`, `BOARDS/GENERAL`), and the area, folder or base makes its directory when it is created or first entered. Names are 8 letters and digits at most, unused in their area.
There is no `FILES` folder any more (2026-12-12): the programs of PFiles and the files of file entries are directly in the area's or folder's folder, one folder each: `PFILES/MINES/MINES.PF`, or `PFILES/GAMES/MINES/MINES.PF` for a PFile that the Games folder names (the pictures and data files of the PFile go in its folder too, and so does its saved `MINES.BIN`). The PFiles listed by the main menu are directly in the board's folder (`<NAME>/<NAME>.PF`). `FILES` is a name the area editor refuses. `scripts/migrate_layout.py` moves an old board.
What an area or folder keeps for itself is in its **`_BBS`** folder (meta only, never content) under fixed names:

| File | Contents |
| --- | --- |
| `_BBS/INDEX.MEN` | the commands of the area, same format as `MAIN.MEN`; its presence makes the folder an area. (An area with only an `INDEX.LST` is also an area: it takes the commands of the area it was opened from.) |
| `_BBS/INDEX.LST` | the entries the area commands `A`, `AL`, `AT`, `K`, `ML`, `X` and `AO` write (`BOARD/<AREA>/_BBS/`); the board makes it, none ship. At start-up the board keeps the text of each list in the REU (bank 100, at most 2,047 bytes and 60 entries per list) and reads it from there when the list is shown: a list can be long, it costs no program memory |
| `_BBS/ENTRY.ANS`, `.P80`, `.P40`, `.ASC` | optional art shown when the area or folder is entered (MCI codes allowed): `.ANS` for ANSI callers, `.P80` then `.P40` for PETSCII (40 columns: `.P40` only), `.ASC` for the rest; no file, no art |

An area's entries are `ITEM` lines of its `INDEX.MEN`. The list is built from them, numbered in file order, and
only entries the caller's level reaches are shown and numbered.

## `_BBS/INDEX.MEN`

```
TITLE  9  title (1) ANSI Games         the prompt text: "(1) ANSI Games:" (default: the area's name)
?, H, HELP  0  entry MENU              help: lists the commands that have a ZM<name> section in MODULE.TXT
Q, BACK  0  back                       Q goes up one level, Q! goes straight to the main prompt
L, LIST  0  list                       show the area again (art and list)
#  0  select                           a number runs that entry of the list
ITEM  1  pfile MINES Minesweeper       <level> <kind> <NAME> <description>
```

- `ITEM <level> <kind> NAME description`: the kind is required (2026-12-09; there is no guessing any more) and is one of
  `pfile` (starts the PFile `<the area>/NAME/NAME.PF`, in `BOARD` or else `SYSTEM`),
  `area` (opens the area NAME (its `_BBS/INDEX.MEN`)) or `file` (shows `NAME.ANS`, `.P80`, `.P40` or `.ASC` from the area's or folder's own folder, any size; the name
  may have 12 letters; the file is streamed to the caller, so there is no size limit). Only `pfile` and `area` entries are compiled into
  the command table; `file` entries are read from the list when needed.
  The number is the lowest level that sees the entry. The line must be named `ITEM`. The old word `item` is not an action any more.
  A base can have two: `ITEM 1/2 base NAME title` = read level 1 (sees, enters, reads, downloads), write level 2 (post, respond, upload); one number is both. Sysop commands stay at 3.
  The write level is in `rg_pw+7` of the node (bit 7 set) when the base is entered (AREALST `as_nb`); MSGS2 (P, RES) and XFER (U) check it. `A`, `AL`, `AD` ask Name, Title, Level (`0-3` or `1/2`), then **Create it? (y/N)**: nothing is made before the Y (the title waits in the REU, AREAED3 ops 4-6).
- The main menu enters an area with `P, PFILES  1  area PFILES`.
- Files need **CRLF** line endings.
- Names are up to 8 letters and digits (a `file` entry may have 12). A board holds **8 areas** (the main menu counts as one) and **16 PFile parts**.
- `?` at the main menu lists the commands that have a `[ZM<name>]` section in `MODULE.TXT`, for example `[ZML]` and `[ZMQ]`. In an area (a list, a folder or a
  message base) the sections are `[ZB<name>]` instead (`[ZBL]`, `[ZBP]` = Post, ...): the same name means other things there (`P` is P-Files at the main menu and Post in a base).
  Add a section for every command you want shown.

## Folders

An area has 8 slots on a board (MAIN counts), so groups of entries are **folders**, not areas: `ITEM 0 folder GAMES Games` in an area's list. A folder is a list of its own
(`PFILES/GAMES/_BBS/INDEX.LST`, its art `_BBS/ENTRY.ANS` etc.) and takes no slot. The caller enters it with its number, the prompt
shows `[P-Files/Games]`, `Q` goes up (`Q!` to Main). Folders nest up to 5 deep. **A PFile listed in a folder** is found in the area's folder or the folder's own (`PFILES/MINES` first, then `PFILES/GAMES/MINES`); INIT compiles the
entries of the first-level folders behind the area's own, so the PFiles are loaded and named, and remembers the folder of each. **Art:** `_BBS/ENTRY.ANS` (`.P80`, `.P40`, `.ASC`) of an area or folder is shown when the caller **enters** it
(by number, by its command, or by `Q` back up into it, `<` or `>`), not when the list is shown again (`S`, `L`, after a PFile).

**`S` and `L` are the same command** in P-Files, G-Files and Boards (`L, S  0  entry BASE E`): they list the entries of the place the caller is in (PFiles, files, bases) when it has any, and
otherwise its folders, so a number always means "that item of the list on the screen". `<` and `>` go to the previous and next folder (`entry BASE P` / `BASE X`). Inside a base `S` scans the
threads and `L` lists the other boards (`BASE L`, Boards only). The area editor works on the list in view: inside a folder `A`, `K`, `AT`, `ML`, `X`, `AO` change the folder's list; **`AL name [0-3] [title]`** (in the area) adds a
folder and makes its list.

## Message bases

`ITEM 0 base NAME title` in an area's list (or a folder's) is a **message base**; it takes no area slot. The shipped BOARDS area
(`SYSTEM/BOARDS/_BBS/INDEX.MEN`, main menu `B`; file bases are UD Boards, `U`) is the list of them. Folders nest up to 5 deep, so a tree of boards works.
Inside a base (the prompt shows the path and `(n)title`):

| Command | What it does |
| --- | --- |
| `L` | list the boards (the list the base is in); the caller stays in the base |
| `S` | scan the items (threads): number, subject, `(+replies)`, and on 80 columns the author and date; the 40-column (PETSCII) list leaves out author and date |
| `<` `>` | previous and next base of the list (folders are passed over; "No such board." at the ends) |

In a folder of P-Files, G-Files or Boards, `<` and `>` (entries `BASE P` / `BASE X` of the area's menu) go to the previous and next folder of the list the folder is in (the last and the first stay where they are).
| a number | go to that board of the list |
| `R n`, `R n/k`, `R`, `N` | read item n, the k-th response of item n (`R 3/2`), the next message of the thread, what is new. A message is shown after a line `Item n` or `Item n/k`, then the key prompt (below) |
| `P` | post: asks the subject, then the line or visual editor, `.S` to save |
| `RES` | respond to the message read last (subject "Re: ...", a `Reply-To: n` line) |
| `Q` | back to the list the base is in |
| `M n BASE` | (level 3) copy message n into the base BASE (its name as in the list; the base may be new) as a new root, without its Reply-To line, then kill it here (`K`); its replies stay behind |
| `E n` | (level 3) edit the text of message n in the line editor (entry `CE`, MSGS3.OVL, slot 39): the header lines stay, `.S` writes the file again, `.A` aborts; the line editor is used even on an ANSI terminal |
| `RB` | (level 3) rebuild the index and BASE.INF from the message files (header lines From:, Date:, Subj:, Reply-To:); a response to a message that is gone becomes a root, the deleted flag is kept, the reply counts include deleted responses |
| `K n` | (level 3) kill message n for good (2026-12-13): the file is deleted and the index record stays as a deleted link, a response also counts down its thread's reply count; the readers skip deleted records. There is no undelete, and no `D` or `UD` in a message base (in a file base `D` and `U` are download and upload) |
| `TAG`, `NET` | (level 3) the echo tag and the network of the base (`TAG.INF`, `NET.INF` in `_BBS`), see `message-ranges.md` |
| `NM` | (level 3) netmail out |

**The reading prompt (MSGS5.OVL, slot 41; `R`, `N` are the entries `CR`, `CN` of CC.OVL):** after a message "There has been n responses." (a first post), then `More responses. Respond, Pass, or ENTER to continue>` or, on the last one, `End of item. Respond or Pass>`. One key answers: ENTER the next response (at the end it leaves), `P` or `Q` pass (leave), `R` respond (the response is posted as with `RES`), `A` the message again, `L` the last response, `?` the keys. Not built yet: `N`, `OV`, `S`, `Y`, `.`, `+/- n`, `</> n`.

**Items:** a thread is an *item* (C-Net: items and responses). Only the first post of a thread has an item number (1, 2, 3, ...), shown in `S`/`L`; the responses are counted inside the item (`n/1`, `n/2`). `K`, `E`, `M` take the same `n` or `n/k`. The message numbers stay inside (file names, `Reply-To:`). A base made before 2026-12-10 has no item numbers: run `RB` in it once.

Data: `BOARDS/<NAME>/_BBS/ITEMS` (item n -> the number of its first message, two bytes each, little endian), `_BBS/BASE.INF` (next number and newest root, hex), `_BBS/<hex2>/IDX` (64-byte index records, 512 to a shard),
`<hex2>/M<5 hex>.TXT` (the message), and each caller's read pointer `USERS/<acct>/<NAME>.PTR`. Message numbers are 16 bit.
`scripts/mkbase.py` builds a base from a text file; the first post to a new base makes its folders. Not built yet: the sysop
`SN`, `RA`/`SA`, `DROP`/`JOIN`, a base editor. Design: `docs/message-bases-plan.md`.

## Adding a game

1. Put the PFile in `BOARD/<AREA>/<NAME>/<NAME>.PF` (`AREA` is the area that will list it, or `BOARD/<AREA>/<FOLDER>/<NAME>/<NAME>.PF` for a folder's list; build the PFile with `sdk/pfbuild.py`).
2. Add the entry with `A` (it lists the PFile folders that can be added; "No folders to add." when there are none) or write `ITEM  0  pfile <NAME> <description>` to the list (`.LST`).
3. Restart the board (or F5). Start-up compiles every area and loads every PFile it names.

## Adding an area

Create `CGFX/_BBS/INDEX.MEN` like the one above, then add `ITEM 1 area CGFX CGFX Games` to the list of the area that opens it. (An area takes one of the 8 area slots; a folder, made with `AL`, takes none.)

## Leaving

`Q` in a PFile returns to the area it was started from and shows its list again. In an area `Q` goes to the
parent (P-Files, then Main) and `Q!` straight to Main.

## The area editor (sysop, in the area)

`A` adds an entry (in a G-Files area one file; `A` alone lists the folders or files that can be added; **the name is asked first** and refused when it is taken ("Name in use."), capitalised, A-Z and 0-9 only, 8 characters, before the title is asked), `AL` adds a folder (made at once with its `INDEX.LST`; `AD` is an older name for it that AREAED still understands, but no shipped menu has it; in the Boards and UD Boards areas `A` adds a base), `AT n`
changes the title and level of entry `n`, `ML` moves, `X` alphabetizes, `AO` adopts every file of the area's folder that the list does not
have yet (one `file` entry each, the name as the title). `K` removes entries: `K 3` one (a file or folder entry then asks "Delete files too? (y/N)": one key answers, no Enter; yes deletes the files, and for a folder its directory too),
and a set removes list entries only (their files stay): `K *` all, `K 2-5` a range, `K 1,4,7` a list, `K 1-3,7` both. The level of a new
entry is asked last (0-3; Enter keeps what is shown). Names of a PFile or an area are 8 letters; of a file entry 12.

## Limits to know (2026-12-13)

- **The command tables.** Only MAIN and GLOBAL are resident (`$B600-$B8FF`); each area's table is compiled by INIT at `CMD_S` (`$8800`) and kept in REU bank 102 (8 pages per area), and `ar_get` fetches the caller's area into the slot `CMD_P` (`$B900`, 1,280 bytes at most) before each command. An area table over 1,280 bytes drops its last entries without a message: a PFile entry then says "Unknown command". A table is good for one pass only: nothing may keep a pointer into it.
  Each command name (`L`, `LIST`, `S`, ...) costs a record, so the shipped area menus carry one name per command (`A`, `K`, `S`, `<`, `>`); keep an alias you add to the ones you need.
- **List and help lines.** The help screens put two columns on 80 columns and one on 40: a name is 9 characters at most and a description 23 (`MODULE.TXT`, the sections `[ZB...]`, `[ZM...]`, `[ZH...]`). The header bar of a list (`[ALH]`) is as wide as the terminal when it keeps the `^Q.39}` tab
  (the board puts the width in it).
- **Core RAM** is nearly used (headroom 22 bytes on 2026-12-13, `python3 scripts/memmap.py`); INIT.OVL (3,469) and the other overlays under 3,584 bytes: VISED 3,583, ED 3,579, MAIL 3,578, MSGS5 3,572 are the tightest.

## Terms (2026-12-11)

Use these words, in the help, the prompts, the manual and the code comments:

- **area**: a top-level place the main menu opens (Boards, UD Boards, P-Files, G-Files). One command table each.
- **folder**: a list inside an area that groups other folders and bases. It holds no posts. Folders nest (5 deep).
- **base**: the container of posts. A *message base* (in Boards) holds messages; a *file base* (in UD Boards) holds files, each with a description post.
  "Sub-board" and "subboard" are old words for a base: do not use them in screens (`add a base`, `remove a base`).
- **post**: one item of a base: a message, or a file's description (the file itself is stored in the base's own folder; the base's `BASE.INF`, `ITEMS` and index are in its `_BBS` folder, the posts in the numbered folders next to it). `R n` reads a post, `P` posts.
- **entry**: one line of an area's or folder's list (an `ITEM` line): a folder, a base, a PFile or a file. The number in the list is the entry's number.
- **title**: the entry's display name (one title everywhere: list, grid, prompt).
