# Voting booth (plan, 2026-12-14)

Status: planned, not built. Decisions by the owner on 2026-12-14: callers at level 1 and up can add topics (as in the BBS list), a caller sees the
results only after voting, one vote per account, the command is VOTE (main menu and global) and a logon prompt offers unanswered topics.

## What a caller sees
- `VOTE` (main menu `V`, everywhere `VOTE`): a list of topics like the user list and the BBS list: `Num Topic  Votes  Voted` and the footer
  `Page 1 of X  <prev >next #topic  Add Quit:`. A topic shows `*` when this caller has not voted yet.
- Opening a topic: the question and up to 8 choices, numbered. A key 1-8 votes (final), then the results are shown: each choice with its count, a
  percent and a bar. A topic the caller has already voted on shows the results at once.
- `A` adds a topic (level 1 and up): question (up to 64 characters), then choices (up to 8, 24 characters each; an empty line ends them), the
  answers are shown with `Are you sure? (y/N/Q)` as in the BBS list.
- The creator, and the sysop, see `Close` (stops the voting, the results stay) and `Delete` on a topic's page. Level 0 callers may vote and read, not add.
- Logon: after the logon screens, if a topic is open and this caller has not voted, `There is a new vote: <question>  Vote now? (y/N)`; `y` goes to
  the topic. Asked once per call, and only for the newest unvoted topic.

## Storage (the board's profile folder, one file)
`PROF/VOTES.BIN`: 20 slots of 512 bytes, slot n at n*512 (dos_seek / dos_read / dos_write, one slot per call).
Slot: 0 status (0 free, 1 open, 2 closed), 1 creator account, 2 choices (1-8), 3 reserved, 4-67 question (zero ended), 68-259 eight choices of 24,
260-275 eight counts of 2 bytes, 276-307 voter bitmap (accounts 1-255: `n_uidx` is one byte), the rest free. A vote is: read the slot, test and set the
caller's bit, add 1 to the count, write the slot back. Accounts above 255 are not possible today (n_uidx is a byte), the bitmap has the same limit.

## Code
- VOTE.OVL (new, bank 65, slot 59). It runs in the editor's state like BBSL.OVL (state page ED_ST, line mode and key mode, `bl_line` style helpers
  from `edmin.asm`). Texts are sections of the BOARDS module (`VOT*`), so a board can change them.
- Command: `VOTE` and `V` are `entry SHOWVOTE`; GRID.OVL op 3 already looks at the 5th letter of the operand (B = SHOWBBS) and can chain on V
  (no core bytes).
- Logon prompt: the LOGON screens are lists of commands: the prompt is an `entry` there that calls VOTE.OVL with a "new vote?" op (no core bytes if
  the logon list accepts `entry`; check `docs/layout.md` and the logon code before building).

## The constraint: core RAM
A new overlay costs 9 core bytes (name table 8 + `pl_tab` 1) and the core has **1 byte of headroom** (2026-12-14, after BBSM.OVL). Two ways:
1. Free at least 8 core bytes first (look for dead code and tail calls in the core; one `jmp`-to-next and one `.align` were found on 2026-12-14).
2. Build the booth as ops of BBSM.OVL (about 1,900 bytes free, it already has the line helpers and the sure-screen): no core bytes, but its size
   may not be enough for the add flow plus the results screen; the result screen could stay in BBSL.OVL (about 390 bytes free).
Recommended: try 1 (needs only 8 bytes), because BBSM.OVL is the BBS list's.

## Tests
`tests/usersim.py` (the sim runs level 0 users: the add flow needs the same level override used for the BBS list test, kept out of the commit):
a caller votes, sees the results, cannot vote twice; the creator closes and deletes; the logon prompt appears once.

## Not in the first version
Editing a topic after votes were cast, per-topic expiry dates, anonymous vs named results (only counts are kept, never who voted for what), a vote
on more than 8 choices, a networked (FTN) vote.
