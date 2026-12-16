; ovl_ccx.asm - /XR, the preferences of a private room (CCX.OVL, slot 18)
; CCP.OVL passes the line (llen set) as op 1; the caller must control the room (or be the sysop). /XR alone shows the menu, /XR n value
; changes one: 1 topic, 2 names (switch), 6 access lo-hi (user levels 0-3), 7 doors open or closed (switch), 9 show on /L (switch),
; 10 public room (switch), 12 the most callers in the room (0 = no limit, 6 at most). State: core cc_rf (flags) and cc_ra (access, capacity)
; per port; the topic is in the REU entry (ccpcom.asm). cc_rf: $80 in use, $40 everybody invited, $20 permanent, $10 real names,
; $08 public (no invitation needed), $04 shown in /L to everybody, $02 doors closed. cc_ra: bits 0-1 the lowest level, 2-3 the highest
; level xor 3, 4-6 the capacity (so a cleared byte is 0-3 and no limit).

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
CC_LEAN = 2
CC_XM = 0
        .include "cccom.asm"
CP_LEN = 64
CPQ = 0
        .include "ccpcom.asm"

cc_entry
        jsr cc_getcol
        jsr cx_main
        clc
        rts
cx_main
        lda #0
        sta e_oi
        sta cx_n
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
        lda ovl_op
        cmp #4
        bne _o4
        jmp cx_list
_o4     cmp #5
        bne _o5
        jmp cx_ent
_o5     cmp #1
        bne cx_off
        lda #<w_xr
        ldy #>w_xr
        jsr cc_pre              ; (cc_ap: after the command word)
        jsr cp_ctl
        bcs cx_na
        ldx cc_ap
_d      cpx cc_ee
        bcs _dn
        lda omsg,x
        sec
        sbc #'0'
        cmp #10
        bcs _dn
        sta cx_t
        lda cx_n
        asl a
        sta cx_u
        asl a
        asl a
        clc
        adc cx_u
        adc cx_t
        sta cx_n
        inx
        bne _d
_dn
_sp     cpx cc_ee
        bcs _vs
        lda omsg,x
        cmp #' '
        bne _vs
        inx
        bne _sp
_vs     stx cc_mp               ; the value starts here
        lda cx_n
        cmp #1
        beq cx_topic
        cmp #16
        beq cx_entry
        cmp #17
        beq cx_exit
        cmp #13
        beq cx_lurk
        cmp #6
        beq cx_acc
        cmp #12
        beq cx_cap
        ldy #4
_t      cmp xn,y
        beq _tg
        dey
        bpl _t
        bmi cx_show
_tg     ldx cp_p
        lda cc_rf,x
        eor xm,y
        sta cc_rf,x
        jmp cx_show
cx_na   jmp cp_na

; op 5: a caller has moved into a private room: the room's entry message, if it has one, is shown to him
cx_ent  ldx cur
        lda cc_room,x
        sec
        sbc #3
        jsr cp_fetch
        lda cp_ent+32
        beq _e
        jsr cx_ce
        lda #<n_rmsg
        ldy #>n_rmsg
        jsr msg_say
_e      jmp cc_end
n_rmsg  .null "CCRMSG"
cx_ce   ldx #31                 ; the entry message is the string v109
_c      lda cp_ent+32,x
        sta bi_gstr + 9 * 32,x
        dex
        bpl _c
        rts

; ---- op 4: the end of /L: the private rooms the caller may see (CCP.OVL passes it on) ----
cx_list lda #1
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



; ops 2 and 3: /IN name and /UN name of an account that is not logged on (CCQ.OVL found nobody on the board): the account is looked up
; in the user list, its number is put in (or taken out of) the invited list. The line is parsed again here.
cx_off  lda #<w_in
        ldy #>w_in
        ldx ovl_op
        cpx #3
        bne _w
        lda #<w_un
        ldy #>w_un
