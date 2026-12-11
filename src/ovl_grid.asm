; ovl_grid.asm - GRID.OVL: the command grid of the main menu, made from the command tables (see docs/main-menu-plan.md)
;
; The MAIN screen (the art) has ended and the caller is at the main menu: this overlay shows the commands the caller's level
; reaches, in the order of MAIN.MEN and then GLOBAL.MEN, four to a line (two on a 40 column screen), then hands over to MAIL.OVL
; op 13 (the new mail notice and the prompt). A command is listed when its module has a section ZG<name> (MAIN's MODULE.TXT
; for the commands of MAIN.MEN, GLOBAL's for GLOBAL.MEN) of the form "key|label|": the key as the caller types it and a label.
; The label of a command that enters an area (action area) is the title of the area's entry (ITEM 0 item NAME Title: the title
; of the prompt too); a command whose action is "screen UNDERCON" is shown grey. Nothing is listed when there is no section.

        .enc "none"
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp gr_entry

gr_entry:
        jsr gr_main
        lda #OVL_MAIL           ; the new mail notice, then the prompt
        sta ov_chain
        lda #13
        sta ov_chain+1
        clc                     ; (C=1 would say the overlay is missing)
        rts

gr_main:
        ldx cur
        lda ncols,x
        ldx #15                 ; the label field: 15 characters, the key 3 and a space: a cell is 19 (two spaces start the line)
        ldy #4                  ; cells to a line
        cmp #60
        bcs _w
        ldy #2
_w      stx gr_lw
        sty gr_per
        jsr cmd_mset            ; cmd_menu is the table of this caller's area (the main menu here)
        lda #<MENU_BUF
        sta gr_o
        lda #>MENU_BUF
        sta gr_o+1
        lda #0
        sta gr_cell
        sta gr_pass
        lda #$19                ; a new line above the table
        jsr gr_put
        lda #'n'
        jsr gr_put
        lda #'1'
        jsr gr_put
_ps     ldx gr_pass
        lda gr_scr,x
        sta which
        jsr tb_fetch            ; the bundle of that screen's module (MAIN's, then GLOBAL's)
        bcs _pn
        lda ms_lo
        sta gr_bl
        lda ms_hi
        sta gr_bh
        lda ms_len_lo
        sta gr_bnl
        lda ms_len_hi
        sta gr_bnh
        ldx gr_pass
        beq _t0
        lda cmd_glob
        ldy cmd_glob+1
        jmp _ts
_t0     lda cmd_menu
        ldy cmd_menu+1
_ts     sta gr_t0
        sta gr_t
        sty gr_t0+1
        sty gr_t+1
        tya
        beq _pn                 ; no table
        jsr gr_walk
_pn     inc gr_pass
        lda gr_pass
        cmp #2
        bcc _ps
        lda gr_cell             ; a line that was not filled ends
        beq _nf
        lda #$19
        jsr gr_put
        lda #'n'
        jsr gr_put
        lda #'1'
        jsr gr_put
_nf     lda gr_o
        cmp #<MENU_BUF+3
        bne _sh
        lda gr_o+1
        cmp #>MENU_BUF+3
        beq _no                 ; nothing listed (the new line only)
_sh     lda #$19                ; the text ends with the MCI command q1: every mode off
        jsr gr_put
        lda #'q'
        jsr gr_put
        lda #'1'
        jsr gr_put
        lda #<MENU_BUF
        sta ms_lo
        lda #>MENU_BUF
        sta ms_hi
        lda gr_o
        sec
        sbc #<MENU_BUF
        sta ms_len_lo
        lda gr_o+1
        sbc #>MENU_BUF
        sta ms_len_hi
        lda #SCR_MAIN
        sta which
        ldx cur
        lda bstate,x
        sta want
        lda #1
        sta fromb
        lda #0
        sta raw                 ; (the art of MAIN went out untouched: this text is for the interpreter)
        jsr begin_screen
        jmp run_sync
