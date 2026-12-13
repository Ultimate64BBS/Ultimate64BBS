# Palette standard (proposal, 2026-12-13)

**Status: migrated 2026-12-13** (the old names and letters are gone; the shades `+`/`-` are only names so far, `h` is `PRIMARY+`, no lookup is built). The roles follow MudBlazor's palette (https://mudblazor.com/customization/palette): a few
semantic roles, each with an optional Lighten and Darken shade, and three text roles. The board only has 16 colours, so a role is a colour
number (0-15); there is no alpha and no contrast-text pair.

## How the palette works today
`PALETTE.TXT` (the board's `LOCAL/PALETTE.TXT`, else `system/PALETTE.TXT`) has a section `[PALETTE]` (ANSI) and `[PALETTEP]` (PETSCII). A line is
`letter=colour name`, for example `h=6 PHEADER`: the letter is the slot (g-z, 20 slots, `pal_tab` in `src/mci.asm`), the number is the colour, the name is
a comment. A text uses the slot: `^Ych` sets the colour, `^Yzu` sets the background (bars; `^Yz0` back to black). 16 slots are used, `w x y z` are free.

## The new names (8 characters at most)
| Name | Long name | Meaning | Shades |
|---|---|---|---|
| `PRIMARY` | Primary | main accent: bars, headings | `PRIMARY+` `PRIMARY-` |
| `SECOND` | Secondary | second accent: places, path | `SECOND+` `SECOND-` |
| `THIRD` | Tertiary | third accent: key hints, menu numbers | `THIRD+` `THIRD-` |
| `INFO` | Info | notices, prompts | `INFO+` `INFO-` |
| `SUCCESS` | Success | done, added, saved (new) | `SUCCESS+` `SUCCESS-` |
| `WARNING` | Warning | careful, are you sure? (new) | `WARNING+` `WARNING-` |
| `ERROR` | Error | failed, not allowed | `ERROR+` `ERROR-` |
| `TEXT` | TextPrimary | labels, body text | none |
| `TEXT2` | TextSecondary | values, names, times, input | none |
| `DISABLED` | TextDisabled | dimmed, unavailable | none |
| `LINES` | Lines | colons, separators, borders | none |

12 slots. A shade has no slot of its own: it is worked out when a screen asks for it (ANSI: the normal or the bright colour; PETSCII: a small table of
the light pairs, red/light red, green/light green, blue/light blue, the three greys; a colour without a pair stays as it is).

## The table: old letter to new name
Uses are counted in the shipped texts under `system/` (2026-12-13); the core (`src/`) has no colour codes of its own. `z` uses are background codes.

| Old | Old name | Number | Uses | Proposed new name | Note |
|---|---|---|---|---|---|
| `k` | PKEY | 7 | 195 | `THIRD` | the key hints and the `1)` numbers of menus; the most used code |
| `t` | PTEXT | 6 | 146 | `TEXT` | labels and body text |
| `s` | PSEP | 5 | 119 | `LINES` | colons, separators |
| `i` | PINPUT | 7 | 116 | `TEXT2` | values, what the caller types |
| `r` | PERROR | 1 | 41 | `ERROR` | |
| `o` | PNOTICE | 6 | 39 | `INFO` | notices (merged with `q`) |
| `n` | PNAME | 6 | 32 | `TEXT2` | a person's name: could stay apart as `TEXT2+` |
| `h` | PHEADER | 6 | 19 | `PRIMARY+` | heading text, `Item n`; decided: one role for headings and the text on a bar |
| `p` | PPLACE | 3 | 11 | `SECOND` | the path in the prompt |
| `m` | PTIME | 5 | 10 | `TEXT2` | dates and times (decide: its own shade?) |
| `g` | PDIM | 8 | 10 | `DISABLED` | |
| `q` | PASK | 6 | 8 | `INFO` | prompts that ask (merged with `o`) |
| `l` | PHILITE | 7 | 4 | `TEXT2+` | a subject or a word that stands out |
| `u` | PBAR | 5 | 16 (z) | `PRIMARY` | the bar background (`^Yzu`) |
| `j` | PKEYBG | 0 | 0 | (dropped) | unused |
| `3 5 6 7` | literal numbers | | 29 | (to a role) | `^Yc3` 4, `^Yc5` 8, `^Yc6` 8, `^Yc7` 9: the old screens that name a colour, not a role |

Not in the old palette, new: `SUCCESS`, `WARNING` (and `DARK`, dropped 2026-12-13: no screen used it). They take slots `w`, `x`, `y`.

## Decisions (owner, 2026-12-13)
- **The host console is outside the board's theming** (`system/console/MODULE.TXT`, the status line with `^Yc3` .. `^Yc7`): its colours stay fixed, they are not converted to roles.
- **No host palette** (a palette of its own for the console): not needed, it would cost core bytes and a config file for a screen only the sysop sees.
- **Literal colours in the board's texts:** the `.TXT` files had only the `Main` and `Global` headings of the main menu (converted to `^Ych`, the header role, on 2026-12-13); `.ASC` files are not touched.
- Heading text and the text on a bar stay one role (`PRIMARY+`).
- **No legacy names after the migration:** nobody uses the board yet, so the old names (`PHEADER`, `PKEY`, ...) and the old letters are not kept as aliases. `PALETTE.TXT`, `[PALETTEP]`, every `^Yc`/`^Yz` code in `system/` and the docs move to the new names in one go (clean cut, like the layout migrations).

## Open questions for the owner
1. ~~`PHEADER` (`h`)~~ **Decided (owner, 2026-12-13): heading text and the text on a bar stay one role**, `PRIMARY+` (a lighter shade of the bar's colour).
   There is no separate contrast-text role.
2. `PNAME`, `PTIME`, `PINPUT` and `PHILITE` merge into `TEXT2`; should a name stand out (`TEXT2+`)?
3. Literal numbers in screens (`^Yc3`..`^Yc7`): convert to a role, or leave them (the sysop cannot restyle them)?
4. `THIRD` for key hints and menu numbers: as the most used code it decides how the whole board looks.

## Steps
1. Rename only: `PALETTE.TXT` and `[PALETTEP]` get the new names, the letters stay; no screen changes.
2. Merge: a script rewrites `^Yc<old>` to `^Yc<new>` in `system/` (checked by `scripts/chkmsg.py`), one old role at a time.
3. Add `SUCCESS`, `WARNING` in the free slots; the shades (`+`, `-`) are a core change in the code that reads the letter (core headroom: 23 bytes
   on 2026-12-13, so the lookup goes into an overlay or the MCI part that already holds the palette).

## Migration done (2026-12-13)
- Letters now: `u` PRIMARY, `h` PRIMARY+, `p` SECOND, `k` THIRD, `o` INFO, `v` SUCCESS, `w` WARNING, `r` ERROR, `t` TEXT, `g` DISABLED, `s` LINES; `x y z` free.
- Merged: `i n m l` -> `k` (THIRD), `q` (questions) -> `w` (WARNING, owner 2026-12-13). Every `^Yc`/`^Yz` code in `system/` and the GoldenTempleBBS repo was rewritten (174 codes in 7 files).
- `system/PALETTE.TXT`, `GOLDEN/PALETTE.txt` (card and repo), the manual table, `scripts/palnames.py`, `scripts/palettize.py` and the boardsim palette scenario follow the new names.

## Revised 2026-12-13 (owner: "break a few eggs")
From the owner's eyes the primary colour is the board's dominant text colour (cyan on stock, green on GOLDEN), not the bar. The roles were renamed in place; only `^Yzu` became `^Yzs` (35 uses):

| Letter | Now | Was | Stock | Used for |
|---|---|---|---|---|
| `t` | `PRIMARY` | TEXT | 6 cyan | prompts, labels, titles |
| `h` | `PRIMARY+` | PRIMARY+ | 6 cyan | headings, text on a bar |
| `s` | `SECOND` | LINES | 5 magenta | bar background (`^Yzs`), colons, `?`, separators |
| `p` | `THIRD` | SECOND | 3 yellow | places |
| `k` | `TEXT` | THIRD | 7 white | keys, numbers, values, names, input |
| `o` `v` `w` `r` `g` | `INFO` `SUCCESS` `WARNING` `ERROR` `DISABLED` | same | | status and greyed |

`u` (the old bar role), `j` (DARK, dropped) are free. Not yet done: the grid on the main menu still has literal colours in `src/ovl_grid.asm` (key `a`, label `e`, under construction `8`).

`PRIMARY+` (`h`) was dropped 2026-12-13: its 49 uses (headings, text on a bar, highlighted names in prompts) moved to `PRIMARY` (`t`). Free letters: `h j u x y z`. The `+`/`-` shades are no longer planned for a slot of their own.

## Letters g-o in list order (2026-12-13)
The codes were reordered so the roles run `g` to `o` in the order of the list: `g` PRIMARY, `h` SECOND, `i` THIRD, `j` TEXT, `k` INFO, `l` SUCCESS, `m` WARNING, `n` ERROR, `o` DISABLED. `p` to `z` are free. A bar background is `^Yzh`. 1,099 codes in `system/` and the GoldenTempleBBS repo were rewritten (and the same files on the card); the Help prompt in `ovl_menu.asm` too.

`p` UNKNOWN (new, 7 white on stock and GOLDEN): the "Unknown command" screen; a mistyped command is not an error. `q` to `z` are free.

`q` PROMPT (new, 6 cyan on stock): every question and prompt (the prompt text before its colon, and the questions that were on `WARNING`). `WARNING` has no stock use now. `r` to `z` are free.

## Sixteen roles (2026-12-13, state at the end of the day)

`r` PLACE (the place in the prompt) and the bright shades `s` PRIMARY+, `t` SECOND+, `u` THIRD+, `v` TEXT+ were added; they are letters of their own, not a
lookup of `+`/`-` (the earlier plan for shades was dropped, and the plan above for a `+`/`-` lookup is not built). `w` to `z` are free.

| Letter | Role | Stock | Golden Temple |
|---|---|---|---|
| `g` | PRIMARY | 6 | 6 |
| `h` | SECOND | 5 | 2 |
| `i` | THIRD | 3 | 3 |
| `j` | TEXT | 7 | 7 |
| `k` `l` `m` `n` `o` | INFO SUCCESS WARNING ERROR DISABLED | 6 2 3 1 8 | same |
| `p` `q` | UNKNOWN PROMPT | 7 6 | same |
| `r` | PLACE | 6 | b |
| `s` | PRIMARY+ | e | e |
| `t` | SECOND+ | d | a |
| `u` | THIRD+ | b | b |
| `v` | TEXT+ | f | f |

Stock uses: banner text on the bars is TEXT+ (`^Ycv^Yzh`), grid keys SECOND (Golden: SECOND+), grid labels PRIMARY (Golden: PRIMARY+), the prompt path PLACE.
Only SECOND, SECOND+ and PLACE differ between stock and the Golden Temple. The area prompt has no brackets on stock (`Boards/General: `); Golden brackets it (`[Boards/General]: `) in its own `MAIN/MODULE.TXT`.
