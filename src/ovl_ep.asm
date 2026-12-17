; ovl_ep.asm - EP, the caller's preferences, an overlay (see docs/overlay.md and docs/ep-plan.md)
;
; The command EP is "entry XEP": the core starts ED.OVL (op 1), its ed_begin sees the operand XEP and chains here with ovl_op 8.
; It runs in the editor's state (B_ED) with the editor's state page (edvars.asm), as MAIL.OVL does: a key at the table comes back
; as op 9, a key while the local time is set as op 10 (e_ovl and e_step). The texts are sections of MAIN's MODULE.TXT (#named, as
; the editor's: EPHEAD EPL1 EPL2 EPLINE EPVIS EPASK EPTIME EPPAR EPHRS EPNOCLK EPNONE), so a board can change them.

        .enc "none"
        .include "states.asm"
        .include "msgmac.inc"
OVL_BASE = $E000
        .include "edvars.asm"

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ep_entry
ED_COLOR = 1               ; ($80 + n: a colour)
        .include "edlib.asm"

ep_entry
        lda #>(ov_clc-1)        ; the ops end with rts into the core: no return address inside this window (GRID.OVL replaces it at the end)
        pha
        lda #<(ov_clc-1)
        pha
        lda ovl_op

; --- EP: the caller's preferences (the entry XEP: ED.OVL chains here with op 8, see ed_begin) ---
; Five items (1 editor, 2 main menu, 3 grid, 4 music, 5 local time; the time moved last 2026-12-17), kept in the spare bytes of the caller's user record: UR_TZ the hours his clock differs from the board's (signed, -12 to
; +14) and UR_ED the editor he wants (0 the line editor, 1 the visual one). It runs in the editor's state (B_ED) and asks for single
; keys (mode 3) as the mail overlay does: op 9 is a key at the table, op 10 a key while the local time is set.
UR_TZ    = 60
UR_ED    = 61
UR_MENU  = 62                   ; item 3: bit 0 set = the classic main menu (letters), clear = numbered; bits 1-2 item 4 (grid); bit 3 item 5: ANSI music on (clear = off, the default)
ep_tzw   = ED_ST + $D0          ; the hours being set
ep_main cmp #9
        beq ep_key
        cmp #10
        beq ep_tkey
        cmp #11
        beq tm_type
        cmp #12
        beq tm_cols
        ; op 8: begin
        jsr ed_state_in
        ldx #0
        txa
_z      sta ED_ST,x
        inx
        cpx #$90
        bcc _z
        ldx cur
        lda #B_ED
        sta bstate,x
        lda cmd_opp             ; the command TERM is "entry XEPT": the same entry, with a T behind it
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #3
        lda (ZP_STR),y
        cmp #'T'
        bne _ep
        lda #<tm_ma             ; TERM: the terminal type for this call (nothing is saved): A, S or P as a single key (op 11)
        ldy #>tm_ma
        jsr ed_msg
        lda #3
        sta e_mode
        lda #11
        jmp ep_set
_ep     jmp ep_show

; tm_type (op 11): the key for the type: A ANSI, S ASCII (both 80 columns), P PETSCII (then 40 or 80); Enter, Esc or Q leaves it as it is
tm_type jsr ed_state_in
        lda lc
        cmp #13
        beq _q
        cmp #$1B
        beq _q
        and #$5F
        cmp #'Q'
        beq _q
        ldx #TERM_ANSI
        cmp #'A'
        beq _s
        ldx #TERM_ASCII
        cmp #'S'
        beq _s
        ldx #TERM_PET
        cmp #'P'
        beq _s
        jmp ep_keep
_q      jmp ep_quit
_s      stx ED_ST + $D2         ; (kept in the state page until the columns are known)
        cpx #TERM_PET
        beq _c                  ; only PETSCII asks: 40 or 80 (ANSI and ASCII callers are taken to have 80)
        ldy #79
        bne tm_set
_c      lda #<tm_mc
        ldy #>tm_mc
        jsr ed_msg
        lda #3
        sta e_mode
        lda #12
        jmp ep_set

