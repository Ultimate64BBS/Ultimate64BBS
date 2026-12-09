; ovl_areaed2.asm - the area editor, second part: AO (adopt orphans) and X (alphabetize). AREAED.OVL chains here. The code both share is
; ovl_areaed.inc.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ae_entry2

ae_entry2
        lda #0
        sta ap
        sta ea_res
        ldx cur
        lda n_area,x
        bne _a
        lda #<m_nolist
        ldy #>m_nolist
        jmp ae_msg
_a      jsr ae_sub
        cmp #'X'
        bne _o
        jmp ae_sort
_o      jmp ae_files

; ---- X
ae_sort jsr ae_load
        lda cnt
        bne _y
        lda #<m_none
        ldy #>m_none
        jmp ae_msg
_y      lda #<LST               ; the text in front of the first entry is kept
        sta S
        lda #>LST
        sta S+1
        lda #<OUT
        sta T
        lda #>OUT
        sta T+1
_h      lda S
        cmp TBL
        bne _hc
        lda S+1
        cmp TBL+64
        beq _hd
_hc     ldy #0
        lda (S),y
        sta (T),y
        inc S
        bne _h1
        inc S+1
_h1     inc T
        bne _h
        inc T+1
        jmp _h
_hd     ldx #0
        txa
_u      sta USED,x
        inx
        cpx #64
        bcc _u
        sta oi
_o      lda #$FF                ; the smallest title of the entries that are not copied yet
        sta best
        ldx #0
_i      lda USED,x
        bne _nx
        lda best
        cmp #$FF
        bne _cmp
        stx best
        jmp _nx
_cmp    stx ci
        lda #0
        jsr ae_key
        ldx best
        lda #$20
        jsr ae_key
        ldy #0
_cm     lda KA,y
        cmp KB,y
        bne _df
        iny
        cpy #24
        bcc _cm
        bcs _keep               ; (the same: the first one stays first)
_df     bcs _keep               ; (this one is not smaller)
        lda ci
        sta best
_keep   ldx ci
_nx     inx
        cpx cnt
        bcc _i
        ldx best                ; its line to the output
        lda #1
        sta USED,x
        lda TBL,x
        sta S
        lda TBL+64,x
        sta S+1
        ldy #0
_cl     lda (S),y
        beq _nlb
        sta (T),y
        iny
        cmp #10
        bne _cl
        beq _adv
_nlb    lda #13
        sta (T),y
        iny
        lda #10
        sta (T),y
        iny
_adv    tya
        clc
        adc T
        sta T
        bcc _a1
        inc T+1
_a1     inc oi
        lda oi
        cmp cnt
        bcc _o
        ldy #0
        tya
        sta (T),y
        jsr ae_pname
        lda #<OUT
        ldy #>OUT
        jsr pa_mwr
        bcc _ok
        jmp ae_fail
_ok     lda #<m_sorted
        ldy #>m_sorted
        jmp ae_msg

; ae_key: X = an entry, A = 0 (KA) or $20 (KB): its title in capitals, 24 characters, zero padded
ae_key  sta kx
        lda TBL,x
        sta S
        lda TBL+64,x
        sta S+1
        ldy #0
        jsr sk_w
        jsr sk_w
        jsr sk_w
        jsr sk_w
        ldx kx
        lda #24
        sta kn
_c      lda (S),y
        beq _p
        cmp #13
        beq _p
        cmp #10
        beq _p
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        and #$DF
_u      sta KA,x
        inx
        iny
        dec kn
        bne _c
        rts
_p      lda #0
_pp     sta KA,x
        inx
        dec kn
        bne _pp
        rts

; ---- AO (adopt orphans): every file of the area's folder (NAME.ANS, .P80, .P40, .ASC) that the list does not have yet is added as a file
; entry (level 1, the title is the name; AT changes it). The art of the area itself (its own name) is left out.
BT       = $8800                ; the names found: 16 bytes each
ae_files
        ldx cur
        lda n_area,x
        jsr ar_dir              ; sc_dir = the module folder of the area
        ldy #0
_d      lda sc_dir,y
        sta PF_SCRATCH,y
        beq _dd
        iny
        bne _d
_dd     ldx #0
        jsr pa_files            ; the names at TR_BASE, zero ended, a last zero
        bcc _ok
        lda #<m_nofold
        ldy #>m_nofold
        jmp ae_msg
_ok     lda #0
        sta nb
        lda #<TR_BASE
        sta S
        lda #>TR_BASE
        sta S+1
_nx     ldy #0
        lda (S),y
        beq _sd
        jsr ae_fbase
        bcs _sk
        jsr ae_addbt
_sk     ldy #0
_a1     lda (S),y
        beq _a2
        iny
        bne _a1
_a2     tya
        sec
        adc S
        sta S
        bcc _nx
        inc S+1
        bne _nx
