; ovl_cc.asm - the conference (CC.OVL): callers chat with each other, a line at a time (see docs/overlay.md)
;
; Entered with ovl_op:
;   1  the caller typed the entry CONF: he joins (B_CC), the others are told, "who is here" is shown
;   2  a line was typed (omsg, llen): /Q leaves, /W says who is here, anything else goes to the others as "Name: text"
;   3  a line waits in this node's inbox and nothing is being typed (line_key in board.asm): it is shown
; The code and data it shares with CCR.OVL (/MU /HI /OLM /CC, the private chat) is cccom.asm.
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
CC_LEAN = 1
        .include "cccom.asm"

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
_e      cmp #'C'              ; entry CC: the private chat (CCR.OVL op 1)
        bne _e2
        lda #OVL_CCR
        ldx #1
        bne _ch
_e2     cmp #'E'              ; entry CE: E n, the sysop edits a message (MSGS3.OVL)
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
        jsr cc_clr              ; (the lobby, nobody muffled or hidden from, no page waiting: a new caller on this port starts clean)
        jsr cc_ldp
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
cc_quit ldx cur
        lda #0
        sta cc_inv,x            ; (a page that nobody answered is cancelled)
        jsr cc_note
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
_o      ldx cur                 ; not a command of this overlay: CCR.OVL has the rest (/MU /HI /OLM /CC) and says Unknown
        lda cc_l
        sta llen,x
        lda #OVL_CCR
        sta ov_chain
        lda #2
        sta ov_chain+1
        jmp ed_flush
cc_hlp  lda #<n_help
        ldy #>n_help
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
_lob    lda #1                  ; /R alone: between the lobby and the caller's own private room (CCP.OVL)
        jmp cc_fwd
_got    sta cc_tn2
        ldx cur
        cmp cc_room,x
        beq _same
        cmp #4
        bcc _pub
        cmp #9
        bcs _bad
        lda #2                  ; a private room: CCP.OVL
        jmp cc_fwd
_pub    jsr cc_rt               ; (the room must exist)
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
        lda #3                  ; the private rooms: CCP.OVL op 3
        jmp cc_fwd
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

; cc_fwd: A = an op of CCP.OVL (private rooms): it runs next with this line (llen is put back for it)
cc_fwd  sta ov_chain+1
        ldx cur
        lda cc_l
        sta llen,x
        lda #OVL_CCP
        sta ov_chain
        jmp ed_flush
msg_flush jmp ed_flush         ; (the output the overlay has collected is sent before a message)
MSG_DEF = SCR_PROMPT            ; the texts are sections of MAIN's MODULE.TXT
        .include "msg.inc"