; tm_cols (op 12): the key for the columns: 4 or 8; then the node has its new terminal
tm_cols jsr ed_state_in
        lda lc
        cmp #13
        beq _q
        cmp #$1B
        beq _q
        and #$5F
        cmp #'Q'
        beq _q
        ldy #39
        lda lc
        cmp #'4'
        beq _a
        ldy #79
        cmp #'8'
        beq _a
        jmp ep_keep
_a      jmp tm_set
_q      jmp ep_quit
tm_set  ldx cur                 ; Y = the width - 1
        lda ED_ST + $D2
        sta nterm,x
        tya
        sta ncols,x
        jsr mu_refresh          ; (music needs an ANSI terminal)
        jmp ep_quit

; ep_load: the caller's record into ur_rec. C=1: he has no account (the console)
ep_load ldx cur
        lda n_uidx,x
        beq _no
        jsr ur_get
        clc
        rts
_no     sec
        rts

; ep_show: the screen is cleared, then the table and the question for a key
ep_show jsr ep_load
        bcc _t
        lda #<ep_mnone
        ldy #>ep_mnone
        jsr ed_msg
        jmp ep_quit
_t      lda #<ep_mh             ; (the screen is cleared by the section)
        ldy #>ep_mh
        jsr ed_msg
        ldx cur                 ; (ep_nar: 0 the hours follow the time on its line, 1 they are on a line of their own: under 60 columns)
        lda mc_width,x
        cmp #60
        lda #1
        bcc _nw
        lda #0
_nw     sta ep_nar
        bne _one
        lda #<ep_m2             ; 60 columns or more, two columns: 1) Editor, 2) Main menu / 3) Grid, 4) Music / 5) Loc Time on its own row
        ldy #>ep_m2
        jsr ed_msg
        jsr ep_v2
        lda #<ep_w3
        ldy #>ep_w3
        jsr ed_msg
        jsr ep_v3
        jsr ep_nl
        lda #<ep_m5
        ldy #>ep_m5
        jsr ed_msg
        jsr ep_v4
        lda #<ep_w4
        ldy #>ep_w4
        jsr ed_msg
        jsr ep_v5
        jsr ep_nl
        jmp _tm
_one    lda #<ep_m2             ; under 60 columns: one column             ; 1) Editor, 2) Main menu, 3) Grid, 4) Music, 5) Loc Time (the time last: its hours need the room)
        ldy #>ep_m2
        jsr ed_msg
        jsr ep_v2
        jsr ep_nl
        lda #<ep_m4
        ldy #>ep_m4
        jsr ed_msg
        jsr ep_v3
        jsr ep_nl
        lda #<ep_m5
        ldy #>ep_m5
        jsr ed_msg
        jsr ep_v4
        jsr ep_nl
        lda #<ep_m6
        ldy #>ep_m6
        jsr ed_msg
        jsr ep_v5
        jsr ep_nl
_tm     lda #<ep_m1
        ldy #>ep_m1
        jsr ed_msg
        lda ur_rec+UR_TZ
        jsr ep_ptime
        jsr ep_nl
        jsr ep_nl
        lda #<ep_m3
        ldy #>ep_m3
ep_ask  jsr ed_msg              ; a key is asked for (mode 3, op 9)
        lda #3
        sta e_mode
        lda #9
ep_set  sta e_step
        lda #OVL_EP
        sta e_ovl
        lda #0
        sta e_len
        lda #40
        sta e_cols
        jsr ed_flush
        jmp ed_state_out

ep_quit lda #13                 ; (the key that left was not echoed: a new line, so the prompt has a blank line above it)
        jsr ed_pc
        lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr ed_flush
        jsr ed_state_out
        ldx cur
        lda n_in,x
        beq _lo
        lda #4                  ; GRID.OVL op 4: the grid again when EP says Always, then the prompt
        ldx #OVL_GRID
        jmp ov_run
_lo     jmp to_prompt

; op 9: a key at the table
ep_key  jsr ed_state_in
        lda lc
        cmp #'1'
        beq _ed
        cmp #'2'
        beq _mn
        cmp #'3'
        beq _gd
        cmp #'4'
        beq _mu
        cmp #'5'
        beq _tz
        cmp #13
        beq ep_quit
        cmp #$1B
        beq ep_quit
        and #$5F
        cmp #'Q'
        beq ep_quit
        jmp ep_keep             ; any other key: asked again
