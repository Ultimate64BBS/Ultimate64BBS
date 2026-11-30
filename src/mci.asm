; ---------------------------------------------------------------------------
; mci.asm - C-Net style screen interpreter for Ultimate64 BBS (64tass)
;
; Runs a screen (a text file already in memory) for one node and fills that
; node's output buffer. Nothing blocks: mci_run stops when the output buffer
; is nearly full, when the screen needs something from the caller (key, yes/no,
; a pause), or when the screen ends. The caller sends the buffer (mci_send)
; and calls mci_run again on the next pass.
;
; Both C-Net command forms are understood:
;   ^Y c a     two bytes: a command letter and one argument character
;   ^Q c n ... }   (printed as {c n ...}) a letter, a number and more
; Implemented (see docs/skin.md): display codes, colors, cursor, indentation
; and word wrap, @ flags, and the script tier: labels, T tests, J jumps,
; ? yes/no, G key, W wait, V variables (registers).
;
; Needs mux.asm (node_getc, node_write, ZP_SRC) and RDTIM (the includer defines it).
; Nodes are 1 to MUX_MAXNODES.
; ---------------------------------------------------------------------------

MC_OLIMIT  = 120            ; stop filling a node's buffer here (each step adds < 130)
MC_DEFAULT_INDENT = 1       ; what ^Y:1 means (sysop default: one space)

ST_IDLE = 0
ST_RUN  = 1
ST_KEY  = 2                 ; waiting for a key (G)
ST_YN   = 3                 ; waiting for yes/no (?)
ST_WAIT = 4                 ; waiting for time to pass (W)
ST_DONE = 5                 ; the screen has finished

TERM_ASCII = 0
TERM_ANSI  = 1
TERM_PET   = 2

ZP_MP = $F9                 ; source pointer while a screen runs
ZP_OB = $F7                 ; output buffer pointer (shares ZP_DATA, never live together)
ZP_RG = $FB                 ; register block pointer (shares ZP_PTR/ZP_RING)
ZP_RB = $FD                 ; second string pointer for T (shares ZP_HOST)

OBUF_HI = $9A               ; node n's output buffer is page $9A+n
RG_HI   = $CE               ; node n's registers: $CE00 + n*$40

        .virtual $CC00
