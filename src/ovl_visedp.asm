; ovl_visedp.asm - the visual editor for PETSCII callers (pet40 and pet80), an overlay in slot 30 (REU bank 31, see docs/overlay.md)
;
; The twin of ovl_vised.asm (read its header first): the same text store (REU bank 12, one CR after every line), the same keys
; through mode 3 (e_ovl = OVL_VISEDP, e_step = 2: op 2 = one key), the same Ctrl-X bar and Ctrl-P preview. What is different:
; - the screen has 40 or 80 columns: a row is VW = ncols - 1 characters (the terminal then never wraps by itself) and a paragraph
;   is wrapped on the screen at a space; the last screen row (24) is never written, so nothing scrolls
; - there is no cursor addressing in PETSCII: the cursor goes HOME ($13) and then down ($11) and right ($1D) as far as it has to
; - the keys come as PETSCII: Ctrl-X $18 (the bar), Ctrl-P $10 (preview), DEL $14 (backspace), INST $94 (delete), cursor keys
;   $91 $11 $9D $1D, HOME $13 (start of the message), CLR $93 (end of the row), F5 $87 / F7 $88 (page up / down), Ctrl-Y $19 (kept in
;   the text and shown as \ ). Ctrl-Q cannot be typed (it is cursor down).
; - screen row 0: the title and Ln/C status (the Ctrl-X bar replaces it while it is open), row 1: To: and Subj: for mail, rows 2-23 the text
; ovl_op: 1 begin, 2 one key, 3 resume (.V)

        .enc "none"
        .include "states.asm"
        .include "msgmac.inc"
OVL_BASE = $E000
        .include "edvars.asm"

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp vi_entry

UR_ED    = 61
VROWS    = 22                   ; text rows (screen rows 2-23)
MAXL     = 240                  ; characters in a line
v_row    = ED_ST + $D0          ; the cursor's line (1 up)
v_col    = ED_ST + $D1          ; the cursor's place in that line (0 up)
v_top    = ED_ST + $D2          ; the line shown in the first text row
v_bar    = ED_ST + $D5          ; 0, 1 the Ctrl-X bar, 2 the abort question, 3 the preview is on screen, 4 the erase question

; --- the state page and the text in the REU (as in edlib.asm) ---
ed_reu  ldx cur                 ; X = node * 32: the high byte of the node's area
        txa
        asl a
        asl a
        asl a
        asl a
        asl a
        sta reu_off+1
        lda #0
        sta reu_off
        lda #ED_BANK
        sta reu_bank
        rts
ed_state_in
        lda #RC_FETCH
        bne ed_st
ed_state_out
        lda #RC_STASH
ed_st   pha
        jsr ed_reu
        lda #<ED_ST
        sta reu_c64
        lda #>ED_ST
        sta reu_c64+1
        lda #0
        sta reu_len
        lda #1
        sta reu_len+1
        pla
        jmp reu_do
ed_load lda e_tl                ; the text into TR_BASE
        ora e_tl+1
        beq ed_rts
        lda #RC_FETCH
        bne ed_tx
ed_store
        lda #RC_STASH
ed_tx   pha
        jsr ed_reu
        inc reu_off+1           ; + $100
        lda #<TR_BASE
        sta reu_c64
        lda #>TR_BASE
        sta reu_c64+1
        lda e_tl
        sta reu_len
        lda e_tl+1
        sta reu_len+1
        pla
        jmp reu_do
ed_rts  rts
; ed_raw: A = a byte for the terminal as it is (collected in EOB)
ed_raw  ldx e_oi
        sta EOB,x
        inx
        stx e_oi
        cpx #248
        bcc _x
        jmp ed_flush
_x      rts
ed_flush
        ldx e_oi
        beq _r
        lda #0
        sta EOB,x
        sta e_oi
        ldx cur
        lda #<EOB
        ldy #>EOB
        jsr node_puts
_r      rts
e_oi    .byte 0

vi_entry
        lda #0
        sta e_oi
        ldx cur
        lda ncols,x             ; 40 or 80
        sta v_w1
        sec
        sbc #1
        sta v_vw                ; characters in a screen row
        lda ovl_op
        cmp #1
        beq vi_begin
        cmp #2
        beq vi_key
        cmp #3
        beq vi_resume
        clc
        rts

; --- begin: the caller's choice (EP Editor) decides ---
vi_begin
        ldx cur
        lda n_uidx,x
        beq _line               ; (the console has no account: the line editor)
        jsr ur_get
        lda ur_rec+UR_ED
        bne _vis
