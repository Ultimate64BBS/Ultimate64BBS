# PFile SDK (ABI 1)

A **PFile** is a program area of the board (a game, a file area, a poll, a door) written in 6502 assembly,
that a sysop can copy onto the board and that other sysops can share. It is more than an MCI script: it has
code, per-caller state and stored data. This document is the contract between a PFile and the board.

## What a PFile is, technically

A native overlay with a stable interface. It is assembled for the overlay window (`$E000-$EFFF`), kept in the REU
and brought into the window when a caller does something in it. It does **not** link against the core's labels
(those change every build); it calls the **service table** (below), whose addresses never move.

Limits, all of them hard:

- **4080 bytes of code and constants per part** (the window minus the 16 byte header). A PFile can have up to **8 parts**
  (`NAME.PF`, `NAME1.PF`, `NAME2.PF`, `NAME3.PF` .. `NAME7.PF`: 32 KB of code); see "Parts".
- **One at a time.** The window is shared by every node and every overlay. Between two events another node may
  have swapped it out, so a PFile keeps nothing in its own code area: everything that has to survive an event
  goes into the node's state block or into the store (below).
- **It cannot wait.** A handler runs to the end and returns. No loops waiting for a key, no delays.
- **No disk.** It never opens a file. The store is cached in the REU and written by the board.
- **Other overlays only through the board.** A part calls another part of its own PFile with `api_part`; it cannot
  call another PFile or the board's overlays.
- **Trust.** It is native code with the whole machine open to it. There is no sandbox on a 6510. A sysop installs
  only what he trusts. Packages carry a checksum (`PFILE.INF`) so a copy can be verified against what the author
  published; that proves the file is unchanged, not that it is safe.

## Package (what a sysop receives)

One folder, `BOARD/<AREA>/<NAME>/` (`AREA` is the area that lists the PFile, or `BOARD/<AREA>/<FOLDER>/<NAME>/` when a folder of the area lists it; a PFile of `MAIN.MEN` is directly in `BOARD/<NAME>/`; name: letters and digits, up to 8):

| File | Contents |
| --- | --- |
| `<NAME>.PF` | the code, assembled for `$E000` with the header below (at most 4080 bytes: `pfcheck` refuses more, and the board never loads a part of 4096 bytes or more) |
| `PFILE.INF` | made by `pfbuild.py`: title, ABI, version, size and CRC-32 so a copy can be checked against what the author published |

Install: copy the folder to `BOARD/<AREA>/` (or the folder of the area that lists it) and add an `ITEM` line to that place's list, `_BBS/INDEX.LST` (the area editor's `A` writes it; see `areas.md`):
`ITEM  1  pfile NAME Description`. A PFile can also be started directly by a command line of a `.MEN`
(`G, GAME  1  pfile NAME`). At start (and on F5) the board loads every PFile that is named, with its parts, into the REU (one 4 KB image each, 250 images in all: `pfile.asm` has the layout), and a PFile that is not loaded yet (a list gained its line after the start, or the file was put on the card) is loaded when a caller picks it (INIT.OVL op 5): the board stops for about 75 ms for each image then. An image is 4,094 bytes at most. The PFile's own screens can come from its own folder.

## Header (16 bytes at `$E000`)

```
$E000  "PF"                     id
$E002  .word ABI_VERSION        the service table version it was written for (1)
$E004  .byte 0, 0              reserved
$E006  .word 0                  reserved
$E008  jmp pf_enter             the caller started the PFile
$E00B  jmp pf_input             a line (or key) arrived
$E00E  .byte 0, 0               reserved   (code starts at $E010)
```

The board refuses a PFile whose ABI version is higher than its own. Service-table entries are only ever added
at the end, so a PFile written for ABI 1 runs on every later board.

## Events

| Entry | When | Input | Must do |
| --- | --- | --- | --- |
| `pf_enter` | the caller types the command | AY = the argument typed after the command (zero ended) | initialise `state`, show a screen or text, return |
| `pf_input` | the caller sent a line (or a key, after `api_mode` 1) | AY = the line (zero ended); with `api_mode` 1, A = the byte and Y = 0 | act on it, show the result, return |

Both return **A**: `0` stay in the PFile (the next input comes to `pf_input`), nonzero leave (back to the area it was
started from, or the main prompt). Carry set = error and leaves too, so end every entry with `clc`.

## Parts

