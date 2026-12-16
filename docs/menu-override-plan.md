# Plan: BOARD `.MEN` files add to, redefine and disable the stock commands (built 2026-12-04; kept for the reasoning, the result is in `design.md` and `areas.md`)

> **Status (2026-12-16, audit):** built as written (board menus and screens override the shipped ones; per-board overlay overrides are design only, see `decisions.md`).


Written 2026-12-04, after the owner asked: `GLOBAL.LOC` should be `GLOBAL.MEN`, with a way to add, redefine and
disable stock commands. Applies to every menu: `MAIN.MEN`, `GLOBAL.MEN` and each area's `NAME.MEN`.

## Rules (as agreed)

- `BOARD/<module>/NAME.MEN` holds only what the sysop changes; the stock `SYSTEM/<module>/NAME.MEN` is read as well.
- **Add:** a new name is added.
- **Redefine:** a name in the BOARD file replaces the same name in the stock file, at any level (also a higher one). Other names of the stock line stay (each name is its own record).
- **Disable:** the action `off`, for example `SQ  0  off`. The name is unknown to everybody and is not listed by `?`.
- Stock lines nobody mentions stay as they are, so new stock commands still arrive with an update.
- `.LOC` is dropped (Golden's one line `WOF 1 pfile WOF` moves to `BOARD/MAIN/GLOBAL.MEN`).

## How it works today (found while reading the code)

- `cl_read` (`ovl_init.asm`) reads `NAME.MEN` with `sc_mods = 0`: **BOARD first, then SYSTEM, the first one found replaces the other**. So a BOARD `GLOBAL.MEN` would hide the stock one entirely.
- `lc_pre` / `ai_loc` first compile `NAME.LOC` at the start of the table, then the stock text is compiled behind it. `cmd_scan` (core) takes the first record with the name whose level the caller reaches; a record whose level is not reached counts as missing and the scan goes on, so a stock line behind it still answers.
- A record is `length, level, action, name length, name, operand`, one name per record (aliases are separate records).

## Design: do it when the table is built, not when it is searched

The core had about 2 bytes free then, so `cmd_scan` stayed as it was and the work is in INIT.OVL (`cl_stock`, `cl_hide`).

1. Read `NAME.MEN` as now (BOARD, then SYSTEM). `sc_pre` afterwards says where it came from: 0 BOARD, 1 SYSTEM.
2. Compile it. If it came from SYSTEM that is all (as today).
3. If it came from BOARD, read the stock file again with `sc_mods = 1` (SYSTEM alone) and compile it behind the BOARD records. A BOARD file with no stock file behind it is a sysop's own area, as today.
4. **Shadow pass** (new, in INIT.OVL): for every stock record whose name is also a name in the BOARD records, set its name length to 0 and its level to `$FF`. (`cmd_scan` never matches a length 0 name; the help builder skips a level above the caller's.) Records of the kinds `item` and `title` are left alone.
5. Then hide the BOARD `off` records the same way (name length 0, level `$FF`).
6. `act_tab` in `cmd_compile.asm` gets `OFF` (`CA_OFF = 12` in `cmd_const.asm`).
7. Remove `lc_pre` / `ai_loc` / `.LOC` handling (frees code in INIT.OVL).

No change to the core, `cmd_scan`, `MENU.OVL` or any area code, except the places in `ovl_init.asm` that call `lc_pre` / `ai_loc`.

## Known limits

- `BOARD=N` ignores BOARD files (as now). `BOARD=P` reads the BOARD lists only where the current code does (the stock look, PFiles area folders): not changed here.
- Pre-existing: under `P` the main menu's lists come from SYSTEM only, because `scr_loadnow` sends a non-`P` folder to SYSTEM; this plan keeps that.
- A BOARD file that is identical to the stock one is harmless (every stock record is shadowed by its own copy).

## Tests and docs

- `tests/cmdsim.py`/`boardsim.py`: a BOARD `GLOBAL.MEN` that adds a command, redefines one at a higher level (caller below it: unknown) and disables one (`off`: unknown and missing from `?`); the stock list otherwise unchanged; an area with `NAME.MEN` only in BOARD still opens.
- `docs/design.md` ("Your own commands"), `docs/layout.md`, `docs/local.md` (the table row for `.LOC`), the comments in `ovl_init.asm` and `cmd.asm`.
- Golden repo: `BOARD/MAIN/GLOBAL.LOC` becomes `GLOBAL.MEN`; the board copy too.
