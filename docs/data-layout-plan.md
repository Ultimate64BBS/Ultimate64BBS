# Plan: one data folder per user and per module (draft, not built)

Status: stage 1 (profiles, security questions, PFile stores, PAGE.SEQ) and stage 2 (mail) are built, 2026-12-04; stage 3 (an account delete removes the account's files) is built too, not yet verified on the board. Written 2026-12-04.

## Why

`LOCAL/DATA` mixes board-wide state, per-user files and per-PFile stores, so a deleted account leaves files in
three places (a reused account number can inherit them), one user's mail scan walks everybody's mail, and it is
hard to say what may be deleted or backed up. Goal: each file has one owner and one place.

## Target layout

```
LOCAL/DATA/USERS.SEQ                 the user table (unchanged)
LOCAL/DATA/LOG/                      logs (unchanged)
LOCAL/DATA/SOUNDS/                   (unchanged, your own sound files)
LOCAL/DATA/USERS/<NNN>/              one folder per account, NNN = the account number, three digits
    PROFILE.TXT                      the four CRLF lines (now PROFILE/NNN.TXT)
    SECQ.SEQ                         64-byte security question record (now SECQ/NNN.SEQ)
    MAIL/                            this user's messages
        M<number, 5 hex>.TXT         one file per message
        NEXT                         this user's next message number
        PTR                          this user's read pointer (now STORE/MAIL/PNN.PTR)
LOCAL/DATA/MODULES/<NAME>/           one folder per PFile
    <NAME>.BIN                       its store (now STORE/NAME.BIN)
LOCAL/DATA/MODULES/PAGE/PAGE.SEQ     the paging tune: it is read like the store of a PFile named PAGE
```

Text modules (MAIN, CONSOLE, LOGON, ...) get no data folder; only PFiles have stores. `LOCAL/DATA/STORE`
disappears.

The folder name is the account number, not the handle: handles can be renamed in EU, can hold characters FAT
does not allow, and run to 16 characters; every other file is already keyed by account number.

## What changes in the code

| Where | Today | After |
|---|---|---|
| `ovl_reg.asm` `n_pdir`, `pr_dir` | `LOCAL/DATA/PROFILE`, file `NNN.TXT` | `LOCAL/DATA/USERS/NNN`, file `PROFILE.TXT` |
| `ovl_reg.asm` `n_sqdir`, `sq_load`, `sq_save` | `LOCAL/DATA/SECQ`, `NNN.SEQ` | `LOCAL/DATA/USERS/NNN`, `SECQ.SEQ` |
| `ovl_mail.asm` `n_mail`, `n_store`, `ovl_ed4.asm` `q_dir` | `LOCAL/DATA/STORE/MAIL`, names `M<acct 2 hex><5 hex>.TXT` | `LOCAL/DATA/USERS/NNN/MAIL`, names `M<5 hex>.TXT`, per-user NEXT and PTR |
| `ovl_init.asm` `pf_read` (line 930), `pfile.asm` `n_dstore`, `screen.asm` place 3 | `LOCAL/DATA/STORE/<name>.BIN` | `LOCAL/DATA/MODULES/<name>/<name>.BIN` |
| `sd_load` in `ovl_init.asm` | `LOCAL/DATA/STORE/PAGE.SEQ` | `LOCAL/DATA/MODULES/PAGE/PAGE.SEQ` |
| Account delete (`EA`, `ea_delete` in `ovl_users.asm`) | the record is flagged; profile, SECQ and mail stayed | `ud_wipe` deletes the mail files, `NEXT`, `PTR`, `PROFILE.TXT`, `SECQ.SEQ`, then the empty folders `MAIL` and `NNN` (best effort: whatever fails is skipped) |
| `ovl_maint.asm` | lists and deletes old logs | unchanged; optionally sweeps orphan `USERS/NNN` folders |

Folders are made when first needed (as `pr_dir` does today for PROFILE). The code reads only the new paths: no
fallback to the old ones, which keeps the overlays small.

## Migration

One script, `scripts/migrate_data.py`, run once over FTP when the new build is deployed:

1. Back up `LOCAL/DATA` to the PC.
2. For each account in `USERS.SEQ`: make `USERS/NNN`, move `PROFILE/NNN.TXT`, `SECQ/NNN.SEQ`.
3. For each old mail file `M<acct><number>.TXT`: move it to `USERS/<acct>/MAIL/`, renumber if needed, write NEXT and PTR from the old `NEXT` and `PNN.PTR`.
4. Move `STORE/<name>.BIN` to `MODULES/<name>/`, and `STORE/PAGE.SEQ` to `MODULES/PAGE/`.
5. Delete `PROFILE`, `SECQ`, `STORE` and the stray `EDITOR.TXT` when empty/confirmed.

Today's data is small: 31 profiles, 2 security-question files, 1 mail message, `MINES.BIN`, `WOF.BIN`, `PAGE.SEQ`.

## Stages

1. **Profiles, security questions, PFile stores, PAGE.SEQ.** Only REG.OVL, INIT.OVL, `pfile.asm`, `screen.asm` and the sound loader. Small.
2. **Mail.** MAIL.OVL is at 3,565 of 3,584 bytes: new path code probably has to move some code into another overlay (a free overlay slot exists: 14 and 15). Do the **size check first** (build, measure) before committing to the design.
3. **Account delete cleanup** and the maintenance sweep.

## Core and size limits

Core has about 2 bytes free (`python3 scripts/memmap.py`): no change may touch the core. Each overlay must stay under 3,584 bytes (INIT under 3,551 until the hang is explained). The account number is already available to every overlay involved, so the path is built at run time like the profile path today.

## Tests and docs to update

- `tests/usersim.py`, `tests/boardsim.py` (paths of profile, SECQ, mail, store, PAGE.SEQ, "EDITOR.TXT" check is unaffected), `maintsim.py` if the sweep is added.
- `docs/layout.md` (profiles section, back up / share a PFile), `docs/pfile-sdk.md` (store path), `docs/maintenance.md`, `docs/memory-map.md` if sizes move, `docs/decisions.md`.
- Golden repo: `.gitignore` for `LOCAL/DATA/USERS` and `MODULES` data (keep `SOUNDS/PAGE.SEQ`).

## Decisions taken (owner, 2026-12-04, to be confirmed on review)

- Folder per account under `LOCAL/DATA/USERS/<NNN>/`; stores under `LOCAL/DATA/MODULES/<NAME>/`; `USERS.SEQ` stays.
- Console and the other text modules have no data folder.
- PAGE.SEQ goes to `LOCAL/DATA/MODULES/PAGE/` (changed during the build: `INIT.OVL` reads it with the same routine as a store, which saved bytes).
- Per-user mail counter and pointer.
- One-time migration script, no dual reading in the board code.

## Open points

- Does a PFile with several parts (NAME1.PF..NAME7.PF) keep one store `NAME.BIN`? (Assumed yes.)
- Whether the maintenance sweep of orphan folders is wanted, or the delete in EA is enough.
- Whether `USERS.SEQ` should move into `LOCAL/DATA/USERS/` later.
