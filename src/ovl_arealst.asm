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
        cmp #21
        bne _n21
        jmp gf_entry            ; a file entry (G-Files): shown in pieces
_n21    cmp #25
        beq as_select
        cmp #26
        beq as_folder
        jmp as_list

; as_folder (op 26, the first thing area_show does): a caller who is in a folder gets its list read from the disk (AREAS/<FOLDER>/<FOLDER>.LST) into
; his own pages of the REU (bank LST_BANK + 1, page bk_off * 4 + node * 8: ops 24 and 25 read them), so what the area editor wrote is there at once.
; It is done before the art is read (TR_BASE). Then the strings of the list (MENU.OVL op 22), which area_show used to call itself.
; as_mk: the folder the caller enters (the area's, the folder's or the base's) is made when it is not there yet (nothing in it: a base's _BBS is made by its first post)
as_mk   ldx cur
        lda n_area,x
        beq _r                  ; (the main menu has none)
        jsr ar_dir              ; sc_dir = <area>[/<folder or base>]
        lda #<n_lomod
        ldy #>n_lomod
        jsr pm_cd
_r      rts
as_folder
        ldx cur
        lda n_fold,x
        cmp #1                  ; in a folder or a base: < and > (BASE P and X) go to the previous or next folder (base) of the list it is in: its art is shown
        beq _fk
        cmp #2
        bne _nf1
_fk      lda ms_req
        beq _nf1
        jsr as_sub
        cmp #'P'
        bne _p1
        lda #1
        bne _mv
_p1     cmp #'X'
        bne _nf1
        lda #0
_mv     jsr as_move
        lda #0
        sta ms_req              ; (done here: the list of a base does not move again)
        lda as_got              ; it moved to another folder: its art is shown
        beq _nf1
        inc ar_art
_nf1    ldx cur
        lda n_fold,x
        cmp #3                  ; Q was typed (area_back): one folder up, or out to the list of the area
        bne _np
        jsr fs_pop
        ldx cur
        lda n_fold,x
_np     pha
        jsr as_mk               ; the folder (and its FILES) is made when it is not there
        pla
        cmp #0
        beq _mn
        cmp #2                  ; (a base has no list file)
        bcs _mn
        ldx #0                  ; INDEX.LST in the folder's _BBS (pa_mrd goes there)
_c      lda s_lst,x
        sta PF_SCRATCH,x
        beq _d
        inx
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
s_lst   .null "INDEX.LST"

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

; as_two: al_two = the cells to a line: 2 (40 wide on 80 columns, 20 wide on 40)
as_two  lda #2
        sta al_two
        rts
; cellcol: A = the first column of the cell al_side (the right one starts at 40 on 80 columns, at 20 on 40)
cellcol lda al_side
        beq _r
        ldx cur
        lda ncols,x
        cmp #60
        lda #20
        bcc _r
        lda #40
_r      rts
; tab_to: A = a column: the MCI tab ^Q.n} to it
tab_to  pha
        lda #$11
        jsr ob_put
        lda #'.'
        jsr ob_put
        pla
        pha
        cmp #10
        bcs _two
        ora #'0'
        jsr ob_put
        jmp _cl
_two    jsr ob_dec
_cl     pla
        lda #'}'
        jmp ob_put
al_t    .byte 0
; as_ttl: as_ti = the title of the entry in LW at as_tt (16 characters at most, zero ended)
as_ttl  ldx #0
        ldy as_tt
_t      lda LW,y
        sta as_ti,x
        beq _r
        iny
        inx
        cpx #16
        bcc _t
        lda #0
        sta as_ti,x
_r      rts
; as_nb: the node is in the base it_nm (title as_ti): the name goes to rg_name, the title to bi_name, the state of the base (rg_pw) is cleared
as_nb   jsr ar_fn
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
        lda as_wl               ; the write level of the base (post, respond, upload) is kept at +7, with bit 7 set: the area editor's questions use this page too
        ora #$80
        sta rg_pw+7,x
        ldy #0
