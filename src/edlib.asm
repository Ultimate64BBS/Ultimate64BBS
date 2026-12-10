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
ed_bsecho
        ldy cur                 ; one character off the screen
        lda nterm,y
        cmp #TERM_PET
        bne _a
        lda #$14
        jmp ed_raw
_a      lda #8
        jsr ed_raw
        lda #32
        jsr ed_raw
        lda #8
        jmp ed_raw
ed_dec  ldy #0                  ; A = a number 0-255, printed
        sty e_z
        ldx #100
        jsr _d
        ldx #10
        jsr _d
        clc
        adc #'0'
        jmp ed_pc
_d      stx e_dv
        ldx #0
_s      cmp e_dv
        bcc _o
        sbc e_dv
        inx
        bne _s
_o      pha
        txa
        bne _p
        lda e_z
        beq _q
        lda #0
_p      clc
        adc #'0'
        sta e_z
        jsr ed_pc
_q      pla
        rts
e_z     .byte 0
e_dv    .byte 0

; ed_seek: A = a line number (nl+1 = the end) -> ZP_CT = its place in TR_BASE
ed_seek sta e_sn
        lda #<TR_BASE
        sta ZP_CT
        lda #>TR_BASE
        sta ZP_CT+1
        ldx #1
_l      cpx e_sn
        bcs _d
_n      ldy #0
        lda (ZP_CT),y
        inc ZP_CT
        bne _i
        inc ZP_CT+1
_i      cmp #13
        bne _n
        inx
        bne _l
_d      rts
e_sn    .byte 0

; ed_insert: A = the line number it gets, the text is in TR_BASE, the line in e_line (e_ll long)
ed_insert
        jsr ed_seek             ; ZP_CT = the place
        lda #<TR_BASE           ; ZP_STR = the end of the text
        clc
        adc e_tl
        sta ZP_STR
        lda #>TR_BASE
        adc e_tl+1
        sta ZP_STR+1
        lda ZP_STR              ; the bytes to move: end - place
        sec
        sbc ZP_CT
        sta e_mv
        lda ZP_STR+1
        sbc ZP_CT+1
        sta e_mv+1
        lda e_ll
        sec                     ; the shift: len + 1
        adc #0
        sta e_sh
        lda ZP_CT+1             ; the bases are the place plus whole pages, Y runs from the last byte down
        clc
        adc e_mv+1
        sta ZP_STR+1
        lda ZP_CT
        sta ZP_STR
        clc
        adc e_sh                ; the destination: the same + shift
        sta ZP_SRC
        lda ZP_STR+1
        adc #0
        sta ZP_SRC+1
        ldy e_mv
        beq _pg
_a      dey
        lda (ZP_STR),y
        sta (ZP_SRC),y
        tya
        bne _a
_pg     lda e_mv+1
        beq _cp
        dec ZP_STR+1
        dec ZP_SRC+1
        ldy #0
_b      dey
        lda (ZP_STR),y
        sta (ZP_SRC),y
        tya
        bne _b
        dec e_mv+1
        jmp _pg
_cp     ldy #0
_l      cpy e_ll
        beq _e
        lda e_line,y
        sta (ZP_CT),y
        iny
        bne _l
_e      lda #13
        sta (ZP_CT),y
        lda e_tl
        clc
        adc e_sh
        sta e_tl
        bcc _n
        inc e_tl+1
_n      inc e_nl
        rts
e_mv    .word 0
e_sh    .byte 0

; ed_bit: A = a line number: Z = not in the range. ed_setbit puts it in
ed_bit  jsr ed_bx
        and e_set,x
        rts
ed_setbit
        jsr ed_bx
        ora e_set,x
        sta e_set,x
        rts
ed_bx   pha
        lsr a
        lsr a
        lsr a
        tax
        pla
        and #7
        tay
        lda _m,y
        rts
_m      .byte 1,2,4,8,16,32,64,128

; ed_delone: A = a line: delete it (the text is in TR_BASE)
ed_delone
        pha
        ldx #31
        lda #0
_z      sta e_set,x
        dex
        bpl _z
        pla
        jsr ed_setbit
; ed_delete: the lines in e_set go (the text is in TR_BASE), nl and tl follow
ed_delete
        lda #<TR_BASE
        sta ZP_CT               ; read
        sta ZP_STR              ; write
        lda #>TR_BASE
        sta ZP_CT+1
        sta ZP_STR+1
        lda #1
        sta e_i
