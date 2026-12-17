# Operation

## Running the board

Run `U64BBS.PRG` and leave the C64 Ultimate on. The board needs no keyboard once it runs: callers reach it through
the relay. The Ultimate's own screen shows the **status screen** (one row per node, the clock, the log) and
the keys below work on the Ultimate's keyboard or on a USB keyboard attached to it. With several boards the status screen
shows one board at a time (see *Running several boards*).

To stop the board press RUN/STOP + RESTORE; you are back at BASIC. Pressing RUN/STOP alone never stops the board.

## Console keys

| Key | Action |
| --- | --- |
| F1 | the views of the status screen, one after the other: Host view, Board 1, Board 2, a blank screen, then the Host view again |
| F2 | watch a caller: the next caller on each press, then back to the status screen |
| F3 | setup menu (see chapter *Configuration*) |
| F4 | not used (shown as Resv) |
| F5 | reload the screens from disk; with callers online the override screens and PFiles are reloaded live |
| F6 | set yourself Avail or Away: is the sysop interested in chat |
| F7 | local logon on node 0, like any caller (on the board in view) |
| F8 | local logon as the sysop, with no questions asked (on the board in view) |
| RUN/STOP | end the local call (the board keeps running) |
| RUN/STOP + RESTORE | quit the board and return to BASIC |

The board starts in the **Host view**: the title, all four nodes, each caller's row in the colour of his board. F7 and F8
are greyed out there, because there is no board to log on to. Press F1 to go to a board's view: F2, F3, F5, F6, F7 and F8
then act on that board. A caller who is not logged on yet is called Guest. During a local call F1 still peeks at the status
screen and back.

### Watching a caller (F2)

F2 shows what the caller sees, as it goes out. Two rows at the bottom show the node, the user and the keys.
What you type goes to the caller as if they had typed it.

| Key while watching | Action |
| --- | --- |
| F2 | the next caller; after the last one the status screen |
| F1 | back to the status screen |
| F3 | lock or unlock the caller's keyboard (what they type is dropped) |
| F5 | chat mode on or off: the caller's keys are echoed back to them and what you type is shown on their screen |
| F7, then Y | log the caller off (goodbye screen, then hang up) |

There is no history: the screen starts empty. A PETSCII caller is shown as it is; an ASCII or ANSI caller is shown
without colours and cursor moves. A caller inside a PFile (a game) is not shown and gets none of your keys.

## The first logon

The first account that is created becomes the sysop. A new caller types `NEW` at the logon prompt and answers the
sign-up questions (handle, password, username as `First.Last`, a security question for a forgotten password). Press F8 on the
console to log on as the sysop without any of this.

## Sysop commands

Commands are typed at the menu prompt. Every command has a minimum access level: 0 new user, 1 user,
2 assistant sysop, 3 sysop.

| Command | Level | What it does |
| --- | --- | --- |
| `EA` | 3 | the account editor: find an account, change its level, handle, password, profile fields; delete it |
| `UL` | 0 | the user list (sysops see more columns) |
| `WHO` | 0 | who is online, with the module each caller is in |
| `OLM` | 1 | send a one-line message to a caller who is online |
| `C`, `CHAT` | 0 | a caller pages the sysop (see *Chat*) |
| `J`, `CONF` | 1 | the chat conference (rooms: see *The conference* below) |
| `CC name [reason]` | 1 | private chat: pages a caller and puts you both in a room of two |
| `N` | 0 | the news (Main) |
| `V`, `VOTE` | 0 | the voting booth |
| `LC` | 0 | the last callers |
| `L`, `LIST` | 0 | the BBS list (Main) |
| `NIGHT` | 3 | run the nightly maintenance now (see *Maintenance*) |
| `FTNIN` | 3 | import FidoNet mail now (see *Message bases*) |
| `P`, `G` | 0 | the P-Files and G-Files areas (games and other programs, text files); the area editor lives there for the sysop |
| `B`, `U` | 0 | the Boards area (message bases) and the UD Boards area (file bases) |
| `EU` | 0 | edit your own profile, password and security question |
| `EP` | 0 | edit your preferences (see *Preferences*) |
| `TERM` | 0 | choose the terminal type (ANSI, ASCII or PETSCII) and the columns (40 or 80) for this call; nothing is saved in the account |
| `GRID` | 0 | show the main menu grid again |
| `HI`, `MUF` | 1 | hide yourself from WHO, or muffle messages |
| `MS`, `MR` | 1 | write and read mail |
| `F` | 0 | feedback to the sysop |
| `?`, `H`, `HELP` | 0 | the command list; the `Help:` prompt shows the topic (`Help/WHO:`) |
| `O`, `Q` | 0 | log off (`O!` logs off without asking) |

