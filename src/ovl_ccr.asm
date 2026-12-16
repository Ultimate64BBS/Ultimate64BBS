; ovl_ccr.asm - the conference commands that do not need the room code (CCR.OVL, slot 63), and the private chat
;
; Entered with ovl_op:
;   1  the caller typed the entry CC: "CC name [reason]" (cmd_arg) pages a caller, "CC name" answers a page
;   2  CC.OVL passed a line that starts with / and that it does not know (llen is still set): /MU /HI /OLM /CC, else Unknown
; The private chat is a room of two: a pager is in the room 3 + his port; cc_inv (core, per node) is the port + 1 of the caller he paged.
; The page is an online message (the inbox, olm_from, olm_time of the core: the caller gets it at his next idle prompt). The one who is paged
; types CC and the name of the pager (or /CC name in a room) and is moved to that room. What CC.OVL and this overlay share is cccom.asm.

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

cc_entry
        jsr cc_getcol
        jsr ccr_main
        clc
        rts
ccr_main
        lda #0
        sta e_oi
        lda #255
        sta cc_only
        lda ovl_op
        cmp #1
        beq ccr_pr
        ldx cur                 ; 2: a line that starts with /
        lda llen,x
        sta cc_l
        lda #0
        sta llen,x
        jsr om_base
        sta cc_b
        clc
        adc cc_l
        sta cc_ee
        ldx cc_b                ; /?: the commands (CC.OVL passes it on; it was CC.OVL's until step f, where cc_say moved and it fell through)
        lda omsg+1,x
        cmp #'?'
        bne _nq
        lda #<n_help
        ldy #>n_help
        jmp cc_say
_nq     lda #<w_mu
        ldy #>w_mu
        jsr cc_pre
        bcs _h
        lda #0
        beq cc_msk
_h      lda #<w_hi
        ldy #>w_hi
        jsr cc_pre
        bcs _o
        lda #6
        bne cc_msk
_o      lda #<w_olm
        ldy #>w_olm
        jsr cc_pre
        bcs _c
        jmp cc_olm
_c      lda #<w_cc
        ldy #>w_cc
        jsr cc_pre
        bcs _x
        lda cc_ap
        cmp cc_ee
        bcs _use
        jmp cc_pair
_x      lda #<w_x
        ldy #>w_x
        jsr cc_pre
        bcs _wh
        jmp cc_xp
_wh     lda #<w_who
        ldy #>w_who
        jsr cc_pre
        bcs _u
        jsr ed_flush            ; /WH: the WHO screen of the board (the node comes back to the conference: wants a SCR_WHO then B_CC)
        lda #SCR_WHO
        ldx #B_CC
        jsr start_screen
        jmp run_sync            ; (the screen may run an overlay: nothing of this one runs after it)
_u      ldx cur                 ; not a command of this overlay: CCQ.OVL has the rest (/IN /UN /PA /CO /PE /XR /NA) and says Unknown
        lda cc_l
        sta llen,x
        lda #OVL_CCQ
        sta ov_chain
        lda #4
        sta ov_chain+1
        jmp ed_flush
_use    lda #<n_cuse
        ldy #>n_cuse
        jmp cc_say

; 1: CC at a prompt: the argument is copied to this node's line buffer, where the name lookup reads it
ccr_pr  ldx cur
        lda #0
        sta llen,x
        jsr om_base
        sta cc_b
        tax
        ldy #0
_c      cpy cmd_alen
        bcs _d
        lda cmd_arg,y
        sta omsg,x
        inx
        iny
        bne _c
_d      stx cc_ee
        lda cc_b
        sta cc_ap
        lda cmd_alen
        beq ccr_pu
        jmp cc_pair
ccr_pu  lda #<n_cuse
        ldy #>n_cuse
        jmp cc_say

; /X: the caller's own conference preferences (user record byte 63), /X J and /X N toggle one, then both are shown
cc_xp   ldx cc_ap
        cpx cc_ee
        bcs _show
        lda omsg,x
        and #$DF
        ldy #1
        cmp #'J'
        beq _t
        ldy #2
        cmp #'N'
        bne _show
_t      sty cc_i
        ldx cur
        lda n_uidx,x
        jsr ur_get
        lda ur_rec+63
        eor cc_i
        sta ur_rec+63
        ldx cur
        lda n_uidx,x
        jsr ur_put
        jsr cc_ldp
_show   ldx cur
        lda cc_pf,x
        and #1
        bne _j0
        lda #<n_xj1
        ldy #>n_xj1
        bne _a
_j0     lda #<n_xj0
        ldy #>n_xj0
_a      jsr msg_say
        ldx cur
        lda cc_pf,x
        and #2
        bne _n0
        lda #<n_xn1
        ldy #>n_xn1
        bne _b
_n0     lda #<n_xn0
        ldy #>n_xn0
_b      jsr msg_say
        lda #<n_xuse
        ldy #>n_xuse
        jmp cc_say
n_xj1   .null "CCXJ1"
n_xj0   .null "CCXJ0"
n_xn1   .null "CCXN1"
n_xn0   .null "CCXN0"
n_xuse  .null "CCXUSE"
n_cuse   .null "CCCUSE"
n_page   .null "CCPAGE"
n_pair   .null "CCPAIR"
m_ty0    .null "Wants to chat: type CC "
m_ty1    .null " - type CC "

; cc_pair: the name after CC: a caller who is waiting for this one (accept), or one to page
cc_pair lda cur
        beq _na                 ; (the console has no port for a room)
        lda #2
        jsr cc_nm
        bcc _acc
        lda #1
        jsr cc_nm
        bcs _na
        lda cc_tg
        beq _na
        lda cur                 ; he muffled the pager
        jsr cc_bit
        ldx cc_tg
        and cc_mk,x
        bne _na
        lda cc_tg               ; the pager hides from him
        jsr cc_bit
        ldy cur
        and cc_mk+6,y
        bne _na
        lda cc_mp               ; (the reason is saved: the room change below says things and uses the line buffer's variables)
        sta cc_rs
        lda cur
        clc
        adc #3
        jsr cc_room_go
        ldx cur
        lda cc_tg
        clc
        adc #1
        sta cc_inv,x
        lda cc_tg
        jsr cc_hv
        lda #<n_page
        ldy #>n_page
        jsr msg_say
        jsr cc_pagemsg
        jmp cc_end
_na     lda #<n_noav
        ldy #>n_noav
        jmp cc_say
_acc    lda cc_tg
        pha
        clc
        adc #3
        jsr cc_room_go
        pla
        tax
        lda #0
        sta cc_inv,x
        txa
        jsr cc_hv
        lda #<n_pair
        ldy #>n_pair
        jsr msg_say
        jsr cc_note
        lda #4
        jsr cc_mark
        lda #<m_joined
        ldy #>m_joined
        jsr cc_add
        jsr cc_bcast
        jmp cc_end
cc_rs   .byte 0

; cc_room_go: A = a room: this caller is in it (in the conference already: the old room hears that he left; at a prompt he joins)
cc_room_go
        sta cc_i2
        ldx cur
        lda bstate,x
        cmp #B_CC
        bne _fresh
        jsr cc_note
        lda #4
        jsr cc_mark
        lda #<m_left
        ldy #>m_left
        jsr cc_add
        jsr cc_bcast
        jmp _set
_fresh  lda #B_CC
        sta bstate,x
        lda #0
        sta llen,x
        jsr cc_clr
_set    ldx cur
        lda cc_i2
        sta cc_room,x
        lda #0
        sta cc_len,x
        rts

; cc_pagemsg: the page for node cc_tg: the reason (18 characters at most) and "type CC" and this caller's handle
cc_pagemsg
        lda #0
        sta cc_p
        ldx cc_rs
_r      cpx cc_ee
        bcs _re
        lda cc_p
        cmp #18
        bcs _re
        lda omsg,x
        ldy cc_p
        sta CCB,y
        inc cc_p
        inx
        bne _r
_re     lda cc_p
        beq _nr
        lda #<m_ty1
        ldy #>m_ty1
        bne _a
_nr     lda #<m_ty0
        ldy #>m_ty0
_a      jsr cc_add
        lda cur
        jsr cc_hv
        ldx #0
_h      lda bi_gstr,x
        beq _e
        ldy cc_p
        sta CCB,y
        inc cc_p
        inx
        cpx #16
        bcc _h
_e      lda cc_p
        sta cc_n2
        lda #<CCB
        sta ZP_STR
        lda #>CCB
        sta ZP_STR+1
        jmp cc_osend

; /OLM name text: an online message for a caller at a prompt (it shows when they are idle there), like the OLM command
cc_olm  lda #1
        jsr cc_nm
        bcs _nb
        lda cc_mp
        cmp cc_ee
        bcs _nt
        lda cc_ee
        sec
        sbc cc_mp
        cmp #48
        bcc _l
        lda #47
_l      sta cc_n2
        lda #<omsg
        clc
        adc cc_mp
        sta ZP_STR
        lda #>omsg
        adc #0
        sta ZP_STR+1
        jsr cc_osend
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

msg_flush jmp ed_flush         ; (the output the overlay has collected is sent before a message)
MSG_DEF = SCR_PROMPT            ; the texts are sections of MAIN's MODULE.TXT
        .include "msg.inc"
