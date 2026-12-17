# EP (Edit Preferences) and the visual editor: plan (2026-12-07)

> **Status (2026-12-16, audit):** VISED is slot 33 (VISEDP 32), not 31. Step 3 (the time zone effect) is not built.


**Status:** step 1 (ED3+ED4 merged, slot 10 free) and step 2 (EP: timezone and editor items, no core change) are built. EP does not use
the EU table: `EP 0 entry XEP` starts ED.OVL op 1, `ed_begin` sees the operand XEP and chains to ED3.OVL op 8-10, which run in the editor's
state B_ED (single key = op 9, line = op 10) and keep the values in user record bytes 60 and 61. Step 4 (the **visual editor**) was built on 2026-12-08 as VISED.OVL in slot 31 (REU bank 31, REU of 2 MB or more): see `docs/overlay.md`, "The visual editor". Step 3 (timezone effect) is not built: today the hours are only stored (EP.OVL, slot 10, shows the board's clock moved by them; ED3 holds help, `.Q` and `.M`). The text below is the plan; where the build differs (the C-Net style two-row header, word wrap as paragraphs, Ctrl-X bar with A/S/N/L, `.V`, no slot to merge but a second bank) the overlay.md section is right.

Owner decisions: EP works like EU (a table of the caller's own items). First items: **timezone** (whole hours) and **editor**
(line or visual). The visual editor starts from the C-Net VISED screen: Ctrl-X opens the command bar (first only Abort and
Save), Ctrl-P previews the text through MCI. `^Y` (0x19) is typed with Ctrl-Y and drawn as `\`. ANSI only; the line editor
stays for PETSCII and ASCII.

## Findings
- EU is core entry `INFO` (`eu_start` in board.asm): table screens `EUTAB`/`EUTAB8`, the USERS overlay fills the lines
  (`ea_fill`, op 7), REG saves a field (`eu_save`) into `BOARD/PROFILE/NNN.TXT`.
- The user record (users.asm, 64 bytes) has **4 spare bytes, 60-63**: preferences go there (60 = timezone offset as a signed
  byte, 61 = editor, 62-63 spare). They live in the REU user table, so no per-node core variable is needed: an overlay reads
  the record of `n_uidx` itself (the shared `ur_rec` must not be clobbered).
- Callers see time only in mail `Date:` headers (stamped by ovl_mail.asm from `clk_buf`), `api_clock` and WHO logon times
  (`v113`-`v117`). `v104`-`v105` are console only; `v106` is the caller's own time in the Main prompt (since 2026-12-16: `start_screen` calls SYSUI op 15) and in an area's prompt (op 12). Logs and the nightly maintenance stay in board time.
- Overlay sizes (bytes, limit 3,584): USERS 3,102, CC 2,109, TALK 2,013, MAINT 2,668, MENU 3,031, ED3 1,543, ED4 1,853.
  All 16 slots are used; ED3 + ED4 (3,396 together) can be merged to free one.
- Core headroom is 2 bytes on CI: a new `entry EP` name or any hook must be found by reusing EU's path.

## Steps
1. Merge ED3 and ED4 into one overlay; free the slot (check size, ovl.asm, build.sh, scripts/release.py, tests).
2. EP: `EP  0  entry EP` (or the EU path with a flag), screens `EPTAB`/`EPTAB8` in newuser MODULE.TXT, two rows. Timezone: type
   -12..+14. Editor: toggle Line/Visual (only offered to ANSI callers). Saved in record bytes 60/61 (users.asm doc, UR_TZ, UR_ED).
3. Timezone effect: the mail reader and `api_clock` shift the date by the caller's offset (day/month/year rollover in an overlay;
   the stored text stays in board time).
4. Visual editor overlay: header (To, Subj, Line/Col), full-screen text with cursor keys, Ctrl-P preview, Ctrl-X bar with Abort
   and Save; text stays in the existing REU store (CR per line) so mail and `.Q` keep working. Entered where ED is entered when
   the caller's editor preference is Visual and the terminal is ANSI.
5. Tests: cfgsim/usersim keys for EP, a boardsim case for the editor choice, a mail date shift test; update the manual.

## Open
- Does a PFile's `api_clock` shift too (recommended: yes, it is the caller's clock)?
- WHO logon times: shift per viewer or keep board time (recommended: shift per viewer).
