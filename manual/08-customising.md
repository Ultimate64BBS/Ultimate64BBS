# Customising the board

## The rule: SYSTEM ships, BOARD is yours

**Names:** there are two layers, **SYSTEM** (what ships) and the **board's own folder** (yours). `BOARD` is the name these documents use for the board's own folder; on a real board it is the folder named in its `BOARD=` line (for example `GOLDEN`, `stock` or `/SD/PROD`). (The program and its tests still call that folder `LOCAL` internally; it is the same thing.) A file there is read first, then the one in `SYSTEM`. There is no third layer, and each board has its own folder (the overlay window and `SYSTEM` are shared).

Everything that comes in the release lives in `U64BBS/SYSTEM`. Everything you change lives in `U64BBS/BOARD`. A file in
`BOARD` wins over the same file in `SYSTEM`, so an upgrade can replace `SYSTEM` without touching your work. **Never
edit files in `SYSTEM`**: copy the file into `BOARD` (same module folder, same name) and edit the copy.

| What | Put your version in | Falls back to |
| --- | --- | --- |
| Screens (`NAME.ANS`, `.P80`, `.P40`, `.ASC`) | `BOARD/<module>/` | `SYSTEM/<module>/` |
| Text sections of `MODULE.TXT` | `BOARD/<module>/MODULE.TXT`, found first, section by section | the shipped `MODULE.TXT` |
| Command lists | `BOARD/MAIN/MAIN.MEN`, `BOARD/GLOBAL/GLOBAL.MEN` and an area's `BOARD/<AREA>/_BBS/INDEX.MEN` (only your lines; the shipped file is read behind yours) | the shipped lists |
| P-Files | `BOARD/<AREA>/<NAME>/` | `SYSTEM/<AREA>/<NAME>/` |
| Overlays | not yet: the overlays are loaded once and shared by all boards, so a board has none of its own | `SYSTEM/OVERLAYS` |

`BOARD` (accounts, logs, mail, P-File stores) is data, not an override, and is always used.

After a change, press **F5** on the console: the screens are read again at once, even with callers online. The command
lists (`.MEN` files) are read when the board starts.

### One folder for each board

There is no longer a Use BOARD switch. A board's folder (`BOARD` on a board with one folder) holds everything that is
yours; to see the stock board, start a board whose folder is empty. With several boards each has its own folder and so its
own look: see *Running several boards*.

## Screens

A screen is a text file for one terminal type. For a caller the board picks, in order: `NAME.ANS` (ANSI callers),
`NAME.P80` then `NAME.P40` (PETSCII at 80 or 40 columns; at 40 columns only `.P40`), then `NAME.ASC` (plain text,
which may contain MCI codes). ANSI, P80 and P40 files are shown as they are, so they are the place for art. Make art
with any ANSI editor (PabloDraw, Moebius) for `.ANS`; the logon art is `LOGON/LOGON.ANS`, the welcome screen
`LOGON/WELCOME.ANS`, and the art of an area or folder is `ENTRY.ANS` (`.P80`, `.P40`, `.ASC`) in its `_BBS` folder (`BOARD/<AREA>/_BBS/`), shown when the caller enters it.

## MODULE.TXT: the words and colours

Prompts, messages, lists and menus are sections in each module's `MODULE.TXT`:

```
[SECTIONNAME]
text with codes
```

A section name has at most ten letters or digits (A-Z, 0-9; a header with any other character is not a section and its text joins the section above). The modules that have one: `MAIN` (the main prompt, the area prompt, the menu grid, the `?` lists and the line editor's messages: the sections `ED...`), `GLOBAL` (mail, chat, the account editors, EP, WHO, HIDE and MUF), `BOARDS` (message bases: reading, posting, netmail), `UDBOARDS` (file bases), `AREAED` (the area editor), `NEWUSER` (what a new caller sees, the security question), `LOGOFF`, `CONSOLE`, `TERMTYPE` (the
terminal detection notices). Copy the stock file into `BOARD/<module>/` and change what you want, or carry
just the sections you change.

The shipped files have a comment line above every section (a line that starts with `;`) that says what the section is and
where it is used: read them to find the section you want. The board does not read comments: they are taken out when the
files are shipped, so **do not put `;` lines in your own `MODULE.TXT`** (they would be printed as text).

**Two limits:**

- A board with its own look must override **every** section a caller can see (logon, new user, prompts, errors,
  lists, help, account editor, logoff). A section you do not carry still shows in the stock colours.
- The shipped and your `MODULE.TXT` of a module are read into a 9,216-byte buffer. Each file alone must stay under
  9,216 bytes; if both together are longer, the end of the shipped file is not used (yours always wins).

### Codes in the text