_line   lda #OVL_ED
        sta ov_ns
        lda #7
        sta ov_no
        clc
        rts
_vis    jsr ed_state_in
        ldx #0                  ; a clean state page (the mail fields from $90 stay)
        txa
_z      sta ED_ST,x
        inx
        cpx #$90
        bcc _z
        jsr vi_go
        clc
        rts

; .V in the line editor: the visual editor with the text that is there
vi_resume
        jsr ed_state_in
        jsr vi_go
        clc
        rts

; vi_go: the state page is in: the visual editor starts with the text of the state (an empty one if there is none)
vi_go   ldx cur
        lda #B_ED
        sta bstate,x
        lda #3                  ; every key comes back here
        sta e_mode
        lda #OVL_VISEDP
        sta e_ovl
        lda #2
        sta e_step
        lda #1
        sta v_row
        sta v_top
        lda #0
        sta v_col
        sta v_bar
        sta e_len
        lda e_nl
        bne _t
        lda #1
        sta e_nl
        sta e_tl                ; one empty line
        lda #0
        sta e_tl+1
        lda #13
        sta TR_BASE
        jsr ed_store
        jmp _d
_t      jsr ed_load
_d      lda #0
        sta vm_l
        lda #<s_clr
        ldy #>s_clr
        jsr v_str
        jsr v_all
        jsr v_pos
        jsr ed_flush
        jmp ed_state_out

; --- one key ---
vi_key  lda #0
        sta vm_l
        jsr ed_state_in
        jsr ed_load
        lda #0
        sta v_rd
        jsr v_event
        lda e_mode
        beq _gone               ; (left: the state is not ours any more)
        jsr v_show
        jsr ed_flush
        jsr ed_store
        jsr ed_state_out
_gone   clc
        rts

; v_event: the key in lc
v_event lda v_bar
        beq _nb
        jmp v_barkey
_nb     lda lc
        ldx #4                  ; function keys for a C64 keyboard (it has no Ctrl-letter; the console takes F1, F2, F5, F7 itself)
_fl     cmp v_fk,x
        beq _fm
        dex
        bpl _fl
        bmi _f9
_fm     lda v_fm,x
        sta lc
_f9     lda lc
        cmp #$18
        bne _k2
        lda #1                  ; Ctrl-X: the bar
        sta v_bar
        jmp v_drawbar
_k2     cmp #$10
        bne _k3
        jmp v_preview           ; Ctrl-P
_k3     cmp #$12                ; Ctrl-R: a clean repaint (and the cursor found again)
        bne _k3b
        lda #2
        sta v_rd
        lda #<s_clr
        ldy #>s_clr
        jmp v_str
_k3b    cmp #13
        bne _k4
        jmp v_enter
_k4     cmp #$14
        bne _k5
        jmp v_bs                ; DEL
_k5     cmp #$94
        bne _k6
        jmp v_delk              ; INST
_k6     cmp #$91
        bne _k7
        jmp v_up
_k7     cmp #$11
        bne _k8
        jmp v_down
_k8     cmp #$9D
        bne _k9
        jmp v_left
_k9     cmp #$1D
        bne _ka
        jmp v_right
_ka     cmp #$13
        bne _kb
        jmp v_msgtop
_kb     cmp #$93
        bne _kc
        lda #4                  ; CLR/HOME: erase the whole message (asks first)
        sta v_bar
        lda #<s_new
        ldy #>s_new
        jmp p_bar
_kc     cmp #$87
        bne _kd
        jmp v_pgup
_kd     cmp #$88
        bne _ke
        jmp v_pgdn
_ke     cmp #$19
        bne _kf
        jmp v_ch                ; Ctrl-Y
_kf     cmp #$20                ; a letter or a sign: the ASCII of it goes into lc
        bcc v_no
        cmp #$41
        bcc _ok                 ; $20-$40
        cmp #$5B
        bcc _lo                 ; $41-$5A: the letters without shift
        cmp #$61
        bcc _ok                 ; $5B-$60 as they are
        cmp #$7B
        bcc _sh                 ; $61-$7A: a terminal that sends ASCII capitals
        cmp #$A0
        bcc v_no
        cmp #$C1
        bcc _ok                 ; $A0-$C0: the Commodore graphics, kept as they are
        cmp #$DB
        bcc _up                 ; $C1-$DA: shifted letters
        cmp #$E0
        bcs v_no
        bcc _ok                 ; $DB-$DF: graphics
_up     sec
        sbc #$80
        bne _ok
_lo     clc
        adc #$20
        bne _ok
_sh     sec
        sbc #$20
_ok     sta lc
        jmp v_ch