_tl     lda as_ti,y
        beq _te
        sta bi_name,x
        inx
        iny
        cpy #16
        bcc _tl
_te     lda #0
        sta bi_name,x
        rts
as_ti   .fill 17, 0

; ---- C-Net style movement in the Boards tree (the commands of BOARDS.MEN: entry BASE L, P, X, O)
; L lists the boards of the list this base is in (the caller stays in the base; S scans its items), < goes to the previous base of that list and >
; to the next one (folders are passed over), a number goes to that board of the list (as_select), Q to the list the base is in.
as_sub  lda cmd_opp             ; A = the letter after the entry name in cmd_opp (BASE L), capital
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #0
_a      lda (ZP_STR),y
        beq _n
        iny
        cmp #' '
        bne _a
_b      lda (ZP_STR),y
        cmp #' '
        bne _c
        iny
        bne _b
_c      and #$DF
        rts
_n      lda #0
        rts
; as_par: for the walk n_fold is 0 (the list this base is in is the area's) or 1 (a folder's: the node's pages); as_rst puts it back
as_par  ldx cur
        lda n_fold,x
        sta as_sv
        jsr fs_gd
        lda fs_d
        beq _z
        lda #1
_z      ldx cur
        sta n_fold,x
        rts
as_rst  ldx cur
        lda as_sv
        sta n_fold,x
        rts
as_sv   .byte 0
as_kind .byte 0
as_dir  .byte 0
as_fnd  .byte 0
as_got  .byte 0
as_boards
        lda #0
        sta as_flt
        jsr as_par
        lda #0
        sta al_n
        sta al_side
        sta al_h
        sta off
        sta off+1
        jsr as_two
        jsr as_rows
        jmp as_rst
; as_move: A = 0 the next base of the list, 1 the previous one
as_move sta as_dir
        ldx cur                 ; in a base the entries that count are bases, in a folder (as_fmove) folders
        lda n_fold,x
        ldy #CA_ITEM | CA_FOLDER
        cmp #2
        bcc _k
        ldy #CA_ITEM | CA_BASE
_k      sty as_kind
        jsr as_par
        lda #0
        sta as_h
        sta off
        sta off+1
        sta as_fnd
        sta as_got
_nx     jsr nx_item
        bcs _end
        lda as_lv
        ldx cur
        cmp n_level,x
        beq _v
        bcs _nx
_v      inc as_h                ; (the number of the entry in the list)
        lda as_kd
        cmp as_kind
        bne _nx
        jsr as_cmp
        bcc _cur
        lda as_dir              ; not this one: going back keeps the last one before it, going on takes the first after it
        beq _after
        lda as_fnd
        bne _nx
        jsr as_cand
        jmp _nx
_after  lda as_fnd
        beq _nx
        jsr as_cand
        jmp _end
_cur    lda #1
        sta as_fnd
        lda as_dir
        beq _nx
_end    jsr as_rst
        lda as_got
        bne _go
        lda as_kind
        cmp #CA_ITEM | CA_FOLDER
        beq _fr                 ; (a folder: it stays where it is)
        lda #<m_nomv
        ldy #>m_nomv
        jmp msg_ob
_go     lda as_kind
        cmp #CA_ITEM | CA_FOLDER
        bne _gb
        jmp as_nb               ; the folder: its name and title are the caller's now (as_folder goes on and reads its list)
_fr     rts
_gb     lda as_cw
        sta as_wl
        lda as_bn
        jsr as_pfx
        jsr as_nb
        lda #0
        sta ms_req
        lda ovl_op
        cmp #26                 ; (as_folder moved it before the art: the list follows after the art)
        bne as_msgs
        rts
; as_mnum: M n <number>: the number is a board of the list the base is in (as_select counts the same way); its name takes the number's place in cmd_arg (MSGS3.OVL
; wants a name). C=0: done; a word that is not a number must name a board of the list too (as_nmat); C=1: no such board (nothing is moved)
as_mnum ldy #0
_m1     lda cmd_arg,y           ; the message: n or n/k
        beq _ok
        cmp #' '
        beq _m2
        iny
        bne _m1
