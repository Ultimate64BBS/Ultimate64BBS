; cccom.asm - what CC.OVL and CCR.OVL share: the output colours, the handle and clock strings, the name lookup and the delivery to the room
; (a include of both; the code that needs a room table or a pair is in the overlay itself)
; cc_note: a new text in CCB: "*** " and the handle, cc_p = its end
cc_note lda #1
        sta cc_nt
        lda #0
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
        lda cc_room,x           ; a room of chaos shows no names
        cmp #4
        bcc _nm
        sbc #3
        tax
        lda cc_rf,x
        and #1
        beq _nm
        ldy cc_p
        lda #'?'
        sta CCB,y
        inc cc_p
        rts
_nm     ldx cur
        lda n_uidx,x
        jsr ur_get
        ldy #UR_NAME
        ldx cur
        lda cc_room,x           ; in a private room of real names the username is shown (unless the caller chose /NA: his handle)
        cmp #4
        bcc _go
        sbc #3
        tax
        lda cc_rf,x
        and #$10
        beq _go
        ldx cur
        lda cc_nr,x
        bne _go
        lda ur_rec+64
        beq _go
        ldy #64
_go     sty cc_dp
        ldx #0
_n      cpx #20
        bcs _d
        stx cc_cn
        ldx cc_dp
        lda ur_rec,x
        beq _d
        inc cc_dp
        ldy cc_p
        sta CCB,y
        inc cc_p
        ldx cc_cn
        inx
        bne _n
_d      rts
cc_cn   .byte 0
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

; cc_ldp: this node's caller's /X preferences (byte 63 of his record) are read into cc_pf and cc_nr
cc_ldp  ldx cur
        lda n_uidx,x
        jsr ur_get
        lda ur_rec+63
        ldx cur
        sta cc_pf,x
        and #2
        sta cc_nr,x
        rts
        .if CC_XM
; cc_xm: the caller leaves his room: when it is a private room with an exit message, he is shown it (the message is fetched into v110)
cc_xm   ldx cur
        lda cc_room,x
        cmp #4
        bcc _r
        sbc #3                  ; the port: its entry is at $C600 + port * 128, the exit message 64 bytes into it
        tay
        lda cc_ra,y             ; bit 7: the room has an exit message
        bpl _r
        tya
        lsr a
        tax
        lda #0
        ror a
        ora #64
        sta reu_off
        txa
        clc
        adc #$C6
        sta reu_off+1
        lda #ED_BANK
        sta reu_bank
        lda #<(bi_gstr + 10 * 32)
        sta reu_c64
        lda #>(bi_gstr + 10 * 32)
        sta reu_c64+1
        lda #32
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        lda #<n_xmsg
        ldy #>n_xmsg
        jsr msg_say
_r      rts
n_xmsg  .null "CCXMSG"
        .endif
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
        lda cc_only             ; (a whisper: the one it names)
        bmi _all
        cpx cc_only
        bne _s
        beq _in
_all    lda cc_nt               ; a *** notice to everybody: not for one who hides them (/X J)
        beq _in
        lda cc_pf,x
        and #1
        bne _s
_in     lda bstate,x
        cmp #B_CC
        bne _s
        jsr cc_same             ; only callers of the same board
        bne _s
        ldy cur                 ; and of the same room
        lda cc_room,x
        cmp cc_room,y
        bne _s
        lda cur                 ; the target muffled the sender
        jsr cc_bit
        ldx cc_x
        and cc_mk,x
        bne _s
        lda cc_x                ; the sender is hidden from the target
        jsr cc_bit
        ldy cur
        and cc_mk+6,y
        bne _s
        ldx cc_x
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
        lda #0
        sta cc_nt
        rts
cc_nt   .byte 0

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
        ldy cur
        lda cc_room,x
        cmp cc_room,y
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
        jsr cc_fetch
        bcs _x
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
; cc_fetch: the bundle of MAIN's MODULE.TXT is read to TR_BASE (ms_lo/ms_hi/ms_len are the whole of it); C=1: the board has none
cc_fetch
        lda #SCR_PROMPT
        sta which
        tax
        lda mod_tab,x
        tax
        lda bund_ok,x
        bne _ok
        sec
        rts
_ok     lda bund_llo,x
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
        clc
        rts
cc_cols .byte 5, 6, 7, 3
m_cccol .text "CCCOL"

