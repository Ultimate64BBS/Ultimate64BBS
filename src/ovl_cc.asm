; ovl_cc.asm - the conference (CC): callers chat with each other, a line at a time (see docs/overlay.md)
;
; Entered with ovl_op:
;   1  the caller typed the entry CONF: he joins (B_CC), the others are told, "who is here" is shown
;   2  a line was typed (omsg, llen): /Q leaves, /W says who is here, anything else goes to the others as "Name: text"
;   3  a line waits in this node's inbox and nothing is being typed (line_key in board.asm): it is shown
; Rooms (docs/conference-plan.md): cc_room (core, per node) is the room of a caller: 0 the lobby, 1-3 the sysop's rooms (the section CCROOMS of
; MAIN's MODULE.TXT, one topic a line). Lines, /W, joins and leaves stay inside a room. The commands (a line starting with /): /L /R /W /Q /?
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
        .include "edmin.asm"

cc_entry
        jsr cc_getcol
        jsr cc_main
        clc
        rts
cc_main lda #0
        sta e_oi
        lda #255
        sta cc_only             ; (a line goes to everyone in the room, unless a whisper names one)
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
cc_jn   ldx cur
        lda #B_CC
        sta bstate,x
        lda #0
        sta llen,x
        sta cc_len,x
        sta cc_room,x           ; (the lobby)
        sta cc_mk,x             ; (nobody muffled or hidden from: a new caller on this port starts clean)
        sta cc_mk+6,x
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
        lda #<n_intro
        ldy #>n_intro
        jsr msg_say
        jsr cc_eb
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
        bne _n1
        jmp cc_cmd
_n1     cmp #'-'                ; the one-line forms: - whisper, + address, ! yell, = action
        beq _pn
        cmp #'+'
        beq _pn
        cmp #'!'
        beq _pn
        cmp #'='
        beq _pn
        jmp cc_text
_pn     jmp cc_punct
_done   jmp ed_flush
cc_quit jsr cc_note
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
cc_text    lda #0                  ; "Name: text"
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
        lda cc_only             ; (a whisper: the one it names)
        bmi _all
        cpx cc_only
        bne _s
_all    lda bstate,x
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

; cc_cmd: a line starting with / (cc_b = its base in omsg, cc_l = its length)
cc_cmd  lda cc_b
        clc
        adc cc_l
        sta cc_ee
        ldx cc_b
        lda omsg+1,x
        cmp #'?'
        beq cc_hlp
        lda #<w_quit
        ldy #>w_quit
        jsr cc_pre
        bcs _l
        jmp cc_quit
_l      lda #<w_list
        ldy #>w_list
        jsr cc_pre
        bcs _r
        jmp cc_list
_r      lda #<w_room
        ldy #>w_room
        jsr cc_pre
        bcs _w
        jmp cc_rm
_w      lda #<w_w
        ldy #>w_w
        jsr cc_pre
        bcs _u
        jsr cc_who
        jmp cc_end
_u      lda #<w_who
        ldy #>w_who
        jsr cc_pre
        bcs _o
        jsr ed_flush            ; /WH: the WHO screen of the board (the node comes back to the conference: want)
        lda #SCR_WHO
        ldx #B_CC
        jsr start_screen
        jmp run_sync            ; (the screen may run an overlay: nothing of this one runs after it)
_o      lda #<w_mu
        ldy #>w_mu
        jsr cc_pre
        bcs _h
        lda #0
        beq cc_msk
_h      lda #<w_hi
        ldy #>w_hi
        jsr cc_pre
        bcs _o2
        lda #6
        bne cc_msk
_o2     lda #<w_olm
        ldy #>w_olm
        jsr cc_pre
        bcs _x
        jmp cc_olm
_x      lda #<n_unk
        ldy #>n_unk
        bne cc_say
cc_hlp  lda #<n_help
        ldy #>n_help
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

; cc_topic: A = a room 1-3: its topic (the line of the section CCROOMS) is the string v102; C=1: there is no such room
cc_topic
        sta cc_tn
        jsr cc_fetch
        bcs _no
        ldx #7
_n      lda n_rooms-1,x
        sta sc_name-1,x
        dex
        bne _n
        lda #7
        sta sc_nlen
        jsr sect_find
        bcs _no
        lda ms_lo
        sta ZP_STR
        clc
        adc ms_len_lo
        sta cc_te
        lda ms_hi
        sta ZP_STR+1
        adc ms_len_hi
        sta cc_te+1
        ldx #1
_ln     lda ZP_STR+1
        cmp cc_te+1
        bcc _in
        bne _no
        lda ZP_STR
        cmp cc_te
        bcs _no
_in     cpx cc_tn
        beq _cp
        ldy #0
        lda (ZP_STR),y
        inc ZP_STR
        bne _k
        inc ZP_STR+1
_k      cmp #10
        bne _ln
        inx
        bne _ln
