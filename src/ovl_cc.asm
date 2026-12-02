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
        .include "edlib.asm"

cc_entry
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
cc_join lda #<m_intro
        ldy #>m_intro
        jsr ed_msg
        ldx cur
        lda #B_CC
        sta bstate,x
        lda #0
        sta llen,x
        sta cc_len,x
        jsr cc_who
        jsr cc_note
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
        jsr cc_name
        lda #<m_colon
        ldy #>m_colon
        jsr cc_add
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
        jsr ed_pc
        ldy cc_y
        iny
        bne _p
_x      jmp ed_flush

; cc_note: a new text in CCB: "*** " and the handle, cc_p = its end
cc_note lda #0
        sta cc_p
        lda #<m_stars
        ldy #>m_stars
        jsr cc_add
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

; cc_bcast: CCB (cc_p bytes) goes to the inbox of every other caller in the conference
cc_bcast
        ldx #5
_n      stx cc_x
        cpx cur
        beq _s
        lda bstate,x
        cmp #B_CC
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
        lda #<m_here
        ldy #>m_here
        jsr cc_add
        ldx #0
        stx cc_k
_w      stx cc_x
        lda bstate,x
        cmp #B_CC
        bne _nx
        lda cc_k
        beq _first
        lda #<m_comma
        ldy #>m_comma
        jsr cc_add
_first  inc cc_k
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
        lda #13
        ldy cc_p
        sta CCB,y
        iny
        lda #0
        sta CCB,y
        lda #<CCB
        ldy #>CCB
        jmp ed_msg

cc_l    .byte 0
cc_b    .byte 0
cc_p    .byte 0
cc_y    .byte 0
cc_x    .byte 0
cc_n    .byte 0
cc_k    .byte 0
m_intro .text 13, "Conference: each line you type goes to the others.", 13, "/W says who is here, /Q leaves.", 13, 0
m_stars .null "*** "
m_joined .null " joined."
m_left  .null " left."
m_colon .null ": "
m_here  .null "Here: "
m_comma .null ", "
