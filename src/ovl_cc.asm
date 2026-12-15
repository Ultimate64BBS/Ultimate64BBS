; ovl_cc.asm - the conference (CC): callers chat with each other, a line at a time (see docs/overlay.md)
;
; Entered with ovl_op:
;   1  the caller typed the entry CONF: he joins (B_CC), the others are told, "who is here" is shown
;   2  a line was typed (omsg, llen): /Q leaves, /W says who is here, anything else goes to the others as "Name: text"
;   3  a line waits in this node's inbox and nothing is being typed (line_key in board.asm): it is shown
; The inbox of a node is REU bank 12, $C000 + node * 256 (cc_len = the bytes in it). Lines are ASCII, CR ends one.

        .enc "none"
        .include "states.asm"
OVL_BASE = $E000
        .include "edvars.asm"
CCB      = TR_BASE + ED_MAXTL   ; $9400: the text being built

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp cc_entry
ED_COLOR = 0
        .include "edlib.asm"

cc_entry
        jsr cc_getcol
        jsr cc_main
        clc
        rts
cc_main lda #0
        sta e_oi
        lda ovl_op
        cmp #1
        beq cc_join
        cmp #2
        beq cc_line
        cmp #3
        beq cc_deliver
        rts

; --- 1: join ---
cc_join lda cmd_opp             ; entry CP / CPR (BOARDS.MEN): a post or a response in a message base: MSGS2.OVL (this overlay had room)
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #1
        lda (ZP_STR),y
        cmp #'P'
        beq _po
        cmp #'R'              ; entry CR / CN: R and N in a message base (MSGS5.OVL)
        beq _rd
        cmp #'N'
        beq _rd
        cmp #'Q'              ; entry CQ: Q in the base VOTING goes to the main menu (VOTE.OVL op 18)
        bne _nq
        lda #OVL_VOTE
        ldx #18
        bne _ch
_nq     cmp #'V'              ; entry CV: # in the base VOTING (VOTEV.OVL)
        bne _nv
        lda #OVL_VOTEV
        ldx #1
        bne _ch
_nv     cmp #'M'              ; entry CM: NM, netmail (NMAIL.OVL)
        bne _e
        lda #OVL_NMAIL
        ldx #1
        bne _ch
_e      cmp #'E'              ; entry CE: E n, the sysop edits a message (MSGS3.OVL)
        bne cc_jn
        lda #OVL_MSGS3
        ldx #32
_ch     sta ov_chain
        stx ov_chain+1
        rts
_rd     lda #OVL_MSGS5
        sta ov_chain
        lda #40
        sta ov_chain+1
        rts
_po
        lda #OVL_MSGS2
        sta ov_chain
        lda #29
        sta ov_chain+1
        rts
cc_jn   lda #<m_intro
        ldy #>m_intro
        jsr cc_msg
        ldx cur
        lda #B_CC
        sta bstate,x
        lda #0
        sta llen,x
        sta cc_len,x
        jsr cc_who
        jsr cc_note
        lda #4
        jsr cc_mark
        lda #<m_joined
        ldy #>m_joined
        jsr cc_add
        jsr cc_bcast
        jmp ed_flush

; --- 2: a line ---
cc_line lda #13                 ; (the typed text is on the screen already)
        jsr ed_pc
        ldx cur
        lda llen,x
        sta cc_l
        lda #0
        sta llen,x
        lda cc_l
        beq _done
        jsr om_base
        sta cc_b
        tax
        lda omsg,x
        cmp #'/'
        bne _say
        lda omsg+1,x
        and #$DF
        cmp #'Q'
        beq _quit
        cmp #'W'
        bne _say
        jsr cc_who
_done   jmp ed_flush
_quit   jsr cc_note
        lda #4
        jsr cc_mark
        lda #<m_left
        ldy #>m_left
        jsr cc_add
        jsr cc_bcast
        ldx cur
        lda #0
        sta cc_len,x
        jsr ed_flush
        lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen
