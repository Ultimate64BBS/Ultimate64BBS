# UDBOARDS: file bases with uploads and downloads (plan)

> **Status (2026-12-16, audit):** built: ZSEND (43), ZRECV (44), ADOPT (45), XFER (51) and `system/udboards` (`D U K A`).


Status: draft for the owner, 2026-12-11. Nothing is built. Owner's brief: **behave like BOARDS; the only difference is that instead of posts we have
files. Protocol: ZMODEM only, for now.** It replaces the "Downloads" paragraph of `message-bases-plan.md`.

## The idea: a file is a post with an attachment

BOARDS (message bases, `docs/areas.md`, `message-bases-plan.md`) already has everything a file base needs: the tree of folders (5 deep) with bases as
leaves, the list (`L`), the scan (`S`), numbered items (`R n`), the reading prompt, new items (`N`) with a per-caller pointer, a sysop's `D n`, `UD n`,
`E n`, `M n BASE`, `RB`, and the area editor. UDBOARDS reuses all of it. A **file post** is a message whose text is the file's description and which
carries the file next to it:

```
UDBOARDS/<NAME>/BASE.INF, ITEMS, <hex3>/IDX      as in a message base: same 64-byte records, same shards, same read pointer USERS/<acct>/<NAME>.PTR
UDBOARDS/<NAME>/<hex3>/M<5 hex>.TXT              the description (header lines From:, Date:, Subj: = the title, Reply-To:, plus File: <name> and Size: <bytes>)
UDBOARDS/<NAME>/<hex3>/M<5 hex>.BIN              the file itself (named by the message number, so the caller's file name can be anything and cannot clash)
```

The real file name is in the `File:` header (and is what ZMODEM sends); the title in the list is the subject, which defaults to the file name.
`RB` rebuilds the index from the `.TXT` headers exactly as in BOARDS. A response to a file is a response to a post (comments, "works on 64k"), which BOARDS
already does. A file base is told from a message base by its area (UDBOARDS), so the same `base` entry kind in the list is enough; the overlays that
read and post look at the area.

Why this way: the MSGS overlays are at their size limit (MSGS 2,767, MSGS3 3,562, MSGS5 3,575 bytes) and each carries a copy of `mslib` (about 1,000 lines:
paths, `BASE.INF`, index records, the pointer). A separate file-base family would need its own copy of all that plus the transfer protocol, and would
not fit. With the file as an attachment only the **differences** need code.

## Command by command (BOARDS -> UDBOARDS)

