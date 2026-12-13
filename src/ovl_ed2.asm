; ovl_ed2.asm - the line editor's second overlay: help and the further dot commands.
;
; ED.OVL chains here (core ov_run) with ovl_op:
;   2  e_xc is the letter typed after "Command: ": H ? F C K $ J > M are ours, anything else takes "Command: " back
;   3  an Enter on a line ".X args" ED.OVL does not know (X in e_line + 1, the arguments from e_line + 2)
;   4  a key (lc) while a help question is open
;   5  a line (e_line, e_len) the overlay asked for (e_ps says which question)
;   6  a key (lc) the overlay asked for (J: the justify mode)
; The text is in REU bank 12 as for ED.OVL; a command that reads or changes it loads it into TR_BASE with ed_load.
; The help file SYSTEM/EDITOR/HELP.TXT is shown page by page: a line that starts with @ ends a page, the rest of it is
; the question that asks for the next page.

        .enc "none"
        .include "states.asm"
OVL_BASE = $E000
        .include "edvars.asm"
SCR      = TR_BASE + ED_MAXTL   ; $9400-$99DF: lines being copied
SCRBM    = $99E0                ; the range of a command, saved while a line is replaced (32 bytes)

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp e2_entry
ED_COLOR = 1
        .include "msgmac.inc"
        .include "edlib.asm"

e2_entry
        jsr e2_main
        clc
        rts
e2_main lda #0
        sta e_oi
        lda ovl_op
        pha
        jsr ed_state_in
        pla
        cmp #2
        beq e2_cmd
        cmp #3
        beq e2_run
        cmp #5
        beq e2_ans
        cmp #6
        beq e2_jkey
        rts
e2_done jsr ed_flush
        jmp ed_state_out
e2_fin  lda #0                  ; the command is over: typing again
        sta e_mode
        sta e_ovl
        sta e_len
        beq e2_done

; --- op 2: the letter after "Command: " ---
e2_cmd  lda e_xc
        ldx #0
_f      lda e2_let,x
        beq _bad
        cmp e_xc
        beq _ok
        inx
        bne _f
_bad    lda #9                  ; not a command: "Command: " goes
        sta e_bc
_e      jsr ed_bsecho
        dec e_bc
        bne _e
        jmp e2_fin
_ok     stx e_ia
        stx e_ix
        lda e_xc
        sta e_line+1
        lda #2
        sta e_len
        ldx #0
_sk     lda e_ix
        beq _pn
        dec e_ix
_sn     lda e2_nm,x
        inx
        cmp #0
        bne _sn
        beq _sk
_pn     stx e_ix
        ldy #0
_cn     lda e2_nm,x
        beq _cd
        inx
        iny
        bne _cn
_cd     sty e_nm
        lda e_ix
        clc
        adc #<e2_nm
        pha
        lda #>e2_nm
        adc #0
        tay
        pla
        jsr ed_msg
        ldx e_ia
        lda e2_arg,x
        beq _now
        lda #' '                ; a range may follow, then Enter
        jsr ed_pc
        inc e_nm
        jmp e2_done
_now    jmp e2_done             ; (the name is on the screen: Enter runs it, as for every dot command)

; --- op 3: run the command in e_line + 1 ---
e2_run  lda e_line+1
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        sbc #$1F
_u      sta e_xc
        ldx #0
_f      lda e2_let,x
        beq _no
        cmp e_xc
        beq _go
        inx
        bne _f
_no     jmp e2_fin
_go     txa
        asl a
        tax
        lda e2_jt,x
        sta e_jp
        lda e2_jt+1,x
        sta e_jp+1
        jmp (e_jp)

; e2_rng: A = the default (0 all lines, 1 the last, 2 the first): the range in e_line + 2 -> e_set, e_cnt, e_first. C=1: no text
e2_rng  pha
        lda e_nl
        bne _t
        pla
        lda #<m_none
        ldy #>m_none
        jsr ed_msg
        sec
        rts
_t      jsr ed_range
        pla
        ldx e_cnt
        bne _ok
        cmp #1
        beq _last
        cmp #2
        beq _first
        jsr ed_all
        lda #1
        sta e_first
        bne _ok
