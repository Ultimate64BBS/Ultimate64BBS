; ovl_setup.asm - the console setup menu (F3 and the first run), an overlay (see overlay.md)
;
; Assembled for OVL_BASE and loaded into the overlay window by ovl_call. It uses the core's
; variables and routines by name (build/core.inc, made from the core build by scripts/ovl.py),
; so it is only good for the build it was made with: the header carries that build number.
;
; Entry: setup_entry (ovl_op 0 = cfg_menu: C=0 settings saved, C=1 left without saving; 1 = draw_box, 2 = show, 3 = show_file,
; 4-6 = the F2 View, viewui.asm).

        .enc "none"
OVL_BASE = $E000
CF_FIELDS = 5           ; as in config.asm
        * = OVL_BASE
        .text "OV"
        .word BUILD             ; the core build this was made for
        jmp setup_entry         ; OVL_BASE+4: the entry point

print   .macro
        lda #<\1
        ldy #>\1
        jsr print_str
.endm

; ovl_op 0: the setup menu (C=0 saved, C=1 left without saving). 1 and 2: the console status screen's frame and the
; built-in status screen (the core draws them through here: it saves resident memory)
setup_entry:
        lda ovl_op
        beq cfg_menu
        cmp #1
        beq draw_box
        cmp #3
        beq show_file
        cmp #7
        beq reu_detect          ; 7: the REU check at start-up (ovl_reudet.inc)
        cmp #8
        beq save_op             ; 8: write the settings files (the first start after an update: the old file is converted)
        cmp #4
        bcs view_op             ; 4, 5, 6: F2 View (viewui.asm)
        jmp show

save_op:
        lda #0
        sta ovl_op
        jsr cfg_save
        rts

; ovl_op 3: {*n f}: FPATH = a path below the board's folder, mc_shfl = the flags to OR in. Read the file (the folder
; of the path, the name after the last /) and show it as a screen of its own: a screen of the module that is put aside
; by the core (sw_runfile). A file that is not there shows nothing.
show_file:
        lda #0
        sta ovl_op
        ldy #0
        ldx #$FF
_s      lda FPATH,y
        beq _e
        cmp #'/'
        bne _n
        tya
        tax
_n      iny
        bne _s
_e      inx                     ; X = the first character of the name (0 when there is no folder)
        stx tmp_b
        ldy #0
_c      lda FPATH,x
        beq _cd
        cpy #SC_NAMEMAX
        bcs _x
        sta sc_name,y
        iny
        inx
        bne _c
_cd     sty sc_nlen
        lda tmp_b               ; the folder ends before the name: FPATH-1+X (an empty folder when there is none)
        beq _nf
        tax
        dex
        lda #0
        sta FPATH,x
        beq _sn
_nf     sta FPATH
_sn
        lda #9                  ; the place: the folder in FPATH, below the board's
        sta sc_mods
        lda #0
        sta sc_cwdok
        jsr scr_dyn
        php
        lda #0
        sta sc_mods
        sta sc_cwdok
        plp
        bcs _x
        ldx cur
        lda bstate,x
        sta want
        lda #0
        sta raw
        sta sw_ok               ; (the file does not wait for a key: it ends where it would)
        jsr begin_screen
        lda #0
        sta mc_shfl             ; (begin_screen has ORed it in)
        jmp run_sync
_x      lda #0
        sta mc_shfl
        rts

; ---- save: the machine file /FLASH/CONFIG/U64BBS.CFG (SYSDIR, PROFILE) and the profile's BBS.CFG (NAME, HOST, PORT); C=0 saved and read back ----
cf_put                          ; A onto the text being built
        ldx cf_o
        sta cf_buf,x
        inc cf_o
        rts

; cf_build: A = the first field, X = the end: the lines KEY=value for those fields in cf_buf
cf_build
        stx cf_hi
        sta cf_f
        lda #0
        sta cf_o
_f      lda cf_f
        asl a
        asl a
        asl a
        tay
_key    lda fkeys,y
        beq _eq
        sty cf_x
        jsr cf_put
        ldy cf_x
        iny
        bne _key
