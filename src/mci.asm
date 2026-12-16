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
; Implemented (see the manual, chapter 13): display codes, colors, cursor, indentation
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
ST_FILE = 7                 ; {*n f}: the board shows the file named in FPATH with n ORed into the flags (mc_shfl), then the screen goes on
ST_PF   = 6                 ; {#0 NAME}: the board runs the PFile NAME (the name is in lit), then the screen goes on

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
mc_flags    .fill 5         ; C-Net {@n} flags: 1 print codes, 2 no wrap, 8 no privileged, 64 raw; 128 text form (set by the board
                            ; for the sections of a MODULE.TXT only): \ and { } start commands, \\ and {{ are the characters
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
mc_kol      .fill 5         ; ^Y K x: kolorific: the color (C64 palette 1-15) of the next character, 0 off
mc_pfg      .fill 5         ; the last PETSCII text color: a ^Y Z bar (reverse in a color of its own) gives it back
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
lkf         .byte ?         ; mc_look: 0 when the text form is on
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
        sta mc_kol,x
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

; mci_reattach: X = node, numtmp = an offset. The screen at ms_lo/ms_hi/ms_len is the one this node was running, read
; again after it waited for a key: set its pointers and go on at the offset. Registers, flags and state stay.
mci_reattach:
        stx cn
        lda ms_lo
        sta mc_base_lo,x
        clc
        adc numtmp
        sta mc_ptr_lo,x
        lda ms_hi
        sta mc_base_hi,x
        adc numtmp+1
        sta mc_ptr_hi,x
        lda ms_lo
        clc
        adc ms_len_lo
        sta mc_end_lo,x
        lda ms_hi
        adc ms_len_hi
        sta mc_end_hi,x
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
        lda mc_flags,x          ; the text form (MODULE.TXT): \ is ^Y and { is ^Q, doubled they are themselves
        bpl _plain
        lda tmp
        cmp #$5C
        beq _bs
        cmp #'{'
        beq _br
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
_raw    lda tmp                 ; {@64}: bytes go out untouched, except ^Y commands (and \ { } in the text form)
        cmp #$19
        beq _y
        lda mc_flags,x
        bpl _rw
        lda tmp
        cmp #$5C
        beq _bs
        cmp #'{'
        beq _br
_rw     lda tmp
        jsr mc_emit
        jsr mc_rawcol           ; (a 40 column PETSCII caller: the end of a full row)
        jmp _loop
_y      jsr mc_ycmd
        jmp _loop
_q      jsr mc_qcmd
        jmp _loop
_bs     lda #$5C
        jsr mc_dbl
        bcc _y
        bcs _lit
_br     lda #'{'
        jsr mc_dbl
        bcc _q
_lit    lda tmp
        jmp _esc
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

; mc_rawcol: a raw byte (tmp) went out to a PETSCII caller of 40 columns. A real 40 column screen wraps a full row by itself, an 80 column terminal
; that was set to 40 does not: the next row would go on in the right half. So after the 40th character the row is ended here: cursor left (on both
; kinds of screen the cursor is on the 40th column then), then CR (the start of the next row on both). Not when the file has its own CR next.
mc_rawcol:
        ldx cn
        lda mc_term,x
        cmp #TERM_PET
        bne _rx
        lda mc_width,x
        cmp #60
        bcs _rx
        lda tmp
        cmp #$0D
        beq _z
        cmp #$8D
        beq _z
        cmp #$93
        beq _z
        cmp #$13
        beq _z
        and #$60                ; printable: $20-$7F and $A0-$FF
        beq _rx
        inc mc_col,x
        lda mc_col,x
        cmp #40
        bcc _rx
        lda #0
        sta mc_col,x
        jsr mc_peek
        cmp #$0D
        beq _rx
        cmp #$8D
        beq _rx
        lda #$9D
        jsr mc_emit
        lda #$0D
        jmp mc_emit
_z      lda #0
        sta mc_col,x
_rx     rts

mc_dbl:                     ; A = the marker just read: C=1 (the second one is used up) when the next byte is the same
        sta tmp2
        jsr mc_peek
        cmp tmp2
        bne _n
        inc ZP_MP
        bne _s
        inc ZP_MP+1
_s      sec
        rts
_n      clc
        rts

pal_tab = $CDC0             ; the colour roles g-z (a board's palette: 20 ANSI values, then 20 PETSCII ones; the sections PALETTE and PALETTEP)
mc_hexval:                  ; A = character -> A = its value as a hex digit; g-z: the colour (0-15) of that role (pal_tab)
        cmp #'a'
        bcc _up
        sbc #$20                ; to upper case (C is set)
_up     cmp #'G'
        bcc _hx
        sbc #'G'                ; a role: g-z (C is set)
        ldx cn
        ldy mc_term,x
        cpy #TERM_PET
        bne _an
        adc #19                 ; (PETSCII: the second table; C is set)
_an     tax
        lda pal_tab,x
        rts
_hx     cmp #'A'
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
_mc1    lda tmp                 ; a line end in a variable's text (a CR, with or without an LF): a new line, the column starts at 0
        cmp #13
        bne _m10
        jmp mc_newline
_m10    cmp #10
        beq _er
        ldx cn
        lda mc_pdir,x
        cmp #1
        beq _mc2
        jsr mc_kput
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
_emit   jsr mc_kput
        lda tmp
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
_sp     jsr mc_kspace
        lda #' '
        jsr mc_emit
        ldx cn
        inc mc_col,x
        rts

mc_look:                    ; A = 1 + the word characters that follow (commands are skipped)
        ldx cn
        lda mc_flags,x
        and #$C1
        eor #$80                ; 0: the text form is on (and not raw, not "print everything")
        sta lkf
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
        cmp #$5C
        beq _bs
        cmp #'{'
        beq _br
_c      inc tmp2
        iny
        bne _l
_bs     lda lkf
        bne _c
        iny
        lda (ZP_MP),y
        dey
        cmp #$5C
        bne _y                  ; \ c a is a command like ^Y c a
        iny
        iny
        inc tmp2                ; \\ is one character
        jmp _l
_br     lda lkf
        bne _c
        iny
        lda (ZP_MP),y
        dey
        cmp #'{'
        bne _q                  ; { c ... } is a command like ^Q ... }
        iny
        iny
        inc tmp2                ; {{ is one character
        jmp _l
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
        lda cmd
        cmp #'K'
        bne _d
        lda tmp2                ; K takes 0-9 and j-o, not hex: from the raw character
        jsr mc_kval
        sta argv
_d      jmp mc_dispatch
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
_notj   cmp #'K'
        beq _kol
        cmp #'C'
        beq _hex
        cmp #'Z'
        beq _hex
        jsr mc_parsenum
        jmp _go
_hex    jsr mc_getb
        jsr mc_hexval
        sta argv
        jmp _go
_kol    jsr mc_getb             ; K: one character 0-9 or j-o (0 off, else the color the first character gets)
        jsr mc_kval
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
        cmp #'D'
        beq _dl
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
        cmp #'K'
        beq _k
        cmp #'#'
        beq _run
        cmp #'*'
        beq _star
        rts                     ; the rest (A, S, ...) is ignored for now
_k      jmp mc_c_k
_run    jmp mc_c_run
_star   jmp mc_c_star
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
_dl     jmp mc_c_d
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
        beq _pt
        lda cmd2                ; ASCII: only "left" works, as backspaces
        cmp #'D'
        bne _x
        lda #8
        sta tmp2
_pt     lda argv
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
        ldx cn
        sta mc_pfg,x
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
        and #7                  ; the bar is the light shade of the ANSI background (the text on it is black)
        ora #8
        tax
        lda pet_colors,x
        jsr mc_emit
        lda #$12
        jmp mc_emit
_off    lda #$92
        jsr mc_emit
        ldx cn
        lda mc_pfg,x            ; and the text goes on in the color it had
        beq _x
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

;  K: kolorific. K0 off. K1-K9, Kj-Ko: every character is printed in the next color of the C64 palette
; (1 white 2 red 3 cyan 4 purple 5 green 6 blue 7 yellow 8 orange 9 brown, j light red k dark gray l medium gray
; m light green n light blue o light gray), starting with the one given, black is skipped, after o it is 1 again.
; Each terminal gets its own nearest color: PETSCII the real color, ANSI one of its 16.
mc_kval:                    ; A = the character after K -> A = 0-15
        jsr mc_upper
        cmp #'J'
        bcc _d
        cmp #'P'
        bcs _off
        sec
        sbc #$40               ; 'J' ($4A) becomes 10
        rts
_d      cmp #'0'
        bcc _off
        cmp #':'
        bcs _off
        sec
        sbc #'0'
        rts
_off    lda #0
        rts

mc_c_k:
        ldx cn
        lda argv
        sta mc_kol,x
        rts

mc_kspace:                  ; a space takes its turn in the colors but needs none
        ldx cn
        lda mc_kol,x
        beq _x
        jmp mc_kstep
_x      rts

mc_kput:                    ; before a character: its color when kolorific is on, then on to the next one
        ldx cn
        ldy mc_kol,x
        beq mc_kdone
        lda mc_term,x
        cmp #TERM_ANSI
        beq _ansi
        cmp #TERM_PET
        bne mc_kstep
        lda kol_pet,y
        jsr mc_emit
        jmp mc_kstep
_ansi   lda kol_ansi,y
        sta argv
        jsr mc_color
mc_kstep:
        ldx cn
        lda mc_kol,x
        clc
        adc #1
        cmp #16
        bcc _s
        lda #1
_s      sta mc_kol,x
mc_kdone rts

kol_pet .byte 0,$05,$1C,$9F,$9C,$1E,$1F,$9E,$81,$95,$96,$97,$98,$99,$9A,$9B
kol_ansi .byte 0,15,1,6,5,2,4,11,3,3,9,8,7,10,12,7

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

; Q: 1 cancels every active mode; 0 does the same and sets cyan
mc_c_q:
        lda argv
        cmp #1
        beq _rs
        cmp #0
        bne _x
        jsr _rs                 ; Q 0: the reset, then cyan (6)
        lda #6
        sta argv
        jmp mc_color
_rs     ldx cn
        lda #1
        sta mc_pdir,x
        lda #0
        sta mc_kol,x            ; (Q 1 cancels kolorific too)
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
        bne _asc
        lda argv
        beq _home
        lda #$93
        jmp mc_emit
_home   lda #$13
        jmp mc_emit
_asc    lda argv                ; ASCII: clear = form feed
        beq _x
        lda #$0C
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
        lda argv
        cmp #99                 ; .99: the whole width of the screen
        bne _nt
        lda mc_width,x
        ldy mc_term,x
        beq _wd                 ; (ASCII: as it was, no cursor codes to undo a wrap)
        cpy #TERM_ANSI
        beq _wd                 ; (ANSI: all but the last column here, ESC [ K fills that one: no wrap at the 80th column)
        adc #0                  ; (the bar goes on to the last column: the width is the word wrap margin, one less; carry is set)
_wd     sta argv
_nt     lda mc_col,x
        cmp argv
        bcs _x
        lda #' '
        jsr mc_emit
        ldx cn
        inc mc_col,x
        jmp _l
_x      ldy mc_term,x           ; a bar to the last column: the cursor wraps on the next character (a C64 at 40, an ANSI-BBS terminal at 80)
        cpy #TERM_PET           ; and the next CR would leave a blank row: PETSCII goes back one column, ANSI up one row
        beq _pw
        cpy #TERM_ANSI
        bne _r
        cmp #80
        bne _r
        jsr mc_esc
        lda #'K'
        jmp mc_emit
_pw     cmp #40
        bne _r
        lda #$9D
        jsr mc_emit
_r      rts

; @n  environment flags (bit 8, no privileged commands, can only be set)
mc_c_env:
        ldx cn
        lda argv
        bne _set
        lda mc_flags,x
        and #8|128              ; ({@0}: back to the defaults, the text form of the file stays)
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
        cmp #$0A                ; the line feed or NUL that follows a Return from a telnet client is not a key
        beq _r
        cmp #0
        beq _r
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

; Dn  wait n jiffies (1/60 s, n = 1..255): the PFiles' reveal animations
mc_c_d:
        jsr RDTIM
        clc
        adc argv
        sta numtmp
        txa
        adc #0
        sta tmp2
        lda argv
        beq _x
        ldx cn
        lda numtmp
        sta mc_wlo,x
        lda tmp2
        sta mc_whi,x
        lda #ST_WAIT
        sta mc_state,x
_x      rts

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

; {#0 NAME}: run a program. Here that is the PFile NAME: the text after the last / or : and before a dot, so a path
; written for C-Net (PFILES:Name/Name.rexx) names the PFile Name. The board starts it (ST_PF); the screen goes on
; after it. The name goes to lit (upper case, 16 characters at most).
mc_runk .byte 0
mc_c_run:
        jsr mc_skipsp
        lda #0
        sta t_lit               ; 1 after a dot: the extension is not part of the name
        sta tmp2                ; the length so far
_c      jsr mc_peek
        cmp #'}'
        beq _e
        cmp #0
        beq _e
        cmp #'/'
        beq _rst
        cmp #':'
        beq _rst
        cmp #'.'
        bne _ch
        lda #1
        sta t_lit
        bne _nx
_rst    lda #0
        sta t_lit
        sta tmp2
        beq _nx
_ch     ldy t_lit
        bne _nx
        ldy tmp2
        cpy #16
        bcs _nx
        jsr mc_upper
        sta lit,y
        inc tmp2
_nx     inc ZP_MP
        bne _c
        inc ZP_MP+1
        jmp _c
_e      ldy tmp2
        lda #0
        sta lit,y
        lda argv                ; 0: a PFile, 1: a command (GRID.OVL op 5)
        sta mc_runk
        ldx cn
        lda #ST_PF
        sta mc_state,x
        rts

; {*n f}: display the file f (a path below the board's folder: LOCAL/PFILES/MYPFILE/IMAGES/A.ANS) with n ORed
; into the flags of the interpreter ("@": 64 = shown as it is). The path goes to FPATH (upper case, 47 characters).
; The board does the showing (ST_FILE), the screen goes on after it.
FPATH   = $B580               ; PF_SCRATCH + 128 (pfile.asm)
mc_shfl .byte 0
mc_c_star:
        lda argv
        sta mc_shfl
        jsr mc_skipsp
        lda #0
        sta tmp2
_c      jsr mc_peek
        cmp #'}'
        beq _e
        cmp #0
        beq _e
        ldy tmp2
        cpy #47
        bcs _nx
        jsr mc_upper
        sta FPATH,y
        inc tmp2
_nx     inc ZP_MP
        bne _c
        inc ZP_MP+1
        jmp _c
_e      ldy tmp2
        lda #0
        sta FPATH,y
        ldx cn
        lda #ST_FILE
        sta mc_state,x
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
        beq _lab
        ldx cn                  ; the text form: { starts a command too
        ldy mc_flags,x
        bpl _scan
        cmp #'{'
        bne _scan
_lab    jsr mc_peek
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
        jmp mc_putnum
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
        jmp mc_glob._gv         ; (the loop of mc_glob: the names end in a zero byte, 16 characters at most)

; mc_vfit: ZP_RG + Y = the text of a variable about to be shown: it moves to the next line when it would not fit on this one
; (the word wrap counts the text only: a variable is one word that it does not see). Y is kept.
mc_vfit:
        tya
        pha
        sty tmp
        ldx cn
        lda mc_flags,x
        and #2
        bne _vx                 ; {@2}: no wrap
        lda mc_col,x
        beq _vx                 ; at the start of a line
_vl     lda (ZP_RG),y
        beq _ve
        iny
        cpy #32
        bcc _vl
_ve     tya
        sec
        sbc tmp
        clc
        adc mc_col,x
        cmp mc_width,x
        bcc _vx
        beq _vx
        jsr mc_wrapnl
_vx     pla
        tay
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
_gs     ldx #0                  ; x = which part of the slot (offset gp_off)
        cmp #130                ; v130-v189: a part of the user list row v107-v126: number, handle, level+calls (offsets 0, 5, 22)
        bcc _g1
        sbc #130
_g2     cmp #20
        bcc _g3
        sbc #20
        inx
        bne _g2
_g3     adc #107-100            ; (carry is clear here)
        bcc _g6
_g1     cmp #127
        bcs _gx
        adc #-100               ; (carry is clear here too)
_g6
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
        ldy gp_off,x
_gv     jsr mc_vfit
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
gp_off  .byte 0, 5, 22

; RAM outside the program file (start clears both): the zero blocks no longer sit in the image
bi_gnum = $CF80                 ; v90-v95, 16 bits each (12 bytes)
bi_gstr = $A500                 ; v100-v126, 32 bytes each, zero terminated (v124 runs on into v125): $A500-$A85F

pow_lo  .byte <1, <10, <100, <1000, <10000
pow_hi  .byte >1, >10, >100, >1000, >10000
