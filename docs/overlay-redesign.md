# Overlay redesign (design notes, 2026-12-10)

> **Status (2026-12-16, audit):** idea A (`ovl_far`) was tried and dropped 2026-12-10 (`decisions.md`); idea B is not started. The numbers are history, and the files are `NN-NAME.OVL` now (`overlay.md`).


Status: **design only, nothing built.** Written because overlays are the wall every feature and every performance fix runs into.

## What hurts today

- One window (`$E000-$EDFF`, 3,584 bytes), one overlay at a time. An overlay cannot call another and get control back: it can only
  jump or chain (`ov_chain`, run after the first returns). Anything shared is compiled into every overlay that needs it
  (`mslib.asm` is in five message overlays).
- Nine overlays are within 10 bytes of the limit (INIT 3,584, REG 3,579, AREAED2 / MAIL / MSGS3 3,578, AREAED / MSGS5 3,575). A fix
  that needs 40 bytes (a cache, a flag) has nowhere to go.
- The core has 16 free bytes, so the answer cannot be "put it in the core".
- 64 KB of RAM is full (`docs/memory-map.md`), the REU is 16 MB and nearly empty. The scarce thing is address space, not storage.

## Idea A: far calls that return (the key change)

An overlay is an image of code **and its own data**, copied from the REU; nothing is written back. So the window can be saved and
restored like a stack frame:

```
ovl_far: A = slot, Y = entry number (a jump table at the start of the overlay)
  1. stash the window (ovl_llo/lhi bytes) to the REU stack, at (depth * 4 KB), depth += 1;  remember the slot (ovl_cur) in a byte stack
  2. ovl_ensure(slot)  (fetch the callee from the REU: about 4 ms)
  3. jsr the entry, registers in and out as the caller left them (A, X, Y, C are passed through)
  4. depth -= 1; fetch the stashed window back (about 4 ms); ovl_cur = the caller's slot; rts
```

- Cost: two DMAs, about 8 ms per far call (not measured). Fine for anything that is not inside a per-record loop.
- The callee cannot change the caller's variables (they are in the stashed image), which is a feature.
- The state page (`ED_ST`, `$EE00`) and the scratch pages are not part of the image, so they pass data both ways as they do now.
- Limits: depth (say 4, which is 16 KB of REU), and the callee must not use `ov_chain` / `ovl_op` in a way the caller still needs
  (the caller sets them again after the return).
- Core cost: about 40-60 bytes (`ovl_far`, a depth counter, a slot stack). The bytes have to come from somewhere: more dead
  code (`sc_cwdok` gave 60) or moving rarely used core routines into an overlay that is called far.

## Idea B: library overlays (what A buys)

- **`MSGLIB`**: `mslib.asm` once, in a slot of its own. MSGS, MSGS2, MSGS3, MSGS4 and MSGS5 call it far (`rec_get`, `inf_get`, `ptr_*`) and
  drop their copies. Each of the five gets that space back (the size of mslib, to measure: about 2 KB each). The per-record loops (message
  list, thread walk) keep a private copy of the hot routine (8 ms per call would be too slow there): the library is for the cold paths.
- **`FILELIB`**: the path building and directory listing code that PFile services, AREAED, AREAED2 and INIT each carry now.
- **`MENULIB`**: section lookup with an index (the biggest performance finding: `?` and menu building scan 3-9 KB per command).

## Idea C: a second, resident window (needs RAM)

SHA-256 is the only resident overlay (2.3 KB at `$F000`). If it ran from the window like the rest (called far, A above), `$F000-$F9FF`
could hold a second window (an overlay of about 2.3 KB, always loaded: for example the library of B, so it needs no 8 ms swap).
Risk: `ur_hash` in the core calls it directly today; it would become a far call (a password check, once per logon, so the cost does not matter).

## Idea D: split an overlay's code from its data

An image today is code plus its initial variables, all copied every call. Variables that only live for one call could be
placed in a scratch page (not in the image) so the image is smaller and the stash/fetch of A is cheaper; this is mostly a
tidying step that frees tens of bytes per overlay.

## Idea E: demand-paged cold code

Many overlays are mostly cold (error messages, sysop-only paths, rarely used commands). With A, a hot overlay can hand a cold
path to a "cold" overlay with a far call and keep its window free for the hot loop. Example: AREAED2 (area editor, sysop only) split into the
add/edit path and the listing path.

## Idea F: compress the images in the REU

LZ4 exists in the tree (`tests/lz4sim.py`). 1 MHz decompression of 4 KB takes about tens of milliseconds (not measured), against about 4 ms for a DMA fetch, so it only
makes sense for images that are rarely called. It would let a window hold more than 3,584 *compressed* bytes only if the window itself grew, so
this is worth little by itself.

## Not doing

- Banking RAM under `$D000-$DFFF` for code: the UCI registers (`$DF1C`) are in the I/O area, so the I/O must stay mapped in.
- A bigger window: everything above and below it is used (`$A000` console, `$F000` SHA, `$F91A+` buffers).

## Proposed order

1. **Free the bytes for A** (about 50 in the core): audit the core for dead code and rarely used routines.
2. **Build `ovl_far`** and test it on one case: move `inf_get` / `ptr_get` / `ptr_put` of the message overlays into `MSGLIB` (cold
   paths only). Measure the swap time with the jiffy clock.
3. **Move the rest of `mslib`** and give the five overlays their space back.
4. **Use the space**: read pointer cache, `BASE.INF` cache, WHO banner cache, the menu section index, a file cache for PFile art, log batching:
   the performance items that were blocked by overlay space (`docs/` and the audit notes of 2026-12-10).
5. Idea C (a resident window) only if a library has to be hot.

## Open questions

- What is the real cost of a far call on the board (DMA 4 KB, `ovl_ensure` checks)? Measure before moving anything hot.
- Is `ovl_ensure`'s header check (build number) needed on a restore? (No: the image was ours a moment ago.)
- Does anything keep a pointer into the window across a chain (`ov_chain`)? Each of those paths needs checking before it can use A.

## What was found building `ovl_far` (2026-12-10)

- `ovl_far` (a far call that returns, with a REU stack, 65 core bytes) was built and then removed: nothing used it yet and the core bytes were worth more. The core change that stayed is `ovl_hdrok`, one header check shared by `ovl_ensure` and `sha_load` (core headroom 16 to 66).
- **Moving `mslib` into a library overlay needs its variables moved first.** `mslib` is included by five overlays, and each has its own copy of the variables it uses (`cs`, `cm`, `pl`, `tgt`, ...). Image variables are not written back to the REU, so a library overlay would not keep them between calls, and its callers would not see the library's writes. They have to live in shared memory (the state page `ED_ST = $EE00` or the core) before any routine can move.
- The state page and the window are both lost on a swap: a stashed copy must cover `$E000-$EDFF` only, never `$EE00`.