_tz     jsr ep_load             ; the local time: the hours are set with = and -, Enter keeps them
        bcs ep_quit
        lda ur_rec+UR_TZ
        sta ep_tzw
        lda #13
        jsr ed_pc
        lda #<ep_mt
        ldy #>ep_mt
        jsr ed_msg
        jsr ep_tshow
        lda #3
        sta e_mode
        lda #10
        jmp ep_set
_ed     jsr ep_load
        bcs ep_quit
        lda ur_rec+UR_ED
        eor #1
        sta ur_rec+UR_ED
        jsr ep_save
        jmp ep_show
_mn     jsr ep_load
        bcs ep_quit
        lda ur_rec+UR_MENU
        eor #1
        sta ur_rec+UR_MENU
        jsr ep_save
        jmp ep_show
_mu     jsr ep_load             ; 5: Music Disabled <-> Enabled
        bcs ep_quit
        lda ur_rec+UR_MENU
        eor #8
        sta ur_rec+UR_MENU
        jsr ep_save
        jsr mu_refresh          ; (the music bit of dstate follows the choice at once)
        jmp ep_show
_gd     jsr ep_load             ; 4: Entry, Always, Never, Entry ...
        bcs ep_quit
        lda ur_rec+UR_MENU
        clc
        adc #2
        pha
        and #6
        cmp #6
        pla
        bcc _g1
        and #$F9
_g1     sta ur_rec+UR_MENU
        jsr ep_save
        jmp ep_show
ep_keep jsr ed_flush
        jmp ed_state_out

; ep_save: ur_rec goes back into the table and the file
ep_save ldx cur
        lda n_uidx,x
        jsr ur_put
        ldx cur
        lda n_uidx,x
        jmp ur_save_rec

; op 10: a key while the local time is set: = or + one hour more, - one hour less, Enter keeps it, Esc leaves it as it was
ep_tkey jsr ed_state_in
        lda lc
        cmp #'='
        beq _up
        cmp #'+'
        beq _up
        cmp #'-'
        beq _dn
        cmp #13
        beq _ok
        cmp #$1B
        beq _esc
        jmp ep_keep
_up     lda ep_tzw
        cmp #14
        beq _t
        inc ep_tzw
        jmp _t
_dn     lda ep_tzw
        cmp #$F4                ; -12
        beq _t
        dec ep_tzw
_t      jsr ep_tshow
        jsr ed_flush
        jmp ed_state_out
_ok     jsr ep_load
        bcs _esc
        lda ep_tzw
        sta ur_rec+UR_TZ
        jsr ep_save
_esc    jmp ep_show

; ep_tshow: the time with the hours being set, over the line (a carriage return without a line feed; PETSCII: return then cursor up)
ep_tshow
        lda #13
        jsr ed_raw
        ldy cur
        lda nterm,y
        cmp #TERM_PET
        bne _a
        lda #$91                ; (PETSCII: a return is a new line: cursor up goes back to the start of the line it began)
        jsr ed_raw
_a      lda #$87
        jsr ed_pc
        lda ep_tzw
        jsr ep_ptime
        lda #' '                ; (a shorter text than before is wiped)
        jsr ed_pc
        lda #' '
        jmp ed_pc

ep_nl   lda #13
        jmp ed_pc
ep_v2   lda ur_rec+UR_ED        ; the editor, the main menu and the grid: their value texts
        beq _l
        lda #<ep_mvis
        ldy #>ep_mvis
        jmp ed_msg
_l      lda #<ep_mline
        ldy #>ep_mline
        jmp ed_msg
ep_v3   lda ur_rec+UR_MENU
        and #1
        beq _nu
        lda #<ep_mcls
        ldy #>ep_mcls
        jmp ed_msg
_nu     lda #<ep_mnum
        ldy #>ep_mnum
        jmp ed_msg
ep_v5   lda ur_rec+UR_MENU
        and #8
        bne _on
        lda #<ep_mmoff
        ldy #>ep_mmoff
        jmp ed_msg
