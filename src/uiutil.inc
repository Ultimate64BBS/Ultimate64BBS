; uiutil.inc - the screen helpers of the F3 overlays BOARDS.OVL and BEDIT.OVL
;
; The boards table is in the core (board.asm: bd_tab, bd_n, bd_def, bd_dirty, bd_sel, bd_loaded), so that it stays when the other
; overlay is loaded: BD_REC bytes a board: the BBS name for the list (25: 24 + 0, read from the board's BBS.CFG), the folder (41: 40 + 0), the flags (bit 0 active, bit 1 new).

BD_MAX  = 4
BD_REC  = 67
BD_PATH = 25
BD_FLG  = 66

; bd_ptr: A = a board's index -> ZP_PTR = its record
bd_ptr  sta bd_p
        lda #<bd_tab
        sta ZP_PTR
        lda #>bd_tab
        sta ZP_PTR+1
        ldx bd_p
        beq _d
_l      clc
        lda ZP_PTR
        adc #BD_REC
        sta ZP_PTR
        bcc _n
        inc ZP_PTR+1
_n      dex
        bne _l
_d      rts
bd_p    .byte 0

wait_key
_w      jsr GETIN
        beq _w
        rts
kv_x    .byte 0

; ed_key: a key from the console, letters in lower case; <- and RUN/STOP are Q
ed_key  jsr GETIN
        beq ed_key
        cmp #$03
        beq _q
        cmp #$5F
        beq _q
        and #$7F
        ora #$20
        rts
_q      lda #'q'
        rts

; ---- the cursor bar: rows of a screen can be walked with the cursor keys; Enter answers with that row's own key
; mn_set: A/Y = a table of (screen row, key) pairs, X = how many; the bar goes on the row mn_cur (set it to 0 when a screen is entered)
mn_set  sta mn_rd+1             ; (the table's address goes into the read below)
        sty mn_rd+2
        stx mn_n
        lda #1                  ; no flashing cursor on the menu screens
        sta $CC
        lda $CF
        beq _nc
        ldy $D3                 ; (it is showing: put the character and its colour back)
        lda $CE
        sta ($D1),y
        lda $0287
        sta ($F3),y
        lda #0
        sta $CF
_nc     lda mn_cur
        cmp mn_n
        bcc mn_bar
        lda #0
        sta mn_cur
mn_bar  lda mn_cur              ; the bar on or off: the 40 characters of the row in reverse
        asl a
        tay
        jsr mn_rd
        sta mn_lo
        lda #0
        sta mn_hi
        asl mn_lo
        rol mn_hi
        asl mn_lo
        rol mn_hi
        asl mn_lo
        rol mn_hi               ; row * 8
        lda mn_lo
        sta mn_t
        lda mn_hi
        sta mn_t+1
        asl mn_lo
        rol mn_hi
        asl mn_lo
        rol mn_hi               ; row * 32
        clc
        lda mn_lo
        adc mn_t
        sta ZP_STR
        lda mn_hi
        adc mn_t+1
        clc
        adc #4                  ; + $0400
        sta ZP_STR+1
        ldy #39
_b      lda (ZP_STR),y
        eor #$80
        sta (ZP_STR),y
        dey
        bpl _b
        rts

; mn_key: a key; the cursor keys move the bar, Enter answers with the key of the row, <- and RUN/STOP are Q.
; A row whose key has bit 7 set is a text field: typing on it answers with its key too, and the typed key is in mn_typed
; (ed_edit then starts a new text with it); on the other rows typing does nothing.
mn_key  lda #0
        sta mn_typed
mn_k1   jsr GETIN
        beq mn_k1
        cmp #$11
        beq _dn
        cmp #$91
        beq _up
        cmp #13
        beq _en
        cmp #$03
        beq _q
        cmp #$5F
        beq _q
        cmp #$20
        bcc mn_k1               ; (other control keys do nothing)
        sta mn_typed
        lda mn_cur
        asl a
        tay
        iny
        jsr mn_rd
        bmi _tx
        jmp mn_key              ; not a text field: typing does nothing
_tx     and #$7F
        rts
_q      lda #'q'
        rts
_dn     jsr mn_bar
        ldx mn_cur
        inx
        cpx mn_n
        bcc _s
        ldx #0
_s      stx mn_cur
        jsr mn_bar
        jmp mn_key
_up     jsr mn_bar
        ldx mn_cur
        bne _u1
        ldx mn_n
_u1     dex
        stx mn_cur
        jsr mn_bar
        jmp mn_key
_en     lda mn_cur
        asl a
        tay
        iny
        jsr mn_rd
        and #$7F
        rts
mn_rd   lda $FFFF,y
        rts
mn_cur  .byte 0
mn_typed .byte 0
mn_n    .byte 0
mn_lo   .byte 0
mn_hi   .byte 0
mn_t    .word 0

; ed_in: A = the longest text, X = 1: digits only. Typed text (ASCII) in cf_in, its length in cf_n
ed_in   sta cf_max
        stx cf_dig
        lda #0
        sta cf_n
ed_ik   jsr GETIN               ; (ed_edit comes in here with the old text already typed)
        beq ed_ik
        sta cf_ch
        cmp #13
        beq _end
        cmp #$5F                ; <- and RUN/STOP: nothing typed
        beq _cn
        cmp #$03
        beq _cn
        cmp #$14
        bne _ch
        lda cf_n
        beq ed_ik
        dec cf_n
        lda #$14
        jsr CHROUT
        jmp ed_ik
_ch     cmp #$20
        bcc ed_ik
        cmp #$41
        bcc _ok
        cmp #$5B
        bcc _lo
        cmp #$C1
        bcc ed_ik
        cmp #$DB
        bcs ed_ik
        and #$7F
        jmp _ok
_lo     ora #$20
_ok     ldx cf_n
        cpx cf_max
        bcs ed_ik
        ldy cf_dig
        beq _st
        cmp #'0'
        bcc ed_ik
        cmp #'9'+1
        bcs ed_ik
_st     sta cf_in,x
        inc cf_n
        lda cf_ch
        jsr CHROUT
        jmp ed_ik
_end    clc
        rts
_cn     lda #0
        sta cf_n
        sec
        rts

; ed_edit: ZP_PTR = the text to change, A = the longest, X = 1: digits only. The text is edited where it stands, on the bar's row
; at column ei_col: the cursor goes to the end of it, typing and DEL change it, Enter takes it, <- and RUN/STOP leave it as it was.
; C=1: changed
ed_edit sta cf_max
        stx cf_dig
        ldy #0
_cp     lda (ZP_PTR),y          ; the old text into the input buffer
        beq _cd
        cpy cf_max
        bcs _cd
        sta cf_in,y
        iny
        bne _cp
_cd     sty cf_n
        jsr mn_bar              ; the bar off: the row is plain text while it is typed in
        lda mn_cur
        asl a
        tay
        jsr mn_rd               ; the screen row
        tax
        lda #$13
        jsr CHROUT
        cpx #0
        beq _c0
_r      lda #$11
        jsr CHROUT
        dex
        bne _r
_c0     lda ei_col
        clc
        adc cf_n
        tax                     ; the column after the text
_cl     lda #$1D
        jsr CHROUT
        dex
        bne _cl
        lda mn_typed
        beq _go
        ldx cf_n                ; typing on the field starts a new text: the old one is blanked
        beq _nt
_bk     lda #$9D
        jsr CHROUT
        dex
        bne _bk
        ldx cf_n
_sp     lda #$20
        jsr CHROUT
        dex
        bne _sp
        ldx cf_n
_b2     lda #$9D
        jsr CHROUT
        dex
        bne _b2
        lda #0
        sta cf_n
_nt     lda mn_typed            ; and the key that was typed goes into it
        sta $0277
        lda #1
        sta $C6
_go     lda #0                  ; the cursor blinks while typing
        sta $CC
        jsr ed_ik
        lda #1
        sta $CC
        bcs _x                  ; left with <-
        lda cf_n
        beq _x
        ldy #0
_c      lda cf_in,y
        sta (ZP_PTR),y
        iny
        cpy cf_n
        bcc _c
        lda #0
        sta (ZP_PTR),y
        sec
        rts
_x      clc
        rts
ei_col  .byte 18                ; the column where the values of this screen start

; print one ASCII character in the lower case character set
cf_pc   cmp #'A'
        bcc _o
        cmp #'Z'+1
        bcs _lc
        ora #$80
        bne _o
_lc     cmp #'a'
        bcc _o
        cmp #'z'+1
        bcs _o
        and #$DF
_o      jmp CHROUT

; print the ASCII string at A/Y in the lower case character set
cf_ps   sta ZP_STR
        sty ZP_STR+1
        ldy #0
_p      lda (ZP_STR),y
        beq _e
        sty cf_x
        jsr cf_pc
        ldy cf_x
        iny
        bne _p
_e      rts

