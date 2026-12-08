; ovl_vised.asm - the visual ANSI editor, an overlay in slot 31 (REU bank 31, see docs/overlay.md)
;
; ED.OVL (op 1) chains here when the caller's terminal is ANSI and this overlay is in the REU; op 1 reads the caller's choice (EP:
; user record byte UR_ED, 0 line editor, 1 visual) and hands back to ED.OVL op 7 (the line editor's begin) when he wants the line editor.
; The text is the editor's: REU bank 12, one CR after every line, so mail and the dot commands see the same store. Every key comes
; here as op 2 (mode 3: e_ovl = OVL_VISED, e_step = 2); one key is: load the text, change it, store it, draw what changed.
; Screen: row 1 the header (or the Ctrl-X bar), rows 2-24 the text. Ctrl-X: Abort / Save. Ctrl-P: the text through MCI. Ctrl-Y ($19) is
; kept in the text and shown as \ (the MCI command character).
; ovl_op: 1 begin, 2 one key

        .enc "none"
        .include "states.asm"
        .include "msgmac.inc"
OVL_BASE = $E000
        .include "edvars.asm"

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp vi_entry
ED_COLOR = 0
        .include "edlib.asm"

UR_ED    = 61
VROWS    = 23                   ; text rows (screen rows 2-24)
v_row    = ED_ST + $D0          ; the cursor's line (1 up)
v_col    = ED_ST + $D1          ; the cursor's column (0 up)
v_top    = ED_ST + $D2          ; the line shown in the first text row
v_esc    = ED_ST + $D3          ; 0, 1 after ESC, 2 after ESC [
v_par    = ED_ST + $D4          ; the number of the ESC sequence
v_bar    = ED_ST + $D5          ; 0, 1 the Ctrl-X bar, 2 the abort question, 3 the preview is on screen

vi_entry
        lda #0
        sta e_oi
        lda ovl_op
        cmp #1
        beq vi_begin
        cmp #2
        beq vi_key
        clc
        rts

; --- begin ---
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
        ldx cur
        lda ncols,x
        sec
        sbc #2
        cmp #77
        bcc _c
        lda #76
_c      sta e_cols
        lda #2
        sta e_fl
        ldx cur
        lda #B_ED
        sta bstate,x
        lda #3                  ; every key comes back here
        sta e_mode
        lda #OVL_VISED
        sta e_ovl
        lda #2
        sta e_step
        lda #1
        sta v_row
        sta v_top
        sta e_nl
        sta e_tl                ; the text is one empty line
        lda #0
        sta v_col
        sta e_tl+1
        sta v_esc
        sta v_bar
        lda #13
        sta TR_BASE
        jsr ed_store
        jsr v_all
        jsr ed_flush
        jsr ed_state_out
        clc
        rts

; --- one key ---
vi_key  jsr ed_state_in
        jsr ed_load
        lda #0
        sta v_rd
        jsr v_event
        jsr v_show
        jsr ed_flush
        lda e_mode
        beq _gone               ; (left: the state is not ours any more)
        jsr ed_store
        jsr ed_state_out
_gone   clc
        rts

; v_event: the key in lc
v_event lda v_bar
        beq _nb
        jmp v_barkey
_nb     lda v_esc
        beq _n0
        jmp v_esckey
_n0     lda lc
        cmp #$1B
        bne _k1
        lda #1
        sta v_esc
        rts
_k1     cmp #$18
        bne _k2
        lda #1                  ; Ctrl-X: the bar
        sta v_bar
        jmp v_drawbar
_k2     cmp #$10
        bne _k3
        jmp v_preview           ; Ctrl-P
_k3     cmp #13
        beq v_enter
        cmp #8
        beq v_bs
        cmp #$7F
        beq v_bs
        cmp #$19
        beq v_ch
        cmp #$20
        bcc _no
        cmp #$7F
        bcs _no
        jmp v_ch
_no     rts

; v_line: ZP_CT = the start of the cursor's line, A = its length
v_line  lda v_row
        jsr v_seek
        jmp v_llen

; v_ch: a character at the cursor
v_ch    lda e_tl+1
        cmp #>ED_MAXTL
        bcs v_no
        jsr v_line
        cmp e_cols
        bcs v_no
        sta v_len
        lda ZP_CT
        clc
        adc v_col
        sta ZP_CT
        bcc _a
        inc ZP_CT+1
_a      lda lc
        jsr v_ins
        lda v_col
        cmp v_len
        inc v_col
        bcc _redraw             ; (inside the line: all of it again)
        lda lc                  ; at the end: just the character
        cmp #$19
        bne _p
        lda #'\'
_p      jsr ed_raw
        jmp v_dirty
_redraw lda #1
        sta v_rd
v_dirty rts
v_no    rts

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
        jsr v_line
        lda ZP_CT
        clc
        adc v_col
        sta ZP_CT
        bcs _c
        dec ZP_CT               ; (the byte before the cursor)
        jmp _d
_c      lda ZP_CT               ; (the add carried: ZP_CT is the low byte, one less is safe)
        bne _d0
_d0     dec ZP_CT
_d      jsr v_del
        dec v_col
        lda #1
        sta v_rd
        rts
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
_a      ldy #1                  ; the length of the next line
        sty v_n
_l      ldy v_n
        lda (ZP_CT),y
        cmp #13
        beq _e
        inc v_n
        bne _l
_e      lda v_n
        dec v_n
        clc
        adc v_len
        dec v_n
        lda v_len
        clc
        adc v_n
        cmp e_cols
        beq _ok
        bcs _no
_ok     jsr v_del               ; the CR of the line goes
        dec e_nl
        lda v_len
        clc
        rts
_no     sec
        rts

; the ESC sequences
v_esckey
        lda lc
        ldx v_esc
        cpx #1
        bne _s2
        cmp #'['
        beq _s
        cmp #'O'
        bne _x
_s      lda #2
        sta v_esc
        lda #0
        sta v_par
        rts
_x      lda #0
        sta v_esc
        rts
_s2     cmp #'0'
        bcc _l
        cmp #':'
        bcs _l
        sec
        sbc #'0'
        sta v_par
        rts
_l      cmp #';'
        beq _r
        ldx #0
        stx v_esc               ; the final letter
        cmp #'A'
        beq v_up
        cmp #'B'
        beq v_down
        cmp #'C'
        beq v_right
        cmp #'D'
        beq v_left
        cmp #'H'
        beq v_home
        cmp #'F'
        beq v_end
        cmp #'K'
        beq v_end
        cmp #'~'
        bne _r
        ldx v_par
        cpx #3
        beq v_delk
        cpx #1
        beq v_home
        cpx #7
        beq v_home
        cpx #4
        beq v_end
        cpx #8
        beq v_end
        cpx #5
        beq v_pgup
        cpx #6
        beq v_pgdn
_r      rts

v_home  lda #0
        sta v_col
        rts
v_end   jsr v_line
        sta v_col
        rts
v_up    lda v_row
        cmp #1
        beq v_clamp
        dec v_row
        jmp v_clamp
v_down  lda v_row
        cmp e_nl
        bcs v_clamp
        inc v_row
v_clamp jsr v_line              ; the column stays inside the line
        cmp v_col
        bcs _r
        sta v_col
_r      rts
v_pgup  ldx #VROWS-1
_l      jsr v_up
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
        jmp v_end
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
        sta v_len
        cmp v_col
        beq _j
        lda ZP_CT
        clc
        adc v_col
        sta ZP_CT
        bcc _a
        inc ZP_CT+1
_a      jsr v_del
        lda #1
        sta v_rd
        rts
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
        and #$5F
        cmp #'A'
        beq _abort
        cmp #'S'
        beq _save
_redraw lda #0
        sta v_bar
        lda #2
        sta v_rd
        rts
_abort  lda #2
        sta v_bar
        lda #<s_ask
        ldy #>s_ask
        jmp v_str
_ask    and #$5F
        cmp #'Y'
        bne _redraw
        jsr v_bottom
        lda #0
        sta e_mode
        sta e_ovl
        jsr ed_flush
        jsr ed_state_out
        jmp to_prompt
_save   jsr v_bottom
        jsr v_strip
        lda #0
        sta e_mode
        sta e_ovl
        sta v_bar
        jsr ed_store            ; (the text is stored before the state goes: ED.OVL op 5 reads both)
        jsr ed_flush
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
_t      lda e_tl
        ora e_tl+1
        beq _r
        lda e_tl                ; the last two bytes
        sec
        sbc #1
        tax
        lda e_tl+1
        sbc #0
        clc
        adc #>TR_BASE
        sta ZP_CT+1
        txa
        sta ZP_CT
        lda ZP_CT
        pha
        ldy #0
        lda (ZP_CT),y           ; the last byte is a CR when the text is whole
        pla
        ; the one before it
        lda ZP_CT
        bne _b
        dec ZP_CT+1
_b      dec ZP_CT
        lda (ZP_CT),y
        cmp #13
        bne _r
        dec e_tl                ; two CRs in a row: the last one goes
        lda e_tl
        cmp #$FF
        bne _d
        dec e_tl+1
_d      dec e_nl
        jmp v_strip
_r      rts

v_bottom
        lda #<s_bot
        ldy #>s_bot
        jmp v_str

; --- the preview: the text through MCI ---
v_preview
        lda #3
        sta v_bar
        lda #<s_clr
        ldy #>s_clr
        jsr v_str
        jsr ed_flush
        lda #<TR_BASE           ; ^Y shows as \ in the editor and is the command character of MCI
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
        cmp #$19
        bne _nx
        lda #'\'
        sta (ZP_CT),y
_nx     inc ZP_CT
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
        lda #<s_end
        ldy #>s_end
        jsr v_str
        jsr ed_flush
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
        bcs _b
        sta v_top
        lda #2
        sta v_rd
_b      lda v_top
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
_w      lda v_rd
        beq _p
        cmp #2
        bne _l
        jsr v_all
        rts
_l      jsr v_dline
_p      jmp v_pos
_r      rts

; v_all: the whole screen
v_all   lda #<s_head
        ldy #>s_head
        jsr v_str
        lda #0
        sta v_i
_l      lda v_i
        clc
        adc v_top
        sta v_ln
        ldx v_i
        inx
        inx
        txa
        jsr v_rowpos
        lda v_ln
        cmp e_nl
        beq _t
        bcs _e
_t      jsr v_rline
_e      lda #<s_el
        ldy #>s_el
        jsr v_str
        inc v_i
        lda v_i
        cmp #VROWS
        bcc _l
        jmp v_pos

; v_dline: the cursor's line again
v_dline lda v_row
        sec
        sbc v_top
        clc
        adc #2
        jsr v_rowpos
        lda v_row
        sta v_ln
        jsr v_rline
        lda #<s_el
        ldy #>s_el
        jmp v_str

; v_rline: line v_ln of the text as it is
v_rline lda v_ln
        jsr v_seek
        lda ZP_CT
        sta v_rp
        lda ZP_CT+1
        sta v_rp+1
_l      lda v_rp
        sta ZP_CT
        lda v_rp+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        cmp #13
        beq _r
        inc v_rp
        bne _c
        inc v_rp+1
_c      cmp #$19
        bne _p
        lda #'\'
_p      jsr ed_raw
        jmp _l
_r      rts

; v_rowpos: ESC [ A ; 1 H  (A = the screen row)
v_rowpos
        sta v_a
        lda #27
        jsr ed_raw
        lda #'['
        jsr ed_raw
        lda v_a
        jsr v_num
        lda #';'
        jsr ed_raw
        lda #'1'
        jsr ed_raw
        lda #'H'
        jmp ed_raw

; v_pos: the cursor to its place
v_pos   lda #27
        jsr ed_raw
        lda #'['
        jsr ed_raw
        lda v_row
        sec
        sbc v_top
        clc
        adc #2
        jsr v_num
        lda #';'
        jsr ed_raw
        lda v_col
        clc
        adc #1
        jsr v_num
        lda #'H'
        jmp ed_raw

; v_num: A = 0-99, printed
v_num   ldx #0
_t      cmp #10
        bcc _o
        sbc #10
        inx
        bne _t
_o      sta v_a
        txa
        beq _u
        clc
        adc #'0'
        jsr ed_raw
_u      lda v_a
        clc
        adc #'0'
        jmp ed_raw

; v_str: AY = a text (zero ended) as it is
v_str   sta _g+1
        sty _g+2
        lda #0
        sta v_si
_l      ldx v_si
_g      lda $FFFF,x
        beq _r
        jsr ed_raw
        inc v_si
        bne _l
_r      rts

v_drawbar
        lda #<s_bar
        ldy #>s_bar
        jmp v_str

; v_seek: A = a line -> ZP_CT = its place in TR_BASE
v_seek  sta v_n
        lda #<TR_BASE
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
_d      rts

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
        lda #<TR_BASE
        clc
        adc e_tl
        sta ZP_STR
        lda #>TR_BASE
        adc e_tl+1
        sta ZP_STR+1
        lda ZP_STR
        clc
        adc #1
        sta ZP_SRC
        lda ZP_STR+1
        adc #0
        sta ZP_SRC+1
_l      lda ZP_STR
        cmp ZP_CT
        bne _m
        lda ZP_STR+1
        cmp ZP_CT+1
        beq _d
_m      lda ZP_STR
        bne _a
        dec ZP_STR+1
_a      dec ZP_STR
        lda ZP_SRC
        bne _b
        dec ZP_SRC+1
_b      dec ZP_SRC
        ldy #0
        lda (ZP_STR),y
        sta (ZP_SRC),y
        jmp _l
_d      pla
        ldy #0
        sta (ZP_CT),y
        inc e_tl
        bne _r
        inc e_tl+1
_r      rts

; v_del: the byte at ZP_CT goes (the rest moves down)
v_del   lda #<TR_BASE
        clc
        adc e_tl
        sta v_e
        lda #>TR_BASE
        adc e_tl+1
        sta v_e+1
        lda ZP_CT
        sta ZP_SRC
        clc
        adc #1
        sta ZP_STR
        lda ZP_CT+1
        sta ZP_SRC+1
        adc #0
        sta ZP_STR+1
_l      lda ZP_STR
        cmp v_e
        bne _m
        lda ZP_STR+1
        cmp v_e+1
        beq _d
_m      ldy #0
        lda (ZP_STR),y
        sta (ZP_SRC),y
        inc ZP_STR
        bne _a
        inc ZP_STR+1
_a      inc ZP_SRC
        bne _l
        inc ZP_SRC+1
        jmp _l
_d      lda e_tl
        bne _t
        dec e_tl+1
_t      dec e_tl
        rts

v_rd    .byte 0                 ; what to draw: 1 the cursor's line, 2 everything
v_len   .byte 0
v_n     .byte 0
v_i     .byte 0
v_ln    .byte 0
v_a     .byte 0
v_si    .byte 0
v_e     .word 0
v_rp    .word 0

s_head  .byte 27
        .text "[0m", 27, "[1;1H", 27, "[7m"
        .text " Visual editor     Ctrl-X: Abort or Save     Ctrl-P: preview     Ctrl-Y: \\ "
        .byte 27
        .text "[K", 27, "[0m", 0
s_bar   .byte 27
        .text "[1;1H", 27, "[7m"
        .text " A: Abort    S: Save    any other key: back to the text "
        .byte 27
        .text "[K", 27, "[0m", 0
s_ask   .byte 27
        .text "[1;1H", 27, "[7m"
        .text " Abort and throw the text away?  Y/N "
        .byte 27
        .text "[K", 27, "[0m", 0
s_bot   .byte 27
        .text "[0m", 27, "[24;1H", 13, 10, 0
s_clr   .byte 27
        .text "[0m", 27, "[2J", 27, "[1;1H", 0
s_end   .byte 13, 10, 27
        .text "[7m End of the preview: press a key ", 27, "[0m", 0
s_el    .byte 27
        .text "[K", 0
