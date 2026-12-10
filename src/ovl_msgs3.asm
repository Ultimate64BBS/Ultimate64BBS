; ovl_msgs3.asm - MSGS3.OVL: E n (BOARDS.MEN: entry BASE E, sysop): the text of message n goes through the line editor again.
; ovl_op 32: the text of the file (after the header lines) is put into the editor's page in the REU, the state page gets e_pur = 3 and the number
; of the message (e_sub, two bytes), the caller is in the editor (B_ED). .S there reaches MAIL.OVL's deliver, which hands over to MSGS2.OVL (op 9),
; which chains here with ovl_op 33: the header lines of the file are read again, the text of the editor follows them, and the file is written new.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ms3_entry

REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH            ; the text on its way to the caller
ED_TOP  = >TR_BASE + >ED_MAXTL  ; the high byte where the text must stop (7,680 bytes)

ms3_entry
        lda ovl_op
        cmp #33
        beq _sv
        jsr ms3_begin
        clc
        rts
_sv     jsr ms3_save
        clc
        rts

; ---- 32: begin
ms3_begin
        lda $F7
        pha
        lda $F8
        pha
        jsr ms3_go
        pla
        sta $F8
        pla
        sta $F7
        lda #<m_ed
        ldy #>m_ed
        bcc _ok
        lda #<m_nomsg
        ldy #>m_nomsg
_ok     jsr p_str
        jmp p_flush
ms3_go  jsr st_load
        ldx cur
        lda n_fold,x
        cmp #2
        bcc _no                 ; (not in a base)
        jsr argnum
        lda an
        sta mn
        lda an+1
        sta mn+1
        ora an
        beq _no
        jsr rec_get
        bcs _no
        jsr msg_open
        bcs _no
        lda #<TR_BASE
        sta $F7
        lda #>TR_BASE
        sta $F8
        lda #1
        sta hs
        lda #0
        sta ln
_rd     lda #120
        ldx #0
        jsr dos_read
        lda uci_resp_len
        beq _eof
        sta rc
        ldy #0
_cv     lda uci_resp,y
        cmp #10
        beq _nx
        ldx hs
        cpx #3
        bcs _nx                 ; (the text is full)
        cpx #2
        bcs _bd
        cmp #13                 ; the header: the first empty line ends it
        bne _h0
        cpx #1
        beq _h2
        ldx #1
        bne _hs
_h2     ldx #2
        bne _hs
_h0     ldx #0
_hs     stx hs
        jmp _nx
_bd     jsr ob_put
        cmp #13
        bne _nx
        inc ln
        lda ln
        cmp #ED_MAXNL
        bcc _nx
        lda #3
        sta hs
_nx     iny
        cpy rc
        bcc _cv
        lda $F8
        cmp #ED_TOP
        bcc _rd
        lda #3
        sta hs
        bne _rd
_eof    jsr dos_close
        lda ln                  ; (a last line without CR gets one)
        beq _e0
        ldy #0
        lda $F7
        bne _l1
        dec $F8
_l1     dec $F7
        lda ($F7),y
        inc $F7
        bne _l2
        inc $F8
_l2     cmp #13
        beq _e0
        lda #13
        jsr ob_put
        inc ln
_e0     lda $F7
        sec
        sbc #<TR_BASE
        sta tl
        lda $F8
        sbc #>TR_BASE
        sta tl+1
        ldx #0                  ; a clean state page
        txa
_z      sta ED_ST,x
        inx
        bne _z
        ldx cur
        lda ncols,x
        sec
        sbc #2
        cmp #77
        bcc _c
        lda #76
_c      sta e_cols
        lda #2
        sta e_fl                ; word wrap on
        lda #3
        sta e_pur
        lda ln
        sta e_nl
        lda tl
        sta e_tl
        lda tl+1
        sta e_tl+1
        lda mn
        sta e_sub
        lda mn+1
        sta e_sub+1
        jsr p_stout
        lda tl
        ora tl+1
        beq _s
        jsr p_reu
        inc reu_off+1           ; the text is in the page after the state
        lda #<TR_BASE
        sta reu_c64
        lda #>TR_BASE
        sta reu_c64+1
        lda tl
        sta reu_len
        lda tl+1
        sta reu_len+1
        lda #RC_STASH
        jsr reu_do
_s      ldx cur
        lda #B_ED
        sta bstate,x
        clc
        rts
_no     sec
        rts

; ---- 33: the editor saved
ms3_save
        jsr p_stin
        jsr st_load
        lda e_sub
        sta mn
        lda e_sub+1
        sta mn+1
        jsr msg_open
        bcs _fail
        lda #<TR_BASE
        sta $F7
        lda #>TR_BASE
        sta $F8
        lda #1
        sta hs
_rd     lda #120
        ldx #0
        jsr dos_read
        lda uci_resp_len
        beq _eof
        sta rc
        ldy #0
_cv     lda uci_resp,y
        cmp #10
        beq _nx
        jsr ob_put
        cmp #13
        bne _h0
        ldx hs
        cpx #1
        beq _eof                ; (the empty line: the header is done)
        ldx #1
        bne _hs
_h0     ldx #0
_hs     stx hs
_nx     iny
        cpy rc
        bcc _cv
        bcs _rd
_eof    jsr dos_close
        lda $F7
        sec
        sbc #<TR_BASE
        sta wl
        lda $F8
        sbc #>TR_BASE
        sta wl+1
        lda e_tl
        ora e_tl+1
        beq _w0
        jsr p_reu
        inc reu_off+1
        lda $F7
        sta reu_c64
        lda $F8
        sta reu_c64+1
        lda e_tl
        sta reu_len
        lda e_tl+1
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        lda wl
        clc
        adc e_tl
        sta wl
        lda wl+1
        adc e_tl+1
        sta wl+1
_w0     lda #DA_CREATE
        jsr msg_opn
        bcs _fail
        lda #<TR_BASE
        sta wp
        lda #>TR_BASE
        sta wp+1
_wr     lda wl+1
        bne _full
        lda wl
        beq _wd
        cmp #200
        bcc _lo
_full   lda #200
_lo     sta wc
        tay
        lda wp
        ldx wp+1
        jsr wr_buf
        bcs _bad
        lda wp
        clc
        adc wc
        sta wp
        bcc _a2
        inc wp+1
_a2     lda wl
        sec
        sbc wc
        sta wl
        bcs _wr
        dec wl+1
        jmp _wr
_wd     jsr dos_close
        lda #<m_edited
        ldy #>m_edited
        bne _say
_bad    jsr dos_close
_fail   lda #<m_efail
        ldy #>m_efail
_say    jsr p_str
        jsr p_flush
        jmp to_prompt

hs      .byte 0
ln      .byte 0
rc      .byte 0
tl      .word 0
wl      .word 0
wp      .word 0
wc      .byte 0
m_ed    .null "Editing the text. .L lists it, .S saves, .A aborts."
m_edited .null "Message edited."
m_efail .null "The message could not be saved."
m_nomsg .null "No such message."

        .include "mslib.asm"
