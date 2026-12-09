# BOARD: your own files, and the stock board

**Names:** there are two layers, **SYSTEM** (what ships) and the **board's own folder** (yours). `BOARD` is the name these documents use for the board's own folder; on a real board it is the folder named in its `BOARD=` line (for example `GOLDEN`, `stock` or `/SD/PROD`). (The program and its tests still call that folder `LOCAL` internally; it is the same thing.) A file there is read first, then the one in `SYSTEM`. There is no third layer, and each board has its own folder (the overlay window and `SYSTEM` are shared).

Everything the sysop changes lives in `BOARD`; `SYSTEM` holds what ships. A file in BOARD wins:

| What | BOARD | then |
| --- | --- | --- |
| screens (`NAME.ANS`, `.P80`, `.P40`, `.ASC`) | `BOARD/MODULES/<module>/` | `SYSTEM/MODULES/<module>/` |
| sections of `MODULE.TXT` | `BOARD/MODULES/<module>/MODULE.TXT`, found first, section by section | the shipped `MODULE.TXT` |
| command lists | `MAIN.MEN` in `MODULES/MAIN`, `GLOBAL.MEN` in `MODULES/GLOBAL` (only your lines: add, redefine, or `off` to switch a shipped command off; the shipped file is read behind it) | `MAIN.MEN`, `GLOBAL.MEN` |
| overlays | `BOARD` (when it is for this build) | `SYSTEM/OVERLAYS` |
| PFiles | `BOARD/MODULES/AREAS/<AREA>/<NAME>/` | `SYSTEM/MODULES/AREAS/<AREA>/<NAME>/` |

`BOARD/DATA` (users, logs, stores, profiles) is data, not an override: it is always used.

## Colour standard of the stock board

**Since 2026-12-08 the shipped screens use colour roles** (`^Yct` text, `^Yck` key, `^Ycs` separator, `^Ycr` error ...: the letters g-u) and the board's
palette (`[PALETTE]` and `[PALETTEP]` in `PALETTE.TXT` (`BOARD/MODULES/PALETTE.TXT`, else the shipped `SYSTEM/MODULES/PALETTE.TXT`), one colour per role, loaded by MAINT.OVL op 11 into `pal_tab` for every board) says which
colour each one is. The table below lists the stock palette by number; a board with its own look overrides the palette sections, not the screens
(manual chapter 8, "Colour roles"). Numbers in a section still work.

The shipped `SYSTEM` `MODULE.TXT` files use the normal colours below, and every shipped screen and PFile follows them. In
`MODULE.TXT` (`^Yc<n>`) and in `[ROW]` templates the number is the ANSI colour (0-7, 8-15 bright); PETSCII callers get the
same 16 numbers through `pet_colors` in `src/mci.asm`. A board with its own look overrides **every** section it shows
(see "No stock bleeding through" below) and writes its own standard next to its content (the Golden Temple's is
`docs/colors.md` in GoldenTempleBBS).

| Colour | ANSI | PETSCII | Use |
| --- | --- | --- | --- |
| `c6` | cyan | cyan | prompt and label text ("Enter your Handle.", "Password", field names) |
| `c7` | white | white | emphasis and what the caller types: keys (`Y`, `Enter`, `NEW`), values, numbers, the input |
| `c5` | magenta | purple | the `:` or `?` that ends a prompt, separators (`/` in `Y/N`, `(dir)`) |
| `c1` | red | red | errors and refusals: invalid, unknown, taken, too short, not available |
| `c2` | green | green | notices to the caller: locked, board closed or full, idle warning, "You are registered." |
| `c3` | yellow | yellow | a name that is a place or a module in a list (the Module column of WHO) |

A prompt is cyan text, a purple colon, then the white input: `^Yc6Password^Yc5: ^Yc7`. Lists and tables (WHO, OLM, UL, the `?` lists) are one pattern, and a
section that shows the same table (OLM is WHO plus a prompt) is copied from it, not drawn again: header bar `^Yz5`
(purple) in `c6` over the column titles, to the width of the screen (`^Q.39}` or `.79}`), then `^Yz0`; number column `c7`,
name column `c6`, time `c5`, module `c3`; the prompt under it follows the prompt rule. When a screen needs something the
table has not got, add it here first.