_m2     lda cmd_arg,y
        cmp #' '
        bne _m3
        iny
        bne _m2
_m3     sty as_mp
        lda #0
        sta al_y
_m4     lda cmd_arg,y
        beq _m6
        cmp #' '
        beq _m6
        cmp #'0'
        bcc _nm                 ; (not a number: a name, which must be in the list)
        cmp #':'
        bcs _nm
        and #$0F
        sta as_d
        lda al_y
        cmp #26
        bcs _no
        asl a
        sta as_u
        asl a
        asl a
        clc
        adc as_u
        adc as_d
        sta al_y
        iny
        bne _m4
_m6     cpy as_mp               ; (nothing there: M n alone is the usage line)
        beq _ok
        lda al_y
        beq _no
        lda #0
        sta as_d                ; (0: a number)
_wk     jsr as_par
        lda #0
        sta as_h
        sta off
        sta off+1
_ml     jsr nx_item
        bcs _nf
        lda as_lv
        ldx cur
        cmp n_level,x
        beq _mn
        bcs _ml
_mn     inc as_h
        lda as_d
        beq _mq
        jsr as_nmat             ; (a name: the entry it names)
        bcs _ml
        bcc _mh
_mq     lda as_h
        cmp al_y
        bne _ml
_mh     lda as_kd
        cmp #CA_ITEM | CA_BASE
        bne _nf                 ; (only a base can be the target)
        ldx as_mp
        ldy as_nm
_mc     lda LW,y
        beq _me
        cmp #' '
        beq _me
        sta cmd_arg,x
        iny
        inx
        cpx #CMD_ARGMAX - 1
        bcc _mc
_me     lda #0
        sta cmd_arg,x
        jsr as_rst
_ok     clc
        rts
_nf     jsr as_rst
_no     sec
        rts
_nm     lda #$FF
        sta as_d                ; (the word is a name)
        bne _wk
; as_nmat: C=0 when the entry in LW is named by the word at cmd_arg+as_mp (in either case)
as_nmat ldx as_mp
        ldy as_nm
_a      lda cmd_arg,x
        beq _e
        cmp #' '
        beq _e
        cmp #'a'
        bcc _b
        and #$DF
_b      cmp LW,y
        bne _ne
        inx
        iny
        bne _a
_e      lda LW,y
        beq _eq
        cmp #' '
        bne _ne
_eq     clc
        rts
_ne     sec
        rts
; as_cand: the entry in LW is the candidate (its name to it_nm, its title to as_ti)
as_cand lda as_wl
        sta as_cw
        lda as_h
        sta as_bn
        ldx #0
        ldy as_nm
_c      lda LW,y
        beq _d
        cmp #' '
        beq _d
        sta it_nm,x
        iny
        inx
        cpx #15
        bcc _c
_d      lda #0
        sta it_nm,x
        jsr as_ttl
        lda #1
        sta as_got
        rts
; as_cmp: C=0 when the entry in LW is the base the node is in
as_cmp  ldx cur                 ; (not ar_fn: it leaves ZP_STR alone while n_fold is 0, which the walk sets for a base at the root of the area)
        txa
        asl a
        asl a
        asl a
        asl a
        adc cur
        adc #<rg_name
        sta ZP_STR
        lda #>rg_name
        adc #0
        sta ZP_STR+1
        ldy #0
        ldx as_nm
_l      lda LW,x
        cmp #' '
        bne _a
        lda #0
_a      cmp (ZP_STR),y
        bne _ne
        cmp #0
        beq _eq
        inx
        iny
        bne _l
_eq     clc
        rts
_ne     sec
        rts
ob_msg  pha
        tya
        pha
        lda #<AL_3
        ldy #>AL_3
        jsr ob_str
        pla
        tay
        pla
        jsr ob_str
        lda #<AL_3
        ldy #>AL_3
        jmp ob_str
        .include "msgmac.inc"
