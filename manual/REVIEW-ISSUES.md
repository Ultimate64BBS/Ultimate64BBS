# Concerns found while writing the manual

`gh` is not installed on this machine, so these could not be filed on GitHub. Each section is written as one issue
(title, then body) to paste into the issue tracker. Nothing here has been tested on the board.

## 1. Manual: screen-code reference (chapter 12) is unverified

Written from comments in `src/mci.asm` and the shipped `MODULE.TXT` files. Confirmed in the code: `^Yq1` cancels every
mode (including kolorific), `^Yq0` does the same then sets cyan. Not confirmed, please test each on ANSI and PETSCII:

- `^Yr`, `^Yu`, `^Yo` arguments (on/off values), `^Yh` and `^Yb` (does the argument count?), `^Yp` print directions.
- `^Y^`, `^Y!`, `^Y>`, `^Y<`: assumed up, down, right, left from the dispatch order.
- `^Yk`: argument is a character (`0-9`, `j-o`), not a number; check `^Yk0` ends it.
- `^Y@` flag values 1, 2, 64 (128 is set by the board for MODULE.TXT text form and is not documented).
- `^Qt` and `^Qj` full syntax and the condition letters; labels (`^Q<number>}`).
- `^Q#0 NAME}` and `^Q*n file}`: argument forms and path rules.
- `^Q.n}` (width/column form, used as `^Q.39}` in the shipped files) is not in the command table I read.

## 2. Manual: variable table needs a "which screen" column

The same variable numbers mean different things on different screens (`v108`-`v112` are caller names on the status
screen, but user-list rows on the user list; the EA/EU screens reuse `v108`-`v122` for account fields). The reference
lists them in one table. Document the meaning per screen, and verify `v1` (handle, used by the goodbye screen), the
register ranges (`v60`-`v69` numeric, `v70`-`v74` string) and the status variables `v90`-`v95`.

## 3. Manual: facts to confirm

- `EA` accepts a handle as well as a number.
- Nothing in the board writes files while nobody is logged on (the manual says hard reboots are safe then), and what the
  nightly maintenance at the default hour (04:00) does if the board is rebooted during it.
- Installation chapter: say to quit the board before copying `U64BBS.PRG`, and that overlays in `BOARD/OVERLAYS` made
  for an older build are skipped with a message on the console and in the log.
- Advanced chapters: the P-File service table in chapter 9 was copied from `docs/pfile-sdk.md` and not compared with
  `sdk/u64bbs.inc`.

## 4. Manual: PDF build is untested

`scripts/mkmanual.py` needs pandoc and WeasyPrint, neither installed here. First real build will be the CI run
(`REQUIRE_MANUAL=1` makes a missing tool a failure). Check the table layout, the code blocks and the table of contents.

## 5. Source comment points to a missing file

The header comment of `src/mci.asm` says "see docs/skin.md", which does not exist.

## 6. Relay repository: CI and project disagree on the .NET version

`Ultimate64BBS/Ultimate64BBSRelay`: the projects target `net11.0`, but `.github/workflows/build.yml` installs `10.0.x`. Its README (reviewed
and updated, uncommitted) now says .NET 11.
