; ovl_arealst.asm - AREALST.OVL: the entries of an area, read from the text of its list (NAME.LST) that INIT keeps in the REU (bank
; 100 (LST_BANK), 2 KB for each area: page (board position * 64 + area * 8)), not from the compiled menu table. ovl_op 24: the numbered list of the
; entries of the area of this node, appended at ($F7) (area_show). ovl_op 25: the n-th visible entry (al_y): its name in it_nm, and A =
; its kind (CA_ITEM | CA_PFILE / CA_AREA / CA_FILE), 0 when there is no such entry (area_select). The text is read in windows of 256 bytes
; at PF_SCRATCH, one line at a time: a line is in the window when it is parsed.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp as_entry

LW      = PF_SCRATCH

as_entry
        lda ovl_op
        cmp #25
        beq as_select
        cmp #26
        beq as_folder
        jmp as_list

; as_folder (op 26, the first thing area_show does): a caller who is in a folder gets its list read from the disk (AREAS/<FOLDER>/<FOLDER>.LST) into
; his own pages of the REU (bank LST_BANK + 1, page bk_off * 4 + node * 8: ops 24 and 25 read them), so what the area editor wrote is there at once.
; It is done before the art is read (TR_BASE). Then the strings of the list (MENU.OVL op 22), which area_show used to call itself.
as_folder
        ldx cur
        lda n_fold,x
        cmp #3                  ; Q was typed (area_back): one folder up, or out to the list of the area
        bne _np
        jsr fs_pop
        ldx cur
        lda n_fold,x
_np     cmp #0
        beq _mn
        cmp #2                  ; (a base has no list file)
        bcs _mn
        jsr ar_fn               ; ZP_STR = the folder's name
        ldy #0
_a      lda (ZP_STR),y
        beq _b
        sta PF_SCRATCH,y
        iny
        bne _a
_b      ldx #0
_c      lda s_lst,x
        sta PF_SCRATCH,y
        beq _d
        inx
        iny
        bne _c
_d      jsr pa_mrd              ; A/Y = the text (C=1: no file, an empty text)
        sta reu_c64
        sta ZP_STR
        sty reu_c64+1
        sty ZP_STR+1
        ldy #0
        ldx #0
_s1     lda (ZP_STR),y
        beq _s2
        iny
        bne _s1
        inc ZP_STR+1
        inx
        cpx #8
        bcc _s1
        dec ZP_STR+1            ; 2,048 bytes and no end: cut at 2,047
        ldy #$FF
        lda #0
        sta (ZP_STR),y
        ldx #7
_s2     iny
        sty reu_len
        bne _s3
        inx
_s3     stx reu_len+1
        lda #0
        sta reu_off
        lda bk_off
        asl a
        asl a
        sta as_t
        lda cur
        asl a
        asl a
        asl a
        clc
        adc as_t
        sta reu_off+1
        lda #LST_BANK + 1
        sta reu_bank
        lda #RC_STASH
        jsr reu_do
_mn     lda #22
        sta ovl_op
        lda #OVL_MENU
        jmp ovl_call
s_lst   .null ".LST"

