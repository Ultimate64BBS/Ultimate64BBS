# Plan: structure in `_BBS` (the name: owner, 2026-12-11), content in the place's own folder

Status: **built (steps 1-6, 2026-12-12)** (owner's idea, 2026-12-11; to be reviewed before any code). Nothing here is decided until the owner says so: the open
questions are at the end.

## Why

The `FILES` folder exists for one reason: to keep the content of a place (the files, the programs, the posts) from clashing with the *structure* files
that live in the same folder: `NAME.LST`, the art (`NAME.ANS .P80 .P40 .ASC`), `BASE.INF`, `ITEMS`, the indexes. If the structure moves into one
folder of its own, the content can sit in the root of the place's folder and `FILES` goes away:

- a sysop (or an FTP client) drops a file straight into the folder of a base, no `FILES` to remember;
- adopting is obvious: a file in the root of a base that no post has;
- no empty `FILES` folder is made in a place that has no files (a directory of bases, a message base).

The same day this came up, areas and folders already stopped getting a `FILES` folder (only a base is given one: `as_mk` in `src/ovl_arealst.asm`).
That is the half-way state this plan replaces: do **not** build more on the `FILES` folder (lazy creation, `A`/`K` that mention it) until this is decided.

## Today (what moves)

```
BOARD/
  <AREA>/                       PFILES GFILES BOARDS UDBOARDS
    <AREA>.LST  <AREA>.MEN      the list of the area and its commands
    <AREA>.ANS .P80 .P40 .ASC   the art, shown when the area is entered
    FILES/<NAME>/<NAME>.PF      PFile programs and their files; G-Files file entries (NAME.ANS ...)
    <FOLDER>/                   a list inside the area: <FOLDER>.LST, art, FILES/ for PFiles of the folder
    <BASE>/                     a base: BASE.INF, ITEMS, 00/IDX, 00/Mnnnnn.TXT (posts), FILES/ (a file base's files)
```

## Target

```
BOARD/
  <AREA>/
    _BBS/                       INDEX.LST  INDEX.MEN  ENTRY.ANS .ASC .P40 .P80 (the list, the commands, and the graphic shown on entry)
    <NAME>/                     a PFile (NAME.PF), a folder or a base: the content or the entries of the area
    <FOLDER>/_BBS/ ...          the same shape, at every level
    <BASE>/
      _BBS/                     BASE.INF  ITEMS  00/IDX ...  (the index of the posts), art of the base
      00/Mnnnnn.TXT ...         message posts stay in their numbered folders (see open question 3)
      <file>                    the uploaded and adopted files of a file base, directly in the folder
```

Rules:

- `_BBS` is the only reserved name inside a place's folder (it is added to the reserved list next to `FILES` today). The area editor and the
  upload refuse it as an entry name and a file name (rename on upload: `_BBS` -> `_BBS_`).
- A place without structure files of its own has no `_BBS` until something is written there (the board makes it when it writes a list, art or
  index; reading never needs it).
- **The structure files in `_BBS` have fixed names** (owner, 2026-12-11): the graphic shown when the place is entered is `ENTRY` (`ENTRY.ANS`, `ENTRY.ASC`,
  `ENTRY.P40`, `ENTRY.P80`; the same four endings and the same order of choice as now); the list is `INDEX.LST` and the commands are `INDEX.MEN` (`INDEX` like the
  default document of a folder on a web server). The name of the area, folder or base is no longer part of any file name: renaming a place renames nothing
  inside it, a copied place keeps its art, list and menu, and the art loader needs no name, only the folder. The code that builds a file name from the place's
  name (`ar_art`, `set_area_name`, the list and menu readers in `INIT` and `AREALST`) loses that step. A base's post index stays `IDX` in its numbered
  folders (not `INDEX`), and `BASE.INF` and `ITEMS` keep their names. The shipped `system/<AREA>/<AREA>.MEN` becomes `system/<AREA>/_BBS/INDEX.MEN`.
- Everything a caller sees stays the same: the lists, numbers, titles and prompts do not change.

## What the code touches

Every reader and writer of the old paths. From a search of `src/` (2026-12-11):

| Area of the code | Files | Change |
|---|---|---|
| making the folder of a place | `ovl_arealst.asm` `as_mk` | make `_BBS` only when a write needs it; no `FILES` |
| the list and its compile | `ovl_init.asm` (lists, PFile slots, `ai_fold`), `ovl_arealst.asm` (`as_folder`, op 26), `pfile.asm` (`pa_mrd`, `pa_mwr`, `pf_pre`) | `<PLACE>/_BBS/<NAME>.LST` instead of `<PLACE>/<NAME>.LST` |
| art | `board.asm` (`ar_art`, `set_area_name`, the screen load by name), `gfile_part.asm` (`gf_entry`), `ovl_arealst.asm` | art from `_BBS` |
| PFile programs | `pfile.asm` (`pf_pre`, the folder cache in REU bank 13), `ovl_init.asm` | `<AREA>/<NAME>/<NAME>.PF` (no `FILES`); a PFile of `MAIN.MEN` stays in the board folder |
| area editor | `ovl_areaed.asm`, `ovl_areaed2.asm` (`ae_lsdir`, `ae_files`, `ae_delf`), `ovl_areaed3.asm` | listing the folders/files of a place, delete, `A`/`AO` |
| bases | `ovl_msgs*.asm` (`BASE.INF`, `ITEMS`, index paths), `ovl_msgs4.asm` (`s_fdir`), `ovl_adopt.asm` (`s_fdir`), `ovl_zrecv.asm`, `ovl_zsend.asm` | index in `_BBS`; files in the root of the base |
| tools | `scripts/mkbase.py`, `scripts/mkfilebase.py`, `scripts/migrate_layout.py`, `scripts/release.py` | write the new layout; a second migration step |
| shipped tree | `system/` | `_BBS` for the areas' `.MEN` and art |
| limits | `src/screen.asm` `SC_DIRMAX` (35: `PFILES/FOLDER88/FILES/NAME8888/SUBFOLDR`) | the longest path changes: recompute (it gets shorter without `FILES`, longer with `_BBS`) |
| tests | `boardsim.py`, `zmodemsim.py`, `filesim.py`, `sim.py` (hard-coded paths and the mock drive) | paths; new tests below |
| docs | `layout.md`, `areas.md`, `message-bases-plan.md`, `udboards-plan.md`, `pfile-sdk.md`, `CLAUDE.md` | rewrite the layout sections |

Overlay room is the risk: `AREAED` 3,565, `AREAED2` 3,569, `MSGS5` 3,575, `INIT` 3,573 and `MENU` 3,559 of 3,584, and the core has 4 to 43 bytes
(`python3 scripts/memmap.py`). The path building should be **one shared routine** (core or one overlay that the others call), not a copy in each
overlay: today every overlay builds `<AREA>/<NAME>` its own way (`ar_dir`, `df_cd`, `ae_files`, `s_fdir` in two overlays). Do that first: it makes
the layout change a one-place edit.

## Order of work

1. **One path routine.** `ar_dir` gives the place; a new call gives `<place>/_BBS/<name>` or `<place>/<content name>`. Move the overlays onto it with the
   layout *unchanged* (all tests pass). This is the refactor that makes the rest safe.
   **Done 2026-12-11 (`ar_cont` in `src/board.asm`, appends the content folder `/FILES`; gfile_part, AREALST `as_mk`, AREAED2, ADOPT and MSGS4 use it).**
   Still building the `/FILES` path themselves, to move onto it in step 5: `pf_pre` in `src/pfile.asm` (the PFile loader and its REU folder cache) and the
   INIT code that compiles the areas (`ovl_init.asm`, around the PFile folder lookup). Core headroom after `ar_cont` is 23 bytes (17 after step 2: `pa_files` files-only mode).
   **Step 2 built 2026-12-11 (owner: `_BBS` holds meta, not content; posts stay next to it; clean cut).** A base's `BASE.INF`, `ITEMS` and `<shard>/IDX` are in
   `<base>/_BBS/` (`bbdir`, `bshardi` and `cpz` in `mslib.asm`; `rec_put` makes the shard folder with `ensure`), its posts stay in `<base>/<shard>/M*.TXT`, and the
   files of a file base are directly in `<base>/` (`fdir` is `bdir`; `FILES` is gone for bases, `as_mk` makes only the base's folder). ADOPT lists files only
   (`pa_files` with X = 2 skips folders). `mslib.asm` parts an overlay does not use are left out by `MS_PTR`, `MS_LNK`, `MS_ARG` (and `MS3`: the `tgt` path), which freed
   300 to 400 bytes in MSGS3, MSGS5, MSGS2 and ADOPT (MSGS3 3,200, MSGS5 3,449, MSGS2 3,367 of 3,584). `scripts/migrate_layout.py` moves an old board
   (`all_bases`, idempotent); `mkbase.py`, `mkfilebase.py`, boardsim, filesim and zmodemsim use the new paths. Not done: a file uploaded as `_BBS` or `00` collides with the
   meta or post folder (the open fails, the upload is refused); G-Files and P-Files (step 5) and the lists, menus and art (step 4) are unchanged.
2. **File bases** (`UDBOARDS`) **(done 2026-12-11, with the message bases: both use `mslib.asm`)**: files in the root of the base, index and `BASE.INF` in `_BBS`; upload, download, adopt, `K`; `mkfilebase.py`;
   `filesim` and `zmodemsim` paths. The biggest gain and the smallest blast radius.
3. **Message bases** (`BOARDS`): index and `BASE.INF` in `_BBS`; posts stay in `00/ 01/ ...` (open question 3); `mkbase.py`; `RB` rebuild.
4. **Areas and folders**: lists, `.MEN` and art in `_BBS`; `INIT`, `AREALST`, the area editor, `ar_art`.
   **Built 2026-12-12 (fixed names, clean cut):** `<place>/_BBS/INDEX.LST`, `INDEX.MEN`, `ENTRY.ANS .P80 .P40 .ASC` for an area and for a folder. One core routine, `ar_meta`
   (appends `/_BBS` to `sc_dir`), is used by `pa_mrd` and `pa_mwr` (the area editor, AREALST and the PFile api 18/19 go through them), by INIT's `cl_read` (the commands and
   the lists at start) and by `area_show` (the art, name `ENTRY`); the names are constants (`ae_pname`, `ai_ext`, `ai_mkl`, `s_lst`, `s_entry`), so renaming a place renames
   nothing. `scripts/migrate_layout.py` moves `NAME.LST/.MEN/art` into `_BBS` (`place`, `lists`; run on GOLDEN and stock, and on the GoldenTempleBBS repo). The shipped
   `system/<AREA>/_BBS/INDEX.MEN`. Core headroom 25 after it.
5. **P-Files and G-Files**: programs and file-entry files in the area folder; the PFile loader; `pf_pre` and its REU folder cache.
5 built 2026-12-12: no `FILES` folder (`ar_cont` appends nothing; `pf_pre`, `pa_modok`, `pa_files` skip `_BBS`); `migrate_layout.py` moves `<place>/FILES/*` up.
6. **Migration and release** (built 2026-12-12: GOLDEN, stock and the content repo migrated; the shipped `system/` tree has `_BBS/INDEX.MEN`): `migrate_layout.py` step 2 (FTP or local, idempotent, keeps a backup name); the shipped `system/` tree; docs.

Each step is deployable on its own if the reader accepts both layouts while the migration runs (try `_BBS` first, then the old path), and drops
the old path once the board's folders are migrated. The board is not in production (2026-12-03), so the dual-read can be skipped if the owner
prefers one clean cut and migrates the Golden Temple by script.

## Tests to add

- the shipped tree and a made base use `_BBS`; nothing is read from or written to `FILES` (a mock drive that fails on a `FILES` path);
- upload / adopt / download of a file with a name like `_BBS` and like `BASE.INF` (the second is now an ordinary file name);
- delete a place and the tree goes (`filesim killtree`, `adoptbase`: already written for today's layout, move them);
- a folder with files in its root and a `_BBS` with only a list: the area lists the folders, not the files;
- `migrate_layout.py` on an old board folder: before and after listings; run twice (nothing changes the second time);
- a deleted area folder is made again when the area is entered (owner's requirement, 2026-12-11), with `_BBS` only if something is written.

## Decisions already made on 2026-12-11 (they hold under either layout)

- Terms: area, folder, base, post, entry, title (`docs/areas.md`, "Terms"); "sub-board" is retired.
- `AL` adds a **folder**; `A` adds or **adopts a base** in a directory and adopts **files** inside a base; `KL` removes a base or folder (asks
  "Delete files too? (y/N)": Y removes the whole tree, N keeps the data so `A name` adopts it again); `K` deletes a post inside a base (no `DEL`
  or `DELETE` spellings; message boards use `K` too).
- Deleting an area's folder on the card is harmless: entering the area makes it again.
- Only a base needs a place for files.

## Open questions for the owner

1. ~~The name~~: **`_BBS`** (decided 2026-12-11). A leading underscore cannot clash with an entry name (the area editor allows A-Z and 0-9 only) and is
   allowed in the paths `pa_files` lists (a leading dot is not); it also sorts first. Uploaded files named `_BBS` are refused or renamed.
2. One clean cut (migrate the Golden Temple by script, no dual read) or dual read for a while?
3. ~~Message bases~~: **posts stay in `00/ 01/ ...` next to `_BBS`** (owner, 2026-12-11: `_BBS` is for meta, not content; the index is meta, the posts are content).
4. Art of a *base*: shown when entered? (today a base has none: it is the place of the posts.) If yes it lives in the base's `_BBS`.
5. Which step first? The plan suggests step 1 (the shared path routine), then file bases.
