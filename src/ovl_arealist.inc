; area_list: the entries of the area as a numbered list, appended at ($F7)
area_list:
        lda af_f                ; a file was shown (area_file): no list after it
        beq _go
        lda #0
        sta af_f
        rts
_go     lda #0
        sta al_side
        sta al_h
        ldx cur
        lda ncols,x             ; 80 columns: two entries to a line
        cmp #60
        lda #0
        rol a
        sta al_two
        jsr ar_ct
        bcs _done
        lda #0
        sta al_n
        sta al_h
_rec   ldy #0
        lda (ZP_CT),y
        beq _done
        sta al_rl
        ldy #2
        lda (ZP_CT),y
        cmp #CA_ITEM            ; (an entry of any kind)
        bcc _next
        ldy #1
        lda (ZP_CT),y
        ldx cur
        cmp n_level,x
        beq _vis
        bcs _next
_vis    lda al_h
        bne _row
        inc al_h
        lda #<AL_H
        ldy #>AL_H
        jsr ob_str
_row    inc al_n
        lda #<AL_1
        ldy #>AL_1
        jsr ob_str
        lda al_n
        jsr ob_dec
        lda al_side
        beq _l2
        lda #<s_t45             ; right column: its own tab, then AL_2 without its tab
        ldy #>s_t45
        jsr ob_str
        ldy #0
        lda AL_2
        cmp #$11
        bne _l3
_ft     iny
        lda AL_2,y
        beq _l3
        cmp #'}'
        bne _ft
        iny
        .byte $2C               ; (bit: skip the ldy #0)
_l3     ldy #0
        tya
        clc
        adc #<AL_2
        pha
        lda #>AL_2
        adc #0
        tay
        pla
        jmp _l4
_l2     lda #<AL_2
        ldy #>AL_2
_l4     jsr ob_str
        ldy #3                  ; the description: after the name and the spaces
        lda (ZP_CT),y
        clc
        adc #4
        adc ZP_CT
        sta ZP_STR
        lda ZP_CT+1
        adc #0
        sta ZP_STR+1
        ldy #2                  ; an entry of the kind area is marked
        lda (ZP_CT),y
        eor #CA_ITEM | CA_AREA
        cmp #1
        lda #0
        rol a
        eor #1
        sta al_dir
        ldy #0
_w      lda (ZP_STR),y          ; the name of the entry
        beq _dd
        cmp #' '
        beq _sp
        iny
        bne _w
_sp     lda (ZP_STR),y          ; the spaces
        cmp #' '
        bne _dd
        iny
        bne _sp
_dd     tya
        clc
        adc ZP_STR
        pha
        lda ZP_STR+1
        adc #0
        tay
        pla
        jsr ob_str
        lda al_dir
        beq _nodir
        lda #<AL_D
        ldy #>AL_D
        jsr ob_str
_nodir  lda al_two
        beq _eol
        lda al_side
        eor #1
        sta al_side
        beq _eol                ; (the right column ends the line)
        lda #<s_t40
        ldy #>s_t40
        jsr ob_str
        jmp _next
_eol    lda #<AL_3
        ldy #>AL_3
        jsr ob_str
_next  lda ZP_CT
        clc
        adc al_rl
        sta ZP_CT
        bcc _rec
        inc ZP_CT+1
        jmp _rec
_done   lda al_side             ; a left column without a right one: end the line
        beq _dx
        lda #<AL_3
        ldy #>AL_3
        jmp ob_str
_dx     lda al_h                ; no entry shown at all: the note (the section ALN, blank in LOCAL: none)
        bne _dy
        lda #<AL_N
        ldy #>AL_N
        jmp ob_str
_dy     rts
s_t40       .byte $11, '.', '4', '0', '}', 0
s_t45       .byte $11, '.', '4', '5', '}', 0
al_two      .byte 0
al_side     .byte 0
