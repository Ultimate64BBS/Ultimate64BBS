; ccpcom.asm - what CCP.OVL and CCQ.OVL share: the strings, the variables and the REU entry of a private room
w_in    .null "INVITE"
w_un    .null "UNINVITE"
w_pa    .null "PASS"
w_pe    .null "PERMA"
w_co    .null "CONTROL"
        .if CPQ == 0
w_xr    .null "XR"
w_na    .null "NAME"
w_ve    .null "VERIFY"
n_priv  .null "CCPRIV"
n_hint2 .null "CCHINT2"
        .endif
n_inv   .null "CCINV"
n_inva  .null "CCINVA"
n_olmn  .null "CCOLMN"
n_inuse .null "CCINUSE"
n_unv   .null "CCUNI"
n_unva  .null "CCUNA"
n_pass  .null "CCPASS"
n_ctl   .null "CCCTL"
n_peon  .null "CCPEON"
n_peof  .null "CCPEOF"
        .if CPQ == 0
n_xr    .null "CCXR"
n_naon  .null "CCNAON"
n_naof  .null "CCNAOF"
n_lprv  .null "CCLPRV"
n_lwhc  .null "CCLWHC"
s_none  .null "<none>"
s_hand  .null "Handles"
s_real  .null "Real names"
        .endif
m_inv1  .null "Invite to room "
m_inv2  .null ": type J, /R "
m_ctl   .null " has control."
m_rem   .null "You were removed from the room.", 13

cp_ro   .byte 0
cp_p    .byte 0
cp_s    .byte 0
cp_new  .byte 0
cp_cnt  .byte 0
cp_t    .byte 0
cp_ent  .fill CP_LEN, 0       ; 0-15 the topic, 16-31 the invited accounts, 32-62 the entry message, 64-94 the exit message (CCX.OVL only: CP_LEN 128)

cp_na   lda #<n_noav
        ldy #>n_noav
        jmp cc_say

; ---- the REU entry of a port's room ----
cp_reu  sta reu_off             ; the entry of port A is at $C600 + A * 128
        lda #0
        sta reu_off+1
        ldx #7
_m      asl reu_off
        rol reu_off+1
        dex
        bne _m
        lda reu_off+1
        clc
        adc #$C6
        sta reu_off+1
        lda reu_off             ; cp_ro 64: the second half of the entry (the exit message, CCX.OVL)
        ora cp_ro
        sta reu_off
        lda #ED_BANK
        sta reu_bank
        lda #<cp_ent
        sta reu_c64
        lda #>cp_ent
        sta reu_c64+1
        lda #CP_LEN
        sta reu_len
        lda #0
        sta reu_len+1
        rts
cp_fetch                        ; A = a port
        jsr cp_reu
        lda #RC_FETCH
        jmp reu_do
cp_store
        jsr cp_reu
        lda #RC_STASH
        jmp reu_do

; cp_valid: X = a port: C=0 when its room exists (in use, and permanent or somebody is in it)
cp_valid
        lda cc_rf,x
        bpl _no
        and #$20
        bne _ok
        txa
        clc
        adc #3
        sta cp_s
        ldx #5
_n      stx cc_x
        lda bstate,x
        cmp #B_CC
        bne _s
        lda cc_room,x
        cmp cp_s
        bne _s
        jsr cc_same
        beq _ok
_s      ldx cc_x
        dex
        bpl _n
_no     sec
        rts
_ok     clc
        rts

; cp_ctl: the caller is in a private room and is its controller (or the sysop): C=0, cp_p = the port
cp_ctl  ldx cur
        lda cc_room,x
        cmp #4
        bcc _no
        sbc #3
        sta cp_p
        tax
        ldy cur
        iny
        tya
        cmp cc_rc,x
        beq _ok
        ldx cur
        lda n_level,x
        cmp #3
        bcc _no
_ok     clc
        rts
_no     sec
        rts

        .if CPQ == 0
; cp_topic: A = a port: its topic is the string v102 (<none> when empty)
cp_topic
        jsr cp_fetch
        lda #<cp_ent
        sta ZP_STR
        lda #>cp_ent
        sta ZP_STR+1
        lda cp_ent
        bne _t
        lda #<s_none
        sta ZP_STR
        lda #>s_none
        sta ZP_STR+1
_t      ldx #2
        jmp cc_v
        .endif