; ---- rooms and the / commands ----
; The texts are sections of MAIN's MODULE.TXT (msg_say): v100 a handle, v101 a room number, v102 a topic, v103 a port, v104 the time.
n_intro  .null "CCINTRO"
n_leave  .null "CCLEAVE"
n_room   .null "CCROOM"
n_alone  .null "CCALONE"
n_welc   .null "CCWELC"
n_hint   .null "CCHINT"
n_ent    .null "CCENTER"
n_nor    .null "CCNOROOM"
n_same   .null "CCSAME"
n_noav   .null "CCNOAV"
n_unk    .null "CCUNK"
n_help   .null "CCHELP"
n_lhd    .null "CCLHEAD"
n_lrm    .null "CCLROOM"
n_lwho   .null "CCLWHO"
n_lnone  .null "CCLNONE"
n_rooms  .null "CCROOMS"
s_lobby  .null "Lobby"
w_quit   .null "QUIT"
w_list   .null "LIST"
w_room   .null "ROOM"
w_w      .null "W"
w_who    .null "WHO"
w_olm    .null "OLM"
w_mu     .null "MUFFLE"
w_hi     .null "HIDE"
w_cc     .null "CC"
w_x      .null "X"

; cc_pre: AY = a command name (capitals): C=0 when the word after the / is the start of it (at least one letter); cc_ap = where the argument starts
cc_pre  sta ZP_STR
        sty ZP_STR+1
        ldx cc_b
        inx
        ldy #0
_p      cpx cc_ee
        bcs _w
        lda omsg,x
        cmp #' '
        beq _w
        and #$DF
        cmp (ZP_STR),y
        bne _no
        inx
        iny
        bne _p
_w      cpy #1
        bcc _no
_s      cpx cc_ee
        bcs _e
        lda omsg,x
        cmp #' '
        bne _e
        inx
        bne _s
_e      stx cc_ap
        clc
        rts
_no     sec
        rts

cc_say  jsr msg_say
cc_end  lda #3                  ; (the caller types in the text colour)
        jsr cc_pc
        jmp ed_flush


; cc_hv: A = a node: its handle is the string v100
cc_hv   tax
        lda n_uidx,x
        jsr ur_get
        ldx #0
_c      cpx #16
        bcs _z
        lda ur_rec+2,x
        sta bi_gstr,x
        beq _r
        inx
        bne _c
_z      lda #0
        sta bi_gstr,x
_r      rts
; cc_vd: A = a digit 0-9, X = a variable (v100 + X): the string
cc_vd   clc
        adc #'0'
        sta cc_tmp
        lda #0
        sta cc_tmp+1
        lda #<cc_tmp
        sta ZP_STR
        lda #>cc_tmp
        sta ZP_STR+1
; cc_v: ZP_STR = a string (zero ended), X = a variable (v100 + X): it is copied there
cc_v    txa
        asl a
        asl a
        asl a
        asl a
        asl a
        tax
        ldy #0
_l      lda (ZP_STR),y
        sta bi_gstr,x
        beq _r
        inx
        iny
        cpy #31
        bcc _l
        lda #0
        sta bi_gstr,x
_r      rts
; cc_time: the time of the clock as the string v104 (2026/12/15 14:04)
cc_time ldx #0
        lda clk_ok
        beq _e
_c      lda clk_buf+4,x
        sta bi_gstr+4*32,x
        inx
        cpx #16
        bcc _c
_e      lda #0
        sta bi_gstr+4*32,x
        rts
cc_tmp  .byte 0, 0

cc_r    .byte 0
cc_ee   .byte 0
cc_ap   .byte 0

; ---- the one-line forms and /OLM ----
m_whi    .null " whispers: "
m_to1    .null " (to "
m_to2    .null "): "
m_yell   .null " yells: "
m_stars3 .null "*** "
m_sp     .null " "
n_nobody .null "CCNOBODY"
n_notext .null "CCNOTEXT"
n_olok   .null "CCOLMOK"

; cc_nm: the name at cc_ap (a word: one digit is a port, else the start of a handle): C=0 and cc_tg = the node, cc_mp = where the text after it starts.
        .if CC_LEAN < 2                 ; (CCX.OVL looks up no names)
; A = 0: a caller in the conference, in this room; A = 3: any caller logged on; A = 2: one who paged this caller and waits; A = 1: a caller who can get an online message (not in the conference). Always of this board, never the caller.
cc_nm   sta cc_md
        ldx cc_ap
        stx cc_ws
_w      cpx cc_ee
        bcs _we
        lda omsg,x
        cmp #' '
        beq _we
        inx
        bne _w
_we     stx cc_we
_s      cpx cc_ee
        bcs _ss
        lda omsg,x
        cmp #' '
        bne _ss
        inx
        bne _s
_ss     stx cc_mp
        lda cc_we
        cmp cc_ws
        beq _no
        ldx #5
_n      stx cc_x
        cpx cur
        beq _nx
        lda cc_md
        beq _m0
        cmp #2
        beq _m2
        cmp #3
        beq _m3
        bne _m1
_m0     lda bstate,x
        cmp #B_CC
        bne _nx
        ldy cur
        lda cc_room,x
        cmp cc_room,y
        bne _nx
        beq _bd
_m2     lda bstate,x            ; mode 2: a caller who paged this one and waits (cc_inv names this node, in his own pair room 3 + port)
        cmp #B_CC
        bne _nx
        lda cc_inv,x
        sec
        sbc cur
        cmp #1
        bne _nx
        txa
        clc
        adc #3
        cmp cc_room,x
        bne _nx
        beq _bd
