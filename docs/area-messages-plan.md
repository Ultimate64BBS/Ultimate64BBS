# Messages of the areas in module files: plan (draft 2026-12-12, for the owner to decide)

> **Status (2026-12-16, audit):** steps 1-4 are built; `system/boards`, `udboards` and `areaed` all have a `MODULE.TXT`. The 'Decisions for the owner' section is closed.


Owner intent: every module has a `MODULE.TXT` of its own, not only MAIN and GLOBAL. Today the message bases, the area editor,
the lists, the transfers and PFiles keep their words in the code, so a sysop cannot change them (and a wording change costs a
build). This plan moves them into module files, the way MAIL, ED, EP and the account editor already work.

## State today (2026-12-12)

- Modules with a `MODULE.TXT`: console, global, logoff, main, newuser, termtype. The areas (`boards`, `gfiles`, `pfiles`,
  `udboards`) have `_BBS` (lists, art) and no module file.
- An overlay says a message with `msg_say` / `#named "NAME"` (`src/msg.inc`, `src/msgmac.inc`): the section `NAME` of the module
  of `MSG_DEF` (a screen number; `mod_tab` maps a screen to its module). The board's own file wins over the shipped one
  (`SYSTEM/<module>/MODULE.TXT`, the board's `<module>/MODULE.TXT`). `msg_say` returns C=1 when the section is missing.
- The module list is fixed in the core: `MOD_COUNT`, `scr_dirs` (8 bytes a name), `mod_first`, `bund_ok/llo/lhi` (the bundle of each
  module sits in the REU), `mod_tab` (one entry per `SCR_*`). A module costs about 12 core bytes (see `global-module-plan.md`,
  which added GLOBAL the same way). Core headroom is 406 bytes (2026-12-12).
- Hard-coded text in the area overlays (counted by hand, strings with `.null`/`.text`, about 150 of them, 2.6 KB of text):

| Overlay | What it says | Strings | Text bytes |
|---|---|---|---|
| AREAED, AREAED2, AREAED3, AREADEL, AREAED.INC | the area editor: questions (Name, Title, Read level, Are you sure?), Changed., Added., Cancelled., No item., Empty., Delete folder?, errors | about 54 | 640 |
| AREALST | list headers, Not in a base. | 3 | 30 |
| MSGS, MSGS2, MSGS3, MSGS4, MSGS5 | reading, posting (subject, Cancelled.), E n, M n BASE, RB, D, UD, base errors | about 49 | 810 |
| XFER, ZSEND, ZRECV, ADOPT | DL, U, file transfers, adopting files | about 17 | 330 |
| BOARDS (BOARDS.OVL) | the Boards list screens and prompts | about 27 | 520 |

## Design

**Modules.** One module file per kind of place, named like the place's folder, so the sysop finds the text next to the place:

| Module | Holds the messages of | Screen for `MSG_DEF` |
|---|---|---|
| `BOARDS` | message bases: reading, posting, delete, base errors, the Boards prompts (MSGS*, BOARDS.OVL) | new `SCR_` value |
| `UDBOARDS` | file bases: DL, U, ZSEND, ZRECV, ADOPT | new |
| `GFILES` | G-Files entries (GFILE.OVL) | new |
| `PFILES` | PFile messages the core says (not the PFile's own) | new |
| `AREAED` | the area editor (sysop only; used in all four), the list headers (AREALST) | new |

Five new modules is about 60 core bytes. If that is too much, the cheaper form is **one** `AREAS` module for all of the above
(about 12 bytes); the sections are then named with a prefix per place (`BD…`, `UD…`, `GF…`, `PF…`, `AE…`). Decision 1 below.

**Where the files live.** Shipped: `system/<module>/MODULE.TXT`. A board's own copy (only what it changes, the same rule as MAIN):
`<board>/<module>/MODULE.TXT`. `_BBS` stays meta only (owner), so a module file is not put in an area's `_BBS`.

**Section names.** Each message is a section; the name is the overlay's prefix and a short key: `BDNOBASE`, `BDNOTIN`, `AEQLEVEL`, `AECANC`.
The look is the one of the existing sections (`^Yn1 ^Ycr text ^Yck ^Yn1`: new line, colour, text, colour, new line), so a sysop can restyle
one message without touching the code. Questions that wait for a key keep their code (`n_ask`, `ae_key`); only their words move.

**The shipped file is the one source of truth.** An in-code fallback costs the same bytes the move is meant to save, so the overlays
keep no fallback text. The build checks that every `#named` name an overlay uses exists in the shipped module file (a script
`scripts/chkmsg.py`, run in `build.sh` and CI): a missing name fails the build instead of showing nothing on a board.

**Prefilled values and numbers** (the level, the title) are code, not messages, and stay in the overlay: only the label text moves.

## Steps (each ships by itself, and the board keeps working between them)

1. **The check script and one module.** `scripts/chkmsg.py` (every `#named` name exists in its shipped module). Add the `BOARDS` module in
   the core (`scr_dirs`, `mod_first`, `bund_*`, `mod_tab`, one `SCR_` screen to point `MSG_DEF` at) and move the base-error messages of
   MSGS*/XFER/ADOPT first (Base not found., You are not inside a base., No such message., ...: about 12 strings). Verify on the real board.
2. **Message bases.** The rest of MSGS*, BOARDS.OVL (about 70 strings). Each overlay gets smaller: the saved bytes are reported.
3. **The area editor.** AREAED* and AREALST into the `AREAED` module (about 55 strings). Questions and results.
4. **File bases and G-Files, PFiles.** XFER, ZSEND, ZRECV, ADOPT, GFILE.
5. **Docs and manual.** `docs/overlay-map.md` (which module an overlay uses), the manual chapter on changing text, `docs/decisions.md`.
6. **A sysop tool** (later, owner's call): list the sections of a module and what they say, so a board can copy the stock text into its
   own file (the stock-to-LOCAL rule: all text and colour editable in the board's files; a full copy must fit the 9,216-byte buffer).

Tests: the simulators check message text (`tests/msgsim.py` and others), so the shipped module files must be in their fixtures
(`system/` already is). Each step runs `msgsim`, `boardsim`, `cmdsim`.

## Costs and risks

- Core bytes: 60 (five modules) or 12 (one). REU: a bundle per module, 1-4 KB each, small against the 16 MB.
- Every module file must stay under the 9,216-byte buffer: the largest, BOARDS, is about 1.5-2.5 KB with the markup.
- A board that already copied a module file keeps working: the lookup falls back to the shipped section when the board's file lacks it
  (that is how `msg_say` works now).
- Fixed-length buffers: some messages are built from parts (a name before the text, v108/v119). Those stay code that fills a section's
  variables; the plan lists them per step before they move.
- Timing: every message becomes a REU read and a section search; they are rare, not in loops, so no speed concern.

## Decisions for the owner

1. Five modules (one per place, plus the area editor) or one `AREAS` module?  (Recommendation: five: matches your "every module has
   its own file"; the 48 core bytes are available. One module is the fallback if the core gets tight.)
2. The area editor's messages: its own `AREAED` module, or inside the module of the place the sysop is in?  (Recommendation: its own: the
   words are the same in every place.)
3. No fallback text in code, with the build check instead?  (Recommendation: yes.)
4. Start with step 1 (the base errors, the messages we just changed) as the proof?

**Status 2026-12-12:** steps 1-4 are built (see `docs/decisions.md`, "Area messages in module files"). Step 5 (docs) is in progress; step 6 is open.
GFILES and PFILES have no texts of their own to move. ZRECV and the F3 screens stay in code (reasons in the decision).
