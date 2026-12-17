# ANSI music for PFiles (plan, 2026-12-17)

Status: **plan, nothing built**. Owner decisions so far: ANSI first (PETSCII later, see the end); EP item 4 `Music`
(Disabled | Enabled, default Disabled) is built and stored (user record byte 62, bit 3, `UR_MENU`) but no code reads it yet.
Owner rule: plan big features before building them, so this is for a yes or no.

## What was measured (test PFile `Utilities/MusicTest` in Ultimate64BBSPFiles, SyncTERM 1.9 = CTerm revision 326)

- Music plays with the introducers `ESC [ |` (CTerm's own), `ESC [ N` (BananaCom, after `ESC [ = 1 M`) and `ESC [ M` (the original,
  after `ESC [ = 2 M`). A string is the introducer, a BASIC `PLAY` string and `$0E`.
- Background mode (`MB`) works: text keeps coming while the song plays (keys 8 (MF), 9, B of the test PFile; B prints a line a second
  under `api_after` while a 12.5 second song plays). Normal, legato, staccato (key 6) and tempos (key 7) work.
- Note numbers N12 to N71 are heard, N72 and N83 are silent on this build: songs stay in N0-N71 (octaves 0 to 5).
- `CSI c` is answered with `ESC [ = 67;84;101;114;109;1;326 c` ("CTerm", type 1, revision 326); `APC SyncTERM:VER` with `SyncTERM 1.9`.
  The newer `APC SyncTERM:Q;midi` query gets no answer on this build: do not use it.
- A PFile may send about 400 bytes per event: a song string must stay far below that (the test songs are 30 to 70 bytes).
- Nothing was heard of how other ANSI terminals treat `ESC [ |`: an unaware terminal may print the notes as text. That is why the
  board must not send music to a terminal that did not say it is a CTerm, whatever the caller's setting is.

## Goal

A PFile (or a board screen later) plays a short song only for a caller who (1) is on ANSI, (2) has Music Enabled in EP and (3) has a
terminal that said it can play it, and the PFile needs no code of its own for any of that except one call and one macro.

## Design: no new service call, one capability bit, the song sent by the PFile

The core has **1 byte of headroom**, so a service routine in the core (about 30 bytes) does not fit. The cheapest design that
enforces the owner's preference:

1. **Two bits per node, in `dstate`**: bit 7 `n_cterm` (the CTerm check, built, kept as found) and bit 6 `n_music` (0 = no music, 1 = may
   play). `n_music` is 1 only when the caller is on ANSI **now** (`TERM` can change that) **and** his EP Music is Enabled **and**
   `n_cterm` is set. No bss bytes and no core bytes: `dstate` is the per-node byte of the detection, free once it is over and
   cleared by the core at every connection.
2. **The PFile reads it through a new service entry `api_caps`** (`PF_API + 84`): out A = the bit mask (bit 0 = music may play). The
   table is at `$FC00`; entry 27 ends at `$FC53`, and `$FC54-$FC5F` (12 bytes, "not checked" in `docs/memory-map.md`) is free. The
   entry `jmp $FC57` plus a 6 byte routine (`ldx cur`, `lda n_music,x`, `rts`) is 3 + 6 = 9 bytes and is **written there by the INIT
   overlay** (`pf_load`, ovl_init.asm, which already copies the table): zero core bytes. To verify first: that INIT is assembled with
   the core labels `cur` and `n_music`, and that no code uses `$FC54-$FC5F`.
3. **The song is sent by the PFile** with `api_print`: the SDK gets `sdk/music.inc`, a macro `#music_play string` (about 30 bytes of
   code per PFile: `api_caps`, test bit 0, print `ESC [ |`, the string, `$0E`). It also provides `#music_off` (sends the stop: an
   empty music string) for a PFile that leaves while a song plays. The macro never plays when the bit is 0.
4. The preference is honoured by trust like everything in a PFile (native code with the whole machine open to it): a PFile that
   ignores `api_caps` can still print the bytes. That is the SDK's own rule ("a sysop installs only what he trusts").

An `api_music` that takes the string would need about 30 bytes of core; if core room appears later it can replace the macro
without changing PFiles that use `#music_play` (the macro would just call it).

## The three places the byte is set

- **At the connection:** the core already clears `dstate` for the node (`board.asm` `_rem`), so both bits start at 0 and a PFile that a
  screen starts before the logon (`api_origin`) never sees the previous caller's value.
- **The CTerm check, at the term detection: BUILT (2026-12-17).** It is in HELP.OVL (`dt_entry`, not the core: the detection moved
  there on 2026-12-11), so it cost **0 core bytes** (HELP.OVL 929 -> about 1,250 bytes). After the cursor report the overlay sends
  `ESC [ c`, waits 0.75 s (`DA_JIFFIES`) and matches the answer against `[=67;84;101;114;109;` ("CTerm"). The result is **bit 7 of
  `dstate`** (a per-node byte the detection no longer needs once it is over; the core already clears it at each connection, so there
  is no extra clear and no new bss byte). A CTerm gets the TERMTYPE section `[ANSIM]` ("ANSI music terminal detected!") instead of
  `[ANSI]`, whatever the caller's EP Music setting is; a board whose TERMTYPE has no `[ANSIM]` falls back to `[ANSI]`. Tests: the
  `cterm` scenario of boardsim (a CTerm, single bytes, a plain VT, a near miss, no answer, a missing section).