_sd     jsr ae_load             ; (the names are used up: the list may overwrite them)
        lda #0
        sta nadd
        sta bi
_bl     lda bi
        cmp nb
        bcs _bd
        tax
        jsr ae_btp
        ldy #0
_cp     lda (T),y
        sta NM,y
        beq _cd
        iny
        bne _cp
_cd     jsr ae_listhas
        bcs _bn
        lda cnt
        clc
        adc nadd
        cmp #MAXI
        bcs _bd
        ldy #0
_ds     lda NM,y
        sta DS,y
        beq _dn
        iny
        bne _ds
_dn     lda #1
        sta lv
        lda #<k_file
        sta T
        lda #>k_file
        sta T+1
        jsr ae_mk
        jsr ae_app
        inc nadd
_bn     inc bi
        jmp _bl
_bd     lda nadd
        bne _sv
        lda #<m_nonew
        ldy #>m_nonew
        jmp ae_msg
_sv     jsr ae_save
        bcs _fl
        ldy #0
_m1     lda s_added,y
        sta OUT,y
        iny
        cpy #s_added_e-s_added
        bcc _m1
        lda nadd
        jsr ae_dec
        lda #'.'
        sta OUT,y
        iny
        lda #0
        sta OUT,y
        lda #<OUT
        ldy #>OUT
        jmp ae_msg
_fl     jmp ae_fail
s_added .text "Added "
s_added_e

; ae_btp: T = the place of the name number X in BT
ae_btp  txa
        and #15
        asl a
        asl a
        asl a
        asl a
        sta T
        txa
        lsr a
        lsr a
        lsr a
        lsr a
        clc
        adc #>BT
        sta T+1
        rts

; ae_fbase: S = a file name: C=0 when it is NAME.ANS, .P80, .P40 or .ASC with a name of 1-8 letters and digits -> NM (capitals)
ae_fbase
        ldy #0
_b      lda (S),y
        beq _bad
        cmp #'.'
        beq _dot
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        and #$DF
_u      cmp #'0'
        bcc _bad
        cmp #'9'+1
        bcc _ok
        cmp #'A'
        bcc _bad
        cmp #'Z'+1
        bcs _bad
_ok     cpy #8
        bcs _bad
        sta NM,y
        iny
        bne _b
_dot    cpy #0
        beq _bad
        lda #0
        sta NM,y
        iny
        ldx #0
_e      lda (S),y
        cmp #'a'
        bcc _eu
        cmp #'z'+1
        bcs _eu
        and #$DF
_eu     sta EXT,x
        iny
        inx
        cpx #3
        bcc _e
        lda (S),y
        bne _bad
        ldx #0                  ; the four endings, three letters each
_t      ldy #0
_c      lda EXT,y
        cmp t_exts,x
        bne _nxe
        inx
        iny
        cpy #3
        bcc _c
        clc
        rts
_nxe    stx ex                  ; the next ending: X moves to the start of the next three letters
        sty ey
        lda ex
        sec
        sbc ey
        clc
        adc #3
        tax
        cpx #12
        bcc _t
_bad    sec
        rts

; ae_addbt: the name in NM is put in BT unless it is there, is the name of the area's folder, or BT is full
ae_addbt
        lda nb
        cmp #MAXI
        bcs _r
        ldy #0
_s      lda NM,y
        cmp sc_dir,y
        bne _nd
        cmp #0
        beq _r
        iny
        bne _s
_nd     ldx #0
_lp     cpx nb
        bcs _add
        stx bj
        jsr ae_btp
        ldy #0
_cm     lda NM,y
        cmp (T),y
        bne _nt
        cmp #0
        beq _r
        iny
        bne _cm
_nt     ldx bj
        inx
        bne _lp
_add    ldx nb
        jsr ae_btp
        ldy #0
_cy     lda NM,y
        sta (T),y
        beq _cz
        iny
        bne _cy
_cz     inc nb
_r      rts

; ae_listhas: C=1 when an entry of the list has the name in NM
ae_listhas
        ldx #0
_e      cpx cnt
        bcs _no
        stx bj
        jsr ae_pl
        lda D
        sta S
        lda D+1
        sta S+1
        ldy #0
        jsr sk_w                ; ITEM
        jsr sk_w                ; the level
        jsr sk_w                ; the kind
        ldx #0
_c      lda NM,x
        beq _end
        cmp (S),y
        bne _nx
        inx
        iny
        bne _c
_end    lda (S),y
        cmp #$21
        bcc _hit                ; (the name in the list ends here too)
_nx     ldx bj
        inx
        bne _e
_hit    sec
        rts
_no     clc
        rts
k_file  .null "file"
m_nofold .null "No folder."
m_nonew  .null "No new files."
nb      .byte 0
nadd    .byte 0
bi      .byte 0
bj      .byte 0
EXT     .fill 3, 0

        .include "ovl_areaed.inc"
