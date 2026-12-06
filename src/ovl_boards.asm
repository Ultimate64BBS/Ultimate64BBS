; ovl_boards.asm - F3: the summary of the host and its boards (an overlay, see overlay.md and profiles-plan.md)
;
; The boards are listed in /FLASH/CONFIG/BOARDS.CFG:
;     DEFAULT=PROD
;     BOARD=PROD,/SD/PROD,Y          (list name, folder, Y = active)
;     BOARD=DEV,/SD/DEV,N
; With no such file the one board of the machine file (PROFILE=) is listed. The default board is also written to the machine file
; (PROFILE=), which is all the core reads: only the default board runs until the boards run side by side.
;
; Entry: ovl_op comes back as 2 = done (a change is saved on S), 1 = E: the core goes on to the settings menu (SETUP.OVL)
; of the running board. C=0 saved, C=1 left without saving.
;
; Keys: D n default, A n active/off, N new board, R n remove, E settings of the running board, S save, Q leave.

        .enc "none"
OVL_BASE = $E000
BD_MAX  = 4
BD_REC  = 51            ; name 9 (8 + 0), folder 41 (40 + 0), flags: bit 0 active, bit 1 new (its folder is made at save)
BD_PATH = 9
BD_FLG  = 50
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp boards_entry

boards_entry
        lda #0
        sta bd_dirty
        sta bd_msg
        jsr bd_load
_show   lda #$0E
        jsr CHROUT
        lda #$93
        jsr CHROUT
        jsr bd_draw
_key    jsr GETIN
        beq _key
        and #$7F
        ora #$20
        cmp #'q'
        beq _quit
        cmp #'s'
        beq _save
        cmp #'e'
        beq _edit
        cmp #'n'
        beq _new
        cmp #'d'
        beq _def
        cmp #'a'
        beq _act
        cmp #'r'
        beq _rem
        bne _key
_quit   lda #$93
        jsr CHROUT
        lda #2
        sta ovl_op
        sec
        rts
_edit   lda #$93
        jsr CHROUT
        lda #1
        sta ovl_op
        clc
        rts
_save   jsr bd_save
        bcc _sv
        lda #<s_mwr
        ldy #>s_mwr
        jsr cf_ps
_wk     jsr GETIN
        beq _wk
        jmp _show
_sv     lda #$93
        jsr CHROUT
        lda #2
        sta ovl_op
        clc
        rts
_def    jsr bd_num
        bcs _show
        pha
        jsr bd_ptr
        ldy #BD_FLG
        lda (ZP_PTR),y
        and #1
        beq _off                ; an off board cannot be the default
        pla
        sta bd_def
        inc bd_dirty
        jmp _show
_off    pla
        lda #1
        sta bd_msg
        jmp _show
_act    jsr bd_num
        bcs _show
        cmp bd_def
        beq _isdef              ; the default board stays active
        jsr bd_ptr
        ldy #BD_FLG
        lda (ZP_PTR),y
        eor #1
        sta (ZP_PTR),y
        inc bd_dirty
        jmp _show
_isdef  lda #2
        sta bd_msg
        jmp _show
_rem    jsr bd_num
        bcs _show
        cmp bd_def
        beq _isdef2             ; the default board cannot be removed
        jsr bd_remove
        inc bd_dirty
        jmp _show
_isdef2 lda #3
        sta bd_msg
        jmp _show
_new    lda bd_n
        cmp #BD_MAX
        bcc _nn
        lda #4
        sta bd_msg
        jmp _show
_nn     jsr bd_add
        jmp _show

; ---- the screen ----
bd_draw
        lda #<s_title
        ldy #>s_title
        jsr cf_ps
        lda #<s_host
        ldy #>s_host
        jsr cf_ps
        lda #<cf_dir
        ldy #>cf_dir
        jsr cf_ps
        lda #<s_defl
        ldy #>s_defl
        jsr cf_ps
        lda bd_def
        jsr bd_ptr
        lda ZP_PTR
        ldy ZP_PTR+1
        jsr cf_ps
        lda #<s_boards
        ldy #>s_boards
        jsr cf_ps
        ldx #0
_r      cpx bd_n
        bcs _rd
        stx bd_i
        lda #$05
        jsr CHROUT
        lda #' '
        ldx bd_i
        cpx bd_def
        bne _ns
        lda #'*'
