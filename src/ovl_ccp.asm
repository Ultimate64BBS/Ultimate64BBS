; ovl_ccp.asm - the private rooms of the conference: moving into them (CCP.OVL, slot 16; the control commands are CCQ.OVL, slot 17)
;
; Entered with ovl_op:
;   1  /R alone (CC.OVL passed the line, llen set): from the lobby or a sysop's room to the caller's own private room (made the first
;      time), from a private room back to the lobby
;   2  /R n with n 4-8: into a private room (n = 3 + the port of its owner); only invited callers (a list of accounts, or everybody), the
;      controller and the sysop (level 3) may
;   3  the end of /L: the private rooms the caller may see (the ones he is in; the sysop sees all)
;   4  CCQ.OVL passed a line it does not know: /XR /NA /V, else Unknown
; State: core cc_rf, cc_rc per port (flags, controller); the REU (bank 12, $C600 + port * 32): the topic (16) and the invited accounts (16).
; A private room is valid while it is in use and somebody is in it (or it is permanent): an empty one is made again from nothing.
; (docs/conference-plan.md, step e)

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
CC_LEAN = 0
        .include "cccom.asm"
CPQ = 0
        .include "ccpcom.asm"

cc_entry
        jsr cc_getcol
        jsr ccp_main
        clc
        rts
ccp_main
        lda #0
        sta e_oi
        sta cp_new
        lda #255
        sta cc_only
        lda ovl_op
        cmp #3
        bne _ln
        ldx cur
        lda #0
        sta llen,x
        jmp cp_list
_ln     ldx cur                 ; the line
        lda llen,x
        sta cc_l
        lda #0
        sta llen,x
        jsr om_base
        sta cc_b
        clc
        adc cc_l
        sta cc_ee
        lda ovl_op
        cmp #4
        beq cp_cmds
        lda #<w_room
        ldy #>w_room
        jsr cc_pre              ; (cc_ap: where the number starts)
        lda ovl_op
        cmp #1
        beq cp_own
        jmp cp_num

; ---- 1: /R alone ----
cp_own  ldx cur
        lda cc_room,x
        cmp #4
        bcc _go
        jmp cp_bounce           ; in a private room: back to the lobby
_go     lda cur
        beq cp_na               ; (the console has no port of its own)
        sta cp_p
        tax
        jsr cp_valid
        bcc _ex
        ldx cp_p                ; made the first time: the caller controls it, no topic, nobody invited
        lda #$80
        sta cc_rf,x
        ldy cur
        iny
        tya
        sta cc_rc,x
        ldx #31
        lda #0
_z      sta cp_ent,x
        dex
        bpl _z
        ldx cp_p
        sta cc_ra,x             ; (any level, no limit)
        lda cp_p
        jsr cp_store
        lda #1
        sta cp_new
_ex     lda cp_p
        clc
        adc #3
        jmp cp_go

; cp_bounce: the line is made "/R 0" and CC.OVL does it
cp_bounce
        ldx cc_b
        lda #'/'
        sta omsg,x
        lda #'R'
        sta omsg+1,x
        lda #' '
        sta omsg+2,x
        lda #'0'
        sta omsg+3,x
        ldx cur
        lda #4
        sta llen,x
        lda #OVL_CC
        sta ov_chain
        lda #2
        sta ov_chain+1
        jmp ed_flush

; ---- 2: /R n ----
cp_num  ldx cc_ap
        lda omsg,x
        sec
        sbc #'0'
        cmp #9
        bcs _bad
        cmp #4
        bcc _bad
        sta cp_s
        ldx cur
        cmp cc_room,x
        beq _same
        sec
        sbc #3
        sta cp_p
        tax
        jsr cp_valid
        bcs _bad
        jsr cp_enter
        bcs cp_na
        lda cp_s
        jmp cp_go
_same   lda #<n_same
        ldy #>n_same
        jmp cc_say
_bad    lda #<n_nor
        ldy #>n_nor
        jmp cc_say

; cp_enter: C=0 when the caller may enter the room of port cp_p: the sysop, the controller, a room that invited everybody, or an invited account
cp_enter
        ldx cur
        lda n_level,x
        cmp #3
        bcs _ok
        ldx cp_p
        ldy cur
        iny
        tya
        cmp cc_rc,x
        beq _ok
        lda cc_rf,x
        and #2                  ; the doors are closed
        bne _no
        lda cc_ra,x             ; the level must be in the range
        and #3
        sta cp_t
        ldy cur
        lda n_level,y
        cmp cp_t
        bcc _no
        lda cc_ra,x
        lsr a
        lsr a
        and #3
        eor #3
        sta cp_t
        ldy cur
        lda n_level,y
        cmp cp_t
        beq _lv
        bcs _no
_lv     lda cc_ra,x             ; capacity
        lsr a
        lsr a
        lsr a
        lsr a
        and #7
        beq _cp
        sta cp_t
        lda #0
        sta cp_cnt
        ldx #5
