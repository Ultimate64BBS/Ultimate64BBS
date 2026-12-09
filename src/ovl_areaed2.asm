; ovl_areaed2.asm - the area editor, second part: AO (adopt orphans) and X (alphabetize). AREAED.OVL chains here. The code both share is
; ovl_areaed.inc.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ae_wrap2

ae_wrap2 jsr ae_entry2
        clc                     ; (C=1 from an overlay means: could not run it)
        rts

ae_entry2
        lda #0
        sta ap
        sta ea_res
        lda ovl_op
        cmp #2
        bne _op3
        jmp ae_delf
_op3   cmp #3
        bne _op5
        jmp ae_lsdir
_op5   cmp #5
        bne _op0
        lda #2                  ; F: the files of the area's folder that no entry has
        sta fmode
        jmp ae_files
_op0        ldx cur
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
        jsr ar_dir              ; sc_dir = the folder of the area
        ldy #0
_d      lda sc_dir,y
        sta PF_SCRATCH+13,y
        beq _dd
        iny
        bne _d
_dd     jsr ae_pre13
        ldx #0
        jsr pa_files            ; the names at TR_BASE, zero ended, a last zero
        bcc ae_scan
        lda #<m_nofold
        ldy #>m_nofold
        jmp ae_msg
ae_scan lda #0
        sta nb
        lda #<TR_BASE
        sta S
        lda #>TR_BASE
        sta S+1
_nx     ldy #0
        lda (S),y
        beq _sd
        jsr ae_nmget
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
        lda fmode
        beq _fm
        jmp ae_pfl
_fm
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
m_nofold .null "No folder."
m_nonew  .null "No new files."
nb      .byte 0
nadd    .byte 0
bi      .byte 0
bj      .byte 0
EXT     .fill 3, 0

; the answer to "Delete the files too?": Y deletes NAME.ANS, .P80, .P40 and .ASC of the area's folder
ae_delf lda LIN
        and #$DF
        cmp #'Y'
        bne _no
        ldx cur
        lda n_area,x
        jsr ar_dir
        ldy #0
_p0     lda n_lomod_,y
        sta PB,y
        iny
        cpy #13
        bcc _p0
        ldx #0
_p1     lda sc_dir,x
        sta PB,y
        beq _p2
        inx
        iny
        bne _p1
_p2     lda #<PB
        ldy #>PB
        jsr dos_dir
        lda #0
        sta ex
_e      ldx ex
        ldy #0
_n1     lda SV+2,y
        beq _n2
        sta PB,y
        iny
        bne _n1
_n2     lda #'.'
        sta PB,y
        iny
        ldx #0
_x3     stx ey
        lda ex
        clc
        adc ey
        tax
        lda t_exts,x
        sta PB,y
        iny
        ldx ey
        inx
        cpx #3
        bcc _x3
        lda #0
        sta PB,y
        lda #<PB
        sta ZP_STR
        lda #>PB
        sta ZP_STR+1
        lda #1
        sta dos_hdr
        lda #9
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jsr dos_send
        lda ex
        clc
        adc #3
        sta ex
        cmp #12
        bcc _e
        lda #<m_gonef
        ldy #>m_gonef
        jmp ae_msg
_no     lda #<m_gone
        ldy #>m_gone
        jmp ae_msg
n_lomod_ .text "PROF/MODULES/"
; ---- the folders that can be added with A: the PFile folders (LOCAL/MODULES/PFILES) that this list does not have yet, listed before the question
; (AREAED op 4 asks it afterwards)
ae_lsdir
        lda #1
        sta fmode
        ldy #0
_p      lda s_pfd,y
        sta PF_SCRATCH+13,y
        beq _pd
        iny
        bne _p
_pd     jsr ae_pre13
        ldx #1                  ; folders only
        jsr pa_files
        bcc _sc
        jmp ae_back
_sc     jmp ae_scan
s_pfd   .null "AREAS/PFILES"
ae_pre13
        ldy #12
_q      lda n_lomod_,y
        sta PF_SCRATCH,y
        dey
        bpl _q
        rts

; ae_nmget: S = a name from the folder: the file in AO's way, the folder name in the other
ae_nmget
        lda fmode
        cmp #1
        beq ae_fdn
        jmp ae_fbase
ae_fdn  ldy #0
_b      lda (S),y
        beq _e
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
_e      cpy #0
        beq _bad
        lda #0
        sta NM,y
        clc
        rts
_bad    sec
        rts

; ae_pfl: the folders found that no entry of the list has: names in rows (6 to a row, 3 on 40 columns)
ae_pfl  ldx cur
        lda #<s_avail
        ldy #>s_avail
        jsr node_puts
        ldx cur
        lda ncols,x
        cmp #60
        lda #6
        bcs _pr
        lda #3
_pr     sta per
        lda #0
        sta bi
        sta nadd
_lp     lda bi
        cmp nb
        bcs _end
        tax
        jsr ae_btp
        ldy #0
_cp     lda (T),y
        sta NM,y
        beq _cd
        iny
        bne _cp
_cd     lda fmode
        cmp #1
        bne _lh                 ; (a folder is only offered when it holds NAME.PF)
        lda #<NM
        ldy #>NM
        jsr pa_modok
        bcs _nx
_lh     jsr ae_listhas
        bcs _nx
        ldy #0                  ; the name, padded to 10
_n1     lda NM,y
        beq _n2
        sta PB,y
        iny
        bne _n1
_n2     lda #' '
_n3     cpy #10
        bcs _n4
        sta PB,y
        iny
        bne _n3
_n4     inc nadd
        lda nadd
_md     cmp per
        bcc _go
        sec
        sbc per
        bne _md
        lda #13
        sta PB,y
        iny
        lda #10
        sta PB,y
        iny
_go     lda #0
        sta PB,y
        ldx cur
        lda #<PB
        ldy #>PB
        jsr node_puts
_nx     inc bi
        jmp _lp
_end    ldx cur
        lda nadd
        bne _sm
        lda #<s_none
        ldy #>s_none
        jsr node_puts
        ldx cur
_sm     lda #<s_crlf2
        ldy #>s_crlf2
        jsr node_puts
ae_back lda #OVL_AREAED
        sta ov_chain
        lda #4
        sta ov_chain+1
        clc
        rts
s_avail .text 13, 10, "Folders you can add:", 13, 10, 0
s_none  .null "(none left)"
s_crlf2 .byte 13, 10, 0
fmode   .byte 0
per     .byte 0
m_gonef .null "Removed and deleted."

        .include "ovl_areaed.inc"
