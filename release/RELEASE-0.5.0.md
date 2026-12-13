## Ultimate64 BBS 0.5.0

File bases with ZMODEM, FidoNet netmail and packet import, a generated main-menu grid, 16 palette roles, and a pass over the message and area commands.

### Upgrading from 0.4.0
- **The board layout moved on again.** Areas, folders and bases keep their meta (`INDEX.LST`, `INDEX.MEN`, `ENTRY.*`, `BASE.INF`, `ITEMS`, indexes) in a `_BBS` folder inside the place; there is no `FILES` folder any more (file entries and PFile programs sit directly in the area or folder). **Run `scripts/migrate_layout.py <board folder>` on an existing board** (see `docs/layout.md`, `docs/areas.md`).
- **Message base changes:** `K n` kills for good (`D` and `UD` for messages are gone); posting and responding ask `To (optional):`.
- **Palette:** 16 roles (letters g to v) in `PALETTE.TXT`; the old legacy names are gone (clean cut). A board's own `MODULE.TXT` must not contain `;` lines (the shipped ones do, they are stripped when packaged).
- The line editor's messages now live in the MAIN module (sections `ED...`); HIDE and MUF say sections of the GLOBAL module. A board that overrides those sections in its own module files needs to move them.
- Deploy the PRG and **all** overlays from the same release (`U64BBS/SYSTEM/OVERLAYS`), then do a cold start.

### New
- **File bases (UD Boards):** `D` download, `U` upload by ZMODEM, `K` kill, `A` adopt existing files; file sizes in the list.
- **FidoNet:** importer (`FTNIN`), netmail out (`NM`), `TAG` and `NET` per base, an F3 Networks page for up to four networks (`FTN1.CFG` to `FTN4.CFG`); `scripts/ftn-sync.ps1` moves packets between binkd and the board.
- **Main menu:** a grid generated from the command tables (`GRID`, EP preferences), Main and Global blocks with headings, numbered main block.
- **Area messages in module files:** BOARDS, UDBOARDS, GFILES, PFILES and AREAED modules; every section has a comment above it (`scripts/modstrip.py`). Help prompt and reading-key echo.
- **Message list:** column headings (From, Date), titles aligned with the rows, the year in the date.
- **Area lists** in cells (two to a line on 80 columns), bases with their own read and write levels, `A`, `AL`, `AD` create folders and bases, `KL` removes a tree.
- **Multi-board:** nightly maintenance for every board, per-board console colour; disk clicks are a host setting (`CLICK=`).
- **Under the hood:** 64 overlay slots, 41 overlays (an overlay over 3,584 bytes fails the build), command tables in the REU (only MAIN and GLOBAL resident), core headroom 85 bytes. The CI now runs every simulator (boardsim, msgsim, usersim, maintsim, filesim, pausesim, bootsim, all zmodemsim scenarios).

### Fixed
- Paging sound that could not stop; line editor `E n` loading only 120 bytes and the reader stopping early; upload hangs after an empty editor save; `AL` with a bad level printing a raw section name.

### Not verified on real hardware
- The 04:00 trigger of the nightly maintenance (the `NIGHT` command works).

The manual is `U64BBS-0.5.0-manual.pdf`; checksums are in `SHA256SUMS.txt`.