_no     rts

; gr_walk: the records of the table at gr_t, for the pass's bundle
gr_walk:
_rec    lda gr_t
        sta ZP_STR
        lda gr_t+1
        sta ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        beq _end
        sta gr_rl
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
        sta gr_act
        ldy #3
        lda (ZP_STR),y
        cmp #9                  ; (a section name is 10 characters at most, with Z and G)
        bcs _next
        sta gr_nl
        lda #'Z'
        sta sc_name
        lda #'G'
        sta sc_name+1
        ldx #0
_cn     cpx gr_nl
        beq _nd
        txa
        clc
        adc #4
        tay
        lda (ZP_STR),y
        sta sc_name+2,x
        inx
        bne _cn
_nd     lda gr_nl
        clc
        adc #2
        sta sc_nlen
        lda gr_bl
        sta ms_lo
        lda gr_bh
        sta ms_hi
        lda gr_bnl
        sta ms_len_lo
        lda gr_bnh
        sta ms_len_hi
        jsr sect_find
        bcs _next
        jsr gr_cell_out
_next   lda gr_t
        clc
        adc gr_rl
        sta gr_t
        bcc _rec
        inc gr_t+1
        jmp _rec
_end    rts

; gr_cell_out: the section "key|label|" at ms_ for the command at ZP_STR (action gr_act, name length gr_nl)
gr_cell_out:
        lda ms_lo
        sta ZP_HOST
        lda ms_hi
        sta ZP_HOST+1
        lda ms_len_lo
        sta gr_sn
        ldy #0                  ; the bars: the key ends at the first, the label at the second
_b1     cpy gr_sn
        bcs _bad
        lda (ZP_HOST),y
        cmp #'|'
        beq _f1
        iny
        bne _b1
_bad    rts
_f1     sty gr_kl               ; the key: 0 .. gr_kl-1
        iny
        sty gr_ls               ; the label starts here
_b2     cpy gr_sn
        bcs _f2
        lda (ZP_HOST),y
        cmp #'|'
        beq _f2
        iny
        bne _b2
_f2     tya
        sec
        sbc gr_ls
        sta gr_ll
        lda ZP_HOST             ; the label's pointer: the section's, unless the area's entry has a title
        clc
        adc gr_ls
        sta gr_lp
        lda ZP_HOST+1
        adc #0
        sta gr_lp+1
        lda gr_act
        cmp #CA_AREA
        bne _gc
        jsr gr_title
_gc     lda #'a'                ; bright green key, bright cyan label
        sta gr_kc
        lda #'e'
        sta gr_tc
        lda gr_act
        cmp #CA_SCREEN
        bne _em
        ldy gr_nl               ; the operand: UNDERCON is a command that is not built yet: grey
        iny
        iny
        iny
        iny
        ldx #0
_uc     lda (ZP_STR),y
        cmp gr_uc,x
        bne _em
        iny
        inx
        cpx #9
        bcc _uc
        lda #'8'
        sta gr_kc
        sta gr_tc
_em     lda gr_cell             ; a line starts with two spaces
        bne _ni
        lda #' '
        jsr gr_put
        lda #' '
        jsr gr_put
_ni     lda #$19
        jsr gr_put
        lda #'c'
        jsr gr_put
        lda gr_kc
        jsr gr_put
        lda gr_kl               ; the key (at the start of the section: ZP_HOST), 3 wide

        sta gr_cl
        lda #3
        sta gr_cw
        jsr gr_text
        lda #$19
        jsr gr_put
        lda #'c'
        jsr gr_put
        lda gr_tc
        jsr gr_put
        lda gr_lp
        sta ZP_HOST
        lda gr_lp+1
        sta ZP_HOST+1
        lda gr_ll
        sta gr_cl
        lda gr_lw
        sta gr_cw
        jsr gr_text
        inc gr_cell
        lda gr_cell
        cmp gr_per
        bcs _fl
        lda #' '                ; (the last cell of a line has no space after it: the line would wrap)
        jmp gr_put
