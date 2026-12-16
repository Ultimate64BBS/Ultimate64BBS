# Advanced: the P-File SDK

A **P-File** is a program that runs on the board: a game, a poll, a file area, a door. It is written in 6502 assembly, a
sysop copies it onto the board, and other sysops can share it. It is more than a screen script: it has code, per-caller
state and stored data. This chapter has two readers: the **sysop** who installs P-Files, and the **author** who writes
them. The authoritative technical contract is `docs/pfile-sdk.md` in the repository; this chapter explains it.

## For the sysop

### What you install

A P-File is one folder, `BOARD/<AREA>/<NAME>/` (`AREA` is the area that lists it; a name of up to eight letters and digits), holding:

| File | Contents |
| --- | --- |
| `<NAME>.PF` | the program (and `<NAME>1.PF` to `<NAME>7.PF` if it has more parts) |
| `PFILE.INF` | title, version, size and a CRC-32 checksum |
| anything else | the P-File's own screens and data files |

### Install

1. Copy the folder to `BOARD/<AREA>/` on the board.
2. Add it to an area: with the area editor (inside the P-Files area, `A` adds an entry), or by hand with an `ITEM` line in the
   area's `_BBS/INDEX.LST`, for example `ITEM  1  pfile MINES Minesweeper`. A P-File can also be started straight from a command
   line of a `.MEN` file: `G, GAME  1  pfile NAME`.
3. Press F5 on the console. The board loads every named P-File into the REU (up to 250 images per board; a PFile of several parts counts every part).

### Checking and trusting a P-File

`PFILE.INF` carries a checksum so you can verify that your copy is what the author published. That proves the file is
unchanged, **not that it is safe**. A P-File is native machine code with the whole computer open to it; there is no
sandbox on a 6510. Install only what you trust, and keep a backup of `BOARD` first.

### How it behaves

- A P-File's saved data (high scores, a message wall) is in `<NAME>.BIN` next to its program, in its folder.
  Back that up too. To share a P-File, zip its folder under `BOARD/<AREA>/` and leave `<NAME>.BIN` out; the saved data stays with your board.
- Many P-Files play **one game at a time** (a "door"): a second caller who starts one is told it is in use; the other
  callers are not affected.
- A caller in a P-File is not shown on F2 and gets none of your keys.

## For the author

### What a P-File is, technically

A native overlay with a stable interface. It is assembled for the overlay window (`$E000-$EFFF`), kept in the REU and
brought into the window when a caller does something in it. It does not use the core's labels (those change with every
build); it calls a **service table** at `$FC00` whose addresses never move.

The limits are hard:

- **4,080 bytes of code and constants per part.** A P-File may have up to eight parts (`NAME.PF`, `NAME1.PF` to
  `NAME7.PF`), so 32 KB of code in all.
- **One at a time.** The window is shared by every node and every overlay. Between two events another node may have
  swapped it out, so a P-File keeps nothing in its own code area: whatever must survive goes into the node's state block or
  the store.
- **It cannot wait.** A handler runs to the end and returns: no loops waiting for a key, no delays (use `api_after`).
- **No disk.** It never opens a file. The store is cached in the REU and written by the board.
- **No other overlays.** A part calls another part of its own P-File (`api_part`), nothing else.

### The header

The first 16 bytes at `$E000`:

```
$E000  "PF"                id
$E002  .word 1             ABI version the P-File was written for
$E004  .byte 0, 0          reserved
$E006  .word 0             reserved
$E008  jmp pf_enter        the caller started the P-File
$E00B  jmp pf_input        a line (or key) arrived
$E00E  .byte 0, 0          reserved (code starts at $E010)
```

The `pf_header` macro in `sdk/u64bbs.inc` writes this. The board refuses a P-File written for a higher ABI than its own;
service-table entries are only ever added at the end, so a P-File for ABI 1 runs on every later board.

### Events