_eq     lda #'='
        jsr cf_put
        ldx cf_f
        jsr cf_fp
        ldy #0
_val    lda (ZP_PTR),y
        beq _ln
        sty cf_x
        jsr cf_put
        ldy cf_x
        iny
        bne _val
_ln     lda #13
        jsr cf_put
        lda #10
        jsr cf_put
        inc cf_f
        lda cf_f
        cmp cf_hi
        bcc _f
        rts

; cf_wr: A/Y = the file name in the current folder: write cf_buf there and read a byte back. C=1 failed
cf_wr   sta cf_a
        sty cf_a+1
        lda #DA_CREATE
        ldx cf_a
        ldy cf_a+1
        jsr dos_open
        bcs _fail
        lda #<cf_buf
        sta dos_dp
        lda #>cf_buf
        sta dos_dp+1
        lda cf_o
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        php
        jsr dos_close
        plp
        bcs _fail
        lda #DA_READ            ; read a byte back to prove the file is there
        ldx cf_a
        ldy cf_a+1
        jsr dos_open
        bcs _fail
        lda #1
        ldx #0
        jsr dos_read
        lda uci_resp_len        ; (a good read can carry a status: the byte count decides)
        pha
        jsr dos_close
        pla
        beq _fail
        clc
        rts
_fail   sec
        rts

cf_hi   .byte 0

cfg_save
        lda #3                  ; the machine file: SYSDIR and PROFILE
        ldx #5
        jsr cf_build
        jsr dos_dir_root
        bcs _fail
        lda #<n_cfg
        ldy #>n_cfg
        jsr cf_wr
        bcs _fail
        jsr cf_roots            ; the folders as they are now saved
        lda #<n_prof            ; the profile's own file: its folder is made when it is not there
        ldy #>n_prof
        jsr dos_dir
        bcc _in
        lda #<n_prof
        ldy #>n_prof
        jsr dos_mkdir
        lda #<n_prof
        ldy #>n_prof
        jsr dos_dir
        bcs _fail
_in     lda #0                  ; NAME, HOST, PORT
        ldx #3
        jsr cf_build
        lda #<n_pcfg
        ldy #>n_pcfg
        jsr cf_wr
        bcs _fail
        lda #0
        sta cf_old
        clc
        rts
_fail   sec
        rts

; ---- the console menu ----
cfg_menu
        lda #$0E                ; lower case character set
        jsr CHROUT
_show   lda #$93
        jsr CHROUT
        lda #<cf_stitle
        ldy #>cf_stitle
        jsr cf_ps
        ldx #0
_l      stx cf_p
        lda cf_ord,x            ; the settings of the BBS host first (4, 5), then those of the profile (1, 2, 3)
        sta cf_f
        lda #13
        jsr CHROUT
        ldx cf_p
        bne _h2
        lda #<cf_shost
        ldy #>cf_shost
        jsr cf_ps
        lda #13
        jsr CHROUT
        jmp _row
_h2     cpx #2
        bne _row
        lda #13
        jsr CHROUT
        lda #<cf_sprof
        ldy #>cf_sprof
        jsr cf_ps
        lda #<cf_prof
        ldy #>cf_prof
        jsr cf_ps
        lda #<cf_sclose
        ldy #>cf_sclose
        jsr cf_ps
        lda #13
        jsr CHROUT
_row    lda #$9C                ; the number in purple, the label in cyan, the value in white
        jsr CHROUT
        lda cf_p
        clc
        adc #'1'
        jsr CHROUT
        lda #$9F
        jsr CHROUT
        lda #' '
        jsr CHROUT
        ldx cf_f
        lda flab_off,x
        clc
        adc #<flabel
        sta ZP_STR
        lda #>flabel
        adc #0
        sta ZP_STR+1
        lda ZP_STR
        ldy ZP_STR+1
        jsr cf_ps
        lda #<cf_scolon
        ldy #>cf_scolon
        jsr cf_ps
        lda #$05
        jsr CHROUT
        ldx cf_f
        jsr cf_fp
        lda ZP_PTR
        ldy ZP_PTR+1
        jsr cf_ps
        lda cf_f
        cmp #4
        bne _nx
        lda cf_prof             ; a name: show where it is (below the system folder)
        cmp #'/'
        beq _nx
        lda #<cf_sopen
        ldy #>cf_sopen
        jsr cf_ps
        lda #<dos_prof
        ldy #>dos_prof
        jsr cf_ps
        lda #<cf_sclose
        ldy #>cf_sclose
        jsr cf_ps
