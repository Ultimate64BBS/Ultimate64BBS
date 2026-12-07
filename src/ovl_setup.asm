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
        cmp #1
        beq draw_box
        cmp #3
        beq show_file
        cmp #9
        beq st_tick             ; 9: the clock and the uptime of the status screen, in place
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
        sta cf_ex
        lda cf_read             ; the file was read: this is the first run of a board (no PROFILE yet), the file is kept and added to
        bne _go
        jsr dos_dir_root
        bcs _go
        lda #6                  ; a settings file that is there but could not be read is never written over: wait for it
        sta cf_try
_t      lda #DA_READ
        ldx #<n_cfg
        ldy #>n_cfg
        jsr dos_open
        bcc _ex
        lda JIFFY
        sta cf_a
_w      lda JIFFY
        sec
        sbc cf_a
        cmp #30
        bcc _w
        dec cf_try
        bne _t
_go     jsr cfg_save
        rts
_ex     jsr dos_close
        inc cf_ex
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
        .include "cfgsave.inc"

cfg_save
        jsr dos_dir_root        ; the machine file: SYSDIR, PROFILE, HOST, PORT, RELAY, TELNET, SSH (other lines stay)
        bcs _fail
        lda #<n_cfg
        ldy #>n_cfg
        jsr kv_load
        ldy #0
_m      sty cf_y
        ldx ms_ord,y
        bmi _md
        jsr kv_field
        bcs _fail
        ldy cf_y
        iny
        bne _m
_md     lda #<n_cfg
        ldy #>n_cfg
        jsr cf_wr
        bcs _fail
        jsr cf_roots            ; the folders as they are now saved
        lda cf_prof
        beq _nb                 ; no board yet: no profile folder either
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
_in     lda #<n_pcfg            ; NAME (the board's other keys stay)
        ldy #>n_pcfg
        jsr kv_load
        ldx #0
        jsr kv_field
        bcs _fail
        lda #<n_pcfg
        ldy #>n_pcfg
        jsr cf_wr
        bcs _fail
_nb     lda #0
        sta cf_old
        clc
        rts
_fail   sec
        rts

ms_ord  .byte 3, 4, 1, 2, 6, 7, 8, 9, $FF
cf_y    .byte 0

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
        lda #3                  ; the host view: the neutral color, and the plain title
        ldx con_host
        bne _hc
        jsr bx_col
_hc     sta bx_c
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
        lda bx_c
        sta $D800,x
        sta $D800+6*40,x
        dex
        bne _h
        lda bx_c
        sta $D800
        sta $D800+39
        sta $D800+6*40
        sta $D800+6*40+39
        ldx #0                  ; the title: the BBS name of the board when it has one, else Ultimate64 BBS
_n      lda cf_name,x
        beq _nd
        inx
        cpx #24
        bcc _n
_nd     stx bx_n
        lda con_host
        bne _std
        txa
        beq _std
        lda #36                 ; cap, space, the name, space, cap: centered
        sec
        sbc bx_n
        lsr
        tax
        lda #$73
        jsr bx_p
        lda #$20
        jsr bx_p
        ldy #0
_l      lda cf_name,y
        cmp #'a'
        bcc _k
        cmp #'{'
        bcs _k
        and #$1F
_k      jsr bx_p
        iny
        cpy bx_n
        bcc _l
        lda #$20
        jsr bx_p
        lda #$6B
        jsr bx_p
        jmp _ti
_std    ldx #TTL_N-1            ; the title, centered in the top line
_t      lda ttl_chr,x
        sta $0400+TTL_COL,x
        lda ttl_col,x
        sta $D800+TTL_COL,x
        dex
        bpl _t
_ti
        .for r = 1, r < 6, r += 1
        lda #$5D
        sta $0400+r*40
        sta $0400+r*40+39
        lda bx_c
        sta $D800+r*40
        sta $D800+r*40+39
        .next
        lda con_host            ; the host view: the callers' lines in the color of their boards
        beq _nhv
        ldx #1
_hn     stx bx_n
        lda node_state,x
        cmp #2
        bne _hx
        lda node_board,x
        cmp bd_na
        bcc _hb
        lda #0
_hb     tay
        lda bd_ai,y
        asl a
        tay
        lda bd_cc,y
        ldx bd_cc+1,y
        jsr bx_cn
        sta bx_c
        ldx bx_n
        lda #<($D800+2*40)      ; row 2 for nodes 1 and 2, row 3 for 3 and 4
        sta ZP_PTR
        lda #>($D800+2*40)
        sta ZP_PTR+1
        cpx #3
        bcc _hr
        lda #40
        sta ZP_PTR
_hr     ldy #1                  ; left half: columns 1-19, right half: 20-38
        lda #20
        sta bx_e
        txa
        and #1
        bne _hc2
        ldy #20
        lda #39
        sta bx_e
_hc2    lda bx_c
        sta (ZP_PTR),y
        iny
        cpy bx_e
        bcc _hc2
_hx     ldx bx_n
        inx
        cpx #5
        bcc _hn
_nhv    lda #11                 ; F4 Resv is not used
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
        lda con_host            ; the host view has no board to log on to: F7 Local and F8 Sysop are dark gray
        beq _nh2
        lda #11
        .for c = 19, c < 36, c += 1
        sta $D800+5*40+c
        .next
