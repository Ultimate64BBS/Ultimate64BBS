; ovl_areadel.asm - AREADEL.OVL: removing entries from an area's list (the area editor, K and KL). Every overlay of the area editor has its own copy
; of ovl_areaed.inc. Ops (ovl_op):
;   1  K n, K *, K 2-5, K 1,4,7 (AREAED.OVL hands over: its ae_kill): one entry asks the question (AREAED.OVL op 4 prints it), a set goes at once
;      (the files of file entries are left alone)
;   2  the key of "Delete files too? (y/N)" (AREAED3.OVL op 6 hands over): Y deletes NAME.ANS .P80 .P40 .ASC of a file entry, or the whole folder
;      tree of a folder or a base (SV+16 is not 0)
; The tree: from the deepest folder up, the files of a folder are deleted, then the folder; at most 255 steps, a folder that will not go ends it
; ("Some files stay.").

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ae_wrapd

ae_wrapd jsr ae_entryd
        clc                     ; (C=1 from an overlay means: could not run it)
        rts

ae_ch   sta ov_chain            ; A = the overlay and X = the op that run next
        stx ov_chain+1
        clc
        rts

ae_entryd
        lda #0
        sta ap
        sta ea_res
        sta NM                  ; (every message that names an entry sets it in the same call)
        lda ovl_op
        cmp #2
        bne _k
        jmp ae_delf
_k      jmp ae_kill

; ---- K n: a file entry asks whether its files (NAME.ANS .P80 .P40 .ASC) go too
ae_kill lda ap                  ; K * or K 2-5 or K 1,4,7: several entries (a number alone goes on below)
        pha
        jsr ae_tok
        ldy #0
_wc     lda TB,y
        beq _one
        cmp #'*'
        beq _set
        cmp #','
        beq _set
        cmp #'-'
        beq _set
        iny
        bne _wc
_set    pla                     ; (the saved argument position): AREAED2.OVL removes the set (its op 7)
        jmp ae_kset
_one    pla
        sta ap
        jsr ae_pick
        stx pk
        jsr ae_pl
        lda D
        sta S
        lda D+1
        sta S+1
        ldy #0
        jsr sk_w                ; ITEM
        jsr sk_w                ; the level
        lda (S),y
        and #$DF
        sta ae_fk               ; the kind: F is a file or a folder
        iny
        lda (S),y
        and #$DF
        sta ey               ; (O: a folder)
        dey
        jsr sk_w                ; the kind word
        ldx #0
_nm     lda (S),y
        cmp #$21
        bcc _nd
        cpx #12
        bcs _nd
        sta NM,x
        inx
        iny
        bne _nm
_nd     lda #0
        sta NM,x
        ldx pk
        jsr ae_del
        jsr ae_save
        bcs ae_fail
        lda #0
        sta SV+16               ; (1: a folder: the kind word is "folder", not "file"; a base is asked like a folder)
        lda ae_fk
        cmp #'B'
        bne _nb
        inc SV+16               ; (a base: 2, and the question says base)
        bne _bs
_nb     cmp #'F'
        bne _gone
        lda ey
        cmp #'O'
        bne _fl
_bs     inc SV+16
_fl     ldx #0                  ; the answer is asked: SV = the command 8 and the name
        stx SV+1
_sn     lda NM,x
        sta SV+2,x
        beq _sd
        inx
        bne _sn