v_no    rts

; v_line: ZP_CT = the start of the cursor's line, A = its length
v_line  lda v_row
        jsr v_seek
        jmp v_llen

; v_cwrap: the cursor's line is wrapped (v_bk, v_nr, v_ll, ZP_CT = its start) and the cursor's row in it is found (v_k, v_dc)
v_cwrap lda v_row
        jsr v_seek
        jsr v_wrap
; v_cur: the row (v_k) and the column in it (v_dc) of v_col
v_cur   ldx #0
_l      inx
        cpx v_nr
        bcs _d
        lda v_bk,x
        cmp v_col
        beq _l
        bcc _l
_d      dex
        stx v_k
        lda v_col
        sec
        sbc v_bk,x
        sta v_dc
        rts

; v_pre: before a change in the cursor's line. v_post: after it, the line (or the screen when the rows changed) is drawn again
v_pre   lda v_row
        jsr v_seek
        jsr v_wrap
        lda v_nr
        sta v_nr0
        rts
v_post  lda v_row
        jsr v_seek
        jsr v_wrap
        lda v_nr
        cmp v_nr0
        bne _f
        lda #1
        sta v_rd
        rts
_f      lda #2
        sta v_rd
        rts

; v_ch: a character at the cursor
v_ch    lda e_tl+1
        cmp #>ED_MAXTL
        bcs v_no
        jsr v_pre
        lda v_ll
        cmp #MAXL
        bcs v_no
        lda ZP_CT
        clc
        adc v_col
        sta ZP_CT
        bcc _a
        inc ZP_CT+1
_a      lda lc
        jsr v_ins
        inc v_col
        jsr v_post
        lda v_rd                ; typed at the end of the line, the rows the same: the character is only echoed
        cmp #1
        bne _x
        lda v_col
        cmp v_ll
        bne _x
        lda #3
        sta v_rd
_x      rts

v_enter lda e_nl
        cmp #ED_MAXNL
        bcs v_no
        lda e_tl+1
        cmp #>ED_MAXTL
        bcs v_no
        jsr v_line
        lda ZP_CT
        clc
        adc v_col
        sta ZP_CT
        bcc _a
        inc ZP_CT+1
_a      lda #13
        jsr v_ins
        inc e_nl
        inc v_row
        lda #0
        sta v_col
        lda #2
        sta v_rd
        rts

v_bs    lda v_col
        beq _join
        jsr v_pre
        ldx v_col
        dex
        txa
        clc
        adc ZP_CT
        sta ZP_CT
        bcc _d
        inc ZP_CT+1
_d      jsr v_del
        dec v_col
        jmp v_post
_join   lda v_row
        cmp #1
        beq v_no
        dec v_row
        lda v_row
        jsr v_joinat
        bcs _f
        sta v_col
        lda #2
        sta v_rd
        rts
_f      inc v_row
        rts

; v_joinat: A = a line: the next line is added to it. C=1: too long (or none). Otherwise A = the old length of the line
v_joinat
        cmp e_nl
        bcs _no
        jsr v_seek
        jsr v_llen
        sta v_len
        tya
        clc
        adc ZP_CT
        sta ZP_CT
        bcc _a
        inc ZP_CT+1
_a      ldy #1                  ; Y - 1 = the length of the next line
_l      lda (ZP_CT),y
        cmp #13
        beq _e
        iny
        bne _l
_e      tya
        clc
        adc v_len
        sec
        sbc #1                  ; the length of both
        cmp #MAXL
        beq _ok
        bcs _no
_ok     jsr v_del               ; the CR of the line goes
        dec e_nl
        lda v_len
        clc
        rts
_no     sec
        rts

; HOME: the start of the message
v_msgtop
        lda #1
        sta v_row
        lda #0
        sta v_col
        rts
; v_home: the start of the screen row (not on a key now). v_end (CLR): the end of the screen row
v_home  jsr v_cwrap
        ldx v_k
        lda v_bk,x
        sta v_col
        rts
v_end   jsr v_cwrap
        ldx v_k
        jsr v_rend
        sta v_col
        rts
; Up and Down: a screen row, as far across as the cursor was
v_up    jsr v_cwrap
        ldx v_k
        beq _p
        dex
        jmp v_setrow
_p      lda v_row
        cmp #1
        beq _r
        dec v_row
        lda v_row
        jsr v_seek
        jsr v_wrap
        ldx v_nr
        dex
        jmp v_setrow