## The modules that have a MODULE.TXT

Each module has its own MODULE.TXT (stock in `SYSTEM/MODULES/<MODULE>/`, yours in `BOARD/MODULES/<MODULE>/`, yours first), read into a 9,216-byte buffer: TERMTYPE (the terminal detection notices: ANSI, ASCII, CGFX), MAIN (the main menu, prompts, the logon and idle messages), **GLOBAL** (the commands that work at every prompt: `GLOBAL.MEN`, the help lists, WHO, OLM, user lists, EU/EA/EP/PW, mail, chat and the editor messages), LOGOFF, CONSOLE, **NEWUSER** (what a new caller sees at New and the security question: NEWHANDLE, NEWPASS, NEWAGAIN, NEWDONE, NEWFROM, NEWTAKEN, NEWMISS, NEWSHORT, NEWNAME, NEWCLOSE, NEWFULL, NEWQ, NEWA, NEWAA, NEWADIFF, NEWREDO, NEWREVIEW, BADANS, SQASK, SQASKU, SQDONE, SQGONE, SQNONE, FORGOT, FORGOTQ, FYNO, FYYES, FYQUIT; since 2026-12-04 these are not in MAIN's file, so a BOARD copy of MAIN does not carry them). A section is found in the module of the screen that shows it; the messages an overlay says (the `#named` ones) are sections of MAIN.

**A banner for New.** `NEWUSER/NEWUSER.ASC` (or `.ANS`, `.P80`, `.P40`, in `BOARD/MODULES/NEWUSER/` or `SYSTEM/MODULES/NEWUSER/`, as `LOGON.ASC` is for the logon; the "Choose a handle" prompt is the section NEWHANDLE) is shown once when a caller types NEW, before "Choose a handle"; without a file nothing is shown. In New a refused handle is asked again (it never goes back to the logon prompt) and the fifth failed try of the call (a handle or a password that will not do) says goodbye.

## The security question

A caller may set a **security question** and its **answer** (at registration, after "You are registered.", Enter skips; later with `SQ`, and item 6 of EU: the question is shown after the colon and edited in place; deleting it all removes the question and its answer). After a wrong password for an account that has one, the board shows "Invalid password." and the question (the question is not a secret). The right answer lets the caller set a new password and he is logged on; a wrong answer counts like a wrong password (three tries per call, and toward the ten-minute lock). The answer is never kept: `BOARD/DATA/USERS/NNN/SECQ.SEQ` (NNN = the account number, 64 bytes) holds the question (31 characters at most, zero ended), its own 8 byte salt and the first 16 bytes of SHA-256(salt + "?" + the answer in capitals, 15 characters at most). Delete the file and the account has none. The words and colours are the sections NEWQ, NEWA, SQASK, SQDONE, SQGONE, SQNONE and FORGOT of the NEWUSER module. The user record (64 bytes, USERS file) is unchanged; the answer is typed in the open (it shows as typed).

## No stock bleeding through (a board with its own look)

A section in `BOARD/MODULES/<module>/MODULE.TXT` wins over the shipped one, section by section, so a board that has its own
colours has to override every section the caller can see (logon, new user, prompts, errors, lists, help, edit account,
logoff); a section it does not carry shows in the stock colours. Check with `grep '^\[' system/modules/*/MODULE.TXT`
against the board's own.

A section name is at most 9 letters or digits (a longer `[NAME]` line is not seen as a section).

**Limit:** the BOARD and the shipped `MODULE.TXT` of a module are kept one after the other and read into the 9,216-byte
screen buffer (`$7600-$99FF`, `TR_BASE`) whenever a section is needed. When the two together are longer than 9,216 bytes the
end of the shipped file is not used (the BOARD file is first, so it always wins); a full copy of the shipped file in BOARD
hides all of it anyway. Each file alone must stay under 9,216 bytes (a longer BOARD file overran the buffer and hung the
board on 2026-12-04, before the end was cut). Count the bytes after every edit (`wc -c`): the stock MAIN file is 8,798 bytes and a BOARD copy that grows past 9,216 shows "SCREEN FILE MISSING" at login. A board that copies the stock files into BOARD and edits them therefore works
as it is.

## Seeing the stock board

**Removed (2026-12-07):** the Use BOARD switch no longer exists (the board's folder is always used; a board with an empty folder shows the stock look). The old text follows for history. Setup (F3) **Use BOARD (Y/N/P)**: `Y` everything in BOARD is used; `N` a stock board; `P` the stock look (no BOARD `MODULE.TXT`, screens or banners of the other modules) with your PFiles, the BOARD command lists, overlays and the PFILES module's own files (lists, banners) from BOARD. Restart after a change; F5 on the console reads the screens again at once (even with callers online) but not the menus.


## The command lists: `[ROW]`

The main menu (`?`) and the global help are made from one section for each command the caller may use: `[ZM<name>]`
for the main menu table, `[ZH<name>]` for the global one (a command without a section is not listed: that is how
`WOF` and the sysop-only commands stay out). A section is either text for the MCI interpreter (it starts with `^Y`),
or a **data row** with two bars:

    [ZMUL]
    UL|User list|List the accounts (UL 2: page 2).

A data row is shown through the section `[ROW]`, one place for the whole style:

    [ROW]
    ^Yc7%3c^Yc6 %11n^Yc5: ^Y:2^Yc7%d^Y:0^Yn1

`%c` is the command, `%n` the name and `%d` the description; digits after the `%` pad the field with spaces to that
width. To restyle every list, put your own `[ROW]` (and `[HELP]`, `[MAINMENU]` for the heading) in
`BOARD/MODULES/MAIN/MODULE.TXT`; a single command can be given a section of its own the same way.

Callers of 80 columns get the data rows two to a line; a section `[COLS]` holding one digit sets 1 to 4 columns
(`[COLS]` then `3`). The rows must end with `^Yn1`; each row but the last of a line has that replaced by a tab to the
next column stop (2 columns: 40; 3: 27, 54; 4: 20, 40, 60), so keep the `[ROW]` fields narrower than a column
(for 4 columns: the command, a space and a name of about 15 characters). Callers of 40 columns always get one.

## The user list (UL)

At the prompt of a user list page: `>` (or Enter, space, `.`) next page, `<` (or `,`) the page before, `Q` leaves, and a
number followed by Enter shows that user (screen `[ULDET]` in the MAIN module: number, handle, level, calls, From and
Banner; never the real name or the email). The keys are decided by `ul_keyop` in USERS.OVL (op 14); the core only
passes the key and acts on the answer (`ea_res`: 0 nothing, 1 a message, 2 a page, 3 leave, 4 details).

A page is twenty rows, and the section `[ULIST]` shows each row from three parts of its string variable, so each can have its own colour: `v130`-`v149` the number, `v150`-`v169` the handle and `v170`-`v189` the level and calls (row 1 is `v130`, `v150`, `v170`; row 20 is `v149`, `v169`, `v189`). The page and the number of pages are `v90` and `v91`. (In the shipped text the handle is cyan in the Golden Temple's copy; a BOARD `[ULIST]` that still uses `v107`-`v126` would show only the numbers.)

## Area banners

An area (for example P-Files) shows `NAME.ANS` (ANSI callers) or `NAME.P80` then `NAME.P40` (PETSCII; 40 columns: `.P40` only) from its module's folder as it is, before its list; without one it shows `NAME.ASC`. The lookup is MENU.OVL op 21. Commands that belong to your board only (WOF) go in `BOARD/MODULES/MAIN/GLOBAL.MEN`, not in the shipped one; a name in it replaces the shipped command of that name, and `SQ  0  off` switches one off.
