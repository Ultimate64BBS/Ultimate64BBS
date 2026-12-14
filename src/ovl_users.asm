; ovl_users.asm - the sysop's user tools, an overlay (see overlay.md). Entry: ul_list
;
; ul_list: one page of the user list for the ULIST screen: twenty users per page, the page number is the
; command's argument (UL 2); UL alone shows the next page (n_ulp keeps the last one, after the last page: page 1).
; Lines go into the string variables v107-v126, the page and the page count into the numbers v90 and v91.
; Reads only the user table in the REU, never a file.

        .enc "none"
        .include "states.asm"
OVL_BASE = $E000
UL_PAGE  = 20
UL_SLOT0 = bi_gstr + 7 * 32     ; v107
UR_NAME  = 2                    ; as in users.asm
UR_LEVEL = 1
UR_CALLS = 58
UR_FLAGS = 0
UF_DELETED = 4                  ; an account the sysop deleted: its record stays, so numbers never move
V108     = bi_gstr + 8 * 32
V109     = bi_gstr + 9 * 32
V110     = bi_gstr + 10 * 32
V111     = bi_gstr + 11 * 32
V117     = bi_gstr + 17 * 32
V119     = bi_gstr + 19 * 32
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ov_entry

ov_entry
        lda #>(ov_clc-1)        ; the ops end with rts into the core (ov_clc: clc, "carry set means overlay missing"; the ops may leave any carry): no return address
        pha                     ; inside this window, so that an op can hand over to another overlay (GRID.OVL) and the board never returns into this one
        lda #<(ov_clc-1)
        pha
ov_main lda ovl_op
        cmp #2
        bne _o3
        jmp ea_show             ; EA n: parse the number
_o3     cmp #3
        bne _o4
        jmp ea_apply2           ; the new level
_o4     cmp #4
        bne _o5
        jmp ea_rename           ; the new handle
_o5     cmp #5
        bne _o6
        jmp ea_delchk           ; D: may this account be deleted?
_o6     cmp #6
        bne _o7
        jmp ea_delete           ; the delete was confirmed
_o7     cmp #7
        bne _o8
        jmp ea_fill             ; show the table again
_o8     cmp #8
        bne _o9
        jmp g_choose            ; the field typed at "Field:"
_o9     cmp #9
        bne _o10
        jmp g_apply             ; the level typed
_o10    cmp #10
        bne _o11
        jmp g_rename            ; the handle typed
_o11    cmp #11
        bne _o12
        jmp g_delyes            ; Delete? answered Y
_o12    cmp #12
        bne _o14
        jmp g_setpw             ; the new password typed
_o14    cmp #14
        bne ul_list
        jmp ul_keyop            ; a key at the end of a list page
; ul_keyop (op 14): cmd_arg = a key typed after a page of the user list (single keys). The result is in ea_res:
;   0 nothing   1 a message in v108   2 a page (cmd_arg is > or <)   3 leave the list   4 one user's details are in v108-v111
; A number is typed with digits (kept in n_ulk, echoed) and Enter shows that user; Enter alone is the next page.
ul_keyop
        lda #0
        sta ea_res
        ldx cur
        lda cmd_arg
        sec
        sbc #'0'
        cmp #10
        bcs _nd
        sta ul_t                ; n = n * 10 + digit, 255 at most
        lda n_ulk,x
        cmp #26
        bcs _k0
        asl a
        sta ul_pg2
        asl a
        asl a
        clc
        adc ul_pg2
        bcs _k0
        adc ul_t
        bcs _k0
        sta n_ulk,x
        lda cmd_arg             ; (the digit shows as it is typed)
        jmp ul_pc
_k0     rts
_nd     lda cmd_arg
        cmp #$0D
        bne _nb
        lda n_ulk,x
        bne _hn
        lda ur_n                ; no number typed: the next page, or leave from the last one
        ldy n_ulp,x             ; (the users left after this page: none, then it is the last)
_ls     sec
        sbc #UL_PAGE
        bcc _lst
        beq _lst
        dey
        bne _ls
        beq _nx
_lst    jmp _q
_hn
        pha
        lda #0
        sta n_ulk,x
        pla
        beq _k0
        cmp ur_n
        beq _ok
        bcs _k0                 ; there is no such account: the typed number is dropped