_last   lda e_nl
        bne _one
_first  lda #1
_one    sta e_first
        jsr ed_setbit
        inc e_cnt
_ok     clc
        rts

; e2_ask: AY = the question, X = e_ps: a line comes back as op 5.  e2_askk: the same for a single key (op 6)
e2_ask  stx e_ps
        jsr ed_msg
        lda #2
        sta e_mode
        lda #5
        bne e2_aq
e2_askk stx e_ps
        jsr ed_msg
        lda #3
        sta e_mode
        lda #6
e2_aq   sta e_step
        lda #OVL_ED2
        sta e_ovl
        lda #0
        sta e_len
        jmp e2_done

; --- op 5: the answer line ---
e2_ans  lda e_ps
        cmp #1
        beq a_find
        cmp #2
        beq a_copy
        cmp #3
        beq a_s1
        cmp #4
        beq a_s2
        cmp #5
        beq a_margin
        jmp e2_fin

; e2_str: the line typed -> e_s1 (A = 0, upper case, the text searched for) or e_s2 (A = 1): zero ended, e_pl = its length
e2_str  sta e_t2
        ldx #0
        lda e_t2
        beq _b
        ldx #e_s2-e_s1
_b      ldy #0
_c      cpy e_len
        bcs _e
        cpy #22
        bcs _e
        lda e_line,y
        sta e_t
        lda e_t2
        bne _st
        lda e_t
        cmp #'a'
        bcc _st
        cmp #'z'+1
        bcs _st
        sbc #$1F
        sta e_t
_st     lda e_t
        sta e_s1,x
        inx
        iny
        bne _c
_e      lda #0
        sta e_s1,x
        lda e_t2
        bne _r
        sty e_pl
_r      rts

; --- F: find ---
f_cmd   lda #0
        jsr e2_rng
        bcc _a
        jmp e2_fin
_a      lda #<m_find
        ldy #>m_find
        ldx #1
        jmp e2_ask
a_find  lda #0
        jsr e2_str
        lda e_pl
        bne _s
        jmp e2_fin
_s      jsr e2_start            ; the text to e_lp
        lda #0
        sta e_hits
_ln     jsr e2_next
        bcs _end
        jsr e2_find
        bcc _sk
        inc e_hits
        lda e_li
        jsr ed_dec
        lda #<m_colon
        ldy #>m_colon
        jsr ed_msg
        jsr e2_pline
        jmp _ln
_sk     jsr e2_skip
        jmp _ln
_end    lda e_hits
        bne _d
        lda #<m_nf
        ldy #>m_nf
        jsr ed_msg
_d      jmp e2_fin

; e2_start: the text into TR_BASE, e_lp at its start, e_li = 0
e2_start
        jsr ed_load
        lda #<TR_BASE
        sta e_lp
        lda #>TR_BASE
        sta e_lp+1
        lda #0
        sta e_li
        rts
; e2_next: the next line of the range: e_li = its number; C=1: no more (e_lp passes the lines that are not in the range)
e2_next inc e_li
        lda e_li
        cmp e_nl
        beq _g
        bcs _no
_g      jsr ed_bit
        bne _in
        jsr e2_skip
        jmp e2_next
_in     clc
        rts
_no     sec
        rts
; e2_skip: e_lp goes to the start of the next line
e2_skip jsr e2_lget
        cmp #13
        bne e2_skip
        rts
; e2_lget: A = the byte at e_lp, which moves on
e2_lget lda e_lp
        sta ZP_CT
        lda e_lp+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        inc e_lp
        bne _r
        inc e_lp+1
_r      rts
; e2_pline: the line at e_lp is shown, e_lp moves on
e2_pline
        jsr e2_lget
        cmp #13
        beq _d
        jsr ed_pc
        jmp e2_pline
_d      lda #13
        jmp ed_pc
; e2_find: C=1 when the text e_s1 (upper case) is in the line at e_lp (case is ignored)
e2_find lda e_lp
        sta ZP_CT
        lda e_lp+1
        sta ZP_CT+1
