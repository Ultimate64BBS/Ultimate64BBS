; ovl_boards.asm - F3: the summary of the host and its boards (an overlay, see overlay.md and profiles-plan.md)
;
; The boards are listed in /FLASH/CONFIG/BOARDS.CFG:
;     DEFAULT=PROD
;     BOARD=PROD,/SD/PROD,Y          (list name, folder, Y = active)
;     BOARD=DEV,/SD/DEV,N
; With no such file the one board of the machine file (PROFILE=) is listed. The default board is also written to the machine file
; (PROFILE=), which is all the core reads: only the default board runs until the boards run side by side.
;
;
; All cursor driven: the bar moves with the cursor keys, Enter acts on the row, <- or RUN/STOP leaves. Every change is saved at once.
; ovl_op back: 2 = done, 3 = a board's editor (bd_sel), 5 = a new board.

        .enc "none"
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp boards_entry

boards_entry
        lda #0
        sta bd_msg
        sta mn_cur
        lda bd_loaded
        bne _show
        jsr bd_load
        inc bd_loaded
_show   lda #18                 ; the values start in column 18
        sta ei_col
        jsr bd_auto             ; always saved: what changed is written now
        lda #$0E
        jsr CHROUT
        lda #$93
        jsr CHROUT
        jsr bd_draw
        jsr sm_build
        lda #<sm_t
        ldy #>sm_t
        ldx sm_n
        jsr mn_set
_key    jsr mn_key
        cmp #'q'
        beq _quit
        cmp #'f'
        beq _fold
        cmp #'n'
        beq _new
        cmp #'r'
        beq _relay
        cmp #'h'
        beq _hname
        sec
        sbc #'1'
        cmp bd_n
        bcs _key                ; a board's row: its editor
        sta bd_sel
        lda #3
        bne _go
_hname  lda #<cf_hn             ; the host's name
        sta ZP_PTR
        lda #>cf_hn
        sta ZP_PTR+1
        lda #24
        ldx #0
        jsr ed_edit
        bcc _hn
        inc bd_dirty
_hn     jmp _show
_relay  jsr host_screen
        lda #2                  ; the bar comes back to the IP-Relay row
        sta mn_cur
        jmp _show
_go     sta ovl_op
        lda #$93
        jsr CHROUT
        clc
        rts
_quit   jsr bd_run              ; nothing to run without an active board: the setup stays
        bcc _qo
        lda #3
        sta bd_msg
        jmp _show
_qo     lda #$93
        jsr CHROUT
        lda #2
        sta ovl_op
        sec
        rts
_fold   lda #<cf_dir            ; the system folder
        sta ZP_PTR
        lda #>cf_dir
        sta ZP_PTR+1
        ldx #40                 ; the old folder is kept in the file buffer: it comes back when the new one is not there
_fs     lda cf_dir,x
        sta cf_buf,x
        dex
        bpl _fs
        lda #40
        ldx #0
        jsr ed_edit
        bcc _fd
        lda #<cf_dir            ; the folder must exist
        ldy #>cf_dir
        jsr dos_cd
        bcc _fok
        ldx #40
_fr     lda cf_buf,x
        sta cf_dir,x
        dex
        bpl _fr
        lda #2                  ; "Folder not found."
        sta bd_msg
        bne _fd
_fok    inc bd_dirty
_fd     jmp _show
_new    lda bd_n
        cmp #BD_MAX
        bcc _nn
        lda #1
        sta bd_msg
        jmp _show
_nn     lda #5                  ; the new board's questions are in BEDIT.OVL (ovl_op 2)
        bne _go

; bd_auto: every change is written at once (BOARDS.CFG and the machine file)
bd_auto lda bd_dirty
        beq _x
        jsr bd_save
        bcc _ok
        lda #<s_mwr
        ldy #>s_mwr
        jsr cf_ps
        jmp wait_key
_ok     lda #0
        sta bd_dirty
_x      rts

; sm_build: the rows of the cursor bar: the host's three, a row for each board, then the new board row
sm_build ldx #5
_sc     lda sm_pre,x
        sta sm_t,x
        dex
        bpl _sc
        ldx #6
        ldy #0