_cl     stx cc_x
        lda bstate,x
        cmp #B_CC
        bne _cn
        lda cp_p
        clc
        adc #3
        cmp cc_room,x
        bne _cn
        jsr cc_same
        bne _cn
        inc cp_cnt
_cn     ldx cc_x
        dex
        bpl _cl
        lda cp_cnt
        cmp cp_t
        bcs _no
_cp     ldx cp_p
        lda cc_rf,x
        and #$48                ; everybody invited, or a public room
        bne _ok
        lda cp_p
        jsr cp_fetch
        ldx cur
        lda n_uidx,x
        beq _no
        ldy #15
_l      cmp cp_ent+16,y
        beq _ok
        dey
        bpl _l
_no     sec
        rts
_ok     clc
        rts

; cp_go: A = a room (4-8): the caller moves there; the old room is told, the new one
cp_go   sta cp_s
        ldx cur
        lda cc_room,x
        bne _nl
        lda #<n_leave
        ldy #>n_leave
        jsr msg_say
_nl     jsr cc_note
        lda #4
        jsr cc_mark
        lda #<m_left
        ldy #>m_left
        jsr cc_add
        jsr cc_bcast
        ldx cur
        lda cp_s
        sta cc_room,x
        lda cp_s
        ldx #1
        jsr cc_vd
        lda cp_s
        sec
        sbc #3
        jsr cp_topic
        lda #<n_priv
        ldy #>n_priv
        jsr msg_say
        jsr cc_cnt
        bne _w
        lda #<n_alone
        ldy #>n_alone
        jsr msg_say
        jmp _wl
_w      jsr cc_who
_wl     lda cp_new
        beq _nh
        lda #<n_hint2
        ldy #>n_hint2
        jsr msg_say
_nh     lda #<n_hint
        ldy #>n_hint
        jsr msg_say
        lda cur
        jsr cc_hv
        jsr cc_time
        lda #<n_ent
        ldy #>n_ent
        jsr msg_say
        jsr cc_note
        lda #4
        jsr cc_mark
        lda #<m_joined
        ldy #>m_joined
        jsr cc_add
        jsr cc_bcast
        jmp cc_end

; ---- 3: the end of /L ----
cp_list lda #1
        sta cp_p
_p      ldx cp_p
        jsr cp_valid
        bcs _nx
        ldx cp_p
        lda cc_rf,x
        and #4                  ; (shown to everybody)
        bne _show
        ldx cur                 ; shown to the callers in it and to the sysop
        lda n_level,x
        cmp #3
        bcs _show
        lda cc_room,x
        sec
        sbc #3
        cmp cp_p
        bne _nx
_show   lda cp_p
        clc
        adc #3
        ldx #1
        jsr cc_vd
        lda cp_p
        jsr cp_topic
        lda #<n_lprv
        ldy #>n_lprv
        jsr msg_say
        ldx #0
_w      stx cc_x
        lda bstate,x
        cmp #B_CC
        bne _nn
        lda cc_room,x
        sec
        sbc #3
        cmp cp_p
        bne _nn
        jsr cc_same
        bne _nn
        txa
        jsr cc_hv
        lda cc_x
        ldx #3
        jsr cc_vd
        lda cc_x
        clc
        adc #1
        ldx cp_p
        cmp cc_rc,x
        beq _ct
        lda #<n_lwho
        ldy #>n_lwho
        bne _sy
_ct     lda #<n_lwhc
        ldy #>n_lwhc
_sy     jsr msg_say
_nn     ldx cc_x
        inx
        cpx #6
        bcc _w
_nx     inc cp_p
        lda cp_p
        cmp #6
        bcc _p
        jmp cc_end

cp_na3  jmp cp_na
; ---- 4: the commands CCQ.OVL did not take ----
cp_cmds lda #<w_xr
        ldy #>w_xr
        jsr cc_pre
        bcs _n
        lda #OVL_CCX            ; /XR is CCX.OVL (the line goes on)
        sta ov_chain
        lda #1
        sta ov_chain+1
        ldx cur
        lda cc_l
        sta llen,x
        jmp ed_flush
_n      lda #<w_na
        ldy #>w_na
        jsr cc_pre
        bcs _v
        jmp cp_nm
_v      lda #<w_ve
        ldy #>w_ve
        jsr cc_pre
        bcs _k
        jmp cp_na               ; /Verify: boards are not linked
_k      lda #<n_unk
        ldy #>n_unk
        jmp cc_say

; ---- /NA ----
cp_nm   ldx cur
        lda cc_nr,x
        eor #1
        sta cc_nr,x
        beq _real
        lda #<n_naof
        ldy #>n_naof
        jmp cc_say
_real   lda #<n_naon
        ldy #>n_naon
        jmp cc_say

msg_flush jmp ed_flush         ; (the output the overlay has collected is sent before a message)
MSG_DEF = SCR_PROMPT            ; the texts are sections of MAIN's MODULE.TXT
        .include "msg.inc"