_q      jsr e2_here
        bcs _y
        ldy #0
        lda (ZP_CT),y
        cmp #13
        beq _n
        inc ZP_CT
        bne _q
        inc ZP_CT+1
        bne _q
_n      clc
        rts
_y      sec
        rts
; e2_here: C=1 when e_s1 is at ZP_CT
e2_here ldy #0
_c      lda e_s1,y
        beq _y
        sta e_t
        lda (ZP_CT),y
        cmp #13
        beq _n
        cmp #'a'
        bcc _f
        cmp #'z'+1
        bcs _f
        sbc #$1F
_f      cmp e_t
        bne _n
        iny
        bne _c
_n      clc
        rts
_y      sec
        rts

; --- M: read through MCI (ED3.OVL op 8) ---
m_cmd   lda #0
        jsr e2_rng
        bcc _a
        jmp e2_fin
_a      lda #8
        jmp h_go

; --- C: copy lines before a line ---
c_cmd   lda #0
        jsr e2_rng
        bcc _a
        jmp e2_fin
_a      lda #<m_copyq
        ldy #>m_copyq
        ldx #2
        jmp e2_ask
a_copy  lda #0                  ; the line number (none: at the end)
        ldy e_len
        beq _n0
        ldy #0
        jsr ed_num
_n0     sta e_tgt
        beq _e
        cmp e_nl
        beq _t
        bcc _t
_e      lda e_nl
        clc
        adc #1
        sta e_tgt
_t      jsr e2_start            ; the lines of the range go to SCR
        lda #<SCR
        sta e_wp
        lda #>SCR
        sta e_wp+1
        lda #0
        sta e_cc
_ln     jsr e2_next
        bcs _go
        lda e_wp+1              ; room for 80 more?
        cmp #$99
        bcc _ok
        lda #<m_toomany
        ldy #>m_toomany
        jsr ed_msg
        jmp e2_fin
_ok     inc e_cc
_by     jsr e2_lget
        ldy #0
        sta e_t
        lda e_wp
        sta ZP_STR
        lda e_wp+1
        sta ZP_STR+1
        lda e_t
        sta (ZP_STR),y
        inc e_wp
        bne _n1
        inc e_wp+1
_n1     lda e_t
        cmp #13
        bne _by
        jmp _ln
_go     lda #<SCR               ; now they go in, one after the other
        sta e_lp
        lda #>SCR
        sta e_lp+1
_in     lda e_cc
        beq _end
        ldy #0                  ; the line -> e_line
_cl     sty e_ia
        jsr e2_lget
        ldy e_ia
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
        sta e_t
        lda e_tl+1
        adc #0
        cmp #>ED_MAXTL
        bcs _full
        lda e_tgt
        jsr ed_insert
        inc e_tgt
        dec e_cc
        jmp _in
_full   lda #<m_full
        ldy #>m_full
        jsr ed_msg
_end    jsr ed_store
        lda #<m_copied
        ldy #>m_copied
        jsr ed_msg
        jmp e2_fin

; --- K: replace lines (ED.OVL deletes them and takes the typing) ---
k_cmd   lda #1
        jsr e2_rng
        bcc _a
        jmp e2_fin
_a      lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr ed_flush
        jsr ed_state_out
        lda #OVL_ED
        sta ov_ns
        lda #3
        sta ov_no
        rts

; --- $: search and replace ---
s_cmd   lda #0
        jsr e2_rng
        bcc _a
        jmp e2_fin
_a      lda #<m_search
        ldy #>m_search
        ldx #3
        jmp e2_ask
a_s1    lda #0
        jsr e2_str
        lda e_pl
        bne _a
        jmp e2_fin
_a      lda #<m_with
        ldy #>m_with
        ldx #4
        jmp e2_ask
a_s2    lda #1
        jsr e2_str
        ldy #0                  ; (the overlay's variables do not survive a chain: the length of the search text again)
_ln0    lda e_s1,y
        beq _l0
        iny
        bne _ln0
_l0     sty e_pl
        jsr e2_start
        lda #0
        sta e_hits
        sta e_hits+1