_sb     cpy bd_n
        bcs _sa
        tya
        clc
        adc #9
        sta sm_t,x
        inx
        tya
        clc
        adc #'1'
        sta sm_t,x
        inx
        iny
        bne _sb
_sa     lda bd_n                ; the Add a board button: three blank rows below the list
        clc
        adc #13
        sta sm_t,x
        inx
        lda #'n'
        sta sm_t,x
        inx
        txa                     ; the Run button: two rows below it, when a board is active
        pha
        jsr bd_run
        pla
        tax
        bcs _sr
        lda bd_n
        clc
        adc #15
        sta sm_t,x
        inx
        lda #'q'
        sta sm_t,x
        inx
_sr     txa
        lsr a
        sta sm_n
        rts
sm_pre  .byte 3, 'h'|$80, 4, 'f'|$80, 5, 'r'
sm_t    .fill 24
sm_n    .byte 0

; ---- the screen ----
bd_draw
        lda #<s_title
        ldy #>s_title
        jsr cf_ps
        lda #<s_host
        ldy #>s_host
        jsr cf_ps
        lda #<cf_hn
        ldy #>cf_hn
        jsr cf_ps
        lda #<s_hostn
        ldy #>s_hostn
        jsr cf_ps
        lda #<cf_dir
        ldy #>cf_dir
        jsr cf_ps
        lda #<s_iprl
        ldy #>s_iprl
        jsr cf_ps
        lda #<s_enabled
        ldy #>s_enabled
        ldx cf_rel
        cpx #'N'
        bne _ie
        lda #<s_disabled
        ldy #>s_disabled
_ie     jsr cf_ps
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
_rd     lda #<s_add
        ldy #>s_add
        jsr cf_ps
        jsr bd_run
        bcs _nr
        lda #<s_run
        ldy #>s_run
        jsr cf_ps
_nr     ldx bd_msg
        beq _nm
        lda ms_lo-1,x
        ldy ms_hi-1,x
        jsr cf_ps
        lda #0
        sta bd_msg
_nm     rts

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
        lda cf_prof
        bne _hq
        sta bd_tab              ; no board defined yet: an empty list
        rts
_hq     ldx #0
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
        ldx #<n_cfg
        ldy #>n_cfg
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

; bd_parse: the BOARD=name,folder,Y lines of cf_buf (the machine file); the default is the board of PROFILE=
bd_parse
        ldx #0
_line   lda cf_buf,x
        beq _end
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
_fl     lda cf_buf,x            ; BOARD=name,folder,Y or YD (the default)
        cmp #','
        bne _fm
        lda cf_buf+2,x
        cmp #'D'
        bne _fm
        lda bd_n
        sta bd_def
_fm     lda bd_n
        jsr bd_ptr
        ldy #BD_FLG
        lda bd_f
        sta (ZP_PTR),y
        inc bd_n
        ldx bd_x
        jmp _skip
_end    rts

; bd_run: A = the board that runs (the default when it is active, else the first active one). C=1: no board is active
bd_run  lda bd_n
        beq _no
        lda bd_def
        jsr bd_ptr
        ldy #BD_FLG
        lda (ZP_PTR),y
        and #1
        beq _s
        lda bd_def
        clc
        rts
_s      lda #0
        sta bd_x
_l      lda bd_x
        cmp bd_n
        bcs _no
        jsr bd_ptr
        ldy #BD_FLG
        lda (ZP_PTR),y
        and #1
        bne _h
        inc bd_x
        bne _l
_h      lda bd_x
        clc
        rts
_no     sec
        rts

; bd_save: the machine file: its other lines stay, BOARD= lines for the list, PROFILE= the default's folder; the folders of new boards
bd_save lda bd_dirty
        beq _ok
        jsr dos_dir_root
        bcs _rt
        lda #<n_cfg
        ldy #>n_cfg
        jsr kv_load
        ldx #7                  ; the old TELNET= and SSH= go (room for the boards)
        jsr kv_fdel
        ldx #8
        jsr kv_fdel
        lda #<s_cbrd            ; all BOARD= lines go, the list is added again below
        sta ZP_STR
        lda #>s_cbrd
        sta ZP_STR+1
        jsr kv_del
        jsr bd_run              ; PROFILE= the board that runs: the default when it is active, else the first active one
        bcs _np
        jsr bd_ptr
        clc
        lda ZP_PTR
        adc #BD_PATH
        sta ZP_PTR
        bcc _pa
        inc ZP_PTR+1