The list of commands is data: it lives in `MAIN.MEN` and `GLOBAL.MEN` (see *Configuration*), so a board can rename
them, change the level they need or add areas.

## The conference

`J` (or `CONF`) joins the conference, from any prompt: every line you type goes to the callers in your room. A line starting with `/` is a command; `/?` lists them. Room 0 is the lobby; the sysop can add up to three rooms of their own (the `[CCROOMS]` section of Main's `MODULE.TXT`), and a caller can make a private room.

| Command | What it does |
| --- | --- |
| `/L` | list the rooms and who is in them |
| `/R n` | move to room n; `/R` alone goes to the lobby; `/R` into a free private room makes one |
| `/W`, `/WH` | who is in your room, who is on the board |
| `/Q` | leave the conference |
| `/MU name`, `/HI name` | muffle a caller, hide from one |
| `/OLM name text` | send an online message |
| `/CC name` | start a private chat |
| `/X`, `/X J`, `/X N` | your settings: show them, hide or show the join and leave notices, use your handle instead of your name in rooms of real names (kept in your account) |
| `/XR`, `/XR n text` | the room's settings (its controller or the sysop): topic, names, access levels, capacity, doors, chaos (11), lurk timeout (13, minutes), entry message (16) and exit message (17) |
| `/IN name`, `/UN name` | invite and uninvite a caller (also one who is not on) |
| `/PA name` | pass the room's control to another caller |
| `/NA text` | name (give a topic to) the room |
| `/CO`, `/PE` | the sysop only: take control of any room, make a room permanent |
| `-name text`, `+name text`, `!text`, `=text` | whisper, address, yell, action |

The caller who makes a private room is its **controller**: the controller invites, uninvites, passes control and sets the room up with `/XR`. `/XR` lists items 1 topic, 2 names, 6 access, 7 doors, 9 show on `/L`, 10 public, 11 chaos, 12 capacity, 13 lurk timeout, 16 entry message and 17 exit message; `/XR n value` sets one, and the two messages are 30 characters at most. To change the sysop's rooms, copy `[CCROOMS]` from `SYSTEM/MAIN/MODULE.TXT` into `BOARD/MAIN/MODULE.TXT` and edit it (one topic a line, up to three rooms), then press F5.

An idle caller in a private room moves to the lobby after the lurk timeout. `CC name reason` outside the conference pages a caller and puts you both in a room of two.

## Chat

Callers page the sysop with `C`; the sysop does not page callers. F6 on the console sets you Avail or Away, which
tells callers whether you are interested in chat. To talk to a caller, or to step into any session at any time, press
F2 until you are watching that caller, then F5 for chat mode: what you type is shown on their screen and their
keys are echoed back to them. F3 locks their keyboard if you need to, and F7 then Y logs them off.

## Accounts

`EA` opens the account editor. Search by handle or number, then pick the item to change. The items are 1 handle, 2 username, 3 from, 4 banner, 5 level, 6 password and D delete this account (there is no email any more). The username is the caller's real name as first.last (letters and dots; a typed space is a dot, capitals are kept as typed, at most 35 characters); only the sysop can change it or the handle, and no two accounts may share a handle or a username (`Sysop` is nobody's). `D` on an account that is already deleted asks again and then frees its handle and username for good; the account number stays unused.
Changes take effect at once and are saved to the account's own folder under `BOARD/USERS`.

Access levels: 0 new (waiting for the sysop), 1 user, 2 assistant sysop, 3 sysop. What each level may do is set
by the level numbers in the `.MEN` files.