_r      rts
v_down  jsr v_cwrap
        ldx v_k
        inx
        cpx v_nr
        bcc v_setrow
        lda v_row
        cmp e_nl
        bcs _r
        inc v_row
        lda v_row
        jsr v_seek
        jsr v_wrap
        ldx #0
        jmp v_setrow
_r      rts
; v_setrow: the cursor goes to row X of the wrapped line, column v_dc or the end of the row
v_setrow
        jsr v_rend
        sec
        sbc v_bk,x
        cmp v_dc
        bcc _m
        lda v_dc
_m      clc
        adc v_bk,x
        sta v_col
        rts
v_pgup  ldx #VROWS-1
_l      txa
        pha
        jsr v_up
        pla
        tax
        dex
        bne _l
        rts
v_pgdn  ldx #VROWS-1
_l      txa
        pha
        jsr v_down
        pla
        tax
        dex
        bne _l
        rts
v_left  lda v_col
        beq _p
        dec v_col
        rts
_p      lda v_row
        cmp #1
        beq _r
        dec v_row
        jsr v_line
        sta v_col
_r      rts
v_right jsr v_line
        cmp v_col
        beq _n
        inc v_col
        rts
_n      lda v_row
        cmp e_nl
        bcs _r
        inc v_row
        lda #0
        sta v_col
_r      rts

v_delk  jsr v_line
        cmp v_col
        beq _j
        jsr v_pre
        lda ZP_CT
        clc
        adc v_col
        sta ZP_CT
        bcc _a
        inc ZP_CT+1
_a      jsr v_del
        jmp v_post
_j      lda v_row               ; at the end of the line: the next one joins it
        jsr v_joinat
        bcs _r
        lda #2
        sta v_rd
_r      rts

; --- the bar (Ctrl-X) ---
v_barkey
        lda lc
        ldx v_bar
        cpx #3
        beq _redraw             ; (the preview: any key)
        cpx #2
        beq _ask
        cpx #4
        beq _nask
        and #$5F
        cmp #'A'
        beq _abort
        cmp #'S'
        beq _save
        cmp #'N'
        beq _new
        cmp #'L'
        beq _line
_redraw lda #0
        sta v_bar
        lda #2
        sta v_rd
        lda #<s_clr             ; (a clear screen: the editor is drawn on it)
        ldy #>s_clr
        jmp v_str
_line   lda #0                  ; the line editor takes the text on: a clear screen and its status line (not cut at the row's end)
        sta v_cc
        lda #255
        sta v_vw
        lda #<s_ln
        ldy #>s_ln
        jsr v_str
        lda #1
        sta v_nb
        lda e_nl
        jsr p_n3
        lda #<s_ln2
        ldy #>s_ln2
        jsr v_str
        ldx cur
        lda ncols,x
        sec
        sbc #2
        cmp #77
        bcc _c
        lda #76
_c      sta e_cols
        lda #0
        sta e_mode
        sta e_ovl
        sta v_bar
        sta e_len
        lda #2
        sta e_fl                ; (word wrap on)
        lda e_tl
        ora e_tl+1
        beq _nl
        jsr ed_store
_nl     jsr ed_flush
        jmp ed_state_out
_new    lda #4
        sta v_bar
        lda #<s_new
        ldy #>s_new
        jmp p_bar
_nask   and #$5F                ; N, Y: the text is erased, one empty line
        cmp #'Y'
        bne _redraw
        lda #1
        sta v_row
        sta v_top
        sta e_nl
        sta e_tl
        lda #0
        sta v_col
        sta e_tl+1
        lda #13
        sta TR_BASE
        jmp _redraw
_abort  lda #2
        sta v_bar
        lda #<s_ask
        ldy #>s_ask
        jmp p_bar
_ask    and #$5F
        cmp #'Y'
        bne _redraw
        jsr v_bottom
        lda #0
        sta e_mode
        sta e_ovl
        jsr ed_flush
        jsr ed_state_out
        lda e_up                ; an upload that is not saved: its file goes (ZRECV.OVL op 3)
        beq _tp
        lda #OVL_ZRECV
        sta ov_ns
        lda #3
        sta ov_no
        clc
        rts
_tp     jmp to_prompt
_save   jsr v_bottom
        jsr v_strip
        lda #0
        sta e_mode
        sta e_ovl
        sta v_bar
        lda e_tl                ; (the text is stored before the state goes: ED.OVL op 5 reads both)
        ora e_tl+1
        beq _ns
        jsr ed_store
_ns     jsr ed_flush
        jsr ed_state_out
        lda #OVL_ED
        sta ov_ns
        lda #5
        sta ov_no
        rts

