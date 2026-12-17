# Reference: commands

Commands are typed at the menu prompt. The access level is the lowest that may use the command: 0 new, 1 user, 2 assistant
sysop, 3 sysop. Commands come from `MAIN.MEN` (the main menu only), `GLOBAL.MEN` (every prompt) and the `_BBS/INDEX.MEN` of the
area you are in (P-Files, G-Files, Boards, UD Boards); see *Customising* to rename them, change the level, or switch one off.

## Everywhere (GLOBAL.MEN)

| Command | Level | What it does |
| --- | --- | --- |
| `?`, `H`, `HELP` | 0 | help screen. `HELP <topic>` explains one topic and `HELP LIST` shows the numbered topics. After a topic the prompt (`Help/WHO: `, the topic like an area; a board's own prompt brackets apply) takes another topic by name or number, `<` and `>` for the previous and next topic, `?` for the table, and Enter or `Q` to return to the main prompt |
| `C`, `CHAT` | 0 | page the sysop |
| `CC` | 1 | `CC name [reason]`: private chat. Pages a caller and puts you both in a room of two; the caller types `CC` and your name to answer |
| `J`, `CONF` | 1 | join the conference (global: any prompt) |
| `LC` | 0 | the last callers |
| `VOTE` | 0 | the voting booth |
| `EU` | 0 | edit your profile: handle and username (both read-only), from, security question and answer, banner and password (edited in place; from is required) |
| `EP` | 0 | edit your preferences: `1` the editor (line or visual), `2` the main menu labels (letters or numbers), `3` the grid of the main menu (shown on entering it, always, or never), `4` music (Disabled, the default, or Enabled: ANSI music for callers whose terminal plays it; only the setting exists so far), `5` the local time (the board's clock moved by whole hours, -12 to +14: `=` adds an hour, `-` subtracts one, Enter keeps it); Enter leaves |
| `GRID` | 0 | show the command grid of the main menu now |
| `F`, `FEEDBACK` | 0 | send feedback to the sysop |
| `HI`, `HIDE` | 1 | hide yourself from WHO |
| `MR` | 1 | read mail |
| `MS` | 1 | write mail (takes a name, a number or a netmail address `zone:net/node`) |
| `MUF`, `MUFFLE` | 1 | muffle messages |
| `O`, `OFF`, `Q` | 0 | log off (`O!` logs off without asking) |
| `OLM` | 1 | send a one-line message to someone online |
| `WHO` | 0 | who is online |
| `NIGHT` | 3 | run the nightly maintenance now |
| `TERM` | 0 | change the terminal type and the columns for this call (it asks again, as at the logon; nothing is saved in the account) |
| `FTNIN` | 3 | import the FidoNet packets from `PROF/FTN/IN` into the message bases now (the nightly run does it too) |

## Main menu only (MAIN.MEN)

| Command | Level | What it does |
| --- | --- | --- |
| `?`, `H`, `HELP` | 0 | the command list of the main menu, then the global one |
| a number | 0 | the area of that number in the grid: P-Files, G-Files, Boards, UD Boards, and Voting (the Voting entry of the grid is the `ITEM` line of `MAIN.MEN`) |
| `P`, `PFILES` | 0 | the P-Files area (games and programs) |
| `G`, `GFILES` | 0 | the G-Files area |
| `B`, `BOARDS` | 0 | the Boards area (message bases) |
| `U`, `UDBOARDS` | 0 | the UD Boards area (file bases: messages with files) |
| `UL` | 0 | the user list (`UL 2` shows page 2; at the prompt `>` `<` `Q` and a number for details) |
| `EA` | 3 | the account editor (`EA n` opens account n; `D` deletes) |
| `J` | 1 | join a conference |
| `V`, `VOTE` | 0 | the Voting Booth (see "Voting" in the operation chapter) |
| `N`, `NEWS` | 0 | the News (see "News" in the operation chapter) |
| `L`, `LIST` | 0 | the BBS list |
| `VOTING` | 0 | the Voting Booth (same as `V`) |
| `NEWSAREA` | 3 | the News as an area: the sysop's way to its area editor (`A`, `AL`, ...) |
| `VOTINGAREA` | 3 | the Voting Booth as an area, for the sysop |

## In every area (its `_BBS/INDEX.MEN`)

| Command | Level | What it does |
| --- | --- | --- |
| `?`, `H`, `HELP` | 0 | the commands of this place |
| `Q`, `BACK`, `/` | 0 | back up one level (`Q!` goes straight to the main prompt) |
| a number | 0 | enter that entry |
| `<`, `>` | 0 | the previous and next folder or board |
| `TITLE` | 9 | not a command: the line of the menu file that gives the place its title (a caller never types it) |
| `VIEW` | 0 | News and Voting: the same as a number, read the item |

## P-Files and G-Files

| Command | Level | What it does |
| --- | --- | --- |
| `L`, `S` | 0 | the entries of the place if it has any, else its folders |
| `A` | 3 | add an entry (the area editor) |
| `AL` | 3 | add a folder |
| `AT` | 3 | edit an entry's title and level |
| `K` | 3 | remove an entry |
| `ML` | 3 | move an entry |
| `REL n` | 3 | P-Files only: read PFile n of the list from the card again now (a PFile whose file is gone is unloaded), without an F5 |
| `X` | 3 | alphabetize the list |
| `AO` | 3 | adopt orphans: files in the folder that are not in the list become entries |

## Inside Boards (message bases)

| Command | Level | What it does |
| --- | --- | --- |
| `L`, `LIST` | 0 | list the boards |
| `S` | 0 | the entries of the place; in a base, the threads |
| `R n`, `R n/k`, `READ` | 0 | read item n, or its k-th response; `R` alone reads the next message of the thread |
| `N`, `RN`, `NEW` | 0 | read what is new |
| `P`, `POST` | 1 | post a message (a base may ask `To:` first) |
| `RES`, `RESPOND` | 1 | respond to the message read last |
| `K n`, `KILL n` | 3 | kill item n (or n/k) for good; there is no undelete |
| `M n BASE`, `MOVE n BASE` | 3 | move message n to another base |
| `E n`, `EDIT n` | 3 | edit the text of message n in the line editor |
| `RB`, `REBUILD` | 3 | rebuild the index of the base from its message files |
| `TAG`, `NET` | 3 | the echo's area tag and network of this base (a typed line is up to 16 characters) |
| `NM` | 3 | send netmail: asks address, name, subject and text, writes a packet to `PROF/FTN/OUT` |
| `A name [level] [title]` | 3 | add a base (the area editor's `B` entry); `AL` adds a folder, `AT`, `ML`, `X` as above, `KL` removes an entry or a base |

## Inside UD Boards (file bases)

The same reading, posting and sysop commands as Boards (`R`, `N`, `P`, `RES`, `M`, `E`, `RB`, `L`, `S`, `A`, `AL`, `AT`, `KL`, `ML`, `X`), except `K`, `TAG`, `NET` and `NM`, and with the file commands:

| Command | Level | What it does |
| --- | --- | --- |
| `D n`, `DOWNLOAD n` | 0 | download file n (ZMODEM) |
| `U`, `UP`, `UPLOAD` | 1 | upload a file (ZMODEM) and describe it |
| `K n`, `KILL n` | 3 | remove file n |
| `A` | 3 | inside a file base: adopt a file that was put in the base's folder (outside a base, `A` adds a base) |

## In the conference (`J`, `CONF`)

A line starting with `/` is a command, anything else is said to the room. See *The conference* in chapter 6 for the table: `/L /R /W /WH /Q /? /MU /HI /OLM /CC /X /XR /IN /UN /PA /CO /PE /NA`, and the line prefixes `-name` (whisper), `+name` (address), `!` (yell) and `=` (action). `/XR 17 text` sets the exit message of a private room, `/XR 16 text` its entry message.

## The editors (mail, feedback)

The visual editor (set with `EP`, ANSI): Ctrl-X bar (`A` abort, `S` save, `N` new, `L` line editor), Ctrl-P preview through MCI, Ctrl-Y `\`, Ctrl-Q `{`, Ctrl-R repaint, cursor keys, Home, End, Delete, Backspace. On a PETSCII terminal: F4 bar, F3 preview, F6 repaint, F5/F7 page, HOME start, CLR/HOME erase all (asks).
The line editor: `.A` abort, `.S` save, `.L` list, `.R` read, `.D` delete, `.E` edit, `.I` insert, `.N` new, `.W` word wrap, `.O` line numbers, `.F` find, `.C` copy,
`.K` replace, `.$` search and replace, `.J` justify, `.>` margin, `.M` MCI Read, `.Q` quote the last message read, `.H` or `.?` help, `.V` the visual editor. A dot command is typed
as a period, its letter and Enter.

## Editing screens

`EU`, `EA` and the area editor look alike: a title, numbered items, then "Enter the # of the item to change, or press ENTER
to continue." Choosing a number edits the value in place (Enter keeps it; a required item cannot be left empty).

## The area editor (sysop, inside an area)

The commands are in the tables above (`A`, `AL`, `AT`, `K` or `KL`, `ML`, `X`, `AO`); they change, move and remove entries, and the lists are written for you.
