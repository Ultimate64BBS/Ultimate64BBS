# User list redesign: userid, handle, username (plan, 2026-12-14)

Status: **built 2026-12-14** (record v2, username, profile in the record, hard delete, netmail lookup and RN=; tests in `tests/usersim.py`). Left open: PETSCII/ANSI check on the real board, the logon prompt wording. The text below is the plan as agreed. The owner deletes all accounts first, so there is no migration (old `USERLIST.BIN` and `USERS/` are not read).

## Why
FidoNet wants real names (35 characters at most: the From/To fields of a message header are 36 bytes with the zero). Netmail is addressed to
names like `Chris Painter` or `sysop`, and a caller should be able to log on with any of his names.

## Decision (owner, 2026-12-14): the username IS the real name
There is no separate real-name field. A caller has three names:

| name | what | length | rules | who sees it |
|---|---|---|---|---|
| **userid** | the account number (1, 2, ...) | 1-255 | the position in the table | typed at logon, `EA n`, mail folders `USERS/NNN` |
| **handle** | the display name, free text | 16 | as today | WHO, messages, mail (as today) |
| **username** | first and last name written as `Chris.Painter` | 35 | **A-Z, a-z and `.` only**; at least one `.` between two letters (first.last); no leading, trailing or doubled dot; compared without regard to case | the logon, the sysop; **FidoNet shows it with the dots as spaces** (`Chris Painter`, the From name when the network has `RN=Y`) |

- **A typed space becomes a dot** (owner, 2026-12-14): in the username at registration, `EU`, `EA`, and in the name typed at the logon prompt (so
  `chris painter` finds `Chris.Painter`). The same conversion turns the To name of incoming netmail into a username. Runs of spaces become one dot
  and a leading or trailing space is dropped; any other sign is refused. One routine (`un_norm`) does it for all of them.
- **The user cannot change his username or his handle** (both read only in `EU`, as the handle is today): they are set at registration and by the
  sysop in `EA`, so a FidoNet name never changes under a caller.
- **Logon:** the name typed may be the userid (all digits: as today), the handle or the username. A username has no digits, so it is never mistaken for
  a userid; a handle may not be all digits either. Prompt text: "userid, handle or username".
- **Unique:** no handle or username may equal another account's handle or username (case ignored). Checked at registration, `EU`, `EA`.
- **`Sysop` is reserved** (owner, 2026-12-14): it is not allowed as a username or a handle, for anybody, the sysop included (checked at registration,
  `EU`, `EA`). Every username has a first and a last name, so the one-word rule has no exception. Account 1 logs on with its own name.
- **Incoming netmail:** the To name has its spaces turned into dots and is matched (case ignored) against the usernames, then the handles; a message
  to `Sysop`, or to a name nobody has, goes to account 1 (the reserved word is what makes that unambiguous).
- **Outgoing netmail:** `RN=Y` sends the username with dots as spaces; `RN=N` the handle.
- `v2` (the real name in MCI and WHO) becomes the username with dots as spaces (first 16 characters).

## The problem: the record has no room
The login record is 64 bytes and full (flags, level, handle 16, salt 8, hash 32, calls 2, preferences 4). A 35 character username does not fit, even
with the hash cut to 16 bytes (that frees 16 bytes; 35 are needed). Core RAM headroom is **8 bytes** and `ur_rec` (64 bytes at `$C433`) is shared
by the core and every overlay, so simply making it 128 bytes is not free either. Options:

- **A. 128 byte records, `ur_rec` stays 64 bytes.** Each account is two 64 byte halves in the same REU bank: the first is today's login record
  (flags, level, handle, salt, hash, calls, preferences), the second holds the username (36 bytes) and the rest of the profile. `ur_get` and
  `ur_put` move only the first half as now; `ur_find` also looks at the username of the second half (read through `ur_hdr`'s 64 byte buffer, which is
  free during a logon) before it gives up; overlays that edit the profile read the second half into `PF_SCRATCH`-like buffers. Cost: a few dozen
  core bytes (so free core bytes first) and 32 KB of REU for 255 accounts.
- **B. A sidecar table `USERX.BIN`** (64 or 128 bytes per account, its own REU bank) with the username, from, banner; `ur_find` scans it
  after the main table. Same core cost as A, one more file.
- **C. Username only in the sidecar and matched by a case-folded REU compare** (the REU has a verify command): the smallest code but the
  usernames must be stored in one case and the typed name folded to it.

Recommended: **A** (one file, one number, `EA n D` deletes both halves together).

## Second half (A): no email any more (owner, 2026-12-14: the board does not collect email)
Email is gone from the profile, registration, `EU`, `EA` and the manual. What is left to keep per account is the username, where he is from and the
banner, so the **record is 256 bytes**: the first 64 are today's login record (what `ur_rec` holds), the rest is the profile. 255 accounts and the
header record are 256 x 256 bytes = exactly one REU bank, and the record address is just `bank, number * 256` (simpler than today's `ur_seek`).

| bytes (of the 256) | field |
|---|---|
| 0-63 | the login record (flags, level, handle, salt, hash 16 or 32, calls, preferences) |
| 64-99 | username (35 + zero), as typed: `Chris.Painter` |
| 100-126 | from (26 + zero) |
| 127-153 | banner (26 + zero) |
| 154-255 | spare (102 bytes: last logon, ...) |

`PROFILE.TXT` disappears (WHO reads the banner from the record); the security question stays in `SECQ.SEQ`. REU bank 1 is full with this
table. The SD file `USERLIST.BIN` (up to 64 KB) is already written a record at a time (`ur_save_rec` seeks to the record and writes it), so only
the record size and the seek change.

## What uses which
- Logon, `ur_find`, `ur_check`, `ur_add`, WHO: the first half (core), plus the username compare in `ur_find`.
- Registration asks: handle, **username** (`Chris Painter` is typed, `Chris.Painter` is kept), password, security question, from.
- `EU` / `EA`: handle and username (**read only for the caller in `EU`**, owner 2026-12-14; only the sysop changes them, in `EA`), from, banner, level (EA), password (REG.OVL is at its 3,584 byte limit: needs room).
- FTNIN `find_acct` as above; NMAIL `RN=` as above.

## Decided (owner, 2026-12-14)
- Capitalisation: **as typed**, no forcing (names are compared without regard to case).
- The handle is still asked at registration. One letter per part is enough (`J.Smith`). The password hash stays 32 bytes (the login record is unchanged).
- **Names of a deleted account stay reserved** until the sysop **hard deletes** it. `EA n` `D` is a soft delete, as today (the account can not log on,
  its files go, the record and its names stay, account numbers never move). A **hard delete** clears the record's handle and username so both can be
  used again; the account number stays a hole and is not handed out again. Proposed way: `D` on an account that is already deleted asks
  "Hard delete (free its names)? (y/N)". The uniqueness check counts soft deleted accounts and skips hard deleted ones.

## Open questions
None: the owner chose the single **256 byte record** (A) on 2026-12-14. Plan agreed; the build has not started.

## Order of work
1. Free core bytes (move `two_words`, `all_digits`, `is_new` into REG/INIT). 2. Record v2 (`users.asm`, `ur_find`, `ur_add`, INIT `ur_load`,
`scripts/migrate_cnet.py`). 3. The second half and its readers (REG, MENU, EP, MAINT delete). 4. Registration, `EU`, `EA`.
5. FTNIN lookup and NMAIL `RN=`. 6. Tests (`usersim`, `boardsim`), docs, manual.
