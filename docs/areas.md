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

All in the folder of the area's **module** (shipped in `SYSTEM/MODULES/<module>/`, yours in `LOCAL/MODULES/<module>/`).
Every area has a folder of its own, named like it: `P` opens `PFILES` and its files are in `MODULES/PFILES/`; an area below it
(`ANSIGAME`) has `MODULES/ANSIGAME/` (a flat layout: area names are unique on a board). `AL` makes the folder. A new feature, say mail, is a module
of its own: `P, ...  area MAIL` in `MAIN.MEN` and `MODULES/MAIL/MAIL.MEN`.

| File | Contents |
| --- | --- |
| `<NAME>.MEN` | the commands of the area, same format as `MAIN.MEN`; its presence makes `NAME` an area. (An area with only a `<NAME>.LST` is also an area: it takes the commands of the area it was opened from.) |
| `<NAME>.LST` | the entries the area commands `A`, `AL`, `AT`, `K`, `ML` and `X` write (`LOCAL/MODULES/<MODULE>/`); the board makes it, none ship |
| `<NAME>.ANS`, `<NAME>.P80`, `<NAME>.P40`, `<NAME>.ASC` | optional art shown before the list (MCI codes allowed): `.ANS` for ANSI callers, `.P80` then `.P40` for PETSCII (40 columns: `.P40` only), `.ASC` for the rest; no file, no art |

An area's entries are `ITEM` lines of its `.MEN`. The list is built from them, numbered in file order, and
only entries the caller's level reaches are shown and numbered.

## `<NAME>.MEN`

```
TITLE  9  title (1) ANSI Games         the prompt text: "(1) ANSI Games:" (default: the area's name)
?, H, HELP  0  entry MENU              help: lists the commands that have a ZM<name> section in MODULE.TXT
Q, BACK  0  back                       Q goes up one level, Q! goes straight to the main prompt
L, LIST  0  list                       show the area again (art and list)
#  0  select                           a number runs that entry of the list
ITEM  1  pfile MINES Minesweeper       <level> <kind> <NAME> <description>
```

- `ITEM <level> <kind> NAME description`: the kind is required (2026-12-09; there is no guessing any more) and is one of
  `pfile` (starts the PFile `LOCAL/MODULES/PFILES/NAME/NAME.PF`, or `SYSTEM/MODULES/PFILES/NAME/NAME.PF` for one that ships),
  `area` (opens the area `NAME.MEN` in the module's folder) or `file` (shows a text file; not built yet, see `gfiles-plan.md`).
  The number is the lowest level that sees the entry. The line must be named `ITEM`. The old word `item` is not an action any more.
- The main menu enters an area with `P, PFILES  1  area PFILES`.
- Files need **CRLF** line endings.
- Names are up to 8 letters and digits. A board holds **8 areas** (the main menu counts as one) and **16 PFile parts**.
- `?` lists the commands that have a `[ZM<name>]` section in `MODULE.TXT`, for example `[ZML]` and `[ZMQ]`. Add a
  section there for every command you want shown.

## Adding a game

1. Put the PFile in `LOCAL/MODULES/PFILES/<NAME>/<NAME>.PF` (build it with `sdk/pfbuild.py`).
2. Add `ITEM  1  pfile <NAME> <description>` to an area's `.MEN`.
3. Restart the board (or F5). Start-up compiles every area and loads every PFile it names.

## Adding an area

Create `CGFX.MEN` like the one above, then add `ITEM 1 area CGFX CGFX Games` to `PFILES.MEN`.

## Leaving

`Q` in a PFile returns to the area it was started from and shows its list again. In an area `Q` goes to the
parent (P-Files, then Main) and `Q!` straight to Main.