_ln     jsr e2_next
        bcs _end
        jsr e2_subst
        jmp _ln
_end    jsr ed_store
        lda e_hits
        jsr ed_dec
        lda #<m_repl
        ldy #>m_repl
        jsr ed_msg
        jmp e2_fin

; e2_subst: the line at e_lp: every e_s1 becomes e_s2. A line that changed goes in again (same number)
e2_subst
        lda e_lp
        sta e_ls
        lda e_lp+1
        sta e_ls+1
        sta ZP_CT+1
        lda e_lp
        sta ZP_CT
        ldx #0                  ; x = the new line
        stx e_nch
_s      ldy #0
        lda (ZP_CT),y
        cmp #13
        beq _done
        jsr e2_here
        bcc _cp
        ldy #0                  ; the new text
_r      lda e_s2,y
        beq _rd
        cpx #78
        bcs _bad
        sta e_line,x
        inx
        iny
        bne _r
_rd     lda ZP_CT
        clc
        adc e_pl
        sta ZP_CT
        bcc _r2
        inc ZP_CT+1
_r2     inc e_nch
        jmp _s
_cp     ldy #0
        lda (ZP_CT),y
        cpx #78
        bcs _bad
        sta e_line,x
        inx
        inc ZP_CT
        bne _s
        inc ZP_CT+1
        jmp _s
_bad    lda #0                  ; too long: the line stays
        sta e_nch
_done   lda e_nch
        beq _same
        stx e_ll
        clc
        lda e_hits
        adc e_nch
        sta e_hits
        jsr e2_swap
        lda e_ls                ; e_lp: behind the new line
        clc
        adc e_ll
        sta e_lp
        lda e_ls+1
        adc #0
        sta e_lp+1
        inc e_lp
        bne _x
        inc e_lp+1
_x      rts
_same   lda e_ls
        sta e_lp
        lda e_ls+1
        sta e_lp+1
        jmp e2_skip

; e2_swap: line e_li becomes e_line (e_ll long); the range is kept
e2_swap ldx #31
_a      lda e_set,x
        sta SCRBM,x
        dex
        bpl _a
        lda e_li
        jsr ed_delone
        lda e_li
        jsr ed_insert
        ldx #31
_b      lda SCRBM,x
        sta e_set,x
        dex
        bpl _b
        rts

; --- >: the right margin ---
g_cmd   lda #<m_margin
        ldy #>m_margin
        ldx #5
        jmp e2_ask
a_margin
        lda e_len
        beq _bad
        ldy #0
        jsr ed_num
        cmp #20
        bcc _bad
        cmp #77
        bcs _bad
        sta e_cols
        lda #<m_mset
        ldy #>m_mset
        jsr ed_msg
        lda e_cols
        jsr ed_dec
        lda #13
        jsr ed_pc
_bad    jmp e2_fin

; --- J: justify ---
j_cmd   lda #0
        jsr e2_rng
        bcc _a
        jmp e2_fin
_a      lda #<m_just
        ldy #>m_just
        ldx #6
        jmp e2_askk
e2_jkey lda lc
        and #$5F
        sta e_xc
        ldx #0
_f      lda m_jk,x
        beq _no
        cmp e_xc
        beq _ok
        inx
        bne _f
_no     lda #<m_no
        ldy #>m_no
        jsr ed_msg
        jmp e2_fin
_ok     stx e_ia
        lda e_xc                ; the letter and a new line
        jsr ed_pc
        lda #13
        jsr ed_pc
        jsr e2_start
_ln     jsr e2_next
        bcs _end
        jsr e2_just
        jmp _ln
_end    jsr ed_store
        jmp e2_fin

; e2_just: the line at e_lp is justified by mode e_ia (R L C E P I U) and goes back
e2_just lda e_lp
        sta e_ls
        lda e_lp+1
        sta e_ls+1
        sta ZP_CT+1
        lda e_lp
        sta ZP_CT
        ldy #0                  ; the line -> e_src, e_sl = its length
_g      lda (ZP_CT),y
        cmp #13
        beq _e
        sta e_src,y
        iny
        cpy #78
        bcc _g