- **At the logon, in EP and in `TERM`** (overlays, no core cost): each works `n_music` out again from its inputs (section "The TERM
  command"); EP item 4 does it at once when the caller toggles the item, so the change is heard in the same call, and `TERM` does it
  when the terminal type changes.

## The TERM command (owner, 2026-12-17: keep it in mind)

`TERM` (entry `XEPT`, EP.OVL ops 11 and 12, `tm_type` / `tm_cols` / `tm_set`) changes `nterm` and `ncols` for this call only: A ANSI,
S ASCII, P PETSCII (40 or 80). Nothing is saved. `n_music` must follow it, so it is **never stored as one fact**; two bytes are kept
and `n_music` is worked out from them whenever one of the inputs changes:

- `n_cterm` (per node): the CTerm check found a CTerm. It stays as it was found, whatever `TERM` says (the terminal does not change).
- the user's EP Music bit (`UR_MENU` bit 3), read from the record at the logon and in EP.
- `nterm` = ANSI, which `TERM` can change.

`n_music = (nterm = ANSI) and n_cterm and Music Enabled`. The cases:

| Caller does | Result |
| --- | --- |
| a CTerm user types `TERM`, picks A | music stays on (if Enabled) |
| the same user picks S or P | music off at once (nothing may be sent to ASCII or PETSCII) |
| then picks A again | music back on: `n_cterm` was kept |
| a non-CTerm ANSI caller picks A | still off (`n_cterm` is 0): `TERM` cannot make a terminal play music |
| a caller whose probe failed (no ANSI answer) picks A | off, same reason |

The one routine that works `n_music` out lives in EP.OVL (it has the user record, `tm_set` and the EP toggle in one place) and is
called from `tm_set`, from the EP Music toggle and from the logon (LOGON.OVL chains to it or carries its own copy: it is about 15
bytes). The connection clears both bits first (the core clears `dstate`). Tests: `TERM` then a PFile reads `api_caps` after each pick of the
table above (the `ep` and `term` scenarios in boardsim already drive `TERM`).

## Core room

The CTerm check no longer needs any (see above). What is left for the core: nothing for the check. `n_music` and `api_caps` (the
9 byte stub written by INIT into `$FC54-$FC5F`) need a per-node byte: `dstate` already carries bit 7 for the CTerm, so `n_music`
can be bit 6 of the same byte (worked out by EP, `TERM` and the logon, the only places that change it), which also needs no core byte.

## Tests

- `tests/boardsim.py`: a new `music` scenario: the probe answered with the CTerm DA (revision 326), a plain `ESC [ ? 1 ; 2 c`, and
  no answer; the logon with Music Disabled and Enabled; EP item 4 toggled during the call; `api_caps` through a small test PFile
  (the sketchsim-style py65 harness already runs PFiles outside the board; the board scenario loads one like the Sketch scenario does).
- `Utilities/MusicTest` uses `#music_play` for keys 1 to 4 and 9 (so EP controls them: Disabled = silence, Enabled = notes) and keeps
  keys 5 to 8 and B as the raw terminal test, on a line of its own that says so. `tests/musicsim.py` gets the capability bit.
- The idle log off, the node reset and the multi-board contexts (`ctx_go`): `n_music` is a per-node byte, so it must be in `ctx_tab`
  if a board switch can change which node's value is read (check `docs/profiles-plan.md`).

## Order of work

1. Verify the two assumptions (INIT can write `$FC54-$FC5F`; the CTerm reply path), with a throw away build.
2. `n_music`, `api_caps` stub in INIT, EP and logon set it; the test PFile reads it (no CTerm check yet: caller + preference).
3. DONE: the CTerm check at the term detection (HELP.OVL, 0 core bytes). Left: `n_music` (bit 6 of `dstate`) and `api_caps`.
4. `sdk/music.inc`, SDK docs (`docs/pfile-sdk.md` service table, a Music section), the Music Test PFile moved to the macro.
5. No music in the board's own screens: **none at the logon, none at new mail** (owner, 2026-12-17: it would annoy callers). Music
   stays something a PFile chooses to play for a caller who turned it on in EP.

## Not in this plan

- PETSCII terminals (the owner's own terminal app): a separate escape sequence and a capability handshake from his app, see the
  conversation of 2026-12-17: a framing like `ESC` + a marker byte + length + binary notes, gated by the app announcing itself.
  `n_music` would be set by that handshake too, so `api_caps` and `#music_play` stay the same for PFiles.
- MIDI (the newer SyncTERM `APC` queries): not answered by SyncTERM 1.9.
- Songs stored in files (a `.MUS` format) and a library of tunes.

## Status today (2026-12-17)

**Built:** the CTerm check (HELP.OVL, bit 7 of `dstate`), the music bit (bit 6, `mu_refresh` in `src/music.inc`, run by GRID.OVL at the main menu and by EP.OVL on the Music toggle and on TERM), `api_caps` (`$FC54`, written by INIT, 0 core bytes), `CAP_MUSIC` in `sdk/u64bbs.inc`, and Music Test, which asks `api_caps` first. EP Music Disabled therefore stops Music Test. **Not built:** the `#music_play` macro and `sdk/music.inc`.
