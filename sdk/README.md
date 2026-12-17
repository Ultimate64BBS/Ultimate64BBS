# PFile SDK

A **PFile** is a program area for the Ultimate64 BBS: a game, a file area, a poll, a door. It is written in
6502 assembly (64tass), is copied onto a board as a folder, and runs natively on the C64 Ultimate. This folder
holds the tools; the full contract is [docs/pfile-sdk.md](../docs/pfile-sdk.md) and the service-table reference
is in [manual/10-advanced-pfiles.md](../manual/10-advanced-pfiles.md).

| Part | Where | What it is |
| --- | --- | --- |
| The board | `../` | the BBS: the program, the screens, the menus and the shipped PFiles ([README](../README.md)) |
| The PFile SDK | `sdk/` (this folder) | `pfbuild.py`, `pfcheck.py`, `u64bbs.inc`; the contract is [docs/pfile-sdk.md](../docs/pfile-sdk.md) |
| Sample PFiles | `examples/` | `hello.asm` (the smallest PFile) |
| Shipped PFiles | `system/modules/pfiles/` | PFiles that come with the board |
| Other PFiles | [Ultimate64BBSPFiles](https://github.com/Ultimate64BBS/Ultimate64BBSPFiles) | real PFiles by their authors, one folder each (Minesweeper, `MINES/`), built against this `sdk/` |

This README is for two readers: a person who wants to write a PFile, and an AI agent asked to write one.
If you are an agent, read the whole file before writing code, and follow the rules in
[For AI agents](#for-ai-agents).

---

## Contents

1. [What you get](#what-you-get)
2. [Quick start](#quick-start)
3. [How a PFile works](#how-a-pfile-works)
4. [Terminal types: ASCII, ANSI, PETSCII 40 and 80](#terminal-types-ascii-ansi-petscii-40-and-80)
5. [Service table at a glance](#service-table-at-a-glance)
6. [Limits](#limits)
7. [Testing checklist](#testing-checklist)
8. [For AI agents](#for-ai-agents)
9. [Not built yet](#not-built-yet)

---

## What you get

```
sdk/u64bbs.inc     constants: header macro, service table addresses, PF_* addresses, return codes
sdk/pfbuild.py     assembles with 64tass, checks the result, writes <out>/<NAME>/ with PFILE.INF (CRC-32)
sdk/pfcheck.py     checks a built PFile: header, ABI, size, entry jumps, calls that leave the window
examples/hello.asm the smallest PFile: a greeting, a visit counter in the store, echoes lines, Q leaves
```

You need **64tass** on your PATH and **Python 3** to run the tools.

## Quick start

1. Copy `examples/hello.asm` to your own file, for example `mygame.asm`. Keep the
   `.include "../sdk/u64bbs.inc"` line and the `#pf_header pf_enter, pf_input` line.
2. Write `pf_enter` (runs when the caller starts the PFile) and `pf_input` (runs for each line or key).
   End both with `clc` and return `PF_STAY` (0) or `PF_LEAVE` (1) in A.
3. Build and check it:

   ```powershell
   python3 sdk/pfbuild.py mygame.asm MYGAME --title "My Game" --author "Your name"
   ```

   This writes `addons/MYGAME/MYGAME.PF` and `addons/MYGAME/PFILE.INF`, and prints the `ITEM` line for the area.
4. Copy the `MYGAME` folder to `LOCAL/PFILES/` on the board, add the `ITEM` line to an area's `.MEN`
   file, and restart the board (or press F5 to reload PFiles live).
5. Test on every terminal type (see the [testing checklist](#testing-checklist)).

Start a PFile directly from a command line with `G, GAME  1  pfile MYGAME` in a menu file.

---

## How a PFile works

A PFile is a native overlay. The board keeps it in REU memory and brings it into the window at `$E000-$EFFF`
when a caller uses it. It does not link against the board's labels (those move between builds). It calls the
**service table** at `$FC00`, whose addresses never change.

### Header (16 bytes at `$E000`)

```
$E000  "PF"                id
$E002  .word ABI_VERSION   the service table version it was written for (1)
$E004  reserved
$E008  jmp pf_enter        the caller started the PFile
$E00B  jmp pf_input        a line (or key) arrived
```

The `pf_header` macro in `u64bbs.inc` writes this for you. A board refuses a PFile whose ABI is higher than its own.

### The two events

| Entry | When | Input | Must do |
| --- | --- | --- | --- |
| `pf_enter` | the caller types the command | AY = the argument typed after the command (zero ended) | set up state, show a screen, `clc`, return |
| `pf_input` | the caller sent a line, or a key after `api_mode 1` | AY = the line (zero ended); with `api_mode 1`, A = the byte and Y = 0 | act, show the result, `clc`, return |

Return **A**: `PF_STAY` (0) keeps the caller in the PFile; `PF_LEAVE` (1) sends the caller back. **Carry set means
an error and also leaves**, so always end with `clc`.

### Rules that follow from the design

- **It cannot wait.** A handler runs to the end and returns. No loops waiting for a key, no delays. Use
  `api_after` for a timer.
- **Nothing survives in the code area.** The window is shared by every node, so between two events it is
  swapped out. Keep state in `PF_STATE` (256 bytes per node) or in the store (below).
- **No disk.** A PFile never opens a file. Use the store, or `api_read_own` to read files that ship with it.
- **One game at a time is a choice.** If your PFile is a door, claim it with `api_door` so a second caller is
  refused and not the whole PFile.
- **Output is queued.** A call never waits for the caller. A handler may print up to 400 bytes per event.
- **Trust.** A PFile is native code with the whole machine open to it. Sysops install only what they trust.
  `PFILE.INF` lets a copy be checked against what the author published; it proves the file is unchanged, not
  that it is safe.

### Parts (large PFiles)

One part is 4080 bytes of code. A PFile can have up to 8 parts, called `NAME.PF`, `NAME1.PF` .. `NAME7.PF`.
Build each part with `pfbuild.py part.asm NAME1` and move the `.PF` next to `NAME.PF`. Call a part with
`api_part` (A = part 1..7, X = function number, Y = a byte). Parts nest to a depth of 3. Each call costs two REU
transfers, about 8 ms. Variables in a part's code area are lost when it calls another part, so keep state
in `PF_STATE`, the store, or registers.

---

## Terminal types: ASCII, ANSI, PETSCII 40 and 80

This is the part that decides whether a PFile feels good to use. A caller connects with one of four experiences,
and the board detects the type for each call:

| Caller | Columns | Colour | What it sees from a PFile |
| --- | --- | --- | --- |
| **ASCII** | as the terminal says (`api_term`) | none, or what the terminal's own escape codes allow | plain text, no art |
| **ANSI** | 80 (always) | full colour, box drawing, ANSI art | text, colour codes, and your `.ANS` art |
| **PETSCII 40** | 40 | the C64 palette | text, colour codes, and your `.P40` art |
| **PETSCII 80** | 80 (C64 Ultimate 80-column terminals) | the C64 palette | text, colour codes, and your `.P80` art, else `.P40` |

### Why this matters

- **Many callers see only one of these.** A sysop's board is used from SyncTERM, from a C64 with a modem-like
  terminal, from an 80-column C64 terminal, and from a plain text client. A PFile that works only in ANSI leaves
  three of those callers with a broken screen. A PFile that works everywhere is the goal.
- **The board's priority is ANSI and ASCII first**, with PETSCII 40 and 80 supported as well. Build for the
  strongest terminal, but make sure the text still reads on the weakest one.
- **Art is per terminal, text is shared.** Art (`.ANS`, `.P40`, `.P80`) cannot be converted between types. Text
  can. So write the text once and add art on top for the terminals that can show it.
- **A missing screen should never look broken.** The caller who has no art still needs to understand the
  PFile.

### The rules

1. **Write for 38 columns, then let wider terminals use more space.** 40-column PETSCII is the narrowest
   common screen. Wrap your own text at about 38 characters. Use `api_term` to learn the columns (X) and use
   more width only when it is there.
2. **Plain text first.** Every screen the caller reads must work as plain ASCII: letters, digits, common
   punctuation, a blank line between sections. Keep cursor moves and clear-screen codes out of text an ASCII
   caller will see.
3. **Colour is an enhancement.** Use C-Net colour codes (`^Y c f` through `api_mci`) for the ANSI and PETSCII
   callers. The board ignores colour codes an ASCII caller cannot show, so the text still reads without them.
   Pick colours so the text is still readable if the colour is missing.
4. **Art goes in the right file, and every art file needs a fallback.** `api_show` shows `NAME.ANS` for ANSI,
   `NAME.P80` then `NAME.P40` for PETSCII 80 columns, and `NAME.P40` for PETSCII 40 columns. It **returns carry
   set for ASCII callers and for callers with no art**. Always check carry and print your plain text when it is
   set:

   ```asm
           lda #<s_banner          ; "MYGAME"
           ldy #>s_banner
           jsr api_show            ; art for ANSI and PETSCII, if there is any
           bcc _shown
           lda #<s_banner_text     ; plain text for everyone else
           ldy #>s_banner_text
           jsr api_mci
   _shown
   ```

5. **Never assume 80 columns.** An ANSI caller is always 80 columns, but PETSCII 40 is not. Put a line of
   dashes or a banner only where the width is known. Check `api_term` before drawing a wide box.
6. **Keep characters the terminal can show.** Box-drawing and block characters belong in art files
   (`.ANS`, `.P40`, `.P80`), not in plain text. An ASCII caller cannot see them. Some punctuation that is
   common in ASCII (`[ ] { } | ~ \ ^ \``) may not show on a PETSCII caller; test any character you use.
7. **Test the ASCII path.** An ASCII-only test is the fastest way to find screens that break. Make sure
   every menu, prompt and result works with no colour and no art.
8. **Keep prompts short.** On 40 columns a prompt that wraps is confusing. Keep prompts under about 35 characters.
9. **Don't rely on the cursor.** There is no way to read where the caller's cursor is. Print each screen from
   the top, or use `api_cls` once it is built (see [Not built yet](#not-built-yet)).

### Using `api_term`

```asm
        jsr api_term           ; A = 0 ASCII, 1 ANSI, 2 PETSCII ; X = columns
        cmp #2
        beq _petscii
        ; ASCII or ANSI
```

Branch on the type only where the output really differs (art, colour, box width). Keep the rest of the code
common.

---

## Service table at a glance

Entries are `jsr` targets at `PF_API = $FC00`. Each is a 3-byte `jmp`. The full table, with every input and
output, is in [docs/pfile-sdk.md](../docs/pfile-sdk.md). `sdk/u64bbs.inc` has the names.

| Entry | Name | What it does |
| --- | --- | --- |
| 0 | `api_putc` | print one character (A) |
| 1 | `api_print` | print a zero-ended string as it is (AY) |
| 2 | `api_mci` | print a string with C-Net codes (colour, print direction) |
| 4 | `api_num` | print a 16-bit number in decimal |
| 5 | `api_user` | the caller's handle (AY) and level (X) |
| 6 | `api_store_get` | read store record 0..63 into a 32-byte buffer; C=1 if empty |
| 7 | `api_store_put` | write store record 0..63 from a 32-byte buffer |
| 8 | `api_rand` | a random byte (A) |
| 9 | `api_clock` | the clock as `YYYY/MM/DD HH:MM:SS` (19 characters, not zero-ended) |
| 12 | `api_mode` | A=0 line editing, A=1 every key at once |
| 14 | `api_part` | run a part of this PFile |
| 15 | `api_term` | the caller's terminal: A = 0 ASCII, 1 ANSI, 2 PETSCII; X = columns |
| 16 | `api_flush` | drop waiting keys (a held arrow key: only the last move counts) |
| 17 | `api_area` | the area the caller is in |
| 18 | `api_menu_read` | read the `NAME.LST` or `NAME.MEN` of an area |
| 19 | `api_menu_write` | write the `NAME.LST` or `NAME.MEN` of an area |
| 20 | `api_module_ok` | does a PFile of this name exist |
| 21 | `api_files` | list a folder below the board's |
| 22 | `api_read_own` | read a file from the PFile's own folder |
| 23 | `api_show` | show `NAME.ANS`, `.P80`, `.P40` from the PFile's own folder (carry set: none for this caller) |
| 24 | `api_after` | a timer: `pf_input` gets A=0, Y=$FF after the given jiffies |
| 25 | `api_muf` | muffle online messages for this caller while the PFile runs |
| 26 | `api_door` | claim or release a one-game-at-a-time door |
| 27 | `api_origin` | 1 when a screen started the PFile, 0 when the caller asked for it |
| 28 | `api_caps` | `CAP_MUSIC` ($40) when ANSI music may be sent to this caller (a CTerm on ANSI with EP Music Enabled), else 0: ask before you send any music |

Use `api_origin` for messages that should show only to callers who did not ask for them (a welcome notice),
and `api_term` for anything that depends on the terminal.

### The store

64 records of 32 bytes per PFile (2 KB). The store is kept in the REU and saved to
`<area>/[<folder>/]FILES/<NAME>/<NAME>.BIN` (next to the program) at every put; only the 32-byte record is written. A high-score
table or a message wall is built on it. A handler runs to the end before the next starts, so `get` then `put`
inside one event cannot be interleaved with another caller.

---

## Limits

| Limit | Value |
| --- | --- |
| Code and constants per part | 4080 bytes (window minus 16-byte header); `pfcheck` refuses more |
| Parts | up to 8 per PFile (`NAME.PF` and `NAME1.PF` .. `NAME7.PF`) |
| Nesting of `api_part` | 3 |
| Per-node state (`PF_STATE`, `$CB00`) | 256 bytes, zeroed at start |
| Scratch (`PF_SCRATCH`, `$B500`) | 256 bytes, valid during one event only |
| Output per event | 400 bytes; more is cut off and logged |
| Store | 64 records x 32 bytes |
| Folder name | letters and digits, up to 8 characters |

Zero page `$FB-$FE` is free for a PFile between two service calls; a service call may change it. Keep the
line pointer in `PF_STATE` if you need it after a call (the example does this).

---

## Testing checklist

Before a PFile is released, check each row:

- [ ] Starts, shows its greeting, and leaves with Q (or its own leave key).
- [ ] **ASCII:** no colour, no art, everything readable, no wrapped prompts.
- [ ] **ANSI (80 columns):** colour and art show, the layout fits 80 columns.
- [ ] **PETSCII 40:** the text wraps at 40, the `.P40` art (if any) fits, no `.P80` used.
- [ ] **PETSCII 80:** the `.P80` art (or `.P40` fallback) shows; text uses the extra width.
- [ ] `api_show` falls back to plain text when carry is set.
- [ ] A reconnect or a second caller in the same PFile still works (state is per node).
- [ ] Output per event stays under 400 bytes.
- [ ] `python3 sdk/pfbuild.py` and `pfcheck` pass, and `PFILE.INF` matches the published build.

---

## For AI agents

If you are an AI agent asked to write or change a PFile, follow these rules. They are the points most often
broken in generated code.

1. **Read first:** this file, [docs/pfile-sdk.md](../docs/pfile-sdk.md), `examples/hello.asm` and
   `sdk/u64bbs.inc`. Do not invent service entries: use only the table above and in `u64bbs.inc`. Entries
   marked "not built yet" must not be called.
2. **Start from the example.** Keep `.enc "none"`, the `.include "../sdk/u64bbs.inc"` line, the header macro and
   `* = $E000`.
3. **Every entry ends with `clc`** before its return, and returns A = `PF_STAY` or `PF_LEAVE`. Carry set leaves the PFile.
4. **Never keep state in the code area.** Put it in `PF_STATE` or the store. Anything read from the caller's line
   must be saved to `PF_STATE` before the next service call, because service calls may change `$FB-$FE`.
5. **No waiting.** No loops that poll for keys, no delays. Use `api_mode 1` for single keys and `api_after` for a timer.
6. **Build for all four terminal types** (see [Terminal types](#terminal-types-ascii-ansi-petscii-40-and-80)):
   - Plain-text path first, usable on ASCII and PETSCII 40.
   - Colour through `api_mci` codes, not raw escape codes, unless you have checked the ANSI path.
   - Art only through `api_show`, with a plain-text fallback when carry is set.
   - Check carry after every `api_show`.
7. **Keep the output small.** Under 400 bytes per event. Split long screens across events or pages.
8. **Check the size.** Run `python3 sdk/pfbuild.py`; it refuses a part of 4080 bytes or more.
9. **Say what you did not test.** If you have no board, say the terminal checklist is not run. Do not claim a
   PFile works on a terminal type you did not check.
10. **Ship `PFILE.INF`** from `pfbuild.py` with the package so sysops can verify their copy.

Suggested prompt for an agent:

> Write a PFile named MYGAME for the Ultimate64 BBS using `sdk/` and `examples/hello.asm` as the base.
> Read `sdk/README.md` and `docs/pfile-sdk.md` first. Make the text readable on ASCII and PETSCII 40 columns,
> add colour for ANSI and PETSCII, and show art with `api_show` only with a plain-text fallback. Keep all
> state in `PF_STATE` or the store. Build with `python3 sdk/pfbuild.py mygame.asm MYGAME`, and report the size,
> any warnings, and which terminal types were not tested.

---

## Not built yet

These entries are in the table but not built, so do not use them: `api_setvar`, `api_nodes`, `api_msg`,
`api_cls`. Also not built: per-PFile `MODULE.TXT` screens and a simulator for PFiles. New entries are only added
at the end of the table, so a PFile written for ABI 1 runs on every later board.
