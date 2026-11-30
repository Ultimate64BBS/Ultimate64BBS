# Folder layout

Everything below the board's folder (`/FLASH/U64BBS` by default, set in setup) is split by **who owns it**, so
an upgrade replaces what is shipped and never touches what is yours. Inside each owner, every feature is a
**module** with its own folder.

```
U64BBS/
  SYSTEM/          shipped. An upgrade replaces this folder.
    OVERLAYS/*.OVL   the board's own code (overlays), made for one build of the board
    MODULES/
      MAIN/ LOGON/ LOGOFF/ CONSOLE/ TERMTYPE/    the default screens and menus of each module
      PFILES/PFADM/                              PFiles that ship with the board (the area editor)
  LOCAL/           yours. Never shipped, never overwritten. Back up this folder.
    OVERLAYS/*.OVL   your own overlay, if you have one (see below)
    MODULES/
      MAIN/ LOGON/ ...  your versions of screens and menus, and the lists the area commands write
      PFILES/MINES/     the PFiles you installed: NAME.PF and PFILE.INF
    DATA/            written by the board: USERS.SEQ (the accounts), STORE/<NAME>.BIN (a PFile's saved
                       records), LOG/YYYYMMDD.TXT (the daily log)
```

Words: an **overlay** is board code tied to one build (`.OVL`); a **PFile** is a program that runs on the board
through its API (`.PF`), shipped or installed by you; a **module** is a feature with a folder of its own (screens,
menus, PFiles). New features (G-files, mail, the user list) become new modules next to the existing ones.

## One rule

A file is looked up in `LOCAL/MODULES/<module>/` first and then in `SYSTEM/MODULES/<module>/`. The first one found
is used. PFiles follow the same rule (`LOCAL/MODULES/PFILES/NAME`, then `SYSTEM/MODULES/PFILES/NAME`). So:

- To change a shipped screen or menu, copy it from `SYSTEM/MODULES/<module>` into the same module of `LOCAL` and
  edit the copy.
- To add to a shipped one without copying it all: `LOCAL/MODULES/<module>/LOCAL.ASC` holds sections that replace
  the `[NAME]` sections of `CACHED.ASC` (or add new ones), and `LOCAL/MODULES/MAIN/NAME.LOC` holds command lines
  that win over those of `NAME.MEN` (see [design.md](design.md)).
- The lists `NAME.LST` (the entries of an area) belong to you: the area commands (`A`, `AL`, `AT`, `K`, `ML`,
  `X`) write them to `LOCAL/MODULES/MAIN/`. None ship: a new board starts with empty areas, and the first `A`
  creates the list.

Overlays follow the rule too: `LOCAL/OVERLAYS/REG.OVL` replaces `SYSTEM/OVERLAYS/REG.OVL`. An overlay is made for one build of the
board, so one in `LOCAL` that is not for the running build is skipped (the board says so on the console and in the
log) and the shipped one is used. Replace the overlays together with `U64BBS.PRG`.

## Upgrading and backing up

- **Upgrade:** replace `U64BBS.PRG` and `SYSTEM/`. Nothing else changes; `LOCAL/` is not in a release.
- **Back up:** copy `LOCAL/` and `/FLASH/CONFIG/U64BBSCFG.SEQ`. That is all the site's own data.
- **Share a PFile:** zip its `LOCAL/MODULES/PFILES/NAME/` folder. Its saved records are in
  `LOCAL/DATA/STORE/NAME.BIN`, which stays with your board.
