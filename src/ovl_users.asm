; ovl_users.asm - the sysop's user tools, an overlay (see overlay.md). Entry: ul_list
;
; ul_list: one page of the user list for the ULIST screen: ten users per page, the page number is the
; command's argument (UL, UL 2). Lines go into the string variables v108-v117, "Page p of q" into v118.
; Reads only the user table in the REU, never a file.

        .enc "none"
OVL_BASE = $E000
UL_PAGE  = 10
UL_SLOT0 = bi_gstr + 8 * 32     ; v108
UR_NAME  = 2                    ; as in users.asm
UR_LEVEL = 1
UR_CALLS = 58
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ov_main

ov_main lda ovl_op
        cmp #2
        beq ea_show
        cmp #3
        bne ul_list
        jmp ea_apply2
ul_list
        lda #0                  ; the page: the argument, 1 when there is none
        sta ul_pg
        ldx #0
_a      lda cmd_arg,x
        sec
        sbc #'0'
        cmp #10
        bcs _pd
        sta ul_t
        lda ul_pg
        asl a
        sta ul_pg2
        asl a
        asl a
        clc
        adc ul_pg2
        adc ul_t
        sta ul_pg
        inx
        cpx #3
        bcc _a
_pd     lda ur_n                ; pages = (users + 9) / 10
        clc
        adc #UL_PAGE-1
        bcc _d0
        lda #255
_d0     ldy #0
_dv     cmp #UL_PAGE
        bcc _dd
        sbc #UL_PAGE
        iny
        bne _dv
_dd     sty ul_pages
        lda ul_pg
        beq _one
        cmp ul_pages
        bcc _ok
        beq _ok
        lda ul_pages
        bne _ok
_one    lda #1
_ok     sta ul_pg
        ; first user of the page: (page-1)*10 + 1
        lda #0
        sta ul_u
        ldx ul_pg
_m      dex
        beq _fl
        lda ul_u
        clc
        adc #UL_PAGE
        sta ul_u
        jmp _m
_fl     lda #<UL_SLOT0
        sta ZP_RG
        lda #>UL_SLOT0
        sta ZP_RG+1
        lda #UL_PAGE
        sta ul_k
_line   inc ul_u
        ldy #0
        lda ul_u
        beq _blank              ; (255 users are the most: wrapped)
        cmp ur_n
        beq _have
        bcs _blank
_have   jsr ur_get
        ; number, right aligned in 3
        lda ul_u
        ldx #0
        jsr ul_dec
        ldx #2
_n3     lda ul_d,x
        sta ul_ln-2,x
        inx
        cpx #5
        bcc _n3
        lda #' '
        sta ul_ln+3
        ldx #0                  ; handle, 16 wide
_h      lda ur_rec+UR_NAME,x
        beq _hp
        sta ul_ln+4,x
        inx
        cpx #16
        bcc _h
_hp     cpx #16
        bcs _lv
        lda #' '
        sta ul_ln+4,x
        inx
        bne _hp
_lv     lda #' '
        sta ul_ln+20
        lda ur_rec+UR_LEVEL     ; 0-3, or ? for an old record with another value (it passes every check: set it with EA)
        cmp #4
        bcc _lvd
        lda #'?'-'0'
_lvd    clc
        adc #'0'
        sta ul_ln+21
        lda #' '
        sta ul_ln+22
        lda ur_rec+UR_CALLS
        ldx ur_rec+UR_CALLS+1
        jsr ul_dec
        ldx #0
_c      lda ul_d,x
        sta ul_ln+23,x
        inx
        cpx #5
        bcc _c
        lda #0
        sta ul_ln+28
        jmp _put
_blank  lda #0
        sta ul_ln
_put    ldy #0
_cp     lda ul_ln,y
        sta (ZP_RG),y
        beq _nx
        iny
        cpy #31
        bcc _cp
_nx     lda ZP_RG
        clc
        adc #32
        sta ZP_RG
        bcc _nc
        inc ZP_RG+1
_nc     dec ul_k
        bne _line
        ; the footer v118: "Page p of q"
        ldy #0
_f1     lda ul_pt,y
        sta (ZP_RG),y
        iny
        cpy #5
        bcc _f1
        sty ul_y
        lda ul_pg
        ldx #0
        jsr ul_dec
        ldy ul_y
        jsr ul_cat
        ldx #0
_f2     lda ul_of,x
        sta (ZP_RG),y
        iny
        inx
        cpx #4
        bcc _f2
        sty ul_y
        lda ul_pages
        ldx #0
        jsr ul_dec
        ldy ul_y
        jsr ul_cat
        lda #0
        sta (ZP_RG),y
        clc
        rts

; ul_cat: ul_d without its leading spaces onto (ZP_RG),y
ul_cat  ldx #0
_s      lda ul_d,x
        cmp #' '
        bne _w
        inx
        cpx #4
        bcc _s