_ns     jsr CHROUT
        lda #' '
        jsr CHROUT
        lda #$9C
        jsr CHROUT
        lda bd_i
        clc
        adc #'1'
        jsr CHROUT
        lda #$05
        jsr CHROUT
        lda #' '
        jsr CHROUT
        lda bd_i
        jsr bd_ptr
        lda #8
        jsr bd_pad              ; the name, 8 wide
        lda #' '
        jsr CHROUT
        lda bd_i
        jsr bd_ptr
        clc
        lda ZP_PTR
        adc #BD_PATH
        sta ZP_PTR
        bcc _p1
        inc ZP_PTR+1
_p1     lda #20
        jsr bd_pad              ; the folder, 20 wide
        lda #' '
        jsr CHROUT
        lda bd_i
        jsr bd_ptr
        ldy #BD_FLG
        lda (ZP_PTR),y
        and #1
        beq _of
        lda #<s_on
        ldy #>s_on
        bne _ps
_of     lda #<s_off
        ldy #>s_off
_ps     jsr cf_ps
        lda #13
        jsr CHROUT
        ldx bd_i
        inx
        bne _r
_rd     ldx bd_msg
        beq _nm
        lda ms_lo-1,x
        ldy ms_hi-1,x
        jsr cf_ps
        lda #0
        sta bd_msg
_nm     lda #<s_keys
        ldy #>s_keys
        jmp cf_ps

; bd_pad: ZP_PTR = text, A = the width: print it, truncated or padded with spaces
bd_pad  sta bd_w
        ldy #0
_c      cpy bd_w
        bcs _e
        lda (ZP_PTR),y
        beq _sp
        sty bd_y
        jsr cf_pc
        ldy bd_y
        iny
        bne _c
_sp     cpy bd_w
        bcs _e
        sty bd_y
        lda #' '
        jsr CHROUT
        ldy bd_y
        iny
        bne _sp
_e      rts

; ---- the table ----
; bd_ptr: A = index -> ZP_PTR = its record
bd_ptr  sta bd_p
        lda #<bd_tab
        sta ZP_PTR
        lda #>bd_tab
        sta ZP_PTR+1
        ldx bd_p
        beq _d
_l      clc
        lda ZP_PTR
        adc #BD_REC
        sta ZP_PTR
        bcc _n
        inc ZP_PTR+1
_n      dex
        bne _l
_d      rts

; bd_num: ask for a board number. C=0: A = its index; C=1: none
bd_num  lda #<s_num
        ldy #>s_num
        jsr cf_ps
_k      jsr GETIN
        beq _k
        sec
        sbc #'1'
        bcs _ok0
        sec
        rts                     ; (below '1')
_ok0    cmp bd_n
        rts                     ; C=1 when it is not a board

; bd_remove: A = index: the later records move up
bd_remove
        sta bd_x
        lda bd_def
        cmp bd_x
        bcc _nd
        dec bd_def              ; the default was after it: its index moves with it
_nd     dec bd_n
        lda bd_x
        jsr bd_ptr
_m      lda bd_x
        cmp bd_n
        bcs _z
        ldy #0
_b      sty bd_y                ; record + BD_REC -> record
        clc
        lda ZP_PTR
        adc #BD_REC
        sta ZP_STR
        lda ZP_PTR+1
        adc #0
        sta ZP_STR+1
        ldy bd_y
        lda (ZP_STR),y
        sta (ZP_PTR),y
        iny
        cpy #BD_REC
        bcc _b
        clc
        lda ZP_PTR
        adc #BD_REC
        sta ZP_PTR
        bcc _nx
        inc ZP_PTR+1
_nx     inc bd_x
        jmp _m
_z      rts

; bd_add: ask for a name and a folder, append the board (inactive, new)
bd_add  lda #<s_qname
        ldy #>s_qname
        jsr cf_ps
        lda #8
        jsr bd_input
        lda cf_n
        beq _x
        lda bd_n
        jsr bd_ptr
        ldy #0
_n1     lda cf_in,y
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        and #$DF                ; the list name in capitals
_u      sta (ZP_PTR),y
        iny
        cpy cf_n
        bcc _n1
        lda #0
        sta (ZP_PTR),y
        lda #<s_qdir
        ldy #>s_qdir
        jsr cf_ps
        lda #40
        jsr bd_input
        lda cf_n
        beq _x
        lda cf_in
        cmp #'/'
        bne _x                  ; a full path: /SD/NAME
        lda bd_n
        jsr bd_ptr
        clc
        lda ZP_PTR
        adc #BD_PATH
        sta ZP_PTR
        bcc _p
        inc ZP_PTR+1
_p      ldy #0
_n2     lda cf_in,y
        sta (ZP_PTR),y
        iny
        cpy cf_n
        bcc _n2
        lda #0
        sta (ZP_PTR),y
        lda bd_n
        jsr bd_ptr
        ldy #BD_FLG
        lda #2                  ; new, not active (the owner turns it on)
        sta (ZP_PTR),y
        inc bd_n
        inc bd_dirty
