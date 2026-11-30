# Overlays

The board's resident core has to stay small (see [memory-map.md](memory-map.md)), so a module that is not
needed all the time is an **overlay**: a file in `MODULES/` (next to `SYSTEXT/`, in the board's folder) that
runs in a fixed window of RAM.

## How it works

- The window is `$E000-$EFFF` (4 KB of the RAM under the KERNAL ROM). `src/ovl_<name>.asm` is assembled for
  `$E000` by `scripts/ovl.py`, which `build.sh` runs after the core. Output: `build/<core>.<name>.ovl`.
- Header: `"OV"`, the core build number (word), then `jmp entry`. `ovl_call` (A = slot) loads the overlay into
  the window and calls the entry; the entry's carry comes back.
- First use reads the file from `MODULES/` (the slot's name is in `ovl_names`); once the REU is known the
  image is also stashed in REU bank 15 (slot *n* at offset *n* x `$1000`). Later calls fetch from the REU:
  about 1 ms per KB, no disk access. F5 (reload) forgets what was loaded.
- The overlay uses the core's variables and routines **by name**: `scripts/ovl.py` turns the core's label
  file into `build/core-<name>.inc`. An overlay is therefore only good for the build it was made with. The
  loader compares the build number and refuses any other (message "Module missing or not for this build").
  The release carries the core and its overlays together.

## Rules for an overlay

- Under 4096 bytes (the build fails otherwise). Put the entry in the header's `jmp`.
- Run to completion like any module: no waiting for another node.
- It may use the same zero page and buffers as the core code that calls it, but must not load another
  overlay (there is one window).
- Do not read an overlay from disk while a screen or another disk read is in progress: the file system has
  one open file. So the board reads every overlay into the REU at start and on F5 (`ovl_preload`); an overlay
  that callers need (SHA) is required, and the board stops with a message when it is missing.
  A read that fails at start is tried once more. After the preload `ovl_nodisk` is set: the USERS overlay is
  then never read from disk inside a caller's command. If it is not in the REU, UL and EA show the caller
  "Not available right now." and the prompt returns; F5 (or a restart) loads it again.
- An overlay must not call another overlay (one window). Put what belongs together into one overlay.

## Slots

| Slot | File | Entry | Contents |
| --- | --- | --- | --- |
| 0 | `SETUP.OVL` | `OVL_SETUP` | the console setup menu: C=0 saved, C=1 left without saving (`ovl_setup.asm`: setup menu, save, idle check) |
| 1 | `SHA.OVL` | `OVL_SHA` | SHA-256 of `sh_in`, `sh_n` bytes into `sh_out` (`ovl_sha.asm` includes `sha256.asm`; the variables stay in the core, `sha256vars.asm`). The board does not start without it |
| 2 | `USERS.OVL` | `OVL_USERS` | the sysop tools, chosen by `ovl_op`: 0 `ul_list` (one page of the user list for the `ULIST` screen: `UL`, `UL 2`; ten users per page into v108-v118), 2 `ea_show` (EA n: names the account in v108/v109, or leaves a message in v108 and `ea_res`=1), 3 `ea_apply2` (sets the level typed at "New level", saves the account). Missing: the command says so and nothing else happens |

Adding one: write `src/ovl_<name>.asm` (start it like `ovl_setup.asm`), add its name to `ovl_names` and a
`OVL_<NAME>` slot number in `src/ovl.asm`, and a line in `build.sh` and `scripts/release.py`.