_ok     sta ea_num
        sta n_ea,x
        jsr ea_fill             ; v108 handle, v109 level, v110 number (a deleted account: ea_res 1, the message)
        lda ea_res
        bne _k0
        lda ur_rec+UR_CALLS     ; v111: the calls
        ldx ur_rec+UR_CALLS+1
        jsr ul_dec
        lda #<V111
        sta ZP_RG
        lda #>V111
        sta ZP_RG+1
        ldy #0
        jsr ul_cat
        lda #0
        sta (ZP_RG),y
        lda #4
        sta ea_res
        rts
_nb     cmp #$08                ; Backspace: the last digit goes
        beq _bs
        cmp #$7F
        beq _bs
        cmp #$14
        bne _np
_bs     lda n_ulk,x
        beq _k0
        ldy #0
_dv     cmp #10
        bcc _dd
        sbc #10
        iny
        bne _dv
_dd     tya
        sta n_ulk,x
        lda nterm,x
        cmp #TERM_PET
        bne _asc
        lda #$14
        jmp ul_pc
_asc    lda #8
        jsr ul_pc
        lda #' '
        jsr ul_pc
        lda #8
        jmp ul_pc
_np     pha                     ; a page key, or leave
        lda #0
        sta n_ulk,x
        pla
        cmp #'>'
        beq _nx
        cmp #'.'
        beq _nx
        cmp #' '
        beq _nx
        cmp #'<'
        beq _pv
        cmp #','
        beq _pv
        cmp #'Q'
        beq _q
        cmp #'q'
        beq _q
        cmp #$1B
        beq _q
        rts
_nx     lda #'>'
        .byte $2C
_pv     lda #'<'
        sta cmd_arg
        lda #2
        .byte $2C
_q      lda #3
        sta ea_res
        rts

; ul_pc: A = a character to the caller of this node
ul_pc   ldx cur
        jmp node_putc

