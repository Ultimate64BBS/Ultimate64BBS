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
CC_LEAN = 1
        .include "cccom.asm"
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
        cmp #6
        beq cx_acc
        cmp #12
        beq cx_cap
        ldy #3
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

cx_topic
        lda cp_p
        jsr cp_fetch
        ldy #0
        ldx cc_mp
_c      cpx cc_ee
        bcs _ce
        cpy #15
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
        jmp cx_show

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
cx_show lda cp_p
        jsr cp_topic
        lda #3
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

xn      .byte 2, 7, 9, 10
xm      .byte $10, $02, $04, $08
xv      .byte 3, 5, 6, 7
xs0     .word s_hand, s_open, s_no, s_no
xs1     .word s_real, s_clos, s_yes, s_yes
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
