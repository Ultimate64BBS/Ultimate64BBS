; ovl_ccq.asm - the control commands of the private rooms (CCQ.OVL, slot 17): /IN /UN /PA /CO /PE (the others go on to CCP.OVL op 4)
; CCR.OVL passes the line (llen set) as op 4. The rooms themselves, and moving into them, are CCP.OVL; state: see ovl_ccp.asm.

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
CC_XM = 0
        .include "cccom.asm"
CP_LEN = 64
CPQ = 1
        .include "ccpcom.asm"

cc_entry
        jsr cc_getcol
        jsr ccq_main
        clc
        rts
ccq_main
        lda #0
        sta e_oi
        sta cp_new
        lda #255
        sta cc_only
        ldx cur
        lda llen,x
        sta cc_l
        lda #0
        sta llen,x
        jsr om_base
        sta cc_b
        clc
        adc cc_l
        sta cc_ee
cp_cmds lda #<w_in
        ldy #>w_in
        jsr cc_pre
        bcs _u
        jmp cp_in
_u      lda #<w_un
        ldy #>w_un
        jsr cc_pre
        bcs _p
        jmp cp_un
_p      lda #<w_pa
        ldy #>w_pa
        jsr cc_pre
        bcs _e
        jmp cp_pa
_e      lda #<w_pe
        ldy #>w_pe
        jsr cc_pre
        bcs _c
        jmp cp_pe
_c      lda #<w_co
        ldy #>w_co
        jsr cc_pre
        bcs _x
        jmp cp_co
_x      lda #OVL_CCP            ; not a command of this overlay: CCP.OVL has /XR /NA /V and says Unknown
        ldy #4
cq_ch   ldx cur                 ; the line goes on to overlay A, op Y
        sta ov_chain
        lda cc_l
        sta llen,x
        sty ov_chain+1
        jmp ed_flush

; ---- /IN ----
cp_in   jsr cp_ctl
        bcs cp_na
        ldx cc_ap
        cpx cc_ee
        bcs _use
        lda omsg,x
        cmp #'*'
        bne _one
        ldx cp_p                ; everybody: a flag
        lda cc_rf,x
        ora #$40
        sta cc_rf,x
        lda #0
        sta cp_cnt
        ldx #5
_a      stx cp_t
        cpx cur
        beq _an
        stx cc_tg
        jsr cp_olm
_an     ldx cp_t
        dex
        bpl _a
        lda #<n_inva
        ldy #>n_inva
        jsr msg_say
        jmp _cn
_one    lda #3
        jsr cc_nm
        bcs _nb
        jsr cp_add
        bcs cp_na2
        lda #0
        sta cp_cnt
        jsr cp_olm
        lda cc_tg
        jsr cc_hv
        lda #<n_inv
        ldy #>n_inv
        jsr msg_say
_cn     lda cp_cnt
        ldx #1
        jsr cc_vd
        lda #<n_olmn
        ldy #>n_olmn
        jsr msg_say
        jmp cc_end
_use    lda #<n_inuse
        ldy #>n_inuse
        jmp cc_say
_nb     lda #OVL_CCX            ; not on the board: an account that is not logged on (CCX.OVL op 2)
        ldy #2
        bne cq_ch
cp_na2  jmp cp_na

; cp_add: the account of node cc_tg is in the invited list of port cp_p; C=1 when the list is full
cp_add  lda cp_p
        jsr cp_fetch
        ldx cc_tg
        lda n_uidx,x
        beq _no
        ldy #15
_f      cmp cp_ent+16,y
        beq _ok
        dey
        bpl _f
        ldy #15
_e      ldx cp_ent+16,y
        beq _put
        dey
        bpl _e
_no     sec
        rts
_put    sta cp_ent+16,y
        lda cp_p
        jsr cp_store
_ok     clc
        rts

; cp_olm: node cc_tg gets an online message with the invitation when it can (cp_cnt counts them)
cp_olm  ldx cc_tg
        lda node_state,x
        cmp #2
        bne _x
        lda n_in,x
        beq _x
        lda n_wel,x
        bne _x
        lda n_muf,x
        bne _x
        lda n_hide,x
        bne _x
        lda olm_from,x
        bne _x
        lda bstate,x
        cmp #B_CC
        beq _x
        jsr cc_same
        bne _x
        lda #0
        sta cc_p
        lda #<m_inv1
        ldy #>m_inv1
        jsr cc_add
        ldx cur
        lda cc_room,x
        clc
        adc #'0'
        sta cc_dp
        ldy cc_p
        sta CCB,y
        inc cc_p
        lda #<m_inv2
        ldy #>m_inv2
        jsr cc_add
        ldy cc_p
        lda cc_dp
        sta CCB,y
        inc cc_p
        lda cc_p
        sta cc_n2
        lda #<CCB
        sta ZP_STR
        lda #>CCB
        sta ZP_STR+1
        jsr cc_osend
        inc cp_cnt