| Entry | When | Input | Must do |
| --- | --- | --- | --- |
| `pf_enter` | the caller starts the P-File | AY = the argument after the command (zero ended) | initialise the state, show a screen or text, return |
| `pf_input` | the caller sent a line (a key after `api_mode` 1) | AY = the line (zero ended); with `api_mode` 1, A = the byte and Y = 0 | act on it, show the result, return |

Both return in **A**: `PF_STAY` (0) to stay (the next input comes to `pf_input`), or `PF_LEAVE` (non-zero) to go back to the
area or the main prompt. A set carry means an error and also leaves, so **end every entry with `clc`**.

### Memory you may use

- `PF_STATE` (`$CB00`, 256 bytes): this node's state block. The board copies it in before an event and saves it after. A
  turn-based game keeps its position here. It starts zeroed.
- `PF_SCRATCH` (`$B500`, 256 bytes): scratch space, valid during one event only.
- Zero page `$FB-$FE`: free between two service calls; a service call may change them.

### The service table

Each entry is a 3-byte `jmp` at `$FC00 + 3n`; `sdk/u64bbs.inc` has the names. Strings end with a zero. All registers may be
changed unless stated.

| # | Entry | In | Out | Does |
| --- | --- | --- | --- | --- |
| 0 | `api_putc` | A = character | | print one character |
| 1 | `api_print` | AY = string | | print a string as it is |
| 2 | `api_mci` | AY = string | | print a string with MCI codes (colours, print direction, raw ESC sequences) |
| 4 | `api_num` | AY = 16-bit number | | print a decimal number |
| 5 | `api_user` | | AY = handle, X = level | the caller |
| 6 | `api_store_get` | A = record 0-63, XY = 32-byte buffer | C=1 empty | read a store record (a used record starts with a non-zero byte) |
| 7 | `api_store_put` | A = record 0-63, XY = 32-byte buffer | | write a store record |
| 8 | `api_rand` | | A = 0-255 | a random byte |
| 9 | `api_clock` | | AY = `YYYY/MM/DD HH:MM:SS` (19 characters, not zero ended); C=1 no clock | the Ultimate's clock; copy what you keep |
| 12 | `api_mode` | A = 0 line, 1 single keys, 2 single keys while an `api_after` timer is pending | | line editing or every key at once |
| 14 | `api_part` | A = part 1-7, X = function, Y = a byte | A and carry as the part returned; C=1, A=0 no such part | run a part of this P-File |
| 15 | `api_term` | | A = 0 ASCII, 1 ANSI, 2 PETSCII; X = columns | the caller's terminal |
| 16 | `api_flush` | | | drop the keys that arrived (a held arrow key: only the last move counts) |
| 17 | `api_area` | | A = area, XY = its name | the area the caller is in |
| 18 | `api_menu_read` | PF_SCRATCH = a `.LST` or `.MEN` file name | AY = text; C=1 not there | read the list or menu (`_BBS/INDEX.LST`, `INDEX.MEN`) of the area the P-File was started from |
| 19 | `api_menu_write` | PF_SCRATCH = file name, AY = text | C=1 failed | write the list or menu of an area |
| 20 | `api_module_ok` | AY = a name | C=0 when that P-File exists | does a P-File of this name exist |
| 21 | `api_files` | PF_SCRATCH = a folder below the board's, X=1 folders only | AY = names, X = count (99 at most); C=1 refused | list a folder |
| 22 | `api_read_own` | PF_SCRATCH = a file name | AY = its text; C=1 not there | read a file from the P-File's own folder |
| 23 | `api_show` | AY = a name (12 characters at most) or `SUB/NAME` | C=1 none for this caller | show `NAME.ANS` (ANSI) or `NAME.P80` then `NAME.P40` (PETSCII) from the P-File's own folder, as it is |
| 24 | `api_after` | A = jiffies 1-255 | | after that long this node's `pf_input` gets A=0, Y=$FF (a timer) |
| 25 | `api_muf` | A = 1 muffle, 0 allow | A = old setting | muffle online messages and mail notices while the P-File runs; the board restores the caller's setting when it ends |
| 26 | `api_door` | A = 1 game running, 0 none, 2 claim | with 2: C=1 when another caller has a game running | one game at a time per P-File; the board clears it when the caller leaves |
| 27 | `api_origin` | | A = 1 when a screen started the P-File, 0 when the caller asked | show a message only to a caller who did not ask for it |

