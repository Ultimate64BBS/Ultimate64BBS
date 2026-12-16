; ovl_sysui.asm - SYSUI.OVL: small services of the console and the prompt (they were in MAINT.OVL). Called with ovl_op:
;   3  the paging sound: one frame of the tune for every jiffy (pg_tick in board.asm); see sd_entry below
;   7  F1 during a local call: the status peek on and off
;  12  the prompt in an area as a breadcrumb (area_prompt in board.asm; it was in MENU.OVL)
;  15  the caller's own time (the board's clock plus his UR_TZ hours, HH:MM) into v106, for the prompt (Main: start_screen; areas: op 12)

        .enc "none"
print   .macro
        lda #<\1
        ldy #>\1
        jsr print_str
.endm
OVL_BASE = $E000

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp su_entry

su_entry
        lda ovl_op
        cmp #15
        bne _n15
        jmp su_time             ; 15: the caller's time into v106 (the Main prompt: {v106}); op 12 does it too
_n15    cmp #14
        bne _n14
        jmp hp_prompt           ; 14: the prompt after a help topic: Help/Topic (MENU.OVL hands over)
_n14    cmp #13
        bne _n13
        jmp rl_step             ; 13: the F5 reload, a step at a time (the core's reload)
_n13    cmp #12
        bne _n12
        jmp mp_run              ; 12: the prompt in an area (the core's area_prompt)
_n12    cmp #7
        beq pk_toggle           ; 7: F1 during a local call (the status peek on and off)
        cmp #3
        beq sd_entry            ; 3: the paging sound
        clc
        rts

; ---- the paging sound: one frame of the tune for every call (pg_tick). The tune is LOCAL/STORE/PAGE.SEQ, read into REU bank 10
; at start-up by INIT.OVL (sd_load); a frame: N, then N pairs (SID register, value); $FF ends the tune. sd_ptr (core) is where the next frame is.
SD_BANK  = 10
sd_entry
        lda sd_ptr              ; the frame (51 bytes at most) from the REU
        sta reu_off
        lda sd_ptr+1
        cmp #$FF
        beq _done               ; (played twice: silent until the next page)
        and #$7F                ; (bit 7 = the second time through)
        sta reu_off+1
        lda #SD_BANK
        sta reu_bank
        lda #<sd_buf
        sta reu_c64
        lda #>sd_buf
        sta reu_c64+1
        lda #51
        sta reu_len
        lda #0
        sta reu_len+1
        ldx bk_off              ; (the tune of the board of the caller who is paging: its REU bank 10 + the board's offset)
        lda sd_bk
        sta bk_off
        lda #RC_FETCH
        jsr reu_do
        stx bk_off
        lda sd_buf
        cmp #$FF
        beq _end
        cmp #26
        bcs _end                ; (not a frame: from the start again)
        sta sd_n
        ldy #1
_w      lda sd_n
        beq _adv
        dec sd_n
        ldx sd_buf,y            ; the register
        lda sd_buf+1,y          ; and its value
        sta $D400,x
        iny
        iny
        bne _w
_adv    tya                     ; the next frame follows this one
        clc
        adc sd_ptr
        sta sd_ptr
        bcc _d
        inc sd_ptr+1
_d      clc
        rts
_end    lda #0
        sta sd_ptr
        lda sd_ptr+1
        bmi _stop
        lda #$80                ; the tune starts again, once
        sta sd_ptr+1
        clc
        rts
_stop   lda #0                  ; the second time ends it: about 12 seconds in all
        sta $D418
        lda #$FF
        sta sd_ptr+1
_done   clc
        rts
sd_n    .byte 0
sd_buf  .fill 52, 0


; ---- op 7: the status peek during a local call (it was in board.asm; peek, peek_col, peek_row and pk_buf stay there)
; F1 during a local call: save the screen, show the status; F1 again puts the screen back
pk_toggle:
        lda peek
        bne _back
        lda #RC_STASH           ; the console's screen and colors go to the REU (the status screen is loaded into TR_BASE: a copy there would be lost)
        jsr peek_xfer
        jsr peek_state
        lda $D3
        sta peek_col
        lda $D6
        sta peek_row
        lda #1
        sta peek
        sta stat_dirty
        lda #$93
        jsr CHROUT
        clc
        rts
_back   lda #RC_FETCH
        jsr peek_xfer
        jsr peek_state          ; (the status screen ran on node 0: its state and registers are put back)
        lda #0
        sta peek
        lda peek_row
        sta st_goto
        lda peek_col
        sta st_gcol
        jsr cur_goto
        clc
        rts
; peek_xfer: A = RC_STASH or RC_FETCH: the screen ($0400) and the color RAM ($D800) of the console, REU bank 0 from $8000
peek_xfer:
        pha
        lda #<$0400
        sta reu_c64
        lda #>$0400
        sta reu_c64+1
        lda #0
        sta reu_off
        lda #$80
        sta reu_off+1
        lda #RB_SYSTEM
        sta reu_bank
        lda #<1000
        sta reu_len
        lda #>1000
        sta reu_len+1
        pla
        pha
        jsr reu_do
        lda #<$D800
        sta reu_c64
        lda #>$D800
        sta reu_c64+1
        lda #$84
        sta reu_off+1
        pla
        jmp reu_do
; peek_state: node 0's session state, which the status screen overwrites: the first call (the peek starts) keeps it, the second puts it back
pk_sv   .macro
        lda \1
        sta pk_buf+\2
        .endm
pk_ld   .macro
        lda pk_buf+\2
        sta \1
        .endm
peek_state:
        lda peek
        bne _put
        #pk_sv bstate, 0
        #pk_sv mc_state, 1
        #pk_sv mc_col, 2
        #pk_sv mc_flags, 3
        #pk_sv mc_indent, 4
        #pk_sv mc_inword, 5
        #pk_sv mc_kol, 6
        #pk_sv mc_pdir, 7
        #pk_sv mc_width, 8
        #pk_sv mc_olen, 9
        #pk_sv mc_ests, 10
        lda #RC_STASH
        jmp pk_regs
_put    #pk_ld bstate, 0
        #pk_ld mc_state, 1
        #pk_ld mc_col, 2
        #pk_ld mc_flags, 3
        #pk_ld mc_indent, 4
        #pk_ld mc_inword, 5
        #pk_ld mc_kol, 6
        #pk_ld mc_pdir, 7
        #pk_ld mc_width, 8
        #pk_ld mc_olen, 9
        #pk_ld mc_ests, 10
        lda #RC_FETCH
pk_regs pha                     ; the 64 registers of node 0 (the screens' own), REU bank 0 at $8800
        lda #<(RG_HI * 256)
        sta reu_c64
        lda #>(RG_HI * 256)
        sta reu_c64+1
        lda #0
        sta reu_off
        lda #$88
        sta reu_off+1
        lda #RB_SYSTEM
        sta reu_bank
        lda #64
        sta reu_len
        lda #0
        sta reu_len+1
        pla
        jmp reu_do


; mp_run (op 12): the prompt in an area as a breadcrumb: [P-Files/Games]: put at TR_BASE, ms_ points to it.
; The chain is the areas from the one the main menu opened down to this one; each shows its title (ar_title
; looks in the table of the area of node cur, so n_area is set to each area in turn and put back).
mp_run:
        jsr su_time             ; (v106: his own time, for {v106} in APC)
        jsr mp_fb
        jmp mp_run2
; hp_prompt (op 14): the text of a help topic is at MENU_BUF (ms_len_lo long: ^Q*0 path} with the path SYSTEM/HELP/<TOPIC>.TXT, or the note "No such topic.");
; the prompt is put behind it: the sections APO, "Help", APS, the topic, APC like an area's breadcrumb (Help is an area, the topic a folder in it).
hp_prompt:
        lda which               ; (mp_fb sets it to the prompt's screen: the help screen goes on after the file with its own)
        sta hn_w
        lda ms_len_lo
        clc
        adc #<MENU_BUF
        sta mp_o
        lda #>MENU_BUF
        adc #0
        sta mp_o+1
        ldy #0
        sty hn_buf              ; (no topic: the note)
        lda MENU_BUF
        cmp #$11
        bne _nt
_e      iny
        lda MENU_BUF,y
        cmp #'}'
        bne _e
        tya
        sec
        sbc #4                  ; (the ".TXT" before the })
        tay
_b      dey
        lda MENU_BUF,y
        cmp #'/'
        bne _b
        iny
        ldx #0
_c      lda MENU_BUF,y
        cmp #'.'
        beq _cd
        sta hn_buf,x
        inx
        iny
        bne _c
_cd     lda #0
        sta hn_buf,x
_nt     jsr mp_fb
        ldx #0
        jsr mp_part
        lda #<hn_help
        ldy #>hn_help
        jsr mp_title
        lda hn_buf
        beq _nn
        ldx #1
        jsr mp_part
        lda #<hn_buf
        ldy #>hn_buf
        jsr mp_title
_nn     ldx #2
        jsr mp_part
        lda hn_w
        sta which
        jmp mp_fin
hn_w    .byte 0
hn_help .null "Help"
hn_buf  .fill 10, 0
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
mp_run2 ldx cur
        lda n_area,x
        sta mp_a
        ldy #0
_c      sta mp_ch,y             ; this area, its parent, ... up to the first one
        iny
        tax
        lda ar_par,x
        bne _c
        sty mp_k
        lda #<MENU_BUF
        sta mp_o
        lda #>MENU_BUF
        sta mp_o+1
        ldx #0
        jsr mp_part
_lp     dec mp_k
        ldx mp_k
        lda mp_ch,x
        ldx cur
        sta n_area,x
        jsr ar_title
        lda al_rl
        ldy al_y
        jsr mp_title
        lda mp_k
        beq _end
        ldx #1
        jsr mp_part
        jmp _lp
_end    ldx cur
        lda mp_a
        sta n_area,x
        lda n_fold,x            ; in a folder: its title (bi_name of the node) comes last, after those of the folders it is in
        beq _nf
        jsr mp_same             ; (a base that has the title of its area is the same place: [Voting], not [Voting/Voting])
        bcs _nf
        jsr mp_stk
        ldx #1
        jsr mp_part
        lda cur
        asl a
        asl a
        asl a
        asl a
        adc cur
        adc #<bi_name
        pha
        lda #>bi_name
        adc #0
        tay
        pla
        jsr mp_title
_nf     ldx #2
        jsr mp_part
mp_fin  lda #<MENU_BUF
        sta ms_lo
        lda #>MENU_BUF
        sta ms_hi
        lda mp_o
        sec
        sbc #<MENU_BUF
        sta ms_len_lo
        lda mp_o+1
        sbc #>MENU_BUF
        sta ms_len_hi
        clc
        rts

; mp_same: C=1 when the title of the node's base (bi_name) is the title of its area
mp_same ldx cur
        lda n_area,x
        jsr ar_title
        lda al_rl
        sta ZP_STR
        lda al_y
        sta ZP_STR+1
        lda cur
        asl a
        asl a
        asl a
        asl a
        adc cur
        tax
        ldy #0
_c      lda (ZP_STR),y
        cmp bi_name,x
        bne _n
        cmp #0
        beq _y
        inx
        iny
        bne _c
_y      sec
        rts
_n      clc
        rts

; mp_stk: the titles of the folders on the stack of the node (AREALST.OVL: REU bank LST_BANK + 1, page bk_off * 4 + 48 + node), each after a separator
mp_fio  pha                     ; A = the REU command, X = the offset in the page, Y = the length, reu_c64 set
        stx reu_off
        sty reu_len
        lda #0
        sta reu_len+1
        lda bk_off
        asl a
        asl a
        clc
        adc #48
        adc cur
        sta reu_off+1
        lda #LST_BANK + 1
        sta reu_bank
        pla
        jmp reu_do
mp_stk  lda #<mp_d
        sta reu_c64
        lda #>mp_d
        sta reu_c64+1
        lda #RC_FETCH
        ldx #0
        ldy #1
        jsr mp_fio
        lda #18                 ; the title of the first entry: offset 1 + 17 (34 for each entry)
        sta mp_i
_sl     lda mp_d
        beq _sd
        dec mp_d
        ldx #1
        jsr mp_part
        lda #<mp_tb
        sta reu_c64
        lda #>mp_tb
        sta reu_c64+1
        lda #RC_FETCH
        ldx mp_i
        ldy #17
        jsr mp_fio
        lda mp_i
        clc
        adc #34
        sta mp_i
        lda #<mp_tb
        ldy #>mp_tb
        jsr mp_title
        jmp _sl
_sd     rts
mp_d    .byte 0
mp_i    .byte 0
mp_tb   = sd_buf              ; (17 bytes of a buffer another op uses)

; mp_put: AY = a zero ended text, appended at mp_o
mp_put  sta ZP_STR
        sty ZP_STR+1
        lda mp_o
        sta ZP_RG
        lda mp_o+1
        sta ZP_RG+1
        ldy #0
_p      lda (ZP_STR),y
        beq _d
        sta (ZP_RG),y
        iny
        bne _p
_d      tya
        clc
        adc mp_o
        sta mp_o
        bcc _x
        inc mp_o+1
_x      rts

; mp_part: X = 0 open, 1 between, 2 close, 3 before the number of a title "(n) name", 4 before its name -> the section APO/APS/APC/APN/APT of the bundle appended at mp_o; none: the plain text
mp_part:
        stx mp_x
        lda mp_hb
        beq _d
        lda #'A'
        sta sc_name
        lda #'P'
        sta sc_name+1
        lda mp_ltr,x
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
        bcs _d
        jmp mp_cpy
_d      ldx mp_x
        lda mp_dl,x
        ldy #>mp_dt
        jmp mp_put
mp_ltr  .byte 'O', 'S', 'C', 'N', 'T'
mp_dl   .byte <mp_dt, <mp_dt+4, <mp_dt+6, <mp_dt+9, <mp_dt+11
        .align 16
mp_dt   .byte $19, 'n', '1', 0, '/', 0, ':', ' ', 0, '(', 0, ')', ' ', 0
mp_x    .byte 0
mp_hb   .byte 0
mp_bn   .word 0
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
mp_ch   .fill 8, 0
mp_a    .byte 0
mp_k    .byte 0
mp_o    .word 0

; mp_title: AY = the title of an area, appended at mp_o. A title of the form "(n) name" is put out as "(", the section APN, the digits,
; the section APT (default ") "), the name; the sections colour the number and the name. Any other title goes out as it is.
mp_title:
        sta mp_tp
        sty mp_tp+1
        jsr mp_zs
        ldy #0
        lda (ZP_STR),y
        cmp #'('
        bne _pl
        iny
_dg     lda (ZP_STR),y
        cmp #')'
        beq _nm
        cmp #'0'
        bcc _pl
        cmp #':'
        bcs _pl
        iny
        cpy #6
        bcc _dg
_pl     lda mp_tp
        ldy mp_tp+1
        jmp mp_put
_nm     cpy #2                  ; (at least one digit)
        bcc _pl
        sty mp_y
        ldx #3
        jsr mp_part
        jsr mp_zs
        ldy #1
_cd     lda (ZP_STR),y
        cmp #')'
        beq _cz
        sta mp_nb-1,y
        iny
        bne _cd
_cz     lda #0
        sta mp_nb-1,y
        lda #<mp_nb
        ldy #>mp_nb
        jsr mp_put
        ldx #4
        jsr mp_part
        jsr mp_zs
        ldy mp_y
        iny
        lda (ZP_STR),y
        cmp #' '
        bne _nn
        iny
_nn     tya
        clc
        adc mp_tp
        pha
        lda mp_tp+1
        adc #0
        tay
        pla
        jmp mp_put
mp_zs   lda mp_tp
        sta ZP_STR
        lda mp_tp+1
        sta ZP_STR+1
        rts
mp_tp   .word 0
mp_y    .byte 0
mp_nb   .fill 6, 0

; ---- 13: the F5 reload (board.asm: reload). rl_st is the state: 0 start, 1 INIT op 0 next, 2 the palette next, 3 the report, 4 the report after the
; callers-online reload (INIT op 4 done), 20 several boards: the check, 21 the next board, 22 INIT op 6 of it, 25 the report.
; Each step ends with a request for the core in rl_rq (0 done; 1 ovl_reset + ovl_preload; 2 the palette; 3 + n INIT op n); the core does it and calls again.
rl_step lda rl_st
        cmp #20
        bcs rl_m
        cmp #4
        bcs rl_s4
        cmp #3
        bcs rl_rep
        cmp #2
        bcs rl_pal
        cmp #1
        bcs rl_i0
        lda bd_na
        cmp #2
        bcs rl_m
        ldx #1
_c      lda node_state,x
        cmp #ND_CALL
        beq rl_live
        inx
        cpx mux_nodes
        beq _c
        bcc _c
        lda #0
        sta busy_flag
        sta max_load
        sta last_load
        jsr rl_pos
        #print s_reload
        jsr scr_reset
        lda #1
        sta rl_st
        lda #1                  ; (the overlays are read again too)
        jmp rl_req
rl_i0   lda #2
        sta rl_st
        lda #3+0                ; INIT: everything (an op left over from EA or PW would run a part of it only)
        jmp rl_req
rl_pal  lda #3
        sta rl_st
        lda #2
        jmp rl_req
rl_rep  lda #13
        jsr CHROUT
rl_pt   #print s_rlthis         ; (the report stays on the screen: no redraw)
        jmp rl_check
; callers are online: only the PFiles are read again (INIT op 4), their stores in the REU stay as they are; the file cache of the screens is emptied
rl_live jsr ov_clear
        jsr rl_pos
        lda #4
        sta rl_st
        lda #3+4
        jmp rl_req
rl_s4   #print s_rllive
rl_check
        lda pf_bad
        beq _ok
        #print s_rlbad
        lda #0
        jmp rl_req
_ok     lda #32                 ; (a warning of an earlier reload is still on the screen: blank its line)
        sta rl_t
_bl     lda #' '
        jsr CHROUT
        dec rl_t
        bne _bl
        lda #13
        jsr CHROUT
        lda #0
        jmp rl_req
rl_req  sta rl_rq
        rts
rl_pos  lda #8                  ; the message goes a line below the frame
        sta st_goto
        lda #0
        sta st_gcol
        jmp cur_goto
; several boards: the host view reloads every board but only when nobody is online on any of them; a board's view reloads that board when nobody
; is on it. The overlays are shared: read again only when nobody is online on any board (rl_any).
rl_m    lda rl_st
        cmp #21
        beq rl_nb
        cmp #22
        beq rl_b6
        cmp #25
        beq rl_end
        lda #0
        sta rl_any
        sta rl_ref
        sta busy_flag
        sta rl_bi
        jsr rl_pos
        lda con_bd
        jsr rl_has              ; (rl_ref: callers on the console's board)
        lda rl_ref
        ldx con_host
        beq _bv
        lda rl_any              ; (the host view: nobody anywhere)
_bv     beq _go
        #print s_busy           ; (callers online: no reload)
        lda #0
        jmp rl_req
_go     #print s_reload
rl_nb   ldx rl_bi
        cpx bd_na
        bcs _all
        lda bd_ai,x
        ldy con_host
        bne _do                 ; (the host view: every board)
        cmp con_bd
        bne _nx
_do     jsr ctx_go
        jsr scr_reset
        lda #22
        sta rl_st
        lda #3+3
        jmp rl_req
_nx     inc rl_bi
        jmp rl_nb
_all    lda con_bd
        jsr ctx_go
        lda #25
        sta rl_st
        lda rl_any
        bne rl_end              ; (a caller on another board: the overlays stay)
        lda #1
        jmp rl_req
rl_b6   inc rl_bi
        lda #21
        sta rl_st
        lda #3+6
        jmp rl_req
rl_end  lda #13
        jsr CHROUT
        lda con_host
        beq rl_pt               ; (a board's view: this board)
        #print s_rlall
        jmp rl_check
; rl_has: A = the board (bd_tab index): rl_ref counts the callers on it, rl_any the callers on any board
rl_has  sta rl_t
        ldx #1
_k      lda node_state,x
        cmp #ND_CALL
        bne _kn
        inc rl_any
        ldy node_board,x
        lda bd_ai,y
        cmp rl_t
        bne _kn
        inc rl_ref
_kn     inx
        cpx mux_nodes
        beq _k
        bcc _k
        rts
rl_t    .byte 0
        .enc "pet"
        .cdef " @", $20
        .cdef "az", $41
        .cdef "AZ", $C1
s_rlall     .text "All boards reloaded", 13, 0
s_rlthis    .text "This board reloaded", 13, 0
s_rllive    .text "Callers online. PFiles reloaded.", 13, 0
s_rlbad     .text "A PFile did not load: restart!", 13, 0
s_reload    .text "Reloading systext...", 0
        .enc "none"

; ---- su_time: v106 = the board's clock plus the caller's own hours (EP: UR_TZ, signed, in his user record byte 60), as HH:MM
su_time lda clk_ok
        beq _r
        ldx cur
        lda n_uidx,x
        jsr ur_seek             ; only byte 60 of his record, into su_tz (ur_rec is shared: other code may hold a record there)
        lda #60
        sta reu_off
        lda #<su_tz
        sta reu_c64
        lda #>su_tz
        sta reu_c64+1
        lda #1
        sta reu_len
        lda #RC_FETCH
        jsr reu_do
        lda clk_buf+15          ; the hours of the board's clock
        and #$0F
        asl a
        sta su_t
        asl a
        asl a
        clc
        adc su_t
        sta su_t
        lda clk_buf+16
        and #$0F
        clc
        adc su_t
        clc
        adc su_tz               ; (-12 to +14 hours)
        bpl _p
        clc
        adc #24
_p      cmp #24
        bcc _o
        sbc #24
_o      ldx #'0'-1
_t      inx
        sec
        sbc #10
        bcs _t
        adc #'0'+10
        sta bi_gstr+193
        stx bi_gstr+192
        lda #':'
        sta bi_gstr+194
        lda clk_buf+18
        sta bi_gstr+195
        lda clk_buf+19
        sta bi_gstr+196
        lda #0
        sta bi_gstr+197
_r      clc
        rts
su_tz   .byte 0
su_t    .byte 0
