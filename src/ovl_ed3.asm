; ovl_ed3.asm - the line editor's help and its .Q (ED2.OVL chains here for H, ? and Q).
;
; ED2.OVL chains here (core ov_run) with ovl_op 1 (help: start), 4 (a key while a help question is open) and 7 (.Q: quote the
; last message this caller read: the pointer file PTR of the account's mail folder (LOCAL/USERS/NNN/MAIL) names the message
; (five hex digits), M<digits>.TXT is read, and its lines go to the end of the text as "> line", under a "<name> wrote:" line;
; colour markers are dropped). (The quote was its own overlay, ED4.OVL, until 2026-12-07: its slot is free.)
; The help file SYSTEM/EDITOR/HELP.TXT is shown page by page: a line that starts with @ ends a page, the rest of it
; is the question that asks for the next page.

        .enc "none"
        .include "states.asm"
OVL_BASE = $E000
        .include "edvars.asm"
SCR      = TR_BASE + ED_MAXTL   ; $9400-$98FF: the quoted lines are collected here first
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp e3_entry
ED_COLOR = 1
        .include "msgmac.inc"
        .include "edlib.asm"

e3_entry
        jsr e3_main
        clc
        rts
e3_main lda ovl_op
        cmp #8
        beq m_mci
        cmp #7
        bne _h
        jmp q_main              ; (q_main reads the state itself)
_h      jsr ed_state_in
        lda ovl_op
        cmp #4
        beq e2_hkey
        lda #0
        sta e_hp
        sta e_len
        jmp e2_page
