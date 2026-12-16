# Conference commands (plan, 2026-12-15, built: steps a-k)

> **Status (2026-12-16, audit):** the steps a-k at the end of this file are the truth; the text before them is the original plan and is partly superseded. Built differently: the sysop rooms are the `[CCROOMS]` section of Main's `MODULE.TXT` (at most 3), not `LOCAL/CONF.TXT`; the room state is `cc_rf`, `cc_ra`, `cc_lk`, `cc_rc` in the core plus a **128 byte** REU entry at `$C600 + port*128` (topic 16, 16 invited account bytes, entry and exit message 30 characters each), not a one-page table; the commands are in CCP (16: `/R`, `/L`), CCQ (17: `/IN /UN /PA /CO /PE`), CCX (18: `/XR`) and CCR (63: `/MU /HI /OLM /CC /X /WH /?`); a private room is room 3 + port with `cc_inv` and has no `D` flag; there is no `Send OLM invitations` question. Chaos, the lurk timeout and the entry and exit messages are built (steps i, j, k).

The conference (`J` at Main, `CONF` in Global, `CC.OVL`) today is one room: every line goes to everyone on the board in `B_CC`; `/Q` leaves, `/W` lists who is here.
The owner wants the commands of the C-Net Amiga conference ("Conference Room Commands", screenshot of 2026-12-15). This plan lists them, what each needs, and
**how it fits with the private chat** (`docs/private-chat-plan.md`): the two are reconciled at the end.

