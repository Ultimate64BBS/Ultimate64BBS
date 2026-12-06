; uiutil.inc - the screen helpers of the F3 overlays BOARDS.OVL and BEDIT.OVL
;
; The boards table is in the core (board.asm: bd_tab, bd_n, bd_def, bd_dirty, bd_sel, bd_loaded), so that it stays when the other
; overlay is loaded: BD_REC bytes a board: the list name (9: 8 + 0), the folder (41: 40 + 0), the flags (bit 0 active, bit 1 new).

BD_MAX  = 4
BD_REC  = 51
BD_PATH = 9
BD_FLG  = 50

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
        lda mn_cur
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

; mn_key: a key; the cursor keys move the bar, Enter answers with the key of the row, <- and RUN/STOP are Q
mn_key  jsr GETIN
        beq mn_key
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
        and #$7F
        ora #$20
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
        jmp mn_rd
mn_rd   lda $FFFF,y
        rts
mn_cur  .byte 0
mn_n    .byte 0
mn_lo   .byte 0
mn_hi   .byte 0
mn_t    .word 0

; ed_in: A = the longest text, X = 1: digits only. Typed text (ASCII) in cf_in, its length in cf_n
ed_in   sta cf_max
        stx cf_dig
        lda #0
        sta cf_n
_k      jsr GETIN
        beq _k
        sta cf_ch
        cmp #13
        beq _end
        cmp #$14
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
        and #$7F
        jmp _ok
_lo     ora #$20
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
_end    rts

; ed_edit: ZP_PTR = the text to change, A = the longest, X = 1: digits only. Asks for a new value; Enter alone keeps the old one
ed_edit pha
        txa
        pha
        lda ZP_PTR
        pha
        lda ZP_PTR+1
        pha
        lda #<s_new
        ldy #>s_new
        jsr cf_ps
        pla
        sta ZP_PTR+1
        pla
        sta ZP_PTR
        pla
        tax
        pla
        jsr ed_in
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

s_new   .text $9F, 13, "New value (Enter keeps it): ", $05, 0
