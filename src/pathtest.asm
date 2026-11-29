; ---------------------------------------------------------------------------
; pathtest.asm - how to get into a subfolder and back out on this drive
;
; Setup: in the folder you run this from, make a folder T that holds a file
; HI.TXT (any text). Then run it from that folder.
; For each way of returning to the root it prints:
;   ENTER  - whether CD:T let us read T's HI.TXT
;   BACK   - OK if, after the return command, HI.TXT can no longer be read
; The first way that says BACK OK is the one to use. (Earlier test: the path
; in the file name does not work; CD:T and CD/T do.)
; ---------------------------------------------------------------------------
        .enc "none"
CHROUT = $FFD2
SETLFS = $FFBA
SETNAM = $FFBD
OPEN   = $FFC0
CLOSE  = $FFC3
CHKIN  = $FFC6
CLRCHN = $FFCC
CHRIN  = $FFCF
READST = $FFB7
ZP     = $FB

        * = $0801
        .word _n, 10
        .byte $9e
        .text "2061"
        .byte 0
_n      .word 0

start:  lda #$93
        jsr CHROUT
        lda #<s_title
        ldy #>s_title
        jsr print
        lda #0
        sta idx
_next   lda idx
        asl a
        asl a
        asl a                   ; 8 bytes per method: length + 7 text
        tax
        lda methods,x
        beq _end
        stx mx
        lda #<s_enter           ; into T
        ldy #>s_enter
        jsr print
        ldx #<c_t
        ldy #>c_t
        lda #4
        jsr dos
        ldx #<n_h
        ldy #>n_h
        lda #6
        jsr chk
        jsr yesno
        ldx mx                  ; the return command
        lda methods,x
        sta rlen
        inx
        stx mx
        lda #<s_try
        ldy #>s_try
        jsr print
        ldx mx
        ldy #0
_pm     lda methods,x
        beq _pd
        jsr CHROUT
        inx
        iny
        cpy rlen
        bcc _pm
_pd     lda #' '
        jsr CHROUT
        lda mx
        clc
        adc #<methods
        tax
        lda #>methods
        adc #0
        tay
        lda rlen
        jsr dos
        lda #<s_back
        ldy #>s_back
        jsr print
        ldx #<n_h               ; back at the root means HI.TXT can no longer be read
        ldy #>n_h
        lda #6
        jsr chk
        lda #0                  ; invert: carry set (not found) = returned
        rol a
        eor #1
        lsr a
        jsr yesno
        inc idx
        lda idx
        cmp #4
        bcc _next
_end    lda #<s_end
        ldy #>s_end
        jmp print

yesno:  bcs _no
        lda #<s_ok
        ldy #>s_ok
        jmp print
_no     lda #<s_no
        ldy #>s_no
        jmp print

; send a DOS command (A = length, X/Y = text) on channel 15
dos:    jsr SETNAM
        lda #15
        ldx #8
        ldy #15
        jsr SETLFS
        jsr OPEN
        lda #15
        jmp CLOSE

; chk: A = length, X/Y = name. C=0 if the file opened and gave a byte without error
chk:    jsr SETNAM
        lda #2
        ldx #8
        ldy #2
        jsr SETLFS
        jsr OPEN
        bcs _bad
        ldx #2
        jsr CHKIN
        bcs _bad
        jsr CHRIN
        jsr READST
        and #$BF
        bne _bad
        jsr CLRCHN
        lda #2
        jsr CLOSE
        clc
        rts
_bad    jsr CLRCHN
        lda #2
        jsr CLOSE
        sec
        rts

print:  sta ZP
        sty ZP+1
        ldy #0
_l      lda (ZP),y
        beq _e
        jsr CHROUT
        iny
        bne _l
_e      rts

idx     .byte 0
mx      .byte 0
rlen     .byte 0
n_h     .text "HI.TXT"
c_t     .text "CD:T"
; return commands: length, text (7 bytes each, padded)
methods .byte 4
        .text "CD:/", 0, 0, 0
        .byte 4
        .text "CD//", 0, 0, 0
        .byte 4
        .text "CD:", $5F, 0, 0, 0
        .byte 5
        .text "CD:..", 0, 0
        .byte 0
s_title .text "PATH TEST", 13, 0
s_enter .text 13, "ENTER CD:T ", 0
s_try   .text 13, "  RETURN WITH ", 0
s_back  .text "  BACK ", 0
s_ok    .text "OK", 0
s_no    .text "NO", 0
s_end   .text 13, 13, "DONE", 13, 0