; The folders a caller has gone through (a folder in a folder): the stack is in his page of REU bank LST_BANK + 1 (page bk_off * 4 + 48 + node: the
; nodes' lists use pages 0-47): byte 0 the depth, then for each folder its name (17 bytes) and its title (17), 5 at most. The one he is in is in
; rg_name / bi_name. fs_io: A = RC_FETCH / RC_STASH, X = the offset in the page, Y = the length, reu_c64 set.
fs_io   pha
        stx reu_off
        sty reu_len
        lda #0
        sta reu_len+1
        lda bk_off
        asl a
        asl a
        clc
        adc #48
        adc cur
        sta reu_off+1
        lda #LST_BANK + 1
        sta reu_bank
        pla
        jmp reu_do
; fs_cp: reu_c64 = AY + cur * 17
fs_cp   sta reu_c64
        sty reu_c64+1
        lda cur
        asl a
        asl a
        asl a
        asl a
        adc cur
        adc reu_c64
        sta reu_c64
        bcc _r
        inc reu_c64+1
_r      rts
; fs_d: the depth (fetch / stash of byte 0)
fs_gd   lda #<fs_d
        ldy #>fs_d
        sta reu_c64
        sty reu_c64+1
        lda #RC_FETCH
        bne fs_d1
fs_pd   lda #<fs_d
        ldy #>fs_d
        sta reu_c64
        sty reu_c64+1
        lda #RC_STASH
fs_d1   ldx #0
        ldy #1
        jmp fs_io
fs_d    .byte 0
fs_o    .byte 0
; fs_ent: fs_o = the offset of the entry fs_d (1 + 34 * fs_d)
fs_ent  lda #1
        ldx fs_d
        beq _e
_m      clc
        adc #34
        dex
        bne _m
_e      sta fs_o
        rts
; fs_nt: A = RC_FETCH / RC_STASH of the name (X = 0) or the title (X = 17) of the entry at fs_o with the node's rg_name / bi_name
fs_nt   pha
        stx fs_x
        txa
        beq _nm
        lda #<bi_name
        ldy #>bi_name
        bne _g
_nm     lda #<rg_name
        ldy #>rg_name
_g      jsr fs_cp
        lda fs_o
        clc
        adc fs_x
        tax
        ldy #17
        pla
        jmp fs_io
fs_x    .byte 0
; fs_push: the node is going into a folder; the one it is in goes onto the stack (nothing when it comes from the area: depth 0)
fs_push ldx cur
        lda n_fold,x
        bne _in
        sta fs_d
        beq fs_pd
_in     jsr fs_gd
        lda fs_d
        cmp #5
        bcs _r
        jsr fs_ent
        lda #RC_STASH
        ldx #0
        jsr fs_nt
        lda #RC_STASH
        ldx #17
        jsr fs_nt
        inc fs_d
        jmp fs_pd
_r      rts
; fs_pop: Q in a folder (n_fold = 3): the folder on the stack is the one the node is in now; the stack empty: the list of the area
fs_pop  jsr fs_gd
        ldx cur
        lda fs_d
        bne _p
        sta n_fold,x
        rts
_p      dec fs_d
        jsr fs_ent
        lda #RC_FETCH
        ldx #0
        jsr fs_nt
        lda #RC_FETCH
        ldx #17
        jsr fs_nt
        jsr fs_pd
        ldx cur
        lda #1
        sta n_fold,x
        rts

; ob_put / ob_str / ob_dec: the text to ($F7) (they were in the core)
ob_put: sty al_y
        ldy #0
        sta ($F7),y
        inc $F7
        bne _r
        inc $F8
_r      ldy al_y
        rts

ob_str: sta ZP_STR
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _d
        jsr ob_put
        iny
        bne _l
_d      rts

ob_dec: cmp #10
        bcs _t
        pha
        lda #' '
        jsr ob_put
        pla
        ora #'0'
        jmp ob_put
_t      ldx #'0'
_l      cmp #10
        bcc _u
        sbc #10
        inx
        bne _l
_u      pha
        txa
        jsr ob_put
        pla
        ora #'0'
        jmp ob_put

; as_fetch: the window at off
as_fetch
        lda #<LW
        sta reu_c64
        lda #>LW
        sta reu_c64+1
        lda off
        sta reu_off
        lda bk_off              ; the page: 64 for each board, 8 for each area (or each node, in a folder: bank LST_BANK + 1)
        asl a
        asl a
        sta as_t
        ldx cur
        ldy #LST_BANK
        lda n_fold,x
        beq _ar
        iny
        txa
        bpl _pg                 ; (always)
_ar     lda n_area,x
_pg     sty reu_bank
        asl a
        asl a
        asl a
        clc
        adc as_t
        clc
        adc off+1
        sta reu_off+1
        lda #0
        sta reu_len
        lda #1
        sta reu_len+1
        lda #RC_FETCH
        jmp reu_do

; as_sp: Y over the spaces
as_sp   lda LW,y
        cmp #' '
        bne _r
        iny
        bne as_sp
_r      rts

; nx_item: the next ITEM line of the text -> C=0: as_lv (level), as_kd (kind), as_nm / as_ne (the name in the window), as_tt (the title; the
; name when there is none), the line is zero ended in the window. C=1: no more.
nx_item
_ag     lda off+1               ; the text of an area is 2 KB at most
        cmp #8
        bcs _end
        jsr as_fetch
        ldy #0
_sk     lda LW,y
        cmp #13
        beq _s1
        cmp #10
        bne _sd
_s1     iny
        bne _sk
        beq _end
_sd     cmp #0
        beq _end
        sty as_y0
_fe     lda LW,y                ; the end of the line
        beq _le
        cmp #13
        beq _le
        cmp #10
        beq _le
        iny
        bne _fe
        dey
_le     lda #0
        sta LW,y
        tya
        clc
        adc off
        sta off
        bcc _p
        inc off+1
_p      ldy as_y0
        ldx #0
_ci     lda LW,y
        and #$DF
        cmp s_item,x
        bne _ag                 ; (not an ITEM line: the next one)
        iny
        inx
        cpx #4
        bcc _ci
        jsr as_sp
        lda #0
        sta as_lv
_lv     lda LW,y
        sec
        sbc #'0'
        cmp #10
        bcs _lk
        tax
        lda as_lv
        asl a
        sta as_t
        asl a
        asl a
        clc
        adc as_t
        stx as_t
        clc
        adc as_t
        sta as_lv
        iny
        bne _lv
_lk     jsr as_sp
        lda LW,y
        and #$DF
        ldx #CA_ITEM | CA_PFILE
        cmp #'P'
        beq _kd
        ldx #CA_ITEM | CA_AREA
        cmp #'A'
        beq _kd
        ldx #CA_ITEM | CA_BASE
        cmp #'B'                ; (a message base: MSGS.OVL)
        beq _kd
        ldx #CA_ITEM | CA_FILE
        cmp #'F'                ; (FOLDER or FILE)
        bne _kd
        lda LW+1,y
        and #$DF
        cmp #'O'
        bne _kd
        ldx #CA_ITEM | CA_FOLDER
_kd     stx as_kd
_kw     lda LW,y
        beq _ag
        cmp #' '
        beq _kx
        iny
        bne _kw
_kx     jsr as_sp
        lda LW,y
        beq _ag                 ; (no name)
        sty as_nm
_nw     lda LW,y
        beq _nt
        cmp #' '
        beq _nt
        iny
        bne _nw
_nt     sty as_ne
        jsr as_sp
        lda LW,y
        bne _tt
        ldy as_nm               ; no title: the name
_tt     sty as_tt
        clc
        rts
_end    sec
        rts
s_item  .text "ITEM"

as_select
        ldx cur
        lda n_fold,x
        cmp #2                  ; (in a base there is nothing to select)
        bcs _none
        lda #0
        sta as_h
        sta off
        sta off+1
_sl     jsr nx_item
        bcs _none
        lda as_lv
        ldx cur
        cmp n_level,x
        beq _v
        bcs _sl
_v      inc as_h
        lda as_h
        cmp al_y
        bne _sl
        ldx #0
        ldy as_nm
_cp     lda LW,y
        beq _ce
        cmp #' '
        beq _ce
        sta it_nm,x
        iny
        inx
        cpx #15
        bcc _cp
_ce     lda #0
        sta it_nm,x
        lda as_kd
        ldy #1
        cmp #CA_ITEM | CA_BASE
        bne _nb2
        iny                     ; a base: n_fold = 2, and it goes on like a folder
        lda #CA_ITEM | CA_FOLDER
_nb2    sta al_h
        cmp #CA_ITEM | CA_FOLDER
        bne _rt
        ldx cur                 ; a folder: the caller is in it now (its name in rg_name, its title in bi_name; area_select shows the list)
        tya
        pha
        jsr fs_push             ; (in a folder already: that one goes onto the stack, Q comes back to it)
        pla
        ldx cur
        sta n_fold,x
        jsr ar_fn
        ldy #0
_fn     lda it_nm,y
        sta (ZP_STR),y
        beq _ft
        iny
        bne _fn
_ft     lda cur
        asl a
        asl a
        asl a
        asl a
        adc cur
        tax
        lda #0                  ; (the state of a base is in rg_pw of the node: nothing read yet)
        sta rg_pw,x
        sta rg_pw+1,x
        sta rg_pw+2,x
        sta rg_pw+3,x
        ldy as_tt
        lda #16
        sta as_t
_tl     lda LW,y
        beq _te
        sta bi_name,x
        inx
        iny
        dec as_t
        bne _tl
_te     lda #0
        sta bi_name,x
_rt     rts
_none   lda #0
        sta al_h
        rts

; as_list: the entries as a numbered list, appended at ($F7)
as_list ldx cur
        lda n_fold,x
        cmp #2
        bcc _l0
        lda #28                 ; in a message base: MSGS.OVL (the headers, or the command in ms_req)
        sta ovl_op
        lda #OVL_MSGS
        jmp ovl_call
_l0     lda #0
        sta ms_req              ; (a base command typed outside a base: forgotten)
        lda af_f                ; a file was shown (area_file): no list after it
        beq _go
        lda #0
        sta af_f
        rts
_go     lda #0
        sta al_side
        sta al_h
        sta al_n
        sta off
        sta off+1
        ldx cur
        lda ncols,x             ; 80 columns: two entries to a line
        cmp #60
        lda #0
        rol a
        sta al_two
_rec    jsr nx_item
        bcs _done
        lda as_lv
        ldx cur
        cmp n_level,x
        beq _vv
        bcs _rec
_vv     lda al_h
        bne _row
        inc al_h
        lda #<AL_H
        ldy #>AL_H
        jsr ob_str
_row    inc al_n
        lda #<AL_1
        ldy #>AL_1
        jsr ob_str
        lda al_n
        jsr ob_dec
        lda al_side
        beq _l2
        lda #<s_t45             ; right column: its own tab, then AL_2 without its tab
        ldy #>s_t45
        jsr ob_str
        ldy #0
        lda AL_2
        cmp #$11
        bne _l3
_ft     iny
        lda AL_2,y
        beq _l3
        cmp #'}'
        bne _ft
        iny
        .byte $2C               ; (bit: skip the ldy #0)
_l3     ldy #0
        tya
        clc
        adc #<AL_2
        pha
        lda #>AL_2
        adc #0
        tay
        pla
        jmp _l4
_l2     lda #<AL_2
        ldy #>AL_2
_l4     jsr ob_str
        ldx #0                  ; an entry of the kind area or folder is marked
        lda as_kd
        cmp #CA_ITEM | CA_AREA
        beq _mk
        cmp #CA_ITEM | CA_FOLDER
        bne _mk2
_mk     inx
_mk2    stx al_dir
        lda as_tt               ; the title (LW is at a page start)
        ldy #>LW
        jsr ob_str
        lda al_dir
        beq _nodir
        lda #<AL_D
        ldy #>AL_D
        jsr ob_str
_nodir  lda al_two
        beq _eol
        lda al_side
        eor #1
        sta al_side
        beq _eol                ; (the right column ends the line)
        lda #<s_t40
        ldy #>s_t40
        jsr ob_str
        jmp _rec
_eol    lda #<AL_3
        ldy #>AL_3
        jsr ob_str
        jmp _rec
_done   lda al_side             ; a left column without a right one: end the line
        beq _dx
        lda #<AL_3
        ldy #>AL_3
        jmp ob_str
_dx     lda al_h                ; no entry shown at all: the note (the section ALN, blank in LOCAL: none)
        bne _dy
        lda #<AL_N
        ldy #>AL_N
        jmp ob_str
_dy     rts
s_t40       .byte $11, '.', '4', '0', '}', 0
s_t45       .byte $11, '.', '4', '5', '}', 0
al_two      .byte 0
al_side     .byte 0
off         .word 0
as_t        .byte 0
as_y0       .byte 0
as_lv       .byte 0
as_kd       .byte 0
as_nm       .byte 0
as_ne       .byte 0
as_tt       .byte 0
as_h        .byte 0
