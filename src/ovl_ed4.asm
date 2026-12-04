; ovl_ed4.asm - the line editor's .Q: quote the last message this caller read (ED2.OVL chains here, op 1).
; The pointer file PTR of the account's mail folder (LOCAL/DATA/USERS/NNN/MAIL) names the message (five hex digits), M<digits>.TXT is read, and its
; lines go to the end of the text as "> line", under a "<name> wrote:" line. Colour markers are dropped.

        .enc "none"
        .include "states.asm"
OVL_BASE = $E000
        .include "edvars.asm"
SCR      = TR_BASE + ED_MAXTL   ; $9400-$98FF: the quoted lines are collected here first

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp q_entry
ED_COLOR = 0
        .include "edlib.asm"

q_entry jsr q_main
        clc
        rts

q_main  lda #0
        sta e_oi
        jsr ed_state_in
        ldx cur
        lda n_uidx,x
        sta q_acct
        jsr q_hh                ; the account's three digits in q_dir
        lda #<q_dir
        ldy #>q_dir
        jsr pf_cd
        bcs q_none
        lda #<q_ptr             ; the pointer file PTR
        ldx #>q_ptr
        jsr q_rd
        bcs q_none
        lda q_rl
        cmp #5
        bcc q_none
        lda #'M'
        sta q_fn
        ldx #4                  ; the five digits of the pointer are the ones of the file name
_d      lda TR_BASE,x
        sta q_fn+1,x
        dex
        bpl _d
        ldx #0
_x      lda q_ext,x
        sta q_fn+6,x
        beq _g2
        inx
        bne _x
_g2     lda #<q_fn
        ldx #>q_fn
        jsr q_rd
        bcs q_none
        jmp q_parse
q_none  lda #<m_none
        ldy #>m_none
        jsr ed_msg
q_fin   lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr ed_flush
        jmp ed_state_out

; q_hh: the account as three digits in q_dir
q_hh    lda q_acct
        ldx #0
_a      sec
        sbc #100
        bcc _b
        inx
        bcs _a
_b      adc #100
        pha
        txa
        clc
        adc #'0'
        sta q_dir+17
        pla
        ldx #0
_c      sec
        sbc #10
        bcc _d
        inx
        bcs _c
_d      adc #10
        pha
        txa
        clc
        adc #'0'
        sta q_dir+18
        pla
        clc
        adc #'0'
        sta q_dir+19
        rts

; q_rd: A/X = a file name in the current folder: read it to TR_BASE (q_rp = the end, q_rl = its length). C=1: not there
q_rd    sta q_np
        stx q_np+1
        lda #<TR_BASE
        sta q_rp
        lda #>TR_BASE
        sta q_rp+1
        lda #0
        sta q_rl
        sta q_rl+1
        ldx q_np
        ldy q_np+1
        lda #DA_READ
        jsr dos_open
        bcs _fail
_rd     lda #0
        ldx #1
        jsr dos_read
        lda uci_resp_len
        ora uci_resp_len+1
        beq _eof
        lda #0
        sta q_ci
        sta q_ch
_cp     lda q_ci
        cmp uci_resp_len
        bne _m
        lda q_ch
        cmp uci_resp_len+1
        beq _rd
_m      ldx q_ci
        lda q_ch
        bne _hi
        lda uci_resp,x
        jmp _st
_hi     lda uci_resp+256,x
_st     pha
        lda q_rp
        sta ZP_CT
        lda q_rp+1
        sta ZP_CT+1
        ldy #0
        pla
        sta (ZP_CT),y
        inc q_rp
        bne _n1
        inc q_rp+1
_n1     inc q_rl
        bne _n2
        inc q_rl+1
_n2     inc q_ci
        bne _cp
        inc q_ch
        jmp _cp
_eof    jsr dos_close
        clc
        rts
_fail   sec
        rts

; q_get: A = the next byte of the message, C=1 at its end
q_get   lda q_pp
        cmp q_rp
        bne _g
        lda q_pp+1
        cmp q_rp+1
        bne _g
        sec
        rts
_g      lda q_pp
        sta ZP_CT
        lda q_pp+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        inc q_pp
        bne _r
        inc q_pp+1