mc_state    .fill 5
mc_term     .fill 5
mc_flags    .fill 5         ; C-Net {@n} flags: 1 print codes, 2 no wrap, 8 no privileged, 64 raw
mc_col      .fill 5
mc_indent   .fill 5
mc_width    .fill 5
mc_inword   .fill 5
mc_cmp      .fill 5         ; last T: 0 equal, 1 greater, 2 less
mc_ptr_lo   .fill 5
mc_ptr_hi   .fill 5
mc_base_lo  .fill 5
mc_base_hi  .fill 5
mc_end_lo   .fill 5
mc_end_hi   .fill 5
mc_olen     .fill 5
mc_ydef     .fill 5
mc_gvar     .fill 5         ; register (0-4) that G stores the key into
mc_pdir     .fill 5         ; ^Y P n: the direction a character is printed in (1 right, 2 up, 3 down, 4 left)
mc_ests     .fill 5         ; inside an ESC [ ... sequence of the text (0 no, 1 after ESC, 2 inside): it takes no column
mc_wlo      .fill 5
; built-in variables the board sets per node before running a screen:
;   v48 = subboard number, v49 = subboard name (up to 16 chars), v81 = item number
bi_area_lo  .fill 5
bi_area_hi  .fill 5
bi_item_lo  .fill 5
bi_item_hi  .fill 5
bi_name     .fill 5*17          ; 17 bytes per node, zero terminated
; user variables: v1 = handle, v2 = real name (16 chars each), v11 = account number
bi_handle   .fill 5*17
bi_real     .fill 5*17
bi_acct_lo  .fill 5
bi_acct_hi  .fill 5
mc_whi      .fill 5
cn          .byte ?         ; node being run
olen        .byte ?
cmd         .byte ?
cmd2        .byte ?
argv        .word ?
isbr        .byte ?
tmp         .byte ?
tmp2        .byte ?
t_v1        .byte ?
t_v2        .byte ?
t_lit       .byte ?
lit         .fill 18
ms_lo       .byte ?         ; mci_start arguments: where the screen is, how long
ms_hi       .byte ?
ms_len_lo   .byte ?
ms_len_hi   .byte ?
numtmp      .word ?
mulsv       .word ?
nzero       .byte ?
jmpd        .byte ?
        .endv

; ---------------------------------------------------------------------------
; mci_term_set: X = node, A = TERM_xxx.
mci_term_set:
        sta mc_term,x
        cmp #TERM_PET
        bne _wide
        lda #39
        bne _w
_wide   lda #79
_w      sta mc_width,x
        rts

; mci_start: X = node, ms_lo/ms_hi = the screen, ms_len_lo/ms_len_hi = its
; length. The byte after the screen must be 0 (the loader adds it).
mci_start:
        stx cn
        lda ms_lo
        sta mc_base_lo,x
        sta mc_ptr_lo,x
        lda ms_hi
        sta mc_base_hi,x
        sta mc_ptr_hi,x
        lda ms_lo
        clc
        adc ms_len_lo
        sta mc_end_lo,x
        lda ms_hi
        adc ms_len_hi
        sta mc_end_hi,x
        lda #ST_RUN
        sta mc_state,x
        lda #0
        sta mc_col,x
        sta mc_indent,x
        sta mc_inword,x
        sta mc_flags,x
        sta mc_cmp,x
        sta mc_olen,x
        sta mc_ests,x
        lda #1
        sta mc_pdir,x
        jsr mc_regbase
        ldy #63
        lda #0
_clr    sta (ZP_RG),y
        dey
        bpl _clr
        ldx cn
        rts

; ---------------------------------------------------------------------------
; mci_run: X = node. Interprets until the buffer is full, the screen waits
; for the caller, or it ends. Bytes for the caller are in the node's buffer
; (mc_olen,x of them); mci_send sends them.
mci_run:
        stx cn
        lda mc_ptr_lo,x
        sta ZP_MP
        lda mc_ptr_hi,x
        sta ZP_MP+1
        lda #0
        sta ZP_OB
        txa
        clc
        adc #OBUF_HI
        sta ZP_OB+1
        lda mc_olen,x
        sta olen
        jsr mc_resume
_loop   ldx cn
        lda mc_state,x
        cmp #ST_RUN
        bne _out
        lda olen
        cmp #MC_OLIMIT
        bcs _out
        jsr mc_getb
        bcs _eof
        sta tmp                 ; the byte
        ldx cn
        lda mc_flags,x
        and #64
        bne _raw
        lda mc_flags,x
        and #1
        bne _plain              ; {@1}: print everything, interpret nothing
        lda tmp
        cmp #$19
        beq _y
        cmp #$11
        beq _q
_plain  lda tmp
        cmp #$0A
        beq _nl
        cmp #$0D
        beq _loop
        cmp #27                 ; ESC starts a raw ANSI sequence of the text (mc_char passes it on)
        beq _esc
        cmp #$20
        bcc _loop
_esc    jsr mc_char
        jmp _loop
_raw    lda tmp                 ; {@64}: bytes go out untouched, except ^Y commands
        cmp #$19
        beq _y
        jsr mc_emit
        jmp _loop
_y      jsr mc_ycmd
        jmp _loop
_q      jsr mc_qcmd
        jmp _loop
_nl     jsr mc_newline
        jmp _loop
_eof    ldx cn
        lda #ST_DONE
        sta mc_state,x
_out    ldx cn
        lda ZP_MP
        sta mc_ptr_lo,x
        lda ZP_MP+1
        sta mc_ptr_hi,x
        lda olen
        sta mc_olen,x
        rts

; mci_send: X = node. Sends what mci_run produced as one DATA frame.
mci_send:
        stx cn
        lda mc_olen,x
        beq _none
        pha
        lda #0
        sta ZP_SRC
        txa
        clc
        adc #OBUF_HI
        sta ZP_SRC+1
        pla
        ldx cn
        jsr node_write
        ldx cn
        lda #0
        sta mc_olen,x
_none   ldx cn
        rts

; ---------------------------------------------------------------------------
; source access
mc_getb:                    ; A = next source byte, C=1 at the end
        ldx cn
        lda ZP_MP+1
        cmp mc_end_hi,x
        bcc _ok
        bne _end
        lda ZP_MP
        cmp mc_end_lo,x
        bcs _end
_ok     ldy #0
        lda (ZP_MP),y
        inc ZP_MP
        bne _nz
        inc ZP_MP+1
_nz     clc
        rts
_end    sec
        rts

mc_peek:                    ; A = next source byte, not consumed (0 at the end)
        ldy #0
        lda (ZP_MP),y
        rts

mc_hexval:                  ; A = character -> A = its value as a hex digit
        cmp #'a'
        bcc _up
        sbc #$20                ; to upper case (C is set)
_up     cmp #'A'
        bcc _dig
        sec
        sbc #'A'-10
        and #15
        rts
_dig    sec
        sbc #'0'
        and #15
        rts

mc_parsenum:                ; decimal digits at the source pointer -> argv
        lda #0
        sta argv
        sta argv+1
_d      jsr mc_peek
        cmp #'0'
        bcc _x
        cmp #':'
        bcs _x
        sec
        sbc #'0'
        sta tmp
        jsr mc_mul10add
        inc ZP_MP
        bne _d
        inc ZP_MP+1
        jmp _d
_x      rts

mc_mul10add:                ; argv = argv * 10 + tmp
        lda argv
        sta mulsv
        lda argv+1
        sta mulsv+1
        asl argv
        rol argv+1
        asl argv
        rol argv+1
        clc
        lda argv
        adc mulsv
        sta argv
        lda argv+1
        adc mulsv+1
        sta argv+1
        asl argv
        rol argv+1
        clc
        lda argv
        adc tmp
        sta argv
        bcc _n
        inc argv+1
_n      rts

; ---------------------------------------------------------------------------
; output
mc_emit:                    ; A -> the node's output buffer (clobbers Y)
        ldy olen
        sta (ZP_OB),y
        inc olen
        rts

mc_esc:                     ; ESC [
        lda #27
        jsr mc_emit
        lda #'['
        jmp mc_emit

mc_newline:                 ; end of line: CR (PETSCII) or CR LF
        ldx cn
        lda mc_term,x
        cmp #TERM_PET
        beq _pet
        lda #13
        jsr mc_emit
        lda #10
        jsr mc_emit
        jmp _done
_pet    lda #13
        jsr mc_emit
_done   ldx cn
        lda #0
        sta mc_col,x
        sta mc_inword,x
        rts

mc_wrapnl:                  ; a wrapped line: new line, then the indentation
        jsr mc_newline
        ldx cn
        lda mc_indent,x
        beq _r
        sta tmp2
_s      lda #' '
        jsr mc_emit
        dec tmp2
        bne _s
        ldx cn
        lda mc_indent,x
        sta mc_col,x
_r      rts

; mc_char: A = a printable character (ASCII). Wraps words at the line width.
mc_char:
        sta tmp
        ldx cn
        lda mc_ests,x           ; a raw ANSI sequence in the text (ESC [ ... letter) goes out as it is, no column
        beq _noesc
        lda tmp
        jsr mc_emit
        ldx cn
        lda mc_ests,x
        cmp #1
        bne _csi
        lda tmp
        cmp #'['
        beq _in
        lda #0                  ; ESC and something else: the sequence is over
        sta mc_ests,x
        rts
_in     lda #2
        sta mc_ests,x
        rts
_csi    lda tmp
        cmp #$40                ; parameters and ; up to a letter ($40-$7E)
        bcc _er
        lda #0
        sta mc_ests,x
        lda tmp
        cmp #'H'                ; a cursor position: the column is not known, start counting again
        bne _er
        lda #0
        sta mc_col,x
_er     rts
_noesc  lda tmp
        cmp #27
        bne _mc1
        jsr mc_emit
        ldx cn
        lda #1
        sta mc_ests,x
        rts
_mc1    ldx cn
        lda mc_pdir,x
        cmp #1
        beq _mc2
        lda tmp                 ; printing up, down or left: no word wrap and no column
        jsr mc_xlate
        jsr mc_emit
        jmp mc_pstep
_mc2    lda tmp
        cmp #' '
        beq _space
        lda mc_inword,x
        bne _put
        lda #1
        sta mc_inword,x
        jsr mc_look             ; A = length of this word
        ldx cn
        clc
        adc mc_col,x
        cmp mc_width,x
        bcc _fits
        beq _fits
        lda mc_flags,x
        and #2
        bne _fits               ; {@2}: no wrap
        lda mc_col,x
        beq _fits               ; already at the start of a line
        jsr mc_wrapnl
_fits   lda tmp
_put    ldx cn
        lda mc_col,x
        cmp mc_width,x
        bcc _emit
        lda mc_flags,x
        and #2
        bne _emit
        jsr mc_wrapnl           ; still inside a word at the edge: break here
_emit   lda tmp
        jsr mc_xlate
        jsr mc_emit
        ldx cn
        inc mc_col,x
        jmp mc_pstep            ; (printing down, up or left: the cursor goes on from there)
_space  lda #0
        sta mc_inword,x
        lda mc_col,x
        cmp mc_width,x
        bcc _sp
        lda mc_flags,x
        and #2
        bne _sp
        jmp mc_wrapnl           ; a space past the edge becomes the line break
_sp     lda #' '
        jsr mc_emit
        ldx cn
        inc mc_col,x
        rts

mc_look:                    ; A = 1 + the word characters that follow (commands are skipped)
        ldy #0
        sty tmp2                ; printable characters counted
_l      cpy #100
        bcs _x
        lda (ZP_MP),y
        beq _x
        cmp #' '
        beq _x
        cmp #$0A
        beq _x
        cmp #$0D
        beq _x
        cmp #$19
        beq _y
        cmp #$11
        beq _q
        inc tmp2
        iny
        bne _l
_y      iny                     ; ^Y c a : three bytes, nothing printed
        lda (ZP_MP),y
        cmp #'n'                ; a newline ends the word
        beq _x
        cmp #'N'
        beq _x
        iny
        iny
        bne _l
_q      iny                     ; ^Q ... } : skip to the closing brace
        lda (ZP_MP),y
        cmp #'n'
        beq _x
        cmp #'N'
        beq _x
_qn     cpy #100
        bcs _x
        lda (ZP_MP),y
        beq _x
        iny
        cmp #'}'
        bne _qn
        beq _l
_x      lda tmp2
        clc
        adc #1
        rts

mc_xlate:                   ; ASCII -> what this node's terminal expects
        ldx cn
        ldy mc_term,x
        cpy #TERM_PET
        bne _r
        cmp #'A'
        bcc _r
        cmp #'Z'+1
        bcs _lo
        clc
        adc #$80
        rts
_lo     cmp #'a'
        bcc _r
        cmp #'z'+1
        bcs _r
        sec
        sbc #$20
_r      rts

; ---------------------------------------------------------------------------
; ^Y c a
mc_ycmd:
        lda #0
        sta isbr
        sta argv+1
        jsr mc_getb
        bcs _end
        jsr mc_upper
        sta cmd
        jsr mc_getb
        bcs _end
        sta tmp2                ; the raw argument character
        jsr mc_hexval
        sta argv
        jmp mc_dispatch
_end    rts

mc_upper:                   ; letters to upper case, others unchanged
        cmp #$C1                ; PETSCII shifted letters $C1-$DA -> $41-$5A
        bcc _a
        cmp #$DB
        bcs _a
        and #$7F
        rts
_a      cmp #'a'
        bcc _r
        cmp #'z'+1
        bcs _r
        and #$DF
_r      rts

; ^Q cmd [args] }
mc_qcmd:
        lda #1
        sta isbr
        lda #0
        sta argv
        sta argv+1
        jsr mc_getb
        bcs _end
        cmp #'0'
        bcc _cmd
        cmp #':'
        bcs _cmd
        jmp mc_skipclose        ; a bare number is a label: nothing to do here
_cmd    jsr mc_upper
        sta cmd
        cmp #'J'
        bne _notj
        jsr mc_getb             ; the jump condition letter
        jsr mc_upper
        sta cmd2
        jsr mc_skipsp
        jsr mc_parsenum
        jmp _go
_notj   cmp #'C'
        beq _hex
        cmp #'Z'
        beq _hex
        jsr mc_parsenum
        jmp _go
_hex    jsr mc_getb
        jsr mc_hexval
        sta argv
_go     lda #0
        sta jmpd
        jsr mc_dispatch
        lda jmpd
        bne _end
        jmp mc_skipclose
_end    rts

mc_skipsp:
        jsr mc_peek
        cmp #' '
        bne _x
        inc ZP_MP
        bne mc_skipsp
        inc ZP_MP+1
        jmp mc_skipsp
_x      rts

mc_skipclose:               ; past the next }
_l      jsr mc_getb
        bcs _x
        cmp #'}'
        bne _l
