; cmd_compile.asm - compiling a .MEN file (part of cmd.asm; only the INIT overlay needs it, at start-up and on reload)

        .enc "cmdasc"           ; plain ASCII (cmd.asm defines the encoding; an overlay does it itself, see ovl_init.asm)
; ---- compiling a .MEN file ----
cmd_peek:                   ; A = the character at ZP_CS (Z set at the end of the text)
        ldy #0
        lda (ZP_CS),y
        rts

cmd_inc:
        inc ZP_CS
        bne _r
        inc ZP_CS + 1
_r      rts

cmd_ws:                     ; skip spaces and tabs
        jsr cmd_peek
        cmp #' '
        beq _s
        cmp #9
        bne _r
_s      jsr cmd_inc
        jmp cmd_ws
_r      rts

cmd_room:                   ; A = bytes needed at ZP_CT: C=1 if they would reach the limit page
        clc
        adc ZP_CT
        lda ZP_CT + 1
        adc #0
        cmp cmd_limit
        rts

t_cmdit  .byte 4
          .text "ITEM"       ; the name of the entries of an area (its length first, as in cmd_tn)

; cmd_actlk: the word in cmd_aw (8 bytes, zero padded) -> A = action code, C=1 if there is none
cmd_actlk:
        ldy #0
_e      lda act_tab,y
        beq _nf
        ldx #0
        sty cmd_ty
_c      lda act_tab,y
        cmp cmd_aw,x
        bne _ne
        iny
        inx
        cpx #8
        bcc _c
        lda act_tab,y
        clc
        rts
_ne     lda cmd_ty
        clc
        adc #9
        tay
        jmp _e
_nf     sec
        rts

act_tab .text "SCREEN"
        .fill 2, 0
        .byte CA_SCREEN
        .text "MODULE"
        .fill 2, 0
        .byte CA_MODULE
        .text "ENTRY"
        .fill 3, 0
        .byte CA_ENTRY
        .text "BACK"
        .fill 4, 0
        .byte CA_BACK
        .text "HANGUP"
        .fill 2, 0
        .byte CA_HANGUP
        .text "SELECT"
        .fill 2, 0
        .byte CA_SELECT
        .text "PFILE"
        .fill 3, 0
        .byte CA_PFILE
        .text "AREA"
        .fill 4, 0
        .byte CA_AREA
        .text "TITLE"
        .fill 3, 0
        .byte CA_TITLE
        .text "FILE"
        .fill 4, 0
        .byte CA_FILE
        .text "FOLDER"
        .fill 2, 0
        .byte CA_FOLDER
        .text "BASE"
        .fill 4, 0
        .byte CA_BASE
        .text "LIST"
        .fill 4, 0
        .byte CA_LIST
        .text "OFF"
        .fill 5, 0
        .byte CA_OFF
        .byte 0

cmd_compile:
        sta ZP_CS
        sty ZP_CS + 1
        lda cmd_dst
        sta ZP_CT
        lda cmd_dst + 1
        sta ZP_CT + 1
        lda #0
        sta cmd_errs
        lda #1                  ; room for the end mark
        jsr cmd_room
        bcc _line
        jmp _full0
_line   lda #0
        sta cmd_tp
        sta cmd_nn
        jsr cmd_ws
        jsr cmd_peek
        bne _l1
        jmp _eof
_l1     cmp #13
        beq _skip
        cmp #10
        beq _skip
        cmp #';'
        beq _skip
_name   jsr cmd_ws
        lda cmd_nn
        cmp #CMD_NAMES
        bcs _bad
        lda cmd_tp
        sta cmd_ts
        inc cmd_tp              ; the length byte
        lda #0
        sta cmd_nl
        jsr cmd_peek
        cmp #'#'
        bne _nc
        ldx cmd_tp
        sta cmd_tn,x
        inc cmd_tp
        inc cmd_nl
        jsr cmd_inc
        jmp _nend
_nc     jsr cmd_isname
        bcc _nend
        ldx cmd_nl
        cpx #CMD_NAMEMAX
        bcs _bad
        jsr cmd_upc
        ldx cmd_tp
        sta cmd_tn,x
        inc cmd_tp
        inc cmd_nl
        jsr cmd_inc
        jsr cmd_peek
        jmp _nc
_nend   lda cmd_nl
        beq _bad
        ldx cmd_ts
        sta cmd_tn,x
        inc cmd_nn
        jsr cmd_ws
        jsr cmd_peek
        cmp #','
        bne _acc
        jsr cmd_inc
        jmp _name
