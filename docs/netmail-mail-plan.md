# Netmail through MS and MR (plan of 2026-12-13; steps 1-4 built the same day, see decisions.md; the Names switch use, replies and the transport are not)

> **Status (2026-12-16, audit):** built 2026-12-13 (netmail through `MS` and `MR`, NMAIL.OVL). The test is `boardsim.py` `ftnin_scenario`, not `tests/ftnsim.py`.


Owner's decisions (2026-12-13): **any caller may send netmail, no cap per caller**; **a netmail for a name the board does not know goes to the sysop**.
Plan first, build after the owner agrees (CLAUDE.md: big features are planned with the owner).

## What the caller sees

- **Send.** `MS` asks "To:". A name or an account number is local mail, as today. An **address** is netmail:
  `Gary @ 64:500/1`, `Gary@64:500/1`, or just `64:500/1` (name then defaults to "Sysop", as `NM` does). The line editor and the subject
  prompt are the same ones; the text becomes the packet `<board>/FTN/OUT/DDHHMMSS.PKT` that `NM` writes now. The network is chosen by the
  zone of the address (`find_org`, FTN1..8.CFG). A copy of what was sent goes into the sender's own mail (`MR` shows it as `To: Gary @ 64:500/1`).
- **Receive.** The importer reads the `To:` name of an incoming netmail. A user whose handle matches gets it in `MR`
  (`From: Gary McCulloch @ 64:500/1`, the subject, the text). **No such user: the message goes to account 1 (the sysop)** with a first line
  `To: <name> (netmail)` so the sysop sees whom it was for. The new-mail notice works as for any mail.
- **No NETMAIL bases.** Nobody needs a base tagged `NETMAIL` per network any more. `NM` stays (the sysop's own command, any base) and the
  importer's old route to a `NETMAIL` base is removed (a message with an `AREA:` line is echomail and still goes to its base).

## Design

**Sending (NMAIL.OVL does the packet; MAIL.OVL only hands over).**
1. `ml_to` (MAIL.OVL op 2) already copies the typed line to `ur_name` and decides number / name. New first test: the line has a `/` after a `:`
   (an address; a handle may not contain either: check `ur_ok_name`). Then chain to NMAIL with its own op (new op 5 "address typed from MS": the
   address is in the editor state `e_line`, the name part before `@`). NMAIL then runs its existing steps 3 and 4 (name, subject) and the
   editor; the editor's save (`e_ovl`) already returns to NMAIL (op 9). Whoever clears `e_ovl` (the `.A` question, help pages) falls back to
   MAIL.OVL's deliver, which today forwards to MSGS2 (`e_pur = 2`): a netmail needs `e_pur = 3` forwarded to NMAIL the same way (lesson in
   decisions.md, 2026-12-10).
2. NMAIL op 9 writes the packet as now and, instead of posting a copy in the base the sysop is in, writes the copy into the sender's mail
   (`M<hex>.TXT`: From, Date, Subj, blank, text) using the same NEXT/PTR files. That copy writer is shared with the receiving side: it
   belongs in one small routine (`mail_put`: account, from line, subject, text) kept in **FTNW.OVL** (see below) and called by NMAIL through
   a chain, or duplicated if the sizes allow.
