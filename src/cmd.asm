; ---------------------------------------------------------------------------
; cmd.asm - menu commands from text files: compile a .MEN file, split a typed line, find the command
;
; A menu's commands are a text file, one command per line:
;
;     ; comment
;     O, OFF    0   module LOGOFF      names (letters, or ?), access level (0-3, users.asm UL_*), action, operand
;     WHO       0   module WHO
;     #         0   select             "#" is a bare number: 1 means select item 1
;
; cmd_compile turns that text into a table of records, one for each name:
;     length (whole record), access, action, name length, the name (upper case), operand, 0
; The table ends with a record of length 0. A caller keeps one table for the current menu and one
; for the global commands (cmd_menu, cmd_glob; 0 = none).
;
; A typed line holds one or more commands separated by ";" (command stacking). A command is a name
; (the letters at the start), an optional "!" (cmd_bang: do not ask for confirmation) and an argument (the
; rest, with or without a space): "R1" is R with argument 1, "EA6" is EA with argument 6, "O!" is O
; with the bang, and a line that starts with a digit is the name "#". Names match exactly, never by prefix.
;
;   cmd_compile  A/Y = the text (zero ended), cmd_dst = where the table goes, cmd_limit = the first
;                page it may not reach. C=0: done, A/Y = the end of the table, cmd_errs = lines skipped.
;                C=1: the table is full (what fitted is a valid table).
;   cmd_start    A/Y = the line (zero ended, under 255 bytes)
;   cmd_step     the next command: A=0 found (cmd_act, cmd_opp, cmd_bang, cmd_arg, cmd_alen),
;                A=1 no more, A=2 unknown or not allowed: the rest of the line is dropped
;   cmd_next / cmd_find  the two halves of cmd_step
;   cmd_flush    drop the rest of the line
;
; The line and the files are ASCII (a caller on a PETSCII terminal has its letters converted first).
; Uses $F9/$FA and $FB/$FC as scratch pointers: call it between handlers, not while a screen runs
; (mci.asm and uci.asm use the same bytes). The program that includes this file sets CMD_VARS, the address
; of its variables (about 250 bytes).
; ---------------------------------------------------------------------------

        .enc "cmdasc"           ; every character here is plain ASCII, whatever the includer uses
        .cdef " ~", $20

        .include "cmd_const.asm"

        .virtual CMD_VARS
cmd_menu    .word ?         ; table of the current menu
cmd_glob    .word ?         ; table of the global commands
cmd_access  .byte ?         ; the caller's access level
cmd_sp      .word ?         ; where the next command of the line starts
cmd_name    .fill CMD_NAMEMAX + 2
cmd_nlen    .byte ?
cmd_bang    .byte ?
cmd_bad     .byte ?         ; the command can not be a known one (name missing or too long)
cmd_arg     .fill CMD_ARGMAX + 1
cmd_alen    .byte ?
cmd_act     .byte ?         ; the action found
cmd_opp     .word ?         ; its operand (zero ended, inside the table)
cmd_dst     .word ?         ; cmd_compile: where the table goes
cmd_limit   .byte ?         ; cmd_compile: the table must stay below this page
cmd_errs    .byte ?         ; lines cmd_compile skipped
cmd_acc     .byte ?
cmd_dg      .byte ?
cmd_t1      .byte ?
cmd_nn      .byte ?         ; names collected for this line
cmd_tp      .byte ?
cmd_ts      .byte ?
cmd_nl      .byte ?
cmd_tn      .fill CMD_NAMES * (CMD_NAMEMAX + 1)
cmd_aw      .fill 8
cmd_aact    .byte ?
cmd_ty      .byte ?
cmd_op      .fill CMD_OPMAX
cmd_ol      .byte ?
cmd_rl      .byte ?
cmd_tx      .byte ?
cmd_nc      .byte ?
cmd_k       .byte ?
cmd_deny    .byte ?         ; cmd_find: a command of that name exists but needs a higher level
        .endv

; ---- characters ----
; cmd_upc: A = the character in upper case
cmd_upc:
        cmp #'a'
        bcc _r
        cmp #'z' + 1
        bcs _r
        and #$DF
_r      rts

; cmd_isalpha: C=1 if A is a letter (A is kept)
cmd_isalpha:
        pha
        jsr cmd_upc
        cmp #'A'
        bcc _n
        cmp #'Z' + 1
        bcs _n
        pla
        sec
        rts
_n      pla
        clc
        rts

; cmd_isname: C=1 if A can be part of a name: a letter or ?
cmd_isname:
        cmp #'/'                ; / is a name too: it is Q (BACK, one level out)
        beq _y
        cmp #'<'                ; < = > ? are names too: < and > are PREV and NEXT in the message bases
        bcc _a
        cmp #'?' + 1
        bcc _y
_a      jmp cmd_isalpha
_y      sec
        rts

; ---- the typed line ----
cmd_start:
        sta cmd_sp
        sty cmd_sp + 1
        rts

cmd_flush:
        lda #<cmd_zero
        sta cmd_sp
        lda #>cmd_zero
        sta cmd_sp + 1
        rts
cmd_zero .byte 0

cmd_ld_sp:
        lda cmd_sp
        sta ZP_CS
        lda cmd_sp + 1
        sta ZP_CS + 1
        rts

