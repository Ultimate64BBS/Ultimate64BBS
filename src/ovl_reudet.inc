; ---------------------------------------------------------------------------
; reu_detect: C=0 and reu_k set if a REU of 1 MB or more is there, else C=1.
;   reu_k = number of the size steps that checked out: the steps are the REU having
;   banks 3, 7, 15, 31, 63, 127 and 255 (4 banks = 256 KB, up to 256 banks = 16 MB);
;   a REU with 2^n banks passes n-1 steps, so 16 banks = 3 and 256 banks = 7.
;   reu_mb = the size in MB (reu_k >= 3).
reu_detect:
        lda #0
        sta reu_k
        sta reu_mb
        lda #$A5                ; do the registers answer? (without a REU they read $FF)
        sta REU_ADDR+1
        lda REU_ADDR+1
        cmp #$A5
        bne _none
        lda #$5A
        sta REU_ADDR+1
        lda REU_ADDR+1
        cmp #$5A
        bne _none

        ; the last byte of each bank in reu_banks: remember what is there, then
        ; give each its own marker and see that every earlier marker is still intact
        ldx #0
_save   lda reu_banks,x
        sta reu_bank
        stx reu_i
        jsr _at_end
        lda #RC_FETCH
        jsr _byte
        ldx reu_i
        lda reu_tmp
        sta reu_old,x
        inx
        cpx #7
        bcc _save

        ldx #0                  ; X = the step being tried
_try    stx reu_i
        lda reu_banks,x
        sta reu_bank
        jsr _at_end
        txa
        clc
        adc #$A1
        sta reu_tmp
        lda #RC_STASH
        jsr _byte               ; marker for this step
        lda #$00
        sta reu_tmp
        lda #RC_FETCH
        jsr _byte               ; read it back
        lda reu_tmp
        ldx reu_i
        txa
        clc
        adc #$A1
        cmp reu_tmp
        bne _end
        ldy #0                  ; every earlier marker must still be there
_prev   cpy reu_i
        beq _ok
        lda reu_banks,y
        sta reu_bank
        sty reu_j
        jsr _at_end
        lda #$00
        sta reu_tmp
        lda #RC_FETCH
        jsr _byte
        lda reu_j
        clc
        adc #$A1
        cmp reu_tmp
        bne _end
        ldy reu_j
        iny
        bne _prev
_ok     ldx reu_i
        inx
        stx reu_k
        cpx #7
        bcc _try

_end    ldx #6                  ; put back what was there
_rest   lda reu_banks,x
        sta reu_bank
        stx reu_i
        jsr _at_end
        ldx reu_i
        lda reu_old,x
        sta reu_tmp
        lda #RC_STASH
        jsr _byte
        ldx reu_i
        dex
        bpl _rest

        lda reu_k
        cmp #REU_MIN_K
        bcc _none
        sec
        sbc #REU_MIN_K-1        ; 3 -> 1 MB, 4 -> 2, 5 -> 4, 6 -> 8, 7 -> 16
        tax
        lda #1
_mb     dex
        beq _got
        asl a
        bne _mb
_got    sta reu_mb
        clc
        rts
_none   sec
        rts

_at_end lda #$FF                ; offset $FFFF in the bank in reu_bank
        sta reu_off
        sta reu_off+1
        rts
; _byte: A = RC_STASH or RC_FETCH for the one byte in reu_tmp
_byte   pha
        lda #<reu_tmp
        sta reu_c64
        lda #>reu_tmp
        sta reu_c64+1
        lda #1
        sta reu_len
        lda #0
        sta reu_len+1
        pla
        jmp reu_do

reu_banks  .byte 3, 7, 15, 31, 63, 127, 255
reu_old    .fill 7, 0