**To promote a user** (to assistant sysop, or any level): type `EA` and the account's number or handle, choose item **5 (Level)**, and enter the new level (0 to 3). The level of account 1, the sysop account, never changes (the item is shown in grey); any other sysop may change his own level, for example to step down (nobody can delete his own account). Level 2 (assistant sysop) has no fixed powers: it is up to you which features to give it, by setting the minimum level of each command in `MAIN.MEN` and `GLOBAL.MEN` (see *Customising*). A future version of the user list will let you pick out level 0 users for promotion.

## Preferences

`EP` has five items: 1 the editor (line or visual), 2 the labels of the main menu grid (letters or numbers), 3 the grid itself: **Entry** shows it when the caller enters the main menu, **Always** shows it again whenever the prompt comes back, **Never** leaves it out (the command `GRID` shows it at any time), 4 **Music**, **Disabled** or **Enabled** (the default is Disabled): whether the caller wants ANSI music; it is kept in the user record (byte 62, bit 3) and is for a future music call of the PFile SDK, nothing plays by itself yet, and 5 the local time (the board's clock moved by whole hours: RETURN keeps it, `=` adds an hour, `-` takes one off; the time in the Main prompt and in an area's prompt is yours). The items sit in two columns (1 and 2, then 3 and 4, then 5 alone) on an 80 column terminal, in one column on a 40 column one.

## Mail and messages

Mail is private, from one account to another, written in the editor (`MS`) and read with `MR`. `MS` also takes a FidoNet-style address (`MS 64:500/1`): the board asks for the name and the subject, and the message leaves as netmail through the network whose zone matches (see F3, Networks); a copy stays in your mail. Netmail that arrives for a caller's name appears in `MR`; netmail for a name the board does not know goes to the sysop. A caller
gets a notice at the prompt when mail arrives while they are online. Mail is never deleted by the board.

### The two editors

Mail, feedback and the test file are written in one of two editors. Each caller chooses with `EP` (item 2, *Editor*):

