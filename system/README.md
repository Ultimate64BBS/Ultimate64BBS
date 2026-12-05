# Systext files

Plain text screens that the board reads from the C64U's drive at start-up and
runs with the MCI interpreter (src/mci.asm). Edit them with any text editor
that keeps control bytes (^Y = 0x19, ^Q = 0x11 and `}` end), restart the board
and the change shows. No assembler needed.

Copy the `modules` folder to `SYSTEM/MODULES` in the folder the board is started from. Your own versions of these files go in `LOCAL/MODULES` (see ../docs/layout.md).

The module folders are `console`, `editor`, `logoff`, `logon`, `main`, `newuser`, `pfiles` and `termtype`. `console`, `logoff`, `main`, `newuser` and `termtype` hold a `MODULE.TXT`: one file
with every screen of that module that should stay in memory. A screen starts at a
line `[NAME]` (capitals/digits, up to 9) and runs to the next marker or the end.
The bundles are read once at start-up (and by F5). Cached screens may wait for
keys, so interactive ones belong here.

Any other screen is read from disk as `NAME.ASC` every time it is needed and runs
straight to its end (it cannot wait for a key). Edits show at once, no reload.

Overrides, read from disk and sent raw (no MCI): ANSI callers `NAME.ANS`;
PETSCII callers `NAME.P80` (80 columns only) then `NAME.P40`.

| screen | where | shown |
| --- | --- | --- |
| main/MAIN.* or [MAIN] | optional | when the caller arrives at the main menu or comes back to it from a PFile or an area, before the prompt (after the logon; not after an empty line or a command such as WHO or `?`) |
| main/MODULE.TXT [MAINMENU] | cached | the main menu commands (`?`), then the question about the global commands |
| main/MODULE.TXT [PROMPT] | cached | the command prompt |
| main/MODULE.TXT [UNKNOWN] | cached | any other key |
| logoff/MODULE.TXT [BYE] | cached | for Q, then the call is hung up |
| console/MODULE.TXT [STATUS] | cached | the status screen on the C64's own screen (40 columns, PETSCII) |
| logon/WELCOME.ASC | disk | after every logon (the greeting; then the prompt) |
| termtype/MODULE.TXT [ANSI] | cached | the ANSI probe was answered |
| termtype/MODULE.TXT [ASCII] | cached | Backspace shows ASCII (before the 40/80 question) |
| termtype/MODULE.TXT [CGFX] | cached | Backspace shows Commodore graphics |
| newuser/MODULE.TXT, NEWUSER.ASC | cached, disk | what a caller sees at New: the handle, password and security question prompts, the review |
| editor/HELP.TXT | disk | the line editor's help |
| main/MAIN.MEN, GLOBAL.MEN, pfiles/PFILES.MEN | disk | the command lists (see ../docs/areas.md and ../docs/local.md); `pfiles/PFADM/` is the area editor PFile (`PFADM.PF`, `PFILE.INF`) |

A missing detection screen is skipped silently.

Variables: v1 handle, v2 real name (the first 16 characters of the real name in his profile; his handle until he sets one), v11 account number, v48 subboard number,
v49 subboard name, v81 item number.

Status screen variables (only meaningful in [STATUS]): v90 calls, v91 link drops,
v92 last disk read (jiffies), v93 longest disk read, v94 nodes, v95 build number;
v100-v103 state of node 1-4 (Down, Ready, Call, padded to 8), v104 date and time,
v105 date, v106 time, v107 "callers online" message (empty unless setup or reload
was refused). The status screen is drawn again whenever something on it changes
and once a second for the clock. Use `^Q.n}` to tab to column n for a right border
(the screen is 40 columns: keep lines to 38). Without a `console` module the board
shows its built-in status screen.

Console keys: F1 status screen on/off, F2 watch a caller (see the main README), F3 setup, F5 reload the systext screens,
F6 sysop Avail or Away, F7 local logon (asks for a handle like a telnet caller), F8 local logon as the sysop (no questions), RUN/STOP + RESTORE quits (RUN/STOP alone ends a local call).

Layout on the drive: `SYSTEM/MODULES/<module>/<file>`. The drive does not accept
a path inside a file name, so the board changes folder with `CD//`, `CD:SYSTEM` and `CD:<module>`, reads that module's files, and goes back to the
root. 

The files here are the sysop's to change: edit them in place. Better: put your own versions in `LOCAL/MODULES/<module>/` (they win, section by
section for a `MODULE.TXT`), so a new release can replace `SYSTEM` without touching them.

## Writing MODULE.TXT in plain text

A `MODULE.TXT` can be edited in any text editor as plain ASCII. Besides the control codes (`^Y` and `^Q`, which
are hard to type) its sections accept the same commands in printable form:

- `\` + a command letter + one character is `^Y c a`: `\c6` colour 6, `\n1` a new line, `\k1` kolorific, `\w2` wait 2 seconds.
- `{` ... `}` is `^Q ... }`: `{c6}`, `{n1}`.
- `\\` prints a backslash and `{{` prints a brace.

This applies to the sections of `MODULE.TXT` files. Any other screen file (`LOGON.ASC`, area files, the
`.ANS`/`.P40`/`.P80` overrides such as `WELCOME.ANS`) can opt in by starting with `\+` and one more character
(a space is usual): `\+ ` is read as the marker and the rest of the file as the text form. A file without the marker is
read as before, where `\` and `{` are ordinary characters (real art may contain them). Text a PFile hands to `api_mci`
always is. The control codes still work everywhere.
