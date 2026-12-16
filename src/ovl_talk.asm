; ovl_talk.asm - paging the sysop, an overlay (see docs/overlay.md)
;
; Entered by tk_op in board.asm with ovl_op:
;   1  the caller typed TALK (the entry of the C command): "Enter a reason for wanting to chat." (B_PGR: the reason is typed like an online message, in omsg)
;   2  the reason is typed: the node pages the sysop (the border flashes and the SID beeps, see pg_tick), the caller goes back to the prompt
;   3  before the STATUS screen is drawn: v123 = the F6 text (Chat or Away)
;   4  after it is drawn: one line below the box says who pages
; F6 on the console toggles sysop_away: while the sysop is away a page is refused.

        .enc "none"
        .include "states.asm"
OVL_BASE = $E000
ED_ST    = $EE00
ED_BANK  = 12
V123     = bi_gstr + 23 * 32
        * = OVL_BASE
        .text "OV"
        .word BUILD             ; the core build this was made for
        jmp tk_entry            ; OVL_BASE+4: the entry point

tk_entry:
        jsr tk_main
        clc                     ; carry set means "overlay missing" to the core
        rts
tk_main lda ovl_op
        cmp #1
        beq tk_ask
        cmp #2
        beq tk_sent
        cmp #3
        beq tk_f6
        cmp #4
        beq tk_note
        cmp #5
        bne _o6
        jmp tk_pick
_o6     cmp #6
        bne _o7
        jmp tk_send
_o7     cmp #7
        bne _o8
        jmp tk_deliver
_o8     cmp #8
        bne _o9
        jmp tk_rkey
_o9     rts

; tk_say: AY = ASCII text (13 = a new line) for this caller's terminal
tk_say  sta ZP_STR
        sty ZP_STR+1
        ldx cur
        lda nterm,x
        sta tk_t
        ldx #0
        ldy #0
_l      lda (ZP_STR),y
        beq _go
        iny
        cmp #$80                ; $80 + n: a colour (n as in the MCI codes: 5 magenta, 6 cyan, 7 white)
        bcs _col
        cmp #13
        bne _lc
        sta tk_buf,x
        inx
        lda tk_t
        cmp #TERM_PET
        beq _l
        lda #10
        bne _st
_lc     pha
        lda tk_t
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
        sec
        sbc #$20
        bne _st
_pa     pla
_st     sta tk_buf,x
        inx
        jmp _l
_col    and #7
        sta tk_c
        lda tk_t
        cmp #TERM_PET
        beq _cp
        cmp #TERM_ANSI
        bne _l
        lda #27
        sta tk_buf,x
        inx
        lda #'['
        sta tk_buf,x
        inx
        lda tk_c
        beq _c0
        lda #'2'
        sta tk_buf,x
        inx
        sta tk_buf,x
        inx
        lda #';'
        sta tk_buf,x
        inx
        lda #'3'
        sta tk_buf,x
        inx
_c0     lda tk_c
        ora #'0'
        sta tk_buf,x
        inx
        lda #'m'
        bne _st
_cp     stx tk_x
        ldx tk_c
        lda pet_colors,x
        ldx tk_x
        jmp _st
_go     lda #0
        sta tk_buf,x
        ldx cur
        lda #<tk_buf
        ldy #>tk_buf
        jmp node_puts

tk_prompt
        lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen

tk_ask  lda #<n_reason          ; the words are the section CHATWHY (or CHATAWAY) of MAIN's MODULE.TXT ...
        ldy #>n_reason
        ldx sysop_away
        beq _on
        lda #<n_away            ; away: the reason is left as mail
        ldy #>n_away
_on     jsr msg_say
        bcc _ok
        lda #<m_reason          ; ... the board's own text when the board has no such section
        ldy #>m_reason
        ldx sysop_away
        beq _f
        lda #<m_away
        ldy #>m_away
_f      jsr tk_say
_ok
        ldx cur
        lda #B_PGR
        sta bstate,x
        lda #0
        sta llen,x
        rts

tk_sent ldx cur
        lda llen,x
        bne _pg
        lda #<tk_nl             ; (the reason's Enter did not end the line)
        ldy #>tk_nl
        jsr tk_say
        lda #<n_canc            ; nothing typed: no page, and the caller is told (the section CHATCANC of the module)
        ldy #>n_canc
        jsr msg_say
        jmp tk_prompt