_e      sty e_sl
        jsr e2_jline            ; -> e_line, e_ll
        lda e_ls                ; (the old line is e_sl + 1 long)
        sta e_lp
        lda e_ls+1
        sta e_lp+1
        lda e_ll
        cmp e_sl
        bne _sw
        ldy #0                  ; the same: nothing to do
_c      cpy e_sl
        beq _same
        lda e_line,y
        cmp e_src,y
        bne _sw
        iny
        bne _c
_same   jmp e2_skip
_sw     lda e_tl                ; room for the difference?
        clc
        adc e_ll
        sta e_t
        lda e_tl+1
        adc #0
        sta e_t2
        lda e_t
        sec
        sbc e_sl
        lda e_t2
        sbc #0
        cmp #>ED_MAXTL
        bcs _skip
        jsr e2_swap
        lda e_ls
        clc
        adc e_ll
        sta e_lp
        lda e_ls+1
        adc #0
        sta e_lp+1
        inc e_lp
        bne _r
        inc e_lp+1
_r      rts
_skip   jmp e2_skip

; e2_jline: e_src (e_sl) -> e_line (e_ll) as mode e_ia says
e2_jline
        ldx e_ia
        lda #0
        sta e_ll
        cpx #5                  ; I: a space in front
        beq _ind
        cpx #6                  ; U: the first space goes
        beq _unind
        jsr e2_trim             ; e_b0 = the first letter, e_b1 = past the last
        lda e_b1
        sec
        sbc e_b0
        sta e_bl                ; the body
        ldx e_ia
        cpx #1                  ; L
        beq _body
        cpx #4                  ; P
        beq _pack
        cpx #3                  ; E
        beq _exp
        lda e_cols              ; R and C: spaces in front
        sec
        sbc e_bl
        bcs _p
        lda #0
_p      cpx #2
        bne _pad
        lsr a
_pad    sta e_k
        ldx #0
_ps     cpx e_k
        beq _pd
        lda #' '
        sta e_line,x
        inx
        bne _ps
_pd     stx e_ll
_body   ldy e_b0
_bc     cpy e_b1
        bcs _bd
        lda e_src,y
        ldx e_ll
        sta e_line,x
        inc e_ll
        iny
        bne _bc
_bd     rts
_ind    lda e_sl
        cmp #78
        bcs _same
        lda #' '
        sta e_line
        inc e_ll
        ldy #0
_ic     cpy e_sl
        bcs _bd
        lda e_src,y
        ldx e_ll
        sta e_line,x
        inc e_ll
        iny
        bne _ic
_unind  ldy #0
        lda e_sl
        beq _same
        lda e_src
        cmp #' '
        bne _same
        iny
        bne _ic2
_ic2    cpy e_sl
        bcs _bd
        lda e_src,y
        ldx e_ll
        sta e_line,x
        inc e_ll
        iny
        bne _ic2
_same   ldy #0                  ; unchanged
        sty e_ll
_sc     cpy e_sl
        bcs _bd
        lda e_src,y
        sta e_line,y
        iny
        sty e_ll
        bne _sc
_pack   jsr e2_packed           ; the body with single spaces -> e_line
        rts
_exp    jsr e2_packed
        lda e_ll
        sta e_bl
        lda e_cols
        sec
        sbc e_bl
        bcc _bd
        beq _bd
        sta e_x                 ; the spaces to add
        ldy #0                  ; the gaps
        ldx #0
_g1     cpy e_ll
        bcs _g2
        lda e_line,y
        cmp #' '
        bne _g1n
        inx
_g1n    iny
        bne _g1
_g2     stx e_gp
        txa
        beq _bd                 ; no gaps
        ldy #0                  ; q = x / gaps, r = x mod gaps
        lda e_x
_dv     cmp e_gp
        bcc _dd
        sbc e_gp
        iny
        bne _dv
_dd     sta e_r
        sty e_q
        ldx e_ll                ; copy e_line to e_src from the end, so that it can be rebuilt
        stx e_sl
        ldy #0
