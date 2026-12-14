# Message ranges and the index record (2026-12-12)

C-Net's `help/ranges` lists what a range of items can name. What each keyword needs from the index record (64 bytes, `<base>/_BBS/<shard>/IDX`):

| keyword | needs | in the record |
|---|---|---|
| `#`, `#-#`, `,`, `*`, `first` `last` `this` `next` `previous` | nothing new | `K` takes `1,4,7-9`, `*`, `2-5` already (`D` and `UD` are gone from message bases, 2026-12-13) |
| `new`, `brandnew`, `newresp` | the caller's last visit | bytes 13-15 (last reply) against the mark of the caller (`<NAME>.PTR`, to do) |
| `by {user}`, `byme` | the poster's account | byte 35: account + 1 |
| `to {user}`, `tome` | the account the post names | byte 36: account + 1 (0: no To:) |
| `since`, `until` | a date that compares | bytes 30-34: year - 2000, month, day, hour, minute (binary) |
| `free`, `favorite`, `private`, `unval` | one flag each | bits 3-7 of byte 0 (to do) |
| `'text'` | the subject | bytes 41-62 (21 characters; the file has 47) |

Built 2026-12-12: bytes 30-36 as above (they were the text `MM/DD HH:MM`). The list builds `MM/DD HH:MM` from them. The reader prints From, To, On and Subject from the header lines of the message file (`From:`, `To:` (only when given), `Date:` as `Tue 30-Dec-2025 16:31`, `Subj:`; a response has no subject line). `RB` makes the fields again from the file (names to accounts by `ur_find`; a name longer than 11 characters or one that is gone gives 0).

Posting: MSGS2 asks the subject (roots), MSGS asks `To (optional):` (op 5; a name that is not a user says "No such user." and asks again; Enter: none), the editor runs, and the save comes to MSGS first (op 9: the date line, the binary date, the poster and the To: name go into the editor's state page, `e_dt`, `e_bd`, `e_fa`, `e_tc`, `e_tx` in `edvars.asm`, over the editor's search texts) and then to MSGS2 op 9, which writes the file and the record. `K` kills for good (the file is deleted; the record stays as a deleted link); there is no undelete.

## Reserved in the record (2026-12-12): FidoNet and the range flags

Nothing writes these yet; a new record is zeroed, so they read 0.