; v_strip: empty lines at the end of the text go (before it is saved)
v_strip lda e_tl+1
        bne _t
        lda e_tl
        cmp #1
        bne _t
        dec e_nl                ; (only an empty line: no text)
        dec e_tl
        rts
_t      lda e_tl                ; the byte before the last one
        sec
        sbc #2
        sta ZP_CT
        lda e_tl+1
        sbc #0
        clc
        adc #>TR_BASE
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        cmp #13
        bne _r
        lda e_tl                ; two CRs in a row: the last one goes
        bne _d
        dec e_tl+1
_d      dec e_tl
        dec e_nl
        jmp v_strip
_r      rts

v_bottom
        lda #<s_bot
        ldy #>s_bot
        jmp v_str

; --- the preview: the text through MCI, on a clear screen, any key brings the editor back ---
v_preview
        lda #3
        sta v_bar
        lda #<s_bot
        ldy #>s_bot
        jsr v_str
        jsr ed_flush
        lda #<TR_BASE           ; (MCI breaks lines at a line feed and skips the CR; ^Y shows as \, the MCI command character)
        sta ZP_CT
        lda #>TR_BASE
        sta ZP_CT+1
        lda e_tl
        sta v_e
        lda e_tl+1
        sta v_e+1
_cv     lda v_e
        ora v_e+1
        beq _go
        ldy #0
        lda (ZP_CT),y
        cmp #13
        bne _c1
        lda #10
        bne _st
_c1     jsr v_shown
_st     sta (ZP_CT),y
        inc ZP_CT
        bne _nz
        inc ZP_CT+1
_nz     lda v_e
        bne _dl
        dec v_e+1
_dl     dec v_e
        jmp _cv
_go     lda #<TR_BASE
        sta ms_lo
        lda #>TR_BASE
        sta ms_hi
        lda e_tl
        sta ms_len_lo
        lda e_tl+1
        sta ms_len_hi
        ldx cur
        lda bstate,x
        sta want
        lda #1
        sta fromb
        jsr begin_screen
        jsr run_sync
        jsr ed_load             ; (the text in TR_BASE was changed for MCI)
        lda #0
        sta v_rd
        rts

; --- drawing ---
; v_show: what the key changed goes to the screen
v_show  lda v_bar
        bne _r                  ; (the bar or the preview is on screen)
        lda v_row               ; the cursor stays in the window
        cmp v_top
        bcs _a
        sta v_top
        lda #2
        sta v_rd
_a      lda v_top
        clc
        adc #VROWS-1
        cmp v_row
        bcs _w
        lda v_row
        sec
        sbc #VROWS-1
        sta v_top
        lda #2
        sta v_rd
_w      jsr v_where
        lda v_d
        cmp #VROWS
        bcc _ok
        inc v_top               ; (the lines above are wrapped: more rows than lines)
        lda #2
        sta v_rd
        bne _w
_ok     lda v_rd
        cmp #3
        bne _n3
        lda #0                  ; one character typed at the end of the line: only that is sent (the cursor is where it goes)
        sta v_cc
        lda lc
        jmp p_ch
_n3     cmp #2
        bne _n2
        jsr v_all               ; (the header has the status)
        jmp v_pos
_n2     cmp #1
        bne _n1
        jsr v_dline
_n1     jmp v_pos
_r      rts

; v_sum: v_ds = the screen rows of the lines from v_top to the cursor's line; ZP_CT = the cursor's line
v_sum   lda v_top
        jsr v_seek
        lda #0
        sta v_ds
        lda v_top
        sta v_ln
_l      lda v_ln
        cmp v_row
        bcs _d
        jsr v_wrap
        lda v_ds
        clc
        adc v_nr
        sta v_ds
        lda v_ll
        sec
        adc ZP_CT
        sta ZP_CT
        bcc _n
        inc ZP_CT+1
_n      inc v_ln
        jmp _l
_d      rts

; v_where: v_d = the screen row (0 up) of the cursor in the text rows, v_dc its column
v_where jsr v_sum
        jsr v_wrap
        jsr v_cur
        lda v_ds
        clc
        adc v_k
        sta v_d
        rts

; v_wrap: ZP_CT = a line -> v_bk = where its screen rows start (v_nr of them, v_bk[v_nr] = its length), v_ll = its length
v_wrap  jsr v_llen
        sta v_ll
        lda #0
        sta v_bk
        tax                     ; X = the row
_row    lda v_ll
        sec
        sbc v_bk,x
        cmp v_w1
        bcc _last
        lda v_bk,x              ; too long: the last space inside the row, or a break inside the word
        sta v_s0
        clc
        adc v_vw
        tay
