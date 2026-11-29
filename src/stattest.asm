; stattest.asm - what do DOS FILE_STAT / FILE_INFO answer? (a probe, not part of the board)
CHROUT = $FFD2
        .enc "none"
        * = $0801
        .word _n, 10
        .byte $9E
        .text "2061"
        .byte 0
_n      .word 0
        jmp start
RDTIM = $FFDE               ; KERNAL jiffy clock
        .include "uci.asm"

ix      .byte 0
cp = $FD

; cmd: A/Y -> length byte then command bytes; sends, prints status text and up to 12 answer bytes
cmd:
        sta cp
        sty cp+1
        ldy #0
        lda (cp),y
        sta ix
        jsr uci_begin
        ldy #1
_s      lda (cp),y
        sta UCI_CMD
        iny
        dec ix
        bne _s
        jsr uci_push
        jsr uci_complete
        lda #'S'
        jsr CHROUT
        lda #':'
        jsr CHROUT
        ldx #0
_t      cpx uci_stat_len
        bcs _td
        lda uci_stat,x
        stx ix
        jsr CHROUT
        ldx ix
        inx
        bne _t
_td     lda #' '
        jsr CHROUT
        lda #'L'
        jsr CHROUT
        lda uci_resp_len
        jsr phex
        lda #' '
        jsr CHROUT
        ldx #0
_r      cpx uci_resp_len
        bcs _rd
        cpx #12
        bcs _rd
        lda uci_resp,x
        stx ix
        jsr phex
        lda #' '
        jsr CHROUT
        ldx ix
        inx
        bne _r
_rd     lda #13
        jmp CHROUT

phex:   pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr _nib
        pla
        and #$0F
_nib    cmp #10
        bcc _d
        adc #6
_d      adc #'0'
        jmp CHROUT

start:
        jsr uci_detect
        lda #200
        sta uci_timeout
        lda #<c_cd
        ldy #>c_cd
        jsr cmd
        lda #<c_stat
        ldy #>c_stat
        jsr cmd
        lda #<c_stat2
        ldy #>c_stat2
        jsr cmd
        lda #<c_open
        ldy #>c_open
        jsr cmd
        lda #<c_info
        ldy #>c_info
        jsr cmd
        lda #<c_close
        ldy #>c_close
        jsr cmd
        lda #<c_open1
        ldy #>c_open1
        jsr cmd
        lda #<c_seek
        ldy #>c_seek
        jsr cmd
        lda #<c_read
        ldy #>c_read
        jsr cmd
        lda #<c_close
        ldy #>c_close
        jsr cmd
        rts

c_cd    .byte c_cd_e - c_cd - 1
        .byte $01, $11
        .text "/SD/U64BBS/LOG"
c_cd_e
c_stat  .byte c_stat_e - c_stat - 1
        .byte $01, $08
        .text "20261128.TXT"
c_stat_e
c_stat2 .byte c_stat2_e - c_stat2 - 1
        .byte $01, $08
        .text "NOCLOCK.TXT"
c_stat2_e
c_open  .byte c_open_e - c_open - 1
        .byte $01, $02, $02
        .text "20261128.TXT"
c_open_e
c_info  .byte 3, $01, $07, $00
c_close .byte 3, $01, $03, $00
c_open1 .byte c_open1_e - c_open1 - 1
        .byte $01, $02, $01
        .text "20261128.TXT"
c_open1_e
c_seek  .byte 7, $01, $06, $00, $00, $00, $00, $00
c_read  .byte 5, $01, $04, $20, $00, $00
