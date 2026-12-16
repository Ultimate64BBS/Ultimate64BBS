# Private chat, CC (plan, 2026-12-15, not built)

> **Status (2026-12-16, audit):** built 2026-12-15 as `CC name [reason]`: a private room of two, `conference-plan.md` step (d). Not as planned: CCR.OVL (slot 63) was added, and there are no `CHAT` log lines.


`CC` is not the conference. It is like `C` (page the sysop), but the other side is another caller: **user to user**, a pair. Owner's decisions,
2026-12-15: exactly two callers; the sysop at the console is not pageable this way (`C` covers that); the log says only that a chat began and ended (no
text); the conference stays `J` (Main) and `CONF` (Global) and gets **no new alias**.

## What a caller sees
- `CC` alone: the online callers (the WHO list lines) and "CC <port or name> [reason] pages a caller."
- `CC 2` or `CC Amy` or `CC Amy want to play Pac-Man?` pages that caller. A name is a handle, matched from its start among the callers on **this board**.
  The pager is in the chat state at once and sees `Paging Amy... /Q cancels.`
- The other caller gets an online message at their next idle prompt (the OLM path: the muffle and hide rules, the one-message-waiting rule and the
  idle moment are the existing ones): `Bob wants to chat: want to play Pac-Man? Type CC Bob to join.` Accepting is typing `CC Bob`; ignoring it is
  refusing (the pager can `/Q`, or get an OLM back).
- Both are then in the private chat: lines go to the partner only, `/Q` leaves and tells the partner, `/W` says who is in the chat. A third caller cannot join.
- Not available (muffled, hidden, still logging on, in another board, already chatting, away from the keyboard, not there): one answer for all of them,
  `Not available.`, so a hidden caller is not given away (the OLM rule).
- `J` / `CONF` are unchanged: the conference room. `HELP CC` and the `?` line (`CC  Chat  : Private chat with a caller.`) describe the new `CC`; `CONF`
  and `J` get their own help line.

## Design
- **No new state, no new overlay.** The state is the existing `B_CC` (lines are typed like an online message, `cc_enter` hands them to CC.OVL, the idle
  delivery in `line_key` shows what waits in `cc_len`). `CC.OVL` is 2,209 bytes: room for about 1,300 more. New ops there: 4 = `CC` typed (page or
  accept), 5 = the line of a private chat goes to the partner (op 2 branches on the partner byte).
- **(Superseded by the last section: the pair is a private room of two, no `cc_to`.) The partner byte** `cc_to`, 6 bytes in the core next to `cc_len` (per node: 0 = in the conference or not chatting, else the partner's port + 1). The pair
  exists when each one's `cc_to` names the other; a pager whose partner has not accepted yet is in `B_CC` with `cc_to` set and sees `Waiting for Amy...`
  (a typed line is not sent until the pair is complete).
- **(Superseded: one room rule, see the last section.) The conference must skip pairs:** `cc_bcast` and `cc_who` take only callers in `B_CC` with `cc_to = 0`, or a private chat would hear the room and the room
  would hear it. This is the one change to existing conference code.
- **Delivery** reuses the conference inbox (REU bank 12, `$C000` + node * 256, `cc_len`): a private line is stashed into the partner's inbox only, with the
  same colour marks (`Name: text`), so the delivery code, the 240 byte limit and the board filter (`cc_same`) are shared.
- **The page** is written as an online message into the target's `inbox` (48 bytes, `mul48`), `olm_from` and `olm_time`, as `tk_send` does (ovl_talk.asm:
  those labels are core labels, visible to overlays; the sender code is in TALK.OVL, so CC.OVL needs its own short copy or a call into TALK.OVL: decide
  when building, by size). The checks of `tk_pick` are the checks of a page (state 2, `n_in`, `n_wel`, `n_muf`, `n_hide`, `olm_same`, `olm_from`).
- **Leaving and dropping.** `/Q` tells the partner (`*** Amy left the chat.`) and clears both `cc_to`. A hang-up needs no hook: the partner's next line finds the
  node gone, or its `cc_to` no longer pointing back, says `Bob is not here.` and leaves. `cc_to` is cleared when a node logs on (next to `olm_from`, board.asm
  1805 and 1921) so a stale value cannot pair a new caller.
- **Log.** `CHAT <handle> <handle>` when the pair is complete and `CHAT END` when it ends (the log call used by the other events). No text is logged.
- **Entry.** `GLOBAL.MEN`: `CC  1  entry <name>` (own entry, so `CONF` keeps `entry CONF`); `cc_join` tells entries apart by the second letter of the entry name
  (`P`, `R`, `N`, `Q`, `V`, `M`, `E` are taken): pick a free letter. `J` in `MAIN.MEN` stays `entry CONF`. How the rest of the command line (name, reason) reaches
  the overlay is to be checked in `cmd_opp` / the argument code (`REL n` and `K n` read it).

## Core cost
`cc_to` 6 bytes, the clear at logon about 6 bytes (none of it once the pair is a room: see the last section), nothing else (headroom was 446 on 2026-12-15).

## Tests (`boardsim.py`, scenario `pchat_scenario`)
Two callers: Amy pages Bob with a reason; Bob gets the OLM line; `CC Amy` pairs them; lines go both ways and only to each other; a third caller in the
conference hears neither and is not heard; `/Q` ends it for both; paging a muffled, a hidden and a caller of another board each get `Not available.`; paging
someone already chatting is refused; a hang-up ends the pair at the next line.

## Open
- The exact text of every message goes into `system/global/MODULE.TXT` sections (the `ZCC` line, the page, `Waiting for...`, `Not available.`), the way the other
  texts are, so the sysop can edit them.
- Not planned: more than two callers, the sysop in a private chat, a transcript, a chat from a PFile, a link between boards.

## Reconciled with the conference commands (2026-12-15)
See `docs/conference-plan.md`, the last section. The conference gets rooms and **private rooms** (invite-only), so the pair is built as a private room of two (flag `D`): the partner
byte `cc_to` of this plan is **not needed** (its 6 core bytes and its clear at logon are saved); the per-node `cc_room` byte is the only one, and `cc_bcast` / `cc_who` have
one rule (same board, same room). `/CC name [reason]` in a room and `CC name [reason]` at a prompt are the same op; the pair's muffle and hide masks guard the page; the
pair code stays in CC.OVL and the rooms go to `CCR.OVL` (slot 63). The pair is built after the room byte and the room table exist (build step d).
