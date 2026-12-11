; ovl_menu.asm - the command lists of the main menu and the global help, an overlay (see overlay.md)
;
; Moved out of INIT.OVL (which has no room left). menu_build (board.asm) calls this overlay when a caller asks for the
; main menu list (SCR_MAINMENU) or the global help (SCR_HELP); the bundle is in the transient buffer (ms_).

        .enc "none"
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD             ; the core build this was made for
        jmp mb_run              ; OVL_BASE+4: the entry point

; menu_build: the command list for SCR_MAINMENU (the main menu table, sections ZM<name>) or SCR_HELP
; (the global table, ZH<name>): the section named like the screen, then the section of every command
; the caller's level reaches (a command without a section is not listed, so are its aliases), then the
; section with Q added. The bundle is in the transient buffer (ms_); the text is put together at
; MENU_BUF and ms_ points to it. C=0.
mb_run:
        lda ovl_op
        cmp #21
        bne _m22
        jmp ab_run
_m22    cmp #22
        bne _m23
        jmp al_run
_m23    cmp #23
        bne _m25
        jmp fw_run              ; 23: the WHO list (fill_who in the core calls it)
_m25    cmp #25
        bne _m26
        jmp rp_sys              ; 25 and 26: the boot console's lines (INIT.OVL ops 9 and 10 hand over to them)
_m26    cmp #26
        bne _m27
        jmp rp_board
_m27    cmp #27
        bne _m28
        jsr preload             ; 27: the MODULE.TXT of every module into the REU (INIT.OVL op 3 hands over), then INIT.OVL op 7: the lists
        lda #7
        sta ovl_op
        lda #OVL_INIT
        jmp ovl_call
_m28    cmp #28
        bne _mb
        jmp sd_load             ; 28: the paging tune (INIT.OVL op 6 hands over after the PFiles)
_mb     jsr hp_try              ; HELP <topic>: the topic's file instead of the command list (C=0: done)
        bcs _mb1
        rts
_mb1    lda #0                  ; 80 columns: the rows of a data row list go two to a line (br_two, br_side)
        sta br_side
        sta br_two
        ldx cur
        lda mc_width,x
        cmp #60
        bcc _nw
        lda #2                  ; (80 columns: two columns, or the number in the section COLS)
        sta br_two
_nw     lda ms_lo
        sta bm_bl
        lda ms_hi
        sta bm_bh
        lda ms_len_lo
        sta bm_bnl
        lda ms_len_hi
        sta bm_bnh
        lda br_two
        beq _nc
        lda #'C'                ; [COLS]: 1 to 4 columns for callers of 80 columns
        sta sc_name
        lda #'O'
        sta sc_name+1
        lda #'L'
        sta sc_name+2
        lda #'S'
        sta sc_name+3
        lda #4
        sta br_nl
        jsr br_find
        bcs _nc
        lda ms_len_hi
        bne _nc
        lda ms_len_lo
        beq _nc
        lda ms_lo
        sta ZP_STR
        lda ms_hi
        sta ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        sec
        sbc #'1'
        cmp #4
        bcs _nc
        clc
        adc #1
        cmp #1
        bne _cs
        lda #0                  ; (1: one column)
_cs     sta br_two
_nc     lda #<MENU_BUF
        sta bm_o
        lda #>MENU_BUF
        sta bm_o+1
_np     lda which
        jsr base_name           ; sc_name = MAINMENU or HELP
        ldx sc_nlen
        stx bm_hl
_sv     lda sc_name-1,x
        sta bm_name-1,x
        dex
        bne _sv
        jsr bm_appendp
        lda which
        cmp #SCR_MAINMENU
        beq _m
        lda cmd_glob
        ldx cmd_glob+1
        ldy #'H'
        pha
        lda which
        cmp #SCR_HELPC          ; the ways to talk to other callers: sections ZC<name>
        bne _hp
        ldy #'C'
_hp     pla
        jmp _go
_m      ldy #'M'                ; (in an area, a base too, the sections are ZB<name>: a name means other things there, P is Post)
        ldx cur
        lda n_area,x
        beq _mm
        ldy #'B'
_mm     lda cmd_menu
        ldx cmd_menu+1
_go     sta bm_t
        stx bm_t+1
        sta bm_t0
        stx bm_t0+1
        sty bm_pfx
_rec    lda bm_t
        sta ZP_STR
        lda bm_t+1
        sta ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        beq _end
        sta bm_rl
        ldy #1
        lda (ZP_STR),y          ; the access level of this command
        ldx cur
        cmp n_level,x
        beq _show
        bcs _next
_show   ldy #2
        lda (ZP_STR),y
        cmp #CA_ITEM            ; (the entries of an area and its title are not commands)
        bcs _next
        cmp #CA_TITLE
        beq _next
        ldy #3
        lda (ZP_STR),y          ; the name length
        cmp #9                  ; (a section name is 10 characters at most, with Z and M or H)
        bcs _next
        sta bm_nl
        lda #'Z'
        sta sc_name
        lda bm_pfx
        sta sc_name+1
        ldx #0
_cn     cpx bm_nl
        beq _nd
        txa
        clc
        adc #4
        tay
        lda (ZP_STR),y
        sta sc_name+2,x
        inx
        bne _cn
_nd     lda bm_nl
        clc
        adc #2
        sta sc_nlen
