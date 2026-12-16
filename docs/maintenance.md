# Nightly maintenance (MAINT.OVL)

Scripts (`scripts/`) that are not part of the build: `mkmanual.py` builds the sysop manual (`manual/*.md`) into one PDF; `modtool.py` keeps `MODULE.TXT` files diff friendly (`fmt`) and strips a board's sections that equal the shipped ones (`dedupe`); `bbslist_import.py` makes the BBS list data from the Telnet BBS Guide text; `mkpak.py` packs the files for the installer; `mkudart.py` writes the art of the UD Boards area; `sid2seq.py` turns a SID file into the register stream the board plays while it pages the sysop.

Like C-Net's auto-maintenance, the board cleans up by itself once a day. It deletes
the old daily log files (`BOARD/LOG/YYYYMMDD.TXT`), and since 2026-12-12 the same run starts the FidoNet importer (`FTNIN.OVL`, see `message-ranges.md`: MAINT leaves `ovl_op` 12 and the core runs it, quiet). Nobody is sent away and sign-ins are not blocked: deleting
a few files takes a moment.

- **When:** the board reads the Ultimate's clock about once a second. At the start of each minute `clock_tick`
  (board.asm) calls MAINT.OVL (slot 12, op 1). At the set hour, on a new day of the month, it starts. A restart
  during that hour runs it once more, which does no harm.
- **How:** ten files are deleted per minute (`MT_MAX`); `mt_more` stays set until a minute finds nothing old, so a
  large backlog is cleared over a few minutes. Only the first page of the folder listing is looked at per slice.
  Only names of the form `YYYYMMDD.TXT` (20yy) are touched; everything else in the folder stays.
- **Settings:** `BOARD/MAINT.CFG`, read every minute (a missing file means the defaults):

  ```
  HOUR=4          the hour (0-23) the run starts, default 4
  LOGDAYS=30      files older than this many days are deleted, default 30, at least 7
  ```
- **Sysop command:** `NIGHT` (the C-Net name; the first name MAINT was dropped 2026-12-07), level 3, runs it now. The log gets the line `MAINT OLD LOGS DELETED`
  when files were deleted.
- **Not done (on purpose):** mail, users and messages are never deleted (no purge of echo bases yet). More jobs (and a hook for PFiles) can be
  added later. MAINT.OVL is 1,375 bytes (2026-12-13); it also loads the palette (op 11), and the boards' start-up work moved to BOARDRT.OVL and SYSUI.OVL.
- **Tests:** `python3 tests/maintsim.py`.

- **Several boards (2026-12-07):** the maintenance reads and deletes in the board that is in the core when the tick runs (`MAINT.CFG` and `LOG/` of that board; the program still calls the board folder `LOCAL` internally). It is **not yet run for every board**: an open item (decisions.md, backlog.md).