_x      rts

; bd_input: A = the longest text. Typed text (ASCII) in cf_in, its length in cf_n
bd_input
        sta cf_max
        lda #0
        sta cf_n
_k      jsr GETIN
        beq _k
        sta cf_ch
        cmp #13
        beq _end
        cmp #$14
        bne _ch
        lda cf_n
        beq _k
        dec cf_n
        lda #$14
        jsr CHROUT
        jmp _k
_ch     cmp #$20
        bcc _k
        cmp #$41
        bcc _ok
        cmp #$5B
        bcc _lo
        cmp #$C1
        bcc _k
        cmp #$DB
        bcs _k
        and #$7F
        jmp _ok
_lo     ora #$20
_ok     ldx cf_n
        cpx cf_max
        bcs _k
        sta cf_in,x
        inc cf_n
        lda cf_ch
        jsr CHROUT
        jmp _k
_end    rts

; ---- BOARDS.CFG ----
; bd_load: read the list (or make it from the machine file's PROFILE=)
bd_load lda #0
        sta bd_n
        sta bd_def
        jsr bd_read
        bcs _syn
        jsr bd_parse
        lda bd_n
        bne _fin
_syn    lda #0                  ; no list yet: the board the machine file names
        sta bd_n
        sta bd_def
        sta bd_s
        ldx #0
_la     lda dos_prof,x          ; bd_s: just after the last /
        beq _ld
        inx
        cmp #'/'
        bne _la
        stx bd_s
        beq _la
_ld     lda #0
        jsr bd_ptr
        ldx bd_s
        ldy #0
_cn     lda dos_prof,x          ; the list name: the last part, 8 letters at most, in capitals
        beq _cd
        cpy #8
        bcs _cd
        cmp #'a'
        bcc _cu
        cmp #'z'+1
        bcs _cu
        and #$DF
_cu     sta (ZP_PTR),y
        iny
        inx
        bne _cn
_cd     tya
        bne _cz
        lda #'M'
        sta (ZP_PTR),y
        iny
        lda #'A'
        sta (ZP_PTR),y
        iny
_cz     lda #0
        sta (ZP_PTR),y
        clc
        lda ZP_PTR
        adc #BD_PATH
        sta ZP_PTR
        bcc _pp
        inc ZP_PTR+1
_pp     ldy #0
_cp     lda dos_prof,y
        sta (ZP_PTR),y
        beq _cf
        iny
        cpy #40
        bcc _cp
        lda #0
        sta (ZP_PTR),y
_cf     lda #0
        jsr bd_ptr
        ldy #BD_FLG
        lda #1
        sta (ZP_PTR),y
        lda #1
        sta bd_n
_fin    rts

; bd_read: BOARDS.CFG into cf_buf. C=1: no file
bd_read jsr dos_dir_root
        bcs _no
        lda #DA_READ
        ldx #<n_boards
        ldy #>n_boards
        jsr dos_open
        bcs _no
        lda #255
        ldx #0
        jsr dos_read
        ldx uci_resp_len
        beq _bad
        stx cf_n
        ldx #0
_c      lda uci_resp,x
        sta cf_buf,x
        inx
        cpx cf_n
        bcc _c
        lda #0
        sta cf_buf,x
        sta cf_buf+255
        jsr dos_close
        clc
        rts
_bad    jsr dos_close
_no     sec
        rts

; bd_parse: DEFAULT=name and BOARD=name,folder,Y lines of cf_buf
bd_parse
        lda #0
        sta bd_dn               ; the default's name is looked for at the end
        ldx #0
_line   lda cf_buf,x
        beq _end
        cmp #'D'
        beq _d
        cmp #'B'
        beq _b
_skip   lda cf_buf,x
        beq _end
        inx
        cmp #10
        beq _line
        cmp #13
        bne _skip
        beq _line
_d      lda cf_buf+1,x          ; DEFAULT=
        cmp #'E'
        bne _skip
        txa
        clc
        adc #8
        tax
        ldy #0
_dn     lda cf_buf,x
        beq _dz
        cmp #13
        beq _dz
        cmp #10
        beq _dz
        cpy #8
        bcs _dx
        sta bd_defn,y
        iny
_dx     inx
        bne _dn
_dz     lda #0
        sta bd_defn,y
        inc bd_dn
        jmp _skip
_b      lda cf_buf+1,x          ; BOARD=
        cmp #'O'
        bne _skip
        lda bd_n
        cmp #BD_MAX
        bcs _skip
        txa
        clc
        adc #6
        tax
        stx bd_x
        lda bd_n
        jsr bd_ptr
        ldx bd_x
        ldy #0
_bn     lda cf_buf,x            ; the name
        beq _bz
        cmp #','
        beq _bz
        cmp #13
        beq _bz
        cpy #8
        bcs _bnx
        sta (ZP_PTR),y
        iny
_bnx    inx
        bne _bn
_bz     lda #0
        sta (ZP_PTR),y
        lda cf_buf,x
        cmp #','
        bne _skip
        inx
        stx bd_x
        clc
        lda ZP_PTR
        adc #BD_PATH
        sta ZP_PTR
        bcc _pq
        inc ZP_PTR+1
_pq     ldx bd_x
        ldy #0
_bp     lda cf_buf,x            ; the folder
        beq _pz
        cmp #','
        beq _pz
        cmp #13
        beq _pz
        cpy #40
        bcs _bpx
        sta (ZP_PTR),y
        iny
_bpx    inx
        bne _bp
_pz     lda #0
        sta (ZP_PTR),y
        lda #0
        sta bd_f
        lda cf_buf,x
        cmp #','
        bne _fl
        lda cf_buf+1,x
        cmp #'Y'
        bne _fl
        inc bd_f
_fl     lda bd_n
        jsr bd_ptr
        ldy #BD_FLG
        lda bd_f
        sta (ZP_PTR),y
        inc bd_n
        ldx bd_x
        jmp _skip
_end    lda bd_dn               ; the default: the board with that name
        beq _ok
        lda #0
        sta bd_i
_fd     lda bd_i
        cmp bd_n
        bcs _ok
        jsr bd_ptr
        ldy #0
_cm     lda (ZP_PTR),y
        cmp bd_defn,y
        bne _nx
        cmp #0
        beq _hit
        iny
        bne _cm
_nx     inc bd_i
        jmp _fd
_hit    lda bd_i
        sta bd_def
_ok     rts

; bd_save: BOARDS.CFG, the machine file (PROFILE= is the default's folder), the folders of new boards
bd_save lda bd_dirty
        beq _ok
        lda #0
        sta cf_o
        lda #<s_cdef
        ldy #>s_cdef
        jsr bd_text
        lda bd_def
        jsr bd_ptr
        lda ZP_PTR
        ldy ZP_PTR+1
        jsr bd_text
        lda #13
        jsr cf_put
        lda #10
        jsr cf_put
        lda #0
        sta bd_i
_w      lda bd_i
        cmp bd_n
        bcs _wd
        lda #<s_cbrd
        ldy #>s_cbrd
        jsr bd_text
        lda bd_i
        jsr bd_ptr
        lda ZP_PTR
        ldy ZP_PTR+1
        jsr bd_text
        lda #','
        jsr cf_put
        lda bd_i
        jsr bd_ptr
        clc
        lda ZP_PTR
        adc #BD_PATH
        pha
        lda ZP_PTR+1
        adc #0
        tay
        pla
        jsr bd_text
        lda #','
        jsr cf_put
        lda bd_i
        jsr bd_ptr
        ldy #BD_FLG
        lda (ZP_PTR),y
        and #1
        beq _no
        lda #'Y'
        bne _yn
_no     lda #'N'
_yn     jsr cf_put
        lda #13
        jsr cf_put
        lda #10
        jsr cf_put
        inc bd_i
        jmp _w
_wd     jsr dos_dir_root
        bcs _rt
        lda #<n_boards
        ldy #>n_boards
        jsr cf_wr
        bcs _rt
        lda bd_def              ; the machine file: PROFILE= the default's folder (cf_prof itself keeps the running board's)
        jsr bd_ptr
        ldx #0
_sv     lda cf_prof,x
        sta bd_keep,x
        inx
        cpx #41
        bcc _sv
        clc
        lda ZP_PTR
        adc #BD_PATH
        sta ZP_PTR
        bcc _pa
        inc ZP_PTR+1
_pa     ldy #0
_cp     lda (ZP_PTR),y
        sta cf_prof,y
        beq _cd
        iny
        bne _cp
_cd     lda #3
        ldx #5
        jsr cf_build
        lda #<n_cfg
        ldy #>n_cfg
        jsr cf_wr
        php
        ldx #0
_rs     lda bd_keep,x
        sta cf_prof,x
        inx
        cpx #41
        bcc _rs
        plp
        bcs _rt
        lda #0                  ; the folders of new boards: made now
        sta bd_i
_mk     lda bd_i
        cmp bd_n
        bcs _ok
        jsr bd_ptr
        ldy #BD_FLG
        lda (ZP_PTR),y
        and #2
        beq _mn
        lda (ZP_PTR),y
        and #1                  ; (made: not new any more)
        sta (ZP_PTR),y
        clc
        lda ZP_PTR
        adc #BD_PATH
        sta ZP_STR
        lda ZP_PTR+1
        adc #0
        sta ZP_STR+1
        jsr bd_mkdir
_mn     inc bd_i
        jmp _mk
_ok     clc
        rts
_rt     sec
        rts

; bd_text: A/Y = a string onto the text being built in cf_buf
bd_text sta ZP_STR
        sty ZP_STR+1
        ldy #0
_t      lda (ZP_STR),y
        beq _e
        sty bd_y
        jsr cf_put
        ldy bd_y
        iny
        bne _t
_e      rts

; bd_mkdir: ZP_STR = a full path: make the folder and its DATA
bd_mkdir
        lda ZP_STR
        sta ZP_PTR
        lda ZP_STR+1
        sta ZP_PTR+1
        lda #$01
        sta dos_hdr
        lda #$16
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jsr dos_send
        ldy #0                  ; path + "/DATA" in cf_buf
_cp     lda (ZP_PTR),y
        sta cf_buf,y
        beq _a
        iny
        bne _cp
_a      ldx #0
_d      lda s_data,x
        sta cf_buf,y
        beq _go
        iny
        inx
        bne _d
_go     lda #<cf_buf
        sta ZP_STR
        lda #>cf_buf
        sta ZP_STR+1
        lda #$01
        sta dos_hdr
        lda #$16
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jmp dos_send

        .include "cfgsave.inc"

; print one ASCII character in the lower case character set
cf_pc   cmp #'A'
        bcc _o
        cmp #'Z'+1
        bcs _lc
        ora #$80
        bne _o
_lc     cmp #'a'
        bcc _o
        cmp #'z'+1
        bcs _o
        and #$DF
_o      jmp CHROUT

; print the ASCII string at A/Y in the lower case character set
cf_ps   sta ZP_STR
        sty ZP_STR+1
        ldy #0
_p      lda (ZP_STR),y
        beq _e
        sty cf_x
        jsr cf_pc
        ldy cf_x
        iny
        bne _p
_e      rts

n_boards .text "BOARDS.CFG", 0
s_cdef   .text "DEFAULT=", 0
s_cbrd   .text "BOARD=", 0
s_data   .text "/DATA", 0
s_title  .text $9E, "Ultimate 64 BBS Setup", 13, 13, 0
s_host   .text $9E, "HOST", 13, $9F, "  System folder : ", $05, 0
s_defl   .text 13, $9F, "  Default board : ", $05, 0
s_boards .text 13, 13, $9E, "BOARDS", 13, $9F, "  # Name     Folder               State", 13, 0
s_on     .text $1E, "on", 0
s_off    .text $1C, "off", 0
s_keys   .text 13, $9C, "D", $9F, " default ", $9C, "A", $9F, " active ", $9C, "N", $9F, " new ", $9C, "R", $9F, " remove", 13, $9C, "E", $9F, " settings of the running board", 13, $9C, "S", $9F, " save  ", $9C, "Q", $9F, " leave", 13, 0
s_num    .text 13, $9F, "Board number? ", $05, 0
s_qname  .text 13, 13, $9F, "List name (8 letters): ", $05, 0
s_qdir   .text 13, $9F, "Folder (/SD/NAME): ", $05, 0
s_mdef   .text 13, $1C, "An off board cannot be the default.", 13, 0
s_mact   .text 13, $1C, "The default board stays active.", 13, 0
s_mrem   .text 13, $1C, "The default board cannot be removed.", 13, 0
s_mwr    .text 13, $1C, "Could not write the list. Press a key.", 13, 0
s_mfull  .text 13, $1C, "No room for another board.", 13, 0

ms_lo    .byte <s_mdef, <s_mact, <s_mrem, <s_mfull
ms_hi    .byte >s_mdef, >s_mact, >s_mrem, >s_mfull
bd_dirty .byte 0
bd_msg   .byte 0
bd_n     .byte 0
bd_def   .byte 0
bd_i     .byte 0
bd_x     .byte 0
bd_y     .byte 0
bd_w     .byte 0
bd_s     .byte 0
bd_f     .byte 0
bd_dn    .byte 0
bd_p     .byte 0
bd_defn  .fill 9
bd_keep  .fill 41
bd_tab   .fill BD_MAX * BD_REC