A part is one 4 KB image, in its own REU slot, with the same header. Parts are the files `NAME1.PF`, `NAME2.PF`, `NAME3.PF` .. `NAME7.PF` in the folder of the PFile `NAME` (build each with `pfbuild.py src NAME1`, then move `NAME1.PF` next to `NAME.PF`;
the part's `PFILE.INF` is not used). The board reads them at start-up with the PFile. A part's `pf_enter` is the function
entry: it is called with A = the function number the author chose and Y = a byte (`api_part`: A = part 1..7, X = function,
Y = the byte). `api_part` makes the loader:
remember the part in the window, bring in the called part, run its entry, bring the first part back from the REU and
return to it with the carry and A the part left. The cost is two REU transfers, about 8 ms for a 4 KB part. Rules:

- The window is restored from the REU image, so a part's own variables in its code area are lost when it calls
  another part. Anything that has to survive goes into the state, the store or the registers.
- Parts nest to a depth of 3 (the 6502 stack is shared by all nodes' events, an event never holds more).
- The same mechanism is planned for the board's own overlays (`ovl_call` restoring the one that was in the window),
  which would let USERS and REG share code.

## Per-node data

- `PF_STATE` (`$CB00`, 256 bytes) is **this node's** state block: the board copies it in before an event and saves
  it after. A turn-based game keeps its position here. It starts zeroed.
- `PF_SCRATCH` (`$B500`, 256 bytes) is scratch RAM, valid during one event only.
- Zero page: `$FB-$FE` are free for a PFile between two service calls; a service call may change them.

## Service table (`PF_API = $FC00`, 3-byte `jmp` entries)

Registers: A, X, Y as listed; all registers are free to be changed unless stated. Strings end with a zero.

| # | Entry | In | Out | Does |
| --- | --- | --- | --- | --- |
| 0 | `api_putc` | A = character | | print one character to the caller |
| 1 | `api_print` | AY = string | | print a string as it is (no codes) |
| 2 | `api_mci` | AY = string | C=0 | print a string with C-Net codes (`^Y c f` colours, `^Y P n` print direction, raw ESC sequences pass through) |
| 3 | `api_setvar` | | C=1 | not built yet |
| 4 | `api_num` | AY = 16 bit number | | print a decimal number |
| 5 | `api_user` | | AY = handle (zero ended), X = level | the caller |
| 6 | `api_store_get` | A = record 0..63, X/Y = 32 byte buffer | C=1 empty | read a record of the PFile's store (a used record starts with a byte <> 0) |
| 7 | `api_store_put` | A = record 0..63, X/Y = 32 byte buffer | | write a record (kept in the REU, saved to disk) |
| 8 | `api_rand` | | A = 0..255 | a random byte |
| 9 | `api_clock` | | AY = `YYYY/MM/DD HH:MM:SS` (19 characters, not zero ended); C=1 no clock | the Ultimate's clock; copy what you keep |
| 10-11 | `api_nodes`, `api_msg` | | | not built yet |
| 12 | `api_mode` | A = 0 line, 1 single keys, 2 single keys that do not wait for the timer | | line editing or every byte at once. With 1, this caller's keys wait while an `api_after` timer is pending; with 2 they are read meanwhile (a real time game: Pac-Man). Pair 2 with `api_flush` after each key, so a held key does not queue up |
| 13 | `api_cls` | | | not built yet |
| 14 | `api_part` | A = part 1..7, X = function, Y = a byte | A and carry as the part returned; C=1, A=0: no such part | run a part of this PFile (see "Parts") |
| 15 | `api_term` | | A = 0 ASCII, 1 ANSI, 2 PETSCII; X = columns | the caller's terminal |
| 16 | `api_flush` | | | drop the keys that arrived and wait (a held arrow key: only the last move counts) |
| 17 | `api_area` | | A = the caller's area, X/Y = its name | the area the caller is in (the area editor uses it) |
| 18 | `api_menu_read` | PF_SCRATCH = `NAME.LST` or `NAME.MEN` (capitals and digits, 5 to 12 characters in all; it is looked for in the `_BBS` folder of the area or folder the PFile was started from: `INDEX.LST`, `INDEX.MEN`) | AY = its text (in the transient buffer); C=1 not there | read the list or menu of an area |
| 19 | `api_menu_write` | PF_SCRATCH = `NAME.LST` or `NAME.MEN`, AY = the text | C=1 failed, or a `.MEN` that is there already | write the list or menu of an area |
| 20 | `api_module_ok` | AY = a name (8 characters at most) | C=0 when `NAME/NAME.PF` is there in the place the caller is in (`<area>[/<folder>]/NAME/NAME.PF`; at the main menu directly in the board's folder) | does a PFile of this name exist |
| 21 | `api_files` | PF_SCRATCH = a folder below the board's (capitals, digits, `/ _ -`, 40 characters at most, no dots), X = 1 folders only, X = 2 files only (no folders: the `_BBS` folder and the shards of a base are left out) | AY = the names (zero ended each, an extra zero at the end, 16 characters at most), X = count (99 at most); C=1 not there or refused | list a folder. The text is in the transient buffer (copy what you keep; the next file read overwrites it) |
| 22 | `api_read_own` | PF_SCRATCH = a file name | AY = its text (zero ended); C=1 not there | read a file from the PFile's own folder (`BOARD/<area>/NAME`, then `SYSTEM/<area>/NAME`): a picture list, a data file that ships with it |
| 23 | `api_show` | AY = a name (12 characters at most), or SUB/NAME | C=1 none for this caller | show `NAME.ANS` (ANSI callers) or `NAME.P80` then `NAME.P40` (PETSCII, 80 columns) or `NAME.P40` from the PFile's own folder, or from a folder of it when the name is `SUB/NAME` (SUB at most 7 characters: `IMAGES/ALPHA`), as it is; returns when it is shown (ASCII callers get C=1) |
| 24 | `api_after` | A = jiffies 1..255 | | after that long this node's `pf_input` gets A = 0, Y = $FF (a timer; other nodes are not held, this caller's keys wait) |
| 25 | `api_muf` | A = 1 muffle, 0 allow | A = the old setting | muffle online messages and mail notices for this caller while the PFile runs (like the MUF command). The board puts the caller's own setting back when the PFile ends, however it ends |
| 26 | `api_door` | A = 1 a game is running, 0 none, 2 claim | A = the old setting; with 2: C=1, A=1 when another caller of this PFile has a game running, else your flag is set and C=0 | a PFile that plays one game at a time: claim the door when a game starts (the second caller is refused, not the whole PFile) and set 0 when it ends. The board clears it when the caller leaves |
| 27 | `api_origin` | - | A = 1 when a screen started this PFile (`^Q#0 NAME}` in a screen such as WELCOME.ASC), 0 when the caller asked for it (a command or the P-Files list) | lets a PFile show a message only to a caller who did not ask for it |
| 28 | `api_caps` | - | A = `CAP_MUSIC` (`$40`) when ANSI music may be sent to this caller, else 0 (Z set): he is on ANSI **now**, his terminal answered as a CTerm (SyncTERM) at the connection and his EP Music is Enabled | ask before you send any ANSI music (`ESC [ |` ... `$0E`); send none when it is 0. Refreshed at every main menu and when the caller changes EP Music or TERM. It is not a lock: the board trusts a PFile as it trusts the rest of its code. Not in the table `jmp`s: the routine itself sits at `$FC54` (written by INIT) |

The table is at `PF_API`; entry n is the `jmp` at `PF_API + 3n` (`sdk/u64bbs.inc` has the names).

Output is queued; a call never waits for the caller. A handler may print up to 400 bytes per event; more is cut
off and the board logs it. Reaching another caller's state is not possible, only `api_msg` and the store.

The **store** is 64 records of 32 bytes (2 KB) per PFile, kept in the REU and written to
`<area>/[<folder>/]<NAME>/<NAME>.BIN` (next to the program) by the board at every `api_store_put`: only the 32-byte record that was put is written (the whole 2 KB the first time). High score tables,
a message wall or a shared board are built on it. A handler runs to the end before the next one starts, so
`get` then `put` inside one event cannot be interleaved with another caller's.

## The SDK (what the author gets)

```
sdk/u64bbs.inc       constants: header macro, service table addresses, PF_* addresses, return codes
sdk/pfbuild.py       assembles with 64tass, checks the result, writes <out>/<NAME>/ with PFILE.INF (CRC-32)
sdk/pfcheck.py       checks a built PFile: header, ABI, size, entry jumps, calls that leave the window
examples/hello.asm   the smallest PFile: a greeting, a visit counter in the store, echoes lines, Q leaves
```

Write a PFile in four steps:

1. Copy `examples/hello.asm`, keep the `.include "../sdk/u64bbs.inc"` and the `pf_header` macro.
2. `pf_enter` runs when the caller starts it, `pf_input` for every line (or key, after `api_mode 1`). Both
   **must `clc`** before returning: carry set means an error and the caller is sent back. A in the return: `PF_STAY`
   (0) or `PF_LEAVE` (1).
3. `python3 sdk/pfbuild.py mygame.asm MYGAME --title "My Game"` builds and checks it and prints the `ITEM` line.
4. Copy `MYGAME/` to the board (for example `BOARD/PFILES/GAMES/MYGAME/`), add the `ITEM` line to the `_BBS/INDEX.LST` of that folder, restart the board (or press F5 on the console: it reloads the PFiles).

Everything a PFile keeps between two events goes into `PF_STATE` (256 bytes, per node) or the store; its own
code area is restored from the REU every time.

## Not built yet

`api_setvar`, `api_nodes`, `api_msg`, `api_cls`, the
per-PFile `MODULE.TXT` screens, a simulator for PFiles. Entries are only ever added at the end of the table, so a
PFile written for ABI 1 runs on every later board.