_sv     lda e_line,y
        sta e_src,y
        iny
        cpy e_sl
        bcc _sv
        lda #0
        sta e_ll
        ldy #0
_rb     cpy e_sl
        bcs _bd
        lda e_src,y
        ldx e_ll
        sta e_line,x
        inc e_ll
        cmp #' '
        bne _rn
        lda e_q                 ; a gap: q more spaces, one more for the first r gaps
        sta e_k
        lda e_r
        beq _qs
        dec e_r
        inc e_k
_qs     lda e_k
        beq _rn
        ldx e_ll
        lda #' '
        sta e_line,x
        inc e_ll
        dec e_k
        jmp _qs
_rn     iny
        bne _rb
; e2_trim: e_b0 = the first character that is not a space of e_src, e_b1 = past the last
e2_trim ldy #0
_a      cpy e_sl
        bcs _e
        lda e_src,y
        cmp #' '
        bne _e
        iny
        bne _a
_e      sty e_b0
        ldy e_sl
_b      cpy e_b0
        beq _f
        lda e_src-1,y
        cmp #' '
        bne _f
        dey
        bne _b
_f      sty e_b1
        rts
; e2_packed: the body of e_src with single spaces -> e_line (e_ll)
e2_packed
        jsr e2_trim
        lda #0
        sta e_ll
        sta e_sp
        ldy e_b0
_l      cpy e_b1
        bcs _r
        lda e_src,y
        cmp #' '
        bne _ch
        lda e_sp
        bne _n
        lda #1
        sta e_sp
        lda #' '
        bne _st
_ch     ldx #0
        stx e_sp
_st     ldx e_ll
        sta e_line,x
        inc e_ll
_n      iny
        bne _l
_r      rts

; --- H and ?: the help is its own overlay ---
h_cmd   lda #1                  ; ED3.OVL op 1: the help
        bne h_go
q_cmd   lda #7                  ; ED3.OVL op 7: .Q
h_go    sta h_op
        lda #OVL_ED3
        pha
        lda #0
        sta e_len
        jsr ed_flush
        jsr ed_state_out
        pla
        sta ov_ns
        lda h_op
        sta ov_no
        rts
h_op    .byte 0

e2_let  .text "H?FCK$J>MQ", 0
e2_arg  .byte 0, 0, 1, 1, 1, 1, 1, 0, 1, 0
e2_nm   .null "Help"
        .null "Help"
        .null "Find"
        .null "Copy"
        .null "Replace"
        .null "Search"
        .null "Justify"
        .null "Margin"
        .null "MCI Read"
        .null "Quote"
e2_jt   .word h_cmd, h_cmd, f_cmd, c_cmd, k_cmd, s_cmd, j_cmd, g_cmd, m_cmd, q_cmd
e_ia    .byte 0
e_ix    .byte 0
e_jp    .word 0
e_pl    .byte 0
e_hits  .word 0
e_cc    .byte 0
e_li    .byte 0
e_lp    .word 0
e_ls    .word 0
e_nch   .byte 0
e_wp    .word 0
e_t2    .byte 0
e_sl    .byte 0
e_b0    .byte 0
e_b1    .byte 0
e_bl    .byte 0
e_gp    .byte 0
e_q     .byte 0
e_r     .byte 0
e_sp    .byte 0
e_src   = SCR
m_none
        #named "EDNONE"
m_full
        #named "EDFULL"
m_find
        #named "EDFIND"
m_colon .null ": "
m_nf
        #named "EDNF"
m_copyq
        #named "EDCPYQ"
m_toomany
        #named "EDMANY"
m_copied
        #named "EDCPYD"
m_search
        #named "EDSRCH"
m_with
        #named "EDWITH"
m_repl
        #named "EDREPL"
m_margin
        #named "EDMARG"
m_mset
        #named "EDMSET"
m_just
        #named "EDJUST"
m_jk    .text "RLCEPIU", 0
m_no
        #named "EDNO"
msg_flush = ed_flush
MSG_DEF = SCR_PROMPT        ; the messages are sections of the MAIN module (EDxxx)
        .include "msg.inc"