_x      rts

; ---------------------------------------------------------------------------
; commands: cmd = the letter, argv = the number, isbr = brace form
mc_dispatch:
        lda cmd
        cmp #'N'
        beq _n
        cmp #'C'
        beq _c
        cmp #'Z'
        beq _z
        cmp #'Q'
        beq _q
        cmp #'R'
        beq _r
        cmp #'U'
        beq _u
        cmp #'O'
        beq _o
        cmp #'F'
        beq _f
        cmp #'H'
        beq _h
        cmp #'B'
        beq _b
        cmp #':'
        beq _ind
        cmp #'.'
        beq _tab
        cmp #'@'
        beq _env
        cmp #'?'
        beq _yn
        cmp #'G'
        beq _g
        cmp #'W'
        beq _w
        cmp #'T'
        beq _t
        cmp #'J'
        beq _j
        cmp #'V'
        beq _v
        cmp #'^'
        beq _up
        cmp #'!'
        beq _dn
        cmp #'>'
        beq _rt
        cmp #'<'
        beq _lf
        cmp #'P'
        beq _p
        rts                     ; the rest (K, A, S, ...) is ignored for now
_p      jmp mc_c_p
_n      jmp mc_c_n
_c      jmp mc_color
_z      jmp mc_bg
_q      jmp mc_c_q
_r      jmp mc_c_r
_u      jmp mc_c_u
_o      jmp mc_c_o
_f      jmp mc_c_f
_h      jmp mc_c_h
_b      jmp mc_c_b
_ind    jmp mc_c_ind
_tab    jmp mc_c_tab
_env    jmp mc_c_env
_yn     jmp mc_c_yn
_g      jmp mc_c_g
_w      jmp mc_c_w
_t      jmp mc_c_t
_j      jmp mc_c_j
_v      jmp mc_c_v
_up     lda #'A'
        ldy #$91
        jmp mc_cursor