_acc    jsr cmd_peek
        cmp #'0'
        bcc _bad
        cmp #'9' + 1
        bcs _bad
        lda #0
        sta cmd_acc
_dl     jsr cmd_peek
        sec
        sbc #'0'
        cmp #10
        bcs _de
        sta cmd_dg
        lda cmd_acc
        cmp #26
        bcs _bad
        asl a
        sta cmd_t1
        asl a
        asl a
        clc
        adc cmd_t1
        bcs _bad
        clc
        adc cmd_dg
        bcs _bad
        sta cmd_acc
        jsr cmd_inc
        jmp _dl
_de     jsr cmd_peek
        cmp #'/'                ; "1/2": the second level (a base's write level) is not compiled
        bne _dw
        jsr cmd_inc
        jsr cmd_inc
_dw     jsr cmd_ws
        ldx #7                  ; the action word, zero padded
        lda #0
_z      sta cmd_aw,x
        dex
        bpl _z
        ldx #0
_aw     jsr cmd_peek
        jsr cmd_isalpha
        bcc _awe
        cpx #8
        bcs _bad
        jsr cmd_upc
        sta cmd_aw,x
        inx
        jsr cmd_inc
        jmp _aw
_awe    jsr cmd_actlk
        bcs _bad
        sta cmd_aact
        ldx #4                  ; the command named ITEM is an entry of an area: its action word is the kind (pfile, area, file)
_ik     lda cmd_tn,x
        cmp t_cmdit,x
        bne _ikn
        dex
        bpl _ik
        lda cmd_aact
        ora #CA_ITEM
        sta cmd_aact
_ikn    lda cmd_aact            ; an entry of the kind file is not compiled: AREALST.OVL reads the lists from their text
        cmp #CA_ITEM | CA_FILE
        bne _ikm
        jmp _skip
_ikm    jsr cmd_ws
        ldx #0                  ; the operand: the rest of the line up to a comment
_op     jsr cmd_peek
        beq _ope
        cmp #13
        beq _ope
        cmp #10
        beq _ope
        cmp #';'
        beq _ope
        cpx #CMD_OPMAX
        bcs _bad
        sta cmd_op,x
        inx
        jsr cmd_inc
        jmp _op
_ope    cpx #0                  ; spaces at its end do not count
        beq _oz
        lda cmd_op - 1,x
        cmp #' '
        beq _od
        cmp #9
        bne _oz
_od     dex
        jmp _ope
_oz     stx cmd_ol
        ldx #0                  ; one record for each name
        lda cmd_nn
        sta cmd_nc
_em     stx cmd_tx
        lda cmd_tn,x
        sta cmd_nl
        clc
        adc cmd_ol
        adc #5
        sta cmd_rl
        clc
        adc #1                  ; and room for the end mark
        jsr cmd_room
        bcc _wr
        jmp _full
_wr     ldy #0
        lda cmd_rl
        sta (ZP_CT),y
        iny
        lda cmd_acc
        sta (ZP_CT),y
        iny
        lda cmd_aact
        sta (ZP_CT),y
        iny
        lda cmd_nl
        sta (ZP_CT),y
        iny
        lda #0
        sta cmd_k
_cn     lda cmd_k
        cmp cmd_nl
        beq _cd
        lda cmd_tx
        clc
        adc #1
        adc cmd_k
        tax
        lda cmd_tn,x
        sta (ZP_CT),y
        iny
        inc cmd_k
        jmp _cn
_cd     ldx #0
_co     cpx cmd_ol
        beq _cz
        lda cmd_op,x
        sta (ZP_CT),y
        iny
        inx
        jmp _co
_cz     lda #0
        sta (ZP_CT),y
        lda ZP_CT
        clc
        adc cmd_rl
        sta ZP_CT
        bcc _nx
        inc ZP_CT + 1
_nx     lda cmd_tx
        clc
        adc cmd_nl
        adc #1
        tax
        dec cmd_nc
        bne _em
_skip   jsr cmd_peek            ; the rest of the line (it ends at CR, LF or the end of the text)
        beq _line
        jsr cmd_inc
        cmp #10
        beq _line
        cmp #13
        bne _skip
        jmp _line
_bad    inc cmd_errs
        jmp _skip
_eof    ldy #0                  ; the end mark
        lda #0
        sta (ZP_CT),y
        lda ZP_CT               ; A/Y = the first byte after the table
        clc
        adc #1
        pha
        lda ZP_CT + 1
        adc #0
        tay
        pla
        clc
        rts
_full   ldy #0                  ; keep what fitted
        lda #0
        sta (ZP_CT),y
        sec
        rts
_full0  sec
        rts
        
        .enc "none"