| where | what |
|---|---|
| bytes 37-40 | a 32-bit hash of the message's `MsgID:` line (FTN `MSGID`), for finding the parent of a reply (`Reply:`) and for dropping duplicates when echo mail is imported. 0: the message has no MsgID |
| byte 0 bit 3 | FTN: waiting to be exported (a local post to a base that is an echo) |
| byte 0 bit 4 | FTN: exported (sent) |
| byte 0 bits 5, 6, 7 | `favorite`, `private`, `free` (the keywords of the ranges text) |
| byte 63 | a second flags byte: bit 0 `unval` (unvalidated or no description, a file base's), the rest free |
| bytes 9, 12, 15 | spare (the third byte of three pointers) |

A message file may carry more header lines than the reader prints (`MsgID:`, `Reply:`, `Origin:`, `Area:`): the reader and `RB` skip lines they do not know. The names and subject can be longer in the file than in the record (35 and 71 in FTN against 11 and 21 here); the list shows them cut. Imported text must be shown raw (no colour codes). The tosser belongs on the machine that runs binkd (tardis): it unpacks packets into a drop folder of plain files in our header format and collects outbound posts; the board would number the files, link the replies by `MsgID` and index them.

## FidoNet and other networks (plan of 2026-12-12; the importer and netmail out are built, see below)

**Mailer and tosser.** binkd only moves files (packets and bundles) between systems. A separate tosser (HPT, FastEcho, Crashmail) unpacks inbound packets, files each message into its area, and packs new local posts for the uplink. Routing lives in the tosser's config. binkd and the tosser run on tardis, next to the relay; the board never speaks FTN.

**Several boards, several networks.** Each board has one address per network it is in (Red: `1:109/3` on FidoNet, `21:1/100@fsxnet` on an othernet; Yellow: `1:109/4`). binkd takes one `address` per node and one `domain` (outbound folder, zone) per network; the tosser takes one AKA per address. An echo tag belongs to one network: `GENERAL` on FidoNet and on FsxNet are different areas. An echo that two boards subscribe to arrives once for each.

**What the board needs (to build later)**
- (Built differently: the addresses are in `<board>/FTN1.CFG`..`FTN8.CFG`, one file per network, edited in F3; there is no `FTN=` line in `BBS.CFG`.)
- Per base: the network and the area tag, built as `NET.INF` and `TAG.INF` in the base's `_BBS` folder (the `NET` and `TAG` commands). A base with no tag is local only.
- A drop folder pair per board (`<board>/FTN/IN`, `<board>/FTN/OUT`): the tosser unpacks into IN in our header format (`From:`, `To:`, `Date:`, `Subj:`, `MsgID:`, `Reply:`, `Area:`); the board's import step numbers the files, links replies by `MsgID`, fills the record (hash in bytes 37-40) and indexes them. Local posts to an echo base are written to OUT (flag bit 3 to bit 4 as they go); the tosser packs them.
- A local post's `MsgID:` is `<address> <serial>` with the address of the base's network (the serial from a per-network counter), so two boards or two networks never collide. The hash lets a board recognise its own post when it comes back from the uplink and drop it.
- Imported text is shown raw (no colour codes, no ANSI); names up to 35 and subjects up to 71 characters stay in the file, the list shows them cut.
- A keep limit and a real purge per echo base (numbers are 16 bit; `K` leaves a deleted record). Not built.

**Per network, in the tosser and not the board:** tagline and origin line, line length, 8-bit text, `SEEN-BY` and `PATH`. Networks that are not FTN (QWK) would use another tosser that writes the same drop folder.

## F3 board settings: networks (design of 2026-12-12; built as NETS.OVL, see below)

Up to **8 networks per board**, one **origin line per network**. Per network:

| field | example | notes |
|---|---|---|
| network | `FIDONET`, `FSXNET` | up to 12 characters; the name `NET` puts on a base; the tosser's domain |
| address | `1:109/3`, `21:1/100` | zone:net/node[.point] |
| enabled | on / off | a network can be switched off without losing its line |
| origin | `The Golden Temple` | the board's name on exported posts (up to 40 characters), per network |

The uplink address, the session password, tagline and packing rules stay in the tosser's config on tardis (no second copy on the board). A base is an echo when it has a `NET.INF` that names one of the board's enabled networks and a `TAG.INF` (the `NET` and `TAG` commands, built 2026-12-12; a typed line is 16 characters, so both names are up to 12).

Built 2026-12-12 as NETS.OVL (slot 53): the board editor (F3, a board) has a **Networks** row that opens a list of the eight networks (Enter or 1-8 opens one; Back returns). A network's page edits Network (capitals, 12), Address (21), Enabled (Enter turns it on and off) and the Origin line (38 characters: one console row); **D** deletes the network (its file; eight networks and D: 2026-12-13). Every change is written at once to `<board>/FTN1.CFG` .. `FTN8.CFG` (KEY=value lines `NET`, `ADR`, `ON`, `ORG`, `RN` (Y: netmail goes out under the caller's real name, else the handle; set with R on the network's page; the packet writer will use it, not built yet), the same store as `BBS.CFG`: not in the core). BEDIT returns ovl_op 9 and the core's `setup_ui` calls NETS, then the editor again. The row is not offered on a board that is not made yet. The importer and exporter (not built) read these files.

## FidoNet importer (built 2026-12-12: FTNIN.OVL slot 54 and FTNW.OVL slot 55)

`FTNIN` (global command, sysop level 3; `entry GETFTN`) and the nightly maintenance (MAINT leaves ovl_op 12 when the nightly work begins, `mt_run` then runs the importer, quiet) read every `*.PKT` of `<board>/FTN/IN` (the folders `FTN`, `FTN/IN`, `FTN/OUT` are made on a run). Type 2+ packets: the destination zone (offset 48, else 36) picks the network (the zone of an enabled network's address in `FTN1..8.CFG`; with one network on, that one), the first text line `AREA:TAG` and the network find the base (`TAG.INF` and `NET.INF` of a folder of `BOARDS`: one directory block, about 25 entries; the last answer is remembered). A message without an AREA line is netmail: since 2026-12-13 it goes into the mail of the caller named in its To: (`ur_find`; else the sysop's mail, account 1, with a first line `(netmail for NAME)`), written by FTNW.OVL (`wr_on` 2) as `USERS/NNN/MAIL/M<number>.TXT` with From, Date, Subj; the `NETMAIL` base route is gone (the `@INTL ...` kludge lines are kept, with an @, for the reply). A message no base wants is skipped, a packet is deleted when it has been read (even a bad one: counted as an error). The answer: "Imported n, skipped m." (v108, and the log).
The message is a post: `M<nnnn>.TXT` with From:, To:, Date: (the packet's text), Subj:, a blank line and the text (CR LF line ends, SEEN-BY and kludge lines left out, 8,000 bytes at most), a root record (binary date, no poster account), ITEMS, BASE.INF. Replies are not threaded yet (REPLY kludge), duplicates are not recognised yet (MSGID hash: record bytes 37-40), the To: account is not looked up.
Two overlays because of the 3,584 bytes: FTNIN finds the message and its base and returns ovl_op 20, the core (`ft_go`) calls FTNW, which writes it, then FTNIN again with 21; what they share is in fixed RAM (PF_SCRATCH + 160.., `$EE00`). The packet is read by position (open, seek, read 200 or 100 bytes, close: the Ultimate holds one open file). Test: `build/ftntest.py` style (a packet built in Python, `ftnin`, then reading the base).

## Netmail out (built 2026-12-12: NMAIL.OVL slot 56)

**Any caller** sends netmail with `MS` and an address (`MS 64:500/1`: a slash in the To line; MAIL.OVL hands it to NMAIL.OVL op 5, which asks the name and the subject and starts the editor; the copy is mail to the sender, `e_to` set). `NM` (sysop, level 3) in a base does the same with the copy in the base the sysop is in: asks the destination address (`zone:net/node[.point]`), the name (ENTER: Sysop) and the subject, then the line editor takes the text (`.S` saves). The network is the first one that is on in `FTN1..8.CFG` with the zone of the address, else the first one that is on; its `ADR=` is the sender. The packet is a type 2+ packet with one private message in `<board>/FTN/OUT/DDHHMMSS.PKT` (day, hour, minute, second of the clock): header with zones and points, `INTL`, `FMPT`/`TOPT` (points only), `MSGID: z:n/f DDHHMMSS`, `PID: U64BBS`, the text; the date line is `DD Mon YY  HH:MM:SS`. The mailer or tosser picks the packet up and moves it. A copy is posted in the base with a last line "Netmail to NAME at ADDRESS". `NM` is the entry `CM` (CC.OVL op 1 chains to NMAIL.OVL; the core `ov_run` keeps the editor's state, which a plain overlay call from the list protocol does not). Messages: `NMADR`, `NMBAD`, `NMNAM`, `NMNON`, `NMFAIL`, `NMOK` in `system/boards/MODULE.TXT`. NMAIL does not include all of `mslib.asm` (only `o_flush` and the editor-state routines): it would not fit. A message said from an overlay that was called by the list protocol must use `msg_ob` (the core shows `ms_lo .. $F7` afterwards: `msg_named` alone dumps the rest of the bundle).

Not built: echomail export (posts to a tagged base going out as packets), MSGID/REPLY threading, a nodelist lookup (the destination address is typed), the packet password, a reply command (the To: of an imported netmail is not carried into the packet).