In the files, a command starts with the control character Ctrl-Y (a longer one with Ctrl-Q), followed by a letter and one character. Because control characters are awkward to type, a `MODULE.TXT` section also accepts a stand-in: a backslash instead of Ctrl-Y, and braces for Ctrl-Q. This manual writes them that way: `\c6` sets the colour to cyan, `\z2` selects a background, `{v117}` prints the string variable 117; write `\\` or `{{` for the characters themselves. (The backslash is byte `$5C`: on a Commodore 64 it shows as the pound sign £, on an Amiga or PC as `\`.) The full list is in *Reference: screen codes*. The board's text files are made with these and the
sections are normal text otherwise, so copy a stock section and change the words. Colours (`\c<n>`):

| Code | Colour | The stock board uses it for |
| --- | --- | --- |
| `c6` | cyan | prompt and label text |
| `c7` | white | emphasis and what the caller types |
| `c5` | magenta (PETSCII purple) | the `:` or `?` ending a prompt, separators |
| `c1` | red | errors and refusals |
| `c2` | green | notices to the caller |
| `c3` | yellow | a place or module name in a list |

The numbers are the ANSI colours (0 to 7, 8 to 15 bright); PETSCII callers get the same 16 numbers mapped to the
C64 palette. A prompt is cyan text, a purple colon, then the white input: `\c6Password\c5: \c7`. Decide your
own colour standard and write it down next to your files, so every screen follows the same one.

### Colour roles: the palette

The stock screens do not use those numbers. They use **roles**, letters from `g` to `v` in the place of the digit
(`\cg` is the primary role, `\cj` the text role), and the board's **palette** says which
colour each role is. A board with its own look therefore changes one section and keeps the stock screens, instead of
copying every one of them. The roles (the stock colour is in the last column):

| Role | Letter | The stock board uses it for | Stock colour |
| --- | --- | --- | --- |
| `PRIMARY` | `g` | the main colour: prompts, labels, titles, headings | 6 cyan |
| `SECOND` | `h` | the background of a header bar (`\zh`), the `:` or `?` ending a prompt, separators | 5 magenta |
| `THIRD` | `i` | a place or module name in a list | 3 yellow |
| `TEXT` | `j` | keys, numbers, values, names, what the caller types | 7 white |
| `INFO` | `k` | notices to the caller | 6 cyan |
| `SUCCESS` | `l` | done, added, saved (not used by the stock screens yet) | 2 green |
| `WARNING` | `m` | a question ("Are you sure?", "Want to see more?") and cautions | 3 orange |
| `ERROR` | `n` | errors and refusals | 1 red |
| `DISABLED` | `o` | fields that cannot be changed (grey) | 8 grey |
| `UNKNOWN` | `p` | "Unknown command." (a mistyped command is not an error) | 7 white |
| `PROMPT` | `q` | a question or prompt: "Password", "Enter the # of the item", "Are you sure?" | 6 cyan |
| `PLACE` | `r` | the place in the prompt: `Main`, `Boards/General` (the breadcrumb of the area prompt) | 6 cyan |
| `PRIMARY+` | `s` | the bright shade of PRIMARY: grid labels on a board that wants them brighter | e light cyan |
| `SECOND+` | `t` | the bright shade of SECOND: grid keys on a board that wants them brighter | d light magenta |
| `THIRD+` | `u` | the bright shade of THIRD | b light yellow |
| `TEXT+` | `v` | the bright shade of TEXT: banner text on a bar, headings | f white |

`w` to `z` are free for your own roles. (The names are the palette standard of `docs/palette-standard.md`; the old `PTEXT` style names are gone.) The palette is two sections of the file `PALETTE.TXT`: `[PALETTE]` for ANSI callers and `[PALETTEP]` for PETSCII callers (the numbers are the same 16 colours as above). A
line is `g=6 PRIMARY`: the role letter, `=`, a colour 0-9 or a-f, and a name for people .
Copy the shipped `PALETTE.TXT` into the board's `BOARD` folder (a file there is used instead of the shipped one, as a whole; a role you leave out is black) and change the colours. A number in a screen (`\c6`) still works, so mixed files are fine.

To read a file by role name, `python3 scripts/palnames.py --expand <file>` turns `\cg` into `\c<PRIMARY>`, and `--compact` turns it back
before the file goes on the board (the board only knows the letters). `python3 scripts/palettize.py <file>` rewrites a `MODULE.TXT` of yours from numbers to roles by the same rules the stock files were rewritten with (check the result: `c6` is "text"
unless it comes before a bar or a column).

## Menus and commands

The commands at the main menu are the lines of `MAIN.MEN`; the ones that work at every prompt are in `GLOBAL.MEN`.
One line per command: names (comma separated), the lowest access level (0 new, 1 user, 2 assistant sysop, 3 sysop),
the action, and the operand:

```
UL     1   entry UL
P, PFILES  1  area PFILES
```

Actions are `screen NAME` (show a screen), `entry NAME` (run a board function), `area NAME` (open a menu of its own),
`item` (an entry in an area), `hangup`; an area's `INDEX.MEN` also has `title`, `back`, `select` (a number picks an entry) and `list`. In `BOARD` write only your lines: a name in your file replaces the shipped
command of that name, and `OLM  0  off` switches a shipped command off.

How a command appears in the `?` list is the section `[ZM<name>]` (main menu), `[ZB<name>]` (inside an area) or `[ZH<name>]` (global help); the cells of the main menu grid are `[ZG<name>]`: a data
row `NAME|Title|Description` is drawn through the one section `[ROW]`, so one edit restyles every list. A command
without a section is not listed (that is how sysop-only commands stay hidden). Callers at 80 columns get the rows
two to a line; the section `[COLS]` holds one digit (1 to 4) to change that.

## Areas

An **area** is a menu of its own: a numbered list of entries (games, folders, bases), its own prompt, and `Q` to go
back. The shipped areas are **P-Files** (`P`), **G-Files** (`G`), **Boards** (`B`, message bases) and **UD Boards** (`U`, file
bases), each a folder of the board (`PFILES`, `GFILES`, `BOARDS`, `UDBOARDS`); the news (`NEWS`) and the voting booth (`VOTING`) are areas too, so seven of the eight area slots are in use. Inside it, `_BBS/INDEX.MEN` holds its commands, `_BBS/INDEX.LST` its entries and
`_BBS/ENTRY.*` its art. The area editor (`A` to add, and others, inside the area, for the sysop) writes the entries for
you. The prompt shows where the caller is (`Boards/General`): it is built from the sections `APO` (the start), `APS` (the separator), `APN`
and `APT` (a numbered title) and `APC` (the colon), so one edit restyles every area. See `docs/areas.md`
in the repository for the file formats.

## P-Files

A P-File is a program for the board, in its own folder `BOARD/<AREA>/<NAME>/` (`AREA` is the area that lists it) with a `PFILE.INF` and the
program parts (`<NAME>.PF`). Copy the folder in, add it to an area with the area editor, then press F5. Developers: the PFile SDK
is `docs/pfile-sdk.md` in the repository, and the chapter *Advanced: the P-File SDK* explains it. How the board's own code is split into overlays is in *Advanced: overlays*.

## The user list

At the user list prompt: `>` (or Enter, space) next page, `<` the page before, `Q` leaves, a number and Enter shows that
user (number, handle, level, calls, From and Banner; never the username). The page layout is the section
`[ULIST]`, which draws each of the twenty rows from three parts so that each can have its own colour.

## The security question

A caller can set a security question and answer at sign-up or later (items 5 and 6 of `EU`). After a wrong password
the board shows the question; the right answer lets the caller set a new password. The answer is stored only as a
salted SHA-256 hash, so you cannot read it; deleting `BOARD/USERS/<number>/SECQ.SEQ` removes an account's question.

## Changing a screen safely

Ideally keep a second instance of the board, on a second Ultimate, to test on. (Testing in another folder on the same Ultimate means taking the live board down while you test, which costs you downtime.) Make and try your change there. When it looks right, send the file to your live board over FTP, into `BOARD/<module>/`, and press F5 on the console to reload it. Keep a copy of the file you are replacing, and back up `BOARD` first.

## A checklist for a board with its own look

1. Start a board with an empty folder once and note every screen a caller sees.
2. Copy the `MODULE.TXT` of MAIN, GLOBAL, BOARDS, UDBOARDS, AREAED, NEWUSER, LOGOFF, CONSOLE and TERMTYPE into `BOARD/<module>/`.
   (GLOBAL holds the messages of the commands that work everywhere: help, WHO, OLM, EU/EA/EP, mail, chat, the editor. A board made before
   2026-12-07 kept them in MAIN and NEWUSER: run `python3 scripts/migrate_global.py <the board's folder>` once to move them. A board in the old
   `MODULES`/`DATA` layout needs `python3 scripts/migrate_layout.py <the board's folder>` first.)
3. Edit words and colours; keep each file under 9,216 bytes.
4. Add logon, welcome and banner art for ANSI and PETSCII.
5. Start the board with your folder, press F5, and walk through as a new caller on ANSI and on PETSCII.
6. Back up `BOARD`.

## Example: change a screen

Here *BOARD* means the board's folder from F3. To change the logon screen, copy `SYSTEM/LOGON/LOGON.ASC` (the shipped one is plain text; an `.ANS` file next to it is used for ANSI callers instead) to `BOARD/LOGON/`, edit the copy, upload it with an upper case name and press F5 on the console. The board uses your copy and leaves the shipped one alone. `{v110}` is the board's name on the New account screen only; other screens say it in their own text.
