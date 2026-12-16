## Ultimate64 BBS 0.6.1

A small release: the zip no longer carries a BBS list.

### Changed
- **The shipped BBS list is gone.** 0.6.0 included `SYSTEM/BBSLIST/BBSLIST.LST` (a seed list of Commodore and Amiga boards) by mistake: it is The Golden Temple's own data, not part of the product. The `L` / `BBSLIST` command works as before on the board's own list (`PROF/BBSLIST.LST`, which callers add to and the sysop edits); with no list it starts empty. The import script `scripts/bbslist_import.py` moved out of this repository too.
- The manual and `docs/bbslist-plan.md` say where the list lives.

### Upgrading from 0.6.0
- Replace `U64BBS.PRG` and `SYSTEM` as usual (delete `SYSTEM/OVERLAYS` first). Delete `SYSTEM/BBSLIST/` if you do not want the seed entries; nothing else changes, so the program and the overlays are the 0.6.0 ones.

The manual is `U64BBS-0.6.1-manual.pdf`; checksums are in `SHA256SUMS.txt`.
