; ---------------------------------------------------------------------------
; lz4.asm - LZ4 block decoder (64tass), used by the installer
;
;   lz4_src (2 bytes) = the compressed data   lz4_end (2) = the address after it
;   lz4_dst (2) = where the output goes
; lz4 decodes until the source is used up; lz4_dst then points after the output.
; The block must end with literals (mkpak.py makes sure it does).
; Zero page: $F9-$FE are used.
; ---------------------------------------------------------------------------
LZ_S = $FB                      ; source
LZ_D = $FD                      ; destination
LZ_M = $F9                      ; match source
LZ_N = $F7                      ; length (16 bit)

lz4_src  .word 0
lz4_end  .word 0
lz4_dst  .word 0
lz_tok   .byte 0
lz_off   .word 0

lz4:    lda lz4_src
        sta LZ_S
        lda lz4_src+1
        sta LZ_S+1
        lda lz4_dst
        sta LZ_D
        lda lz4_dst+1
        sta LZ_D+1
        ldy #0
_tok    lda (LZ_S),y
        jsr _is
        sta lz_tok
        lsr a
        lsr a
        lsr a
        lsr a
        sta LZ_N
        sty LZ_N+1
        cmp #15
        bne _lcp
_le     lda (LZ_S),y            ; more literal length bytes
        jsr _is
        pha
        clc
        adc LZ_N
        sta LZ_N
        bcc _n1
        inc LZ_N+1
_n1     pla
        cmp #255
        beq _le
_lcp    lda LZ_N                ; copy the literals
        ora LZ_N+1
        beq _end
_l1     lda (LZ_S),y
        sta (LZ_D),y
        jsr _is
        jsr _id
        jsr _dn
        bne _l1
_end    lda LZ_S                ; the source used up?
        cmp lz4_end
        lda LZ_S+1
        sbc lz4_end+1
        bcc _off
        lda LZ_D
        sta lz4_dst
        lda LZ_D+1
        sta lz4_dst+1
        rts
_off    lda (LZ_S),y            ; the match: offset, then length
        jsr _is
        sta lz_off
        lda (LZ_S),y
        jsr _is
        sta lz_off+1
        sec
        lda LZ_D
        sbc lz_off
        sta LZ_M
        lda LZ_D+1
        sbc lz_off+1
        sta LZ_M+1
        lda lz_tok
        and #15
        sta LZ_N
        sty LZ_N+1
        cmp #15
        bne _m4
_me     lda (LZ_S),y
        jsr _is
        pha
        clc
        adc LZ_N
        sta LZ_N
        bcc _n2
        inc LZ_N+1
_n2     pla
        cmp #255
        beq _me
_m4     clc                     ; the length is 4 more than the nibble
        lda LZ_N
        adc #4
        sta LZ_N
        bcc _mc
        inc LZ_N+1
_mc     lda (LZ_M),y
        sta (LZ_D),y
        inc LZ_M
        bne _n3
        inc LZ_M+1
_n3     jsr _id
        jsr _dn
        bne _mc
        jmp _tok
_is     inc LZ_S                ; (keeps A)
        bne _r
        inc LZ_S+1
_r      rts
_id     inc LZ_D
        bne _r2
        inc LZ_D+1
_r2     rts
_dn     lda LZ_N                ; count one down: Z=1 when none left
        bne _d1
        dec LZ_N+1
_d1     dec LZ_N
        lda LZ_N
        ora LZ_N+1
        rts