_nx     ldx cf_p
        inx
        cpx #CF_FIELDS
        bcc _l
        lda #<cf_skeys
        ldy #>cf_skeys
        jsr cf_ps
_key    jsr GETIN
        beq _key
        and #$7F                ; shifted or not
        ora #$20
        cmp #'s'
        beq _save
        cmp #'q'
        beq _quit
        sec
        sbc #'1'
        cmp #CF_FIELDS
        bcs _key
        tax
        lda cf_ord,x            ; the number on the screen -> the setting
        sta cf_f
        jsr cf_edit
        jmp _show
_quit   lda #$0E                ; the board runs in the lower case set
        jsr CHROUT
        lda #$93
        jsr CHROUT
        sec
        rts
_save   jsr cfg_save
        bcc _ok
        lda #<cf_sfail
        ldy #>cf_sfail
        jsr cf_ps
        jsr cf_wait
        jmp _show
_ok     lda #$0E
        jsr CHROUT
        lda #$93
        jsr CHROUT
        clc
        rts

cf_wait
_w      jsr GETIN
        beq _w
        rts

; edit field cf_f
cf_edit
        lda #13
        jsr CHROUT
        lda #13
        jsr CHROUT
        lda #<cf_snew
        ldy #>cf_snew
        jsr cf_ps
        ldx cf_f
        lda fl_max,x
        sta cf_max
        lda #0
        ldx cf_f
        cpx #2
        bne _nd
        lda #1                  ; the port takes digits only
_nd     sta cf_dig
        lda #0
        sta cf_n
_k      jsr GETIN
        beq _k
        sta cf_ch
        cmp #13
        beq _end
        cmp #$14                ; DEL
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
        and #$7F                ; shifted letter: upper case ASCII
        jmp _ok
_lo     ora #$20                ; plain letter: lower case ASCII
_ok     ldx cf_n
        cpx cf_max
        bcs _k
        ldy cf_dig
        beq _st
        cmp #'0'
        bcc _k
        cmp #'9'+1
        bcs _k
_st     sta cf_in,x
        inc cf_n
        lda cf_ch
        jsr CHROUT
        jmp _k
_end    lda cf_n
        beq _keep
        ldx cf_f
        jsr cf_fp
        ldy #0
_cp     cpy cf_n
        bcs _z
        lda cf_in,y
        sta (ZP_PTR),y
        iny
        bne _cp
_z      lda #0
        sta (ZP_PTR),y
_keep   rts

; print the ASCII string at A/Y in the lower case character set
cf_ps   sta ZP_STR
        sty ZP_STR+1
        ldy #0
_p      lda (ZP_STR),y
        beq _e
        cmp #'A'
        bcc _o
        cmp #'Z'+1
        bcs _lc
        ora #$80                ; capitals are $C1-$DA
        bne _o
_lc     cmp #'a'
        bcc _o
        cmp #'z'+1
        bcs _o
        and #$DF                ; lower case letters are $41-$5A
_o      sty cf_x
        jsr CHROUT
        ldy cf_x
        iny
        bne _p
_e      rts

cf_stitle     .text $9E, "Ultimate 64 BBS Setup", 13, 0
cf_shost      .text $9E, "HOST", 0
cf_sprof      .text $9E, "PROFILE (", 0
cf_sopen      .text 13, $9F, "   (", 0
cf_sclose     .text ")", 0
cf_ord        .byte 3, 4, 0, 1, 2
cf_p          .byte 0
cf_scolon     .text $9F, " : ", 0
cf_skeys      .text 13, 13, $9C, "1-5", $9F, " change a setting", 13, $9F, "(1 and 2: used from the next start)", 13, $9C, "S", $9F, " save and go on", 13, $9C, "Q", $9F, " leave without saving", 13, 0
cf_snew       .text $9F, "New value (Enter keeps it): ", $05, 0
cf_sfail      .text 13, 13, $1C, "Could not write the settings. Press a key.", 13, 0