_sd     lda #8
        sta SV
        ldx cur                 ; (the key that answers goes to the core's sure_key: n_ask 4)
        lda #4
        sta n_ask,x
        lda #OVL_AREAED         ; (AREAED.OVL op 4: the question, SV is set)
        ldx #4
        jmp ae_ch
_gone   lda #<m_gone
        ldy #>m_gone
        jmp ae_msg



; the answer to "Delete the files too?": Y deletes NAME.ANS, .P80, .P40 and .ASC of the area's folder
ae_delf lda LIN
        and #$DF
        cmp #'Y'
        beq _ey
        lda #'N'
_ey     pha                     ; the answer is shown after the question as a word: Yes, or No for any other key
        ldx cur
        cmp #'Y'
        beq _sy
        lda #<m_no
        ldy #>m_no
        bne _sp
_sy     lda #<m_yes
        ldy #>m_yes
_sp     jsr yn_put
        pla
        cmp #'Y'
        bne _no
        lda SV+16               ; a folder or a base: a3_del takes its whole folder tree; a file: its four NAME.ext (in FILES)
        beq _f0
        jmp a3_del
_f0     lda #2
        jsr df_cd
        lda #0
        sta ex
_e      jsr df_nm
        lda #'.'
        sta PB,y
        iny
        lda ex
        clc
        adc #3
        sta ey
        ldx ex
_x3     lda t_exts,x
        sta PB,y
        iny
        inx
        cpx ey
        bcc _x3
        lda #0
        sta PB,y
        jsr df_rm
        lda ey
        sta ex
        lda ex
        cmp #12                 ; (the four endings of a file)
        bcc _e
        lda #<m_gonef
        ldy #>m_gonef
        jmp ae_msg
_no     lda #<m_gone
        ldy #>m_gone
        jmp ae_msg
; df_cd: the DOS folder is the area's (A = 0), the folder NAME in it (A = 1) or the area's FILES (A = 2)
df_cd   pha
        ldx cur
        lda n_area,x
        jsr ar_dir
        ldy #0
_p0     lda n_lomod_,y
        sta PB,y
        iny
        cpy #5
        bcc _p0
        ldx #0
_p1     lda sc_dir,x
        sta PB,y
        beq _p2
        inx
        iny
        bne _p1
_p2     pla
        beq _p4
        cmp #2
        bne _p3
        lda #<PB
        sta ZP_STR
        lda #>PB
        sta ZP_STR+1
        jsr ar_cont
        jmp _p4
_p3     lda #'/'
        sta PB,y
        iny
        jsr df_nm2
_p4     lda #0
        sta PB,y
        lda #<PB
        ldy #>PB
        jmp dos_dir
; df_nm: PB = the name of the entry; Y = its length
df_nm   ldy #0
df_nm2  ldx #0
_n1     lda SV+2,x
        beq _n2
        sta PB,y
        iny
        inx
        bne _n1
_n2     rts
; df_rm: DOS delete of the file PB
df_rm   lda #<PB
        sta ZP_STR
        lda #>PB
        sta ZP_STR+1
        lda #1
        sta dos_hdr
        lda #9
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jmp dos_send
n_lomod_ .text "PROF/"
; ---- the tree of the entry (KL of a folder or a base answered Y): PROF/<area folder>/<NAME>, kept in PF_SCRATCH (the place pa_files looks at)
a3_del  ldx cur
        lda n_area,x
        jsr ar_dir              ; sc_dir = the area's folder (with the folders on the way)
        ldy #0
_p0     lda n_lomod_,y
        sta PF_SCRATCH,y
        iny
        cpy #5
        bcc _p0
        ldx #0
_p1     lda sc_dir,x
        beq _p2
        sta PF_SCRATCH,y
        inx
        iny
        bne _p1
_p2     lda #'/'
        sta PF_SCRATCH,y
        iny
        ldx #0
_p3     lda SV+2,x
        beq _p4
        sta PF_SCRATCH,y
        iny
        inx
        bne _p3
_p4     lda #0
        sta PF_SCRATCH,y
        sty a3root              ; (the length of the path of the entry itself: the end when it has been taken out)
        lda #255
        sta a3cnt
a3_lp   dec a3cnt
        beq a3_bad
        ldx #0                  ; everything in the folder (pa_files with "folders only" never ends in a folder that has none)
        jsr pa_files
        bcs _rd                 ; (an empty folder is "not there" to pa_files)
        cpx #0
        beq _rd
        lda #0
        sta a3p
        sta a3fl
_f      jsr a3_cd
        lda #<TR_BASE
        clc
        adc a3p
        sta ZP_STR
        lda #>TR_BASE
        adc #0
        sta ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        beq _fe                 ; (the last zero)
_nm     lda (ZP_STR),y
        sta PB,y
        beq _nz
        iny
        bne _nm
_nz     iny
        sty a3l
        jsr df_rm               ; a file goes; so does an empty folder; a folder with something in it says no: that is where it goes on
        bcc _nx
        lda a3fl
        bne _nx
        inc a3fl
        lda a3p
        sta a3fo
_nx     lda a3p
        clc
        adc a3l
        sta a3p
        bcc _f                  ; (a listing is shorter than a page)
_fe     lda a3fl
        beq a3_lp               ; all of them went: list again (a long folder is longer than the room), then the folder itself
        jsr a3_end              ; down into the folder that would not go
        cpy #34
        bcs a3_bad              ; (no room for another level)
        lda #'/'
        sta PF_SCRATCH,y
        iny
        ldx a3fo
_dn     lda TR_BASE,x
        sta PF_SCRATCH,y
        beq a3_lp
        iny
        inx
        bne _dn
        beq a3_bad
_rd     jsr a3_end              ; the folder is empty: from the parent
        dey
_sl     lda PF_SCRATCH,y        ; the last / : what follows is the name, the rest is the parent
        cmp #'/'
        beq _sf
        dey
        bne _sl
_sf     sty a3l
        lda #0
        sta PF_SCRATCH,y
        jsr a3_cd
        ldy a3l
        iny
        ldx #0
_ln     lda PF_SCRATCH,y
        sta PB,x
        beq _lz
        iny
        inx
        bne _ln
_lz     jsr df_rm
        bcs a3_bad              ; (a folder that will not go)
        lda a3l
        cmp a3root
        bcs a3_lp               ; (not the entry itself yet)
a3_done lda #<m_gonef
        ldy #>m_gonef
        bne a3_say
a3_bad  lda #<m_stay
        ldy #>m_stay
a3_say  jsr put_ae
        lda #0
        sta bi_gstr + 19 * 32
        clc
        rts
; a3_end: Y = the length of PF_SCRATCH's path
a3_end  ldy #0
_e      lda PF_SCRATCH,y
        beq _d
        iny
        bne _e
_d      rts
; a3_cd: the DOS folder is PF_SCRATCH
a3_cd   lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jmp dos_dir
a3root  .byte 0
a3cnt   .byte 0
a3p     .byte 0
a3l     .byte 0
a3fl    .byte 0
a3fo    .byte 0
m_gonef .null "AEDELD"
m_yes   .null "Yes", 13, 10
m_no    .null "No", 13, 10
m_stay  .null "AESTAY"

ae_fk   .byte 0

AE2     = 1
        .include "ovl_areaed.inc"

; ---- K with a set: * (all), X-Y (a range), X,Y (a list), mixed (1-3,7); the files of file entries are left alone
KF       = $8800                ; a flag for each entry (BT is not in use here)
ae_kset jsr ae_load
        lda cnt
        bne _lo
        lda #<m_none
        ldy #>m_none
        jmp ae_msg
_lo     ldx #63
        lda #0
_cf     sta KF,x
        dex
        bpl _cf
        ldy #0
_it     lda TB,y
        cmp #'*'
        bne _nn
        iny
        ldx #0
_all    lda #1
        sta KF,x
        inx
        cpx cnt
        bcc _all
        bcs _sp
_nn     jsr ks_num              ; the first number (C=1: none)
        bcs _bd
        sta ks_a
        sta ks_b
        lda TB,y
        cmp #'-'
        bne _rg
        iny
        jsr ks_num
        bcs _bd
        sta ks_b
_rg     lda ks_a
        beq _bd
        cmp ks_b
        beq _ro
        bcs _bd
_ro     lda ks_b
        cmp cnt
        beq _ok2
        bcs _bd
_ok2    ldx ks_a
        dex
_mk     lda #1
        sta KF,x
        inx
        cpx ks_b
        bcc _mk
_sp     lda TB,y
        beq _go
        cmp #','
        bne _bd
        iny
        bne _it
_bd     lda #<m_nonum
        ldy #>m_nonum
        jmp ae_msg
_go     lda #0
        sta ks_n
        ldx cnt
_dl     dex
        bmi _sv
        lda KF,x
        beq _dl
        stx pk
        jsr ae_del
        ldx pk
        inc ks_n
        jmp _dl
_sv     lda ks_n
        beq _bd
        jsr ae_save
        bcs _fl
        lda ks_n
        sta ae_n
        lda #<m_remn
        ldy #>m_remn
        jmp ae_msg
_fl     jmp ae_fail
m_remn  .null "AEREMVD"
ks_a    .byte 0
ks_b    .byte 0
ks_n    .byte 0
; ks_num: the number at TB,Y (1-99) -> A, Y after it; C=1: there is none
ks_num  lda #0
        sta nv
        sty nt
_d      lda TB,y
        sec
        sbc #'0'
        cmp #10
        bcs _e
        sta nd
        lda nv
        cmp #10
        bcs _x
        asl a
        sta ks_t
        asl a
        asl a
        clc
        adc ks_t
        adc nd
        sta nv
        iny
        bne _d
_e      cpy nt
        beq _x
        lda nv
        clc
        rts
_x      sec
        rts
ks_t    .byte 0

; yn_put: the word Yes or No (ASCII in this overlay) to the caller, in the letters of the caller's terminal: a PETSCII caller shows ASCII letters with the case turned
; round (Yes -> yES), as the text of the screens is converted (mci.asm mc_xlate) and this is not. AY = the string.
yn_put  sta ZP_STR
        sty ZP_STR+1
        ldx cur
        lda mc_term,x
        tax                     ; X = the terminal
        ldy #0
_yc     lda (ZP_STR),y
        beq _yd
        cpx #TERM_PET
        bne _ys
        cmp #'A'
        bcc _ys
        cmp #'Z'+1
        bcs _yl
        clc
        adc #$80
        bne _ys
_yl     cmp #'a'
        bcc _ys
        cmp #'z'+1
        bcs _ys
        sec
        sbc #$20
_ys     sta bi_gstr + 8 * 32,y
        iny
        bne _yc
_yd     sta bi_gstr + 8 * 32,y
        ldx cur
        lda #<(bi_gstr + 8 * 32)
        ldy #>(bi_gstr + 8 * 32)
        jmp node_puts
