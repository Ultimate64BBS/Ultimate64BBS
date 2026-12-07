; ovl_bedit.asm - F3: the editor of one board and the relay screens (an overlay, see overlay.md and profiles-plan.md)
;
; ovl_op 0: the editor of board bd_sel (the table is in the core: bd_tab). The board's own settings are the keys of its BBS.CFG:
;           NAME, RELAY (Y/N), VIA (M = the menu, O = own ports), TPORT, SPORT, COLOR. The list name, the folder and the active flag are
;           the registration (BOARDS.CFG, written by BOARDS.OVL on its S). The editor works on a copy: S keeps it, Q drops it.
; (the host's IP-Relay screen is in BOARDS.OVL)
; Keys: <- and RUN/STOP are Q everywhere.

        .enc "none"
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp be_entry

be_entry
        lda ovl_op
        cmp #2
        bne _ed
        jmp bd_add              ; ovl_op 2: a new board (name and folder)
_ed     lda #0
        sta e_new
        jmp editor

; ---------------------------------------------------------------- the board editor
editor  lda #0
        sta ed_done
        sta mn_cur
        jsr e_load
_show   lda #16
        sta ei_col
        lda #$0E
        jsr CHROUT
        lda #$93
        jsr CHROUT
        jsr e_draw
        lda #<ed_rows
        ldy #>ed_rows
        ldx #8
        jsr mn_set
        lda e_auto              ; a new board: the folder is typed first, the system folder is already there
        beq _key
        lda #0
        sta e_auto
        beq _k2
_key    jsr mn_key
        cmp #'q'
        beq _back
        cmp #'2'
        beq _k2
        cmp #'3'
        beq _k3
        cmp #'4'
        beq _k4
        cmp #'5'
        beq _k5
        cmp #'a'
        beq _ka
        cmp #'d'
        beq _kd
        cmp #'r'
        beq _kr
        bne _key
_back   lda #$93
        jsr CHROUT
        clc
        rts
_sf     lda e_new               ; a new board whose folder has a BBS.CFG: its name, color and relay settings are taken over
        beq _sa
        lda #<e_rec
        ldy #>e_rec
        jsr bd_nm               ; the name from the folder's name (when there is no BBS.CFG name)
        jsr e_fill
_sa     jsr e_save              ; every change is written at once
        jmp _show
_k2     ldx #40                 ; the folder: it must be there, or it is made (when the owner says so)
_o      lda e_rec+BD_PATH,x
        sta cf_buf,x
        dex
        bpl _o
        lda #<(e_rec+BD_PATH)
        sta ZP_PTR
        lda #>(e_rec+BD_PATH)
        sta ZP_PTR+1
        lda #40
        ldx #0
        jsr ed_edit
        bcc _show
        lda e_rec+BD_PATH
        cmp #'/'
        bne _fr
        lda #<(e_rec+BD_PATH)
        ldy #>(e_rec+BD_PATH)
        jsr bd_chk              ; not the system folder, not a board's folder, not inside or around one (core)
        bcs _in
        jsr dos_cd
        bcc _sf
        jsr e_bot
        lda #<s_mcr
        ldy #>s_mcr
        jsr cf_ps
_cy     jsr ed_key
        cmp #'y'
        beq _cm
        cmp #'n'
        bne _cy
_fr     ldx #40                 ; not made: the old folder stays
_r2     lda cf_buf,x
        sta e_rec+BD_PATH,x
        dex
        bpl _r2
        jmp _show
_cm     lda #<(e_rec+BD_PATH)
        sta ZP_STR
        lda #>(e_rec+BD_PATH)
        sta ZP_STR+1
        jsr bd_mkdir
        lda #<(e_rec+BD_PATH)
        ldy #>(e_rec+BD_PATH)
        jsr dos_cd
        bcc _sf
        lda #<s_mwr
        ldy #>s_mwr
_pw     jsr cf_ps
        jsr wait_key
        jmp _fr
_in     jsr e_bot
        lda #<s_min
        ldy #>s_min
        bne _pw
_k3     lda #<e_name
        sta ZP_PTR
        lda #>e_name
        sta ZP_PTR+1
        lda #24
        bne _e0
_k5     lda #<e_col
        sta ZP_PTR
        lda #>e_col
        sta ZP_PTR+1
        lda #2                  ; a C64 color number, 0-15
        ldx #1
        bne _e1
_e0     ldx #0
_e1     jsr ed_edit
        bcc _show
        bcs _sa
_k4     jsr relay_screen
        lda #4                  ; the bar comes back to the IP-Relay row
        sta mn_cur
        jmp _show
_ka     lda mn_typed            ; active on and off (Y and N too)
        beq _kb
        and #$DF
        cmp #'Y'
        beq _ky
        cmp #'N'
        beq _kn
        jmp _show
_ky     lda #1
        bne _kt
_kn     lda #0
        beq _kt
_kb     lda e_rec+BD_FLG
        and #1
        eor #1
_kt     cmp #0                  ; on only when the BBS name and the color are set
        beq _kw
        lda e_name
        beq _kf
        lda e_col
        beq _kf
        lda #1
_kw     sta e_tmp
        lda e_rec+BD_FLG
        and #$FE
        ora e_tmp
        sta e_rec+BD_FLG
        jmp _sa
_kf     lda #<s_mfill
        ldy #>s_mfill
        jsr cf_ps
        jsr wait_key
        jmp _show
_kd     lda bd_sel              ; the default board (it can be off too)
        sta bd_def
        inc bd_dirty
        jmp _show
_kr     lda e_new               ; on a new board this row adds it: all fields must be filled
        beq _kq
        lda e_rec+BD_PATH
        cmp #'/'
        bne _kn2
        lda #<(e_rec+BD_PATH)
        ldy #>(e_rec+BD_PATH)
        jsr bd_chk              ; (the folder starts as the system folder and a slash: it has to be completed)
        bcs _ki
        lda e_name
        beq _kn2
        lda e_col
        beq _kn2
        inc e_acc
        jmp _back
_ki     jsr e_bot
        lda #<s_min
        ldy #>s_min
        bne _kp
_kn2    lda #<s_mfill
        ldy #>s_mfill
_kp     jsr cf_ps
        jsr wait_key
        jmp _show
_kq     jsr e_bot
        lda #<s_rask            ; remove: the default can go too (the next board is the default then)
        ldy #>s_rask
        jsr cf_ps
_ry     jsr ed_key
        cmp #'y'
        beq _rd
        cmp #'n'
        bne _ry
        jmp _show
_rd     lda bd_sel
        jsr bd_remove
        inc bd_dirty
        jmp _back

; bd_remove: A = index: the later records move up
bd_remove
        sta bd_x
        cmp bd_def
        bcs _nd
        dec bd_def              ; the default was after it: its index moves with it
_nd     dec bd_n
_m      lda bd_x
        cmp bd_n
        bcs _z
        jsr bd_ptr
        clc
        lda ZP_PTR
        adc #BD_REC
        sta ZP_STR
        lda ZP_PTR+1
        adc #0
        sta ZP_STR+1
        ldy #0
_b      lda (ZP_STR),y
        sta (ZP_PTR),y
        iny
        cpy #BD_REC
        bcc _b
        inc bd_x
        jmp _m
_z      lda bd_def              ; (the default went: the board after it takes over, the last one's successor is the first)
        cmp bd_n
        bcc _zr
        lda #0
        sta bd_def
_zr     rts

; e_load: the board's record and its BBS.CFG into the editor
e_load  lda bd_sel
        jsr bd_ptr
        ldy #BD_REC-1
_c      lda (ZP_PTR),y
        sta e_rec,y
        dey
        bpl _c
        lda #0
        sta e_tp
        sta e_sp
        sta e_col
        lda #'Y'
        sta e_rel
        lda #'M'
        sta e_via
        lda #<(e_rec+BD_PATH)
        ldy #>(e_rec+BD_PATH)
        jsr dos_cd              ; the board's folder (it may not exist yet: a new board)
        bcs e_fx
e_fill  lda #<n_pcfg
        ldy #>n_pcfg
        jsr kv_load
        bcs e_fx                  ; no BBS.CFG there: the fields stay as they are
        #getk k_name, e_name, 24
        #getk k_rel, e_rel, 1
        #getk k_via, e_via, 1
        #getk k_tp, e_tp, 5
        #getk k_sp, e_sp, 5
        #getk k_col, e_col, 8
e_fx    rts

getk    .macro
        lda #<\1
        sta ZP_STR
        lda #>\1
        sta ZP_STR+1
        lda #<\2
        sta ZP_PTR
        lda #>\2
        sta ZP_PTR+1
        lda #\3
        sta kv_m
        jsr kv_get
.endm

; e_save: the registration into the table, the board's keys into its BBS.CFG. C=1: could not write
e_save  ldy #BD_REC-1
        lda bd_sel
        jsr bd_ptr
_c      lda e_rec,y
        sta (ZP_PTR),y
        dey
        bpl _c
        inc bd_dirty
        lda e_rec+BD_FLG
        and #2
        bne _ok                 ; a new board: its folder is made when the list is saved; its keys can wait
        lda #<(e_rec+BD_PATH)
        ldy #>(e_rec+BD_PATH)
        jsr dos_cd
        bcs _bad
        lda #<n_pcfg
        ldy #>n_pcfg
        jsr kv_load
        ldx #0
_k      lda sk_lo,x
        sta ZP_STR
        lda sk_hi,x
        sta ZP_STR+1
        lda sv_lo,x
        sta ZP_PTR
        lda sv_hi,x
        sta ZP_PTR+1
        stx kv_x
        jsr kv_set
        bcs _bad
        ldx kv_x
        inx
        cpx #6
        bcc _k
        lda #<n_pcfg
        ldy #>n_pcfg
        jsr cf_wr
        bcs _bad
        jsr e_run               ; the running board: its name now
_ok     clc
        rts
_bad    lda #<s_mwr
        ldy #>s_mwr
        jsr cf_ps
        jsr wait_key
        sec
        rts

; e_run: when this is the board that runs now, its new name is the board's name from now on
e_run   ldx #0
_c      lda e_rec+BD_PATH,x
        cmp dos_prof,x
        bne _x
        cmp #0
        beq _y
        inx
        cpx #41
        bcc _c
_y      ldx #0
_n      lda e_name,x
        sta cf_name,x
        beq _x
        inx
        cpx #24
        bcc _n
_x      rts

ed_rows .byte 2, '2'|$80, 3, '3'|$80, 4, '5'|$80, 5, 'd', 6, '4', 7, 'a'|$80, 11, 'r', 14, 'q'     ; the rows of the editor
rl_rows .byte 3, 'e'|$80, 4, 'v', 5, 't'|$80, 6, 'h'|$80, 9, 'q'
s_back   .text 13, 13, "                 ", $9B, $12, " BACK ", $92, 0
; bd_add: ask for a name and a folder, append the board (inactive, new)
bd_add  lda bd_n                ; a new board: an empty record, then the editor (the same screen as for the others)
        jsr bd_ptr
        ldy #BD_REC-1
        lda #0
_z      sta (ZP_PTR),y
        dey
        bpl _z
        ldy #BD_FLG
        lda #2                  ; new, not active (the owner turns it on)
        sta (ZP_PTR),y
        lda bd_n
        sta bd_sel
        inc bd_n
        ldy #BD_PATH            ; the folder starts as the system folder and a slash
        ldx #0
_sy     lda dos_root,x
        beq _sz
        sta (ZP_PTR),y
        iny
        inx
        cpx #36
        bcc _sy
_sz     lda #'/'
        sta (ZP_PTR),y
        lda #1
        sta e_new
        sta e_auto
        lda #0
        sta e_acc
        jsr editor
        lda e_acc               ; kept only when ADD was chosen (the editor checks that every field is filled)
        beq _drop
        lda e_rec+BD_FLG
        and #1
        sta e_rec+BD_FLG        ; (made now: not new any more)
        jsr e_save              ; the list entry and the board's own file
        clc
        rts
_drop   dec bd_n
        clc
        rts

; bd_chk: A/Y = a folder typed for a board. C=1 when it is the system folder, another board's folder, or inside or around one
; of them (the board being edited, bd_sel, is skipped). A/Y come back as they went in.
bd_chk  sta ZP_STR
        sty ZP_STR+1
        lda #<dos_root
        sta ZP_PTR
        lda #>dos_root
        sta ZP_PTR+1
        jsr bd_rel
        bcc _bo
        lda bd_cw               ; the system folder: a folder below it is fine (a board named by a short name lives there), the folder itself or above it is not
        beq _x
_bo     lda #<(bd_tab+25)
        sta bd_cp
        lda #>(bd_tab+25)
        sta bd_cp+1
        ldx #0
_l      cpx bd_n
        bcs _ok
        cpx bd_sel
        beq _nx
        lda bd_cp
        sta ZP_PTR
        lda bd_cp+1
        sta ZP_PTR+1
        stx bd_cx
        jsr bd_rel
        ldx bd_cx
        bcs _x
_nx     clc
        lda bd_cp
        adc #67
        sta bd_cp
        bcc _n
        inc bd_cp+1
_n      inx
        bne _l
_ok     clc
_x      lda ZP_STR
        ldy ZP_STR+1
        rts
; bd_rel: (ZP_STR) and (ZP_PTR) are paths: C=1 when they are the same folder or one is inside the other (letters in either case)
bd_rel  ldy #0
        sty bd_cw
_l      lda (ZP_STR),y
        jsr bd_fold
        sta bd_cc
        lda (ZP_PTR),y
        jsr bd_fold
        ldx bd_cc
        beq _ae
        cmp #0
        beq _be
        cmp bd_cc
        bne _no
        iny
        bne _l
_no     clc
        rts
_ae     cmp #0                  ; the first path ended: the other one ends there too, or goes on below it
        beq _yes
        cmp #'/'
        beq _yes
        bne _pv
_be     lda bd_cc
        cmp #'/'
        bne _pv
        iny
        lda (ZP_STR),y          ; the first path ended: is anything below it? (bd_cw)
        sta bd_cw
        dey
        jmp _yes
_pv     tya                     ; a path that ended with a slash: whatever follows is inside it
        beq _no
        dey
        lda (ZP_STR),y
        cmp #'/'
        bne _no
_yes    sec
        rts
bd_cp   .word 0
bd_cw   .byte 0
bd_cc   .byte 0

; e_bot: the cursor to the last line of the screen (the questions are asked there)
e_bot   lda #$13
        jsr CHROUT
        lda #24
        sta e_tmp
_d      lda #$11
        jsr CHROUT
        dec e_tmp
        bne _d
        rts

; bd_mkdir: ZP_STR = a full path: make the folder and its DATA
bd_mkdir
        lda ZP_STR
        sta ZP_PTR
        lda ZP_STR+1
        sta ZP_PTR+1
        jsr _mk
        ldy #0                  ; path + "/DATA" in dos_path
_cp     lda (ZP_PTR),y
        sta dos_path,y
        beq _a
        iny
        bne _cp
_a      ldx #0
_d      lda s_data,x
        sta dos_path,y
        beq _go
        iny
        inx
        bne _d
_go     lda #<dos_path
        sta ZP_STR
        lda #>dos_path
        sta ZP_STR+1
_mk     lda #$01
        sta dos_hdr
        lda #$16
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jmp dos_send
s_data   .text "/DATA", 0

; ---- the screen of the editor
e_draw  lda #<s_bhead
        ldy #>s_bhead
        jsr cf_ps
        lda bd_sel
        clc
        adc #'1'
        jsr cf_pc
        lda #<s_sp2
        ldy #>s_sp2
        jsr cf_ps
        lda #<e_rec
        ldy #>e_rec
        jsr cf_ps
        lda #<s_l1
        ldy #>s_l1
        jsr cf_ps
        lda #<(e_rec+BD_PATH)
        ldy #>(e_rec+BD_PATH)
        jsr cf_ps
        lda #<s_l3
        ldy #>s_l3
        jsr cf_ps
        lda #<e_name
        ldy #>e_name
        jsr cf_ps
        lda #<s_l5
        ldy #>s_l5
        jsr cf_ps
        lda #<e_col
        ldy #>e_col
        jsr cf_ps
        lda #<s_ldef
        ldy #>s_ldef
        jsr cf_ps
        lda #0
        ldx bd_sel
        cpx bd_def
        bne _nd
        lda #1
_nd     jsr e_yn
        lda #<s_l4
        ldy #>s_l4
        jsr cf_ps
        lda e_rel
        cmp #'N'
        beq _dis
        lda #<s_enabled
        ldy #>s_enabled
        bne _p4
_dis    lda #<s_disabled
        ldy #>s_disabled
_p4     jsr cf_ps
        lda #<s_lact
        ldy #>s_lact
        jsr cf_ps
        lda e_rec+BD_FLG
        and #1
        jsr e_yn
        lda #<s_lfut
        ldy #>s_lfut
        jsr cf_ps
        lda e_new
        bne _la
        lda #<s_lrem
        ldy #>s_lrem
        bne _pb
_la     lda #<s_ladd
        ldy #>s_ladd
_pb     jsr cf_ps
        lda #<s_back            ; a BACK row at the bottom, like the IP-Relay screens
        ldy #>s_back
        jmp cf_ps

; e_yn: A = 0 / not 0: "no" / "yes"
e_yn    ldy #>s_no
        ldx #<s_no
        cmp #0
        beq _y
        ldy #>s_yes
        ldx #<s_yes
_y      txa
        jmp cf_ps

; ---- the board's IP-Relay screen
relay_screen
        lda #0
        sta mn_cur
_show   lda #15
        sta ei_col
        lda #$93
        jsr CHROUT
        lda #<s_rhead
        ldy #>s_rhead
        jsr cf_ps
        lda bd_sel
        clc
        adc #'1'
        jsr cf_pc
        lda #<s_sp2
        ldy #>s_sp2
        jsr cf_ps
        lda #<e_rec
        ldy #>e_rec
        jsr cf_ps
        lda #<s_r1
        ldy #>s_r1
        jsr cf_ps
        lda #<s_yes
        ldy #>s_yes
        ldx e_rel
        cpx #'N'
        bne _y
        lda #<s_no
        ldy #>s_no
_y      jsr cf_ps
        lda #<s_r2
        ldy #>s_r2
        jsr cf_ps
        lda #<s_menu
        ldy #>s_menu
        ldx e_via
        cpx #'O'
        bne _v
        lda #<s_own
        ldy #>s_own
_v      jsr cf_ps
        lda e_via               ; menu: the host's menu ports take the calls (read only); own ports: this board's
        cmp #'O'
        beq _own
        lda #<s_r3m
        ldy #>s_r3m
        jsr cf_ps
        lda #<cf_mtel
        ldy #>cf_mtel
        jsr cf_ps
        lda #<s_r4m
        ldy #>s_r4m
        jsr cf_ps
        lda #<cf_mssh
        ldy #>cf_mssh
        jsr cf_ps
        jmp _pd
_own    lda #<s_r3
        ldy #>s_r3
        jsr cf_ps
        lda #<e_tp
        ldy #>e_tp
        jsr cf_ps
        lda #<s_r4
        ldy #>s_r4
        jsr cf_ps
        lda #<e_sp
        ldy #>e_sp
        jsr cf_ps
_pd
        lda #<s_r5
        ldy #>s_r5
        jsr cf_ps
        lda cf_rel              ; the host's relay: its state, read only
        cmp #'N'
        bne _on
        lda #<s_hoff
        ldy #>s_hoff
        bne _hp
_on     lda link_up
        beq _ld
        lda #<s_hlink
        ldy #>s_hlink
        bne _hp
_ld     lda #<s_hdown
        ldy #>s_hdown
_hp     jsr cf_ps
        lda #<s_back
        ldy #>s_back
        jsr cf_ps
        lda #<rl_rows
        ldy #>rl_rows
        ldx #5
        jsr mn_set
_key    jsr mn_key
        cmp #'q'
        beq _out
        cmp #'e'
        beq _ke
        cmp #'v'
        beq _kv
        cmp #'t'
        beq _kt
        cmp #'h'
        beq _kh
        bne _key
_out    lda #$93
        jsr CHROUT
        rts
_ke     lda mn_typed            ; Y and N set it, Enter changes it
        beq _kg
        and #$DF
        cmp #'Y'
        beq _se
        cmp #'N'
        beq _se
        jmp _show
_kg     lda e_rel
        cmp #'N'
        bne _en
        lda #'Y'
        bne _se
_en     lda #'N'
_se     sta e_rel
        jmp _sav
_kv     lda e_via
        cmp #'O'
        bne _vo
        lda #'M'
        bne _sv
_vo     lda #'O'
_sv     sta e_via
_sav    jsr e_save              ; every change is written at once
        jmp _show
_kt     lda e_via               ; (the ports are the host's while the board is in the menu)
        cmp #'O'
        bne _kx
        lda #<e_tp
        sta ZP_PTR
        lda #>e_tp
        sta ZP_PTR+1
        lda #5
        ldx #1
        jsr ed_edit
        bcs _sav
_kx     jmp _show
_kh     lda e_via
        cmp #'O'
        bne _kx
        lda #<e_sp
        sta ZP_PTR
        lda #>e_sp
        sta ZP_PTR+1
        lda #5
        ldx #1
        jsr ed_edit
        bcs _sav
        jmp _show

        .include "cfgsave.inc"
        .include "uiutil.inc"

; ---------------------------------------------------------------- data
k_name  .text "NAME", 0
k_rel   .text "RELAY", 0
k_via   .text "VIA", 0
k_tp    .text "TPORT", 0
k_sp    .text "SPORT", 0
k_col   .text "COLOR", 0
sk_lo   .byte <k_name, <k_rel, <k_via, <k_tp, <k_sp, <k_col
sk_hi   .byte >k_name, >k_rel, >k_via, >k_tp, >k_sp, >k_col
sv_lo   .byte <e_name, <e_rel, <e_via, <e_tp, <e_sp, <e_col
sv_hi   .byte >e_name, >e_rel, >e_via, >e_tp, >e_sp, >e_col

s_bhead .text $9E, "BOARD ", 0
s_sp2   .text "  ", $05, 0
s_l1    .text 13, 13, $9F, "  Folder      : ", $05, 0
s_l3    .text 13, $9F, "  BBS name    : ", $05, 0
s_l5    .text 13, $9F, "  Color (0-15): ", $05, 0
s_lact  .text 13, $9F, "  Active      : ", $05, 0
s_ldef  .text 13, $9F, "  Default     : ", $05, 0
s_l4    .text 13, $9F, "  IP-Relay    : ", $05, 0
s_enabled .text "Enabled   >", 0
s_disabled .text "Disabled  >", 0
s_lfut  .text 13, 13, 13, 13, 0
s_lrem  .text "  Remove this board", 13, 0
s_ladd  .text "  Add this board", 13, 0
e_new   .byte 0
e_auto  .byte 0
e_acc   .byte 0
s_mfill .text 13, $1C, "Fill every field.", 13, $9B, 0
s_min   .text "Folder is in use.", 0
s_mcr   .text "Create the folder? (Y/N) ", 0
e_tmp   .byte 0
s_mwr   .text 13, $1C, "Write failed. Press a key.", 13, $9B, 0
s_rask  .text "Remove this board? (Y/N) ", 0
s_rhead = s_bhead
s_r1    .text 13, $9E, "IP-RELAY", 13, 13, $9F, "  Enabled    : ", $05, 0
s_r2    .text 13, $9F, "  Callers via: ", $05, 0
s_r3    .text 13, $9F, "  Telnet port: ", $05, 0
s_r3m   = s_r3
s_r4m   = s_r4
s_r4    .text 13, $9F, "  SSH port   : ", $05, 0
s_r5    .text 13, 13, $9F, "  Relay      : ", $05, 0
s_menu  .text "menu (the board chooser)", 0
s_own   .text "own ports", 0
s_yes   .text "yes", 0
s_no    .text "no", 0
s_hoff  .text "off (HOST screen)", 0
s_hlink .text "on, linked (host)", 0
s_hdown .text "on, link down (host)", 0

ed_done .byte 0
kv_m    .byte 0
bd_x    .byte 0
e_name  = e_rec              ; the BBS name is the first field of the record (the list shows it)
e_rel   .byte 'Y', 0
e_via   .byte 'M', 0
e_tp    .fill 6
e_sp    .fill 6
e_col   .fill 9
e_rec   .fill BD_REC