_w      lda ul_d,x
        sta (ZP_RG),y
        iny
        inx
        cpx #5
        bcc _w
        rts

; ul_dec: A = low, X = high -> ul_d, five characters, leading spaces
ul_dec  sta ul_lo
        stx ul_hi
        ldx #0
_dg     lda #'0'
        sta ul_d,x
_sub    lda ul_lo
        sec
        sbc ul_tl,x
        tay
        lda ul_hi
        sbc ul_th,x
        bcc _nx2
        sta ul_hi
        sty ul_lo
        inc ul_d,x
        bne _sub
_nx2    inx
        cpx #4
        bcc _dg
        lda ul_lo
        clc
        adc #'0'
        sta ul_d+4
        ldx #0                  ; leading zeros -> spaces (not the last digit)
_z      lda ul_d,x
        cmp #'0'
        bne _zd
        lda #' '
        sta ul_d,x
        inx
        cpx #4
        bcc _z
_zd     rts

ul_tl   .byte <10000, <1000, <100, <10
ul_th   .byte >10000, >1000, >100, >10
ul_pt   .text "Page "
ul_of   .text " of "
ul_pg   .byte 0
ul_pg2  .byte 0
ul_pages .byte 0
ul_t    .byte 0
ul_y    .byte 0
ul_u    .byte 0
ul_k    .byte 0
ul_lo   .byte 0
ul_hi   .byte 0
ul_d    .fill 6, 0
ul_ln   .fill 32, 0

; ---- EA n: edit account n. ea_show names it (v108 name, v109 level) or leaves a message in v108 (ea_res=1) ----
ea_show
        lda #0                  ; the number: cmd_arg, decimal
        sta ul_u
        ldx #0
_d      lda cmd_arg,x
        sec
        sbc #'0'
        cmp #10
        bcs _dd
        sta ul_t
        lda ul_u
        asl a
        sta ul_pg2
        asl a
        asl a
        clc
        adc ul_pg2
        adc ul_t
        sta ul_u
        inx
        cpx #3
        bcc _d
_dd     lda ul_u
        beq _no
        cmp ur_n
        beq _ok
        bcs _no
_ok     cmp n_uidx
        bne _o2
_self   lda #<ea_ms
        ldy #>ea_ms
        jmp ea_msg
_o2     ldx cur
        cmp n_uidx,x
        beq _self
        sta ea_num
        jsr ur_get
        lda #<(bi_gstr + 8 * 32)    ; v108: the name
        sta ZP_RG
        lda #>(bi_gstr + 8 * 32)
        sta ZP_RG+1
        ldy #0
_n      lda ur_rec+UR_NAME,y
        sta (ZP_RG),y
        beq _nd
        iny
        cpy #16
        bcc _n
        lda #0
        sta (ZP_RG),y
_nd     lda ur_rec+UR_LEVEL     ; v109: the level, one digit (? for an old value above 3)
        cmp #4
        bcc _lv9
        lda #'?'-'0'
_lv9    clc
        adc #'0'
        sta bi_gstr + 9 * 32
        lda #0
        sta bi_gstr + 9 * 32 + 1
        sta ea_res
        clc
        rts
_no     lda #<ea_mn
        ldy #>ea_mn
ea_msg  sta ZP_STR
        sty ZP_STR+1
        ldy #0
_m      lda (ZP_STR),y
        sta bi_gstr + 8 * 32,y
        beq _md
        iny
        bne _m
_md     lda #1
        sta ea_res
        clc
        rts

; ea_apply2: the typed line (first character) is the new level of account ea_num
ea_apply2
        jsr lb_base
        tax
        lda lbuf,x
        sec
        sbc #'0'
        cmp #4
        bcc _lv
        lda #<ea_ml
        ldy #>ea_ml
        jmp ea_msg
_lv     sta ul_t
        lda ea_num
        jsr ur_get
        lda ul_t                ; the whole byte is the level (this also clears an old value above 3)
        sta ur_rec+UR_LEVEL
        lda ea_num
        jsr ur_put
        lda ea_num
        jsr ur_save_rec
        ldy #0                  ; "Name: level n"
_c      lda ur_rec+UR_NAME,y
        beq _e
        sta bi_gstr + 8 * 32,y
        iny
        cpy #16
        bcc _c
_e      lda #':'
        sta bi_gstr + 8 * 32,y
        iny
        lda #' '
        sta bi_gstr + 8 * 32,y
        iny
        ldx #0
_w      lda ea_lv,x
        sta bi_gstr + 8 * 32,y
        iny
        inx
        cpx #6
        bcc _w
        lda ul_t
        clc
        adc #'0'
        sta bi_gstr + 8 * 32,y
        iny
        lda #0
        sta bi_gstr + 8 * 32,y
        sta ea_res
        inc ea_res
        clc
        rts

ea_mn   .null "No such account."
ea_ms   .null "Not your own account."
ea_ml   .null "The level must be 0 to 3."
ea_lv   .text "level "
