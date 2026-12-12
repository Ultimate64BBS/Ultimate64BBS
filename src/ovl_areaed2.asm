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
        ldx ovl_op
        cpx #6
        beq _k6                 ; (op 6 keeps ea_res: the level question of AL may be waiting)
        cpx #8
        beq _k6                 ; (so does op 8)
        sta ea_res
_k6     lda ovl_op
        cmp #2
        bne _op3
        jmp ae_delf
_op3   cmp #3
        bne _op6
        jmp ae_lsdir
_op6   cmp #6
        bne _op5
        jmp ae_title
_op5   cmp #5
        bne _op7
        lda #2                  ; F: the files of the area's folder that no entry has
        sta fmode
        jmp ae_files
_op7   cmp #7
        bne _op8
        jmp ae_kset
_op8    cmp #8
        bne _op10
        lda ea_res
        cmp #2
        beq _r8                 ; (a question is waiting: no message over it)
        lda #<m_changed         ; the end of AT: the level that A asked for after adding says Added. (AREAED sets SV+15)
        ldy #>m_changed
        ldx SV+15
        beq _m8
        lda #<m_added
        ldy #>m_added
_m8     jmp ae_msg
_r8     rts
_op10   cmp #10
        bne _op0
        jmp ae_move
_op0        lda #0
        sta NM                  ; (no entry name in front of the messages of X and the listings)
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


; ---- ML from to
ae_move jsr ae_pick
        stx pk
        jsr ae_tok
        jsr ae_num
        bne _g
        lda #<m_uml
        ldy #>m_uml
        jmp ae_msg
_g      sta pk2
        ldx pk                  ; the line of the entry into LNB (with its line break)
        jsr ae_pl
        lda D
        sta S
        lda D+1
        sta S+1
        ldy #0
_c      lda (S),y
        beq _ce
        sta LNB,y
        iny
        cmp #10
        bne _c
        jmp _cd
_ce     lda #13
        sta LNB,y
        iny
        lda #10
        sta LNB,y
        iny
_cd     sty ae_ll
        ldx pk
        jsr ae_del
        jsr ae_index
        lda pk2                 ; it becomes the entry number pk2
        cmp cnt
        beq _in
        bcc _in
        jsr ae_end              ; (behind the last one: at the end)
        lda ae_nz
        beq _put
        jmp _brk
_in     tax
        dex
        jsr ae_pl
_put    jsr ae_ins
        jsr ae_save
        bcs ae_fail
        lda #<m_moved
        ldy #>m_moved
        jmp ae_msg
_brk    ldy #0                  ; the last line had no line break: it gets one
        lda #13
        sta (D),y
        iny
        lda #10
        sta (D),y
        iny
        lda #0
        sta (D),y
        lda D
        clc
        adc #2
        sta D
        bcc _put
        inc D+1
        jmp _put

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
        sta PF_SCRATCH+5,y
        beq _dd
        iny
        bne _d
_dd     lda #<(PF_SCRATCH+5)    ; the files of the entries are in the content folder of the area (or of the folder)
        sta ZP_STR
        lda #>(PF_SCRATCH+5)
        sta ZP_STR+1
        jsr ar_cont
        jsr ae_pre5
        ldx #0
        jsr pa_files            ; the names at TR_BASE, zero ended, a last zero
        bcc ae_scan
        lda #0
        sta NM                  ; (no entry name in front of these)
        lda #<m_nofold
        ldy #>m_nofold
        jmp ae_msg
ae_scan lda #0
        sta nb
        sta nskip
        lda #<TR_BASE
        sta S
        lda #>TR_BASE
        sta S+1
_nx     ldy #0
        lda (S),y
        beq _sd
        jsr ae_nmget
        bcc _ga
        inc nskip               ; (a name that cannot be an entry: more than 8 letters, or not letters and digits)
        bcs _sk
_ga     jsr ae_addbt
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
        lda #0
        sta NM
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
        ldx #0
_m4     lda s_ents,x
        sta OUT,y
        beq _m5
        inx
        iny
        bne _m4
_m5     lda #0                  ; (no name in front: it was one of many)
        sta NM
        lda #<OUT
        ldy #>OUT
        jmp ae_msg
s_ents  .null " entries."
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
_ok     cpy #12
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
m_nofold .null "No files in folder."
m_nofl2 .null "No folders to add."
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
        beq _ey
        lda #'N'
_ey     pha                     ; the answer is shown after the question: Y, or N for any other key
        ldx cur
        jsr node_putc
        pla
        cmp #'Y'
        bne _no
        lda SV+16               ; a folder or a base: AREAED3.OVL op 3 takes its whole folder tree; a file: its four NAME.ext (in FILES)
        beq _f0
        lda #OVL_AREAED3
        ldx #3
        sta ov_chain
        stx ov_chain+1
        clc
        rts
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
; ---- the folders that can be added with A: the PFile folders (LOCAL/PFILES) that this list does not have yet, listed before the question
; (AREAED op 4 asks it afterwards)
ae_lsdir
        lda #1
        sta fmode
        ldx cur
        lda n_area,x
        jsr ar_dir              ; <area>[/<folder>]/FILES: its program folders
        ldy #0
        sty nadd
        sty NM                  ; (no entry name in front of the messages)
_q2     cpy sc_dlen2
        bcs _q4
        lda sc_dir,y
        sta PF_SCRATCH+5,y
        iny
        bne _q2