_pg
        jsr om_base             ; the reason ends with a zero
        clc
        adc llen,x
        tax
        lda #0
        sta omsg,x
        lda sysop_away
        bne tk_mail
        ldx cur
        lda #1
        sta pg_on,x
        sta pg_any
        sta stat_dirty
        lda bk_off              ; (the tune of the caller's board)
        sta sd_bk
        lda #0                  ; the paging sound starts from the first frame (SOUND.OVL plays it, pg_tick calls it)
        sta sd_ptr
        sta sd_ptr+1
        lda #<m_paging
        ldy #>m_paging
        jsr tk_say
        jmp tk_prompt

; tk_mail: the Sysop is away: the reason becomes a message to account 1 (MAIL.OVL op 9 delivers it from the REU store)
tk_mail lda #13
        sta omsg,x              ; (x: the end of the text)
        ldx #0
        txa
_z      sta ED_ST,x
        inx
        bne _z
        ldx cur
        lda llen,x
        clc
        adc #1
        sta ED_ST+4             ; e_tl
        lda #1
        sta ED_ST+3             ; e_nl
        sta ED_ST+$90           ; e_pur
        sta ED_ST+$91           ; e_to
        lda #9
        sta ED_ST+$92           ; e_step: deliver
        ldx #0
_s      lda tk_sub,x
        sta ED_ST+$A0,x
        inx
        cmp #0
        bne _s
        lda cur                 ; the state page of this node in the REU (bank 12, node * $2000)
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
        lda #<ED_ST
        sta reu_c64
        lda #>ED_ST
        sta reu_c64+1
        lda #0
        sta reu_len
        lda #1
        sta reu_len+1
        lda #RC_STASH
        jsr reu_do
        inc reu_off+1           ; the text, a page further on
        jsr om_base
        clc
        adc #<omsg
        sta reu_c64
        lda #>omsg
        adc #0
        sta reu_c64+1
        ldx cur
        lda llen,x
        clc
        adc #1
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_STASH
        jsr reu_do
        lda #OVL_MAIL
        sta ov_chain
        lda #9
        sta ov_chain+1
        rts
tk_sub  .null "Sysop page"
tk_f6   jsr tk_fill
        ldx #0
        lda sysop_away
        beq _c
        ldx #5
_c      ldy #0
_k      lda tk_f6s,x
        sta V123,y
        inx
        iny
        cpy #5
        bcc _k
        rts

; tk_note: row 7 (below the box): "Page node N: reason" for the first node that pages
tk_note ldx #1
_f      lda pg_on,x
        bne _g
        inx
        cpx #6
        bcc _f
        rts
_g      stx tk_n
        ldy #37
_cl     lda #32
        sta $0400+7*40+1,y
        lda #7                  ; yellow
        sta $D800+7*40+1,y
        dey
        bpl _cl
        ldx #0
        ldy #0
_h      lda tk_hdr,x
        beq _hd
        jsr tk_sc
        sta $0400+7*40+1,y
        inx
        iny
        bne _h
_hd     lda tk_n
        clc
        adc #'0'
        sta $0400+7*40+1,y
        iny
        lda #':'
        sta $0400+7*40+1,y
        iny
        iny
        sty tk_y
        lda tk_n
        jsr mul48
        tax
        ldy tk_y
_r      lda omsg,x
        beq _e
        jsr tk_sc
        sta $0400+7*40+1,y
        inx
        iny
        cpy #37
        bcc _r
_e      rts

; tk_sc: ASCII in A -> the console's screen code (lower case letters are 1-26)
tk_sc   cmp #'a'
        bcc _r
        cmp #'z'+1
        bcs _r
        and #$1F
_r      rts

; tk_fill (was fill_globals in board.asm): copy what the STATUS screen may show into the interpreter's globals
tk_fill:
        lda mux_calls
        sta bi_gnum
        lda drop_cnt
        sta bi_gnum+2
        lda last_load
        sta bi_gnum+4
        lda max_load
        sta bi_gnum+6
        lda mux_nodes
        sta bi_gnum+8
        lda #<BUILD
        sta bi_gnum+10
        lda #>BUILD
        sta bi_gnum+11
        lda #0
        sta bi_gnum+1
        sta bi_gnum+3
        sta bi_gnum+5
        sta bi_gnum+7
        sta bi_gnum+9
        ldx #1                  ; node states: 8 characters each
_ns     stx tmp_a
        dex                     ; the slot: bi_gstr + (node - 1) * 32
        txa
        asl a
        asl a
        asl a
        asl a
        asl a
        tax
        ldy tmp_a
        lda node_state,y
        cmp #2
        beq _call
        cmp #3
        bcc _sok
        lda #0
_sok    asl a                   ; Down / Ready: the 8 character state text
        asl a
        asl a
        tay
        lda #8
        sta tmp_b
_nc     lda st_asc,y
        sta bi_gstr,x
        iny
        inx
        dec tmp_b
        bne _nc
        jmp _hz
_call   lda con_host            ; the host view: every caller, with the board; a board's view names only its own callers
        bne _cl
        ldy tmp_a
        lda node_board,y
        cmp bd_na
        bcc _bk
        lda #0
_bk     tay
        lda bd_ai,y
        cmp con_bd
        beq _cl
        lda #2                  ; (a caller of another board: only the state)
        bne _sok
_cl     ldy tmp_a
        lda n_in,y
        bne _lo
        ldy #0                  ; not logged on yet: Guest
_gu     lda s_gst,y
        sta bi_gstr,x
        inx
        iny
        cpy #5
        bcc _gu
        bcs _hp
_lo
        lda tmp_a               ; a caller is on: user name, module, logon time
        asl a
        asl a
        asl a
        asl a
        clc
        adc tmp_a               ; * 17 = this node's slice of bi_handle
        tay
_hn     txa                     ; the user name, at most 10 characters
        and #$1F
        cmp #10
        bcs _hm
        lda bi_handle,y
        beq _hp
        sta bi_gstr,x
        inx
        iny
        bne _hn
_hp     txa                     ; pad the name to 10 characters
        and #$1F
        cmp #10
        bcs _hm
        lda #' '
        sta bi_gstr,x
        inx
        bne _hp
_hm     lda #' '
        sta bi_gstr,x
        inx
        ldy tmp_a
        lda n_area,y            ; in an area: its name (4 characters) instead of Main
        beq _md
        jsr ar_nptr
        lda #4
        sta tmp_b
        ldy #0
_a1     lda (ZP_STR),y
        bne _a2
        dey                     ; (the name is over: spaces)
        lda #' '
_a2     sta bi_gstr,x
        inx
        iny
        dec tmp_b
        bne _a1
        beq _hz
_md     ldy tmp_a
        lda node_where,y        ; the module, 4 characters
        asl a
        asl a
        tay
        lda #4
        sta tmp_b
_mn     lda mod_short,y
        bne _mk
        lda #' '
_mk     sta bi_gstr,x
        inx
        iny
        dec tmp_b
        bne _mn
_hz     lda #0
        sta bi_gstr,x
        ldx tmp_a
        inx
        cpx #5
        bcc _ns
        lda #0                  ; the clock: all, the date, the time
        sta bi_gstr+128
        sta bi_gstr+160
        sta bi_gstr+192
        lda clk_ok
        beq _busy
        ldy #3                  ; the short clock for the status screen: SUN 11/29 04:21:33
_k1     lda clk_buf,y
        sta bi_gstr+128,y
        dey
        bpl _k1
        ldy #4
_k2     lda clk_buf+9,y
        sta bi_gstr+132,y
        dey
        bpl _k2
        ldy #8
_k3     lda clk_buf+14,y
        sta bi_gstr+137,y
        dey
        bpl _k3
        lda #0
        sta bi_gstr+146
        ldy #0
_c2     lda clk_buf,y
        sta bi_gstr+160,y
        iny
        cpy #14
        bcc _c2
        lda #0
        sta bi_gstr+174
        ldy #0
_c3     lda clk_buf+15,y
        sta bi_gstr+192,y
        iny
        cpy #5
        bcc _c3
        lda #0
        sta bi_gstr+197
_busy   lda #0
        sta bi_gstr+224
        lda busy_flag
        beq _x
        ldy #0
        cmp #2
        bne _b
_w      lda m_wait,y
        sta bi_gstr+224,y
        beq _x
        iny
        cpy #31
        bcc _w
        bcs _z
_b      lda m_online,y
        sta bi_gstr+224,y
        beq _x
        iny
        cpy #31
        bcc _b
_z      lda #0
        sta bi_gstr+255
_x      rts

; --- online messages (OLM): the core keeps olm_pick, olm_send, olm_deliver and olmr_key as stubs for ops 5-8 ---
; olm_same: Y = a port: Z=1 when it is on the board of the caller (node cur); Y is kept
olm_same sty tb_y
        ldx tb_y
        jsr tb_bd
        sta tb_t
        ldx cur
        jsr tb_bd
        ldy tb_y
        cmp tb_t
        rts
tb_bd   cpx #0                  ; the board of a port (the console's board for the local call)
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
; tk_cn: nothing typed for an online message: "Cancelled." (CHATCANC), then the prompt
tk_cn   lda #<n_canc
        ldy #>n_canc
        jsr msg_say
        jmp olm_cancel
tb_y    .byte 0
tb_t    .byte 0
; tk_pick: the port typed after "Send to port": must be another caller with no message waiting
tk_pick:
        ldx cur
        lda llen,x
        beq tk_cn
        jsr lb_base
        tax
        lda lbuf,x
        sec
        sbc #'0'
        bcc olm_bad             ; (port 0 is the console: fine while the sysop is logged on there)
        cmp mux_nodes
        beq _ok
        bcs olm_bad
_ok     tay                     ; (yourself is fine too)
        lda node_state,y
        cmp #2
        bne olm_bad
        lda n_in,y              ; still logging on or registering: no messages until he is a validated user at the prompt
        beq olm_bad
        lda n_wel,y
        bne olm_bad
        lda n_muf,y             ; muffled: the same answer as for a caller who is not there
        bne olm_bad
        lda n_hide,y            ; hidden from WHO: not there either
        bne olm_bad
        jsr olm_same            ; a caller of another board is not there either
        bne olm_bad
        lda olm_from,y
        bne olm_bad
        ldx cur
        tya
        sta olm_to,x
        tya
        jsr tk_to
        lda #SCR_OLMMSG
        ldx #B_OLMMS
        jmp start_screen

; tk_to: A = the node a message goes to: v117 = his handle, v116 = his port (the section OLMMSG says "Send To"; the WHO and OLM lists fill both again)
tk_to   pha
        tay
        asl a
        asl a
        asl a
        asl a
        sty tmp_a
        clc
        adc tmp_a               ; * 17: bi_handle
        tax
        ldy #0
_hc     lda bi_handle,x
        beq _he
        sta bi_gstr + 17 * 32,y
        inx
        iny
        cpy #30
        bcc _hc
_he     lda #0
        sta bi_gstr + 17 * 32,y
        pla
        clc
        adc #'0'
        sta bi_gstr + 16 * 32
        lda #0
        sta bi_gstr + 16 * 32 + 1
        rts

; tk_send: the message is typed: queue it for the other caller (shown at their next idle prompt)
tk_send:
        ldx cur
        lda llen,x
        beq tk_cn
        jsr om_base
        clc
        adc llen,x
        tax
        lda #0
        sta omsg,x
        ldx cur
        ldy olm_to,x
        lda node_state,y
        cmp #2
        bne olm_bad
        lda n_in,y
        beq olm_bad
        lda n_wel,y
        bne olm_bad
        lda n_muf,y
        bne olm_bad
        jsr olm_same
        bne olm_bad
        lda olm_from,y
        bne olm_bad
        sty tmp_a
        jsr om_base
        tax                     ; the message, 48 bytes, into the inbox of the other caller
        lda tmp_a
        jsr mul48
        tay
        lda #48
        sta tmp_b
_cp     lda omsg,x
        sta inbox,y
        inx
        iny
        dec tmp_b
        bne _cp
        lda tmp_a               ; the time it was sent: olm_time + target * 6
        asl a
        sta tmp_b
        asl a
        clc
        adc tmp_b
        tay
        ldx #0
        lda clk_ok
        beq _none
_t      lda clk_buf+15,x
        sta olm_time,y
        inx
        iny
        cpx #5
        bcc _t
        lda #0
        sta olm_time,y
        beq _fin
_none   lda s_nolog,x
        sta olm_time,y
        inx
        iny
        cpx #6
        bcc _none
_fin    ldy tmp_a
        lda cur
        clc
        adc #1                  ; (0 = no message)
        sta olm_from,y
        ldx tmp_a               ; show it to the sender too: "Message to NAME at TIME:"
        ldy tmp_a
        jsr tk_olmfill
        lda #SCR_OLMOK
        ldx #B_MAIN
        jsr start_screen
        jmp run_sync

; tk_olmfill: X = the node whose handle is shown, Y = the node whose inbox text and time are shown:
; v123 name, v124 text (two slots), v126 time
tk_olmfill:
        sty tmp_b
        txa
        asl a
        asl a
        asl a
        asl a
        stx tmp_a
        clc
        adc tmp_a               ; * 17: the handle
        tax
        ldy #0
_n      lda bi_handle,x
        beq _ne
        sta bi_gstr+736,y
        inx
        iny
        bne _n
_ne     lda #0
        sta bi_gstr+736,y
        lda tmp_b               ; the text: inbox + node * 48
        jsr mul48
        tax
        ldy #0
_m      lda inbox,x
        sta bi_gstr+768,y
        beq _sp
        inx
        iny
        bne _m
_sp     cpy #32                 ; a variable shows 31 characters: longer text goes on in the next slot (v125)
        bcc _s0
_sh     lda bi_gstr+768,y       ; characters 31.. (and the end) one byte up, so v125 starts at character 31
        sta bi_gstr+769,y
        dey
        cpy #30
        bne _sh
        lda #0
        sta bi_gstr+799
        beq _me
_s0     lda #0
        sta bi_gstr+800
_me     lda tmp_b              ; the time: olm_time + node * 6
        asl a
        sta tmp_a
        asl a
        clc
        adc tmp_a
        tax
        ldy #0
_tm     lda olm_time,x
        sta bi_gstr+832,y
        beq _te
        inx
        iny
        bne _tm
_te     rts

; tk_deliver: node cur is idle at the prompt and a message waits
tk_deliver:
        jsr dc_nl               ; (the prompt is on the line: the message starts below it)
        ldx cur
        lda olm_from,x
        sec
        sbc #1
        sta olm_to,x            ; a reply goes back to the sender
        tax
        ldy cur
        jsr tk_olmfill
        ldx cur
        lda #0
        sta olm_from,x
        lda #SCR_OLMRX
        ldx #B_OLMRS
        jsr start_screen
        jmp run_sync

; tk_rkey: a message was shown. Y replies, any other key (Enter) goes on to the prompt
tk_rkey:
        ldx cur                 ; (node_getc wants the node in X)
        jsr node_getc
        bcs _x
        cmp #$0A
        beq _x
        cmp #0
        beq _x
        and #$5F
        cmp #'Y'
        php
        jsr dc_nl               ; the key is not echoed: the line ends here
        plp
        beq _y
        jmp olm_cancel
_y      ldx cur
        lda olm_to,x            ; (the one who wrote)
        jsr tk_to
        lda #SCR_OLMMSG
        ldx #B_OLMMS
        jmp start_screen
_x      rts

tk_t        .byte 0
tk_n        .byte 0
tk_y        .byte 0
tk_hdr      .text "Page from node ", 0
tk_f6s      .text "Chat", 0, "Away", 0
n_reason    .null "CHATWHY"
n_canc      .null "CHATCANC"
tk_nl       .byte 13, 0
n_away      .null "CHATAWAY"
m_reason    .text 13, $86, "Enter a reason for wanting to chat.", 13, $85, ": ", $87, 0
m_paging    .text 13, 13, $86, "Now paging the Sysop!", $87, 13, 0
m_away      .text 13, $86, "The Sysop is not available for chat right now.", 13, "Leave a message instead (Enter to skip).", 13, $85, ": ", $87, 0
tk_buf      .fill 80, 0
tk_c    .byte 0
tk_x    .byte 0

tk_rts  rts
msg_flush = tk_rts
MSG_DEF = SCR_DENIED        ; the messages are sections of the GLOBAL module
        .include "msg.inc"
s_gst   .byte 'G', 'u', 'e', 's', 't'