_ln     lda e_i
        cmp e_nl
        beq _go
        bcs _end
_go     jsr ed_bit
        sta e_m
        ldy #0
_by     lda (ZP_CT),y
        sta e_b
        inc ZP_CT
        bne _r1
        inc ZP_CT+1
_r1     lda e_m
        bne _sk
        lda e_b
        sta (ZP_STR),y
        inc ZP_STR
        bne _sk
        inc ZP_STR+1
_sk     lda e_b
        cmp #13
        bne _by
        inc e_i
        jmp _ln
_end    lda ZP_STR
        sec
        sbc #<TR_BASE
        sta e_tl
        lda ZP_STR+1
        sbc #>TR_BASE
        sta e_tl+1
        ldx #0                  ; the lines left: count the CRs
        stx e_nl
        lda e_tl
        ora e_tl+1
        beq _r
        lda #<TR_BASE
        sta ZP_CT
        lda #>TR_BASE
        sta ZP_CT+1
_c      lda ZP_CT
        cmp ZP_STR
        lda ZP_CT+1
        sbc ZP_STR+1
        bcs _r
        ldy #0
        lda (ZP_CT),y
        cmp #13
        bne _ni
        inc e_nl
_ni     inc ZP_CT
        bne _c
        inc ZP_CT+1
        bne _c
_r      rts
e_i     .byte 0
e_m     .byte 0
e_b     .byte 0

; --- ranges: "5", "5-10", "1,7", "5-10,14" from e_line + 2 ---
ed_range
        ldx #31
        lda #0
_z      sta e_set,x
        dex
        bpl _z
        sta e_cnt
        sta e_first
        ldy #2
_nx     cpy e_len
        bcs _done
        lda e_line,y
        cmp #'0'
        bcc _sk
        cmp #':'
        bcs _sk
        jsr ed_num
        sta e_n1
        sta e_n2
        lda e_first
        bne _hf
        lda e_n1
        sta e_first
_hf     cpy e_len
        bcs _mk
        lda e_line,y
        cmp #'-'
        bne _mk
        iny
        lda e_nl                ; (a dash without a number: to the last line)
        sta e_n2
        cpy e_len
        bcs _mk
        lda e_line,y
        cmp #'0'
        bcc _mk
        cmp #':'
        bcs _mk
        jsr ed_num
        sta e_n2
_mk     sty e_ry
        lda e_n1
        bne _n1
        lda #1
_n1     sta e_k
_ml     lda e_k
        cmp e_n2
        beq _mi
        bcs _md
_mi     cmp e_nl
        beq _mi2
        bcs _md
_mi2    jsr ed_bit
        bne _mn
        lda e_k
        jsr ed_setbit
        inc e_cnt
_mn     inc e_k
        bne _ml
_md     ldy e_ry
        jmp _nx
_sk     iny
        jmp _nx
_done   rts
ed_all  ldx #31                 ; every line
        lda #0
_z      sta e_set,x
        dex
        bpl _z
        sta e_cnt
        lda e_nl
        sta e_k2
_l      lda e_k2
        beq _r
        jsr ed_setbit
        inc e_cnt
        dec e_k2
        jmp _l
_r      rts
e_n1    .byte 0
e_n2    .byte 0
e_k     .byte 0
e_k2    .byte 0
e_ry    .byte 0
e_v     .byte 0
e_d     .byte 0
e_t     .byte 0
ed_num  lda #0                  ; the digits at e_line,y
        sta e_v
_d      lda e_line,y
        cmp #'0'
        bcc _e
        cmp #':'
        bcs _e
        sec
        sbc #'0'
        sta e_d
        lda e_v
        cmp #26
        bcs _sat
        asl a
        sta e_t
        asl a
        asl a
        clc
        adc e_t
        adc e_d
        bcc _ok
_sat    lda #255
_ok     sta e_v
        iny
        cpy e_len
        bcc _d
_e      lda e_v
        rts

; the variables of the routines above
e_bc    .byte 0
e_sx    .byte 0
e_sy    .byte 0
e_my    .byte 0
e_oi    .byte 0
e_mp    .word 0
e_ll    .byte 0
e_x     .byte 0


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