_w      jsr cc_pre
        jsr cp_ctl
        bcs cx_na
        ldx cc_ap
        ldy #0
_c      cpx cc_ee
        bcs _e
        lda omsg,x
        cmp #' '
        beq _e
        sta ur_name,y
        inx
        iny
        cpy #35
        bcc _c
_e      lda #0
        sta ur_name,y
        jsr ur_find
        bcs _nb
        lda ur_idx
        sta cx_u
        lda cp_p
        jsr cp_fetch
        lda ovl_op
        cmp #3
        beq _rm
        ldy #15                 ; invite: already in the list, or the first free place
_f      lda cp_ent+16,y
        cmp cx_u
        beq _ok
        dey
        bpl _f
        ldy #15
_g      lda cp_ent+16,y
        beq _put
        dey
        bpl _g
        jmp cp_na               ; (the list is full)
_put    lda cx_u
        sta cp_ent+16,y
        bne _st
_rm     ldy #15
_r      lda cp_ent+16,y
        cmp cx_u
        bne _rn
        lda #0
        sta cp_ent+16,y
_rn     dey
        bpl _r
_st     lda cp_p
        jsr cp_store
_ok     lda #<(ur_rec+UR_NAME)
        sta ZP_STR
        lda #>(ur_rec+UR_NAME)
        sta ZP_STR+1
        ldx #0
        jsr cc_v
        lda #<n_inv
        ldy #>n_inv
        ldx ovl_op
        cpx #3
        bne _sy
        lda #<n_unv
        ldy #>n_unv
_sy     jmp cc_say
_nb     lda #<n_nobody
        ldy #>n_nobody
        jmp cc_say

cx_lurk lda #0                  ; 13: minutes, 0-99
        sta cx_u
        ldx cc_mp
_l      cpx cc_ee
        bcs _d
        lda omsg,x
        sec
        sbc #'0'
        cmp #10
        bcs _d
        sta cx_t
        lda cx_u
        asl a
        sta cx_i
        asl a
        asl a
        clc
        adc cx_i
        adc cx_t
        sta cx_u
        inx
        bne _l
_d      lda cx_u
        cmp #100
        bcs _sh
        ldx cp_p
        sta cc_lk,x
_sh     jmp cx_show
cx_exit
        lda #64                 ; 17: the exit message is the second half of the room's entry: fetched into cp_ent from its start
        sta cp_ro
        lda #0
        ldx #30
        bne cx_tx
cx_entry
        lda #32                 ; 16: the entry message, 30 characters from cp_ent+32
        ldx #62
        bne cx_tx
cx_topic
        lda #0
        ldx #15
cx_tx   sta cx_u
        stx cx_t
        lda cp_p
        jsr cp_fetch
        ldy cx_u
        ldx cc_mp
_c      cpx cc_ee
        bcs _ce
        cpy cx_t
        bcs _ce
        lda omsg,x
        sta cp_ent,y
        inx
        iny
        bne _c
_ce     lda #0
        sta cp_ent,y
        lda cp_p
        jsr cp_store
        lda cp_ro               ; the exit message: bit 7 of cc_ra says whether there is one
        beq _nf
        ldx cp_p
        lda cc_ra,x
        and #$7F
        ldy cp_ent
        beq _sf
        ora #$80
_sf     sta cc_ra,x
_nf     jmp cx_show

; 6 lo-hi, or lo alone (the highest stays)
cx_acc  ldx cp_p
        lda cc_ra,x
        lsr a
        lsr a
        and #3
        eor #3
        sta cx_hi
        ldx cc_mp
        cpx cc_ee
        bcs cx_show
        lda omsg,x
        sec
        sbc #'0'
        cmp #4
        bcs cx_show
        sta cx_lo
        inx
        cpx cc_ee
        bcs _ck
        lda omsg,x
        cmp #'-'
        bne _ck
        inx
        cpx cc_ee
        bcs cx_show
        lda omsg,x
        sec
        sbc #'0'
        cmp #4
        bcs cx_show
        sta cx_hi