m_nomv  #named "BDNOBOARD"
msg_flush rts                   ; (nothing is collected when it is said)
MSG_DEF = SCR_MBD               ; the messages are sections of the BOARDS module (system/boards/MODULE.TXT)
        .include "msg.inc"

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
_lk     lda as_lv               ; "1/2": the second number is the write level (a base); alone it is the same as the first
        sta as_wl
        lda LW,y
        cmp #'/'
        bne _lj
        lda LW+1,y
        sec
        sbc #'0'
        cmp #10
        bcs _lj
        sta as_wl
        iny
        iny
_lj     jsr as_sp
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
        lda #0
        sta as_inb
        ldx cur
        lda n_fold,x
        cmp #2
        bcc _ok
        sta as_inb              ; in a base: a number is a board of the list the base is in (as_par walks that list, as_rst puts n_fold back)
        jsr as_par
_ok     lda #0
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
        lda as_inb
        beq _out
        lda as_kd               ; in a base only another base can be the answer: no push, the caller stays in the list the base was in
        cmp #CA_ITEM | CA_BASE
        bne _none
        jsr as_ttl
        lda al_y
        jsr as_pfx
        jsr as_rst
        jsr as_nb
        lda #0
        sta ms_req
        lda #CA_ITEM | CA_FOLDER
        sta al_h
        rts
_out    lda as_kd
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
        jsr as_ttl              ; (the title is kept: LW changes with the next line)
        lda as_kd
        cmp #CA_ITEM | CA_BASE
        bne _nn
        lda al_y
        jsr as_pfx
_nn     jsr as_nb
_rt     rts
_none   lda as_inb
        beq _z
        jsr as_rst
_z      lda #0
        sta al_h
        rts

; as_pfx: the title of a base stays as it is (the prompt reads [Boards/Local/General]; it used to put the board's number in front: "(1) General")
as_pfx  rts
as_inb  .byte 0
as_flt  .byte 0
; as_hasl: X = 2 when the list in view has an entry that is not a folder (or an area), else 1
as_hasl lda #0
        sta off
        sta off+1
_l      jsr nx_item
        bcs _no
        lda as_lv
        ldx cur
        cmp n_level,x
        beq _v
        bcs _l
_v      lda as_kd
        cmp #CA_ITEM | CA_FOLDER
        beq _l
        cmp #CA_ITEM | CA_AREA
        beq _l
        ldx #2
        rts
_no     ldx #1
        rts
; as_hw: the header bar is as wide as the terminal: the tab in AL_H (^Q.39}, the width form) gets the number of columns (two digits)
as_hw   ldy #0
_f      lda AL_H,y
        beq _x
        cmp #'.'
        bne _n
        lda AL_H+3,y
        cmp #'}'
        beq _d
_n      iny
        bne _f
_x      rts
_d      ldx cur
        lda ncols,x             ; (the bar is as wide as the terminal, 40 or 80: one more and it wraps to a second row)
        cmp #100
        bcs _x                  ; (three digits: left as it is)
        ldx #'0'-1
_t      inx
        sec
        sbc #10
        bcs _t
        adc #'0'+10
        sta AL_H+2,y
        txa
        sta AL_H+1,y
        rts
as_bn   .byte 0

; as_list: the entries as a numbered list, appended at ($F7)
as_list ldx cur
        lda n_fold,x
        cmp #2
        bcc as_al
        lda ms_req
        beq as_msgs
        jsr as_sub
        cmp #'L'
        beq as_boards
        cmp #'P'
        bne _n1
        lda #1
        bne as_move
_n1     cmp #'X'
        bne _n2
        lda #0
        beq as_move
_n2     cmp #'M'              ; M n BASE (sysop): MSGS3.OVL copies the message to the other base, MSGS2.OVL deletes it here
        bne _n3
        jsr as_mnum             ; (BASE may be the number of a board in the list: its name comes in its place)
        bcc _mv
        lda #<m_nomv
        ldy #>m_nomv
        jmp msg_ob
