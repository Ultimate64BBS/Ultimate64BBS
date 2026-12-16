# Rebuilding the area lists after a sysop edit (plan, 2026-12-09)

> **Status (2026-12-16, audit):** step 3 is built (`pf_from`, `ovl_init.asm`); steps 1 (LISTS.OVL), 2 (`ar_men0/1`) and 4 are not built. The headroom figure is history.


## The problem
`AL`, `A`, `AT`, `K`, `ML`, `X` write a list file (`<AREA>.LST`). The core then calls `pf_rebuild` (pfile.asm), which runs INIT.OVL op 1:
`cmd_load` (MAIN.MEN, GLOBAL.MEN, then every area's `.MEN` and `.LST` and the folder lists), then `pf_load` (new PFiles only).
Every file read is a UCI DOS round trip (cd LOCAL, open, read, close, then cd SYSTEM, open ... when it is not in LOCAL). On a three-area board
the rebuild is about 44 DOS calls (measured with the simulator's `dos_log`); the owner sees seconds of wait after the title, after the level and on `K`.

## Done on 2026-12-09
1. The rebuild waits while a question is open (`AL` asks the level): one rebuild instead of two (`ae_start` in board.asm checks `ea_res = 2`).
2. Op 1 no longer reloads the paging tune (`sd_load` stays for the boot, op 6).
3. An area that uses the commands of another one (a `NAME.LST` only) no longer reads its `NAME.LST` twice: the existence probe is gone, the list is
   read once; no list means the compiled commands are dropped again (`ar_end = ai_t`) and it is not an area (or an empty one for `area NAME`).
   Result for `AL` of a new area: 75 -> 29 calls before the level prompt, 50 -> 44 for the last step.

## What is still read twice or needlessly
| read | why | cost |
|---|---|---|
| `SRC.MEN` again for every area with no `.MEN` of its own | the area is compiled from the commands of the area it was opened from (`ar_src`) | 6 calls per such area (every sub area of PFILES, GFILES, BOARDS) |
| `MAIN.MEN`, `GLOBAL.MEN` | the tables are one packed block, rebuilt from the start | 10 calls |
| every area's `.MEN` and `.LST` of areas that did not change | same | 6-9 calls per area |

## Plan (in order, each step is shippable)
1. **Free room in INIT.OVL** (3,551 of 3,584 bytes): move `cmd_load`, `ai_*`, `cl_stock`, `cl_read` into a new overlay `LISTS.OVL`, slot 42 (bank 64+;
   42-47 are free). The core's `pf_rebuild` calls LISTS directly (it is a plain overlay call from the core, so the "INIT may call no overlay" rule
   does not apply); the start-up chain (MENU op 27 -> INIT op 7) calls it the same way. INIT keeps the screens, PFiles, users file.
2. **Borrowed commands without a second read.** An area with no `.MEN` copies the compiled records of its source: remember for every area where its
   `.MEN` part of the table starts and ends (`ar_men0`, `ar_men1`, two bytes each, 8 areas = 32 bytes in the area tables), then `memcpy` them
   behind the new area (TITLE records hidden as `ai_hidt` does today). No DOS call; saves 6 per borrowing area.
3. **Rebuild from the changed area only.** Areas are registered in discovery order and `ar_par` is non-decreasing, so the table of every area below
   the changed one is still valid. The edit knows the area (`ar_nptr` of the node, `n_area`); the core passes it in a variable (`pf_from`).
   LISTS op "from k": `ar_cnt = k`, `ar_end = ar_tab[k]`, `ar_i = ar_par[k]`, continue the `_ai` loop. `ai_reg` already skips a name it has seen, so
   the siblings registered earlier are not read again. MAIN and GLOBAL are not read at all. A change in the first area still rebuilds everything
   behind it, a change in the last one reads one `.MEN` and one `.LST`.
   *Care:* a K that removes a child area shifts the indices of the areas after it (`n_area` of the callers: the existing "area is gone" loop in
   `pf_rebuild` handles an index beyond `ar_cnt`; callers inside a later area must go to the main prompt, as they do now).
4. **Only the list changed (the common case): patch in place.** The `.MEN` part of the area is unchanged; recompile only its `.LST` text (one read,
   plus its folder lists) into a scratch place, `memmove` the tail of the table (areas after it) by the size difference, add the difference to
   `ar_tab` of every later area (records hold no absolute pointers, to be verified in `cmd_compile`) and to `ar_end`. Needs steps 1-2. Cost: one file.
   If the list added or removed an `area` entry (a child area), fall back to step 3.
5. Not worth it: caching MAIN.MEN/GLOBAL.MEN text in the REU (steps 3-4 already skip them), a faster `scr_dyn` (the LOCAL then SYSTEM probe is the
   same for every file, but only a fraction of the cost).

## Tests
`area_mkdir_scenario`, the area editor scenarios (A, AL, AT, K, ML, X, AD, bases) and `profsim`/`twoboard` (two boards use separate tables: the
per-board `ctx_go` caches must be switched before a rebuild). Add a scenario that checks `dos_log` stays under a bound after an `AL` and a `K`.

## Open
- Steps 2-4 change table layout used by the core caches (`ctx_tab`): check which variables point into the area tables.
- Core headroom is 22 bytes: `pf_from` and the call into LISTS must fit (or the overlay reads the area from `n_area` of the node: no new core variable).