; --- op 8: .M, the lines of the range (e_set) through MCI as the visual editor's preview does ---
; The lines of the range are packed to the start of TR_BASE (the copy of the text there is not stored again), the CR of a line
; becomes a line feed (MCI skips the CR), ^Y and ^Q become the command characters \ and {.
m_mci   jsr ed_state_in
        jsr ed_load
        lda #<TR_BASE
        sta ZP_STR
        sta ZP_SRC
        lda #>TR_BASE
        sta ZP_STR+1
        sta ZP_SRC+1
        lda #<TR_BASE
        clc
        adc e_tl
        sta m8_end
        lda #>TR_BASE
        adc e_tl+1
        sta m8_end+1
        lda #1
        sta m8_ln
_nl     lda m8_ln
        jsr ed_bit
        sta m8_sel
_by     lda ZP_STR
        cmp m8_end
        bne _m
        lda ZP_STR+1
        cmp m8_end+1
        beq _go
_m      ldy #0
        lda (ZP_STR),y
        sta m8_t
        inc ZP_STR
        bne _i
        inc ZP_STR+1
_i      lda m8_sel
        beq _s
        lda m8_t
        cmp #13
        bne _c1
        lda #10
        bne _w
_c1     cmp #$19
        bne _c2
        lda #$5C
        bne _w
_c2     cmp #$11
        bne _w
        lda #'{'
_w      sta (ZP_SRC),y
        inc ZP_SRC
        bne _s
        inc ZP_SRC+1
_s      lda m8_t
        cmp #13
        bne _by
        inc m8_ln
        jmp _nl
_go     ldy #2                  ; the text ends with the MCI command q1, which sets MCI back for typing
_ap     lda m8_q,y
        sta (ZP_SRC),y
        dey
        bpl _ap
        lda ZP_SRC
        clc
        adc #3
        sta ZP_SRC
        bcc _q1
        inc ZP_SRC+1
_q1     lda #<TR_BASE
        sta ms_lo
        lda #>TR_BASE
        sta ms_hi
        lda ZP_SRC
        sec
        sbc #<TR_BASE
        sta ms_len_lo
        lda ZP_SRC+1
        sbc #>TR_BASE
        sta ms_len_hi
        ldx cur
        lda bstate,x
        sta want
        lda #1
        sta fromb
        jsr begin_screen
        jsr run_sync
        jmp e2_fin
m8_q    .byte $5C, 'q', '1'
m8_end  .word 0
m8_ln   .byte 0
m8_sel  .byte 0
m8_t    .byte 0

e2_done jsr ed_flush
        jmp ed_state_out
e2_fin  lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        beq e2_done

; e2_page: page e_hp of the help file; a question follows it unless it was the last page
e2_page lda #<n_dir
        ldy #>n_dir
        jsr pf_cd
        bcs _nf
        lda #<TR_BASE
        sta e_rp
        lda #>TR_BASE
        sta e_rp+1
        jsr e2_rd
        bcs _nf
        lda #<TR_BASE           ; e_pp = the start of the page wanted
        sta e_pp
        lda #>TR_BASE
        sta e_pp+1
        lda e_hp
        sta e_k
_sk     lda e_k
        beq _show
        jsr e2_nextat           ; to the line after the next @ line
        bcs _past
        dec e_k
        jmp _sk
_past   dec e_hp                ; no such page: the last one was the end
        jmp e2_fin
_show   lda #13
        jsr ed_pc
_pl     jsr e2_more
        bcs _fin                ; the end of the text: the last page
        jsr e2_peek
        cmp #'@'
        beq _q
_ln     jsr e2_get
        bcs _fin
        sta e_t
        jsr ed_pc
        lda e_t
        cmp #13
        bne _ln
        jmp _pl
_q      jsr e2_adv              ; the question: the rest of the @ line
_qc     jsr e2_get
        bcs _qe
        cmp #13
        beq _qe
        cmp #10
        beq _qc
        jsr ed_pc
        jmp _qc
_qe     lda #<m_more
        ldy #>m_more
        jsr ed_msg
        lda #3                  ; a single key: back to this overlay, op 4
        sta e_mode
        lda #4
        sta e_step
        lda #OVL_ED3
        sta e_ovl
        jmp e2_done
_fin    jmp e2_fin
_nf     lda #<m_nohelp
        ldy #>m_nohelp
        jsr ed_msg
        jmp e2_fin

; e2_more: C=1 when e_pp is at the end of the text
e2_more lda e_pp
        cmp e_rp
        bne _m
        lda e_pp+1
        cmp e_rp+1
        beq _e
_m      clc
        rts
_e      sec
        rts
; e2_get: the next byte of the text in A (C=1 at the end)
e2_get  jsr e2_more
        bcs e2_rts
        jsr e2_peek
e2_adv  inc e_pp
        bne _a
        inc e_pp+1
_a      clc
e2_rts  rts
e2_peek lda e_pp
        sta ZP_CT
        lda e_pp+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        rts
; e2_nextat: e_pp goes past the next line that starts with @ (and that line); C=1 when there is none
e2_nextat
_l      jsr e2_more
        bcs e2_rts2
        jsr e2_peek
        pha
_s      jsr e2_get              ; to the end of this line
        bcs _x
        cmp #13
        bne _s
        pla
        cmp #'@'
        bne _l
        clc
        rts
_x      pla
e2_rts2 sec
        rts

; e2_rd: the file HELP.TXT (in the current folder) to e_rp (the end afterwards)
e2_rd   lda #DA_READ
        ldx #<n_file
        ldy #>n_file
        jsr dos_open
        bcs _fail
_rd     lda #0
        ldx #1
        jsr dos_read
        lda uci_resp_len
        ora uci_resp_len+1
        beq _eof
        lda #0
        sta e_ci
        sta e_ch
_cp     lda e_ci
        cmp uci_resp_len
        bne _m
        lda e_ch
        cmp uci_resp_len+1
        beq _rd
_m      ldx e_ci
        lda e_ch
        bne _hi
        lda uci_resp,x
        jmp _st
_hi     lda uci_resp+256,x
_st     cmp #13                 ; (lines end with a LF in the file: a CR here)
        beq _n2
        cmp #10
        bne _sp
        lda #13
_sp     pha
        lda e_rp
        sta ZP_CT
        lda e_rp+1
        sta ZP_CT+1
        ldy #0
        pla
        sta (ZP_CT),y
        inc e_rp
        bne _n1
        inc e_rp+1
_n1     inc e_ci
        bne _cp
        inc e_ch
        jmp _cp
_n2     jmp _n1
_eof    jsr dos_close
        clc
        rts
_fail   sec
        rts


e2_hkey lda lc
        and #$5F
        cmp #'Y'
        bne _no
        lda #<m_yes
        ldy #>m_yes
        jsr ed_msg
        inc e_hp
        jmp e2_page
_no     lda #<m_no
        ldy #>m_no
        jsr ed_msg
        jmp e2_fin

e_rp    .word 0
e_pp    .word 0
e_ci    .byte 0
e_ch    .byte 0
n_dir   .null "SYSTEM/EDITOR"
n_file  .null "HELP.TXT"
m_name  .text "Help", 13, 0
m_more
        #named "EDMORE"
m_yes
        #named "EDYES"
m_no
        #named "EDNO"
m_nohelp
        #named "EDNOHELP"

; --- .Q ---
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
        sta q_dir+11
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
        sta q_dir+12
        pla
        clc
        adc #'0'
        sta q_dir+13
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
q_dir   .null "PROF/USERS/000/MAIL"
q_ptr   .null "PTR"
q_ext   .null ".TXT"
q_wrote .null " wrote:"
m_none
        #named "EDNOQUOTE"
m_full
        #named "EDFULL"
m_quoted
        #named "EDQUOTED"
msg_flush = ed_flush
MSG_DEF = SCR_PROMPT        ; the messages are sections of the MAIN module (EDxxx)
        .include "msg.inc"