_q4     lda sc_dlen2
        beq _qe
        lda #<(PF_SCRATCH+5)
        sta ZP_STR
        lda #>(PF_SCRATCH+5)
        sta ZP_STR+1
        jsr ar_cont
        jmp _qd
_qe     lda #0
        sta PF_SCRATCH+5,y
_qd     jsr ae_pre5
        ldx #1                  ; folders only
        jsr pa_files
        bcc _sc
        jmp ae_ns               ; (no folder there: the message, no question)
_sc     jmp ae_scan
ae_pre5
        ldy #4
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
        jsr ae_fbase
        bcs _gr
        lda fmode
        beq _gr
        ldy #0                  ; F: the whole name with its ending is kept (the list shows it)
_gf     lda (S),y
        sta NM,y
        beq _gd
        iny
        cpy #16
        bcc _gf
_gd     clc
_gr     rts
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
_ok     cpy #12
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
        lda #5
        bcs _pr
        lda #2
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
_cd     ldy #0                  ; (NM = the name without an ending, for the checks)
_dt     lda NM,y
        beq _dd
        cmp #'.'
        beq _dz
        cmp #'a'                ; (the entries are in capitals: the check is too)
        bcc _du
        cmp #'z'+1
        bcs _du
        and #$DF
        sta NM,y
_du     iny
        bne _dt
_dz     lda #0
        sta NM,y
_dd     lda fmode
        cmp #1
        bne _lh                 ; (a folder is only offered when it holds NAME.PF)
        lda #<NM
        ldy #>NM
        jsr pa_modok
        bcs _nx
        bcc _lh
_lh     jsr ae_listhas
        bcs _nx
        ldx bi                  ; the name as it is in the folder, ending and all, padded to 14
        jsr ae_btp
        ldy #0
_n1     lda (T),y
        beq _n2
        sta PB,y
        iny
        bne _n1
_n2     lda #' '
_n3     cpy #14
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
_end    lda nskip
        beq ae_ns
        ldx #0                  ; "n skipped: ..." (a name of more than 8 letters or digits cannot be an entry: rename the file)
        stx nsk2
        sec
_t10    sbc #10
        bcc _t1
        inc nsk2
        bcs _t10
_t1     adc #10
        pha
        ldy #0
        lda nsk2
        beq _no0
        clc
        adc #'0'
        sta PB,y
        iny
_no0    pla
        clc
        adc #'0'
        sta PB,y
        iny
        ldx #0
_sm1    lda s_skip,x
        sta PB,y
        beq _sm2
        inx
        iny
        bne _sm1
_sm2    ldx cur
        lda #<PB
        ldy #>PB
        jsr node_puts
ae_ns     ldx cur
        lda nadd
        bne _sm
        lda #<m_nofl2           ; nothing to offer: no question
        ldy #>m_nofl2
        ldx fmode
        cpx #2
        bne _ms
        lda #0
        sta NM                  ; (no entry name in front of these)
        lda #<m_nofold
        ldy #>m_nofold
_ms     jmp ae_msg
_sm     lda #<s_crlf2
        ldy #>s_crlf2
        jsr node_puts
ae_back lda #OVL_AREAED
        sta ov_chain
        lda #4
        sta ov_chain+1
        clc
        rts
s_avail .text 13, 10, "You can add:", 13, 10, 0
s_crlf2 .byte 13, 10, 0
fmode   .byte 0
nskip   .byte 0
nsk2    .byte 0
s_skip  .null " skipped (names over 8 letters: rename them)"
per     .byte 0
; ---- AL, last step (op 6): the list of the new area (NM) has a TITLE line: written when it has none (the title is the plain DS)
ae_title
        jsr ae_cname
        jsr ae_swin             ; (the area is called NAME for a moment)
        jsr pa_mrd              ; -> A/Y = its text (empty when there is no list)
        sta S
        sty S+1
        ldy #4
_c5     lda (S),y
        cmp s_tt,y
        bne _mk
        dey
        bpl _c5
        bmi _dn                 ; (it has one)
_mk     ldy #0
_c1     lda s_tt,y
        beq _c2
        sta OUT,y
        iny
        bne _c1
_c2     ldx #0
_c3     lda DS,x
        beq _c4
        sta OUT,y
        inx
        iny
        bne _c3
_c4     lda #13
        sta OUT,y
        iny
        lda #10
        sta OUT,y
        iny
        sty ex                  ; the old text after it
        ldy #0
_c6     lda (S),y
        beq _c7
        pha
        tya
        pha
        clc
        adc ex
        tax
        pla
        tay
        pla
        sta OUT,x
        iny
        bne _c6
_c7     tya
        clc
        adc ex
        tax
        lda #0
        sta OUT,x
        lda #<OUT
        ldy #>OUT
        jsr pa_mwr
_dn     jsr ae_swout
        lda ea_res
        cmp #2
        beq _q                  ; (a question is waiting: no message over it)
        lda #<m_added
        ldy #>m_added
        jmp ae_msg
_q      rts
s_tt    .null "TITLE  9  title "
m_gonef .null "Deleted."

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
        ldy #0
_m1     lda s_rem,y
        sta OUT,y
        iny
        cpy #s_rem_e-s_rem
        bcc _m1
        lda ks_n
        jsr ae_dec
        ldx #0
_m2     lda s_ent,x
        sta OUT,y
        beq _m3
        inx
        iny
        bne _m2
_m3     lda #<OUT
        ldy #>OUT
        jmp ae_msg
_fl     jmp ae_fail
s_ent   .null " entries (their files stay)."
s_rem   .text "Removed "
s_rem_e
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
