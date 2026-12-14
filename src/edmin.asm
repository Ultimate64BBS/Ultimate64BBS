; edmin.asm - the part of edlib.asm that BBSL.OVL needs: the state page, the text store, the output, ed_msg and the colours (made 2026-12-14 to make room)
; edlib.asm - shared by ovl_ed.asm and ovl_ed2.asm: the state page, the text store, the output, ranges and the line operations
; (included in both overlays; the equates e_*, ED_ST, EOB come from the including file)
; --- the state page and the text in the REU ---
ed_reu  ldx cur                 ; X = node * 32: the high byte of the node's area
        txa
        asl a
        asl a
        asl a
        asl a
        asl a
        sta reu_off+1
        lda #0
        sta reu_off
        lda #ED_BANK
        sta reu_bank
        rts
ed_state_in
        lda #RC_FETCH
        bne ed_st
ed_state_out
        lda #RC_STASH
ed_st   pha
        jsr ed_reu
        lda #<ED_ST
        sta reu_c64
        lda #>ED_ST
        sta reu_c64+1
        lda #0
        sta reu_len
        lda #1
        sta reu_len+1
        pla
        jmp reu_do
ed_load lda e_tl                ; the text into TR_BASE
        ora e_tl+1
        beq ed_rts
        lda #RC_FETCH
        bne ed_tx
ed_store
        lda #RC_STASH
ed_tx   pha
        jsr ed_reu
        inc reu_off+1           ; + $100
        lda #<TR_BASE
        sta reu_c64
        lda #>TR_BASE
        sta reu_c64+1
        lda e_tl
        sta reu_len
        lda e_tl+1
        sta reu_len+1
        pla
        jmp reu_do
ed_rts  rts

; --- output: ASCII for this caller's terminal, collected in EOB, 13 = a new line ---
ed_pc   stx e_sx
        sty e_sy
        ldx e_oi
        .if ED_COLOR
        cmp #$80                ; $80 + n: a colour (as in the mail overlay: 0 normal ... 5 magenta, 6 cyan, 7 white)
        bcs ed_col
        .endif
        cmp #13
        bne _c
        ldy cur
        lda nterm,y
        cmp #TERM_PET
        beq _cr
        lda #13
        sta EOB,x
        inx
        lda #10
        bne _st
_cr     lda #13
        bne _st
_c      pha
        ldy cur
        lda nterm,y
        cmp #TERM_PET
        bne _pa
        pla
        cmp #'A'
        bcc _st
        cmp #'Z'+1
        bcs _lo
        adc #$80
        bne _st
_lo     cmp #'a'
        bcc _st
        cmp #'z'+1
        bcs _st
        sbc #$1F                ; (carry set: minus $20)
        bne _st
_pa     pla
_st     sta EOB,x
        inx
ed_pcx  stx e_oi
        ldx e_sx
        ldy e_sy
        lda e_oi
        cmp #236
        bcc _x
        jsr ed_flush
_x      rts
ed_raw  ldx e_oi                ; A = a byte for the terminal as it is
        sta EOB,x
        inx
        stx e_oi
        cpx #248
        bcc _x
        jmp ed_flush
_x      rts
ed_flush
        ldx e_oi
        beq _r
        lda #0
        sta EOB,x
        sta e_oi
        ldx cur
        lda #<EOB
        ldy #>EOB
        jsr node_puts
_r      rts
; ed_msg: AY = a text
ed_msg
        .if ED_COLOR
        jsr msg_named
        bcc _r
        .endif
        sta e_mp
        sty e_mp+1
        ldy #0
_l      lda e_mp
        sta ZP_STR
        lda e_mp+1
        sta ZP_STR+1
        lda (ZP_STR),y
        beq _r
        sty e_my
        jsr ed_pc
        ldy e_my
        iny
        bne _l
_r      rts

; the variables of the routines above
e_sx    .byte 0
e_sy    .byte 0
e_my    .byte 0
e_oi    .byte 0
e_mp    .word 0

        .if ED_COLOR
; ed_col: A = $80 + n (X = the output index): the colour n for this caller's terminal, then on as ed_pc
ed_col  and #7
        pha
        ldy cur
        lda nterm,y
        cmp #TERM_PET
        beq _p
        cmp #TERM_ANSI
        bne _n
        lda #27
        sta EOB,x
        inx
        lda #'['
        sta EOB,x
        inx
        pla
        beq _z
        pha
        lda #'2'
        sta EOB,x
        inx
        sta EOB,x
        inx
        lda #';'
        sta EOB,x
        inx
        lda #'3'
        sta EOB,x
        inx
        pla
        ora #'0'
_z      ora #'0'
        sta EOB,x
        inx
        lda #'m'
        sta EOB,x
        inx
        jmp ed_pcx
_p      pla
        tay
        lda pet_colors,y
        sta EOB,x
        inx
        jmp ed_pcx
_n      pla
        jmp ed_pcx
        .endif