| BOARDS | UDBOARDS |
| --- | --- |
| `L` list the boards, number selects, `<` `>` previous and next base, `Q` up, folders, the path in the prompt | the same, unchanged |
| `S` scan the items | the same; the line shows number, **title**, `(+replies)`, and on 80 columns who and when; a `*` marks a file that is held for approval (sysop) |
| `R n`, `R n/k`, `R`, `N` read | the same, the item is shown as **the description with the File: and Size: lines**; `N` lists what is new since the caller's pointer |
| reading prompt: ENTER next, P/Q pass, R respond, A again, L last, `?` | the same, with **`D` download this file** added (ZMODEM send) |
| `P` post: subject, editor, `.S` | **`P` upload**: ZMODEM receive first, then the title (default: the file name) and a description in the editor. `.S` saves |
| `RES` respond to the message read last | the same (a comment on the file) |
| `D n`, `UD n` (sysop) delete and bring back a post | the same: the record's deleted flag; the file stays on the card until a purge |
| `E n` (sysop) edit the text | the same: edits the description, the `File:` and `Size:` lines stay |
| `M n BASE` (sysop) copy into another base, then delete | the same, the `.BIN` is **renamed** into the other base (if UCI DOS can rename across folders; else copied in 4 KB pieces: stage 0 finds out) |
| `RB` (sysop) rebuild the index | the same, from the description headers (files without a `.BIN` are flagged) |
| (new) **`DL n`** | **download item n** without reading it first (`DL n,m` a batch, `DL *` everything new: a ZMODEM batch) |
| (new) **`AP`, `AP n`** (sysop) | list the uploads **held for approval** / approve one (clears the held flag, a bit of the record's flags next to deleted) |

`D n` stays the sysop's delete, as in BOARDS, so the download command is `DL`. The area editor (`A`, `AL`, `AT`, `K`, `ML`, `X`) works on the tree as in
BOARDS; `AO` is not needed (a base is made by the first upload, like the first post).

## What C-Net does (menus `udbase`, `udbase0`, help `download`, `upload`, `browse`, `yank`; read 2026-12-11)

The Amiga C-Net upload/download base ("UDbase") is a message base whose items are files, which is the shape chosen here. Its prompt and our mapping:

| C-Net | Meaning | Here |
| --- | --- | --- |
| `B` browse (`BN`, `BA`) | scan titles, pause every 15, then a prompt: `Q`, `R n`, `* n` (select), `n` resume | **stage 4**; stage 1 has `S` / `SN` |
| `D` / `DS` | download (the marked files, too) | `DL n`, `DL` = the marked ones (our `D n` stays the sysop's delete) |
| `*` `*C` `SS` | mark an item, clear marks, show marks | stage 4 with the batch (marks kept per node in the REU) |
| `U`, `U n` | upload; with Zmodem `U n` **resumes** an unfinished file, by anyone | `P`/`U` upload; resume in stage 3 |
| `W n` | write or edit the short description (the uploader) | `E n` for the uploader as well as the sysop |
| `V` validate | the sysop releases a new upload for download | `AP` (same thing: the held flag) |
| `K` | kill an item | `D n` (BOARDS' delete, then purge) |
| `MO` | move to another sub-board | `M n BASE` |
| `AO n` | adopt files from the base's folder | `AO` (already in our area editor; a base can then be filled over FTP) |
| `AT` | edit title and flags | `AT`/`E n` |
| `RR` | repair, rebuild the data | `RB` |
| `TE`, `TR`, `E`, `G` | test, transform, examine an archive, grab (view) a file | **not planned** (no archive tools on a 6502); `G` (view a text file, ASCII or hex) is cheap and stays on the later list |
| `NEW`, `SN`, `RN`, `Z` | new-items date, scan/read new, text search | `N` / `SN` (pointer as in BOARDS); search later |
| `WHY` | after a failed transfer, says why | `WHY`: the last ZMODEM error of the node (a few bytes in the REU state) |
| `YA` (yank) | pack new messages for offline reading | not a file-transfer matter (a QWK-like pack: not planned) |
| credits, ratios | upload credits | not in version 1 |
| `EP` default protocol | the user picks Xmodem/Ymodem/Zmodem | not needed (ZMODEM only) |

C-Net asks for the file name and a short description **before** the transfer ("if you are using Zmodem the names come with the file, so you have the
option of skipping that"). The same here: ZMODEM sends the name, the description is asked after, and `W`/`E n` fixes one later. An upload is credited
(listed to callers) only when it has a description, is finished and is validated: our held flag is that last rule.

## Stage 0 findings (2026-12-11)

1. **The command table is full.** Read from the real board: `$B600-$BDFF` has data to its last bytes (the last records are `MINES` and `RANDIMG` of the
   P-Files area). A new area's menu does not fit. The tail `$BE00-$BEF3` (244 bytes) is free but `CMD_END` is a page number, and a bigger table also
   needs `bd_tab` (`$BEF4`) moved. Two ways: **(a)** UDBOARDS as a **folder tree inside the BOARDS area** (folders and bases take no area slot and no
   table room; the file bases' extra commands `DL`, `AP`, `WHY` go into BOARDS.MEN as three records and are refused in a message base), with main-menu
   key `U` jumping into that tree; **(b)** its own area, which costs about 300 bytes of table, found by moving `bd_tab` and raising `CMD_END`. (a) matches
   "behave like BOARDS" best and costs nothing; (b) is cleaner for the sysop. **Decided by the owner, 2026-12-11: (b), UDBOARDS is its own area.** The table then needs about 600 bytes more (the BOARDS area's table is 618; the file-base one can drop `AL`-style duplicates). Real figures: the table region is `$B600-$BFFF` = 2,560 bytes, used 1,941, `bd_tab` (268) sits at its end, so **moving `bd_tab` out frees 619 bytes: just enough, with no room left for any later area**. The scalable way is to keep each area's table in the REU and copy the current area's into the resident table on entering it (a few core bytes in `area_go`/`area_back`, to be paid for like the transfer hook). Stage 1 starts by choosing between those two.
2. **The core hook for a transfer is small.** Keys are consumed in the per-node pass at `src/board.asm:3102` (`cmp #B_SWAIT / beq swait_key`, ...); a
   `cmp #B_XFER / beq xf_run` plus `xf_run: lda #1 / ldx #OVL_ZMODEM / jmp ov_run` is **about 11 core bytes**. Headroom is 4: **7 bytes must be freed**
   (candidates: the `_eb`..`_eb5` compare chain at `board.asm:3330-3350` could become a table with `lg_st`, which is already a list of those states).
3. **Raw bytes are free.** `node_write` / `node_getc` carry any byte; the relay handles telnet binary mode (and `$FF` doubling).
4. **Disk speed (from `docs/measurements.md`, 2026-11-29, 1 MHz):** open a file 10-12 ms (firmware, the same at 64 MHz); with the file open, seek+read 512
   bytes 13.7 ms (6 ms at 64 MHz). A 4 KB REU window per node costs one open plus eight reads: about 120 ms per 4 KB at 1 MHz, so about 30 KB/s for a
   download from disk: more than a caller's TCP round trips allow with a 1 KB window. Writes were not measured (`dos_write` exists): **measure in stage 1**.
   One open file at a time: a node's transfer reopens for each 4 KB window; a second node's transfer takes its turn between windows.
5. **Rename, copy and free space.** `src/dos.asm` has no rename, copy or free-space call. The UCI DOS command set has rename and copy (`$0A`, `$0B` in the
   Ultimate command interface list, **not yet verified on the board**) but no free-space query. Plan: `M n BASE` copies in 4 KB windows through the
   REU if rename across folders fails; free space is controlled by a per-base size cap and a total cap in `BBS.CFG`.
6. **One overlay window per transfer** is enough: the node's state (offset, window, CRC, error text, file name) is one 256-byte page in the REU, like
   the editor's `ED_ST`.

## Core bytes freed first (owner: "option 2, free the core bytes first"), 2026-12-11

- **Done:** terminal detection (`detect`, ANSI probe, Backspace, 40/80 columns: 225 bytes, used once per call) moved from the core into HELP.OVL as op 2
  (`dt_entry`; HELP.OVL is 725 of 3,584 bytes; core hook `_det` now `lda #2 / ldx #OVL_HELP / jsr ov_run`). **Core headroom went from 4 to 228 bytes.**
- **Table swap (option 2) DONE 2026-12-11 (tested on the real board by the owner):** see CLAUDE.md. Core headroom 160, INIT.OVL 3,486 (`ur_load` moved to HELP.OVL op 3). Original analysis:
- **Table swap (option 2) is bigger than the hook suggested.** Start-up discovers the areas by reading `area NAME` entries out of the tables compiled so far
  (`_areas`, `ai_reg`, `ar_par` in INIT.OVL, 3,573 of 3,584 bytes), so all tables are in RAM while they are built, and `ar_tab`, `cmd_load` (a reload
  of one area), `ovl_init` lines 848 and 1159 and `ovl_menu` line 130 read them there. Swapping needs: compile each area into one slot, find its child areas
  right then, stash the compiled table in the REU (per board bank offset), `ar_tab` = REU offset, and `cmd_mset` fetches the caller's table before each
  command (about 0.7 ms for 600 bytes; no cache, because callers in different areas alternate). Core about +20 bytes; INIT.OVL needs room made (the
  compile loop moves to a new overlay). Doable, a stage of its own (stage 0b), with `cmdsim`, `cfgsim` and the area scenarios of `boardsim` as the tests.
- The cheaper step in between: move `bd_tab` (268 bytes) and raise `CMD_END`: 619 bytes, just enough for UDBOARDS and nothing after it.

## What the code already gives us (checked 2026-12-11)

- **Raw I/O needs no core change.** `node_write` (`src/mux.asm`: X = node, A = length up to 253, data at `ZP_SRC`) sends bytes as they are in one DATA
  frame; `node_getc` reads the node's input ring as it is. The relay does the telnet side (binary mode, `$FF` doubled toward the caller, commands
  stripped), so the board sees plain 8-bit bytes both ways (`Ultimate64BBSRelay` README).
- **One DATA frame per node per main-loop pass**, 253 bytes at most (`mux-protocol.md`). A pass with data costs about 1.6 ms to read and 1 ms to write
  (`measurements.md`): the board is not the limit, the caller's link is.
- **The state of a node's transfer must live in the REU** (the editor's `ED_ST` is the model); transient buffers are shared and valid only within one
  pass (the rule of the v100-v126 audit, `decisions.md` 2026-12-11).
- **UCI DOS has one open file at a time**: each pass opens, seeks, reads or writes, closes (as `GFILE.OVL` streams a file in 250-byte pieces). Speed of
  open/seek/read/write is **not measured yet**.
- **Muffling** (`n_muf`, `MUF`): online messages and mail notices must not reach a caller during a transfer.

## What needs new code

1. **`B_XFER`**, a node state that runs every pass (read bytes, send frames, time-outs). A hook in the pass dispatch that calls `ov_run`: about 8-10 core
   bytes, with core headroom at **4 bytes** (paid for by moving something else out of the core).
2. **ZSEND.OVL and ZRECV.OVL** (slots 43 and 44): ZMODEM send and receive, each with the shared routines assembled in (an overlay cannot call a library
   overlay and get control back). About 5-6 KB in all.
3. **Hooks in the MSGS overlays**, a few bytes each: the reading prompt's `D` key (MSGS5.OVL, 3,575 of 3,584 bytes: something moves out to make room), `P`
   becoming "receive the file first" (MSGS2.OVL chains to ZRECV, which chains back), the `DL`/`AP` entries (BOARDS.MEN-style entries on the UDBOARDS menu,
   handled in MSGS4.OVL or a new small overlay), the file lines in `R` (MSGS.OVL/MSGS5.OVL).
4. **The area** (see Stage 0 finding 1: a folder tree inside BOARDS needs no table room; the text below is the own-area variant): UDBOARDS next to MAIN, PFILES, GFILES and BOARDS (main menu `U`, today "under construction"), its menu `UDBOARDS.MEN` with
   `entry BASE` lines. **The 2 KB command table is nearly full and each area costs entries**: stage 0 checks how much room is left (symptom of
   overflow: "Unknown command" for the last area).

## ZMODEM: start from the owner's Image BBS module (found 2026-12-11)

`D:\GitHub\ImageMods\Zmodem` (MIT, the owner's own): a native 6502 ZMODEM for Image BBS, **send and receive, single files and batches**, in
2,153 lines of ca65 (`src/zmodem.s`) that fit in 2.8 KB at `$C000`. It has an **Ultimate Net build (`NET`)** for exactly our setup (a C64 Ultimate, the network
driver, the relay handling telnet): downloads are staged **in the REU** and streamed with `ZCRCG` and `ZRPOS` going back into the REU; uploads ask for an 8 KB
window. It is tested against real `sz` and `rz` (lrzsz) through a py65 harness (`test/harness.py`, `tests.py`) at about 2,300-2,550 cps. Known limits that carry over:
CRC-16 only (no ZBIN32), resume of a download is refused (the CRC-32 probe gets a never-matching answer), the exact file size must be known before `ZFILE`
(SyncTERM needs it; the Image module reads the file twice, the NET build reads it once into the REU). What changes in the port: 64tass syntax instead of
ca65, `node_getc` / `node_write` (per node) instead of the SwiftLink and file 131, UCI DOS (`dos_*`) instead of Kernal files, a per-node state page in the REU
instead of the BASIC input buffer, and a per-pass entry (`B_XFER`) instead of a blocking loop. The harness is reused for `tests/zmodemsim.py`, with real `sz` and
`rz`. This replaces most of the "about 5-6 KB, written from scratch" estimate and a lot of the risk.

## ZMODEM (the only protocol for now)

- **Both directions.** Download = the board sends (`ZRQINIT`, `ZFILE`, `ZDATA` subpackets, `ZEOF`, `ZFIN`, `OO`); upload = the board receives (`ZRINIT`,
  `ZFILE` in, `ZRPOS`, data in, `ZEOF`, `ZFIN`). Batches (`DL n,m`, `DL *`) are several `ZFILE`s in one session. The caller's terminal (SyncTERM,
  Qodem, Tera Term, minicom, most C64 terminal programs) starts its side when it sees our header.
- **CRC-16 only**: `ZRINIT` does not announce `CANFC32`, so senders use 16-bit CRCs. A 32-bit frame from an odd sender is refused (`ZNAK`) or computed:
  decided in stage 0. CRC-16 uses a 32-byte nibble table (about 40 cycles a byte).
- **ZDLE escaping** (`$18 $10 $90 $11 $91 $13 $93`, and `CR` after `@`), hex (`ZHEX`) and binary (`ZBIN`) headers.
- **Flow control by a window**: `ZRINIT` announces a receive buffer (1 KB) so the sender ends a subpacket with `ZCRCQ` and waits for `ZACK`; the node's
  input ring is 255 bytes and `mux_poll` asks the relay for no more than fits (`nr_max`), so TCP holds the rest back. Download: send a window, wait for
  `ZACK` or `ZRPOS`.
- **Recovery**: `ZRPOS`, time-outs (10 s), five `Ctrl-X` abort, `ZSKIP`, resume of an upload from the end of the part we hold.

## Uploads, limits and storage

- An upload is received into the base as the next message number (`M<hex>.BIN`); while it is received the record does not exist, so an aborted upload
  leaves only a stray file that `RB` or a purge removes. After a good transfer the caller is asked for the title and the description, then the record
  is written. **Held for the sysop** (flag next to deleted; `S` and `R` hide it from callers) until `AP n`, unless the caller's level is high enough
  (per base). A file with the same `File:` name as one in the base is refused (case-insensitive).
- Per base: a download level, an upload level and a maximum upload size (in `BASE.INF`, set by the area editor). No credits and no ratios in version 1.
- **Free space on the card is unknown** (no UCI call found yet): stage 0 looks for one, otherwise the size cap is the only protection.

## Stages (each ends with something that can be tested)

0. **Measure and decide (done 2026-12-11, see "Stage 0 findings"; what is left: write speed, rename and copy on the board, 32-bit CRC yes or no)**: UCI DOS open/seek/read/write and rename (across folders) times, a block round trip through the relay, the free-space question,
   the room in the command table, which core bytes to free for `B_XFER`, CRC-32 yes or no. No features.
1. **The area and the bases**: UDBOARDS, its menu, file bases, the file lines in `R`, `S` marks, `mkbase.py` for file bases (a sysop puts files
   there over FTP and `RB` indexes them), `N`. Scenarios like the message-base ones.
2. **Download**: `B_XFER`, ZSEND, the reading prompt's `D`, `DL n`, batches, muffling. `tests/zmodemsim.py`: a Python ZMODEM receiver over the mux
   simulator checks the file against its SHA-256, with dropped and corrupted subpackets, `ZRPOS` and an abort.
3. **Upload**: ZRECV, `P` as upload, title and description, hold and `AP`, duplicate and size checks, resume, aborts leaving no half file. The same test
   client as a sender.
4. **Later**: `DL *` for what is new, counters (most downloaded: needs a field: the record has 1 spare byte), credits or ratios if wanted, a daily
   limit, other protocols only if asked.

## Open (defaults I would take)

1. The download command is **`DL`** (BOARDS' `D n` stays the sysop's delete).
2. Uploads are **held for the sysop**, a per-base level auto-approves.
3. **All terminals** (ANSI, ASCII, PETSCII: the raw path skips the translation; a PETSCII caller needs a terminal program that speaks ZMODEM).
4. Main-menu key **`U`** opens UDBOARDS.
5. The file size and download count are not in the 64-byte index record (63 of 64 bytes are used): `S` shows the title; the size is in the description
   header. A count needs the spare byte or a shorter subject.

## Files under their own names, ADOPT (2026-12-11)
- An upload is stored as `UDBOARDS/<base>/<name>` (in the folder of the base itself, next to `_BBS` and the post folders; was `FILES/<name>` until 2026-12-11) (the name as the caller's program sent it, 31 characters at most, control characters dropped; the disk refuses
  the rest). The post (`M<hex>.TXT`) keeps the `File:` and `Size:` lines; `DL n` opens the file by the `File:` name. A name that is there already is refused
  ("Name exists."), nothing is overwritten. The list shows the first 12 characters of the name and the size.
- A description is not required: an empty save posts the file. Leaving the editor without saving (`.A`, or `A` in the visual editor) deletes the file
  (ZRECV.OVL op 3), unless it was adopted (`e_ad`, ED_ST+$9A).
- `A` inside a base (ADOPT.OVL, slot 45; AREAED hands over): no argument lists the files of the base's folder (not its `_BBS` and post folders) that no live post names (the first 12 characters are compared),
  numbered; `A n` or `A name` reads the size from the disk and opens the description editor; saving posts it. Put the file there by FTP first.
- `KL n` kills a sub-board at the area level (K kills a file inside a base).
- DL and U run outside the list: their messages go to the caller with node_puts and then the prompt (ob_msg wrote to an unset pointer and left the caller waiting).
- Speed: about 20,000 cps up and 23,000 down; FTP does 280 KB/s. The time goes into the BBS socket path (rx_byte, view_rx, ring_putc per byte), see the measurements of 2026-12-11.