_x      rts

; ---- /UN ----
cp_un   jsr cp_ctl
        bcs cp_na2
        ldx cc_ap
        cpx cc_ee
        bcs _use
        lda omsg,x
        cmp #'*'
        bne _one
        lda cp_p                ; everybody: the list and the flag are cleared
        jsr cp_fetch
        ldx #15
        lda #0
_z      sta cp_ent+16,x
        dex
        bpl _z
        lda cp_p
        jsr cp_store
        ldx cp_p
        lda cc_rf,x
        and #$BF
        sta cc_rf,x
        lda #<n_unva
        ldy #>n_unva
        jmp cc_say
_one    lda #3
        jsr cc_nm
        bcs _nb
        lda cp_p
        jsr cp_fetch
        ldx cc_tg
        lda n_uidx,x
        ldy #15
_f      cmp cp_ent+16,y
        bne _nx
        pha
        lda #0
        sta cp_ent+16,y
        pla
_nx     dey
        bpl _f
        lda cp_p
        jsr cp_store
        ldx cc_tg               ; in this room: moved to the lobby
        lda bstate,x
        cmp #B_CC
        bne _say
        lda cc_room,x
        ldy cur
        cmp cc_room,y
        bne _say
        jsr cp_kick
_say    lda cc_tg
        jsr cc_hv
        lda #<n_unv
        ldy #>n_unv
        jmp cc_say
_use    lda #<n_inuse
        ldy #>n_inuse
        jmp cc_say
_nb     lda #OVL_CCX            ; (CCX.OVL op 3)
        ldy #3
        bne cq_ch

; cp_kick: the caller in node cc_tg leaves the room: the room is told, he goes to the lobby and is told too
cp_kick lda cur
        pha
        lda cc_tg
        sta cur                 ; (the notice names the caller of node cur)
        jsr cc_note
        lda #4
        jsr cc_mark
        lda #<m_left
        ldy #>m_left
        jsr cc_add
        jsr cc_bcast
        pla
        sta cur
        ldx cc_tg
        lda #0
        sta cc_room,x
        sta cc_len,x
        ldx cur                 ; what he is told goes through the room of this caller, which is made his for a moment
        lda cc_room,x
        pha
        lda #0
        sta cc_room,x
        lda cc_tg
        sta cc_only
        lda #0
        sta cc_p
        lda #4
        jsr cc_mark
        lda #<m_rem
        ldy #>m_rem
        jsr cc_add
        jsr cc_bcast
        pla
        ldx cur
        sta cc_room,x
        lda #255
        sta cc_only
        rts

; ---- /PA ----
cp_pa   jsr cp_ctl
        bcs cp_na2
        lda #0
        jsr cc_nm
        bcs _nb
        ldx cp_p
        lda cc_tg
        clc
        adc #1
        sta cc_rc,x
        lda cc_tg
        jsr cc_hv
        lda #<n_pass
        ldy #>n_pass
        jsr msg_say
        lda cur
        pha
        lda cc_tg
        sta cur
        lda #0
        sta cc_p
        lda #4
        jsr cc_mark
        lda #<m_stars
        ldy #>m_stars
        jsr cc_add
        lda #1
        jsr cc_mark
        jsr cc_name
        lda #4
        jsr cc_mark
        lda #<m_ctl
        ldy #>m_ctl
        jsr cc_add
        lda #13
        ldy cc_p
        sta CCB,y
        inc cc_p
        pla
        sta cur
        jsr cc_bcast
        jmp cc_end
_nb     lda #<n_nobody
        ldy #>n_nobody
        jmp cc_say

; ---- /CO and /PE: the sysop's ----
cp_sys  ldx cur
        lda n_level,x
        cmp #3
        bcc _no
        lda cc_room,x
        cmp #4
        bcc _no
        sbc #3
        sta cp_p
        clc
        rts
_no     sec
        rts
cp_co   jsr cp_sys
        bcs cp_na2
        ldx cp_p
        ldy cur
        iny
        tya
        sta cc_rc,x
        lda #<n_ctl
        ldy #>n_ctl
        jmp cc_say
cp_pe   jsr cp_sys
        bcs cp_na2
        ldx cp_p
        lda cc_rf,x
        eor #$20
        sta cc_rf,x
        and #$20
        beq _off
        lda #<n_peon
        ldy #>n_peon
        jmp cc_say
_off    lda #<n_peof
        ldy #>n_peof
        jmp cc_say

msg_flush jmp ed_flush         ; (the output the overlay has collected is sent before a message)
MSG_DEF = SCR_PROMPT            ; the texts are sections of MAIN's MODULE.TXT
        .include "msg.inc"