_pa     lda #<s_kprof
        sta ZP_STR
        lda #>s_kprof
        sta ZP_STR+1
        jsr kv_set
        bcs _rt
        bcc _mf
_np     lda #<s_kprof           ; no active board: no PROFILE=, the board starts in the setup
        sta ZP_STR
        lda #>s_kprof
        sta ZP_STR+1
        jsr kv_del
_mf     ldx #3                  ; SYSDIR
        jsr kv_field
        bcs _rt
        ldx #9                  ; HOSTNAME
        jsr kv_field
        bcs _rt
        lda #0
        sta bd_i
_w      lda bd_i
        cmp bd_n
        bcs _wd
        lda cf_o
        sta bd_x                ; (a line that does not fit wraps cf_o: then it is smaller than before)
        lda #<s_cbrd
        ldy #>s_cbrd
        jsr bd_text
        lda #'='
        jsr cf_put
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
        lda bd_i
        cmp bd_def
        bne _nj
        lda #'D'
        jsr cf_put
_nj     lda #13
        jsr cf_put
        lda #10
        jsr cf_put
        lda cf_o
        cmp bd_x
        bcc _rt                 ; no room: nothing is written
        inc bd_i
        jmp _w
_wd     lda #<n_cfg
        ldy #>n_cfg
        jsr cf_wr
        bcs _rt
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

; ---------------------------------------------------------------- the host's IP-Relay screen
host_screen
        lda #0
        sta mn_cur
        sta hs_lnk
_show   lda #23
        sta ei_col
        lda #$0E
        jsr CHROUT
        lda #$93
        jsr CHROUT
        lda #<s_hhead
        ldy #>s_hhead
        jsr cf_ps
        lda #<s_yes
        ldy #>s_yes
        ldx cf_rel
        cpx #'N'
        bne _y
        lda #<s_no
        ldy #>s_no
_y      jsr cf_ps
        lda #<s_h2
        ldy #>s_h2
        jsr cf_ps
        lda #<cf_host
        ldy #>cf_host
        jsr cf_ps
        lda #<s_h3
        ldy #>s_h3
        jsr cf_ps
        lda #<cf_port
        ldy #>cf_port
        jsr cf_ps
        lda #<s_h4              ; the link: shown as it is now
        ldy #>s_h4
        jsr cf_ps
        ldx hs_lnk              ; the link: unknown until it is tested, then up or down
        lda cf_rel
        cmp #'N'
        bne _lo
        ldx #3
_lo     lda hs_ll,x
        ldy hs_lh,x
        jsr cf_ps
        lda #<s_test
        ldy #>s_test
        jsr cf_ps
        lda #<s_back
        ldy #>s_back
        jsr cf_ps
        lda #<hs_rows
        ldy #>hs_rows
        ldx #5
        jsr mn_set
_key    jsr mn_key
        cmp #'q'
        beq _out
        cmp #'t'
        beq _kl
        cmp #'e'
        beq _ke
        cmp #'h'
        beq _kh
        cmp #'p'
        beq _kp
        bne _key
_out    lda #$93
        jsr CHROUT
        sec
        rts
_ke     lda mn_typed            ; Y and N set it, Enter changes it
        beq _kt
        and #$DF
        cmp #'Y'
        beq _se
        cmp #'N'
        beq _se
        jmp _show
_kt     lda cf_rel
        cmp #'N'
        bne _en
        lda #'Y'
        bne _se
_en     lda #'N'
_se     sta cf_rel
        jmp _sv
_kl     lda cf_rel              ; test: connect to the relay as the board does, then let go again
        cmp #'N'
        beq _kz
        jsr cfg_apply           ; the host and port as typed now (the link uses the numbers made from them)
        jsr link_try
        bcs _lf
        jsr mux_close
        lda #1
        bne _lr