## The commands (C-Net's list, and what we do)
| C-Net | Meaning | Here |
|---|---|---|
| `/CC` | request to chat privately with another user | the private chat of `private-chat-plan.md`; `/CC name [reason]` in the room is the same as `CC name` at a prompt |
| `/HIde` | hide from another user (he cannot see what you type) | per-pair: `/HI name` toggles; a hidden-from caller is skipped when your lines are delivered |
| `/List` | the rooms and the users in them | `Conference participants (#=control):`, then for every room `Room n  Topic` and each caller (handle, `(port n)`), `#` before the controller's name, `(room is empty)` for a room with nobody; private rooms are shown only to callers in them (and the sysop) |
| `/MUffle` | muffle another user (stop their OLMs) | per-pair: `/MU name` toggles; a muffled caller's lines, whispers and pages do not reach you |
| `/NAme` | in a real-name room, toggle the use of your real name | the real name is the **username** of the user list v2 (`First.Last`); the toggle picks it or the handle for `Name:` in that room |
| `/OLM` | an online message to another user | the existing OLM (`tk_send` path) from inside the room: `/OLM name text` |
| `/Quit` | back to the Main prompt | exists |
| `/Room` | move between the lobby and your own private room | see Rooms |
| `/Room n` | move to a room by number or topic | see Rooms |
| `/WHo` | who else is on the system and what are they doing | the WHO screen (`SCR_WHO`); `/W` stays "who is here" (today's behaviour) |
| `/X` | edit your conference preferences | see Preferences |
| `-` | whisper (a private message) | `-name text`: to that caller only, in the same room |
| `+` | address someone publicly | `+name text`: everyone in the room, shown as `Name (to Amy): text` |
| `!` | yell | `!text`: everyone in the room, shown as a shout (the notice colour, `Name yells: text`) |
| `=` | an action | `=text`: `*** Name text` (the notice colour) |

### The control commands page (second screenshot, 2026-12-15)
| C-Net | Meaning | Here |
|---|---|---|
| `/COntrol` | (sysop) take control of this room | the sysop (level 3) becomes the room's controller |
| `/Invite` | invite users into your private room | `/IN name` (C-Net's own short form is `/IN`; `/I` too): adds that caller's account to the room's invite list and tells them (`*** Amy invites you: /R 6`) |
| `/PAss` | pass control to another user in this room | `/PA name`: the controller becomes that caller |
| `/PErma` | (sysop) make this room permanent (survives without users) | `/PE`: the room is kept when empty (flag `P`); other rooms disappear when the last caller leaves |
| `/UNinvite` | uninvite (and kick out) users from your private room | `/UN name`: clears the bit; if the caller is in the room they are moved to the lobby |
| `/Verify` | verify the roster on all linked systems | **not planned**: boards are not linked (docs/decisions.md); the command answers `Not available.` |
| `/XR` | edit the room's preferences | the controller edits the room's topic and its real-name flag (a one-line prompt for each) |

## Rooms
- Today: one room. New: a per-node room byte `cc_room` (6 bytes in the core, with `cc_len`): 0 = the lobby (as in C-Net: "Room 0 Lobby"),
  1.. = the numbered rooms (a private pair is one of them, see below). Lines, `/W`, joins and leaves go to the nodes with the same `cc_room` (and the same board: `cc_same`, unchanged).
- The room list is the sysop's: `LOCAL/CONF.TXT` (else `SYSTEM/CONF.TXT`), one room a line: `number  flags  topic`. Flags: `R` real-name room. Room 0 is the lobby and is always there.
  The file is read with the other small lists (the same way `hp_find` reads a help file); the room count is capped (8 rooms, 16 characters of topic).
- `/Room` with no number moves between the lobby and **your own private room**. The private room is created the first time (it is yours: you are its
  controller) and is **invite-only**: only the callers in its invite list (`/Invite`, `/UNinvite`) can enter it with `/Room n`; anyone else is told
  `Not available.` It disappears when the last caller leaves, unless the sysop made it permanent (`/PErma`). The controller can `/PAss` it on; the sysop can
  `/COntrol` any room.
- **The room table** (REU, one page, rooms 1-8): for each room a flags byte (`P` permanent, `R` real-name, `V` private, `D` pair, in use), the controller's port,
  the invite list (accounts, see the `/IN *` section) and the topic (16 characters). Rooms from `CONF.TXT` are filled at boot (permanent, public); the rest are made and
  dropped while the board runs. The overlay fetches the page when it needs it; the core keeps only `cc_room`.
- `/Room n` by number, or by a topic's first letters. `/List` lists the rooms with their topics and the callers in them.
- Joining and leaving a room tells that room (`*** Amy joined.` / `left.` / `moved to room 3.`), as the conference does today.

## Preferences (`/X`)
`/X` is the caller's own: kept per account (the user list v2 record has room in the 256 bytes: to be checked, EP already keeps a preference this way). Proposed:
show or hide the join and leave notices, real-name use in real-name rooms (default on). `/XR` is the room's, the controller's: topic and the real-name flag
(a table entry, not stored for temporary rooms).

## Code and cost
- **Line parser** (the first character of a typed line): `/` commands (names matched by their capital letters: `HI`, `L`, `MU`, `NA`, `OLM`, `Q`, `R`, `WH`, `W`, `X`, `CC`, and the control ones `CO`, `I`, `PA`, `PE`, `UN`, `V`, `XR`; `/?` shows the two pages), and `-`, `+`, `!`, `=`. These are
  short; the room and the lookup of a name (handle, from its start, among callers in the room) are the real work.
- **Pair masks:** `/HI` and `/MU` are per pair of ports: two bytes per node (a bit per port 0-5), 12 core bytes. Delivery (`cc_bcast`) skips a target that muffled
  the sender, a sender who hid from the target, and (for lines) anyone not in the same room.
- **Space:** CC.OVL has room for about 1,300 bytes; this plus the private chat does not fit. Plan: `CCR.OVL` (slot 63, the last free one) holds the room
  table, `/L`, `/R`, `/I`, `/UN`, `/PA`, `/CO`, `/PE`, `/X`, `/XR` and the list file; CC.OVL keeps the parser, the whisper/address/yell/action lines and the delivery. Overlay slots 16-31 (bank 14) are also free if a
  fourth is needed. Core: `cc_room` 6 + masks 12 + `cc_q` 6 + the logon clear about 14 = about 38 bytes (headroom was 446; `cc_to` of the private chat plan is not needed, see below).
- **Texts** in `system/global/MODULE.TXT` sections (the command list of `/?`, the notices), so the sysop edits them; `HELP CC` and `HELP CONF` list the commands.

## Tests (`boardsim.py`, scenario `conf_scenario`)
Four callers: Amy makes her private room and invites Bob; Cy is refused until invited and kicked back to the lobby by `/UN`; `/PA` passes control; `/PE` (sysop) keeps
an empty room. Plus: two in the lobby, one in room 2: lines stay in their room; `/L` lists both; `/R 2` and back; whisper reaches one only; `+` and `!` and `=` show
their forms; `/HI` and `/MU` each stop delivery one way and toggle back; a real-name room shows the username and `/NA` switches it; a caller of another board
is never reached.

## Reconciling with the private chat
Both plans change the same three places, so they are built as one change in this order:
1. **The pair is a room.** With private rooms in the plan, the private chat needs no partner byte: `CC name` makes a **private room of two** (flag `D`: a pair,
   no `/Invite`, not permanent), invites the other caller (the page), and both are in it when the other accepts; `/Q` or either leaving drops it. So `cc_to` (6
   bytes) goes away, and `cc_room` (0 = the lobby, 1..8 = rooms: C-Net numbers the lobby room 0; membership is `B_CC`) is the only per-node byte. `cc_bcast` and `cc_who` have **one** rule: same board, same
   room. The private chat plan's partner byte and its "skip callers with `cc_to`" are replaced by this; the plan keeps its behaviour for the caller.
2. **One entry point for the page.** `/CC name [reason]` inside the room and `CC name [reason]` at a prompt are the same op (CC.OVL op 4). At a prompt `CC` takes the
   caller into the new pair room; in a room the caller leaves that room for the pair and goes back to the room they were in when the pair ends (the room table
   entry of the pair keeps the controller's and the guest's earlier rooms: 2 nibbles in one byte).
3. **One set of muffle and hide rules.** `/MU` and `/HI` per pair also guard the page and the pair's lines (a muffled caller cannot page you); the board-wide
   `MUF` and `HI` (`n_muf`, `n_hide`) still win over them and are checked first.
4. **Space.** The private chat is part of CC.OVL (op 4/5, small); the rooms and lists go to `CCR.OVL`. Shared helpers (`cc_same`, the name lookup, `cc_name`) stay
   in CC.OVL and CCR.OVL calls them through the overlay chain, or the lookup is duplicated if it is under 60 bytes.
5. **Build order.** (a) the room byte and the room table, the filter, the lobby and `/R`, `/L`; (b) the one-line commands `- + ! =` and `/W` `/WH` `/OLM`; (c) `/HI` `/MU` masks; (d) the
   private pair on the room byte, with `/CC`; (e) private rooms: `/R`, `/I`, `/UN`, `/PA`, `/CO`, `/PE`, `/XR`; real-name rooms and `/NA`; (f) `/X`. Each step builds and tests on its own;
   (a) first because (d) stands on it.
6. **Names.** `CC` at a prompt = the private chat (no new alias); `J` and `CONF` = the conference, unchanged for a caller who ignores the new commands: with
   one room in the file, the lobby is the old conference.

## Open (owner)
- `/Verify`: answers `Not available.` until JoinLink (last, see below).
- Room limits: 8 rooms, at most one private room per caller at a time (owner, 2026-12-15: 8 is enough).
- Whether room lines should be logged (the plan: no, as for the pair).

## What the real thing looks like (third screenshot, 2026-12-15)
- A line you type is echoed in the room as `2.Enlightener: text`: **port.handle**, the name in a highlighted colour, then the text. Ours is `Name: text` today; the room version
  adds the port (the same `n.Name` form is used by `-`, `+`, `!` and for `/CC port`), so a name can be given as a port number as well.
- Lines are typed after a `:` prompt; `/l` prints the list above. Rooms are numbered from 0 (Lobby); `JoinLink` is a linked-system room (not applicable here).
- `/L` therefore needs the port next to the handle, the control mark and the empty-room line; all three are texts (sections of `system/global/MODULE.TXT`).

## JoinLink (last, not understood yet)
C-Net's JoinLink links the conferences of different BBSes (the `JoinLink` room in the `/L` screenshot, and `/Verify`, which checks the roster on all linked systems). The owner does not know how it works
yet and wants it **last**, after everything above. Until then: nothing is built for it, `/Verify` says `Not available.`, and the room table keeps a spare flag bit so a linked room can be added.
Two things to settle then: how a link works (the protocol, over what: telnet, FTN or the C-Net way), and the board-isolation rule (`docs/decisions.md`: callers of one board never reach another's; a link
between BBSes would be an explicit, opt-in exception per room, like the cross-board link already listed there as a "maybe some day").

## Creating a room (fourth screenshot, 2026-12-15: confirmed by the owner)
There is no create command: **`/Room` with no number creates your private room the first time** and moves you into it. C-Net's screen, which our texts copy:
```
/room
You are now leaving the lobby.

You're in your private room (#2).  The topic here is <none>.
You're here alone.
Use the /XR command to configure your room, then /IN to invite users in.
Use /? if you require assistance.

---- Enlightener has entered (15-Dec-2026  2:04p).
```
- **The room number is the owner's port** in C-Net (port 2 gives room #2). Ours: the table has 8 slots: slots 1-3 are the sysop's rooms (`CONF.TXT`, at most 3) and slots 4-8
  are the private rooms of ports 1-5 (slot = 3 + port; that number is what `/R n`, `/L` and the invite line show). This keeps one private room per caller by construction.
- A new private room has the topic `<none>`, no invited callers, and is private (`V`); `/XR` sets the topic and the real-name flag, `/IN name` invites. `/R` again goes back to
  the lobby (no line about leaving it, see below); `/R` once more returns to your room, which stays while it is not empty or permanent (`/PE`).
- Every move prints `---- Name has entered (date time).` to the room entered (the date and time from the board clock, `clk_buf`, the format of the log); leaving prints the same
  with `has left`. The lines `You're here alone.` and the topic line are shown to the one who enters. All of these are texts in `system/global/MODULE.TXT`.

### Going back to the lobby (fifth screenshot, 2026-12-15)
A second `/room` goes back, and the lobby entry looks like this (the same pattern as the private room's, with a different welcome):
```
/room
You're in conference room 0, Lobby.
You're here alone.
Welcome to CNet's multi-user conferencing system!
Use /? if you require assistance.

---- Enlightener has entered (15-Dec-2026  2:04p).
```
- So **no "leaving your private room" line**: the first move prints `You are now leaving the lobby.`, the return does not say it leaves the private room (corrects the text above). The
  room line is `You're in conference room <n>, <topic>.` for a public room and `You're in your private room (#<n>).  The topic here is <topic>.` for a private one.
- `You're here alone.` is shown only when nobody else is in the room; otherwise the list of who is there (the `/L` form for this one room).
- The welcome line is the lobby's text, a room's own (sysop's) welcome later if wanted; ours says `Welcome to <board name>'s conference!` (not C-Net's). The board name and every line
  are in `system/global/MODULE.TXT` sections.
- Colours seen: the room line green, `You're here alone.` and the help line grey, the welcome and the XR hint orange, the entered notice grey: they map to the palette roles
  (the conference already uses the mark colours 1-4 of `cc_pc`; the new lines use the palette's own roles, not new ones).

### `/list` with a private room (sixth screenshot, 2026-12-15)
```
/list

Conference participants (#=control):

Room  0  Lobby
         (room is empty)

Room  1  JoinLink
         (room is empty)

Room  2  Enlightener's room  Topic: <none>
       # Enlightener            (port 2)
```
- The long command name works as well as the short one (`/room`, `/list`): a command is matched by its capital letters or by any longer spelling that starts the same way.
- A **private room is named after its owner** (`<Handle>'s room`) and shows `Topic: <topic>` after the name; public rooms show the sysop's topic as their name. The owner's line has the `#` control mark.
- **Every room is listed, an empty one too** (`(room is empty)`). This listing shows the private room to its own owner; whether another caller sees it is not shown by C-Net. The plan said
  private rooms are hidden from callers who are not in them: kept (safer), the sysop sees all.
- The room's number is the owner's port (2) as before; in the table that is slot 3 + port (5) here, shown to the caller as the number in the room line.
  C-Net shows `Room 2` for port 2 and room 1 for JoinLink, so there room numbers 1..n are the sysop's and a private room's number is its owner's port (they can overlap in C-Net's list);
  ours shows the slot number so that every number is unique.

### `/IN` (seventh screenshot, 2026-12-15)
```
/in
Port, handle, or *=ALL: *
Send OLM invitations [Y/n]?
```
- `/IN` **with no name asks** `Port, handle, or *=ALL: ` (a one-line prompt, a port number, a handle, or `*` for everyone on the board); the answer is looked up like a `/CC` name
  (`n.Name`, port or handle). `/IN name` skips the first question.
- Then `Send OLM invitations [Y/n]?` (default yes): yes writes an online message to each invited caller (the OLM path), no invites silently (they can still `/R n`).
- `*` sets the room's ALL flag (see the next section: invitations are per account; the callers of other boards are still never in the room: `cc_same`). It does not message callers who are hidden or muffled (OLM rules).
- So these prompts need a small **question state** in the conference: a typed line is the answer (`B_CC` with a pending-question byte per node, or the existing `B_AEI`-style answer line):
  `cc_q` (6 bytes in the core: 0 none, 1 the `/IN` name, 2 the OLM question, ...), also used by `/UN`, `/PA` and `/XR`, which ask the same way. One more core cost: 6 bytes.
- The wording `Port, handle, or *=ALL:` is C-Net's; it is a text of ours in `system/global/MODULE.TXT` (one section per prompt), the same for every prompt below.

### `/IN *` answered (eighth screenshot, 2026-12-15)
```
Port, handle, or *=ALL: *
Send OLM invitations [Y/n]? Yes
---- ALL accounts have been INVITED.
---- 0 OLM invitation(s) were sent.
```
- **An invitation is per account, not per port.** `*` invites ALL *accounts* (the message says so), and the count of OLMs sent is separate (0 here: nobody else was online). So the invite mask of
  6 port bits in the plan is **wrong**: a caller who is not online can be invited and can enter later. Corrected design: each private room has an **invite list of accounts** (the user list numbers,
  2 bytes each, 16 at most, kept in the room's REU entry) and an **ALL flag** (`*` sets it; the list is then not needed). `/UN name` removes one (or `*` clears the list and the flag).
  `/R n` into a private room checks: the controller, the ALL flag, or the caller's account in the list; the sysop always passes.
- When an invited caller is online and OLM is Y, an OLM goes to them (the path of the page) and the count is the number of those. Hidden or muffled callers are skipped and not counted.
- The two closing lines are our texts too: `---- ALL accounts have been INVITED.` (or `---- <Handle> has been INVITED.` for one: the single form is not seen yet) and `---- <n> OLM invitation(s) were sent.`
- The room table entry grows: 1 flags + 1 controller + 32 invite list + 16 topic + 2 spare = about 52 bytes, 8 rooms = about 416 bytes in one REU page (the 256 byte page of the plan is now two pages).
  This stays in the REU (bank 12 is used per node up to `$C5FF`; the room table goes to a free page of the same bank, to be chosen when building).

### `/XR`, the room preferences (ninth screenshot, 2026-12-15)
A numbered menu headed `Room preferences:` (labels in the orange role with dot leaders, values in green), a `:` prompt below it: type a number, the line asks for the new value.
```
 1. Topic............. <none>          10. SIG/Public Room... No
 2. User names........ Handles         11. Chaos (no names).. No
 3. Gender............ Either          12. Max room capacity. 0
 4. Youngest age...... 0               13. Lurk timeout (min) 0
 5. Oldest age........ 99              14. Noise set #....... 0
 6. Access............ 0-31            15. JoinLink Channel.. 0
 7. Doors............. Open            16. Change the room's entry message
 8. Capture file...... Closed          17. Change the room's exit message
 9. Show on /List..... Yes
```
What each is, and what we do (the C-Net meaning of 3-8 and 10-14 is the plan's reading; the owner has seen the real screen and can correct it):
| # | Preference | Here |
|---|---|---|
| 1 | Topic | yes: 16 characters, `<none>` when empty |
| 2 | User names | yes: `Handles` or `Real names` (the real name = the username of the user list v2); also what `/NA` toggles for the caller in a real-name room |
| 3 | Gender | **not built**: our accounts have no gender; the line is not shown until the profile has one |
| 4, 5 | Youngest / oldest age | **not built**: no age in the profile either |
| 6 | Access | yes: lowest-highest user level that may enter (ours are 0-3, the menu shows `0-3`; C-Net's go to 31) |
| 7 | Doors | yes, read as `Open` / `Closed`: a closed room takes nobody new (the invited too); the people inside stay |
| 8 | Capture file | **not now**: the owner decided no chat text is logged; it could be added later as a sysop option |
| 9 | Show on /List | yes: `No` hides the room from `/L` for callers who are not in it |
| 10 | SIG/Public Room | yes: `No` is a private room (the invite list), `Yes` a public one (anyone within the access range may enter) |
| 11 | Chaos (no names) | yes: lines are shown without the name (anonymous) |
| 12 | Max room capacity | yes: 0 = no limit; a full room says `Not available.` |
| 13 | Lurk timeout (min) | yes: 0 = never; a caller who types nothing for that long is moved to the lobby (the board's own idle log off stays off; this is the room's) |
| 14 | Noise set # | **not now**: `=` is the free text action; the sets (canned noises) can come later |
| 15 | JoinLink Channel | JoinLink is last (see below): shown as `0`, not editable |
| 16, 17 | The room's entry / exit message | yes: one line each (60 characters), shown when someone enters / leaves the room; the lobby's entry message is the one seen as `Welcome to CNet's multi-user conferencing system!` |
- The menu is shown by `/XR` (the controller, or the sysop); a caller who is not the controller is told `Not available.` After the number the prompt is `: ` and a value; an empty line leaves the value as it was; `Q` or a blank line at the menu leaves.
- **Room entry grows**: topic 16, names, doors, show, public, chaos (one flags byte each pair), access low/high, capacity, lurk minutes, the entry and exit messages (60 each), the invite list (32) and the
  ALL flag: about 190 bytes a room, about 1.5 KB for 8 rooms (two REU pages). The sysop's rooms (`CONF.TXT`) can set any of these per room (`key=value` words in the line), so a permanent room is configured without `/XR`.
- It needs the question steps of the `/IN` section (`cc_q`); the menu is a text of ours (`system/global/MODULE.TXT` sections, one for the screen and one per prompt).

## Step (a) built (2026-12-15): the room byte, the lobby, `/R`, `/L`
What is in the code now (CC.OVL 3,164 bytes; core `cc_room`, 6 bytes, headroom 440):
- `cc_room` (core, per node): 0 the lobby, 1-3 the sysop's rooms. Set to 0 when a caller joins. `cc_bcast`, `cc_who` and the new `cc_cnt` take only callers of the same board **and** the same room.
- The sysop's rooms are the section `[CCROOMS]` of MAIN's `MODULE.TXT` (**not** a `CONF.TXT` file as planned): one topic a line, line n is room n, at most three, a missing line is no room. The shipped file has `General chat` and
  `Off topic`; a board's own `MAIN/MODULE.TXT` overrides the section like any other. The lobby is room 0 with the topic `Lobby` (in the overlay).
- Commands (a line starting with `/`; a word is matched by its first letters, `/list` as well as `/l`): `/L`, `/R [n]` (no number: the lobby), `/W` (who is in this room, as before), `/Q`, `/?`. An unknown one says so; `/CC`, `/WH` and the rest come in later steps.
- Texts are sections of MAIN's `MODULE.TXT` said with `msg_say` (colours are the palette roles; the variables v100-v104: a handle, a room number, a topic, a port, the time; **a variable in a text is `^Q` + `v101}`, not `^Y`**):
  `CCINTRO CCLEAVE CCROOM CCALONE CCWELC CCHINT CCENTER CCNOROOM CCSAME CCUNK CCHELP CCLHEAD CCLROOM CCLWHO CCLNONE CCROOMS`.
- The room table in the REU is **not built yet**: nothing needs it until the private rooms (step e) have state of their own (controller, invite list, preferences). Public rooms need only their topic.
- What the others see is still the old notice text in the code: `*** Name joined.` / `*** Name left.` (a notice made for the others goes into their REU inbox as bytes, so it cannot be a section yet). The mover sees C-Net's `---- Name has entered (2026/12/15 14:04).`;
  the time is the board's clock format, not C-Net's `15-Dec-2026  2:04p` (polish later).
- Test: `boardsim.py`, scenario `CONF` (two callers: the room line and welcome, `/L`, `/R 1`, the old room told, a line that stays in its room, `/R 1` again, `/R 9`, `/zap`, `/R`, lines flow again).

## Step (b) built (2026-12-15): the one-line forms, `/WH`, `/OLM`
CC.OVL now includes `edmin.asm` instead of `edlib.asm` (it only needs the output part): 2,433 bytes before step (b), 3,239 after, so no second overlay yet.
- `-name text` a whisper (only that caller of the room hears it: `Bob whispers: text`), `+name text` said to the room to a caller (`Bob (to Amy): text`), `!text` a yell (`Bob yells: text`, notice colour),
  `=text` an action (`*** Bob text`). The sender sees what they typed (as for any line). A name is a port digit or the start of a handle (case ignored), of a caller in the room; a missing one says
  `No caller of that name or port is available.`, no text `There is nothing to send.` (sections `CCNOBODY`, `CCNOTEXT`). A line to everyone goes to the nodes of the room; `cc_only` narrows it to one for a whisper.
- `/WH` shows the board's WHO screen from the conference (`start_screen` SCR_WHO with the conference as the state to return to, then `run_sync`); `/W` is still who is in the room.
- `/OLM name text` sends an online message the way the OLM command does (the same checks: a caller at a prompt, not muffled or hidden, no message waiting, same board). **Only to callers who are not in the
  conference**: the OLM is shown when a caller is idle at the prompt (`line_key`, state B_KEY), which a caller in the conference never is; use `-` for those. The sender is told `Message sent to Amy.` (`CCOLMOK`).
- Not done from the plan's list for this step: none. Next is step (c): `/HI` and `/MU` per pair.
- Test: `boardsim.py` scenario `CONF2`.

## Step (c) built (2026-12-15): `/MU` and `/HI`
- `/MU name` toggles muffling a caller of the room (`Muffled Amy. You no longer hear them.` / `Unmuffled Amy.`), `/HI name` toggles hiding from one (`Hidden from Amy. They no longer hear you.` / `No longer hidden from Amy.`). Sections `CCMUON CCMUOFF CCHION CCHIOFF`; the name is found as for `-`.
- Core: `cc_mask` (12 bytes in `board.asm`): bytes 0-5 the ports each node muffled, 6-11 the ports each node hides from, a bit per port. `cc_bcast` skips a target that muffled the sender and a target the sender hides from (whispers and notices too).
- Joining clears the caller's own masks and the caller's bit in everybody's, so a new caller on a port starts clean.
- Not yet: the guard on the page and the private pair (step d); the board-wide `MUF`/`HI` are not checked in the conference. CC.OVL is 3,481 of 3,584 bytes: step (d)/(e) will need `CCR.OVL`.
- Test: `boardsim.py` scenario `CONF3`.

## Step (d) built (2026-12-15): the private chat, `CC.OVL` split
- **New overlay `CCR.OVL`** (slot 63, `src/ovl_ccr.asm`): `/MU`, `/HI`, `/OLM` (moved out of CC.OVL) and `/CC` / the entry `CC`. `cccom.asm` is the code and data CC.OVL and CCR.OVL both include (colours, name lookup `cc_nm`, the delivery to the room `cc_bcast`, the masks, `cc_clr`). CC.OVL passes a `/` line it does not know to CCR.OVL (`ov_chain`, llen still set); CC.OVL 3,304 bytes, CCR.OVL 2,738.
- **The pair is a room of two.** `CC name [reason]` (at a prompt) or `/CC name [reason]` (in a room) puts the pager in the room 3 + his port (4-8; `/L` shows only 0-3 and `/R n` refuses above 3, so nobody can walk in), sets `cc_inv` (core, 6 bytes: the port + 1 of the caller paged) and sends the caller an online message `reason - type CC Pager` (the OLM inbox, `olm_from`, `olm_time`; seen at his next idle prompt, with the muffle, hide and one-message-waiting rules). The one who answers types `CC pager` (or `/CC pager`): the name is matched among callers who paged him and wait in their own pair room (`cc_nm` mode 2). Both then see the notices and lines of the room only. Refusals all say `Not available.` (no such caller, muffled the pager, pager hid from him, the console).
- `/Q` cancels a page (clears `cc_inv`) or leaves the pair; the partner is told `*** X left.` and stays in the room alone (it is not closed for him: he leaves with `/Q`). Joining clears `cc_inv` of the node, so a hang-up leaves no stale invitation.
- Not done from the plan for this step: the log lines (`CHAT ...`), going back to the earlier room at the end (a pair that began in a room ends at the prompt), a help topic of its own (the CONF help has a paragraph).
- Core: `cc_inv` 6 bytes (headroom 421). Texts `CCCUSE CCPAGE CCPAIR CCNOAV` in MAIN's `MODULE.TXT`, the `CC` line in GLOBAL.MEN and `ZCCC` in GLOBAL's `MODULE.TXT`.
- Test: `boardsim.py` scenario `CONF4`.

## Step (e), first part built (2026-12-15): private rooms and the control commands
- **Rooms.** `/R` alone moves between the lobby (or a sysop's room) and the caller's own private room, which is made the first time (room number 3 + the port, 4-8; the console cannot have one). In a private room `/R` alone goes back to the lobby. `/R n` into a private room needs: the controller, the sysop (level 3), a room with everybody invited, or an invited account; else `Not available.` A room exists while it is in use and somebody is in it, or `/PE` made it permanent: an empty one is made again from nothing (topic and invited list gone). `/L` lists the private rooms the caller is in (the sysop sees all) after the sysop's rooms: `Room 5  Private room  Topic: x`, the controller marked `#`.
- **State.** Core: `cc_rf` (per port: $80 in use, $40 everybody invited, $20 permanent, $10 real names), `cc_rc` (controller, node + 1), `cc_nr` (per node: `/NA` chose the handle) = 18 bytes. REU bank 12, `$C600 + port * 32`: the topic (16) and the invited accounts (16, the account byte of `n_uidx`). The entry is made when the room is made, so nothing depends on the REU's earlier content. Joining the conference clears `cc_nr` and releases a controller's rooms (`cc_clr`).
- **Commands.** `/IN name` (a logged-on caller of the board; `/IN *` everybody) invites, and sends an online message `Invite to room 5: type J, /R 5` to those who can get one (the count is told: `---- n OLM invitation(s) were sent.`); `/UN name` (or `*`) uninvites and moves that caller to the lobby with a notice; `/PA name` passes control; `/CO` and `/PE` are the sysop's; `/XR` shows `1. Topic` and `2. User names`, `/XR 1 text` sets the topic (15 characters), `/XR 2` toggles handles and real names; `/NA` toggles the caller's own use of the real name (the username of the user list v2) in a real-name room; `/V` says `Not available.`.
- **Deviations from the plan.** No question state (`cc_q`): the commands take their words on the line (`/IN bob`, `/XR 1 Chess`), no `Send OLM invitations [Y/n]?` question. Invitations name callers who are logged on, not any account (an offline account cannot be invited yet). The `/XR` menu has two of the seventeen preferences; access, doors, show on /L, capacity, chaos, lurk timeout and the entry and exit messages come with the next part. A pair is still a room of two (step d).
- **Overlays.** Three new ones: `CCP.OVL` (slot 16: `/R`, entering, the list), `CCQ.OVL` (slot 17: `/IN /UN /PA /CO /PE`) and `CCP` op 4 (`/XR /NA /V`); CC.OVL passes `/R` and the end of `/L` on to CCP, CCR.OVL passes unknown `/` commands to CCQ, CCQ to CCP op 4. `ovl_bk` for the slots 16-31 is now bank 66 (`PF_BANK`): bank 14 moves with the board (`reu_do`), an overlay stashed there would be lost for the second board. Sizes: CC 3,546, CCR 2,895, CCP 3,490, CCQ 3,533 of 3,584.
- Test: `boardsim.py` scenario `CONF5` (passes with `conf_run.py`; the full run is not made yet).

## Step (f), built (2026-12-15)
`/X` (CCR.OVL): the caller's own settings in byte 63 of his user record (`cc_ldp` reads it at the join into `cc_pf` and `cc_nr`; 6 core bytes). `/X` shows them, `/X J` toggles the join/leave/room notices (bit 0: `cc_bcast` skips a `***` notice to everybody for a caller who hides them), `/X N` toggles real names in private rooms of real names (bit 1, the same as `/NA` for good). Texts: `CCXJ1 CCXJ0 CCXN1 CCXN0 CCXUSE`. `CC_LEAN = 1` in CC.OVL leaves `cc_osend` out of cccom.asm (CC.OVL needed the room). Test `CONF6`. Sizes: CC 3,496, CCP 3,541, CCQ 3,584 (at the limit), CCR 3,103.

## Step (g), built (2026-12-15): the /XR menu, core settings
CCX.OVL (slot 18): `/XR` alone shows `Room preferences:` (topic, names, access, doors, show on /L, public, capacity); `/XR n value` changes one (no question prompts: `/XR 1 text`, `/XR 6 lo-hi`, `/XR 12 n`, and `/XR 2`, `7`, `9`, `10` switch). The controller or the sysop only. State in core: `cc_rf` bits `$08` public (no invitation), `$04` shown in `/L` to everybody, `$02` doors closed; `cc_ra` per port (bits 0-1 lowest level, 2-3 highest xor 3, 4-6 capacity; 6 core bytes). `cp_enter` (CCP.OVL) enforces doors, level range, capacity and public; `cp_list` shows a room with the flag. `cp_xr` moved out of CCP into CCX. Not built: chaos, lurk timeout, entry/exit messages, gender/age, capture, noise sets, JoinLink channel (the C-Net list items 3-5, 8, 11, 13-17). Test `CONF7`. Sizes: CCP 3,563, CCX 3,155. Fixed in passing: the `/X` texts of step (f) had a literal `^Y` instead of the control character.

## Step (h), built (2026-12-15): /IN and /UN of an account that is not logged on
CCQ.OVL finds nobody on the board for the name and chains to CCX.OVL op 2 (`/IN`) or op 3 (`/UN`) (`cq_ch`: the line goes on, llen restored). CCX looks the name up in the user list (`ur_find`: a handle or a username, deleted accounts skipped), and puts the account number in (or takes it out of) the room's invited list; the reply is the usual `---- Name has been INVITED.` / `is no longer invited.` (no OLM: he is not on the board). A full list says `Not available.`. `ccpcom.asm` strings only CCP and CCX use are left out of CCQ (`CPQ = 1`), which freed 100 bytes. Test `CONF8`. Sizes: CCQ 3,470, CCX 3,345, CCP 3,563. Still open: chaos, lurk timeout, the entry and exit messages, `/IN *` for accounts that are not logged on (the flag already covers them).

## Step (i), built (2026-12-15): chaos and the room's entry message
`/XR 11` switches chaos (`cc_rf` bit `$01`: `cc_name` writes `?` for every name in that room); `/XR 16 text` sets the entry message (30 characters, `cp_ent+32`), which CCP.OVL `cp_go` hands to CCX.OVL op 5 to show to a caller who moves in (section `CCRMSG`, v109). The room entry in the REU is 64 bytes now (`$C600 + port * 64`). `cp_list` (the private rooms of `/L`) moved from CCP to CCX op 4; CCX leaves out `cc_nm`/`cc_hm` (`CC_LEAN = 2`). Not built: the exit message (needs a hook in every way out of a room), the lurk timeout (a per-node idle count in the core), gender/age, capture, noise sets. Test `CONF9`. Sizes: CC 3,528, CCP 3,500, CCQ 3,549, CCR 3,135, CCX 3,404.

## Step (j), built (2026-12-16): the lurk timeout
`/XR 13 n` (0-99 minutes, 0 = none; `cc_lk` per port, 6 core bytes). `lk_check` (core, board.asm; called by `idle_check` once a second for each node) finds a caller in a private room (`B_CC`, room 4-8) whose room has a timeout and who has sent nothing for that long (`ic`, the seconds since his last byte), puts the line `/R 0` in his line buffer and runs CC.OVL op 2 (as `cp_bounce` does): he goes to the lobby and the room is told. Core cost 127 bytes (headroom 192). Not built: the exit message (`/XR 17`): CC.OVL and CCP.OVL have no room for the fetch routine (CC would be 3,632 bytes; the idea is in the history of this file's session only). Test `CONF10` (a minute of simulated time).

## Step (k), built (2026-12-16): the exit message, and `/?`
`/XR 17 text` sets the room's exit message (30 characters): the second half of the room's 128 byte REU entry (`$C600 + port * 128`; `cp_ro` 64 selects it, CCP and CCQ still use the first 64 bytes), bit 7 of `cc_ra` says whether there is one. `cc_xm` (cccom.asm, only where `CC_XM = 1`: CC.OVL) fetches it into v110 and shows it (section `CCXMSG`) when a caller leaves a private room by `/R n` to the lobby or a sysop's room, `/R` alone, or `/Q`. **Not shown** when he moves from one private room straight into another (CCP.OVL has no room for `cc_xm`) or when his line drops. To make room in CC.OVL, `/WH` moved to CCR.OVL and `/?` too. **Bug fixed:** `/?` printed nothing since step (d): `cc_hlp` had fallen through into `cc_topic` when `cc_say` moved to cccom. Test `CONF11`. Sizes: CC 3,579, CCP 3,513, CCQ 3,559, CCR 3,174, CCX 3,583 (the lurk timeout shows two digits).