_on     lda #<ep_mmon
        ldy #>ep_mmon
        jmp ed_msg
ep_v4   lda ur_rec+UR_MENU
        lsr a
        and #3
        tax
        lda ep_gl,x
        ldy ep_gh,x
        jmp ed_msg

; ep_ptime: A = the hours (signed): the time of the board's clock that far on, as "Mon  7-Dec-2026  7:14p (+0 hours)"
ep_ptime
        sta ep_z
        lda clk_ok
        bne _ok
        lda #<ep_mnoclk
        ldy #>ep_mnoclk
        jmp ed_msg
_ok     ldx #6
        jsr ep_d2
        sta ep_yy
        ldx #9
        jsr ep_d2
        sta ep_mo
        ldx #12
        jsr ep_d2
        sta ep_dy
        ldx #15
        jsr ep_d2
        sta ep_hr
        lda #0                  ; the weekday: the first two letters of the clock's text
        sta ep_wd
_w      lda ep_wd
        sta ep_t
        asl a
        clc
        adc ep_t
        tax
        lda clk_buf
        eor ep_wdn,x
        and #$DF
        bne _n
        lda clk_buf+1
        eor ep_wdn+1,x
        and #$DF
        beq _f
_n      inc ep_wd
        lda ep_wd
        cmp #7
        bcc _w
        lda #0
        sta ep_wd
_f      lda ep_hr               ; the hours: a day back or on when they pass midnight
        clc
        adc ep_z
        bpl _p
        clc
        adc #24
        sta ep_hr
        jsr ep_prev
        jmp _pr
_p      cmp #24
        bcc _s
        sbc #24
        sta ep_hr
        jsr ep_next
        jmp _pr
_s      sta ep_hr
_pr     lda #<ep_wdn
        sta ZP_STR
        lda #>ep_wdn
        sta ZP_STR+1
        lda ep_wd
        jsr ep_p3
        lda #' '
        jsr ed_pc
        lda ep_dy
        cmp #10
        bcs _d
        lda #' '
        jsr ed_pc
_d      lda ep_dy
        jsr ed_dec
        lda #'-'
        jsr ed_pc
        lda #<ep_mon
        sta ZP_STR
        lda #>ep_mon
        sta ZP_STR+1
        lda ep_mo
        sec
        sbc #1
        jsr ep_p3
        lda #'-'
        jsr ed_pc
        lda #'2'
        jsr ed_pc
        lda #'0'
        jsr ed_pc
        lda ep_yy
        jsr ep_two
        lda #' '
        jsr ed_pc
        lda #' '
        jsr ed_pc
        lda ep_hr
        ldx #'a'
        cmp #12
        bcc _a
        ldx #'p'
        sec
        sbc #12
_a      stx ep_ap
        cmp #0
        bne _h
        lda #12
_h      jsr ed_dec
        lda #':'
        jsr ed_pc
        lda clk_buf+18
        jsr ed_pc
        lda clk_buf+19
        jsr ed_pc
        lda ep_ap
        jsr ed_pc
        lda ep_nar              ; (only in the table of EP: the time screen has room for it)
        cmp #2
        bne ep_hrs
        lda ep_hr               ; (two columns: the hours are printed by ep_hrs later; the time is always 24 characters wide: a space after a one-digit hour)
        cmp #12
        bcc _lo
        sbc #12
_lo     cmp #0
        beq _np
        cmp #10
        bcs _np
        lda #' '
        jsr ed_pc
_np     rts
ep_hrs  lda #<ep_mpl            ; "  (" and the hours, a sign first (ep_nar 0: EPPAR on the line; 1: EPPARN, a new line and the tab; 2: EPPARX, the tab only)
        ldy #>ep_mpl
        ldx ep_nar
        beq _wd
        lda #<ep_mpn
        ldy #>ep_mpn
        dex
        beq _wd
        lda #<ep_mpx
        ldy #>ep_mpx
_wd     jsr ed_msg
        lda ep_z
        bpl _sp
        lda #'-'
        jsr ed_pc
        lda ep_z
        eor #$FF
        clc
        adc #1
        jmp _nm
_sp     lda #'+'
        jsr ed_pc
        lda ep_z