Entries 3, 10, 11 and 13 (`api_setvar`, `api_nodes`, `api_msg`, `api_cls`) are not built yet.

Output is queued and a call never waits for the caller. A handler may print up to 400 bytes per event; the rest is cut
off and the board logs it.

### The store

Each P-File has a **store** of 64 records of 32 bytes (2 KB), kept in the REU and written to
`<area>/[<folder>/]<NAME>/<NAME>.BIN` (next to the program) by the board at every put: only the 32-byte record is written to the disk. High-score
tables, a message wall or a shared board are built on it. A handler runs to the end before the next one starts, so a `get`
then `put` inside one event cannot be interleaved with another caller's.

### Parts

A part is one 4 KB image with the same header, in `NAME1.PF` to `NAME7.PF`. Build each with `pfbuild.py src NAME1` and put
it beside `NAME.PF` (a part's `PFILE.INF` is not used). A part's `pf_enter` is a function entry: it is called with A = the
function number you chose and Y = a byte. `api_part` swaps the part in, runs it, brings the first part back from the REU
and returns to it. Cost: about 8 ms for a 4 KB part. The window is restored from the REU, so a part's own variables are
lost when it calls another part: keep what matters in the state, the store or the registers. Parts nest three deep.

### The SDK

In the repository:

| File | Contents |
| --- | --- |
| `sdk/u64bbs.inc` | constants: the header macro, service table addresses, `PF_*` addresses, return codes |
| `sdk/pfbuild.py` | assembles with 64tass, checks the result and writes `<out>/<NAME>/` with `PFILE.INF` |
| `sdk/pfcheck.py` | checks a built P-File: header, ABI, size, entry jumps, calls that leave the window |
| `examples/hello.asm` | the smallest P-File |

### Writing one: the steps

1. Copy `examples/hello.asm`, keeping `.include "../sdk/u64bbs.inc"` and the `pf_header` macro.
2. Write `pf_enter` (the caller starts it) and `pf_input` (every line, or key after `api_mode` 1). Both must `clc` before
   returning, with A = `PF_STAY` or `PF_LEAVE`.
3. Build and check: `python3 sdk/pfbuild.py mygame.asm MYGAME --title "My Game"`. It prints the `ITEM` line to use.
4. Copy the built `MYGAME/` folder to `BOARD/<AREA>/` on the board, add the line to the area's `_BBS/INDEX.LST` (or use `A` in the area), press F5.

### Example

The smallest P-File greets the caller, counts visits in the store, echoes what is typed and leaves on Q (shortened here
to the idea; the full file is `examples/hello.asm`):

```
        .include "../sdk/u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

pf_enter:
        lda #<s_hello          ; greet with MCI codes
        ldy #>s_hello
        jsr api_mci
        lda #0                 ; the visit counter is store record 0
        ldx #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_store_get      ; ... increment it, api_store_put it back ...
        lda #PF_STAY
        rts                    ; (the real file does clc: see hello.asm)

pf_input:
        ; AY = the typed line; Q leaves, anything else is echoed
        lda #PF_STAY
        rts
```

### Good practice

- Keep everything that must survive an event in `PF_STATE` or the store; never in the code area.
- Write your screens as `.ANS` (ANSI) and `.P80`/`.P40` (PETSCII) and show them with `api_show`; follow the board's colour
  standard so your P-File looks like the rest (see *Customising*).
- Test on all three terminal types and with two callers at once.
- Release with the `PFILE.INF` that `pfbuild.py` made, so sysops can verify their copy.