_f      lda (ZP_CT),y
        cmp #' '
        beq _sp
        dey
        cpy v_s0
        bne _f
        lda v_bk,x
        clc
        adc v_vw
        bne _nx
_sp     tya
        clc
        adc #1
_nx     inx
        sta v_bk,x
        cpx #17
        bcc _row
_last   inx
        stx v_nr
        lda v_ll
        sta v_bk,x
        rts

; v_rend: X = a row of the wrapped line (ZP_CT) -> A = where its text ends (the space it broke at is not shown)
v_rend  inx
        cpx v_nr
        beq _l
        lda v_bk,x
        tay
        dey
        lda (ZP_CT),y
        cmp #' '
        beq _t
        lda v_bk,x
        dex
        rts
_t      tya
        dex
        rts
_l      lda v_bk,x
        dex
        rts

; v_head: HOME and the two header rows: the title and the line and column, and for mail To: and Subj:
v_head  lda #$13
        jsr ed_raw
        lda #0
        sta v_cc
        lda #<s_head
        ldy #>s_head
        jsr v_str
        jsr p_pad
        lda #$92
        jsr ed_raw
        lda #13
        jsr ed_raw
        lda #0
        sta v_cc
        lda #$9F                ; row 1 cyan
        jsr ed_raw
        lda e_pur
        beq _e
        cmp #2                  ; (2: a post to a message base, no To: and Subj: here)
        bcs _e
        lda #<s_to
        ldy #>s_to
        jsr v_str
        lda e_to
        jsr ur_get
        ldx #0
_n      stx v_si
        lda ur_rec+UR_NAME,x
        beq _nd
        jsr p_ch
        ldx v_si
        inx
        cpx #16
        bcc _n
_nd     lda #<s_sj
        ldy #>s_sj
        jsr v_str
        ldx #0
_s      stx v_si
        lda e_sub,x
        beq _e
        jsr p_ch
        ldx v_si
        inx
        cpx #24
        bcc _s
_e      jsr p_pad
        lda #13
        jsr ed_raw
        lda #5                  ; white for the text
        jmp ed_raw

; p_bar: AY = the text of the bar (reverse, on row 0)
p_bar   pha
        lda #0
        sta v_cc
        pla
        jsr v_str
        jsr p_pad
        lda #$92
        jmp ed_raw
v_drawbar
        lda #<s_bar
        ldy #>s_bar
        jmp p_bar

; v_all: the whole screen (from HOME, every row full: no clear is needed)
v_all   jsr v_head
        lda v_top
        jsr v_seek
        lda ZP_CT
        sta v_lp
        lda ZP_CT+1
        sta v_lp+1
        lda #2
        sta v_sr
        lda v_top
        sta v_ln
_l      lda v_sr
        cmp #24
        bcs _d
        lda v_ln
        cmp e_nl
        beq _t
        bcs _e
_t      jsr v_dlines
        lda v_ll                ; the next line
        sec
        adc v_lp
        sta v_lp
        bcc _n
        inc v_lp+1
_n      inc v_ln
        jmp _l
_e      lda v_sr                ; below the text: empty rows
        cmp #24
        bcs _d
        lda #0
        sta v_cc
        jsr p_endrow
        inc v_sr
        jmp _e
_d      rts

; v_dline: the cursor's line again
v_dline jsr v_sum
        lda ZP_CT
        sta v_lp
        lda ZP_CT+1
        sta v_lp+1
        lda v_ds
        clc
        adc #2
        sta v_sr
        lda #$13                ; HOME and down to that row
        jsr ed_raw
        ldx v_sr
        lda #$11
        jsr p_rep
; v_dlines: the line at v_lp is drawn from screen row v_sr down (to the last row), the cursor at the start of that row
v_dlines
        lda v_lp
        sta ZP_CT
        lda v_lp+1
        sta ZP_CT+1
        jsr v_wrap
        lda #0
        sta v_k2
_r      lda v_sr
        cmp #24
        bcs _d
        lda #0
        sta v_cc
        lda v_lp                ; (the output may have gone: the pointer comes back)
        sta ZP_CT
        lda v_lp+1
        sta ZP_CT+1
        ldx v_k2
        lda v_bk,x
        sta v_oi
        jsr v_rend
        sta v_re
_c      lda v_oi
        cmp v_re
        bcs _e
        lda v_lp
        sta ZP_CT
        lda v_lp+1
        sta ZP_CT+1
        ldy v_oi
        lda (ZP_CT),y
        jsr p_ch
        inc v_oi
        jmp _c
