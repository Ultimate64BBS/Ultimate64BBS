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
UR_MENU = 62            ; user record byte: EP item 3, bit 0 set = the classic labels (letters), clear = numbers
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp gr_entry

gr_entry:
        lda ovl_op
        cmp #2
        bne _g1
        jmp gr_unk              ; op 2: an unknown command at the main menu: a number?
_g1     jsr gr_main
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
        sta gr_mode
        sta gr_k
        jsr gr_style            ; numbered or classic labels for the main block (EP item 3)
_ps     jsr gr_head             ; its heading, a section ZGHMAIN / ZGHGLOB of the MAIN module
        jsr gr_load             ; this pass's bundle and table
        bcs _pn
        ldx gr_pass             ; (only the main block is numbered)
        beq _nm
        ldx #0
        beq _sn
_nm     ldx gr_style_n
_sn     stx gr_num
        jsr gr_walk
        jsr gr_eol              ; (a line that was not filled ends: the next block starts on a new line)
_pn     inc gr_pass
        lda gr_pass
        cmp #2
        bcc _ps
_nf     lda gr_o
        cmp #<MENU_BUF
        bne _sh
        lda gr_o+1
        cmp #>MENU_BUF
        beq _no                 ; nothing listed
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

; gr_load: the bundle of pass gr_pass's module and its command table. C=1: none
gr_load:
        ldx gr_pass
        lda gr_scr,x
        sta which
        jsr tb_fetch            ; the bundle of that screen's module (MAIN's, then GLOBAL's)
        bcs _n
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
        beq _n                  ; no table
        clc
        rts
_n      sec
        rts

; gr_style: gr_style_n = 1 when the caller wants numbers (EP item 3, user record byte UR_MENU, bit 0 set = classic); no account: numbers
gr_style:
        lda #1
        sta gr_style_n
        ldx cur
        lda n_uidx,x
        beq _r
        jsr ur_get
        lda ur_rec+UR_MENU
        and #1
        eor #1
        sta gr_style_n
_r      rts

; gr_eol: a line that was not filled ends
gr_eol:
        lda gr_cell
        beq _r
        lda #$19
        jsr gr_put
        lda #'n'
        jsr gr_put
        lda #'1'
        jsr gr_put
        lda #0
        sta gr_cell
_r      rts

; gr_head: the heading of this block: the section ZGHMAIN (pass 0) or ZGHGLOB, if the module has one, goes out as it is
gr_head:
        lda #SCR_MAINMENU       ; (MAIN's bundle: GLOBAL's file is full; gr_load reads the next one over it)
        sta which
        jsr tb_fetch
        bcs _r
        lda #'Z'
        sta sc_name
        lda #'G'
        sta sc_name+1
        lda #'H'
        sta sc_name+2
        ldx gr_pass
        ldy #0
_c      lda gr_hn,x
        sta sc_name+3,y
        inx
        inx
        iny
        cpy #4
        bcc _c
        lda #7
        sta sc_nlen
        jsr sect_find           ; (the bundle is at ms_lo.. as tb_fetch left it)
        bcs _r
        lda ms_lo
        sta ZP_HOST
        lda ms_hi
        sta ZP_HOST+1
        lda ms_len_lo
        sta gr_sn
        ldy #0
_o      cpy gr_sn
        bcs _r
        lda (ZP_HOST),y
        sty gr_hy
        jsr gr_put
        ldy gr_hy
        iny
        bne _o
_r      rts
gr_hn   .text "MGALIONB"        ; the letters of MAIN and GLOB, every other one: pass 0 reads 0,2,4,6 and pass 1 1,3,5,7

; gr_unk: op 2. An unknown command at the main menu (the unknown screen was about to be shown): when it is a number and the caller
; has the numbered labels, it is the n-th command of the main block of the grid: its key goes into cmd_line and the command
; line is run again (the way the core's do_command does it; this overlay's return address is dropped first). Anything else: the
; unknown command screen.
gr_unk:
        lda #0
        sta gr_hit
        sta gr_n
        ldx cur
        lda n_area,x
        bne _ar                 ; (in an area the numbers are its own)
        ldy #0
_dg     lda cmd_line,y
        beq _dn
        sec
        sbc #'0'
        cmp #10
        bcs _miss
        sta gr_x
        cpy #2
        bcs _miss               ; (three digits are no menu number)
        lda gr_n
        asl a
        asl a
        clc
        adc gr_n
        asl a
        clc
        adc gr_x
        sta gr_n
        iny
        bne _dg
_dn     lda gr_n
        beq _miss
        jsr gr_style
        lda gr_style_n
        beq _miss
        jsr cmd_mset
        lda #0
        sta gr_pass
        sta gr_k
        lda #1
        sta gr_mode             ; find, do not write
        jsr gr_load
        bcs _miss
        jsr gr_walk
        lda gr_hit
        beq _miss
        pla                     ; (the return address into ov_run: the command's own end returns to whoever called do_command)
        pla
        lda #0
        sta ovl_op
        ldy gr_hit
        jmp dc_run
_ar     ldy #0                  ; in an area a number that is not an entry of its list says so, the same words as AT 3 of two
_ad     lda cmd_line,y
        beq _ae
        sec
        sbc #'0'
        cmp #10
        bcs _miss
        iny
        bne _ad
_ae     cpy #0
        beq _miss
        lda #<m_noit
        ldy #>m_noit
        jsr put_ae
        lda #0
        sta bi_gstr + 19 * 32
        jsr ea_show_msg
        clc
        rts
m_noit  .null "AENOITEM"
_miss   lda #SCR_UNK
        ldx #B_UNK
        jsr start_screen
        clc
        rts

; gr_find: (find mode) the section of a command of the main block is at ZP_HOST, its key ends at gr_kl: the n-th one has its key copied
gr_find:
        lda gr_hit
        bne _r
        inc gr_k
        lda gr_k
        cmp gr_n
        bne _r
        ldy #0
_c      cpy gr_kl
        beq _d
        lda (ZP_HOST),y
        sta cmd_line,y
        iny
        bne _c
_d      lda #0
        sta cmd_line,y
        sty gr_hit
_r      rts

; gr_mknum: gr_k (1-99) as text for gr_text: ZP_HOST = gr_nbuf, gr_cl = its length
gr_mknum:
        lda #<gr_nbuf
        sta ZP_HOST
        lda #>gr_nbuf
        sta ZP_HOST+1
        lda gr_k
        ldx #'0'
_t      cmp #10
        bcc _o
        sbc #10
        inx
        bne _t
_o      clc
        adc #'0'
        sta gr_nbuf+1
        cpx #'0'
        beq _1
        stx gr_nbuf
        lda #2
        bne _s
_1      lda gr_nbuf+1
        sta gr_nbuf
        lda #1
_s      sta gr_cl
        rts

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
        lda gr_mode
        beq _dr
        jmp gr_find
_dr     iny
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
        lda gr_num              ; the numbered block: the number of the cell
        beq _kk
        inc gr_k
        jsr gr_mknum
_kk     lda #3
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
gr_mode .byte 0
gr_k    .byte 0
gr_num  .byte 0
gr_n    .byte 0
gr_hit  .byte 0
gr_hy   .byte 0
gr_style_n .byte 0
gr_nbuf .byte 0,0,0