_dn     lda #'B'
        ldy #$11
        jmp mc_cursor
_rt     lda #'C'
        ldy #$1D
        jmp mc_cursor
_lf     lda #'D'
        ldy #$9D
        jmp mc_cursor

; cursor moves: A = ANSI letter, Y = PETSCII code, argv = count
mc_cursor:
        sta cmd2
        sty tmp2
        ldx cn
        lda mc_term,x
        cmp #TERM_ANSI
        beq _ansi
        cmp #TERM_PET
        bne _x
        lda argv
        beq _x
        sta tmp
_p      lda tmp2
        jsr mc_emit
        dec tmp
        bne _p
_x      rts
_ansi   lda argv
        beq _x
        jsr mc_esc
        lda argv
        jsr mc_emit_dec
        lda cmd2
        jmp mc_emit

mc_emit_dec:                ; A = 0-255 -> decimal digits into the buffer
        sta tmp
        lda #0
        sta nzero
        ldy #0
_h      lda tmp
        cmp #100
        bcc _hd
        sbc #100
        sta tmp
        iny
        bne _h
_hd     tya
        beq _t
        clc
        adc #'0'
        jsr mc_emit
        lda #1
        sta nzero
_t      ldy #0
_t1     lda tmp
        cmp #10
        bcc _td
        sbc #10
        sta tmp
        iny
        bne _t1
_td     tya
        bne _tp
        lda nzero
        beq _u
_tp     tya
        clc
        adc #'0'
        jsr mc_emit
_u      lda tmp
        clc
        adc #'0'
        jmp mc_emit

; N: newlines
mc_c_n:
        lda argv
        beq _x
        cmp #20
        bcc _ok
        lda #20
_ok     sta tmp2
_l      jsr mc_newline
        dec tmp2
        bne _l
_x      rts

; C: text color (0-7 normal, 8-15 intense)
mc_color:
        ldx cn
        lda mc_term,x
        cmp #TERM_ANSI
        beq _ansi
        cmp #TERM_PET
        bne _x
        lda argv
        and #15
        tax
        lda pet_colors,x
        jmp mc_emit
_ansi   jsr mc_esc
        lda argv
        and #8
        beq _norm
        lda #'1'
        jsr mc_emit
        jmp _col
_norm   lda #'2'
        jsr mc_emit
        lda #'2'
        jsr mc_emit
_col    lda #';'
        jsr mc_emit
        lda #'3'
        jsr mc_emit
        lda argv
        and #7
        clc
        adc #'0'
        jsr mc_emit
        lda #'m'
        jmp mc_emit
