# Reference: commands

Commands are typed at the menu prompt. The access level is the lowest that may use the command: 0 new, 1 user, 2 assistant
sysop, 3 sysop. Commands come from `MAIN.MEN` (the main menu only) and `GLOBAL.MEN` (every prompt); see *Customising*
to rename them, change the level, or switch one off.

## Everywhere (GLOBAL.MEN)

| Command | Level | What it does |
| --- | --- | --- |
| `?`, `H`, `HELP` | 0 | help screen. `HELP <topic>` explains one topic and `HELP LIST` shows the numbered topics. After a topic the prompt (`Help/WHO: `, the topic like an area; a board's own prompt brackets apply) takes another topic by name or number, `<` and `>` for the previous and next topic, `?` for the table, and Enter or `Q` to return to the main prompt |
| `C`, `CHAT` | 1 | page the sysop |
| `CC`, `CONF` | 1 | currently an alias of `J` (join a conference); this may change in a later release, for example to chat directly from user to user |
| `EU` | 0 | edit your profile (edited in place; the handle is read-only; real name, location and email are required) |
| `EP` | 0 | edit your preferences: `1` the local time (the board's clock moved by whole hours, -12 to +14: `=` adds an hour, `-` subtracts one, Enter keeps it), `2` the editor (line or visual), `3` the main menu labels (letters or numbers), `4` the grid of the main menu (shown on entering it, always, or never); Enter leaves |
| `GRID` | 0 | show the command grid of the main menu now |
| `F`, `FEEDBACK` | 1 | send feedback to the sysop |
| `HI`, `HIDE` | 1 | hide yourself from WHO |
| `MR` | 1 | read mail |
| `MS` | 1 | write mail (takes a name or number) |
| `MUF`, `MUFFLE` | 1 | muffle messages |
| `O`, `OFF`, `Q` | 0 | log off (`O!` logs off without asking) |
| `OLM` | 1 | send a one-line message to someone online |
| `PW`, `PASSWORD` | 0 | change your password |
| `SQ` | 0 | set or change your security question |
| `WHO` | 0 | who is online |
| `NIGHT` | 3 | run the nightly maintenance now |

## Main menu only (MAIN.MEN)

| Command | Level | What it does |
| --- | --- | --- |
| `P`, `PFILES` | 1 | the P-Files area (games and programs) |
| `UL` | 1 | the user list (`UL 2` shows page 2; at the prompt `>` `<` `Q` and a number for details) |
| `EA` | 3 | the account editor (`EA n` opens account n; `D` deletes) |
| `J` | 1 | join a conference |
| `B` | 1 | the Boards area (message bases) |
| `G`, `L`, `N`, `U`, `V` | 1 | G-files, lists, news, uploads, voting: shown as "under construction" in this release |

## Inside a message base (BOARDS.MEN)

| Command | Level | What it does |
| --- | --- | --- |
| `L`, `LIST` | 0 | list the boards |
| `S`, `SCAN`, `LST` | 0 | scan the threads of this base |
| `<`, `PREV`; `>`, `NEXT` | 0 | previous / next board |
| a number | 0 | go to that board |
| `R n`, `R n/k`, `READ` | 0 | read item n, or its k-th response; `R` alone reads the next message of the thread |
| `N`, `RN`, `NEW` | 0 | read what is new |
| `P`, `POST` | 1 | post a message |
| `RES`, `RESPOND` | 1 | respond to the message read last |
| `Q`, `BACK` | 0 | back to the list |
| `D n`, `UD n` | 3 | delete item n (or n/k) / bring it back |
| `M` n BASE, `MOVE` n BASE | 3 | move message n to another base |
| `E` n, `EDIT` n | 3 | edit the text of message n in the line editor |
| `RB`, `REBUILD` | 3 | rebuild the index of the base from its message files |
| `A name [level] [title]` | 3 | add a base (the area editor's `B` entry); `AL` (a folder), `AT`, `K`, `ML`, `X`: the area editor |

## The editors (mail, feedback)

The visual editor (set with `EP`, ANSI): Ctrl-X bar (`A` abort, `S` save, `N` new, `L` line editor), Ctrl-P preview through MCI, Ctrl-Y `\`, Ctrl-Q `{`, Ctrl-R repaint, cursor keys, Home, End, Delete, Backspace. On a PETSCII terminal: F4 bar, F3 preview, F6 repaint, F5/F7 page, HOME start, CLR/HOME erase all (asks).
The line editor: `.A` abort, `.S` save, `.L` list, `.R` read, `.D` delete, `.E` edit, `.I` insert, `.N` new, `.W` word wrap, `.O` line numbers, `.F` find, `.C` copy,
`.K` replace, `.$` search and replace, `.J` justify, `.>` margin, `.M` MCI Read, `.Q` quote the last message read, `.H` or `.?` help, `.V` the visual editor. A dot command is typed
as a period, its letter and Enter.

## Editing screens

`EU`, `EA` and the area editor look alike: a title, numbered items, then "Enter the # of the item to change, or press ENTER
to continue." Choosing a number edits the value in place (Enter keeps it; a required item cannot be left empty).

## The area editor (sysop, inside an area)

`A` adds an entry, `AL`, `AT`, `K`, `ML` and `X` change, move and remove entries; the lists are written for you.