- **The visual editor** (ANSI and PETSCII callers, the board picks the right one for your terminal). A blue header shows the title, who the mail is
  to and its subject, and the line and column. Type, move with the cursor keys, Home, End, Delete and Backspace. A line is a paragraph: it is as
  long as you type it (240 characters) and is wrapped on the screen only; no line break is put into the text. **Ctrl-X** opens a bar:
  **A** abort (asks Y/N), **S** save or send, **N** new (erases the message, asks Y/N), **L** switch to the line editor with the text as it is.
  **Ctrl-P** clears the screen and shows the message as the reader will see it, with MCI commands interpreted; any key returns.
  **Ctrl-Y** and **Ctrl-Q** type the MCI command characters, shown as `\` and `{`. **Ctrl-R** repaints the screen (and finds the cursor again).
  **On a Commodore (PETSCII, 40 or 80 columns)** the editor works the same way with the keys a C64 has: **F4** (or Ctrl-X) opens the bar, **F3** (or Ctrl-P)
  is the preview, **F6** (or Ctrl-R) repaints, **F5** and **F7** page up and down, **HOME** goes to the start of the message, **CLR/HOME** erases the whole
  message (it asks Y/N), **INST/DEL** delete and backspace, and the Commodore graphics can be typed and are kept. There is no line and column display, and
  Ctrl-Q is not available (on a C64 it is cursor down); Ctrl-Y gives `\`. The local console keeps F1, F2, F5 and F7 for itself, so use the cursor keys there.
- **The line editor** (everyone else): type a line at a time; a period at the start of a line begins a **dot command**. Every dot command shows its
  name and waits for Enter (`.S` Enter saves, `.D 3` Enter deletes line 3). `.H` shows help; `.M` (MCI Read) shows the lines through MCI; `.V` switches
  to the visual editor. Ctrl-Y and Ctrl-Q are typed as `\` and `{` here too.

### Message bases

`B` at the main menu opens the Boards area, a list of message bases (and folders of bases). The prompt shows where you are, as a path such as `Boards/General:`; a board can change the brackets and colours of it. Enter a base by its number. In a base:
`L` lists the boards, `S` scans the threads (in P-Files and G-Files `L` and `S` are the same command), `<` and `>` go to the previous and next board, a number jumps to that board, `R n` reads
item n (a thread is an item, and only its first post has a number; `R n/k` reads the k-th response, `R` alone goes on along the thread), `N` reads what is new, and after each message the prompt "More responses. Respond, Pass, or ENTER to continue>" waits for one key (ENTER the next response, `P` pass, `Q` quit, `R` respond, `A` again, `L` the last response, `?` the keys); the key you press is echoed as a word (Again, Last, Pass, Quit, Respond), `P` posts a message (it asks the subject for a new thread and an optional `To:` account), `RES` answers the message read last and `Q` goes back.
Posting uses the same line or visual editor as mail (`.S` saves). The board remembers how far each caller has read in each base.
On a 40-column (PETSCII) terminal the scan leaves out the author and the date. The sysop can kill a message with `K n` (for good: there is no undelete); `RB` rebuilds the index from the message files (after copying messages in by hand, or if the index is damaged); `E n` edits the text of a message in the line editor (`.S` saves it, `.A` aborts); `M n BASE` moves a message to another base (a copy there, deleted here). `TAG` and `NET` (sysop) put a FidoNet echo's area tag and its network on a base; `NM` writes a netmail; `FTNIN` imports FidoNet mail now (it also runs in the nightly maintenance). The networks of a board (up to eight) are set in its F3 editor (Networks row): Enter or 1-8 opens one, and on a network's page D deletes it. Netmail (`NM`) and the import (`FTNIN`) use all eight.

`U` at the main menu opens UD Boards, the file bases. They list and read like message bases, and in a file base `D n` downloads a file, `U` uploads one (ZMODEM) and the sysop's `K` removes a file.

## Last callers

`I`, `INF` or `INFO` (level 0, main menu) shows the system information screen: `INFO.ANS` (ANSI), `INFO.P80` and `INFO.P40` (PETSCII) or `INFO.ASC` (plain text, MCI codes allowed), the first that fits the caller. Put your own in the `MAIN` folder of the board (it comes before the shipped `SYSTEM/MAIN/INFO.ASC`, which is only a stub). It is in the `?` list and in the main menu grid.

`LC` (level 0, from any menu) shows the ten most recent calls on this board, newest first: handle, where from (the *From* line of the profile), logon date and time and minutes online (`online now` for a caller who is on). A hidden caller (`HI`) shows too: hiding only affects `WHO`. Every call is a line, a new registration counts, a wrong password does not, and if the sysop was the previous caller a new sysop logon updates that line instead of adding one. The list is the file `PROF/LASTCALL.BIN`, one for each board. A 40-column PETSCII caller gets two rows a caller.

The heading is the section `LCHEAD` (`LCHEAD4` for 40 columns, `LCNONE` for an empty list) of the BOARDS module; art in `LOGON/LASTCALL.ANS`, `.P80`, `.P40` and `.ASC` (your board's folder first, then `SYSTEM`) replaces it. The MCI code `{#1 LC}` puts the list inside any screen, for example `WELCOME.ASC`.

## Voting

`V` at the main menu goes straight into the Voting Booth, one message base in the area `VOTING` (the prompt is `[Voting Booth]:`). A topic is a message; the votes are kept in a small file per topic. In the booth:
`L` lists the topics, a number (or `R n`, `V n`) shows topic n, `N` makes a new topic and `Q` or `/` goes back to the main menu. `?` lists the keys.

A new topic asks for the **Voting Topic**, then the text that frames it in the line editor (`.S` saves), then two to eight choices (an empty line ends them) and a last "Are you sure?". A topic shows its text and the possible answers; a number casts the vote, and voting again changes it (a green `*` marks your choice). ENTER shows the results: the share of accounts that voted and each choice with its count and percent. Callers without an account, and everyone once a topic is closed, see the results only. After the logon, a caller who has not voted on the newest open topic is offered it.

The caller who made a topic, and the sysop, also get **Edit**, **Delete** and **Close** (a closed topic says so and the key becomes **Open**). Edit opens a menu: **T** changes the name (the old one is shown to change or accept), **M** edits the text in the line editor, and **O** edits the options: `A` adds one (eight at most), `D n` deletes one (two must stay) and `C n` changes its text. Votes are kept; only the votes for a deleted option are lost. Delete turns the topic into an ordinary message; the sysop's `K n` removes the message itself. The texts are the `VOT*` sections of the BOARDS `MODULE.TXT`; that file may not grow past 8,192 bytes once its comment lines are stripped, or the last sections are lost.

## News

`N` at the main menu goes straight into the News, one message base in the area `NEWS` (the prompt is `[News]:`). Everyone reads it and only the sysop posts (level 3): `L` lists the items, a number (or `R n`) reads one, `N` reads what is new, `Q` or `/` goes back to Main, and the sysop's `P`, `E n`, `K n` and `RB` post, edit, kill and rebuild as in any base. Put your own art in `NEWS/_BBS/ENTRY.ANS` (and `.P80`, `.P40`, `.ASC` for PETSCII and plain terminals) in the board folder; it is shown when a caller enters the News.

After the logon a caller who has not read all of it is told `News: n unread. Read now? (y/N)`; `y` goes in. The count is the number of the newest message less the last one the caller read, so a message the sysop killed since is counted too. An empty base says `There is no news.` (section `[NNONE]` of the BOARDS `MODULE.TXT`).

## P-Files (games and programs)

A P-File is a program written for the board (see the PFile SDK in the repository, `docs/pfile-sdk.md`). Install one
by copying its folder into `BOARD/<AREA>/` (the area that will list it: `BOARD/PFILES/MINES/MINES.PF`) and adding an entry with the area editor (`A` in the P-Files menu).
Only one caller at a time can be inside a P-File marked single-player. After adding or changing a P-File press F5.

## FidoNet

The board reads and writes FidoNet packets and nothing more: it does no mailer or tosser work. A tosser or mailer on a PC (binkd, say) moves the packets to and from the board's folders `PROF/FTN/IN` and `PROF/FTN/OUT`, for example by FTP. Set a network up on the console: F3, the board, the **Networks** row, Enter or 1-8 for a network. Each network is a file `FTN1.CFG` .. `FTN8.CFG` in the board folder with the keys `NET` (its name), `ADR` (your address `zone:net/node[.point][@domain]`), `ON` (Y or N), `ORG` (origin line) and `RN` (Y: send the username as the name). A message base joins a network with `TAG` (the echo's area tag) and `NET` (the network), inside the base. `FTNIN` imports the packets now (the nightly run does too); `NM` and `MS` with a netmail address write the outgoing packets.

## Maintenance

Once a day (default 04:00) the board deletes daily log files older than `LOGDAYS` (default 30, never less than 7).
Settings are in `BOARD/MAINT.CFG` (see *Configuration*). With several boards the maintenance does not yet run for every board (see *Running several boards*). The same run imports the FidoNet packets (see *FidoNet* below). The `NIGHT` command runs it now. The log gets the
line `MAINT OLD LOGS DELETED` when files were deleted. Mail, accounts and messages are never deleted.

## Logs

The board writes one text file per day to `BOARD/LOG/YYYYMMDD.TXT`: logons, logoffs, failed passwords,
sysop actions. Read them on a PC by copying them off the Ultimate (FTP).

## Routine

- **Daily:** read the day's log (`BOARD/LOG/`) for failed logons and errors.
- **Regularly:** back up `BOARD` (each board's folder) and the machine file (see *Backup*).
- **Occasionally:** check the free space on the flash, SD card or USB drive that holds the board.

## Backup

To restore: unzip the release, copy the board folders back and put the machine file into `/FLASH/CONFIG`.

Back up regularly, and always before you make any change to the board, the relay or the PC they run on.

Everything of yours is under `BOARD` (with several boards, each board's folder) and the machine file `/FLASH/CONFIG/U64BBS.CFG`. Copy those to a PC
(FTP is enough; do it regularly) and you can restore the board on a fresh Ultimate. `SYSTEM` and `U64BBS.PRG` come back from the
release zip.