_lf     lda #2
_lr     sta hs_lnk
_kz     jmp _show
_kh     lda #<cf_host
        ldx #>cf_host
        ldy #40
        bne _ed
_kp     lda #<cf_port
        ldx #>cf_port
        ldy #5
        bne _ed
_ed     sta ZP_PTR
        stx ZP_PTR+1
        lda #0                  ; (what was tested is not what is typed now)
        sta hs_lnk
        tya
        ldx #0
        cmp #5
        bne _t
        ldx #1                  ; the ports take digits only
_t      jsr ed_edit
        bcc _show
_sv     jsr dos_dir_root        ; the machine file: only the host's relay keys change
        bcs _bad
        lda #<n_cfg
        ldy #>n_cfg
        jsr kv_load
        ldy #0
_m      sty kv_x
        ldx hs_ord,y
        bmi _md
        jsr kv_field
        bcs _bad
        ldy kv_x
        iny
        bne _m
_md     lda #<n_cfg
        ldy #>n_cfg
        jsr cf_wr
        bcs _bad
        jmp _show
_bad    lda #<s_mwr
        ldy #>s_mwr
        jsr cf_ps
        jsr wait_key
        jmp _show


        .include "cfgsave.inc"
        .include "uiutil.inc"

s_hhead .text $9E, "IP-RELAY  (host)", 13, 13, $9F, "  Enabled            : ", $05, 0
s_h2    .text 13, $9F, "  Hostname/IP addr   : ", $05, 0
s_h3    .text 13, $9F, "  Registration port  : ", $05, 0
hs_ord  .byte 1, 2, 6, 9, $FF
hs_rows .byte 2, 'e'|$80, 3, 'h'|$80, 4, 'p'|$80, 7, 't', 9, 'q'
s_h4    .text 13, $9F, "  Link               : ", $05, 0
s_lt    .text "unknown", 0
s_lok   .text $1E, "up", $9B, 0
s_ldn   .text $1C, "down", $9B, 0
s_loff  .text "off", 0
hs_ll   .byte <s_lt, <s_lok, <s_ldn, <s_loff
hs_lh   .byte >s_lt, >s_lok, >s_ldn, >s_loff
s_test  .text 13, 13, "                 ", $9B, $12, " TEST ", $92, 0
hs_lnk  .byte 0
s_back   .text 13, 13, "                 ", $9B, $12, " BACK ", $92, 0
s_kprof  .text "PROFILE", 0
s_cbrd   .text "BOARD", 0
s_title  .text $9E, "         Ultimate 64 BBS Setup", 13, 13, 0
s_host   .text $9E, "HOST", 13, $9F, "  Name          : ", $05, 0
s_hostn  .text 13, $9F, "  System folder : ", $05, 0
s_iprl   .text 13, $9F, "  IP-Relay      : ", $05, 0
s_enabled .text "Enabled   >", 0
s_disabled .text "Disabled  >", 0
s_add    .text 13, 13, 13, 13, "             ", $9B, $12, " ADD A BOARD ", $92, 13, 0
s_run    .text 13, "                  ", $9B, $12, " RUN ", $92, 13, 0
s_boards .text 13, 13, $9E, "BOARDS", 13, $9F, "  # Name     Folder               State", 13, 0
s_on     .text $1E, "on", 0
s_off    .text $1C, "off", 0
s_mwr    .text 13, $1C, "Could not write the list. Press a key.", 13, $9B, 0
s_mfull  .text 13, $1C, "No room for another board.", 13, $9B, 0
s_mnof   .text 13, $1C, "Folder not found: kept as it was.", 13, $9B, 0

s_mnrun  .text 13, $1C, "No active board: nothing to run.", 13, $9B, 0
ms_lo    .byte <s_mfull, <s_mnof, <s_mnrun
ms_hi    .byte >s_mfull, >s_mnof, >s_mnrun
bd_msg   .byte 0
bd_i     .byte 0
bd_x     .byte 0
bd_y     .byte 0
bd_w     .byte 0
bd_s     .byte 0
bd_f     .byte 0
bd_keep  .fill 41