3. **Who may send:** everybody, no cap (owner, 2026-12-13). The sender's account number is not exposed. **The From name** is per network: the F3
   network page has a **Names** switch (`RN=Y` in `FTNn.CFG`, built 2026-12-13): real name (from the caller's profile, `v2`) or handle. The
   packet writer reads `RN=` of the network it chose; no real name in the profile means the handle.

**Receiving (FTNIN.OVL finds the message, FTNW.OVL writes it).**
1. FTNIN today: a message without `AREA:` is netmail and goes to `find_base` with the tag `NETMAIL` (`_net`, ovl_ftnin.asm). New: it asks
   for the account by the `To:` name (`F_TO`) with `ur_find` (core, case-insensitive handle; `UF_DELETED` users do not count), with account 1 as the
   answer when there is none or when the name is empty or `Sysop`. It sets `wr_on = 2` (to mail) and the account number in a PF_SCRATCH byte.
2. FTNW (wr_on = 2) writes `<board>/USERS/NNN/MAIL/M<hex>.TXT`: NEXT is read and bumped, the file has `From: <name> @ <address>`, `Date:`,
   `Subj:`, a blank line and the text (CR after every line, as MAIL.OVL writes it). For a stand-in delivery to the sysop it adds
   `To: <name> (netmail)` as the first text line.
3. The new-mail flag: MAIL.OVL's `m_flag` (op 12 notice) sets `n_newm` for a caller who is online; the importer runs from the nightly
   maintenance or the sysop's `FTNIN`, so a caller finds the mail at the next logon (op 13 counts unread files) and the idle notice is not needed.
4. Counting and the log are as now ("Imported n, skipped m.").

**Replying.** `MR` shows `From: Gary McCulloch @ 64:500/1`; `R` (reply) in MAIL.OVL takes the name from the From line today. If the From
line carries an `@ address`, the reply goes to `ml_to` with that text, so it becomes a netmail by the same test (nothing new in MAIL.OVL except
that the From line is passed whole). Not in the first version if the bytes are not there.

## Sizes and places (the hard part)

| file | now (2026-12-13) | needs |
|---|---|---|
| MAIL.OVL | **3,578 of 3,584** | the address test and the hand-over: about 30-40 bytes; **make room first** (move texts to MAIL's module sections, or shorten code) |
| NMAIL.OVL | 2,348 | op 5, the copy into mail instead of the base (+150) |
| FTNIN.OVL | 2,538 | the account lookup (+60), the old NETMAIL route removed (-40) |
| FTNW.OVL | 2,586 | `mail_put` (+300) |
| core | headroom 85 bytes | nothing (a new `ovl_op` needs no core change; `ur_find` exists) |

If MAIL.OVL cannot be freed enough, the test moves to the core's `MS` command entry (`_ms`) or to the `B_...` state of the "To" prompt: check
`python3 scripts/memmap.py` first, do not add a hook without it.

## Steps (each leaves the board working)

1. Free about 50 bytes in MAIL.OVL (texts to sections, `scripts/chkmsg.py` stays green).
2. Receiving: FTNIN lookup + FTNW `mail_put`; sim test (a packet in `FTN/IN`: to a known handle, to an unknown name, to `Sysop`, with `AREA:`).
   **There is no simulator for FTNIN/FTNW today**: write `tests/ftnsim.py` first (boardsim harness; a hand-made type 2+ packet) so this
   and the eight-network change are covered. CI gets it.
3. Sending: MAIL.OVL hand-over, NMAIL op 5 and the copy into mail; sim test (`MS` to `64:500/1`: the packet is in `FTN/OUT`, the copy is in MR).
4. Remove the `NETMAIL` base route, update `docs/message-ranges.md`, the manual (06-operation, the MS/MR pages), `CLAUDE.md`, decisions.md.
5. Deploy and test with a real packet to a ROF node; the transport (below) must exist for that.

## Not part of this plan (but needed to use it)

- **Transport between the C64U and binkd on Tardis: `scripts/ftn-sync.ps1` (in the GoldenTempleBBS repo since 2026-12-14, with `binkd-poll.ps1` and `ftn-loop.ps1`; older script, extended 2026-12-13 to several networks, see decisions.md).** Original text of this item: The board writes and reads packets on its SD card; binkd works in `D:\binkd`. A
  small script (on Tardis, over FTP) must move `FTN/OUT/*.PKT` to binkd's outbound (`outbound/<domain>/<net><node>.out`, zone folder rules)
  and binkd's inbound packets to `FTN/IN`, unpacking bundles (`.mo1`..`.su7` are ZIP) first. Own plan, own commit.
- Echomail export, MSGID/REPLY threading, duplicate detection: still not built (CLAUDE.md).

## Risks and open questions

- A caller can send mail out under the board's node address and password: abuse and cost. The owner chose no cap; a cap stays possible later (a counter per user).
- Handles with spaces or characters that FTN names handle badly (names are plain text in the packet header, 35 bytes).
- Netmail whose `To:` matches a handle by chance is delivered to that user (a name is not an address: acceptable, the owner decided
  "unknown goes to the sysop", not "unknown is dropped").
- Several boards: `ur_find` and the mail folders are per board already (`ctx_go`); the importer runs per board: no change expected.
