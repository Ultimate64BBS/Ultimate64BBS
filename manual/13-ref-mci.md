# Reference: screen codes (MCI)

Screens and the sections of `MODULE.TXT` are plain text with embedded **MCI** commands, in the style of C-Net. In the
files the commands are the real control characters **`^Y`** (Ctrl-Y, byte `$19`) and **`^Q`** (Ctrl-Q, byte `$11`); the
shipped files are written that way.

Control characters are awkward to type, so a `MODULE.TXT` section also accepts a stand-in: the **backslash** (byte `$5C`)
for `^Y` and **`{`** for `^Q` (`\c6` is cyan, `{v1}` prints variable 1). Write `\\` or `{{` for the characters
themselves. This manual writes codes with the backslash, but remember what the characters are: on a Commodore 64 the
backslash key shows the British pound sign (£), on an Amiga or PC it is `\`; it is the same byte, `$5C`. The
screen files (`.ANS`, `.ASC` and the like) accept only the real control characters.

| Form | Meaning |
| --- | --- |
| `^Y` *letter* *argument* | a command with one argument character (`^Yc6`) |
| `^Q` *letter* *number* … `}` | a command with a number and more (`^Qv117}`) |

## Display

| Code | Meaning |
| --- | --- |
| `^Yn`*n* | *n* new lines |
| `^Yc`*n* | text colour, 0-7 normal, 8-15 bright (hex digits `0-9 a-f`), or a palette role letter `g` to `z` (`\cg` is PRIMARY: see *Customising*) |
| `^Yz`*n* | background colour (ANSI), the same values as `c`; on PETSCII a non-zero value is reverse |
| `^Yq1` | cancel every mode (colour, reverse, underline, bold); `^Yq0` also sets cyan |
| `^Yr`*n*, `^Yu`*n*, `^Yo`*n* | reverse, underline (ANSI), bold (ANSI) on or off |
| `^Yf`*n* | 0 home, 1 home and clear, 2 forget the column |
| `^Yh`*n*, `^Yb`*n* | backspaces, bells |
| `^Y:`*n* | indent for wrapped lines (0 off, 1 default, 2 here) |
| `^Y.`*n* | tab to column *n* of the line |
| `^Yk`*x* | "kolorific": each following character in the next colour of the C64 palette; `k0` off |
| `^Yp`*n* | direction characters are printed: 1 right, 2 up, 3 down, 4 left (ANSI) |
| `^Y^`, `^Y!`, `^Y>`, `^Y<` | cursor up, down, right, left |
| `^Y@`*n* | environment flags (1 print codes without interpreting, 2 no word wrap, 8 no privileged codes, 64 raw) |

The colours: 0 black, 1 red, 2 green, 3 yellow, 4 blue, 5 magenta, 6 cyan, 7 white (bright 8-15). PETSCII callers get
the same numbers mapped to the C64 palette.

## Interaction and flow

| Code | Meaning |
| --- | --- |
| `^Y?`*n* | wait for yes or no; *n* is the default for Enter; the answer goes in variable 70 |
| `^Yg`*n* | wait for a key; it goes into string register 70+*n* |
| `^Yw`*n* | wait *n* seconds |
| `^Yd`*n* | wait *n* sixtieths of a second (1-255) |
| `^Qt`*n* *m* `}` | compare variable *n* with a literal (`#text`) or another variable |
| `^Qj`*c* *n* `}` | jump to label *n* if the last comparison matches condition *c*: `A` always, `E` equal, `N` not equal, `G` greater, `L` less |
| `^Q`*n*`}` | a bare number is a label |
| `^Q#0 NAME}` | run the P-File `NAME`, then the screen goes on |
| `^Q#1 NAME}` | run the board command `NAME`, then the screen goes on. Only `LC` (the last callers) so far |
| `^Q*`*n* *file*`}` | show a file below the board's folder, then the screen goes on |

## Variables (`^Qv`*n*`}`)

| Variable | Contents |
| --- | --- |
| `v1` | the caller's handle (as used in the goodbye screen) |
| `v2` | the caller's real name (the first 16 characters) |
| `v11` | the caller's account number |
| `v48`, `v49` | the number of the area the caller is in, and the board's name |
| `v110` | on the New account screen (`NEWUSER.ASC`): the board's BBS name (`NAME=` of its `BBS.CFG`); in the conference v109 and v110 are a room's entry and exit message |
| `v81` | the number of the item the caller is on |
| `v60`-`v69` | numeric registers, `v70`-`v74` string registers (per caller) |
| `v90`-`v95` | status-screen numbers: calls, link drops, last and longest disk read, nodes, build number |
| `v100`-`v103` | state of nodes 1-4; `v104` date and time; `v105` date; `v106` time (in a prompt: the caller's own time, see `EP`) |
| `v108`-`v112` | name of the caller on ports 0-4; `v113`-`v117` logon time; `v118`-`v122` module |
| `v130`-`v189` | the twenty rows of the user list, each in three parts: number `v130`-`v149`, handle `v150`-`v169`, level and calls `v170`-`v189`; `v90`/`v91` are the page and page count there |

Not every variable is meaningful on every screen: the status variables are filled for the console's status screen, the
list variables for the screen that lists them.

## Which codes to use

There is no standard set: use the codes for what you want to display.

| To... | Use |
| --- | --- |
| colour text | `c` (and `z` for a background bar behind a heading) |
| start a new line or leave a blank one | `n` |
| clear the screen | `f1` |
| line columns up in a table | `.` (tab) or the `^Q.n}` width form |
| keep wrapped lines tidy | `:` (indent) |
| make an effect | `r`, `u`, `o`, or `k` for rainbow text |
| ask a question or wait | `?`, `g`, `w`, `d` |
| show data | `v` variables |
| branch on an answer | `t` then `j`, with numbered labels |
| start a game or show another file | `#` and `*` |

## A worked example

```
\c6Password\c5: \c7
```

prints "Password" in cyan, a magenta colon, then switches to white for what the caller types.
