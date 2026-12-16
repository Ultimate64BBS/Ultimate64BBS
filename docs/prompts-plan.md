# Plan: PROMPTS.OVL, one place for the prompts that have a default (draft, not built)

> **Status (2026-12-16, audit):** draft, not built (there is no PROMPTS.OVL).


Written 2026-12-04, after the owner asked for edit-in-place (no `-` to clear) and said the other prompts would be
`n/Y`, `y/N`, `No` and `Yes`.

## Prompt kinds

| Kind | Shows | Keys | Result |
|---|---|---|---|
| Text with a default | the default text after the colon, in the line, editable | Backspace edits, Enter ends | unchanged / changed / emptied |
| Yes/no, default yes | `(Y/n)` or the word `Yes` | Y, N, Enter = Yes | yes / no |
| Yes/no, default no | `(y/N)` or the word `No` | Y, N, Enter = No | yes / no |

So there are two yes/no prompts, told apart by their default; `Yes` is another way to show the default-yes one and `No`
the default-no one (the owner's correction, 2026-12-04: the word and the letters mean the same thing). Which way it is
shown is part of the prompt's text in `MODULE.TXT`, not a different prompt.

The answer is echoed as the word (`Yes`, `No`) as `ky_say_yes` / `ky_say_no` do today. Every wording and colour is a
section of `MODULE.TXT` (BOARD first), so the sysop can change it.

## Rules (proposed)

- An emptied text prompt means "remove it" (a security question, a banner). No `-` any more.
- Enter on text that was not changed keeps it and changes nothing.
- The prompt names its answer type; the overlay does the echo, the default and the ignoring of stray keys (a telnet LF after CR is dropped, as `rg_key` does).

## Who uses it first

- `SQ` and the EU question (text with a default): the case that started this.
- The Y/N questions that live in REG.OVL (`rg_key`: review, offer of a security question) and in USERS.OVL (`Delete ... (y/N)`).
- Later: EU fields (name, from, email, banner), EA handle, the `y/N` questions in the core and other overlays where bytes can be saved.

## Size

REG.OVL is at 3,557 of 3,584 bytes (2026-12-04), so the prompt code has to leave it: a new overlay in slot 15 (the only free slot; 14 is SOUND.OVL).
Adding an overlay means `src/ovl.asm` (const, name table, preload), `build.sh`, `scripts/release.py`, `dist/`.
The core has 75 bytes free (2026-12-04): a callers' entry point should still be an overlay op, not core code.

## Open points

- How a caller gets the result back (a result byte plus the text in `omsg`, as `ea_res` does).
- Whether the overlay owns the key state (`B_RQ`, the Y/N key state of `ky_set`) or the callers keep their own.
- Which core Y/N prompts are worth moving.