_e      jsr p_endrow
        inc v_sr
        inc v_k2
        lda v_k2
        cmp v_nr
        bcc _r
_d      rts

; p_endrow: the rest of the row is blank, then the next row (the last row, 23, has no carriage return: nothing scrolls)
p_endrow
        jsr p_pad
        lda v_sr
        cmp #23
        bcs _r
        lda #13
        jmp ed_raw
_r      rts

; p_pad: blanks up to the end of the row. p_padto: up to the column A
p_pad   lda v_vw
p_padto sta v_t0
_l      lda v_cc
        cmp v_t0
        bcs _r
        lda #' '
        jsr p_ch
        jmp _l
_r      rts

; v_pos: the cursor to its place: HOME, down, right
v_pos   jsr v_where
        lda #$13
        jsr ed_raw
        lda v_d
        clc
        adc #2
        tax
        lda #$11
        jsr p_rep
        ldx v_dc
        lda #$1D
        jmp p_rep

; p_rep: A = a control code, X = how many times
p_rep   sta v_c1
        stx v_c2
_l      lda v_c2
        beq _r
        lda v_c1
        jsr ed_raw
        dec v_c2
        jmp _l
_r      rts

; p_n3: A = 0-255 as three characters (leading blanks), or without them when v_nb is 1
p_n3    ldx #0
        stx v_h
        stx v_t
_h      cmp #100
        bcc _t
        sbc #100
        inc v_h
        bne _h
_t      cmp #10
        bcc _o
        sbc #10
        inc v_t
        bne _t
_o      sta v_a
        lda v_h
        beq _bh
        clc
        adc #'0'
        jsr p_ch
        jmp _dt
_bh     jsr p_bl
_dt     lda v_h
        ora v_t
        beq _bt
        lda v_t
        clc
        adc #'0'
        jsr p_ch
        jmp _do
_bt     jsr p_bl
_do     lda v_a
        clc
        adc #'0'
        ldx #0
        stx v_nb
        jmp p_ch
p_bl    lda v_nb
        bne _r
        lda #' '
        jmp p_ch
_r      rts

; p_ch: A = a stored (ASCII) byte -> the terminal's PETSCII. Characters in a row are counted (v_cc) and a full row takes no more
p_ch    jsr v_shown
        cmp #'A'
        bcc _o
        cmp #'Z'+1
        bcs _lo
        adc #$80
        bne _o
_lo     cmp #'a'
        bcc _o
        cmp #'z'+1
        bcs _o
        sbc #$1F                ; (carry clear: minus $20)
_o      cmp #$20
        bcc _raw                ; control codes and colours are not characters
        cmp #$80
        bcc _cnt
        cmp #$A0
        bcc _raw
_cnt    ldx v_cc
        cpx v_vw
        bcs _x
        inx
        stx v_cc
_raw    jmp ed_raw
_x      rts

; v_shown: A = a stored byte -> what the screen and MCI call it: ^Y is \
v_shown cmp #$19
        bne _r
        lda #'\'
_r      rts

; v_str: AY = a text (zero ended)
v_str   sta _g+1
        sty _g+2
        lda #0
        sta v_si
_l      ldx v_si
_g      lda $FFFF,x
        beq _r
        jsr p_ch
        inc v_si
        bne _l
_r      rts

; v_seek: A = a line -> ZP_CT = its place in TR_BASE
v_seek  sta v_n                 ; (vm_l / vm_p: the line the last seek ended at and its place: a seek for a later line goes on from there; v_ins, v_del and every key start forget it)
        lda vm_l
        beq _z
        cmp v_n
        beq _m
        bcs _z
_m      tax
        lda vm_p
        sta ZP_CT
        lda vm_p+1
        sta ZP_CT+1
        bne _l
_z      lda #<TR_BASE
        sta ZP_CT
        lda #>TR_BASE
        sta ZP_CT+1
        ldx #1
_l      cpx v_n
        bcs _d
_s      ldy #0
        lda (ZP_CT),y
        inc ZP_CT
        bne _i
        inc ZP_CT+1
_i      cmp #13
        bne _s
        inx
        bne _l
_d      lda v_n
        sta vm_l
        lda ZP_CT
        sta vm_p
        lda ZP_CT+1
        sta vm_p+1
        rts
vm_l    .byte 0
vm_p    .word 0

; v_llen: A = Y = the length of the line at ZP_CT
v_llen  ldy #0
_l      lda (ZP_CT),y
        cmp #13
        beq _r
        iny
        bne _l
_r      tya
        rts