_m3     lda node_state,x        ; mode 3: any caller who is logged on (an invitation, or the end of one)
        cmp #2
        bne _nx
        lda n_in,x
        beq _nx
        bne _bd
_m1     lda node_state,x
        cmp #2
        bne _nx
        lda n_in,x
        beq _nx
        lda n_wel,x
        bne _nx
        lda n_muf,x
        bne _nx
        lda n_hide,x
        bne _nx
        lda olm_from,x
        bne _nx
        lda bstate,x
        cmp #B_CC
        beq _nx
_bd     jsr cc_same
        bne _nx
        lda cc_we
        sec
        sbc cc_ws
        cmp #1
        bne _hn
        ldy cc_ws
        lda omsg,y
        sec
        sbc #'0'
        cmp #10
        bcs _hn
        cmp cc_x
        beq _hit
        bne _nx
_hn     jsr cc_hm
        bcc _hit
_nx     ldx cc_x
        dex
        bpl _n
_no     sec
        rts
_hit    lda cc_x
        sta cc_tg
        clc
        rts
; cc_hm: C=0 when the word at cc_ws..cc_we starts the handle of node cc_x
cc_hm   ldx cc_x
        lda n_uidx,x
        jsr ur_get
        ldy #0
        ldx cc_ws
_c      cpx cc_we
        bcs _y
        lda ur_rec+2,y
        beq _n
        eor omsg,x
        and #$DF
        bne _n
        inx
        iny
        cpy #16
        bcc _c
_y      clc
        rts
_n      sec
        rts
        .endif

cc_ch   .byte 0
cc_md   .byte 0
cc_ws   .byte 0
cc_we   .byte 0
cc_mp   .byte 0
cc_tg   .byte 0
cc_only .byte 255
cc_i    .byte 0
cc_n2   .byte 0
cc_dp   .byte 0
cc_i2   .byte 0

; ---- /MU and /HI: per pair of ports; cc_mk[0..5] = the ports each node muffled, cc_mk[6..11] = the ports each node hides from (a bit per port) ----
cc_mk   = cc_mask               ; (12 bytes of the core)
n_muon  .null "CCMUON"
n_muoff .null "CCMUOFF"
n_hion  .null "CCHION"
n_hioff .null "CCHIOFF"
; cc_bit: A = a port -> A = its bit (X is lost)
cc_bit  tax
        lda #1
_l      dex
        bmi _r
        asl a
        bne _l
_r      rts

; cc_clr: the caller of node cur starts clean: the lobby, nothing waiting, nobody muffled or hidden from (and nobody has this port muffled or hidden)
cc_clr  ldx cur
        lda #0
        sta cc_len,x
        sta cc_room,x
        sta cc_inv,x
        sta cc_mk,x
        sta cc_mk+6,x
        sta cc_nr,x
        ldy #5                  ; (a private room this caller had is without a controller now)
        lda cur
        clc
        adc #1
_rc     cmp cc_rc,y
        bne _nc
        pha
        lda #0
        sta cc_rc,y
        pla
_nc     dey
        bne _rc
        lda cur
        jsr cc_bit
        eor #$FF
        sta cc_n
        ldx #11
_mk     lda cc_mk,x
        and cc_n
        sta cc_mk,x
        dex
        bpl _mk
        rts

; cc_cnt: Z=0 when another caller of this board is in the room of the caller in node cur
cc_cnt  ldx #5
_n      stx cc_x
        cpx cur
        beq _s
        lda bstate,x
        cmp #B_CC
        bne _s
        jsr cc_same
        bne _s
        ldy cur
        lda cc_room,x
        cmp cc_room,y
        bne _s
        lda #1
        rts
_s      ldx cc_x
        dex
        bpl _n
        lda #0
        rts

        .if CC_LEAN == 0                ; (CC.OVL does not send online messages: CCR, CCP and CCQ do)
; cc_osend: node cc_tg gets an online message: ZP_STR = its text, cc_n2 = its length (47 at most); the time, and the sender (this node)
cc_osend
        lda cc_tg
        jsr mul48
        sta cc_dp
        ldy #0
_c      cpy cc_n2
        bcs _e
        lda (ZP_STR),y
        ldx cc_dp
        sta inbox,x
        inc cc_dp
        iny
        cpy #47
        bcc _c
_e      ldx cc_dp
        lda #0
        sta inbox,x
        lda cc_tg               ; the time: olm_time + target * 6
        asl a
        sta cc_n
        asl a
        clc
        adc cc_n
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
        beq _f
_none   lda s_nolog,x
        sta olm_time,y
        inx
        iny
        cpx #6
        bcc _none
_f      ldy cc_tg
        lda cur
        clc
        adc #1
        sta olm_from,y
        rts
        .endif