_r      clc
        rts
; q_more: C=1 when the message is used up
q_more  lda q_pp
        cmp q_rp
        bne _y
        lda q_pp+1
        cmp q_rp+1
        bne _y
        sec
        rts
_y      clc
        rts
; q_put: A = a byte for SCR (a CR counts a line); nothing is stored when SCR is full
q_put   sta q_pb
        lda q_wp+1
        cmp #$98
        bcs _x
        lda q_wp
        sta ZP_STR
        lda q_wp+1
        sta ZP_STR+1
        ldy #0
        lda q_pb
        sta (ZP_STR),y
        inc q_wp
        bne _c
        inc q_wp+1
_c      lda q_pb
        cmp #13
        bne _x
        inc q_cnt
_x      rts

q_parse lda #<TR_BASE
        sta q_pp
        lda #>TR_BASE
        sta q_pp+1
        lda #<SCR
        sta q_wp
        lda #>SCR
        sta q_wp+1
        lda #0
        sta q_cnt
        sta q_n
        ldx #6                  ; "From: "
_f      jsr q_get
        bcs _none
        dex
        bne _f
_nm     jsr q_get
        bcs _none
        cmp #13
        beq _nd
        cmp #$20
        bcc _nm
        jsr q_put
        jmp _nm
_nd     ldx #0
_w      lda q_wrote,x
        beq _wd
        jsr q_put
        inx
        bne _w
_wd     lda #13
        jsr q_put
        lda #13
        sta q_prev
_h      jsr q_get               ; to the empty line that ends the header
        bcs _none
        cmp #13
        bne _hn
        ldx q_prev
        cpx #13
        beq _body
_hn     sta q_prev
        jmp _h
_none   jmp q_none
_body   jsr q_more
        bcs q_ins
        lda #'>'
        jsr q_put
        lda #' '
        jsr q_put
        lda #0
        sta q_n
_bl     jsr q_get
        bcs _eol
        cmp #13
        beq _eol
        cmp #$20
        bcc _bl
        cmp #$80                ; (colour markers)
        bcs _bl
        ldx q_n
        cpx #74
        bcs _bl
        inc q_n
        jsr q_put
        jmp _bl
_eol    lda #13
        jsr q_put
        jmp _body

; the lines of SCR go to the end of the text
q_ins   jsr ed_load
        lda #<SCR
        sta q_lp
        lda #>SCR
        sta q_lp+1
_in     lda q_cnt
        beq _end
        ldy #0
_cl     sty q_y
        lda q_lp
        sta ZP_CT
        lda q_lp+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        inc q_lp
        bne _l1
        inc q_lp+1
_l1     ldy q_y
        cmp #13
        beq _le
        sta e_line,y
        iny
        bne _cl
_le     sty e_ll
        lda e_nl
        cmp #ED_MAXNL
        bcs _full
        tya
        sec
        adc e_tl
        sta q_t
        lda e_tl+1
        adc #0
        cmp #>ED_MAXTL
        bcs _full
        lda e_nl
        clc
        adc #1
        jsr ed_insert
        dec q_cnt
        jmp _in
_full   lda #<m_full
        ldy #>m_full
        jsr ed_msg
_end    jsr ed_store
        lda #<m_quoted
        ldy #>m_quoted
        jsr ed_msg
        jmp q_fin

q_acct  .byte 0
q_np    .word 0
q_rp    .word 0
q_rl    .word 0
q_ci    .byte 0
q_ch    .byte 0
q_pp    .word 0
q_wp    .word 0
q_lp    .word 0
q_cnt   .byte 0
q_n     .byte 0
q_prev  .byte 0
q_y     .byte 0
q_t     .byte 0
q_pb    .byte 0
q_fn    .fill 14, 0
q_dir   .null "LOCAL/DATA/USERS/000/MAIL"
q_ptr   .null "PTR"
q_ext   .null ".TXT"
q_wrote .null " wrote:"
m_none  .text "No message to quote.", 13, 0
m_full  .text "The text is full.", 13, 0
m_quoted .text "Quoted.", 13, 0
