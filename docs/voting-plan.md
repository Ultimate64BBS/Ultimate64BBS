# Voting booth (rebuilt 2026-12-15: one message base)

> **Status (2026-12-16, audit):** built. The 'core headroom is 0' text is history (192 bytes on 2026-12-16).


A voting topic is a message in one message base, `VOTING`, the only entry of the area `VOTING` (no folders; area and base are one place, so the prompt
is `[Voting Booth]:`). The old topics were dropped. Replies and the `V`, `R`, `RES` commands of the first design are gone (owner, 2026-12-15).

## What a caller sees
- `V` at Main (or `VOTE`, `VOTING`) goes straight into the base. `Q` and `/` go back to Main (not to the area list).
- `L` (also `LIST`, `S`) lists the topics; `# `, `R #` and `V #` all open topic `#` (`2`, `r2`, `v2` do the same); a bad number says **No such topic.** (error palette).
  `N` (also `P`, `A`, `POST`; only `N New` is listed in `?`) makes a topic: **Voting Topic:** instead of Subject, then the line editor (no To: question), then the
  choices (`Choice 1`, 2 to 8, an empty line ends them, at least 2) and `Are you sure? (y/N/Q)`; the key is echoed as Yes, No or Quit.
- `?` lists `L List`, `N New`, `# : View topic.` (`ZV<name>` sections of MAIN's MODULE.TXT; an alias without a section is not listed; `#` cannot be a section name, so the
  row is the hidden alias `VIEW`).
- A topic clears the screen and shows Item / Topic / From / Date (the palette of the message base's Item / From / On / Sub lines), the text, the
  Possible Answers with a green `*` on the caller's vote, `Your Vote:` and `Your choice (1-n)`. A number votes or changes the vote; **Enter shows the results**
  (users voting, each choice with a vote: count and percent) and returns to the prompt with a blank line. No account, or a closed topic (for anyone but the owner and sysop), shows the results.
- The owner and the sysop also get `Edit, Delete, Close`. A closed topic says **This topic is closed.** and the prompt reads `Edit, Delete, Open`.
  - **Edit** (`Topic, Message, Options, Quit`): **T** the name (the old one is shown to change or accept; the question in the vote file, the index title and the `Subj:` line
    of the message file are all rewritten), **M** the text (the line editor, `.S` saves, back to the menu), **O** the options: `A` add (8 at most), `D n` delete (2 stay;
    the votes of the deleted option go, the voters after it move up one), `C n` change the text. All votes are kept except those of a deleted option.
  - **Delete** makes it an ordinary message (no vote). `K n` (sysop) kills the message.
- After the logon: when the newest topic is open and the caller has not voted: `There is a new topic to vote on: ... Go and vote? (y/N)`.

## Storage
The topic is a message (`PROF/VOTING/VOTING/` with `_BBS/BASE.INF`, `ITEMS`, index, `<shard>/M*.TXT`). The vote of message n is `_BBS/V<n as 4 hex>.VOT`, 512 bytes:
page 0 (`VS` = `$9800`) 0 status (1 open, 2 closed, 0 not a vote), 1 the account that made it, 2 the number of choices, 4 the question (47 + zero), 52 eight choices of 24,
244 eight counts; page 1: byte n = what account n voted (0 nothing).

## Code
- **VOTE.OVL** (slot 59) ops: 8 enter the base, 9 a key (`vt_md`: 1 choices, 2 results, 3 Delete?, 4 edit menu, 5 new name), 10/13/14 back to the list, 11/12 the
  logon notice, 15 the choices of a new topic, 16 vote (screen), 17 results, 18 home (to Main), 19 the edit menu again (after options, text or name).
- **VOTEV.OVL** (slot 60): `#` (op 1) reads the message (header lines, body through the MCI interpreter), then chains to VOTE op 16; ops 2 and 3 are the header only (choices, results).
  The `CV` entry in CC.OVL (`cc_join`) sends `#`, `R`, `V` and `VIEW` here; `CQ` goes to VOTE op 18.
- **BBSM.OVL** (slot 58, shared with the BBS list): ops 19-23 the choices of a new topic, the confirm and the file; ops 24-29 the options editor (list, key, new option, delete,
  change, new text); `vt_load` / `vt_ld1` / `vt_save` (X=0 keep votes, 1 clear, 2 write page 1 as it is).
- **MSGS3.OVL**: op 35 edits the message read last (`cm`) with `e_vt` = 2 so the save returns to VOTE op 19; op 36 renames (index record title and the `Subj:` line).
- **MSGS2.OVL** `is_vot`: a post in an area starting `VOT` asks `[VOTSUBJ]`, skips the To: question, and chains to VOTE op 15 after the save.
- Texts: `VOT*` sections of `system/boards/MODULE.TXT` (that module's slot is 8,192 bytes once comments are stripped; text past the cap is silently lost). The empty-base text is `[VNONE]`. The area's commands: `system/voting/_BBS/INDEX.MEN`; its base: `INDEX.LST`.

## Tests
`boardsim.py` `vote_scenario` (`?`, post, choices, vote, bad number, results, the whole edit menu: options added/deleted/changed, message text, name, close and open) and
`vote2_scenario` (the notice, the file of the vote); `usersim.py` (level 0: `vote`, `?`, `q`).

## Not done
Per-topic expiry dates, a "who voted" view, a notice for more than the newest topic, more than 8 choices, a networked vote. Core headroom is about 0 bytes.
