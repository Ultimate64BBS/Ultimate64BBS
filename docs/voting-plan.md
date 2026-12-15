# Voting booth (built 2026-12-15: a message base)

A voting topic is a message in one message base, `VOTING`, which is the only entry of the area `VOTING` (no folders). The booth has no list of its
own: the base's own `S`/`L` scan, `R n`, `N`, `K n`, ranges and the "new since last read" pointer do that. Owner's decisions, 2026-12-15: the old
topics are dropped, a vote can be changed, replies are allowed (`RES`).

## What a caller sees
- `VOTE` (main menu `V`, everywhere `VOTE`) goes into the area VOTING and its base as if the caller had typed `1` there (VOTE.OVL op 8 sets `cmd_arg` and
  jumps to the core's `area_select`). `VOTING` at the main menu is the area, whose list has the one base.
- `P` (level 1 and up: the base is `ITEM 0/1`) asks **Voting Topic:** instead of Subject:, then the line editor takes the text that frames the topic. After `.S`
  the message is posted as usual and the booth asks for the choices (`Choice 1 (Enter when done)`, 2 to 8, an empty line ends them, at least 2), shows
  them with `Are you sure? (y/N/Q)`. Q (or less than 2 choices) leaves a message with no vote: it is an ordinary post that `V` calls "not a vote".
- `R n` reads the topic like any message. At the key prompt (`Respond, Pass, or ENTER`) the key **V** shows the choices and `Your choice (1-n)`; the command `V`
  at the base prompt does the same for the message read last. A caller who has voted sees the results: each choice with its count, percent and a bar, and
  his own choice marked with a green `*`. Choosing again **changes the vote** (the old choice loses one). A caller with no account, and every caller once the
  vote is closed, sees the results only.
- The one who posted the topic, and the sysop, also get `Edit` (the choices again, the votes start from nothing), `Delete` (the message stays, it is no vote any more)
  and `Close` (stop the voting, the results stay; the same key opens it again). `K n` (sysop) kills the message.
- `RES` answers a topic like any message.
- After the logon (VOTE.OVL op 11): when the newest topic of the base is open and this caller has not voted on it: `There is a new topic to vote on: ...
  Go and vote? (y/N)`; `y` goes into the base (the list). Only the newest topic is looked at (BASE.INF's newest root).

## Storage
The topic is a message (`PROF/VOTING/VOTING/` with `_BBS/BASE.INF`, `ITEMS`, index, `<shard>/M*.TXT`). The vote of message n is the file
`PROF/VOTING/VOTING/_BBS/V<n as 4 hex digits>.VOT`, 512 bytes: page 0 (VS) 0 status (1 open, 2 closed, 0 not a vote), 1 the account that made it, 2 the number
of choices, 4 the question (the subject of the message, 47 + zero), 52 eight choices of 24 (23 + zero), 244 eight counts (one byte each); page 1: byte n = what
account n voted (0 nothing, else the number of the choice). A vote is: read page 0, change the account's byte in page 1, write both. There is no limit on the
number of topics but the 65,535 messages of a base.

## Code
- **MSGS2.OVL** `is_vot`: a post in a base whose area name starts with `VOT` is a voting topic (`e_vt` = `ED_ST+$9C`, kept with the editor's state page); it
  says `[VOTSUBJ]` instead of `[BDSUBJ]` and, after the message is written, makes it the message read last (`cm`) and chains to VOTE.OVL op 15.
- **VOTE.OVL** ops: 8 enter the base, 9 a key (the vote, the results, the keys E D C), 11 and 12 the notice, 13 end (to the prompt), 15 the choices of a new topic
  (BBSM.OVL op 19, which skips the question and takes the subject from `e_sub`), 16 the vote on `cm` (command `entry SHOWVOTEV`, GRID.OVL op 3, and the key V of MSGS5.OVL).
- **BBSM.OVL** ops 19 to 23: the choices, the confirm screen, the file of the vote. Ops 20: edit (VOTE.OVL puts the question in `e_sub` first).
- **MSGS5.OVL** `rd_vote`: the key V chains to VOTE.OVL op 16 (it is silent in the other bases: V says "That message is not a vote").
- Texts: `VOT*` sections of `system/boards/MODULE.TXT`. The area's commands: `system/voting/_BBS/INDEX.MEN`; its one base: `system/voting/_BBS/INDEX.LST`
  (`ITEM 0/1 base VOTING Voting`: read level 0, write level 1).

## Tests
`boardsim.py` `vote_scenario` (post a topic, choices, read, V as a key, vote, results, a changed vote via the command V) and `vote2_scenario` (the notice
after the logon, `y`, vote, no notice on the next call, the file of the vote); `usersim.py` (level 0: `vote` enters the empty base, `?`, Q, Q).

## Not done
Per-topic expiry dates, a "who voted" view for the sysop, a notice for more than the newest topic, a vote on more than 8 choices, a networked (FTN) vote,
the vote screen without the key V in the list (`R n` and then V). `V` in other bases says "not a vote".