_x      rts

pet_colors
        .byte $90,$1C,$1E,$9E,$1F,$9C,$9F,$05
        .byte $97,$96,$99,$9E,$9A,$9C,$9F,$05

; Z: background. ANSI sets it; PETSCII has no background, so non-zero = reverse.
mc_bg:
        ldx cn
        lda mc_term,x
        cmp #TERM_ANSI
        beq _ansi
        cmp #TERM_PET
        bne _x
        lda argv
        beq _off
        lda #$12
        jmp mc_emit
_off    lda #$92
        jmp mc_emit
_ansi   jsr mc_esc
        lda #'4'
        jsr mc_emit
        lda argv
        and #7
        clc
        adc #'0'
        jsr mc_emit
        lda #'m'
        jmp mc_emit
_x      rts

; P: the direction characters are printed in: 1 right (normal), 2 up, 3 down, 4 left (ANSI terminals)
mc_c_p:
        ldx cn
        lda argv
        beq _x
        cmp #5
        bcs _x
        sta mc_pdir,x
_x      rts

; mc_pstep: after a character printed: with direction up, down or left the cursor moves on (ANSI only)
mc_pstep:
        ldx cn
        lda mc_pdir,x
        cmp #2
        bcc _r
        lda mc_term,x
        cmp #TERM_ANSI
        bne _r
        lda mc_pdir,x
        cmp #4
        beq _left
        jsr mc_esc
        lda mc_pdir,x
        cmp #2
        beq _up
        lda #'B'                ; down: one row down and back one column
        bne _v
_up     lda #'A'
_v      jsr mc_emit
        jsr mc_esc
        lda #'D'
        jmp mc_emit
_left   jsr mc_esc              ; left: two columns back (the character moved one on)
        lda #'2'
        jsr mc_emit
        lda #'D'
        jmp mc_emit
_r      rts

; Q: 1 cancels every active mode
mc_c_q:
        lda argv
        cmp #1
        bne _x
        ldx cn
        lda #1
        sta mc_pdir,x
        ldx cn
        lda mc_term,x
        cmp #TERM_ANSI
        beq _ansi
        cmp #TERM_PET
        bne _x
        lda #$92
        jsr mc_emit
        lda #$05
        jmp mc_emit
_ansi   jsr mc_esc
        lda #'0'
        jsr mc_emit
        lda #'m'
        jmp mc_emit
_x      rts

; R: reverse video
mc_c_r:
        ldx cn
        lda mc_term,x
        cmp #TERM_ANSI
        beq _ansi
        cmp #TERM_PET
        bne _x
        lda argv
        beq _off
        lda #$12
        jmp mc_emit
_off    lda #$92
        jmp mc_emit
_ansi   jsr mc_esc
        lda argv
        beq _aoff
        lda #'7'
        jsr mc_emit
        jmp _m
_aoff   lda #'2'
        jsr mc_emit
        lda #'7'
        jsr mc_emit
_m      lda #'m'
        jmp mc_emit
_x      rts

; U: underline (ANSI only)
mc_c_u:
        ldx cn
        lda mc_term,x
        cmp #TERM_ANSI
        bne _x
        jsr mc_esc
        lda argv
        beq _off
        lda #'4'
        jsr mc_emit
        jmp _m
_off    lda #'2'
        jsr mc_emit
        lda #'4'
        jsr mc_emit
_m      lda #'m'
        jmp mc_emit
_x      rts

; O: bold (ANSI) - flashing text on a C64 is not available
mc_c_o:
        ldx cn
        lda mc_term,x
        cmp #TERM_ANSI
        bne _x
        jsr mc_esc
        lda argv
        beq _off
        lda #'1'
        jsr mc_emit
        jmp _m
_off    lda #'2'
        jsr mc_emit
        lda #'2'
        jsr mc_emit
_m      lda #'m'
        jmp mc_emit
_x      rts

; F: 0 home, 1 home and clear, 2 only forget the column (a full 40 column line wrapped by itself)
mc_c_f:
        ldx cn
        lda #0
        sta mc_col,x
        sta mc_inword,x
        lda argv
        cmp #2
        bne _fgo
        rts
_fgo
        lda mc_term,x
        cmp #TERM_ANSI
        beq _ansi
        cmp #TERM_PET
        bne _x
        lda argv
        beq _home
        lda #$93
        jmp mc_emit
_home   lda #$13
        jmp mc_emit
_ansi   lda argv
        beq _ah
        jsr mc_esc
        lda #'2'
        jsr mc_emit
        lda #'J'
        jsr mc_emit
_ah     jsr mc_esc
        lda #'H'
        jmp mc_emit
_x      rts

; H: backspaces
mc_c_h:
        lda argv
        beq _x
        cmp #20
        bcc _ok
        lda #20
_ok     sta tmp2
_l      ldx cn
        lda mc_term,x
        cmp #TERM_PET
        beq _pet
        lda #8
        jmp _e
_pet    lda #$14
_e      jsr mc_emit
        ldx cn
        lda mc_col,x
        beq _n
        dec mc_col,x
_n      dec tmp2
        bne _l
_x      rts

; B: bells
mc_c_b:
        ldx cn
        lda mc_term,x
        cmp #TERM_PET
        beq _x
        lda #7
        jsr mc_emit
_x      rts

