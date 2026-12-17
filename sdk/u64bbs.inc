; u64bbs.inc - the PFile SDK for the Ultimate64 BBS (see docs/pfile-sdk.md)
;
; A PFile is assembled for $E000 with the header below. The board calls pf_enter when the caller types the
; command and pf_input for what he sends after that (a line, or single keys after api_mode 1). Everything a PFile
; keeps between two events lives in PF_STATE (256 bytes per node) or in the store; its own code area is
; restored from the REU every time.

PF_ABI      = 1

PF_STATE    = $CB00         ; this node's state block (256 bytes): copied in before an event, saved after it
PF_SCRATCH  = $B500         ; 256 bytes of scratch, valid during one event only

; the service table: jsr one of these. Entries are only ever added at the end.
PF_API      = $FC00
api_putc        = PF_API + 0    ; A = character
api_print       = PF_API + 3    ; AY = zero ended string, sent as it is
api_mci         = PF_API + 6    ; AY = zero ended string, run as a screen (C-Net codes: ^Y c f ...). C=0
api_setvar      = PF_API + 9    ; (not built yet) C=1
api_num         = PF_API + 12   ; AY = 16 bit number, printed in decimal
api_user        = PF_API + 15   ; out: AY = the caller's handle (zero ended), X = his level
api_store_get   = PF_API + 18   ; A = record 0-63, X/Y = a 32 byte buffer. C=1: empty (a used record starts with a byte <> 0)
api_store_put   = PF_API + 21   ; A = record 0-63, X/Y = a 32 byte buffer: kept in the REU and saved to disk
api_rand        = PF_API + 24   ; out: A = a random byte
api_clock       = PF_API + 27   ; out: AY = the Ultimate's clock as text "2026/12/02 00:30:12" (19 characters, not zero ended; read it before the next service call), C=1: no clock
api_nodes       = PF_API + 30   ; (not built yet)
api_msg         = PF_API + 33   ; (not built yet)
api_mode        = PF_API + 36   ; A = 0 lines (the board edits the line), 1 single keys (every byte arrives at once; keys wait while an api_after timer is pending), 2 single keys that are read while a timer is pending (real time games)
api_cls         = PF_API + 39   ; (not built yet)
api_part        = PF_API + 42   ; A = part 1..7 (NAME1.PF ..), X = function, Y = a byte: runs the part's pf_enter with A = X; out: A / carry as the part returned, C=1 A=0 no such part
api_flush       = PF_API + 48   ; drops the keys that arrived and wait (an arrow key held down: only the last move counts)
api_area        = PF_API + 51   ; (area editor) out: A = the caller's area (0 = main), X/Y = its name (low, high)
api_menu_read   = PF_API + 54   ; (area editor) PF_SCRATCH = a file name NAME.LST/.MEN (INDEX.LST, INDEX.MEN) in the _BBS folder of the place the PFile was started from -> AY = its text (zero ended), C=1 not there (empty text)
api_menu_write  = PF_API + 57   ; (area editor) PF_SCRATCH = NAME.LST/.MEN, AY = the text: the file is rewritten and the lists are read again after the event; a .MEN is never overwritten
api_module_ok   = PF_API + 60   ; (area editor) AY = a name: C=0 when <area>[/<folder>]/NAME/NAME.PF is there
api_files       = PF_API + 63   ; PF_SCRATCH = a folder below the board's (capitals, digits, / _ -, 40 at most), X = 1 folders only, 2 files only -> AY = the names (zero ended each, an extra zero at the end), X = count (99 at most); C=1 not there. The text is in the transient buffer: copy what you keep
api_read_own    = PF_API + 66   ; PF_SCRATCH = a file name in the PFile's own folder (BOARD/<area>/NAME, then SYSTEM/<area>/NAME) -> AY = its text (zero ended, in the transient buffer); C=1 not there
api_show        = PF_API + 69   ; AY = a name (12 characters at most): shows NAME.ANS (ANSI callers) or NAME.P80/.P40 (PETSCII) from the PFile's own folder, or from a folder of it when the name is SUB/NAME (SUB 7 characters at most, e.g. IMAGES/ALPHA), as it is, and returns when it is shown; C=1 none for this caller
api_muf         = PF_API + 75   ; A = 1 muffle online messages and mail notices, 0 allow them -> A = the old setting; the board puts the caller's own setting back when the PFile ends
api_door        = PF_API + 78   ; A = 1 a game is running, 0 none -> A = the old setting. A PFile that plays one game at a time sets it while a game runs; the board clears it when the caller leaves. A = 2 claims the door: C=1, A=1 when another caller of this PFile has a game running (nothing changes), else your flag is set and C=0
api_origin      = PF_API + 81   ; out: A = 1 a screen started this PFile (^Q#0 NAME} in a screen such as WELCOME.ASC), 0 the caller asked for it (a command or the P-Files list). C=0
api_caps        = PF_API + 84   ; out: A = what this caller's terminal and settings allow, Z set when nothing: CAP_MUSIC ($40) = ANSI music may be sent (an ANSI CTerm such as SyncTERM and EP Music Enabled; refreshed at the main menu and by EP). A PFile that plays music asks first and sends none when it is 0
CAP_MUSIC       = $40
api_after       = PF_API + 72 ; A = jiffies (1/60 s, 1..255): the board calls pf_input once with A = 0, Y = $FF in that many jiffies; other nodes are not held and this caller's keys wait until then (a timer event)
api_term        = PF_API + 45   ; out: A = 0 ASCII, 1 ANSI, 2 PETSCII; X = columns (40 or 80)

; what pf_enter and pf_input return in A (carry set = an error: the caller is sent back too)
PF_STAY     = 0
PF_LEAVE    = 1

; Zero page: $FB-$FE are yours between two service calls; a service call may change them.
; In pf_enter: AY = the argument typed after the command (zero ended).
; In pf_input: AY = the line (zero ended); with api_mode 1, A = the byte and Y = 0.

; the 16 byte header; the code starts at $E010
pf_header .macro enter, input
        .text "PF"
        .word PF_ABI
        .byte 0, 0              ; reserved
        .word 0
        jmp \enter
        jmp \input
        .byte 0, 0
.endm

; C-Net codes that the interpreter understands (^Y is byte 25)
CN_NL       = 'n'               ; ^Y n 1: a new line