_fl     lda #$19                ; a full line
        jsr gr_put
        lda #'n'
        jsr gr_put
        lda #'1'
        jsr gr_put
        lda #0
        sta gr_cell
        rts

; gr_text: gr_cl characters from ZP_HOST, cut or padded with spaces to gr_cw
gr_text:
        ldx #0
_l      cpx gr_cw
        bcs _x
        cpx gr_cl
        bcs _p
        txa
        tay
        lda (ZP_HOST),y
        bne _o
_p      lda #' '
_o      jsr gr_put
        inx
        jmp _l
_x      rts

; gr_title: the area command at ZP_STR (operand = the area's name) has an entry in the same table: ITEM 0 item NAME Title.
; Found: gr_lp/gr_ll = the Title. (ZP_CT is the output pointer ZP_RG: nothing is put while it is used.)
gr_title:
        lda gr_t0
        sta ZP_CT
        lda gr_t0+1
        sta ZP_CT+1
_rc     ldy #0
        lda (ZP_CT),y
        beq _no
        sta gr_x
        ldy #2
        lda (ZP_CT),y
        cmp #CA_ITEM | CA_AREA
        bne _nx
        ldy #3
        lda (ZP_CT),y
        clc
        adc #4
        tay                     ; Y = the start of the item's operand
        sty gr_iy
        lda gr_nl
        clc
        adc #4
        sta gr_ay               ; and of this command's
        ldx #0
_cm     ldy gr_iy
        lda (ZP_CT),y
        sta gr_c1
        ldy gr_ay
        lda (ZP_STR),y
        cmp gr_c1
        bne _ne
        cmp #0
        beq _ne                 ; (both ended: an item without a title)
        inc gr_iy
        inc gr_ay
        jmp _cm
_ne     cmp #0                  ; this command's name ended and the item's word ended with a space: the same area
        bne _nx
        lda gr_c1
        cmp #' '
        bne _nx
_sp     inc gr_iy
        ldy gr_iy
        lda (ZP_CT),y
        cmp #' '
        beq _sp
        sty gr_iy
        ldx #0                  ; its length
_ln     lda (ZP_CT),y
        beq _lg
        inx
        iny
        bne _ln
_lg     stx gr_ll
        lda ZP_CT               ; the pointer: the record + gr_iy
        clc
        adc gr_iy
        sta gr_lp
        lda ZP_CT+1
        adc #0
        sta gr_lp+1
_no     rts
_nx     lda ZP_CT
        clc
        adc gr_x
        sta ZP_CT
        bcc _rc
        inc ZP_CT+1
        jmp _rc

; gr_put: A = a byte at the output
gr_put: pha
        lda gr_o
        sta ZP_RG
        lda gr_o+1
        sta ZP_RG+1
        ldy #0
        pla
        sta (ZP_RG),y
        inc gr_o
        bne _x
        inc gr_o+1
_x      rts

gr_scr  .byte SCR_MAINMENU, SCR_HELP
gr_uc   .null "UNDERCON"
gr_lw   .byte 0
gr_per  .byte 0
gr_cell .byte 0
gr_pass .byte 0
gr_o    .word 0
gr_bl   .byte 0
gr_bh   .byte 0
gr_bnl  .byte 0
gr_bnh  .byte 0
gr_t    .word 0
gr_t0   .word 0
gr_rl   .byte 0
gr_act  .byte 0
gr_nl   .byte 0
gr_sn   .byte 0
gr_kl   .byte 0
gr_ls   .byte 0
gr_ll   .byte 0
gr_lp   .word 0
gr_kc   .byte 0
gr_tc   .byte 0
gr_cl   .byte 0
gr_cw   .byte 0
gr_x    .byte 0
gr_iy   .byte 0
gr_ay   .byte 0
gr_c1   .byte 0