_say    lda #0                  ; "Name: text"
        sta cc_p
        lda #1
        jsr cc_mark
        jsr cc_name
        lda #2
        jsr cc_mark
        lda #<m_colon
        ldy #>m_colon
        jsr cc_add
        lda #3
        jsr cc_mark
        ldx cc_b
        ldy #0
_t      cpy cc_l
        bcs _te
        lda omsg,x
        sty cc_y
        ldy cc_p
        sta CCB,y
        inc cc_p
        ldy cc_y
        inx
        iny
        bne _t
_te     lda #13
        ldy cc_p
        sta CCB,y
        inc cc_p
        jsr cc_bcast
        jmp ed_flush

; --- 3: show the inbox ---
cc_deliver
        ldx cur
        lda cc_len,x
        sta cc_n
        lda #0
        sta cc_len,x
        txa
        clc
        adc #$C0
        sta reu_off+1
        lda #0
        sta reu_off
        lda #ED_BANK
        sta reu_bank
        lda #<CCB
        sta reu_c64
        lda #>CCB
        sta reu_c64+1
        lda #13
        jsr ed_pc
        lda cc_n
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        ldy #0
_p      cpy cc_n
        bcs _x
        sty cc_y
        lda CCB,y
        jsr cc_pc
        ldy cc_y
        iny
        bne _p
_x      lda #3                  ; (the caller types in the text colour)
        jsr cc_pc
        jmp ed_flush

; cc_note: a new text in CCB: "*** " and the handle, cc_p = its end
cc_note lda #0
        sta cc_p
        lda #4
        jsr cc_mark
        lda #<m_stars
        ldy #>m_stars
        jsr cc_add
        lda #1
        jsr cc_mark
; cc_name: the handle of this node's caller is added to CCB
cc_name ldx cur
        lda n_uidx,x
        jsr ur_get
        ldx #0
_n      cpx #16
        bcs _d
        lda ur_rec+2,x
        beq _d
        ldy cc_p
        sta CCB,y
        inc cc_p
        inx
        bne _n
_d      rts
; cc_add: AY = a text (zero ended) is added to CCB
cc_add  sta ZP_STR
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _r
        sty cc_y
        ldy cc_p
        sta CCB,y
        inc cc_p
        ldy cc_y
        iny
        bne _l
_r      rts

; cc_same: X = a port: Z=1 when it is on the board of the caller in node cur (X is kept)
cc_same stx cc_sx
        jsr cc_bd
        sta cc_sb
        ldx cur
        jsr cc_bd
        ldx cc_sx
        cmp cc_sb
        rts
cc_bd   cpx #0
        bne _r
        lda con_bd
        rts
_r      lda node_board,x
        cmp bd_na
        bcc _k
        lda #0
_k      tay
        lda bd_ai,y
        rts
cc_sx   .byte 0
cc_sb   .byte 0
; cc_bcast: CCB (cc_p bytes) goes to the inbox of every other caller in the conference
cc_bcast
        ldx #5
_n      stx cc_x
        cpx cur
        beq _s
        lda bstate,x
        cmp #B_CC
        bne _s
        jsr cc_same             ; only callers of the same board
        bne _s
        lda cc_len,x            ; room? (240 bytes at most)
        clc
        adc cc_p
        bcs _s
        cmp #241
        bcs _s
        txa
        clc
        adc #$C0
        sta reu_off+1
        lda cc_len,x
        sta reu_off
        lda #ED_BANK
        sta reu_bank
        lda #<CCB
        sta reu_c64
        lda #>CCB
        sta reu_c64+1
        lda cc_p
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_STASH
        jsr reu_do
        ldx cc_x
        lda cc_len,x
        clc
        adc cc_p
        sta cc_len,x
_s      ldx cc_x
        dex
        bpl _n
        rts

; cc_who: "Here: A, B" for this caller
cc_who  lda #0
        sta cc_p
        lda #4
        jsr cc_mark
        lda #<m_here
        ldy #>m_here
        jsr cc_add
        ldx #0
        stx cc_k
_w      stx cc_x
        lda bstate,x
        cmp #B_CC
        bne _nx
        jsr cc_same
        bne _nx
        lda cc_k
        beq _first
        lda #2
        jsr cc_mark
        lda #<m_comma
        ldy #>m_comma
        jsr cc_add