cmd_st_sp:                  ; the line goes on at ZP_CS + Y
        tya
        clc
        adc ZP_CS
        sta cmd_sp
        lda ZP_CS + 1
        adc #0
        sta cmd_sp + 1
        rts

; cmd_next: take the next command off the line. C=0 got one, C=1 none left.
cmd_next:
        jsr cmd_ld_sp
        ldy #0
_ws     lda (ZP_CS),y           ; spaces and empty commands (;;) first
        cmp #' '
        beq _wn
        cmp #';'
        bne _go
_wn     iny
        bne _ws
        beq _end
_go     cmp #0
        beq _end
        lda #0
        sta cmd_bang
        sta cmd_bad
        sta cmd_nlen
        lda (ZP_CS),y
        cmp #'0'
        bcc _nm
        cmp #'9' + 1
        bcs _nm
        lda #'#'                ; a digit first: the bare number command
        sta cmd_name
        lda #0
        sta cmd_name + 1
        lda #1
        sta cmd_nlen
        bne _arg0               ; always
_nm     ldx #0
_nl     lda (ZP_CS),y
        jsr cmd_isname
        bcc _nd
        cpx #CMD_NAMEMAX
        bcc _store
        lda #1                  ; too long: no command has a name this long
        sta cmd_bad
        bne _nx
_store  jsr cmd_upc
        sta cmd_name,x
        inx
_nx     iny
        bne _nl
        beq _end
_nd     stx cmd_nlen
        lda #0
        sta cmd_name,x
        cpx #0
        bne _bang
        lda #1                  ; no name at all
        sta cmd_bad
_bang   lda (ZP_CS),y
        cmp #'!'
        bne _arg0
        lda #1
        sta cmd_bang
        iny
_arg0   lda (ZP_CS),y           ; skip spaces before the argument
        cmp #' '
        bne _a1
        iny
        bne _arg0
        beq _end
_a1     ldx #0
_ac     lda (ZP_CS),y
        beq _ae
        cmp #';'
        beq _ae
        cpx #CMD_ARGMAX
        bcc _ast
        lda #1                  ; an argument that does not fit
        sta cmd_bad
        bne _an
_ast    sta cmd_arg,x
        inx
_an     iny
        bne _ac
        beq _end
_ae     cpx #0                  ; drop spaces at the end of the argument
        beq _tz
        lda cmd_arg - 1,x
        cmp #' '
        bne _tz
        dex
        bne _ae
_tz     stx cmd_alen
        lda #0
        sta cmd_arg,x
        lda (ZP_CS),y           ; step over the ;
        cmp #';'
        bne _fin
        iny
_fin    jsr cmd_st_sp
        clc
        rts
_end    jsr cmd_st_sp
        sec
        rts

; ---- looking the name up ----
; cmd_find: the command cmd_name in the menu's table, then the global one. A record the caller's
; access level does not reach counts as missing. C=0: cmd_act and cmd_opp are set.
cmd_find:
        lda #0
        sta cmd_deny
        lda cmd_bad
        bne _no
        lda cmd_menu
        sta ZP_CT
        lda cmd_menu + 1
        sta ZP_CT + 1
        jsr cmd_scan
        bcc _hit
        lda cmd_glob
        sta ZP_CT
        lda cmd_glob + 1
        sta ZP_CT + 1
        jsr cmd_scan
        bcc _hit
_no     sec
        rts
_hit    clc
        rts

cmd_scan:
        lda ZP_CT + 1
        beq _none               ; no table
_rec    ldy #0
        lda (ZP_CT),y
        beq _none               ; the end
        ldy #3
        lda (ZP_CT),y
        cmp cmd_nlen
        bne _next
        ldx #0
_cm     cpx cmd_nlen
        beq _match
        txa
        clc
        adc #4
        tay
        lda (ZP_CT),y
        cmp cmd_name,x
        bne _next
        inx
        bne _cm
_match  ldy #1                  ; the name fits: does the caller's level reach it?
        lda (ZP_CT),y
        cmp cmd_access
        beq _ok
        bcc _ok
        lda #1                  ; no: it counts as missing, but remember that it exists
        sta cmd_deny
        jmp _next
_ok     ldy #2
        lda (ZP_CT),y
        sta cmd_act
        ldy #3
        lda (ZP_CT),y
        clc
        adc #4
        adc ZP_CT
        sta cmd_opp
        lda ZP_CT + 1
        adc #0
        sta cmd_opp + 1
        clc
        rts
_next   ldy #0
        lda (ZP_CT),y
        clc
        adc ZP_CT
        sta ZP_CT
        bcc _rec
        inc ZP_CT + 1
        jmp _rec
_none   sec
        rts

; cmd_step: A=0 a command was found, A=1 the line is used up, A=2 unknown (line dropped),
; A=3 it exists but the caller's level does not reach it (line dropped)
cmd_step:
        jsr cmd_next
        bcs _done
        jsr cmd_find
        bcs _fail
        lda #0
        rts
_done   lda #1
        rts
_fail   jsr cmd_flush
        lda cmd_deny
        beq _unk
        lda #3
        rts
_unk    lda #2
        rts
        .enc "none"