_nh2    lda local_on            ; the sysop is on the console: the keys belong to his session, so F2 View, F7 and F8 are dark gray
        beq _lg
        lda #11
        .for c = 11, c < 18, c += 1
        sta $D800+4*40+c
        .next
        .for c = 19, c < 36, c += 1
        sta $D800+5*40+c
        .next
_lg     jmp draw_up


; bx_col: A = the board's color for the frame (COLOR= of its BBS.CFG, 0-15), cyan when there is none or it is not a color
bx_col  lda cf_col
        ldx cf_col+1
bx_cn   cmp #0                  ; (A, X = the two characters)
        beq _d
        sec
        sbc #'0'
        cmp #10
        bcs _d
        cpx #0
        beq _ok
        cmp #1
        bne _d
        txa
        clc
        adc #(10-'0')&$FF
        cmp #16
        bcs _d
_ok     rts
_d      lda #3
        rts
bx_p    sta $0400,x             ; a character of the title and its color
        lda bx_c
        sta $D800,x
        inx
        rts
bx_c    .byte 3
bx_n    .byte 0
bx_e    .byte 0

        .include "viewui.asm"
        .include "ovl_reudet.inc"

; ---- op 9: the clock and the uptime of the status screen (they were in board.asm). C=1: the screen is not the status screen any more
; once a second the clock and the uptime are written over themselves (the whole screen is not drawn again:
; that made the frame, the key names and the uptime flash). A STATUS screen that has its clock somewhere else is drawn again.
st_tick:
        lda clk_ok
        beq _up
        lda $0400+40+9          ; the clock is where the stock STATUS screen has it (SUN 12/06 21:38:51 at column 3 of row 1)
        cmp #$2F
        bne _full
        lda $0400+40+15
        cmp #$3A
        bne _full
        lda $0400+80+1          ; and the screen is still the status screen: the node number of row 2 and the F of the key row
        cmp #$31
        bne _full
        lda $0400+160+1
        cmp #$46
        bne _full
        ldx #0
        ldy #0
_a      lda clk_buf,y
        jsr tk_sc2
        sta $0400+40+3,x
        inx
        iny
        cpy #4
        bcc _a
        ldy #9
_b      lda clk_buf,y
        jsr tk_sc2
        sta $0400+40+3,x
        inx
        iny
        cpy #23
        bcc _b
        jsr draw_ps
_up     jsr draw_up
        clc
        rts
_full   sec
        rts
tk_sc2   cmp #$61                ; ASCII to a screen code: a-z are $01-$1A, the rest stays
        bcc _k
        cmp #$7B
        bcs _k
        and #$1F
_k      rts

; draw_ps: the passes of the main loop in the last second, "L1234" (at most 9999) in the bottom border of the frame, then the count starts again
PS_COL = 32
draw_ps:
        lda pass_n
        sta ps_v
        lda pass_n+1
        sta ps_v+1
        lda #0
        sta pass_n
        sta pass_n+1
        lda ps_v+1
        cmp #$27
        bcc _o
        lda #$27                ; 9999
        sta ps_v+1
        lda #$0F
        sta ps_v
_o      ldx #0
_d      ldy #0
_s      lda ps_v
        sec
        sbc pw_lo,x
        sta ps_t
        lda ps_v+1
        sbc pw_hi,x
        bcc _w
        sta ps_v+1
        lda ps_t
        sta ps_v
        iny
        bne _s
_w      tya
        ora #$30
        sta $0400+240+PS_COL+1,x
        lda #15
        sta $D800+240+PS_COL+1,x
        inx
        cpx #4
        bcc _d
        lda #$0C                ; L
        sta $0400+240+PS_COL
        lda #15
        sta $D800+240+PS_COL
        rts
pw_lo       .byte <1000, 100, 10, 1
pw_hi       .byte >1000, 0, 0, 0
ps_v        .word 0
ps_t        .byte 0

up_n        .byte 0
up_txt      .fill 24, 0

; put_num: A = 0-99 as one or two digits at up_txt,x.  put_two: always two digits
put_num:
        sec
        ldy #0
_l      sbc #10
        bcc _d
        iny
        jmp _l
_d      adc #10
        pha
        tya
        beq _o
        ora #$30
        sta up_txt,x
        inx
_o      pla
        ora #$30
        sta up_txt,x
        inx
        rts
put_two:
        sec
        ldy #0
_l      sbc #10
        bcc _d
        iny
        jmp _l
_d      adc #10
        pha
        tya
        ora #$30
        sta up_txt,x
        inx
        pla
        ora #$30
        sta up_txt,x
        inx
        rts

; draw_up: "Up 0d 03:04:05" next to the clock on the first line, in screen codes
UP_COL = 22
draw_up:
        ldx #0
        lda #$55                ; U
        sta up_txt,x
        inx
        lda #$10                ; p
        sta up_txt,x
        inx
        lda #$20
        sta up_txt,x
        inx
        lda up_d
        jsr put_num
        lda #$04                ; d
        sta up_txt,x
        inx
        lda #$20
        sta up_txt,x
        inx
        lda up_h
        jsr put_two
        lda #$3A
        sta up_txt,x
        inx
        lda up_m
        jsr put_two
        lda #$3A
        sta up_txt,x
        inx
        lda up_s
        jsr put_two
        stx up_n
        ldx #0
_cp     lda up_txt,x
        sta $0400+40+UP_COL,x
        lda #15
        sta $D800+40+UP_COL,x
        inx
        cpx up_n
        bcc _cp
        rts