; :n  indentation of wrapped lines (0 off, 1 default, 2 here)
mc_c_ind:
        ldx cn
        lda argv
        beq _off
        cmp #1
        beq _def
        lda mc_col,x
        sta mc_indent,x
        rts
_def    lda #MC_DEFAULT_INDENT
        sta mc_indent,x
        rts
_off    sta mc_indent,x
        rts

; .n  tab to column n of this line
mc_c_tab:
_l      ldx cn
        lda mc_col,x
        cmp argv
        bcs _x
        lda #' '
        jsr mc_emit
        ldx cn
        inc mc_col,x
        jmp _l
_x      rts

; @n  environment flags (bit 8, no privileged commands, can only be set)
mc_c_env:
        ldx cn
        lda argv
        bne _set
        lda mc_flags,x
        and #8
        sta mc_flags,x
        rts
_set    ora mc_flags,x
        sta mc_flags,x
        rts

; ---------------------------------------------------------------------------
; the script tier
; registers: node n has 5 string registers of 8 bytes (70-74) and 10 numeric
; registers of 2 bytes (60-69) at RG_HI:00 + n*$40

mc_regbase:                 ; ZP_RG = the register block of node cn
        lda cn
        lsr a
        lsr a
        clc
        adc #RG_HI
        sta ZP_RG+1
        lda cn
        and #3
        lsr a
        ror a
        ror a
        sta ZP_RG
        rts

mc_strreg:                  ; A = 70-74 -> ZP_RG points at that string register
        sec
        sbc #70
        asl a
        asl a
        asl a
        sta tmp
        jsr mc_regbase
        lda ZP_RG
        clc
        adc tmp
        sta ZP_RG
        bcc _x
        inc ZP_RG+1
_x      rts

mc_numreg:                  ; A = 60-69 -> ZP_RG points at that numeric register
        sec
        sbc #60
        asl a
        clc
        adc #40
        sta tmp
        jsr mc_regbase
        lda ZP_RG
        clc
        adc tmp
        sta ZP_RG
        bcc _x
        inc ZP_RG+1
_x      rts

mc_setstr1:                 ; X = register 0-4, A = one character
        pha
        txa
        clc
        adc #70
        jsr mc_strreg
        pla
        ldy #0
        sta (ZP_RG),y
        iny
        lda #0
        sta (ZP_RG),y
        ldx cn
        rts

; resume a screen that was waiting on the caller
mc_resume:
        ldx cn
        lda mc_state,x
        cmp #ST_KEY
        beq _key
        cmp #ST_YN
        beq _yn
        cmp #ST_WAIT
        beq _wt
        rts
_key    ldx cn
        jsr node_getc
        bcs _r
        cmp #$C1                ; PETSCII shifted letter: store as the plain letter
        bcc _kp
        cmp #$DB
        bcs _kp
        and #$7F
_kp     pha
        ldx cn
        lda mc_gvar,x
        tax
        pla
        jsr mc_setstr1
        ldx cn
        lda #ST_RUN
        sta mc_state,x
_r      rts
_yn     ldx cn
        jsr node_getc
        bcs _r
        jsr mc_upper
        ldx cn
        cmp #'Y'
        beq _yes
        cmp #'N'
        beq _no
        cmp #13
        bne _r
        lda mc_ydef,x
        beq _no
_yes    lda #'1'
        pha
        lda #<s_yes
        ldy #>s_yes
        jmp _ans
_no     lda #'0'
        pha
        lda #<s_no
        ldy #>s_no
_ans    sta ZP_RG
        sty ZP_RG+1
        ldy #0
_ln     lda (ZP_RG),y           ; length of the word to echo
        beq _lnd
        iny
        bne _ln
_lnd    tya
        ldx cn
        clc
        adc mc_col,x
        cmp mc_width,x
        bcc _fit
        beq _fit
        jsr mc_wrapnl
_fit    ldy #0
_pr     lda (ZP_RG),y
        beq _pd
        sty tmp2
        jsr mc_xlate
        jsr mc_emit
        ldy tmp2
        iny
        bne _pr
_pd     jsr mc_newline
        ldx #0
        pla
        jsr mc_setstr1
        ldx cn
        lda #ST_RUN
        sta mc_state,x
        rts
_wt     jsr RDTIM               ; A = low, X = middle byte of the jiffy clock
        sta tmp
        stx tmp2
        ldx cn
        lda tmp2
        cmp mc_whi,x
        bcc _r
        bne _go
        lda tmp
        cmp mc_wlo,x
        bcc _r
_go     lda #ST_RUN
        sta mc_state,x
        rts

s_yes   .text "Yes", 0
s_no    .text "No", 0

; ?n  wait for yes or no; n is the default for ENTER; the answer goes in 70
mc_c_yn:
        ldx cn
        lda argv
        sta mc_ydef,x
        lda #ST_YN
        sta mc_state,x
        rts

; Gn  wait for a key; it goes into string register n (70+n)
mc_c_g:
        ldx cn
        lda argv
        sta mc_gvar,x
        lda #ST_KEY
        sta mc_state,x
        rts

; Wn  wait n seconds
mc_c_w:
        jsr RDTIM
        sta numtmp
        stx tmp2
        lda argv
        beq _x
        ; target = now + n*60 jiffies (16 bit: low and middle bytes)
        sta tmp
        lda #0
        sta numtmp+1
_a      lda numtmp
        clc
        adc #60
        sta numtmp
        bcc _n
        inc tmp2
