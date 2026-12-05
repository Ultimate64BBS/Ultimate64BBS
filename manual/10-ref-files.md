# Reference: files and folders

Everything lives under the board's folder (`/FLASH/U64BBS` by default; setup item BBS folder). The settings file is outside it.

```
/FLASH/CONFIG/U64BBSCFG.SEQ      the settings (setup menu, F3); plain text, KEY=value
/FLASH/U64BBS.PRG                the board
/FLASH/U64BBS/
  SYSTEM/                        shipped: an upgrade replaces this folder; never edit it
    OVERLAYS/*.OVL               the board's own code, made for one build
    MODULES/<MODULE>/            the stock screens, menus and MODULE.TXT of each module
  LOCAL/                         yours: never in a release, never overwritten (back it up)
    OVERLAYS/*.OVL               your own overlays, if any (only used when made for this build)
    MODULES/<MODULE>/            your versions of screens, menus and MODULE.TXT; the lists the area commands write
    MODULES/PFILES/<NAME>/       the P-Files you installed
    DATA/                        written by the board
      USERS.SEQ                  the accounts
      USERS/<NNN>/               one folder per account: PROFILE.TXT, SECQ.SEQ, MAIL/
      PFILES/<NAME>/<NAME>.BIN   a P-File's saved records
      SOUNDS/PAGE/PAGE.SEQ       the paging tune
      LOG/YYYYMMDD.TXT           the daily log
      MAINT.CFG                  nightly maintenance settings (optional, made by you)
```

## Modules

| Module | Holds |
| --- | --- |
| `MAIN` | `MODULE.TXT` (menus, prompts, lists, mail, chat, the editor), `MAIN.MEN`, `GLOBAL.MEN`, `MAIN.<ext>` (shown on arriving at the main menu) |
| `LOGON` | `LOGON.<ext>` (before the handle prompt), `WELCOME.<ext>` (after a logon) |
| `NEWUSER` | `MODULE.TXT` (sign-up and the security question), `NEWUSER.<ext>` (banner shown after a caller types `NEW`) |
| `LOGOFF`, `CONSOLE`, `TERMTYPE` | `MODULE.TXT` each (goodbye text, console messages, terminal detection notices) |
| `EDITOR` | `HELP.TXT`, the editor's help |
| `PFILES` | `PFILES.MEN` (the P-Files area), the installed P-Files; `PFADM` is the area editor |

`<ext>` is `ASC` (all callers), `ANS` (ANSI), `P80` and `P40` (PETSCII at 80 and 40 columns); the more specific file wins.

## Overlays

The board keeps its rarely used code in overlay files in `SYSTEM/OVERLAYS` (`SETUP`, `SHA`, `USERS`, `INIT`, `REG`, `TALK`, `ED`,
`MAIL`, `ED2`, `ED3`, `ED4`, `CC`, `MAINT`, `MENU`, `SOUND`). Always install `U64BBS.PRG` and all overlays from the same release.

## Settings file keys

| Key | Meaning |
| --- | --- |
| `NAME` | BBS name |
| `HOST` | relay host |
| `PORT` | relay port |
| `BBSDIR` | the board's folder |
| `LOCAL` | `Y`, `N` or `P` (see *Customising*) |

## Account files

`PROFILE.TXT` has four lines: where the caller is from, their banner, their real name, their email. `SECQ.SEQ` holds the
security question and the salted hash of the answer; delete it and the account has no question. Deleting an account with
`EA` removes its folder's files; the account number is never reused.