_ck     lda cx_hi
        cmp cx_lo
        bcc cx_show             ; (the highest is under the lowest: refused)
        eor #3
        asl a
        asl a
        ora cx_lo
        sta cx_t
        ldx cp_p
        lda cc_ra,x
        and #$F0
        ora cx_t
        sta cc_ra,x
        jmp cx_show

cx_cap  ldx cc_mp
        cpx cc_ee
        bcs cx_show
        lda omsg,x
        sec
        sbc #'0'
        cmp #7
        bcs cx_show
        asl a
        asl a
        asl a
        asl a
        sta cx_t
        ldx cp_p
        lda cc_ra,x
        and #$8F
        ora cx_t
        sta cc_ra,x

; the menu: the variables v102 the topic, v103 names, v104 access, v105 doors, v106 show, v107 public, v101 capacity
cx_show lda #0
        sta cp_ro
        lda cp_p
        jsr cp_topic
        jsr cx_ce
        ldx cp_p                ; the lurk timeout as two characters, v111
        lda cc_lk,x
        ldy #'0'
_t      cmp #10
        bcc _o
        sbc #10
        iny
        bne _t
_o      clc
        adc #'0'
        sta bi_gstr + 11 * 32 + 1
        sty bi_gstr + 11 * 32
        lda #0
        sta bi_gstr + 11 * 32 + 2
        lda #64                 ; and the exit message (the second half of the entry), v110
        sta cp_ro
        lda cp_p
        jsr cp_fetch
        ldx #31
_xm     lda cp_ent,x
        sta bi_gstr + 10 * 32,x
        dex
        bpl _xm
        lda #4
        sta cx_i
_r      ldy cx_i
        ldx cp_p
        lda cc_rf,x
        and xm,y
        beq _c0
        tya
        asl a
        tay
        lda xs1,y
        sta ZP_STR
        lda xs1+1,y
        bne _v
_c0     tya
        asl a
        tay
        lda xs0,y
        sta ZP_STR
        lda xs0+1,y
_v      sta ZP_STR+1
        ldy cx_i
        ldx xv,y
        jsr cc_v
        dec cx_i
        bpl _r
        ldx cp_p
        lda cc_ra,x
        and #3
        clc
        adc #'0'
        sta cx_ab
        lda cc_ra,x
        lsr a
        lsr a
        and #3
        eor #3
        clc
        adc #'0'
        sta cx_ab+2
        lda #<cx_ab
        sta ZP_STR
        lda #>cx_ab
        sta ZP_STR+1
        ldx #4
        jsr cc_v
        ldx cp_p
        lda cc_ra,x
        lsr a
        lsr a
        lsr a
        lsr a
        and #7
        clc
        adc #'0'
        sta cx_cb
        lda #<cx_cb
        sta ZP_STR
        lda #>cx_cb
        sta ZP_STR+1
        ldx #1
        jsr cc_v
        lda #<n_xr
        ldy #>n_xr
        jmp cc_say

xn      .byte 2, 7, 9, 10, 11
xm      .byte $10, $02, $04, $08, $01
xv      .byte 3, 5, 6, 7, 0
xs0     .word s_hand, s_open, s_no, s_no, s_no
xs1     .word s_real, s_clos, s_yes, s_yes, s_yes
s_open  .null "Open"
s_clos  .null "Closed"
s_yes   .null "Yes"
s_no    .null "No"
cx_ab   .byte '0', '-', '3', 0
cx_cb   .byte '0', 0
cx_n    .byte 0
cx_t    .byte 0
cx_u    .byte 0
cx_i    .byte 0
cx_lo   .byte 0
cx_hi   .byte 0

msg_flush jmp ed_flush
MSG_DEF = SCR_PROMPT
        .include "msg.inc"
