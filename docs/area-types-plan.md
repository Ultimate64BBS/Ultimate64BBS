# Area types: plan

> **Status (2026-12-16, audit):** all four area types are built (P-Files, G-Files, Boards, UD Boards) plus NEWS and VOTING. Kept for the reasoning; the numbers (205 bytes free, slots used) and the `DATA/<AREA>/` and PFADM text are history: the layout is `<AREA>/_BBS/` (`meta-layout-plan.md`).


Status: agreed with the owner, 2026-12-09. Nothing built beyond P-Files. Follows `areas.md`; G-Files is `gfiles-plan.md`.

## The rule

An area is a menu and a list (`<NAME>.MEN`, `<NAME>.LST`). **What the entries are is the entry kind.** The board keeps the kinds
separate and simple. It does not copy the Amiga C-Net habit of letting any area hold anything (files in message bases,
messages in file areas): that makes it hard to say what an area is, and costs code in every area. The core has 205 bytes free
and each overlay is capped at 3,584 bytes, so three simple types are also cheaper than one generic one.

| Area | Entry kind | What a caller can do |
| --- | --- | --- |
| P-Files | `pfile`, `area` | run programs and games (built) |
| G-Files | `file`, `area` | read text, ANSI or PETSCII files; no upload or download (`gfiles-plan.md`) |
| Files | `file area` (later) | list, upload and download files |
| Messages | `base` (later) | read, post and reply in threads, with "new since last read" per user |

Sub-areas (`AL`) work the same in all of them. A board holds **8 areas** (the main menu counts as one) and every sub-area takes one.

## Where the power comes from: references, not mixing

One kind may **point at** another instead of storing its data. For example a message can name a file in the Files area and
the reader can jump there; a G-Files entry can say "see Files area X". Uploading "into" a message base would then be a
convenience on top of two clean types. This is later work and needs its own plan; nothing in the first steps depends on it.

## Shared pieces

- **One built-in area editor** (not a PFile) for `A`, `AL`, `AT`, `K`, `ML`, `X` on any area's `.LST`, aware of the entry kinds.
- **One way to show a file** (the board's `{*0 path}` streaming, as `HELP <topic>`), with the terminal picking the variant
  (`.ANS`, `.P80`, `.P40`, `.ASC`).
- **Per board**: every area table is kept per board (`ctx_tab`), as everything else.
- **Admin by FTP first**: until the area editor is built, the sysop edits the `.MEN` and `.LST` files by hand and presses F5.

## Order

1. G-Files: the `file` entry kind and the `GFILES` area. 2. The built-in area editor. 3. Files (needs a transfer protocol and
upload storage: its own plan). 4. Messages (storage, threads, read pointers: its own plan). 5. References between kinds.

## Open

- Where the new code lives: no free overlay slot (0 to 15 used) and 205 bytes of core headroom; check whether slots above 15 can hold
  new overlays (VISED is in slot 31).
- Does `{*0}` stream a file larger than the 9,216-byte screen buffer?

## Refactor of PFiles to fit the model (owner, 2026-12-09: no backwards compatibility needed, the system is young)

Today "PFile" means two things: the program runtime (`pfile.asm`, INIT loads `.PF` files into overlay slots) and the home of
every area (`DATA/PFILES/` holds the `.MEN` and `.LST` of all areas, `ITEM` entries guess "area if NAME.MEN exists, else
PFile", `screen.asm` special-cases the module `PFILES`, the area editor PFADM is a PFile). The runtime stays; the rest changes.

1. **Entry kind is explicit and required.** `ITEM <level> pfile|area|file <NAME> <description>`. The guess in INIT
   (`ovl_init.asm`, the area and PFile passes) and in `area_select` is removed; the old `ITEM n item NAME` form is dropped.
   The `.LST` lines the editor writes carry the kind.
2. **Every area has its own folder**: `DATA/<AREA>/<AREA>.MEN` and `.LST` (plus its art and `MODULE.TXT` sections).
   `DATA/PFILES/` holds only program folders (`<NAME>/<NAME>.PF`). `P-Files` is an ordinary area, `Games` a sub-area with its
   own folder. No fallback to the old location: GOLDEN and STOCK files are moved by hand once.
3. **No special case for the name `PFILES`** in the code (`screen.asm` `BOARD=P`, the place tables in `ovl_init.asm`): it names
   the program store, not an area.
4. **The area editor is built in** (a shared overlay for `A`, `AL`, `AT`, `K`, `ML`, `X` on any area, aware of the three kinds), and
   PFADM is removed from `system/data/pfiles/`. Needs overlay space (all 16 slots are used): decide where it lives first.
5. Update `areas.md`, `pfile-sdk.md` where it names the area folder, and the `pfadmsim`, `cmdsim` and `boardsim` scenarios.

Order: 1, then 2 and 3 together, then 4, then G-Files (`gfiles-plan.md`).

## REU and overlay slots (owner, 2026-12-09)

The target hardware always has a **16 MB REU** (256 banks). So no fallback is needed for a small REU: remove the `reu_mb >= 2`
test in `ovl_preload`, the VISED fallback to the line editor and the REU-size check item. Overlay slots go beyond 32: one
unshifted range of banks (4 boards use banks 0-63 at most, so banks 64 and up are free), `bank = OVL_BASE + (slot >> 4)`, replacing
`OVL_BANK2`, `ovl_names30` and the special cases in `ovl_nc` and `ovl_reuset`. Measure first: the per-slot tables in the core
(`ovl_inreu`, `ovl_llo`, `ovl_lhi`) grow with the slot count, and 205 bytes of core are free.
