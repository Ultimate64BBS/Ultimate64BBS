; ovl_vised.asm - the visual ANSI editor, an overlay in slot 31 (REU bank 31, see docs/overlay.md)
;
; ED.OVL (op 1) chains here when the caller's terminal is ANSI and this overlay is in the REU; op 1 reads the caller's choice (EP:
; user record byte UR_ED, 0 line editor, 1 visual) and hands back to ED.OVL op 7 (the line editor's begin) when he wants the line editor.
; The text is the editor's: REU bank 12, one CR after every line, so mail and the dot commands see the same store. Every key comes
; here as op 2 (mode 3: e_ovl = OVL_VISED, e_step = 2); one key is: load the text, change it, store it, draw what changed.
; A line is a paragraph: it is as long as the caller types it (MAXL characters) and is only wrapped on the screen, at a space, in
; rows of VW characters; no line break is put into the text (the board wraps it when it shows it).
; Screen: row 1 and 2 the header (row 1 is the Ctrl-X bar while it is open), rows 3-24 the text. Ctrl-X: Abort / Save. Ctrl-P: the text
; through MCI. Ctrl-Y ($19) and Ctrl-Q ($11) are kept in the text and shown as \ and { (the MCI command characters).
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

UR_ED    = 61
VROWS    = 22                   ; text rows (screen rows 3-24; rows 1 and 2 are the header)
VW       = 79                   ; characters in a screen row
MAXL     = 240                  ; characters in a line
v_row    = ED_ST + $D0          ; the cursor's line (1 up)
v_col    = ED_ST + $D1          ; the cursor's place in that line (0 up)
v_top    = ED_ST + $D2          ; the line shown in the first text row
v_esc    = ED_ST + $D3          ; 0, 1 after ESC, 2 after ESC [
v_par    = ED_ST + $D4          ; the number of the ESC sequence
v_bar    = ED_ST + $D5          ; 0, 1 the Ctrl-X bar, 2 the abort question, 3 the preview is on screen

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
        lda ovl_op
        cmp #1
        beq vi_begin
        cmp #2
        beq vi_key
        cmp #3
        beq vi_resume
        cmp #4
        beq vi_edit
        clc
        rts

; --- begin ---
vi_begin
        ldx cur
        lda nterm,x
        cmp #TERM_ANSI
        bne _pet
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
_pet    cmp #TERM_PET           ; a PETSCII terminal: VISEDP.OVL (it looks at the caller's choice itself)
        bne _line
        lda ovl_inreu+OVL_VISEDP
        beq _line
        lda #OVL_VISEDP
        sta ov_ns
        lda #1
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
        jsr vi_go
        clc
        rts

; op 4: the text is in the editor's page already (E n of MSGS3.OVL): the visual editor when the caller chose it (EP) and has an ANSI terminal
vi_edit ldx cur
        lda n_uidx,x
        beq _r
        jsr ur_get
        lda ur_rec+UR_ED
        bne vi_resume
_r      clc
        rts

; .V in the line editor: the visual editor with the text that is there (not for a terminal that is not ANSI)
vi_resume
        ldx cur
        lda nterm,x
        cmp #TERM_ANSI
        bne _p
        jsr ed_state_in
        jsr vi_go
_r      clc
        rts
_p      cmp #TERM_PET           ; a PETSCII caller: .V goes to VISEDP
        bne _r
        lda ovl_inreu+OVL_VISEDP
        beq _r
        lda #OVL_VISEDP
        sta ov_ns
        lda #3
        sta ov_no
        clc
        rts

; vi_go: the state page is in: the visual editor starts with the text of the state (an empty one if there is none)
vi_go   ldx cur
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
        lda #0
        sta v_col
        sta v_esc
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
_m      lda e_mode
        beq _gone               ; (left: the state is not ours any more)
        lda v_bar
        ora v_esc
        bne _sh
        jsr v_nxt               ; typed text that is queued already (a paste): taken at once, one repaint for all
        bcs _sh
        jsr v_event
        lda #2                  ; (a full repaint at the end)
        sta v_rd
        bne _m
_sh     jsr v_show
        jsr ed_flush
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
_k3     cmp #$12                ; Ctrl-R: a clean repaint (and the cursor found again)
        bne _k3b
        lda #2
        sta v_rd
        lda #<s_clr
        ldy #>s_clr
        jmp v_str
_k3b    cmp #13
        beq v_enter
        cmp #8
        beq v_bs
        cmp #$7F
        beq v_bs
        cmp #$19
        beq v_ch
        cmp #$11
        beq v_ch
        cmp #$20
        bcc v_no
        cmp #$7F
        bcs v_no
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
        jmp v_post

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
        bcc _o
        cmp #'E'
        bcs _o
_ar     jsr _mv                 ; an arrow: the same arrows that are already queued (a key held down) are taken at once, one repaint for all
        jsr v_take
        bcc _ar
        rts
_mv     lda lc
        cmp #'A'
        beq v_up
        cmp #'B'
        beq v_down
        cmp #'C'
        beq v_right
        bne v_left
_o      lda lc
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

; v_rp: X = the caller, ZP_RING = its input ring, Y = the place of the next byte
v_rp    ldx cur
        lda #0
        sta ZP_RING
        txa
        clc
        adc #RING_HI
        sta ZP_RING+1
        ldy ring_head,x
        rts
; v_nxt: the next byte of the caller's input ring is a printable character or ENTER: it is taken into lc (C=0), else C=1
v_nxt   jsr v_rp
        tya
        cmp ring_tail,x
        beq _no
        lda (ZP_RING),y
        cmp #13
        beq _t
        cmp #$20
        bcc _no
        cmp #$7F
        bcs _no
_t      sta lc
        inc ring_head,x
        clc
        rts
_no     sec
        rts
; v_take: the next three bytes of the caller's input ring are ESC [ and the letter in lc: they are taken (C=0), else C=1
v_take  jsr v_rp
        lda ring_tail,x
        sec
        sbc ring_head,x
        cmp #3
        bcc _no
        lda (ZP_RING),y
        cmp #$1B
        bne _no
        iny
        lda (ZP_RING),y
        cmp #'['
        bne _no
        iny
        lda (ZP_RING),y
        cmp lc
        bne _no
        lda ring_head,x
        clc
        adc #3
        sta ring_head,x
        clc
        rts
_no     sec
        rts
; Home and End: the start and the end of the screen row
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
        rts
_line   lda #<s_ln             ; the line editor takes the text on: a clear screen and its status line
        ldy #>s_ln
        jsr v_str
        lda e_nl
        jsr v_num
        lda #<s_ln2
        ldy #>s_ln2
        jsr v_str
        lda #0
        sta e_mode
        sta e_ovl
        sta v_bar
        sta e_len
        lda #76
        sta e_cols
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
        jmp v_str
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
        lda #<s_clr
        ldy #>s_clr
        jsr v_str
        jsr ed_flush
        lda #<TR_BASE           ; (MCI breaks lines at a line feed and skips the CR; ^Y and ^Q show as \ and {, the MCI commands)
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
        beq _p
        cmp #2
        bne _l
        jsr v_all
        jmp _p
_l      jsr v_dline
_p      jsr v_stat
        jmp v_pos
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

; v_where: v_d = the screen row (0 up) of the cursor, v_dc its column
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
        cmp #VW+1
        bcc _last
        lda v_bk,x              ; too long: the last space inside the row, or a break inside the word
        sta v_s0
        clc
        adc #VW
        tay
_f      lda (ZP_CT),y
        cmp #' '
        beq _sp
        dey
        cpy v_s0
        bne _f
        lda v_bk,x
        clc
        adc #VW
        bne _nx
_sp     tya
        clc
        adc #1
_nx     inx
        sta v_bk,x
        cpx #7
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

; v_head: the two header rows: the title, and for mail To: and Subj:, then the line and column
v_head  lda #<s_head
        ldy #>s_head
        jsr v_str
        lda e_pur
        beq v_stat
        cmp #2                  ; (2: a post to a message base, no To: and Subj: here)
        bcs v_stat
        lda #<s_to
        ldy #>s_to
        jsr v_str
        lda e_to
        jsr ur_get
        ldx #0
_n      stx v_si
        lda ur_rec+UR_NAME,x
        beq _nd
        jsr ed_raw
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
        beq v_stat
        jsr ed_raw
        ldx v_si
        inx
        cpx #24
        bcc _s
; v_stat: the right end of row 2: Line: n of m  Col: c
v_stat  lda #<s_st
        ldy #>s_st
        jsr v_str
        lda v_row
        jsr v_num
        lda #<s_of
        ldy #>s_of
        jsr v_str
        lda e_nl
        jsr v_num
        lda #<s_co
        ldy #>s_co
        jsr v_str
        lda v_col
        clc
        adc #1
        jsr v_num
        lda #<s_el
        ldy #>s_el
        jsr v_str
        lda #<s_n0
        ldy #>s_n0
        jmp v_str

; v_all: the whole screen
v_all   jsr v_head
        lda v_top
        jsr v_seek
        lda ZP_CT
        sta v_lp
        lda ZP_CT+1
        sta v_lp+1
        lda #3
        sta v_sr
        lda v_top
        sta v_ln
_l      lda v_sr
        cmp #25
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
        cmp #25
        bcs _d
        jsr v_rowpos
        lda #<s_el
        ldy #>s_el
        jsr v_str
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
        adc #3
        sta v_sr
; v_dlines: the line at v_lp is drawn from screen row v_sr down (to the last row)
v_dlines
        lda v_lp
        sta ZP_CT
        lda v_lp+1
        sta ZP_CT+1
        jsr v_wrap
        lda #0
        sta v_k2
_r      lda v_sr
        cmp #25
        bcs _d
        jsr v_rowpos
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
        jsr v_shown
        jsr ed_raw
        inc v_oi
        jmp _c
_e      lda #<s_el
        ldy #>s_el
        jsr v_str
        inc v_sr
        inc v_k2
        lda v_k2
        cmp v_nr
        bcc _r
_d      rts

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
v_pos   jsr v_where
        lda #27
        jsr ed_raw
        lda #'['
        jsr ed_raw
        lda v_d
        clc
        adc #3
        jsr v_num
        lda #';'
        jsr ed_raw
        lda v_dc
        clc
        adc #1
        jsr v_num
        lda #'H'
        jmp ed_raw

; v_num: A = 0-255, printed
v_num   ldx #0
        stx v_f
_h      cmp #100
        bcc _hd
        sbc #100
        inx
        bne _h
_hd     sta v_a
        txa
        beq _t0
        clc
        adc #'0'
        jsr ed_raw
        inc v_f
_t0     lda v_a
        ldx #0
_t      cmp #10
        bcc _o
        sbc #10
        inx
        bne _t
_o      sta v_a
        txa
        ora v_f
        beq _u
        txa
        clc
        adc #'0'
        jsr ed_raw
_u      lda v_a
        clc
        adc #'0'
        jmp ed_raw

; v_shown: A = a stored byte -> what the screen and MCI call it: ^Y is \ and ^Q is {
v_shown cmp #$19
        bne _q
        lda #'\'
        rts
_q      cmp #$11
        bne _r
        lda #'{'
_r      rts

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

v_f     .byte 0
v_s0    .byte 0
v_rd    .byte 0                 ; what to draw: 1 the cursor's line, 2 everything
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
v_bk    .fill 10, 0
v_k     .byte 0                 ; the cursor's row in it and its column in the row
v_dc    .byte 0
v_k2    .byte 0
v_ds    .byte 0
v_d     .byte 0
v_sr    .byte 0
v_oi    .byte 0
v_re    .byte 0

s_head  .byte 27
        .text "[0m", 27, "[1;1H", 27, "[1;37;44m"
        .text " Ultimate64BBS Visual Editor", 27, "[K", 27, "[1;58H", 27, "[0;36;44m"
        .text "CTRL e", 27, "[1;37;44mX", 27, "[0;36;44mit ", 27, "[1;37;44mP", 27, "[0;36;44mreview ", 27, "[2;1H", 27, "[1;36;44m", 0
s_to    .text " To: ", 0
s_sj    .text "  Subj: ", 0
s_st    .byte 27
        .text "[2;1H", 27, "[1;36;44m", 27, "[K", 27, "[2;55H", 27, "[0;37;40mLine: ", 0
s_of    .text " of ", 0
s_co    .text "  Col: ", 0
s_bar   .byte 27
        .text "[1;1H", 27, "[1;37;44m"
        .text " A: Abort    S: Save    N: New (erase message)    L: Line editor", 27, "[K", 27, "[0m", 0
s_ask   .byte 27
        .text "[1;1H", 27, "[1;37;44m"
        .text " Abort and throw the text away?  Y/N", 27, "[K", 27, "[0m", 0
s_new   .byte 27
        .text "[1;1H", 27, "[1;37;44m"
        .text " Erase the whole message?  Y/N", 27, "[K", 27, "[0m", 0
s_ln    .byte 27
        .text "[0m", 27, "[2J", 27, "[1;1H", 13, 10, 27, "[36mLine editor: ", 0
s_ln2   .text " lines.  .S to Save, .H for Help.", 27, "[0m", 13, 10, 0
s_bot   .byte 27
        .text "[0m", 27, "[2J", 27, "[1;1H", 0
s_clr   .byte 27
        .text "[0m", 27, "[2J", 27, "[1;1H", 0
s_n0    .byte 27
        .text "[0m", 0
s_el    .byte 27
        .text "[K", 0