_mv     lda #34
        sta ovl_op
        lda #OVL_MSGS3
        jmp ovl_call
_n3     ldx #30                 ; D n / UD n (sysop): MSGS4.OVL deletes and restores a message
        cmp #'D'
        beq _sc
        inx
        cmp #'U'
        bne as_msgs
_sc     stx ovl_op
        lda #OVL_MSGS4
        jmp ovl_call
as_msgs lda #28                 ; in a message base: MSGS.OVL (the headers, or the command in ms_req)
        sta ovl_op
        lda #OVL_MSGS
        jmp ovl_call
as_al   ldx #0                  ; BASE E (G-Files, P-Files, Boards: S and L): the entries of the list when it has any, else its folders
        lda ms_req
        beq _nf
        jsr as_sub
        cmp #'E'
        bne _nf
        jsr as_hasl
_nf     stx as_flt
        lda #0
        sta ms_req              ; (a base command typed outside a base: forgotten)
as_alr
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
        jsr as_two
as_rows
_rec    jsr nx_item
        bcs _done
        lda as_lv
        ldx cur
        cmp n_level,x
        beq _vv
        bcs _rec
_vv     lda as_flt
        beq _sh
        ldx #0                  ; the kind is a folder (or an area): 1, else 0
        lda as_kd
        cmp #CA_ITEM | CA_AREA
        beq _k1
        cmp #CA_ITEM | CA_FOLDER
        bne _k2
_k1     inx
_k2     cpx #1
        lda as_flt
        bcs _k3                 ; (a folder: shown for L)
        cmp #2
        beq _sh
        bne _hd
_k3     cmp #1
        beq _sh
_hd     inc al_n                ; (not shown: its number is still counted)
        jmp _rec
_sh     lda al_h
        bne _row
        inc al_h
        jsr as_hw
        lda #<AL_H
        ldy #>AL_H
        jsr ob_str
_row    inc al_n
        lda al_side             ; the cell of this entry: 2 cells to a line, 40 columns wide on 80 columns, 20 on 40
        beq _c0
        jsr cellcol
        jsr tab_to
_c0     lda #<AL_1
        ldy #>AL_1
        jsr ob_str
        lda al_n
        jsr ob_dec
        jsr cellcol
        clc
        adc #3
        jsr tab_to              ; the title starts 3 columns into the cell (AL_2 without its own tab)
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
        jsr ob_str
        ldx #0                  ; an entry of the kind area or folder is marked
        lda as_kd
        cmp #CA_ITEM | CA_AREA
        beq _mk
        cmp #CA_ITEM | CA_FOLDER
        bne _mk2
_mk     inx
_mk2    stx al_dir
        ldy as_tt               ; the title (LW is at a page start): 16 characters at most
        ldx #0
_pt     lda LW,y
        beq _te
        cpx #16
        bcs _te
        jsr ob_put
        iny
        inx
        bne _pt
_te     lda al_dir
        beq _nodir
        ldx cur
        lda ncols,x
        cmp #60
        bcs _okd                ; 80 columns: the cell is 40 wide, (dir) fits after any title (16 characters at most)
        lda #'/'                ; 40 columns: a slash after the title (it fits behind any title of 16 characters)
        jsr ob_put
        jmp _nodir
_okd    lda #<AL_D
        ldy #>AL_D
        jsr ob_str
_nodir  inc al_side
        lda al_side
        cmp al_two
        bcc _rec
        lda #0
        sta al_side
        lda #<AL_3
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
al_two      .byte 0
al_side     .byte 0
off         .word 0
as_t        .byte 0
as_mp       .byte 0
as_u        .byte 0
as_d        .byte 0
as_y0       .byte 0
as_lv       .byte 0
as_wl       .byte 0
as_cw       .byte 0
as_kd       .byte 0
as_nm       .byte 0
as_ne       .byte 0
as_tt       .byte 0
as_h        .byte 0

        .include "gfile_part.asm"