ul_list
        lda #0                  ; the page: the argument, 1 when there is none
        sta ul_pg
        sta ul_dir
        lda cmd_arg             ; < (typed at the list's prompt): the page before
        cmp #'<'
        bne _nodir
        inc ul_dir
_nodir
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
        bne _chk
        ldx cur                 ; no page typed: the one after (or before) the last shown
        lda n_ulp,x
        ldy ul_dir
        bne _prv
        clc
        adc #1
        cmp ul_pages
        bcc _nxp
        beq _nxp
        lda #1
        bne _nxp
_prv    sec
        sbc #1
        bne _nxp
        lda ul_pages            ; before the first: the last
_nxp    sta ul_pg
_chk    lda ul_pg
        beq _one
        cmp ul_pages
        bcc _ok
        beq _ok
        lda ul_pages
        bne _ok
_one    lda #1
_ok     sta ul_pg
        ldx cur
        sta n_ulp,x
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
        lda ur_rec+UR_FLAGS     ; a deleted account is listed as such
        and #UF_DELETED
        beq _live
        ldx #9
_dl     lda ul_dels,x
        sta ur_rec+UR_NAME,x
        dex
        bpl _dl
_live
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
        sta ul_ln+4
        sta ul_ln+20
        ; the row goes into its slot in three zero-terminated parts, so the text can colour each: v130-v149 the number
        ; (offset 0), v150-v169 the handle (offset 5), v170-v189 level and calls (offset 22), 20 rows each (mci.asm)
_put    ldx #2
_pp     lda pt_len,x
        sta ul_t
        lda pt_src,x
        sta ul_y
        ldy pt_dst,x
_cp     stx ul_u2
        ldx ul_y
        lda ul_ln,x
        inc ul_y
        ldx ul_u2
        sta (ZP_RG),y
        iny
        dec ul_t
        bne _cp
        lda #0
        sta (ZP_RG),y
        dex
        bpl _pp
_nx     lda ZP_RG
        clc
        adc #32
        sta ZP_RG
        bcc _nc
        inc ZP_RG+1
_nc     dec ul_k
        bne _line
        lda ul_pg               ; the footer shows the numbers v90 and v91
        sta bi_gnum
        lda #0
        sta bi_gnum+1
        sta bi_gnum+3
        lda ul_pages
        sta bi_gnum+2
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
ul_dels .null "(deleted)"
ul_pg   .byte 0
ul_dir  .byte 0
ul_pg2  .byte 0
ul_pages .byte 0
ul_t    .byte 0
ul_y    .byte 0
ul_u    .byte 0
ul_k    .byte 0
ul_lo   .byte 0
ul_hi   .byte 0
ul_d    .fill 6, 0
pt_src  .byte 0, 4, 20
pt_dst  .byte 0, 5, 22
pt_len  .byte 4, 16, 8
ul_u2   .byte 0
ul_ln  .fill 32, 0

; ---- EA n: edit account n (the table of fields: 1 handle, 2 level, D delete) -------------------------------------
; Every op leaves its result in the core variables: ea_res = 1 means a message is in v108, else the op worked.

; ea_show (op 2): the number of the account is cmd_arg
ea_show
        lda #0
        sta ul_u
        lda cmd_arg             ; a letter: the handle (else the number)
        sec
        sbc #'0'
        cmp #10
        bcc _num
        ldx #0
_hc     lda cmd_arg,x
        sta ur_name,x
        beq _hf
        inx
        cpx #16
        bcc _hc
        lda #0
        sta ur_name,x
_hf     jsr ur_find
        bcs _no
        lda ur_idx
        sta ul_u
        bne _dd
_num    ldx #0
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
_ok     sta ea_num              ; (his own account too: the handle and the password may change; not the level, nor delete)
        jmp ea_fill
_no     lda #<ea_mn
        ldy #>ea_mn
        jmp ea_msg

; ea_fill (op 7): v108 handle, v109 level, v110 number, v111 empty, for account ea_num
ea_fill lda ea_num
        jsr ur_get
        lda ur_rec+UR_FLAGS
        and #UF_DELETED
        beq _live
        lda ur_rec+UR_NAME      ; a deleted account still shows (D on it frees its names for good); one whose names are gone does not
        bne _live
        lda #<ea_md
        ldy #>ea_md
        jmp ea_msg
_live   lda #<V108
        sta ZP_RG
        lda #>V108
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
        sta V109
        lda #0
        sta V109+1
        sta V111                ; (the core puts its note there)
        sta V119                ; (the green note: v119 still holds the WHO list's module of port 2, "Main")
        lda ea_num              ; v110: the number
        ldx #0
        jsr ul_dec
        lda #<V110
        sta ZP_RG
        lda #>V110
        sta ZP_RG+1
        ldy #0
        jsr ul_cat
        lda #0
        sta (ZP_RG),y
        sta ea_res
        clc
        rts

; ea_msg: A/Y = the name of a section of GLOBAL's MODULE.TXT (plain text, one line): its words are the note (v108). A section that
; is missing shows its name. ea_msgok: the same, but good news: it is shown in green
ea_msg  sta ZP_STR
        sty ZP_STR+1
        ldy #0
_c      lda (ZP_STR),y
        sta sc_name,y
        sta V108,y
        beq _e
        iny
        bne _c
_e      sty sc_nlen
        lda which
        pha
        lda #SCR_DENIED
        sta which
        jsr tb_fetch
        bcs _x
        jsr sect_find
        bcs _x
        lda ms_lo
        sta ZP_STR
        lda ms_hi
        sta ZP_STR+1
        ldx #0
        ldy #0
_t      cpy ms_len_lo
        bcs _d
        lda (ZP_STR),y
        iny
        cmp #$20                ; (only the characters: a colour is the table's)
        bcc _t
        cmp #$7F
        bcs _t
        sta V108,x
        inx
        cpx #30
        bcc _t
_d      lda #0
        sta V108,x
_x      pla
        sta which
        lda #1
        sta ea_res
        clc
        rts
ea_msgok
        jsr ea_msg
        ldx #31                 ; a 1 in front of the words: the table shows the note in green (g_after)
_sh     lda V108-1,x
        sta V108,x
        dex
        bne _sh
        lda #1
        sta V108
        lda #0
        sta V108+31
        rts

; ea_apply2 (op 3): the typed line (first character) is the new level of account ea_num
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
        cmp #1
        bne _n1
        lda #<ea_m1             ; account 1 is the sysop: its level never changes
        ldy #>ea_m1
        jmp ea_msg
_n1     lda ea_num
        jsr ur_get
        lda ul_t                ; the whole byte is the level (this also clears an old value above 3)
        sta ur_rec+UR_LEVEL
        jsr ea_store
        lda #<ea_dl
        ldy #>ea_dl
        jmp ea_msgok

; ea_store: ur_rec is account ea_num: into the table and the file
ea_store
        lda ea_num
        jsr ur_put
        lda ea_num
        jmp ur_save_rec

; ea_rename (op 4): the typed line is the new handle of account ea_num (the rules of a new user's name)
ea_rename
        ldx cur
        lda llen,x
        cmp #3
        bcs _l3
        lda #<ea_mshort
        ldy #>ea_mshort
        jmp ea_msg
_l3     jsr norm_name           ; first letter a capital
        jsr is_new
        bcs _bad
        jsr all_digits          ; a number is how a handle is not told from an account number
        bcs _bad
        jsr ur_from_lbuf
        lda #<es_sysop          ; Sysop is nobody's handle
        ldx #>es_sysop
        ldy #6
        jsr ur_cmp
        bcc _tk
        lda #0                  ; (deleted accounts keep their names too)
        sta ur_dmask
        jsr ur_find
        php
        lda #UF_DELETED
        sta ur_dmask
        plp
        bcs _free
        lda ur_idx
        cmp ea_num
        beq _free               ; the same account (a change of capitals)
_tk
        lda #<ea_mtaken
        ldy #>ea_mtaken
        jmp ea_msg
_free   lda ea_num
        jsr ur_get
        ldy #0
_c      lda ur_name,y
        sta ur_rec+UR_NAME,y
        beq _p
        iny
        cpy #16
        bcc _c
        bcs _done
_p      iny                     ; the rest of the 16 bytes zero
        cpy #16
        bcs _done
        lda #0
        sta ur_rec+UR_NAME,y
        beq _p
_done   jsr ea_store
        ldx cur
        lda n_uidx,x
        cmp ea_num
        bne _oth
        jsr copy_handle         ; his own handle: shown with the new name at once (ur_name is it)
_oth    lda #0                  ; no note: the table shows the new handle
        sta ea_res
        rts
_bad    lda #<ea_mbad
        ldy #>ea_mbad
        jmp ea_msg

; ea_delchk (op 5): D was chosen. Not an account that is on now, not a sysop (lower the level first).
; Otherwise v108 is its handle for the question.
ea_delchk
        ldx #0
_on     lda node_state,x
        cmp #2
        bne _nx
        lda n_uidx,x
        cmp ea_num
        beq _online
_nx     inx
        cpx #5
        bcc _on
        lda ea_num
        jsr ur_get
        lda ur_rec+UR_LEVEL
        cmp #3
        bcc _ok
        lda #<ea_msys
        ldy #>ea_msys
        jmp ea_msg
_online lda #<ea_mon
        ldy #>ea_mon
        jmp ea_msg
_ok     ldy #0
_h      lda ur_rec+UR_NAME,y
        sta V108,y
        beq _hd
        iny
        cpy #16
        bcc _h
        lda #0
        sta V108,y
_hd     lda ur_rec+UR_FLAGS     ; a deleted account: deleting it again frees its names (the question says so)
        and #UF_DELETED
        beq _hz
        ldx #0
_ap     lda s_hard,x
        sta V108,y
        inx
        iny
        cmp #0
        bne _ap
_hz     lda #0
        sta ea_res
        clc
        rts

; ea_delete (op 6): the delete was confirmed: the record stays, flagged, at level 0; the files of the account are deleted
ea_delete
        lda ea_num
        jsr ur_get
        lda ur_rec+UR_FLAGS
        and #UF_DELETED
        beq _soft
        lda #0                  ; the second delete: the handle and the username are cleared, the number stays a hole
        ldy #15
_hc     sta ur_rec+UR_NAME,y
        dey
        bpl _hc
        lda ea_num
        sta reu_off+1
        lda #UR_UN
        sta reu_off
        lda #<ea_zero
        sta reu_c64
        lda #>ea_zero
        sta reu_c64+1
        lda #RB_USERS
        sta reu_bank
        lda #UR_UNLEN
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_STASH
        jsr reu_do
        jsr ea_store
        lda #<ea_mhard
        ldy #>ea_mhard
        jmp ea_msgok
_soft   lda ea_num
        jsr ud_wipe
        lda ea_num
        jsr ur_get
        lda ur_rec+UR_FLAGS
        ora #UF_DELETED
        sta ur_rec+UR_FLAGS
        lda #0
        sta ur_rec+UR_LEVEL
        jsr ea_store
        lda #<ea_mdel
        ldy #>ea_mdel
        jmp ea_msgok

; ud_wipe: A = the account: its mail (the messages, NEXT, PTR), PROFILE.TXT and SECQ.SEQ in LOCAL/USERS/NNN are deleted, then
; the folders MAIL and NNN if they are empty now. Whatever is not there is skipped: an error is never a reason to stop.
ud_wipe ldx #0
_a      sec
        sbc #100
        bcc _b
        inx
        bcs _a
_b      adc #100
        pha
        txa
        clc
        adc #'0'
        sta ud_dir+11
        pla
        ldx #0
_c      sec
        sbc #10
        bcc _d
        inx
        bcs _c
_d      adc #10
        pha
        txa
        clc
        adc #'0'
        sta ud_dir+12
        pla
        clc
        adc #'0'
        sta ud_dir+13
        ldx #0                  ; the mail folder: every file in it
_p      lda ud_dir,x
        sta PF_SCRATCH,x
        beq _l
        inx
        bne _p
_l      ldx #0
        jsr pa_files
        bcs _top
        lda #<TR_BASE
        sta ud_np
        lda #>TR_BASE
        sta ud_np+1
_n      lda ud_np
        sta ZP_CT
        lda ud_np+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        beq _top                ; the end of the list
_s      iny                     ; to the end of this name
        lda (ZP_CT),y
        bne _s
        iny
        tya
        clc
        adc ud_np
        sta ud_np
        bcc _f
        inc ud_np+1
_f      lda ZP_CT               ; the name is deleted
        sta ZP_STR
        lda ZP_CT+1
        sta ZP_STR+1
        jsr ud_del
        jmp _n
_top    lda #0                  ; the folder of the account
        sta ud_dir+14
        lda #<ud_dir
        ldy #>ud_dir
        jsr pf_cd
        lda #<ud_pf
        ldy #>ud_pf
        jsr ud_dn
        lda #<ud_sf
        ldy #>ud_sf
        jsr ud_dn
        lda #<ud_ml
        ldy #>ud_ml
        jsr ud_dn               ; (the empty mail folder)
        lda #<ud_usr
        ldy #>ud_usr
        jsr pf_cd
        lda #<(ud_dir+11)
        ldy #>(ud_dir+11)
        jsr ud_dn               ; (the empty folder of the account)
        lda #'/'
        sta ud_dir+14
        rts
ud_dn   sta ZP_STR
        sty ZP_STR+1
ud_del  lda #1
        sta dos_hdr
        lda #9
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jmp dos_send
ud_dir  .null "PROF/USERS/000/MAIL"
ud_usr  .null "PROF/USERS"
es_sysop .null "Sysop"
ud_pf   .null "PROFILE.TXT"
ud_sf   .null "SECQ.SEQ"
ud_ml   .null "MAIL"
ud_np   .word 0

ea_mn    .null "ENNOACC"
ea_m1    .null "ENLVL1"
ea_ml    .null "ENLVL03"
ea_md    .null "ENDELD"
ea_dl    .null "ENLVLOK"
ea_mdel  .null "ENDELOK"
ea_mhard .null "ENHARDOK"
s_hard   .null " (frees its names)"
ea_zero  .fill UR_UNLEN, 0
ea_mshort .null "ENSHORT3"
ea_mtaken .null "ENTAKEN"
ea_mbad  .null "ENBAD"
ea_msys  .null "ENSYS"
ea_mon   .null "ENONLINE"

; --- the EA glue: what the core did between the ops above, now here ---
; g_after: an op has finished. Its message (v108, when ea_res is 1) is kept as the note, the table is made again
; and shown with the note above the "Field:" prompt.
g_after
        lda ea_res
        beq _nonote
        ldx #31
_cp     lda V108,x
        sta ea_note,x
        dex
        bpl _cp
        bmi _go
_nonote lda #0
        sta ea_note
_go     ldx cur
        lda n_ea,x
        sta ea_num
        jsr ea_fill
        lda ea_res
        beq _ok
        jmp ea_show_msg
_ok     ldx #31
_c2     lda ea_note,x
        sta V111,x
        dex
        bpl _c2
        lda V111                ; a note ends with a blank line (the table's text follows it at once)
        beq _nn
_fe     inx
        lda V111,x
        bne _fe
        jsr _nl
        cpx #26                 ; (a long note: the line end only)
        bcs _nn
        jsr _nl
_nn     lda #0                  ; (v119 is also the WHO list's module of port 2: a stale "Main" must not show as the green note)
        sta V119
        lda V111                ; a note that starts with a 1 is good news: it is shown in green (v119)
        cmp #1
        bne _gt
        ldx #0
_mv     lda V111+1,x
        sta V119,x
        beq _mz
        inx
        bne _mv
_mz     lda #0
        sta V111
_gt     jmp ea_table
_nl     lda #13                 ; (a variable's text is not MCI: a plain line end)
        sta V111,x
        lda #10
        sta V111+1,x
        lda #0
        sta V111+2,x
        inx
        inx
        rts

; g_choose: the item typed at the table: 1 handle, 2 real name, 3 from, 4 email, then in EA 5 level, 6 password, D delete; in EU 5 the
; security question, 6 its answer; 7 the banner in both; 8 the password (EU); empty leaves
g_choose
        ldx cur
        lda llen,x
        bne _t0
        lda #4                  ; (empty: the table is left: GRID.OVL op 4, the grid again when EP says Always, then the prompt)
        ldx #OVL_GRID
        jmp ov_run
_t0     lda n_ea,x
        ora n_eum,x
        bne _t
        jsr lb_base             ; EA alone asked for the handle or number: it is the line
        tax
        ldy #0
_wc     lda lbuf,x
        sta cmd_arg,y
        beq _wd
        inx
        iny
        cpy #16
        bcc _wc
        lda #0
        sta cmd_arg,y
_wd     jsr ea_show
        lda ea_res
        beq _wo
        jmp ea_show_msg
_wo     ldx cur
        lda ea_num
        sta n_ea,x
        lda #0
        sta n_eum,x
        sta ea_note
        jmp ea_table
_t      jsr lb_base
        tax
        lda lbuf,x
        ldx cur
        ldy n_eum,x
        beq _ea4                ; EU: 1 handle and 2 username (read only), 3 from, 4 banner, 5 question, 6 answer, 7 password
        sec
        sbc #'1'
        cmp #7
        bcs _bad
        tay
        lda eu_keys,y
        bne _eak
_ea4    cmp #'7'                ; EA: 4 is the banner (7 is nothing any more)
        beq _bad
        cmp #'4'
        bne _eak
        lda #'7'
_eak    cmp #'1'
        bne _n1x
        ldx cur
        ldy n_eum,x
        bne _bad                ; (the caller's own table: the handle is read only)
        beq _f1
_n1x    cmp #'2'
        bcc _bad
        cmp #'5'
        bcc _map                ; 2-4: the profile fields 3, 1, 4 (real name, from, email)
        cmp #'8'
        bcc _l8
        beq _p8
        bcs _ed
_l8     cmp #'7'
        beq _bn                 ; 7: the banner, in both tables
        ldx cur
        ldy n_eum,x
        bne _lq                 ; the caller's own table (EU): 5 the security question, 6 the answer (one dialog)
        cmp #'5'                ; EA: 5 the level, 6 the password
        beq _f2
        bne _f3
_p8     ldx cur                 ; 8: the password (EU only: the PW dialog, current one first)
        ldy n_eum,x
        beq _bad
        jmp pw_start
_bn     lda #2                  ; (the banner: profile field 2)
        jmp eu_edit
_map    sec
        sbc #'2'
        tay
        lda gf_map,y
        cmp #4                  ; (no email any more)
        beq _bad
        cmp #3                  ; the username: the sysop's (EA) alone
        bne _me
        ldx cur
        ldy n_eum,x
        bne _bad
        lda #3
_me     jmp eu_edit
_ed     ldx cur                 ; D deletes (EA only)
        ldy n_eum,x
        bne _bad
        and #$5F
        cmp #'D'
        beq _fd
        bne _bad
_lq     ldx cur
        lda #14                 ; (REG.OVL: the question, then the answer twice, then the table again)
        sta n_ask,x
        lda #SCR_NEWUSER
        sta msg_which
        lda #<gs_sq
        ldy #>gs_sq
        jsr msg_say             ; (the question he has is shown after the colon: v117)
        jsr om_base
        tax
        ldy #0
_qp     lda V117,y              ; and waits in the line to be edited
        beq _qd
        sta omsg,x
        inx
        iny
        cpy #32
        bcc _qp
_qd     ldx cur
        tya
        sta llen,x
        lda #B_RQ
        sta bstate,x
        rts
_bad    jmp g_after             ; anything else: the table is shown again, without a note
gf_map  .byte 3, 1, 4, 2
eu_keys .byte '1', '2', '3', '7', '5', '6', '8'
_f1     ldx cur
        lda #B_EAN
        sta n_ean,x
        lda n_ea,x              ; the handle as it is now: in the line (to edit) and in v108 (shown after the prompt)
        jsr ur_get
        jsr lb_base
        tax
        ldy #0
_hp     lda ur_rec+UR_NAME,y
        sta lbuf,x
        sta bi_gstr + 8 * 32,y
        beq _hd
        inx
        iny
        cpy #16
        bcc _hp
        lda #0
        sta lbuf,x
        sta bi_gstr + 8 * 32,y
_hd     ldx cur
        tya
        sta llen,x
        lda #SCR_EANAME
        ldx #B_EAS
        jmp start_screen
_f2     ldx cur
        lda #B_EAL
        sta n_ean,x
        lda n_ea,x              ; the level as it is now: in the line (to edit) and in v108 (shown after the prompt)
        jsr ur_get
        lda #0
        sta bi_gstr + 8 * 32
        sta bi_gstr + 8 * 32 + 1
        tay                     ; Y = the length of the line
        lda ur_rec+UR_LEVEL
        cmp #4
        bcs _lv                 ; (an old value above 3: the line starts empty)
        adc #'0'
        sta bi_gstr + 8 * 32
        pha
        jsr lb_base
        tax
        pla
        sta lbuf,x
        ldy #1
_lv     ldx cur
        tya
        sta llen,x
        lda #SCR_EALVL
        ldx #B_EAS
        jmp start_screen
_f3     ldx cur
        lda #0
        sta n_ask,x
        lda #B_EAP
        sta n_ean,x
        lda #SCR_PWNEW
        ldx #B_EAS
        jmp start_screen
_fd     ldx cur
        lda n_ea,x
        sta ea_num
        jsr ea_delchk           ; may it be deleted?
        lda ea_res
        bne _no
        ldx cur
        lda #2                  ; the y/N question is the delete
        sta n_ask,x
        lda #SCR_EADEL
        ldx #B_SURES
        jmp start_screen
_no     jmp g_after
gs_sq      .null "SQASKU"
gf_slot .byte 12, 13, 14, 15    ; the string variable of field 1-4 (from, banner, real name, email): v112-v115 (banner goes on in v116)
gs_eu   .null "EUASK1"
eu_f    .byte 0
eu_s    .byte 0

; eu_edit: A = the profile field (1 from, 2 banner, 3 real name, 4 email) of the account in n_ea (EU: his own, EA: the one being
; edited): the line is shown after its label and waits in the typing line, to be edited in place. Empty removes it.
; (v112-v116 hold the lines of the table that was just shown.)
eu_edit
        pha
        ldx cur
        lda n_ea,x
        sta n_eup,x
        lda #1
        sta n_eaf,x
        pla
        sta n_ea,x
        sta eu_f
        ora #'0'
        sta gs_eu+5
        lda #<gs_eu
        ldy #>gs_eu
        jsr msg_say             ; (EUASK1-4: the label, a colon and the line: v112-v115)
        ldy eu_f
        lda gf_slot-1,y
        pha
        lsr a
        lsr a
        lsr a
        clc
        adc #>bi_gstr
        sta ZP_RG+1
        pla
        asl a
        asl a
        asl a
        asl a
        asl a
        sta ZP_RG
        jsr om_base
        sta eu_s
        tax
        ldy #0
_c1     lda (ZP_RG),y
        beq _c2
        sta omsg,x
        inx
        iny
        cpy #31
        bcc _c1
_c2     lda eu_f
        cmp #2
        bne _cd
        ldy #0                  ; the banner goes on in v116
_c3     lda bi_gstr + 16 * 32,y
        beq _cd
        sta omsg,x
        inx
        iny
        cpy #16
        bcc _c3
_cd     txa
        sec
        sbc eu_s
        ldx cur
        sta llen,x
        lda #B_EUB
        sta bstate,x
        clc                     ; (the caller takes a set carry for a failed overlay)
        rts
msg_flush  rts
MSG_DEF = SCR_DENIED        ; the messages are sections of the GLOBAL module
        .include "msg.inc"

; g_delyes: "Delete <handle>?" was answered Y: the account is flagged
g_delyes
        ldx cur
        lda #0
        sta n_ask,x
        lda n_ea,x
        sta ea_num
        lda #<ea_yes            ; the answer is shown on its own line, then the note in green (v119)
        ldy #>ea_yes
        jsr node_puts
        jsr dc_nl
        jsr ea_delete
        ldx #0
_g      lda V108+1,x
        sta V119,x
        beq _gd
        inx
        cpx #31
        bcc _g
_gd     lda #0
        sta V108
        jmp ea_show_msg
ea_yes  .null "Yes"

; g_apply: the new level is typed: empty keeps the level
g_apply
        ldx cur
        lda llen,x
        bne _go
        lda #0
        sta ea_res
        jmp g_after
_go     lda n_ea,x
        sta ea_num
        jsr ea_apply2
        jmp g_after

; g_rename: the new handle is typed: empty keeps it
g_rename
        ldx cur
        lda llen,x
        bne _go
        lda #0
        sta ea_res
        jmp g_after
_go     lda n_ea,x
        sta ea_num
        jsr ea_rename
        jmp g_after

; g_setpw: the new password of the account being edited
g_setpw
        ldx cur
        lda llen,x
        cmp #1
        bne _n1
        jsr lb_base             ; a single minus: a blank password (the account then logs on with Enter alone)
        tax
        lda lbuf,x
        cmp #'-'
        bne _n1
        lda #0
        sta ur_pw
        beq _set
_n1     ldx cur
        lda llen,x
        cmp #4
        bcs _ok
        lda #0
        sta n_ask,x
        lda #<s_pwshort
        ldy #>s_pwshort
        jsr ea_msg
        jmp g_after
_ok     jsr pw_from_lbuf
        ldx cur
        lda n_ask,x
        cmp #21                 ; the second time: the same as the first?
        beq _chk
        jsr lb_base             ; the first time: it waits in rg_pw and is asked again
        tax
        ldy #0
_k      lda ur_pw,y
        sta rg_pw,x
        inx
        iny
        cpy #17
        bcc _k
        ldx cur
        lda #21
        sta n_ask,x
        lda #B_EAP
        sta n_ean,x
        lda #SCR_PWAGAIN
        ldx #B_EAS
        jmp start_screen
_chk    jsr lb_base
        tax
        ldy #0
_c      lda ur_pw,y
        cmp rg_pw,x
        bne _diff
        inx
        iny
        cpy #17
        bcc _c
_set    jsr g_wipe
        ldx cur
        lda #0
        sta n_ask,x
        lda n_ea,x
        sta ur_idx
        jsr ur_setpw
        bcs _gone
        lda #<s_pwdone
        ldy #>s_pwdone
        jsr ea_msgok
        jmp g_after
_gone   lda #<ea_md
        ldy #>ea_md
        jsr ea_msg
        jmp g_after
_diff   jsr g_wipe
        ldx cur
        lda #0
        sta n_ask,x
        lda #<s_pwdiff
        ldy #>s_pwdiff
        jsr ea_msg
        jmp g_after

; g_wipe: the first password typed is gone from memory
g_wipe  jsr lb_base
        tax
        ldy #17
        lda #0
_w      sta rg_pw,x
        inx
        dey
        bne _w
        rts

; (these words were in the core)
s_pwshort   .null "ENPWSHORT"
s_pwdone    .null "ENPWDONE"
s_pwdiff    .null "ENPWDIFF"
