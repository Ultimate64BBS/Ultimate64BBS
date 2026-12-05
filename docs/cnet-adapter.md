# C-Net adapter (design, not built)

Status: a design note from 2026-12-03, kept for later. Nothing here is implemented.

## Goal

Run Ultimate64 BBS PFiles (`NAME.PF`, `NAMEn.PF`, 6502 code, see `docs/pfile-sdk.md`) unchanged on the Amiga C-Net BBS.
C-Net sees an ordinary door; the door is a **host** that runs the PFile on a small 6502 emulator and answers its service
calls with C-Net's own API. A later "UltimateAmi BBS" could use the same host. Sources studied: the owner's
[cnet-sdk](https://github.com/chrpai/cnet-sdk) (`docs/pfile-guide.md`, `docs/library-reference.md`, `docs/structures.md`).

## How a C-Net door works (from the SDK)

- A C-language PFile (subboard marker 5) is a native AmigaOS executable. C-Net starts it once per caller, with the name of
  the CPort in `argv[1]`. It talks to the BBS through `cnetc.library` (`CNC_*` calls) or raw `CMessage` IPC.
- Every call is synchronous (request, wait for the reply). So the host is one process per port.
- GCC (Bebbo m68k-amigaos-gcc) cannot include `<cnet/cnet.h>` and `<proto/cnetc.h>` in one file (`__asm` clash): use the
  SDK's `C*` wrappers (`CPutText`, `COneKey`, `CEnterLine`, `CWaitForInput`, `CReadAccount`, `CReadFile`, `CReadGraphics`).

## Design

```
C-Net --launches--> U64HOST (door, one per port)
                      |- 6502 core (64 KB RAM image: window $E000, state $CB00, scratch $B500, zero page $FB-$FE)
                      |- trap on JSR/JMP into $FC00..$FC53 (the service table) -> C handlers
                      |- event loop: pf_enter, then pf_input per key / line / timer
                      '- loader: NAME.PF -> $E000, NAMEn.PF parts (api_part), store file per PFile
```

The 6502 side is the ABI of `docs/pfile-sdk.md` and `sdk/u64bbs.inc` (`PF_ABI` 1): the host must provide exactly those
addresses and entries. The simulator in `tests/boardsim.py` (py65) already hosts PFiles the same way and is the reference.

## Service mapping

| U64BBS service | C-Net | Note |
| --- | --- | --- |
| `api_putc`, `api_print`, `api_num`, `api_mci` | `CPutText` (MCI is processed by C-Net) | our MCI codes were modelled on C-Net's; check `^Y` colour codes against C-Net MCI |
| `api_mode` 1 (single keys) | `COneKey` | |
| `api_mode` 0 (lines) | `CEnterLine` | |
| `api_after` | `CWaitForInput(microseconds)` returns 0 on timeout | deliver `pf_input` A=0, Y=$FF |
| `api_flush` | drain with `CWaitForInput(0)` | |
| `api_user` | `CReadAccount`: handle (char[21]), access 0-31 | map access to our level 0-3 |
| `api_show`, `api_read_own` | `CReadGraphics`, `CReadFile`, plain file reads | `.ANS` for ANSI callers |
| `api_store_get`/`put` | one file per PFile, 64 records of 32 bytes, kept in memory | host-only |
| `api_rand`, `api_clock` | AmigaOS | |
| `api_term` | ANSI, 80 columns (or the real caller) | |
| `api_part` | load `NAMEn.PF` (n 1..7), run `pf_enter`, restore the caller's image | host-only; nests 3 deep |
| `api_muf` | MUF equivalent if C-Net has one, else a no-op returning the old value | check |
| `api_door` | not needed (C-Net runs one process per caller); claim always succeeds, or use a semaphore for one-at-a-time games | |
| `api_area`, `api_files`, `api_menu_read/write`, `api_module_ok` (area editor, and `api_files` for a PFile that lists a folder) | none | return C=1 ("not there") |

## Event loop

Our PFiles return between events; C-Net calls block. The host runs: `pf_enter`, then loop { block on `COneKey` (single-key
mode) or `CEnterLine`, or `CWaitForInput(timer)` when `api_after` is pending; call `pf_input`; flush output }, until the
PFile returns `PF_LEAVE` or carry set. Output from one event should go out as one `CPutText` string (batching matters on a
slow link, and ARexx would make it worse: prefer the C library over ARexx).

## ARexx or C

C (`cnetc.library`) is the plan: direct calls, one process, fast enough for a game with timers (WOF's wheel). ARexx
(`docs/arexx.md` in the SDK) would be a fallback if the library route is blocked: a message round trip per call, so batch
output; same 6502 core and service handlers either way. Keep a thin internal interface (put string, get key with timeout,
user info, clock) so the backend can be swapped.

## Test plan

1. 6502 core and loader against the PFiles' own tests (`pfcheck.py`, the `tests/*pf*.asm` programs).
2. Run the same WOF session through the host and through `boardsim.py`; compare the output bytes.
3. On a real or emulated C-Net 5: one caller, then several ports at once.

## Open questions

- Is a C-Net door allowed 64 KB of private RAM per caller on the target Amigas?
- Handle and access mapping: which C-Net access group equals our level 1 (user) and 3 (sysop)?
- MCI differences (`^Y` codes, `^Q v` variables) between C-Net and ours.
- Licence of the SDK material when code is copied (see its `LICENSE`).
- A test Amiga or emulator.

## Migrating a C-Net user file

`scripts/migrate_cnet.py bbs.udata4 OUTDIR` converts a C-Net user file (672 byte records) to `OUTDIR/USERS.SEQ` (put it in `LOCAL/DATA`) and `OUTDIR/USERS/NNN/PROFILE.TXT` (into `LOCAL/DATA/USERS`). The first record becomes the sysop (level 3), the others level 1; passwords are saved as salted SHA-256 of the capitals. `scripts/migrate_data.py` is the separate one-time move of the board's own data to the current folder layout (see `data-layout-plan.md`).