; ---- the console status screen (moved here from board.asm) ----
show:
        lda #$13                ; HOME
        jsr CHROUT
        lda #13
        jsr CHROUT
        jsr clock_show          ; second line: the date and time
        lda #13
        jsr CHROUT
        ldx #1
_s      stx cur
        lda #$CE                ; N (a capital in the mixed case set)
        jsr CHROUT
        lda cur
        clc
        adc #'0'
        jsr CHROUT
        lda #':'
        jsr CHROUT
        lda #' '
        jsr CHROUT
        ldx cur
        lda node_state,x
        asl a
        asl a
        asl a
        sta ti
        lda #8
        sta tn
_t      ldx ti
        lda st_text,x
        jsr CHROUT
        inc ti
        dec tn
        bne _t
        lda #13
        jsr CHROUT
        ldx cur
        inx
        cpx mux_nodes
        beq _s
        bcc _s
        #print s_calls
        lda #0
        ldx mux_calls
        jsr LINPRT
        #print s_drops
        lda #0
        ldx drop_cnt
        jsr LINPRT
        lda drop_cnt
        beq _nodrop
        lda #' '
        jsr CHROUT
        lda #'$'
        jsr CHROUT
        lda drop_err
        jsr print_hex
        lda #'/'
        jsr CHROUT
        lda drop_why
        jsr print_hex
_nodrop
        #print s_disk
        lda #0
        ldx last_load
        jsr LINPRT
        #print s_max
        lda #0
        ldx max_load
        jsr LINPRT
        lda busy_flag
        beq _nb
        cmp #2
        beq _w
        #print s_busy
        rts
_w      #print s_wait
        rts
_nb     #print s_cmenu
        rts


; draw_box: a line-drawing frame around rows 0-6, all 40 columns, in cyan
draw_box:
        lda #$70
        sta $0400
        lda #$6E
        sta $0400+39
        lda #$6D
        sta $0400+6*40
        lda #$7D
        sta $0400+6*40+39
        ldx #38
_h      lda #$40
        sta $0400,x
        sta $0400+6*40,x
        lda #3
        sta $D800,x
        sta $D800+6*40,x
        dex
        bne _h
        lda #3
        sta $D800
        sta $D800+39
        sta $D800+6*40
        sta $D800+6*40+39
        ldx #TTL_N-1            ; the title, centered in the top line
_t      lda ttl_chr,x
        sta $0400+TTL_COL,x
        lda ttl_col,x
        sta $D800+TTL_COL,x
        dex
        bpl _t
        .for r = 1, r < 6, r += 1
        lda #$5D
        sta $0400+r*40
        sta $0400+r*40+39
        lda #3
        sta $D800+r*40
        sta $D800+r*40+39
        .next
        lda #11                 ; reserved key, dark gray: F4 Resv (row 4)
        .for c = 28, c < 35, c += 1
        sta $D800+4*40+c
        .next
        jsr rl_free             ; a caller is online: setup and reload are refused, show them dark gray
        bcs _no
        lda #15                 ; ... and F2 View (look at a caller) works: normal
        .for c = 11, c < 18, c += 1
        sta $D800+4*40+c
        .next
        lda #11
        .for c = 19, c < 27, c += 1
        sta $D800+4*40+c        ; F3 Setup
        .next
        .for c = 1, c < 10, c += 1
        sta $D800+5*40+c        ; F5 Reload
        .next
        jmp loc_gray
_no     lda #11                 ; nobody to look at: F2 View is dark gray
        .for c = 11, c < 18, c += 1
        sta $D800+4*40+c
        .next
loc_gray:
        lda local_on            ; the sysop is on the console: the keys belong to his session, so F2 View, F7 and F8 are dark gray
        beq _lg
        lda #11
        .for c = 11, c < 18, c += 1
        sta $D800+4*40+c
        .next
        .for c = 19, c < 36, c += 1
        sta $D800+5*40+c
        .next
_lg     jmp draw_up

        .include "viewui.asm"
        .include "ovl_reudet.inc"