_nm     jsr ed_dec
        lda #<ep_mhr
        ldy #>ep_mhr
        jmp ed_msg

; ep_d2: X = where the two digits are in clk_buf: A = their value
ep_d2   lda clk_buf,x
        and #$0F
        sta ep_t
        asl a
        asl a
        clc
        adc ep_t
        asl a
        sta ep_t
        lda clk_buf+1,x
        and #$0F
        clc
        adc ep_t
        rts
; ep_two: A = 0-99, two digits
ep_two  ldx #'0'
_l      cmp #10
        bcc _d
        sbc #10
        inx
        bne _l
_d      pha
        txa
        jsr ed_pc
        pla
        clc
        adc #'0'
        jmp ed_pc
; ep_p3: ZP_STR = a table of three letter names, A = the number: its name
ep_p3   sta ep_t
        asl a
        clc
        adc ep_t
        tay
        lda #3
        sta ep_c
_l      lda (ZP_STR),y
        jsr ed_pc
        iny
        dec ep_c
        bne _l
        rts
; ep_dim: A = the days in month ep_mo of year ep_yy
ep_dim  ldx ep_mo
        cpx #2
        bne _n
        lda ep_yy
        and #3
        bne _n
        lda #29
        rts
_n      lda ep_dm-1,x
        rts
; ep_prev: the day before (weekday, day, month, year)
ep_prev lda ep_wd
        bne _a
        lda #7
_a      sec
        sbc #1
        sta ep_wd
        dec ep_dy
        bne _r
        dec ep_mo
        bne _m
        lda #12
        sta ep_mo
        dec ep_yy
        bpl _m
        lda #99
        sta ep_yy
_m      jsr ep_dim
        sta ep_dy
_r      rts
; ep_next: the day after
ep_next inc ep_wd
        lda ep_wd
        cmp #7
        bcc _a
        lda #0
        sta ep_wd
_a      inc ep_dy
        jsr ep_dim
        cmp ep_dy
        bcs _r
        lda #1
        sta ep_dy
        inc ep_mo
        lda ep_mo
        cmp #13
        bcc _r
        lda #1
        sta ep_mo
        inc ep_yy
        lda ep_yy
        cmp #100
        bcc _r
        lda #0
        sta ep_yy
_r      rts

ep_z    .byte 0
ep_t    .byte 0
ep_c    .byte 0
ep_yy   .byte 0
ep_mo   .byte 0
ep_dy   .byte 0
ep_hr   .byte 0
ep_wd   .byte 0
ep_ap   .byte 0
ep_dm   .byte 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31
ep_wdn  .text "SunMonTueWedThuFriSat"
ep_mon  .text "JanFebMarAprMayJunJulAugSepOctNovDec"
tm_ma   #named "TERMASK"
tm_mc   #named "TERMCOL"
ep_mh   #named "EPHEAD"
ep_m1   #named "EPL1"
ep_m2   #named "EPL2"
ep_mline #named "EPLINE"
ep_mvis #named "EPVIS"
ep_m4   #named "EPL3"
ep_mnum #named "EPNUM"
ep_mcls #named "EPCLS"
ep_m3   #named "EPASK"
ep_mt   #named "EPTIME"
ep_mpl  #named "EPPAR"
ep_nar  .byte 0
ep_mpn  #named "EPPARN"
ep_mpx  #named "EPPARX"
ep_m5   #named "EPL4"
ep_m6   #named "EPL5"
ep_w3   #named "EPW3"
ep_w4   #named "EPW4"
ep_mmon #named "EPMON"
ep_mmoff #named "EPMOFF"
ep_mg0  #named "EPGE"
ep_mg1  #named "EPGA"
ep_mg2  #named "EPGN"
ep_gl   .byte <ep_mg0, <ep_mg1, <ep_mg2
ep_gh   .byte >ep_mg0, >ep_mg1, >ep_mg2
ep_mhr  #named "EPHRS"
ep_mnoclk #named "EPNOCLK"
ep_mnone #named "EPNONE"
        .include "music.inc"
msg_flush = ed_flush
MSG_DEF = SCR_DENIED        ; the messages are sections of the GLOBAL module
        .include "msg.inc"
