; ovl_areaed3.asm - AREAED3.OVL: the questions that follow the name of an add or a change in the area editor (A, AL, AD, AB, AT): the title is kept in the REU,
; the levels are asked (read, and for a base write too), then "Are you sure? (y/N)": nothing is made before the key Y. Removing is AREADEL.OVL.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp a3_entry

PB      = $9880                 ; (the scratch path of AREAED.OVL: the operand text for cmd_opp stays there while the window changes)
SV      = $98D0                 ; the state of the questions of this node (17 bytes, saved in rg_pw), as in ovl_areaed.inc
LIN     = $98E4                 ; the key typed (AREAED.OVL op 9 put it there)

a3_entry lda ovl_op

; ---- the confirmation of an add (A, AL, AD, AB in a list of AREAED.OVL): nothing is made before the key Y.
; op 4: the title was the last answer (A, AL, AT): it waits in the REU (the page of this node's folders, byte 200 on), the level is asked (SV+15 = the command + 1)
; op 5: a level was answered (LIN: 0-3, nothing keeps the one shown; SV+15 = 1, 2 the level to read, 3, 4 the level to write: a base asks both): it goes after the name in SV ("NAME 1/2"), then the question "Create it?" (one key)
; op 6: the key: Y makes the arguments NAME level title and has AREAED.OVL run the command (op 5), anything else is not confirmed (op 6)
        cmp #5
        beq a3_5
        cmp #6
        beq a3_6
        lda #0
        sta LIN+40
        lda #RC_STASH
        jsr a3_tp
        ldx SV
        cpx #2
        bne _ad
        lda #0                  ; AT: the entry is read first with nothing to change (AREAED op 7), for its levels and kind
        sta LIN
        lda #OVL_AREAED
        ldx #7
        bne a3_ch
_ad     inx
        stx SV+15
        lda #1
        sta SV+14
        lda #7
        sta SV
        lda #0
        sta SV+1
a3_pr   lda #OVL_AREAED         ; (AREAED.OVL op 4: the question)
        ldx #4
a3_ch   sta ov_chain
        stx ov_chain+1
        clc
        rts
a3_5    lda LIN
        bne _w
        lda SV+14
        clc
        adc #'0'
        sta LIN
        lda #0
        sta LIN+1
        lda LIN
_w      cmp #'0'
        bcc _bad
        cmp #'4'
        bcs _bad
        ldx LIN+1
        bne _bad
        pha
        ldy #2
_pf     lda SV,y
        beq _pg
        iny
        bne _pf
_pg     lda SV+15               ; bits 0-1: 1 A, 2 AL, 3 AT; bit 2: the level to write is being asked; bit 3: AT of a base
        and #4
        beq _sp
        lda #'/'
        bne _wr
_sp     lda #' '
_wr     sta SV,y
        iny
        pla
        sta SV,y
        iny
        pha
        lda #0
        sta SV,y
        pla
        sec
        sbc #'0'                ; the level (to read, when that is what was asked)
        tay
        ldx SV+15
        txa
        and #4
        bne _cs                 ; (the level to write was answered)
        txa
        and #3
        cmp #3
        beq _at
        lda SV+16               ; an add: only a base asks the level to write (it keeps the level to read, at least 1)
        cmp #3
        bne _cs
        tya
        bne _kp
        lda #1
        bne _kp
_at     txa                     ; AT: only a base; its own level to write is kept, if it has one
        and #8
        beq _cs
        lda SV+13
        bpl _kp
        tya
_kp     sta SV+14
        lda SV+15
        ora #4
        sta SV+15
        jmp a3_pr
_cs     lda #9
        sta SV
        lda #0
        sta SV+1
        ldx cur
        lda #4
        sta n_ask,x
        jmp a3_pr
_bad    lda #<m_badlv
        ldy #>m_badlv
        jsr put_ae              ; (the section AEBADLV of the AREAED module: its text is in bi_gstr + 8 * 32)
        lda #<(bi_gstr + 8 * 32)
        ldy #>(bi_gstr + 8 * 32)
        ldx cur
        jsr node_puts
        ldx cur
        lda #<m_crlf
        ldy #>m_crlf
        jsr node_puts
        jmp a3_pr
a3_6    lda SV                  ; (also the key of "Delete the files too?": AREADEL.OVL op 2)
        cmp #9
        beq _k9
        lda #OVL_AREADEL
        ldx #2
        bne a3_ch
_k9     lda LIN
        and #$DF
        cmp #'Y'
        beq _ey
        lda #'N'
_ey     pha
        ldx cur
        cmp #'Y'
        beq _sy
        lda #<m_no              ; the answer is shown as a word and the line ends: Yes, or No for any other key
        ldy #>m_no
        bne _sp
_sy     lda #<m_yes
        ldy #>m_yes
_sp     jsr yn_put
        pla
        cmp #'Y'
        beq _go
        sta LIN                 ; (N: AREAED.OVL op 5 says Cancelled.)
        bne a3_sd
_go     lda #RC_FETCH
        jsr a3_tp
        ldy #0
_c1     lda SV+2,y
        beq _c2
        sta cmd_arg,y
        iny
        bne _c1
_c2     lda #' '
        sta cmd_arg,y
        iny
        ldx #0
_c3     lda LIN,x
        beq _c4
        cpy #CMD_ARGMAX
        bcs _c4
        sta cmd_arg,y
        iny
        inx
        bne _c3
_c4     lda #0
        sta cmd_arg,y
        sta LIN                 ; (0: AREAED.OVL op 5 runs the command)
a3_sd   lda #OVL_AREAED
        ldx #5
        bne a3_ch
; a3_tp: A = RC_STASH / RC_FETCH: the title (LIN, 41 bytes) <-> the page of the REU where this node's folders are kept (byte 200 on)
a3_tp   pha
        lda #<LIN
        sta reu_c64
        lda #>LIN
        sta reu_c64+1
        lda #200
        sta reu_off
        lda #41
        sta reu_len
        lda #0
        sta reu_len+1
        lda bk_off
        asl a
        asl a
        clc
        adc #48
        adc cur
        sta reu_off+1
        lda #LST_BANK + 1
        sta reu_bank
        pla
        jmp reu_do
m_badlv .null "AEBADLV"
m_crlf  .byte 13, 10, 0
m_yes   .null "Yes", 13, 10
m_no    .null "No", 13, 10

; yn_put: the word Yes or No (ASCII in this overlay) to the caller, in the letters of the caller's terminal: a PETSCII caller shows ASCII letters with the case turned
; round (Yes -> yES), as the text of the screens is converted (mci.asm mc_xlate) and this is not. AY = the string.
yn_put  sta ZP_STR
        sty ZP_STR+1
        ldx cur
        lda mc_term,x
        tax                     ; X = the terminal
        ldy #0
_yc     lda (ZP_STR),y
        beq _yd
        cpx #TERM_PET
        bne _ys
        cmp #'A'
        bcc _ys
        cmp #'Z'+1
        bcs _yl
        clc
        adc #$80
        bne _ys
_yl     cmp #'a'
        bcc _ys
        cmp #'z'+1
        bcs _ys
        sec
        sbc #$20
_ys     sta bi_gstr + 8 * 32,y
        iny
        bne _yc
_yd     sta bi_gstr + 8 * 32,y
        ldx cur
        lda #<(bi_gstr + 8 * 32)
        ldy #>(bi_gstr + 8 * 32)
        jmp node_puts