_look   lda bm_t0               ; a name an earlier record has too (a command of the sysop's LOCAL .MEN): listed once
        sta ZP_CT
        lda bm_t0+1
        sta ZP_CT+1
_dq     lda ZP_CT
        cmp ZP_STR
        bne _dk
        lda ZP_CT+1
        cmp ZP_STR+1
        beq _ap
_dk     ldy #3
        lda (ZP_CT),y
        cmp bm_nl
        bne _dn
        ldx #0
_dc     cpx bm_nl
        beq _next               ; the same name: this record is the shadowed one
        txa
        clc
        adc #4
        tay
        lda (ZP_CT),y
        cmp sc_name+2,x
        bne _dn
        inx
        bne _dc
_dn     ldy #0
        lda (ZP_CT),y
        clc
        adc ZP_CT
        sta ZP_CT
        bcc _dq
        inc ZP_CT+1
        jmp _dq
_ap     jsr bm_append
_next   lda bm_t
        clc
        adc bm_rl
        sta bm_t
        bcc _rec
        inc bm_t+1
        jmp _rec
_end    lda br_side             ; a left-hand row was the last: close its line
        beq _ne
        lda bm_o
        sta ZP_RG
        lda bm_o+1
        sta ZP_RG+1
        ldy #2
_cl     lda t_nl,y
        sta (ZP_RG),y
        dey
        bpl _cl
        lda bm_o
        clc
        adc #3
        sta bm_o
        bcc _ne
        inc bm_o+1
_ne     lda hp_c                ; ? : the global commands and the ways to talk to other callers follow one another, no question between
        beq _tr
        lda which
        cmp #SCR_HELPC
        beq _tr
        lda #SCR_HELPC
        sta which
        jsr tb_fetch            ; the bundle of that screen's module
        bcs _tr
        lda ms_lo
        sta bm_bl
        lda ms_hi
        sta bm_bh
        lda ms_len_lo
        sta bm_bnl
        lda ms_len_hi
        sta bm_bnh
        jmp _np
_tr     ldx bm_hl               ; the trailer: the screen's name and Q
_ld     lda bm_name-1,x
        sta sc_name-1,x
        dex
        bne _ld
        ldx bm_hl
        lda #'Q'
        sta sc_name,x
        inx
        stx sc_nlen
        jsr bm_appendp
        lda bm_o                ; the sentinel the interpreter stops at
        sta ZP_RG
        lda bm_o+1
        sta ZP_RG+1
        ldy #0
        tya
        sta (ZP_RG),y
        lda #<MENU_BUF
        sta ms_lo
        lda #>MENU_BUF
        sta ms_hi
        lda bm_o
        sec
        sbc #<MENU_BUF
        sta ms_len_lo
        lda bm_o+1
        sbc #>MENU_BUF
        sta ms_len_hi
        lda hp_c
        beq _fz
        lda hp_w                ; ? : the screen it was, and the prompt follows
        sta which
        lda #B_UNK
        sta want
_fz     clc
        rts

; bm_append: sc_name/sc_nlen name a section of the bundle: put it at bm_o if it is there
bm_append:
        lda bm_bl
        sta ms_lo
        lda bm_bh
        sta ms_hi
        lda bm_bnl
        sta ms_len_lo
        lda bm_bnh
        sta ms_len_hi
        jsr sect_find
        bcs _x
        jsr bm_row              ; a data row (cmd|name|text) is made with the [ROW] template
        bcc _x                  ; (C=1: the section is text for the interpreter as it is)
        lda ms_lo
        sta ZP_STR
        lda ms_hi
        sta ZP_STR+1
        lda bm_o
        sta ZP_RG
        lda bm_o+1
        sta ZP_RG+1
        ldy #0
_cp     lda ms_len_lo
        ora ms_len_hi
        beq _dn
        lda (ZP_STR),y
        sta (ZP_RG),y
        inc ZP_STR
        bne _a
        inc ZP_STR+1
_a      inc ZP_RG
        bne _b
        inc ZP_RG+1
_b      lda ms_len_lo
        bne _c
        dec ms_len_hi
_c      dec ms_len_lo
        jmp _cp
_dn     lda ZP_RG
        sta bm_o
        lda ZP_RG+1
        sta bm_o+1
        clc
_x      rts

; bm_row: the section at ms_ (sect_find). A section that does not start with ^Y and has two bars is a data row
; "cmd|name|description": it is put at bm_o through the section [ROW] (found like any other, so a LOCAL [ROW] wins):
;   %c %n %d the command, the name, the description; digits after the % give the width (padded with spaces)
; C=0: done. C=1: not a data row (or no [ROW]), ms_ is as it was.
bm_row:
        lda ms_len_hi
        bne _no
        lda ms_len_lo
        beq _no
        sta br_n
        lda ms_lo
        sta br_sl
        sta ZP_STR
        lda ms_hi
        sta br_sh
        sta ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        cmp #$19
        beq _no
        ldx #0                  ; the first two bars
_s      lda (ZP_STR),y
        cmp #'|'
        bne _sn
        cpx #2
        bcs _sn
        tya
        sta br_p,x
        inx
_sn     iny
        cpy br_n
        bcc _s
        cpx #2
        bcc _no
        lda #0                  ; the three fields: start and length
        sta br_st
        lda br_p
        sta br_ln
        clc
        adc #1
        sta br_st+1
        lda br_p+1
        sec
        sbc br_st+1
        sta br_ln+1
        lda br_p+1
        clc
        adc #1
        sta br_st+2
        lda br_n
        sec
        sbc br_st+2
        sta br_ln+2
        lda #'R'                ; the template
        sta sc_name
        lda #'O'
        sta sc_name+1
        lda #'W'
        sta sc_name+2
        ldx cur                 ; a PETSCII caller: [ROWP] first (the colours of a C64 are not those of ANSI)
        lda nterm,x
        cmp #TERM_PET
        bne _r3
        lda #'P'
        sta sc_name+3
        lda #4
        sta br_nl
        jsr br_find
        bcc _rf
_r3     lda #3
        sta br_nl
        jsr br_find
        bcs _back
_rf
        lda ms_len_hi
        bne _back
        lda ms_len_lo
        sta br_tn
        lda ms_lo
        sta ZP_STR
        lda ms_hi
        sta ZP_STR+1
        lda bm_o
        sta ZP_RG
        lda bm_o+1
        sta ZP_RG+1
_t      lda br_tn
        beq _done
        ldy #0
        lda (ZP_STR),y
        jsr br_adv
        cmp #'%'
        bne _lit
        lda #0
        sta br_w
_dg     lda br_tn
        beq _done
        ldy #0
        lda (ZP_STR),y
        sec
        sbc #'0'
        cmp #10
        bcs _fl
        sta br_d
        lda br_w
        asl a
        sta br_x
        asl a
        asl a
        clc
        adc br_x
        adc br_d
        sta br_w
        jsr br_adv
        jmp _dg
_fl     ldy #0
        lda (ZP_STR),y
        jsr br_adv
        ldx #0
        cmp #'c'
        beq _f
        inx
        cmp #'n'
        beq _f
        inx
        cmp #'d'
        bne _t
_f      jsr br_field
        jmp _t
_lit    jsr br_put
        jmp _t
_done   lda br_two
        beq _dd
        inc br_side             ; columns: a row that is not the last of its line ends with a tab in place of its ^Yn1
        lda br_side
        cmp br_two
        bcc _more
        lda #0
        sta br_side
        beq _dd                 ; (the last row of a line keeps its new line)
_more   sec
        lda ZP_RG
        sbc #3
        sta ZP_STR
        lda ZP_RG+1
        sbc #0
        sta ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        cmp #$19
        bne _und
        iny
        lda (ZP_STR),y
        cmp #'n'
        bne _und
        ldy #4
_tb     lda t_tab,y
        sta (ZP_STR),y
        dey
        bpl _tb
        ldx br_two              ; the tab stop of this column
        lda t_off,x
        clc
        adc br_side
        tax
        dex
        txa
        asl a
        tax
        ldy #2
        lda t_stops,x
        sta (ZP_STR),y
        iny
        lda t_stops+1,x
        sta (ZP_STR),y
        lda ZP_STR
        clc
        adc #5
        sta ZP_RG
        lda ZP_STR+1
        adc #0
        sta ZP_RG+1
        jmp _dd
_und    lda #0                  ; a template that does not end with ^Yn1: one column
        sta br_side
_dd     lda ZP_RG
        sta bm_o
        lda ZP_RG+1
        sta bm_o+1
        clc
        rts
_back   lda br_sl               ; no [ROW]: the section as it was
        sta ms_lo
        lda br_sh
        sta ms_hi
        lda br_n
        sta ms_len_lo
        lda #0
        sta ms_len_hi
_no     sec
        rts

; br_find: the section sc_name (br_nl characters) in the bundle
br_find lda br_nl
        sta sc_nlen
        lda bm_bl
        sta ms_lo
        lda bm_bh
        sta ms_hi
        lda bm_bnl
        sta ms_len_lo
        lda bm_bnh
        sta ms_len_hi
        jmp sect_find

; bm_appendp: as bm_append, but a PETSCII caller gets the section NAMEP when there is one
bm_appendp:
        ldx cur
        lda nterm,x
        cmp #TERM_PET
        bne bm_append
        ldx sc_nlen
        lda #'P'
        sta sc_name,x
        inx
        stx sc_nlen
        jsr bm_append
        bcc _ok
        dec sc_nlen
        jmp bm_append
_ok     rts

br_adv: inc ZP_STR
        bne _a
        inc ZP_STR+1
_a      dec br_tn
        rts

br_put: ldy #0
        sta (ZP_RG),y
        inc ZP_RG
        bne _a
        inc ZP_RG+1
_a      rts

; (ZP_HOST, not ZP_CT: ZP_CT is $FB, the output pointer ZP_RG)
; br_field: X = 0 command, 1 name, 2 description: its text at bm_o, padded with spaces to the width br_w
br_field:
        lda br_sl
        clc
        adc br_st,x
        sta ZP_HOST
        lda br_sh
        adc #0
        sta ZP_HOST+1
        lda br_ln,x
        sta br_k
        lda #0
        sta br_c
_fc     lda br_c
        cmp br_k
        bcs _fp
        tay
        lda (ZP_HOST),y
        jsr br_put
        inc br_c
        jmp _fc
_fp     lda br_c
        cmp br_w
        bcs _fx
        lda #' '
        jsr br_put
        inc br_c
        jmp _fp
_fx     rts

br_n    .byte 0
br_nl   .byte 0
br_two  .byte 0
br_side .byte 0
t_nl    .byte $19, 'n', '1'
t_tab   .byte $11, '.', '4', '0', '}'
t_off   .byte 0, 0, 0, 1, 3                ; (by the number of columns: where its tab stops start in t_stops)
t_stops .text "40", "27", "54", "20", "40", "60"     ; (2 columns: 40; 3: 27 and 54; 4: 20, 40 and 60)
br_tn   .byte 0
br_w    .byte 0
br_k    .byte 0
br_c    .byte 0
br_d    .byte 0
br_x    .byte 0
br_sl   .byte 0
br_sh   .byte 0
br_p    .fill 2, 0
br_st   .fill 3, 0
br_ln   .fill 3, 0

; mp_fb: the bundle of MAIN's MODULE.TXT into the transient buffer (mp_bn = its length, mp_hb = 1; 0: none)
mp_fb:
        lda #SCR_PROMPT         ; the parts of the prompt are its sections APO (open), APS (between two areas), APC (close)
        sta which
        tax
        lda mod_tab,x
        tax
        lda bund_ok,x
        beq _nb
        lda bund_llo,x
        sta reu_len
        sta mp_bn
        lda bund_lhi,x
        sta reu_len+1
        sta mp_bn+1
        jsr bund_reu
        lda #RC_FETCH
        jsr reu_do
        lda #1
        sta mp_hb
        rts
_nb     lda #0
        sta mp_hb
        rts
; mp_cpy: the section at ms_ is copied to mp_o (mp_o moves behind it)
mp_cpy  lda ms_lo
        sta ZP_STR
        lda ms_hi
        sta ZP_STR+1
        lda mp_o
        sta ZP_RG
        lda mp_o+1
        sta ZP_RG+1
        ldy #0
_c      lda ms_len_lo
        ora ms_len_hi
        beq _e
        lda (ZP_STR),y
        sta (ZP_RG),y
        inc ZP_STR
        bne _a
        inc ZP_STR+1
_a      inc ZP_RG
        bne _b
        inc ZP_RG+1
_b      lda ms_len_lo
        bne _f
        dec ms_len_hi
_f      dec ms_len_lo
        jmp _c
_e      lda ZP_RG
        sta mp_o
        lda ZP_RG+1
        sta mp_o+1
        rts
mp_x    .byte 0
mp_hb   .byte 0
mp_bn   .word 0
mp_o    .word 0

; ab_run (op 21): a banner for an area. sc_name/sc_nlen hold the area's name; tries NAME.ANS for ANSI callers,
; NAME.P80 then NAME.P40 for PETSCII (40 columns: P40 only) with scr_dyn. Found: raw = 1 and the text is the
; screen (ms_); not found: sc_nlen is as it was.
ab_run:
_ab     lda sc_nlen
        sta ab_n
        ldx cur
        lda nterm,x
        ldy #0
        cmp #TERM_ANSI
        beq _try
        cmp #TERM_PET
        bne _none
        ldy #5
        lda ncols,x
        cmp #60
        bcs _try
        ldy #10
_try    sty ab_x
        ldx ab_x
        ldy ab_n
_s      lda ab_s,x
        sta sc_name,y
        beq _sd
        inx
        iny
        bne _s
_sd     sty sc_nlen
        jsr scr_dyn
        bcs _no
        lda #1
        sta raw
        rts
_no     ldx ab_x
        cpx #5
        bne _none
        ldy #10
        bne _try
_none   lda ab_n
        sta sc_nlen
        rts
ab_n    .byte 0
ab_x    .byte 0
ab_s    .byte '.', 'A', 'N', 'S', 0, '.', 'P', '8', '0', 0, '.', 'P', '4', '0', 0

; al_run (op 22): the strings of an area's list: the sections ALH, AL1, AL2, ALD, AL3, ALN of MODULE.TXT, 48 bytes each at AL_H ...
al_run:
        jsr mp_fb
        ldx #0
_k      stx mp_x
        lda #<AL_H
        sta mp_o
        lda #>AL_H
        sta mp_o+1
        txa                     ; * 48
        beq _pz
        tay
_ad     clc
        lda mp_o
        adc #48
        sta mp_o
        bcc _ac
        inc mp_o+1
_ac     dey
        bne _ad
_pz     lda mp_o
        sta ZP_RG
        lda mp_o+1
        sta ZP_RG+1
        ldy #0
        tya
        sta (ZP_RG),y           ; (an empty string when the section is not there)
        lda mp_hb
        beq _nx
        lda #'A'
        sta sc_name
        lda #'L'
        sta sc_name+1
        lda al_ltr,x
        sta sc_name+2
        lda #3
        sta sc_nlen
        lda #<TR_BASE
        sta ms_lo
        lda #>TR_BASE
        sta ms_hi
        lda mp_bn
        sta ms_len_lo
        lda mp_bn+1
        sta ms_len_hi
        jsr sect_find
        bcs _nx
        lda ms_len_hi
        bne _nx
        lda ms_len_lo
        cmp #47
        bcs _nx
        jsr mp_cpy
        lda mp_o
        sta ZP_RG
        lda mp_o+1
        sta ZP_RG+1
        ldy #0
        tya
        sta (ZP_RG),y
_nx     ldx mp_x
        inx
        cpx #6
        bcc _k
        clc
        rts
al_ltr  .byte 'H', '1', '2', 'D', '3', 'N'

; hid_chk: X = a port: A is not 0 when the caller is hidden (HIDE) or is on another board than the one asking (node cur): X is kept
hid_chk lda n_hide,x
        bne _h
        stx wh_x
        jsr wh_bd
        sta wh_b
        ldx cur
        jsr wh_bd
        eor wh_b
        ldx wh_x
        cmp #0
_h      rts
wh_bd   cpx #0                  ; the board of a port: the console's for the local call
        bne _r
        lda con_bd
        rts
_r      lda node_board,x
        cmp bd_na
        bcc _k
        lda #0
_k      tay
        lda bd_ai,y
        rts
wh_x    .byte 0
wh_b    .byte 0

; --- the WHO list: v108-v112 the name or what the port does, v113-v117 the logon time, v118-v122 the module ---
fw_run:
        ldx #0
_n      stx tmp_a
        lda tmp_a               ; the name slot: bi_gstr + 256 + port * 32
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<(bi_gstr+256)
        sta ZP_RG
        lda #>(bi_gstr+256)
        adc #0
        sta ZP_RG+1
        ldx tmp_a
        lda node_state,x
        cmp #2
        beq _user
        txa
        beq _local
        lda node_state,x
        cmp #1
        beq _wait
        lda #<s_down
        ldy #>s_down
        bne _fix
_local  lda #<s_who0
        ldy #>s_who0
        bne _fix
_wait   lda #<s_waiting
        ldy #>s_waiting
_fix    sta ZP_STR
        sty ZP_STR+1
        jsr who_copy
        jmp _time
_user   ldy tmp_a
        ldx tmp_a               ; HIDE, or a caller of another board: listed as waiting
        jsr hid_chk
        bne _wait
        ldy tmp_a
        lda n_in,y
        bne _hnd
        lda #<s_who_on          ; the password has not been given yet: no name
        ldy #>s_who_on
        bne _fix
_hnd    lda tmp_a               ; the handle: bi_handle + port * 17
        asl a
        asl a
        asl a
        asl a
        clc
        adc tmp_a
        clc
        adc #<bi_handle
        sta ZP_STR
        lda #>bi_handle
        adc #0
        sta ZP_STR+1
        jsr who_copy
_time   lda tmp_a               ; the time slot: bi_gstr + 416 + port * 32
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<(bi_gstr+416)
        sta ZP_RG
        lda #>(bi_gstr+416)
        adc #0
        sta ZP_RG+1
        ldx tmp_a
        lda node_state,x
        cmp #2
        bne _none
        jsr hid_chk             ; hidden: no time
        bne _none
        lda tmp_a               ; logon_t + port * 6
        asl a
        sta tmp_b
        asl a
        clc
        adc tmp_b
        clc
        adc #<logon_t
        sta ZP_STR
        lda #>logon_t
        adc #0
        sta ZP_STR+1
        jsr who_copy
        jmp _mod
_none   ldy #0
        lda #0
        sta (ZP_RG),y
_mod    lda tmp_a               ; the module slot: bi_gstr + 576 + port * 32
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<(bi_gstr+576)
        sta ZP_RG
        lda #>(bi_gstr+576)
        adc #0
        sta ZP_RG+1
        ldy #0
        tya
        sta (ZP_RG),y
        ldx tmp_a
        lda node_state,x
        cmp #2
        bne _next
        jsr hid_chk             ; hidden: no module
        bne _next
        lda bstate,x            ; in a PFile or an area: its name instead of "Main"
        cmp #B_PF
        beq _inar
        lda n_area,x
        beq _inmod
_inar   jsr who_area            ; (X = the port) ZP_STR = the name
        lda tmp_a               ; the module slot again (who_area uses ZP_RG)
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<(bi_gstr+576)
        sta ZP_RG
        lda #>(bi_gstr+576)
        adc #0
        sta ZP_RG+1
        ldy #0
_wc     lda (ZP_STR),y
        beq _we
        sta (ZP_RG),y
        iny
        cpy #8
        bcc _wc
_we     lda #0
        sta (ZP_RG),y
        jmp _next
_inmod  lda node_where,x        ; mod_names + where * 8
        asl a
        asl a
        asl a
        clc
        adc #<mod_names
        sta ZP_STR
        lda #>mod_names
        adc #0
        sta ZP_STR+1
        jsr who_copy
_next   ldx tmp_a
        lda node_state,x
        cmp #2
        bne _nx
        jsr hid_chk
        bne _nx
        lda n_muf,x
        beq _nx
        txa                     ; muffled: " (muf)" after the module name, the slot is bi_gstr + 576 + port * 32
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<(bi_gstr+576)
        sta ZP_RG
        lda #>(bi_gstr+576)
        adc #0
        sta ZP_RG+1
        ldy #0
_fe     lda (ZP_RG),y
        beq _ap
        iny
        bne _fe
_ap     ldx #0
_ac     lda s_mufw,x
        sta (ZP_RG),y
        beq _nx
        inx
        iny
        bne _ac
_nx     ldx tmp_a
        inx
        cpx #5
        bcs _end
        jmp _n
_end    jmp fb_run

; --- the banners of WHO: v123-v126 the banner (26 characters at most) of the callers on port 1-4; v100-v103 hold the line end and indent that go before it ---
; The banner is line 2 of LOCAL/USERS/NNN/PROFILE.TXT, read from the disk now: nothing of it stays in RAM. A caller
; who is hidden, not logged on yet, or has none gets an empty variable.
fb_run:
        lda #1
        sta fb_p
_bn     jsr fb_ptr
        ldy #0
        tya
        sta (ZP_RG),y           ; (empty unless the file says otherwise)
        jsr fb_mp
        ldy #0
        tya
        sta (ZP_RG),y
        sta fb_has
        ldx fb_p
        lda node_state,x
        cmp #2
        bne _fn
        jsr hid_chk
        bne _fn
        lda n_in,x
        beq _fn
        lda n_uidx,x
        beq _fn
        jsr fb_read
_fn     inc fb_p
        lda fb_p
        cmp #5
        bcc _bn
        rts
; fb_ptr: ZP_RG = the variable of port fb_p: bi_gstr + 704 + port * 32 (v123 is port 1)
fb_ptr:
        lda fb_p
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<(bi_gstr+704)
        sta ZP_RG
        lda #>(bi_gstr+704)
        adc #0
        sta ZP_RG+1
        rts
; fb_mp: ZP_RG = the marker of port fb_p: v100 + port - 1 (the status variables v100-v103 are filled again before the console shows them)
fb_mp:
        lda fb_p
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<(bi_gstr-32)
        sta ZP_RG
        lda #>(bi_gstr-32)
        adc #0
        sta ZP_RG+1
        rts
; fb_read: A = the account number: its profile into uci_resp, the second line into the port's variable
fb_read:
        ldx #0
_d      sec
        sbc #100
        bcc _d1
        inx
        bcs _d
_d1     adc #100
        pha
        txa
        clc
        adc #'0'
        sta fb_dir+11
        pla
        ldx #0
_d2     sec
        sbc #10
        bcc _d3
        inx
        bcs _d2
_d3     adc #10
        pha
        txa
        clc
        adc #'0'
        sta fb_dir+12
        pla
        clc
        adc #'0'
        sta fb_dir+13
        lda #<fb_dir
        ldy #>fb_dir
        jsr dos_dir
        lda #DA_READ
        ldx #<fb_pf
        ldy #>fb_pf
        jsr dos_open
        bcs _x
        lda #200
        ldx #0
        jsr dos_read            ; (the bytes are in uci_resp)
        ldx #0
_s1     cpx uci_resp_len        ; past the first line (From)
        bcs _cl
        lda uci_resp,x
        inx
        cmp #10
        bne _s1
        cpx uci_resp_len        ; no banner (an empty line): the variable stays empty
        bcs _cl
        lda uci_resp,x
        cmp #13
        beq _cl
        cmp #10
        beq _cl
        jsr fb_ptr              ; the variable: the banner, 26 characters at most (its line end and indent are in the marker)
        lda #1
        sta fb_has
        ldy #0
_cp     cpx uci_resp_len
        bcs _ez
        lda uci_resp,x
        inx
        cmp #13
        beq _ez
        cmp #10
        beq _ez
        sta (ZP_RG),y
        iny
        cpy #26
        bcc _cp
_ez     lda #0
        sta (ZP_RG),y
_cl     jsr dos_close
        lda fb_has              ; a banner: its marker is a line end (CR) and five spaces (the handle's column)
        beq _x
        jsr fb_mp
        ldy #0
        lda #13
        sta (ZP_RG),y
        iny
        lda #' '
        sta (ZP_RG),y
        iny
        sta (ZP_RG),y
        iny
        sta (ZP_RG),y
        iny
        sta (ZP_RG),y
        iny
        sta (ZP_RG),y
        iny
        lda #0
        sta (ZP_RG),y
_x      rts
fb_p    .byte 0
fb_has  .byte 0
fb_dir  .null "PROF/USERS/000"
fb_pf   .null "PROFILE.TXT"

; who_copy: the zero terminated string at (ZP_STR) to (ZP_RG), at most 31 characters
who_copy:
        ldy #0
_l      lda (ZP_STR),y
        beq _e
        sta (ZP_RG),y
        iny
        cpy #31
        bcc _l
_e      lda #0
        sta (ZP_RG),y
        rts
; hp_try: HELP <topic> (SCR_HELP or SCR_MAINMENU with an argument): the first word is the topic (letters and digits, 8 at most). Its file is
; PROF/HELP/<TOPIC>.TXT (the sysop's own) or else SYSTEM/HELP/<TOPIC>.TXT; the text made here is only the
; command {*0 path} that shows it (MCI: the board shows files that way, so Space and Ctrl-S work on it), and the question
; "Want to see more?" is dropped (want = B_UNK: the prompt follows). C=1: no argument, the command list is made as before.
hp_try:
        lda #0
        sta hp_c
        lda which
        sta hp_w
        cmp #SCR_HELP
        beq _is
        cmp #SCR_MAINMENU
        bne _no
_is     lda cmd_arg
        beq _na
        ldy #0
_sk     lda cmd_arg,y
        cmp #' '
        bne _g
        iny
        bne _sk
_g      ldx #0
_w      lda cmd_arg,y
        beq _dn
        cmp #' '
        beq _dn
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
_ok     cpx #8
        bcs _bad
        sta hp_nm,x
        inx
        iny
        bne _w
_dn     txa
        beq _bad
        sta hp_len
_fp     lda #<hp_p1
        ldy #>hp_p1
        jsr hp_find
        bcc _got
        lda #<hp_p2
        ldy #>hp_p2
        jsr hp_find
        bcs _bad
_got    ldy #0                  ; the topic of this node: a hash of its name in n_ask (HELP.OVL finds the row for < and >: h = h * 3 + letter)
        tya
_hh     sta hp_t
        asl a
        adc hp_t
        adc hp_nm,y
        iny
        cpy hp_len
        bcc _hh
        ldx cur
        sta n_ask,x
                                ; MENU_BUF: ^Q * 0 path }
        lda #$11
        sta MENU_BUF
        lda #'*'
        sta MENU_BUF+1
        lda #'0'
        sta MENU_BUF+2
        lda #' '
        sta MENU_BUF+3
        ldy #0
_pc     lda FPATH,y
        beq _pe
        sta MENU_BUF+4,y
        iny
        bne _pc
_pe     lda #'}'
        sta MENU_BUF+4,y
        iny
        lda #0
        sta MENU_BUF+4,y
        jmp _fin
_bad    ldy #0
_bm     lda hp_no,y
        sta MENU_BUF,y
        beq _fin
        iny
        bne _bm
_fin    lda #B_HLP              ; (the help prompt follows, not "Want to see more?": HELP.OVL takes the next topic)
        sta want
        ldx cur                 ; (the line of the help prompt starts empty)
        lda #0
        sta llen,x
        lda #<MENU_BUF
        sta ms_lo
        lda #>MENU_BUF
        sta ms_hi
        ldy #0
_fl     lda MENU_BUF,y
        beq _fd
        iny
        bne _fl
_fd     ldx #0                  ; the prompt "Help: " after the text
_hq     lda hp_pr,x
        sta MENU_BUF,y
        beq _hd
        iny
        inx
        bne _hq
_hd     sty ms_len_lo
        lda #0
        sta ms_len_hi
        clc
        rts
_na     lda cmd_name            ; no argument: ? shows the command lists (all in one), HELP and H the topic MENU
        cmp #'?'
        bne _nq
        lda cmd_name+1
        bne _nq
        lda hp_w                ; (the main commands keep their question: "the global commands?")
        cmp #SCR_HELP
        bne _no
        inc hp_c                ; (it was cleared at the top)
        bne _no
_nq     ldx #4
_cm     lda hp_mn-1,x
        sta hp_nm-1,x
        dex
        bne _cm
        lda #4
        sta hp_len
        jmp _fp
_no     sec
        rts

; hp_find: A/Y = the folder prefix ("PROF/HELP/"): FPATH = prefix + the topic + ".TXT". C=0 if the file can be opened.
hp_find:
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
_p      lda (ZP_STR),y
        beq _n
        sta FPATH,y
        iny
        bne _p
_n      sty hp_sl               ; (the folder is FPATH up to the slash before the name)
        ldx #0
_t      cpx hp_len
        beq _e
        lda hp_nm,x
        sta FPATH,y
        iny
        inx
        bne _t
_e      ldx #0
_x      lda hp_ext,x
        sta FPATH,y
        beq _ch
        iny
        inx
        bne _x
_ch     ldy hp_sl
        dey
        lda #0
        sta FPATH,y             ; (the slash: the folder ends here)
        lda #<FPATH
        ldy #>FPATH
        jsr dos_dir
        php                     ; (no such folder: the file must not be looked for in the folder we were in)
        lda #'/'
        ldy hp_sl
        dey
        sta FPATH,y
        plp
        bcs _r
        iny
        tya
        clc
        adc #<FPATH
        tax
        lda #>FPATH
        adc #0
        tay
        lda #DA_READ
        jsr dos_open
        bcs _r
        jsr dos_close
        clc
_r      rts
hp_nm   .fill 8
hp_mn   .text "MENU"
hp_len  .byte 0
hp_c    .byte 0         ; 1: ? : the global commands and the ways to talk to other callers go on one screen
hp_w    .byte 0
hp_t    .byte 0
hp_sl   .byte 0
hp_p1   .null "PROF/HELP/"
hp_p2   .null "SYSTEM/HELP/"
hp_ext  .null ".TXT"
hp_no   .text $19, "n1No such topic.", 0
hp_pr   .text $19, "n1", $19, "ct", "Help", $19, "cs", ": ", $19, "ci", 0     ; (the look of the main prompt)

; the boot console's report. Counts are in the core: c_scn (module screens of the system), c_pfs (PFiles of the system folder),
; ovr_scr (screens of the board's own), ovr_men (its menu files), c_pfl (its own PFiles), ar_cnt (menu areas)
rp_sys  lda #<s_rov
        ldy #>s_rov
        ldx #pl_n+1             ; (every overlay of the list, and INIT)
        jsr rp_x
        lda c_scn
        clc
        adc c_pfs
        tax
        lda #<s_rmd
        ldy #>s_rmd
        jsr rp_x
        ldx ar_cnt
        lda #<s_rmn
        ldy #>s_rmn
        jsr rp_x
        lda #13
        jmp CHROUT
rp_board
        lda #<s_rch
        ldy #>s_rch
        ldx #0                  ; (no overlay overrides yet)
        jsr rp_x
        ldx ovr_scr
        lda #<s_rmd
        ldy #>s_rmd
        jsr rp_x
        ldx ovr_men
        lda #<s_rmn
        ldy #>s_rmn
        jsr rp_x
        lda #<s_rad
        ldy #>s_rad
        ldx c_pfl
        jsr rp_x
        lda #13
        jmp CHROUT
; rp_x: the text AY, then the number X
rp_x    jsr print_str           ; (print_str and CHROUT keep X)
        lda #0
        jmp LINPRT

; sd_load: the paging tune, SOUNDS/PAGE/PAGE.SEQ of the board, into REU bank 10 (SOUND.OVL plays it); without it a short bell (s_bell, core)
SD_BANK = 10
sd_load ldx #11
_d      lda s_sdd,x
        sta sc_dir,x
        dex
        bpl _d
        lda #11
        sta sc_dlen2
        ldx #8
_n      lda s_sdn,x
        sta sc_name,x
        dex
        bpl _n
        lda #8
        sta sc_nlen
        lda #3                  ; place 3: the board's folder
        sta sc_mods
        lda #0
        jsr scr_dyn
        php
        lda #0
        sta sc_mods
        plp
        bcs _bell
        lda ms_len_hi           ; at most 9000 bytes
        cmp #$24
        bcs _bell
        lda ms_lo
        sta reu_c64
        lda ms_hi
        sta reu_c64+1
        lda ms_len_lo
        sta reu_len
        lda ms_len_hi
        sta reu_len+1
        jmp _st
_bell   lda #<s_bell
        sta reu_c64
        lda #>s_bell
        sta reu_c64+1
        lda #s_bell_end - s_bell
        sta reu_len
        lda #0
        sta reu_len+1
_st     lda #0
        sta reu_off
        sta reu_off+1
        lda #SD_BANK
        sta reu_bank
        lda #RC_STASH
        jmp reu_do
s_sdd   .null "SOUNDS/PAGE"
s_sdn   .null "PAGE.SEQ"

lo_len      .word 0             ; the length of the board's own MODULE.TXT of the module being read (preload)
; --- read the MODULE.TXT of every module at start-up (and for R) ---
preload:
        lda #0
        sta mod
_pl     lda mod
        jsr set_bundle
        lda #0                  ; the sysop's own MODULE.TXT (LOCAL/<module>) first: the sections in it are found before the shipped ones
        sta lo_len
        sta lo_len+1
        lda #10
        sta sc_mods             ; (LOCAL alone)
        jsr scr_dyn
        php
        lda #0
        sta sc_mods
        plp
        bcs _nl
        inc ovr_scr             ; (the board has its own file of this module)
        lda ms_len_lo           ; a line break after it, so the next file starts on a line of its own
        clc
        adc #<TR_BASE
        sta ZP_STR
        lda ms_len_hi
        adc #>TR_BASE
        sta ZP_STR+1
        ldy #0
        lda #$0A
        sta (ZP_STR),y
        lda ms_len_lo
        clc
        adc #1
        sta lo_len
        sta reu_len
        lda ms_len_hi
        adc #0
        sta lo_len+1
        sta reu_len+1
        ldx mod
        jsr bund_reu
        lda #RC_STASH
        jsr reu_do
_nl     lda mod
        jsr set_bundle
        lda JIFFY
        sta t0
        lda #1
        sta sc_mods             ; (the shipped one: SYSTEM alone)
        jsr scr_dyn             ; the bundle into the transient buffer ...
        php
        lda #0
        sta sc_mods
        jsr note_time
        plp
        ldx mod
        bcs _miss
        lda ms_len_lo           ; ... and from there into the REU, after LOCAL.TXT
        sta reu_len
        clc
        adc lo_len
        sta bund_llo,x
        lda ms_len_hi
        sta reu_len+1
        adc lo_len+1
        cmp #>TR_LEN    ; LOCAL + SYSTEM longer than the screen buffer: what does not fit is not used (it is
        bcc _fit                    ; the end of the shipped file, which a LOCAL copy of it hides anyway)
        lda #<TR_LEN
        sta bund_llo,x
        lda #>TR_LEN
_fit    sta bund_lhi,x
        inc c_scn
        lda #1
        sta bund_ok,x
        jsr bund_reu
        lda reu_off
        clc
        adc lo_len
        sta reu_off
        lda reu_off+1
        adc lo_len+1
        sta reu_off+1
        lda #RC_STASH
        jsr reu_do
        jmp _nx
_miss   lda #0
        sta bund_ok,x
_nx     inc mod
        lda mod
        cmp #MOD_COUNT
        bcc _pl
        rts

        .enc "pet"              ; console text: the mixed case character set (as in board.asm)
        .cdef " @", $20
        .cdef "az", $41
        .cdef "AZ", $C1
s_rov   .null "  Overlays "
s_rmd   .null " Modules "
s_rmn   .null " Menus "
s_rch   .null "  Changed Overlays "
s_rad   .null 13, "  Added   Modules "
        .enc "none"
