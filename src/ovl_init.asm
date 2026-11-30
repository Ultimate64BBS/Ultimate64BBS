; ovl_init.asm - start-up work, an overlay (see docs/overlay.md)
;
; Runs once at start and on reload (F5), before callers arrive: every module's CACHED.ASC into the REU
; (preload), then MAIN.MEN and GLOBAL.MEN read and compiled (cmd_load). The overlay window is free then:
; nothing here may call another overlay.

        .enc "none"
MOD_COUNT = 4           ; the modules (board.asm)
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD             ; the core build this was made for
        jmp init_entry          ; OVL_BASE+4: the entry point

init_entry:
        jsr preload
        jmp cmd_load

; --- read the CACHED.ASC of every module at start-up (and for R) ---
preload:
        lda #0
        sta mod
_pl     lda mod
        jsr set_bundle
        lda JIFFY
        sta t0
        jsr scr_dyn             ; the bundle into the transient buffer ...
        php
        jsr note_time
        plp
        ldx mod
        bcs _miss
        lda ms_len_lo           ; ... and from there into the REU: bank RB_SCREENS, 16 KB for each module
        sta bund_llo,x
        sta reu_len
        lda ms_len_hi
        sta bund_lhi,x
        sta reu_len+1
        lda #1
        sta bund_ok,x
        jsr bund_reu
        lda #RC_STASH
        jsr reu_do
        jmp _nx
_miss   lda #0
        sta bund_ok,x
_nx     inc mod
        lda mod
        cmp #MOD_COUNT
        bcc _pl
        rts


; cmd_load: read MAIN.MEN and GLOBAL.MEN from SYSTEXT/MENU and compile them (start-up and reload).
; A file that is not there leaves the menu table empty; the global list falls back to the built-in one.
cmd_load:
        lda #0
        sta cmd_menu
        sta cmd_menu+1
        sta cmd_glob
        sta cmd_glob+1
        sta cmd_access
        lda #<CMD_MENU_TAB
        sta cmd_dst
        lda #>CMD_MENU_TAB
        sta cmd_dst+1
        lda #>CMD_GLOB_TAB
        sta cmd_limit
        lda #<n_menucmd
        ldy #>n_menucmd
        jsr cl_read
        bcs _glob
        jsr cmd_compile
        lda #<CMD_MENU_TAB
        sta cmd_menu
        lda #>CMD_MENU_TAB
        sta cmd_menu+1
_glob   lda #<CMD_GLOB_TAB
        sta cmd_dst
        lda #>CMD_GLOB_TAB
        sta cmd_dst+1
        lda #CMD_END
        sta cmd_limit
        lda #<n_globcmd
        ldy #>n_globcmd
        jsr cl_read
        bcc _comp
        lda #<cmd_default       ; no file: the built-in commands
        ldy #>cmd_default
_comp   jsr cmd_compile
        lda #<CMD_GLOB_TAB
        sta cmd_glob
        lda #>CMD_GLOB_TAB
        sta cmd_glob+1
        rts

; cl_read: A/Y = the file name (zero ended) in SYSTEXT/MENU -> C=0: the text, zero ended, is at A/Y
cl_read:
        pha
        tya
        pha
        lda #1
        jsr set_bundle          ; the folder SYSTEXT/MENU
        pla
        sta ZP_STR+1
        pla
        sta ZP_STR
        ldy #0
_n      lda (ZP_STR),y
        sta sc_name,y
        beq _d
        iny
        bne _n
_d      sty sc_nlen
        jsr scr_dyn
        bcs _r
        lda ms_lo
        clc
        adc ms_len_lo
        sta ZP_STR
        lda ms_hi
        adc ms_len_hi
        sta ZP_STR+1
        ldy #0
        tya
        sta (ZP_STR),y
        lda ms_lo
        ldy ms_hi
        clc
_r      rts

n_menucmd   .null "MAIN.MEN"
n_globcmd   .null "GLOBAL.MEN"

cmd_default                 ; the global commands when GLOBAL.MEN is not there
        .text "?, H, HELP   0  screen HELP", 10
        .text "WHO          0  screen WHO", 10
        .text "OLM          1  entry OLM", 10
        .text "O, OFF       0  hangup", 10, 0

        .enc "cmdasc"           ; (the command compiler is plain ASCII)
        .cdef " ~", $20
        .include "cmd_const.asm"
        .include "cmd_compile.asm"
