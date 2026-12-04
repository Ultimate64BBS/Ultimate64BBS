# LOCAL: your own files, and the stock board

Everything the sysop changes lives in `LOCAL`; `SYSTEM` holds what ships. A file in LOCAL wins:

| What | LOCAL | then |
| --- | --- | --- |
| screens (`NAME.ANS`, `.P80`, `.P40`, `.ASC`) | `LOCAL/MODULES/<module>/` | `SYSTEM/MODULES/<module>/` |
| sections of `MODULE.TXT` | `LOCAL/MODULES/<module>/MODULE.TXT`, found first, section by section | the shipped `MODULE.TXT` |
| command lists | `MAIN.LOC`, `GLOBAL.LOC` (the same name as the `.MEN`, read in front of it) | `MAIN.MEN`, `GLOBAL.MEN` |
| overlays | `LOCAL` (when it is for this build) | `SYSTEM/OVERLAYS` |
| PFiles | `LOCAL/MODULES/PFILES/<NAME>/` | `SYSTEM/MODULES/PFILES/<NAME>/` |

`LOCAL/DATA` (users, logs, stores, profiles) is data, not an override: it is always used.

## Seeing the stock board

Setup (F3) **Use LOCAL (Y/N/P)**: `Y` everything in LOCAL is used; `N` a stock board; `P` the stock look (no LOCAL `MODULE.TXT`, screens or banners of the other modules) with your PFiles, the `.LOC` command lists, overlays and the PFILES module's own files (lists, banners) from LOCAL. Restart after a change. (The old text follows.)


Setup (F3 on the console) has a fifth setting, **Use LOCAL (Y/N)**, stored as `LOCAL=Y` or `LOCAL=N` in
`/FLASH/CONFIG/U64BBSCFG.SEQ`. With `N` the board ignores the LOCAL screens, `MODULE.TXT` sections, `.LOC` lists,
overlays and PFiles (so there is no WOF, no `MAIN.ANS`): it looks as it does when it is installed. Save, then restart
(the screens are cached at start-up; F5 on the console reads them again (the override screens at once, even with callers online) but not the menus).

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
`LOCAL/MODULES/MAIN/MODULE.TXT`; a single command can be given a section of its own the same way.

## The user list (UL)

At the prompt of a user list page: `>` (or Enter, space, `.`) next page, `<` (or `,`) the page before, `Q` leaves, and a
number followed by Enter shows that user (screen `[ULDET]` in the MAIN module: number, handle, level, calls, From and
Banner; never the real name or the email). The keys are decided by `ul_keyop` in USERS.OVL (op 14); the core only
passes the key and acts on the answer (`ea_res`: 0 nothing, 1 a message, 2 a page, 3 leave, 4 details).

## Area banners

An area (for example P-Files) shows `NAME.ANS` (ANSI callers) or `NAME.P80` then `NAME.P40` (PETSCII; 40 columns: `.P40` only) from its module's folder as it is, before its list; without one it shows `NAME.ASC`. The lookup is MENU.OVL op 21. Commands that belong to your board only (WOF) go in `LOCAL/MODULES/MAIN/GLOBAL.LOC`, not in the shipped `GLOBAL.MEN`.