; v_ins: A = a byte that goes in at ZP_CT (the rest moves up)
v_ins   pha
        lda #0
        sta vm_l
        lda #<TR_BASE
        clc
        adc e_tl
        sta v_e
        lda #>TR_BASE
        adc e_tl+1
        sta v_e+1
        lda v_e                 ; n = the bytes from the cursor to the end of the text
        sec
        sbc ZP_CT
        sta v_q
        lda v_e+1
        sbc ZP_CT+1
        sta v_q+1
        lda ZP_CT+1             ; (the bases are the cursor plus whole pages: Y runs from the last byte down)
        clc
        adc v_q+1
        sta ZP_STR+1
        lda ZP_CT
        sta ZP_STR
        clc
        adc #1
        sta ZP_SRC
        lda ZP_STR+1
        adc #0
        sta ZP_SRC+1
        ldy v_q
        beq _p
_a      dey
        lda (ZP_STR),y
        sta (ZP_SRC),y
        tya
        bne _a
_p      lda v_q+1
        beq _d
        dec ZP_STR+1
        dec ZP_SRC+1
        ldy #0
_c      dey
        lda (ZP_STR),y
        sta (ZP_SRC),y
        tya
        bne _c
        dec v_q+1
        jmp _p
_d      pla
        ldy #0
        sta (ZP_CT),y
        inc e_tl
        bne _r
        inc e_tl+1
_r      rts

; v_del: the byte at ZP_CT goes (the rest moves down)
v_del   lda #0
        sta vm_l
        lda #<TR_BASE
        clc
        adc e_tl
        sta v_e
        lda #>TR_BASE
        adc e_tl+1
        sta v_e+1
        lda ZP_CT
        sta ZP_STR              ; the target
        clc
        adc #1
        sta ZP_SRC
        lda ZP_CT+1
        sta ZP_STR+1
        adc #0
        sta ZP_SRC+1
        lda v_e                 ; n = the bytes after the one that goes
        sec
        sbc ZP_SRC
        sta v_q
        lda v_e+1
        sbc ZP_SRC+1
        sta v_q+1
_p      lda v_q+1
        beq _t
        ldy #0
_c      lda (ZP_SRC),y
        sta (ZP_STR),y
        iny
        bne _c
        inc ZP_SRC+1
        inc ZP_STR+1
        dec v_q+1
        jmp _p
_t      ldy #0
_u      cpy v_q
        beq _d
        lda (ZP_SRC),y
        sta (ZP_STR),y
        iny
        bne _u
_d      lda e_tl
        bne _w
        dec e_tl+1
_w      dec e_tl
        rts

v_fk    .byte $8A, $86, $8B, $85, $89
v_fm    .byte $18, $10, $12, $18, $12
v_vw    .byte 0                 ; characters in a screen row (ncols - 1)
v_w1    .byte 0                 ; ncols
v_cc    .byte 0                 ; characters in the row being written
v_nb    .byte 0
v_h     .byte 0
v_t     .byte 0
v_t0    .byte 0
v_c1    .byte 0
v_c2    .byte 0
v_s0    .byte 0
v_rd    .byte 0                 ; what to draw: 1 the cursor's line, 2 everything, 3 the typed character only
v_len   .byte 0
v_n     .byte 0
v_ln    .byte 0
v_a     .byte 0
v_si    .byte 0
v_e     .word 0
v_q     .word 0
v_lp    .word 0
v_ll    .byte 0                 ; the wrapped line: its length, its rows
v_nr    .byte 0
v_nr0   .byte 0
v_bk    .fill 20, 0
v_k     .byte 0                 ; the cursor's row in it and its column in the row
v_dc    .byte 0
v_k2    .byte 0
v_ds    .byte 0
v_d     .byte 0
v_sr    .byte 0
v_oi    .byte 0
v_re    .byte 0

; (the texts go through p_ch: letters become PETSCII, $12 reverse on, $92 off, $13 home, $93 clear, $05 white, $9F cyan)
s_head  .byte $12
        .text " Visual Editor  F4 Menu  F3 Preview", 0
s_to    .text " To: ", 0
s_sj    .text "  Subj: ", 0
s_bar   .byte $13, $12
        .text " A:Abort  S:Save  N:New  L:Line editor", 0
s_ask   .byte $13, $12
        .text " Abort and throw the text away? Y/N", 0
s_new   .byte $13, $12
        .text " Erase the whole message? Y/N", 0
s_ln    .byte $93, $9F
        .text "Line editor: ", 0
s_ln2   .text " lines.  .S to Save, .H for Help.", 13, $05, 0
s_bot   .byte $93, $05, 0
s_clr   .byte $93, $05, 0