_cp     ldy #0
_cl     lda (ZP_STR),y
        cmp #13
        beq _ce
        cmp #10
        beq _ce
        cpy #24
        bcs _ce
        sta bi_gstr+2*32,y
        iny
        bne _cl
_ce     lda #0
        sta bi_gstr+2*32,y
        tya
        beq _no                 ; (an empty line: no such room)
        clc
        rts
_no     sec
        rts
cc_tn   .byte 0
cc_te   .word 0

; cc_lobby: the topic of room 0 is the string v102
cc_lobby
        lda #<s_lobby
        sta ZP_STR
        lda #>s_lobby
        sta ZP_STR+1
        ldx #2
        jmp cc_v
; cc_rt: A = a room 0-3: v101 = its number, v102 = its topic; C=1: there is no such room
cc_rt   pha
        ldx #1
        jsr cc_vd
        pla
        bne cc_topic
        jsr cc_lobby
        clc
        rts

; cc_eb: the caller is in the room cc_room: the room, who is there, the welcome, and the notice
cc_eb   ldx cur
        lda cc_room,x
        jsr cc_rt
        lda #<n_room
        ldy #>n_room
        jsr msg_say
        jsr cc_cnt              ; (others in the room)
        bne _w
        lda #<n_alone
        ldy #>n_alone
        jsr msg_say
        jmp _wl
_w      jsr cc_who
_wl     ldx cur
        lda cc_room,x
        bne _nw
        lda #<n_welc
        ldy #>n_welc
        jsr msg_say
_nw     lda #<n_hint
        ldy #>n_hint
        jsr msg_say
        lda cur
        jsr cc_hv
        jsr cc_time
        lda #<n_ent
        ldy #>n_ent
        jmp msg_say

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

; /R [n]: to the room n (0 is the lobby); without a number back to the lobby
cc_rm   ldx cc_ap
        cpx cc_ee
        bcs _lob
        lda omsg,x
        sec
        sbc #'0'
        cmp #10
        bcs _bad
        bcc _got
_lob    lda #0
_got    sta cc_tn2
        ldx cur
        cmp cc_room,x
        beq _same
        cmp #4
        bcs _bad
        jsr cc_rt               ; (the room must exist)
        bcs _bad
        ldx cur
        lda cc_room,x
        bne _nl
        lda #<n_leave
        ldy #>n_leave
        jsr msg_say
_nl     jsr cc_note             ; the old room hears it
        lda #4
        jsr cc_mark
        lda #<m_left
        ldy #>m_left
        jsr cc_add
        jsr cc_bcast
        ldx cur
        lda cc_tn2
        sta cc_room,x
        jsr cc_eb
        jsr cc_note             ; the new room
        lda #4
        jsr cc_mark
        lda #<m_joined
        ldy #>m_joined
        jsr cc_add
        jsr cc_bcast
        jmp cc_end
_same   lda #<n_same
        ldy #>n_same
        jmp cc_say
_bad    lda #<n_nor
        ldy #>n_nor
        jmp cc_say
cc_tn2  .byte 0

; /L: every room with the callers in it
cc_list lda #<n_lhd
        ldy #>n_lhd
        jsr msg_say
        lda #0
        sta cc_r
_rm     lda cc_r
        jsr cc_rt
        bcs _nx
        lda #<n_lrm
        ldy #>n_lrm
        jsr msg_say
        lda #0
        sta cc_k
        ldx #0
_w      stx cc_x
        lda bstate,x
        cmp #B_CC
        bne _nn
        jsr cc_same
        bne _nn
        ldy cur
        ldx cc_x
        lda cc_room,x
        cmp cc_r
        bne _nn
        inc cc_k
        txa
        jsr cc_hv
        lda cc_x
        ldx #3
        jsr cc_vd
        lda #<n_lwho
        ldy #>n_lwho
        jsr msg_say
_nn     ldx cc_x
        inx
        cpx #6
        bcc _w
        lda cc_k
        bne _nx
        lda #<n_lnone
        ldy #>n_lnone
        jsr msg_say
_nx     inc cc_r
        lda cc_r
        cmp #4
        bcc _rm
        jmp cc_end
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

; cc_punct: A = - + ! = : a line of one of the forms: - name text (a whisper), + name text (said to the room, to a name), ! text (a yell), = text (an action)
cc_punct
        sta cc_ch
        lda cc_b
        clc
        adc cc_l
        sta cc_ee
        ldx cc_b
        inx
        stx cc_ap
        lda cc_ch
        cmp #'!'
        beq _t0
        cmp #'='
        beq _t0
        lda #0
        jsr cc_nm               ; the name (a port or the start of a handle) of a caller in this room
        bcs _nb
        ldx cc_mp
        bne _tx
_t0     ldx cc_ap               ; ! and =: the text starts after the spaces
_s0     cpx cc_ee
        bcs _tx
        lda omsg,x
        cmp #' '
        bne _tx
        inx
        bne _s0
