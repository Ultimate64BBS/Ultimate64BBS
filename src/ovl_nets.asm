; ovl_nets.asm - NETS.OVL: F3, the networks of one board (FidoNet and the othernets; docs/message-ranges.md, "F3 board settings")
;
; Called by the core's setup_ui when the board editor (BEDIT.OVL) returns with ovl_op 9 (its Networks row); the editor comes up
; again when this one ends. The board is bd_sel. Up to eight networks; each one is the file FTN1.CFG .. FTN8.CFG in the board's
; folder, KEY=value lines: NET (the network, up to 12 characters, capitals: the name the NET command puts on a base), ADR (the
; address, zone:net/node[.point][@domain], up to 21), ON (Y or N), ORG (the origin line, up to 38), RN (Y: netmail goes out under the caller's real name, else the handle). The uplink, the password and the
; packing rules stay in the tosser's own configuration.
; The list shows the eight networks (Enter opens one); a network's page edits its four fields, every change is written at once; D deletes the network (its file).

        .enc "none"
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp nt_entry

NT_REC  = 78                    ; a network in memory: NET 13 bytes, ADR 22 (from 13), ON 2 (from 35), ORG 39 (from 37), RN 2 (from 76)

nt_entry
        jsr nt_load
        lda #0
        sta mn_cur
nt_list lda #$0E
        jsr CHROUT
        lda #$93
        jsr CHROUT
        lda #<s_head
        ldy #>s_head
        jsr cf_ps
        lda bd_sel
        clc
        adc #'1'
        jsr cf_pc
        lda #<s_sp2
        ldy #>s_sp2
        jsr cf_ps
        lda bd_sel
        jsr bd_ptr
        lda ZP_PTR
        ldy ZP_PTR+1
        jsr cf_ps               ; (the BBS name is the first field of the board's record)
        lda #13
        jsr CHROUT
        lda #0
        sta nt_k
_r      lda #13
        jsr CHROUT
        lda #<s_n
        ldy #>s_n
        jsr cf_ps
        lda nt_k
        clc
        adc #'1'
        jsr cf_pc
        lda #<s_n2
        ldy #>s_n2
        jsr cf_ps
        lda #0
        jsr nt_at
        ldx #12
        jsr pr_f
        lda #' '
        jsr CHROUT
        lda #13
        jsr nt_at
        ldx #18
        jsr pr_f
        lda #' '
        jsr CHROUT
        lda #35
        jsr nt_at
        jsr nt_yn
        inc nt_k
        lda nt_k
        cmp #8
        bcc _r
        lda #<s_back
        ldy #>s_back
        jsr cf_ps
        lda #<nl_rows
        ldy #>nl_rows
        ldx #9
        jsr mn_set
        jsr mn_key
        cmp #'q'
        beq _out
        sec
        sbc #'1'
        cmp #8
        bcs nt_list
        sta nt_k
        jsr net_edit
        lda nt_k
        sta mn_cur
        jmp nt_list
_out    lda #$93
        jsr CHROUT
        clc
        rts

; ---- one network
net_edit
        lda #0
        sta mn_cur
ne_show lda #$93
        jsr CHROUT
        lda #<s_nh
        ldy #>s_nh
        jsr cf_ps
        lda nt_k
        clc
        adc #'1'
        jsr cf_pc
        lda #<s_e1
        ldy #>s_e1
        jsr cf_ps
        lda #0
        jsr nt_at
        jsr pr_z
        lda #<s_e2
        ldy #>s_e2
        jsr cf_ps
        lda #13
        jsr nt_at
        jsr pr_z
        lda #<s_e3
        ldy #>s_e3
        jsr cf_ps
        lda #35
        jsr nt_at
        jsr nt_yn
        lda #<s_e5
        ldy #>s_e5
        jsr cf_ps
        lda #76
        jsr nt_at
        ldy #0
        lda (ZP_PTR),y
        cmp #'Y'
        bne _h
        lda #<s_real
        ldy #>s_real
        bne _hp
_h      lda #<s_hand
        ldy #>s_hand
_hp     jsr cf_ps
        lda #<s_e4
        ldy #>s_e4
        jsr cf_ps
        lda #37
        jsr nt_at
        jsr pr_z
        lda #<s_back
        ldy #>s_back
        jsr cf_ps
        lda #<s_del
        ldy #>s_del
        jsr cf_ps
        lda #<ne_rows
        ldy #>ne_rows
        ldx #7
        jsr mn_set
_key    jsr mn_key
        cmp #'q'
        beq _back
        ldx #0
        cmp #'n'
        beq _ed
        inx
        cmp #'a'
        beq _ed
        ldx #3
        cmp #'o'
        beq _ed
        cmp #'d'
        beq _del
        cmp #'r'
        beq _tr
        cmp #'e'
        bne _key
        ldx #2
        lda #35                 ; enabled: Enter turns it on and off
        bne _tg
_tr     ldx #4                  ; names: R turns real name and handle over
        lda #76
_tg     stx nt_f
        jsr nt_at
        ldy #0
        lda (ZP_PTR),y
        cmp #'Y'
        beq _off
        lda #'Y'
        bne _st
_off    lda #'N'
_st     sta (ZP_PTR),y
        iny
        lda #0
        sta (ZP_PTR),y
        lda nt_f
        jsr nt_sv
        jmp ne_show
_ed     stx nt_f
        lda nk_ec,x
        sta ei_col
        lda nk_off,x
        jsr nt_at
        ldx nt_f
        lda nk_mx,x
        ldx #0
        jsr ed_edit
        bcc _again
        lda nt_f
        bne _sv
        ldy #0                  ; the network is in capitals
_up     lda (ZP_PTR),y
        beq _sv
        cmp #'a'
        bcc _nx
        cmp #'z'+1
        bcs _nx
        and #$DF
        sta (ZP_PTR),y
_nx     iny
        bne _up
_sv     lda nt_f
        jsr nt_sv
_again  jmp ne_show
_back   rts
_del    jsr nt_cd               ; delete: the network's file goes, its entry is empty again
        bcs _dz
        jsr nt_fn
        sta ZP_STR
        sty ZP_STR+1
        lda #$01
        sta dos_hdr
        lda #$09
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jsr dos_send
_dz     lda #0
        jsr nt_at
        ldy #NT_REC-1
        lda #0
_dl     sta (ZP_PTR),y
        dey
        bpl _dl
        rts

; ---- helpers
; nt_at: A = an offset in network nt_k -> ZP_PTR
nt_at   ldx nt_k
        clc
        adc nr_lo,x
        sta ZP_PTR
        lda nr_hi,x
        adc #0
        sta ZP_PTR+1
        rts

; pr_z: the text at ZP_PTR (nothing when it is empty: cf_ps prints it)
pr_z    lda ZP_PTR
        ldy ZP_PTR+1
        jmp cf_ps

; pr_f: the text at ZP_PTR in X columns (padded)
pr_f    stx pf_w
        ldy #0
_l      lda (ZP_PTR),y
        beq _pad
        sty pf_y
        jsr cf_pc
        ldy pf_y
        iny
        cpy pf_w
        bcc _l
        rts
_pad    cpy pf_w
        bcs _x
        sty pf_y
        lda #' '
        jsr CHROUT
        ldy pf_y
        iny
        bne _pad
_x      rts

; nt_yn: the byte at ZP_PTR: yes or no
nt_yn   ldy #0
        lda (ZP_PTR),y
        cmp #'Y'
        bne _n
        lda #<s_yes
        ldy #>s_yes
        bne _p
_n      lda #<s_no
        ldy #>s_no
_p      jmp cf_ps

; nt_cd: the board's folder. C=1: it is not there
nt_cd   lda bd_sel
        jsr bd_ptr
        clc
        lda ZP_PTR
        adc #BD_PATH
        pha
        lda ZP_PTR+1
        adc #0
        tay
        pla
        jmp dos_cd

; nt_fn: A/Y = the file name of network nt_k
nt_fn   lda nt_k
        clc
        adc #'1'
        sta n_f+3
        lda #<n_f
        ldy #>n_f
        rts

; nt_load: the eight networks from the board's folder
nt_load lda #0
        sta nt_k
_z      lda #0
        jsr nt_at
        ldy #NT_REC-1
        lda #0
_zz     sta (ZP_PTR),y
        dey
        bpl _zz
        inc nt_k
        lda nt_k
        cmp #8
        bcc _z
        jsr nt_cd
        bcs _x
        lda #0
        sta nt_k
_n      jsr nt_fn
        jsr kv_load
        bcs _nx                 ; (not there: an empty network)
        ldx #0
_f      stx nt_f
        lda nk_lo,x
        sta ZP_STR
        lda nk_hi,x
        sta ZP_STR+1
        lda nk_off,x
        jsr nt_at
        ldx nt_f
        lda nk_mx,x
        sta kv_m
        jsr kv_get
        ldx nt_f
        inx
        cpx #5
        bcc _f
_nx     inc nt_k
        lda nt_k
        cmp #8
        bcc _n
_x      rts

; nt_sv: A = a field of network nt_k (0 NET, 1 ADR, 2 ON, 3 ORG): its line in the file is set
nt_sv   sta nt_f
        jsr nt_cd
        bcs _bad
        jsr nt_fn
        jsr kv_load
        ldx nt_f
        lda nk_lo,x
        sta ZP_STR
        lda nk_hi,x
        sta ZP_STR+1
        lda nk_off,x
        jsr nt_at
        jsr kv_set
        bcs _bad
        jsr nt_fn
        jsr cf_wr
        bcc _ok
_bad    lda #<s_wr
        ldy #>s_wr
        jsr cf_ps
        jsr wait_key
_ok     rts

        .include "cfgsave.inc"
        .include "uiutil.inc"

; ---------------------------------------------------------------- data
k_net   .text "NET", 0
k_adr   .text "ADR", 0
k_on    .text "ON", 0
k_org   .text "ORG", 0
k_rn    .text "RN", 0
nk_lo   .byte <k_net, <k_adr, <k_on, <k_org, <k_rn
nk_hi   .byte >k_net, >k_adr, >k_on, >k_org, >k_rn
nk_off  .byte 0, 13, 35, 37, 76
nk_mx   .byte 12, 21, 1, 38, 1
nk_ec   .byte 13, 13, 13, 2, 13 ; the column where each field's text starts
nl_rows .byte 2, '1', 3, '2', 4, '3', 5, '4', 6, '5', 7, '6', 8, '7', 9, '8', 11, 'q'
ne_rows .byte 2, 'n'|$80, 3, 'a'|$80, 4, 'e', 5, 'r', 8, 'o'|$80, 10, 'q', 12, 'd'
nr_lo   .for i = 0, i < 8, i += 1
        .byte <(nt_rec+i*NT_REC)
        .next
nr_hi   .for i = 0, i < 8, i += 1
        .byte >(nt_rec+i*NT_REC)
        .next
n_f     .text "FTN1.CFG", 0

s_head  .text $9E, "NETWORKS  BOARD ", 0
s_sp2   .text "  ", $05, 0
s_n     .text $9F, "  ", 0
s_n2    .text " ", $05, 0
s_nh    .text $9E, "NETWORK ", 0
s_e1    .text 13, 13, $9F, "  Network  : ", $05, 0
s_e2    .text 13, $9F, "  Address  : ", $05, 0
s_e3    .text 13, $9F, "  Enabled  : ", $05, 0
s_e5    .text 13, $9F, "  Names    : ", $05, 0
s_real  .text "real name", 0
s_hand  .text "handle", 0
s_e4    .text 13, 13, $9F, "  Origin line:", 13, $05, "  ", 0
s_back  .text 13, 13, "                 ", $9B, $12, " BACK ", $92, 0
s_del   .text 13, 13, "                 ", $9B, $12, " DELETE ", $92, 0
s_yes   .text "yes", 0
s_no    .text "no", 0
s_wr    .text 13, $1C, "Write failed. Press a key.", 13, $9B, 0

nt_k    .byte 0
nt_f    .byte 0
pf_w    .byte 0
pf_y    .byte 0
nt_rec  .fill 8 * NT_REC