_n      dec tmp
        bne _a
        ldx cn
        lda numtmp
        sta mc_wlo,x
        lda tmp2
        sta mc_whi,x
        lda #ST_WAIT
        sta mc_state,x
_x      rts

; Tn m  compare variable n with a literal (#text) or another variable
mc_c_t:
        lda argv
        sta t_v1
        jsr mc_skipsp
        jsr mc_peek
        cmp #'#'
        beq _lit
        cmp #$27                ; ' (instr) is treated like #
        beq _lit
        jsr mc_parsenum
        lda argv
        sta t_v2
        lda #0
        sta t_lit
        jmp _cmp
_lit    inc ZP_MP
        bne _l1
        inc ZP_MP+1
_l1     lda #1
        sta t_lit
        ldy #0
_c      sty tmp2
        jsr mc_peek
        cmp #'}'
        beq _e
        cmp #0
        beq _e
        ldy tmp2
        cpy #16
        bcs _skip
        sta lit,y
        iny
        sty tmp2
_skip   inc ZP_MP
        bne _c2
        inc ZP_MP+1
_c2     ldy tmp2
        jmp _c
_e      ldy tmp2
        lda #0
        sta lit,y
_cmp    lda t_v1
        cmp #70
        bcs _str
        cmp #60
        bcc _unk
        jmp mc_cmp_num
_str    cmp #75
        bcs _unk
        jmp mc_cmp_str
_unk    ldx cn
        lda #1
        sta mc_cmp,x
        rts

mc_cmp_num:                 ; numeric register vs literal number or register
        lda t_v1
        jsr mc_numreg
        ldy #0
        lda (ZP_RG),y
        sta numtmp
        iny
        lda (ZP_RG),y
        sta numtmp+1
        lda t_lit
        beq _reg
        ; literal: parse decimal from lit
        lda #0
        sta argv
        sta argv+1
        ldy #0
_d      lda lit,y
        cmp #'0'
        bcc _cmpl
        cmp #':'
        bcs _cmpl
        sec
        sbc #'0'
        sta tmp
        sty tmp2
        jsr mc_mul10add
        ldy tmp2
        iny
        bne _d
_cmpl   jmp _compare
_reg    lda t_v2
        cmp #60
        bcc _zero
        cmp #70
        bcs _zero
        jsr mc_numreg
        ldy #0
        lda (ZP_RG),y
        sta argv
        iny
        lda (ZP_RG),y
        sta argv+1
        jmp _compare2
_zero   lda #0
        sta argv
        sta argv+1
_compare2
_compare
        ldx cn
        lda numtmp+1
        cmp argv+1
        bcc _less
        bne _gt
        lda numtmp
        cmp argv
        bcc _less
        bne _gt
        lda #0
        sta mc_cmp,x
        rts
_gt     lda #1
        sta mc_cmp,x
        rts
_less   lda #2
        sta mc_cmp,x
        rts

mc_cmp_str:                 ; string register vs literal or string register, no case
        lda t_v1
        jsr mc_strreg
        lda ZP_RG
        sta ZP_RB
        lda ZP_RG+1
        sta ZP_RB+1             ; RB = the first string
        lda t_lit
        bne _lit
        lda t_v2
        cmp #70
        bcc _empty
        cmp #75
        bcs _empty
        jsr mc_strreg           ; RG = the second string
        jmp _go
_empty  lda #0
        sta lit
_lit    lda #<lit
        sta ZP_RG
        lda #>lit
        sta ZP_RG+1
_go     ldy #0
_l      lda (ZP_RB),y
        jsr mc_upper
        sta tmp
        lda (ZP_RG),y
        jsr mc_upper
        cmp tmp                 ; second against first
        beq _same
        bcc _gt                 ; second is lower: the first is greater
        ldx cn
        lda #2
        sta mc_cmp,x
        rts
_gt     ldx cn
        lda #1
        sta mc_cmp,x
        rts
_same   lda tmp
        beq _eq
        iny
        bne _l
_eq     ldx cn
        lda #0
        sta mc_cmp,x
        rts

; J<c> n  jump to label n if the last test says so
mc_c_j:
        ldx cn
        lda mc_cmp,x
        sta tmp
        lda cmd2
        cmp #'A'
        beq _go
        cmp #'E'
        beq _e
        cmp #'N'
        beq _ne
        cmp #'G'
        beq _g
        cmp #'L'
        beq _l
        rts
_e      lda tmp
        beq _go
        rts
_ne     lda tmp
        bne _go
        rts
_g      lda tmp
        cmp #1
        beq _go
        rts
_l      lda tmp
        cmp #2
        beq _go
        rts
_go     jmp mc_findlabel

; find label argv from the start of the screen: {n} or {n+}. A label that
; does not exist ends the screen (as in C-Net).
mc_findlabel:
        ldx cn
        lda mc_base_lo,x
        sta ZP_MP
        lda mc_base_hi,x
        sta ZP_MP+1
_scan   jsr mc_getb
        bcs _none
        cmp #$11
        bne _scan
        jsr mc_peek
        cmp #'0'
        bcc _scan
        cmp #':'
        bcs _scan
        lda ZP_MP
        pha
        lda ZP_MP+1
        pha
        lda argv
        pha
        lda argv+1
        pha
        jsr mc_parsenum
        lda argv
        sta numtmp
        lda argv+1
        sta numtmp+1
        pla
        sta argv+1
        pla
        sta argv
        lda numtmp
        cmp argv
        bne _no
        lda numtmp+1
        cmp argv+1
        bne _no
        pla                     ; found: the pointer is just after the number
        pla
        lda #1
        sta jmpd
        jmp mc_skipclose
_no     pla
        sta ZP_MP+1
        pla
        sta ZP_MP
        jmp _scan
_none   ldx cn
        lda #ST_DONE
        sta mc_state,x
        rts

; Vn [format]  show a variable: registers 60-69 (numbers), 70-74 (strings)
mc_c_v:
        lda argv+1
        bne _x                  ; only 0-255 exist
        lda argv
        cmp #1
        beq _handle
        cmp #2
        beq _real
        cmp #11
        beq _acct
        cmp #48
        beq _area
        cmp #49
        beq _name
        cmp #81
        beq _item
        cmp #90
        bcc _lo
        jmp mc_glob             ; v90 and up: what the board sets for the status screen
_lo     cmp #70
        bcs _s
        cmp #60
        bcc _x
        jsr mc_numreg
        ldy #0
        lda (ZP_RG),y
        sta argv
        iny
        lda (ZP_RG),y
        sta argv+1
        jsr mc_putnum
        rts
_s      cmp #75
        bcs _x
        jsr mc_strreg
        ldy #0
_l      lda (ZP_RG),y
        beq _x
        sty tmp2
        jsr mc_xlate
        jsr mc_emit
        ldx cn
        inc mc_col,x
        ldy tmp2
        iny
        cpy #8
        bcc _l
_x      rts

_area   ldx cn
        lda bi_area_lo,x
        sta argv
        lda bi_area_hi,x
        sta argv+1
        jmp mc_putnum
_item   ldx cn
        lda bi_item_lo,x
        sta argv
        lda bi_item_hi,x
        sta argv+1
        jmp mc_putnum
_acct   ldx cn
        lda bi_acct_lo,x
        sta argv
        lda bi_acct_hi,x
        sta argv+1
        jmp mc_putnum
_handle ldx #<bi_handle
        ldy #>bi_handle
        jmp _bstr
_real   ldx #<bi_real
        ldy #>bi_real
        jmp _bstr
_name   ldx #<bi_name
        ldy #>bi_name
_bstr   stx ZP_RG               ; table + node * 17
        sty ZP_RG+1
        lda cn
        asl a
        asl a
        asl a
        asl a
        clc
        adc cn
        adc ZP_RG
        sta ZP_RG
        bcc _b1
        inc ZP_RG+1
_b1     ldy #0
_nl     lda (ZP_RG),y
        beq _x
        tya
        pha                     ; mc_char/mc_look use tmp2 and ZP_RG is kept
        lda (ZP_RG),y
        jsr mc_char
        pla
        tay
        iny
        cpy #16
        bcc _nl
        rts

mc_putnum:                  ; argv (16 bit) in decimal, no leading zeros
        lda #0
        sta nzero
        ldx #4
_d      lda #'0'-1
        sta tmp
_s      inc tmp
        lda argv
        sec
        sbc pow_lo,x
        tay
        lda argv+1
        sbc pow_hi,x
        bcc _out
        sta argv+1
        sty argv
        jmp _s
_out    lda tmp
        cmp #'0'
        bne _pr
        lda nzero
        bne _pr
        cpx #0
        bne _nx
_pr     lda #1
        sta nzero
        lda tmp
        stx tmp2
        jsr mc_emit
        ldx cn
        inc mc_col,x
        ldx tmp2
_nx     dex
        bpl _d
        rts

; v90-v95 numbers, v100-v107 strings: global values the board copies in before it runs
; the STATUS screen (fill_globals in board.asm). A: the variable number.
;   v90 calls   v91 link drops   v92 last disk read (jiffies)   v93 longest disk read
;   v94 nodes   v95 build number
;   v100-v103 state of node 1-4 (8 characters: Down, Ready, Call)   v104 date and time
;   v105 date   v106 time   v107 "callers online" message while setup/reload is refused
;   v108-v112 user name (or what the port does) of port 0-4   v113-v117 their logon time   v118-v122 their module (WHO)
mc_glob:
        cmp #100
        bcs _gs
        cmp #96
        bcs _gx
        sec
        sbc #90
        asl a
        tax
        lda bi_gnum,x
        sta argv
        lda bi_gnum+1,x
        sta argv+1
        jmp mc_putnum
_gs     cmp #127
        bcs _gx
        sec
        sbc #100
        sta ZP_RG               ; * 32, 16 bit (v108 and up are past 256)
        lda #0
        sta ZP_RG+1
        ldy #5
_gm     asl ZP_RG
        rol ZP_RG+1
        dey
        bne _gm
        lda ZP_RG
        clc
        adc #<bi_gstr
        sta ZP_RG
        lda ZP_RG+1
        adc #>bi_gstr
        sta ZP_RG+1
        ldy #0
_gl     lda (ZP_RG),y
        beq _gx
        tya
        pha                     ; mc_char uses tmp2 and keeps ZP_RG
        lda (ZP_RG),y
        jsr mc_char
        pla
        tay
        iny
        cpy #32
        bcc _gl
_gx     rts

bi_gnum .fill 12, 0             ; v90-v95, 16 bits each
bi_gstr .fill 27 * 32, 0        ; v100-v126, 32 bytes each, zero terminated (v124 runs on into v125)

pow_lo  .byte <1, <10, <100, <1000, <10000
pow_hi  .byte >1, >10, >100, >1000, >10000