_tx     stx cc_mp
        cpx cc_ee
        bcs _nt
        lda #0
        sta cc_p
        lda cc_ch
        cmp #'='
        beq _ac
        cmp #'!'
        beq _yl
        lda #1
        jsr cc_mark
        jsr cc_name
        lda #2
        jsr cc_mark
        lda cc_ch
        cmp #'-'
        bne _ad
        lda #<m_whi
        ldy #>m_whi
        jsr cc_add
        lda cc_tg
        sta cc_only             ; (only the one named hears it)
        jmp _tt
_ad     lda #<m_to1             ; Bob (to Amy): text
        ldy #>m_to1
        jsr cc_add
        lda #1
        jsr cc_mark
        lda cur
        pha
        lda cc_tg
        sta cur
        jsr cc_name             ; (cc_name names the node in cur)
        pla
        sta cur
        lda #2
        jsr cc_mark
        lda #<m_to2
        ldy #>m_to2
        jsr cc_add
        jmp _tt
_yl     lda #1                  ; Bob yells: text
        jsr cc_mark
        jsr cc_name
        lda #4
        jsr cc_mark
        lda #<m_yell
        ldy #>m_yell
        jsr cc_add
        jmp _tn
_ac     lda #4                  ; *** Bob text
        jsr cc_mark
        lda #<m_stars3
        ldy #>m_stars3
        jsr cc_add
        lda #1
        jsr cc_mark
        jsr cc_name
        lda #4
        jsr cc_mark
        lda #<m_sp
        ldy #>m_sp
        jsr cc_add
_tn     lda #4                  ; (the text is in the notice colour)
        .byte $2C
_tt     lda #3
        jsr cc_mark
        ldx cc_mp
_cp     cpx cc_ee
        bcs _ce
        lda omsg,x
        ldy cc_p
        sta CCB,y
        inc cc_p
        inx
        bne _cp
_ce     lda #13
        ldy cc_p
        sta CCB,y
        inc cc_p
        jsr cc_bcast
        jmp ed_flush
_nb     lda #<n_nobody
        ldy #>n_nobody
        jmp cc_say
_nt     lda #<n_notext
        ldy #>n_notext
        jmp cc_say

; cc_nm: the name at cc_ap (a word: one digit is a port, else the start of a handle): C=0 and cc_tg = the node, cc_mp = where the text after it starts.
; A = 0: a caller in the conference, in this room; A = 1: a caller who can get an online message (not in the conference). Always of this board, never the caller.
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
        bne _m1
        lda bstate,x
        cmp #B_CC
        bne _nx
        ldy cur
        lda cc_room,x
        cmp cc_room,y
        bne _nx
        beq _bd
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

; /OLM name text: an online message for a caller at a prompt (it shows when they are idle there), like the OLM command
cc_olm  lda #1
        jsr cc_nm
        bcs _nb
        lda cc_mp
        cmp cc_ee
        bcs _nt
        lda cc_tg
        jsr mul48
        tay
        ldx cc_mp
        lda #47
        sta cc_n
_c      cpx cc_ee
        bcs _e
        lda omsg,x
        sta inbox,y
        inx
        iny
        dec cc_n
        bne _c
_e      lda #0
        sta inbox,y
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
        lda cc_tg
        jsr cc_hv
        lda #<n_olok
        ldy #>n_olok
        jmp cc_say
_nb     lda #<n_nobody
        ldy #>n_nobody
        jmp cc_say
_nt     lda #<n_notext
        ldy #>n_notext
        jmp cc_say
cc_ch   .byte 0
cc_md   .byte 0
cc_ws   .byte 0
cc_we   .byte 0
cc_mp   .byte 0
cc_tg   .byte 0
cc_only .byte 255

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
; cc_msk: A = 0 (muffle) or 6 (hide): the name after the word is toggled in the caller's mask
cc_msk  sta cc_i
        lda #0
        jsr cc_nm
        bcs _nb
        lda cc_tg
        jsr cc_bit
        sta cc_n
        lda cc_i
        clc
        adc cur
        tay
        lda cc_mk,y
        eor cc_n
        sta cc_mk,y
        and cc_n
        sta cc_n                ; not 0: now on
        lda cc_tg
        jsr cc_hv
        lda cc_i
        lsr a
        lsr a
        asl a
        sta cc_i
        lda cc_n
        bne _on
        inc cc_i
_on     ldx cc_i
        lda _lo,x
        ldy _hi,x
        jmp cc_say
_nb     lda #<n_nobody
        ldy #>n_nobody
        jmp cc_say
_lo     .byte <n_muon, <n_muoff, <n_hion, <n_hioff
_hi     .byte >n_muon, >n_muoff, >n_hion, >n_hioff
cc_i    .byte 0
msg_flush jmp ed_flush         ; (the output the overlay has collected is sent before a message)
MSG_DEF = SCR_PROMPT            ; the texts are sections of MAIN's MODULE.TXT
        .include "msg.inc"