_first  inc cc_k
        lda #1
        jsr cc_mark
        lda cc_x
        pha
        lda cur
        pha
        lda cc_x
        sta cur                 ; (cc_name names the node in cur)
        jsr cc_name
        pla
        sta cur
        pla
_nx     ldx cc_x
        inx
        cpx #6
        bcc _w
        lda #3                  ; (what the caller types next is in the text colour)
        jsr cc_mark
        lda #13
        ldy cc_p
        sta CCB,y
        iny
        lda #0
        sta CCB,y
        lda #<CCB
        ldy #>CCB
        jmp cc_msg

cc_l    .byte 0
cc_b    .byte 0
cc_p    .byte 0
cc_y    .byte 0
cc_x    .byte 0
cc_n    .byte 0
cc_k    .byte 0
m_intro .text 4, 13, "Conference: each line you type goes to the others.", 13, "/W says who is here, /Q leaves.", 13, 0
m_stars .null "*** "
m_joined .null " joined.", 13
m_left  .null " left.", 13
m_colon .null ": "
m_here  .null "Here: "
m_comma .null ", "

; cc_mark: A = 1-4 (name, punctuation, text, notice): a colour mark is added to CCB (cc_pc turns it into the colour)
cc_mark ldy cc_p
        sta CCB,y
        inc cc_p
        rts
; cc_msg: AY = a text, shown like ed_msg (the marks 1-4 are colours)
cc_msg  sta e_mp
        sty e_mp+1
        ldy #0
_l      lda e_mp
        sta ZP_STR
        lda e_mp+1
        sta ZP_STR+1
        lda (ZP_STR),y
        beq _r
        sty e_my
        jsr cc_pc
        ldy e_my
        iny
        bne _l
_r      rts
; cc_pc: A = a character, or a mark 1-4: the colour of that kind for this caller's terminal
cc_pc   cmp #5
        bcs _p
        cmp #1
        bcc _p
        tax
        lda cc_cols-1,x
        pha
        ldx cur
        lda nterm,x
        cmp #TERM_ANSI
        beq _a
        cmp #TERM_PET
        bne _o
        pla
        and #15
        tax
        lda pet_colors,x
        jmp ed_raw
_a      lda #27
        jsr ed_raw
        lda #'['
        jsr ed_raw
        pla
        pha
        and #8
        beq _n
        lda #'1'
        jsr ed_raw
        jmp _c
_n      lda #'2'
        jsr ed_raw
        lda #'2'
        jsr ed_raw
_c      lda #';'
        jsr ed_raw
        lda #'3'
        jsr ed_raw
        pla
        and #7
        clc
        adc #'0'
        jsr ed_raw
        lda #'m'
        jmp ed_raw
_o      pla
        rts
_p      jmp ed_pc
; cc_getcol: the colours of the four kinds come from the section CCCOL of MODULE.TXT (four hex digits)
cc_getcol
        lda #SCR_PROMPT
        sta which
        tax
        lda mod_tab,x
        tax
        lda bund_ok,x
        beq _x
        lda bund_llo,x
        sta reu_len
        sta ms_len_lo
        lda bund_lhi,x
        sta reu_len+1
        sta ms_len_hi
        jsr bund_reu
        lda #RC_FETCH
        jsr reu_do
        lda #<TR_BASE
        sta ms_lo
        lda #>TR_BASE
        sta ms_hi
        ldx #5
_n      lda m_cccol-1,x
        sta sc_name-1,x
        dex
        bne _n
        lda #5
        sta sc_nlen
        jsr sect_find
        bcs _x
        lda ms_len_hi
        bne _ok
        lda ms_len_lo
        cmp #4
        bcc _x
_ok     lda ms_lo
        sta ZP_STR
        lda ms_hi
        sta ZP_STR+1
        ldy #3
_h      lda (ZP_STR),y
        cmp #'A'
        bcc _d
        sbc #7
_d      and #15
        sta cc_cols,y
        dey
        bpl _h
_x      rts
cc_cols .byte 5, 6, 7, 3
m_cccol .text "CCCOL"
