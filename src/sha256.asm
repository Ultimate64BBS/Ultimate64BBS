; sha256.asm - SHA-256 of a short message (up to 55 bytes, which is one block), for the
; password hashes. Words are kept little-endian in memory so that the adds carry from the
; first byte; the message and the digest are big-endian bytes as in the standard.
;
; Use: put the message in sh_in, its length in sh_n (0-55), jsr sha256_one; the 32 byte
; digest is in sh_out. To hash a digest again (to slow guessing down) copy sh_out to
; sh_in, set sh_n to 32 and call again. It takes about 0.2 s at 1 MHz and blocks
; everything else while it runs.

        .virtual $CE00          ; variables, not part of the program ($C800-$CBFF are the node rings)
sh_w    .fill 256               ; the message schedule, 64 words
sh_v    .fill 32                ; a..h, the working variables
sh_hh   .fill 32                ; the hash state H0..H7
sh_in   .fill 64                ; the message block
sh_out  .fill 32                ; the digest
sh_t1   .fill 4
sh_t2   .fill 4
sh_x    .fill 4
sh_y    .fill 4
sh_r    .fill 4
sh_acc  .fill 4
sh_i    .fill 1
sh_n    .fill 1
        .endvirtual

; --- 32 bit helpers: words are four bytes at an absolute address ---------------------
mov32  .macro            ; \1 = \2
        .for i = 0, i < 4, i += 1
        lda \2 + i
        sta \1 + i
        .next
        .endm

clr32  .macro            ; \1 = 0
        lda #0
        .for i = 0, i < 4, i += 1
        sta \1 + i
        .next
        .endm

add32  .macro            ; \1 = \2 + \3
        clc
        .for i = 0, i < 4, i += 1
        lda \2 + i
        adc \3 + i
        sta \1 + i
        .next
        .endm

addx32  .macro           ; \1 = \1 + the word at \2 + X
        clc
        .for i = 0, i < 4, i += 1
        lda \1 + i
        adc \2 + i,x
        sta \1 + i
        .next
        .endm

xor32  .macro            ; \1 = \2 ^ \3
        .for i = 0, i < 4, i += 1
        lda \2 + i
        eor \3 + i
        sta \1 + i
        .next
        .endm

and32  .macro            ; \1 = \2 & \3
        .for i = 0, i < 4, i += 1
        lda \2 + i
        and \3 + i
        sta \1 + i
        .next
        .endm

or32  .macro             ; \1 = \2 | \3
        .for i = 0, i < 4, i += 1
        lda \2 + i
        ora \3 + i
        sta \1 + i
        .next
        .endm

rotx  .macro             ; sh_acc ^= \1 rotated right by \2 bits
        .for i = 0, i < 4, i += 1
        lda \1 + ((i + (\2 / 8)) % 4)
        sta sh_r + i
        .next
        .if (\2 % 8) > 0
        ldx #\2 % 8
        jsr sh_ror
        .endif
        .for i = 0, i < 4, i += 1
        lda sh_acc + i
        eor sh_r + i
        sta sh_acc + i
        .next
        .endm

shrx  .macro             ; sh_acc ^= \1 shifted right by \2 bits (zeros come in)
        .for i = 0, i < 4, i += 1
        .if (i + (\2 / 8)) < 4
        lda \1 + i + (\2 / 8)
        .else
        lda #0
        .endif
        sta sh_r + i
        .next
        .if (\2 % 8) > 0
        ldx #\2 % 8
        jsr sh_shr
        .endif
        .for i = 0, i < 4, i += 1
        lda sh_acc + i
        eor sh_r + i
        sta sh_acc + i
        .next
        .endm

; sh_ror: X times, rotate the word sh_r right by one bit
sh_ror:
_l      lsr sh_r+3
        ror sh_r+2
        ror sh_r+1
        ror sh_r
        bcc _n
        lda sh_r+3
        ora #$80
        sta sh_r+3
_n      dex
        bne _l
        rts

; sh_shr: X times, shift the word sh_r right by one bit
sh_shr:
_l      lsr sh_r+3
        ror sh_r+2
        ror sh_r+1
        ror sh_r
        dex
        bne _l
        rts

; ---------------------------------------------------------------------------
; sha256_one: hash sh_in[0..sh_n-1]; the digest ends up in sh_out
sha256_one:
        ldx sh_n                ; pad: 0x80, zeros, the length in bits (big-endian) at the end
        lda #$80
        sta sh_in,x
        inx
        lda #0
_z      cpx #62
        bcs _len
        sta sh_in,x
        inx
        bne _z
_len    lda sh_n                ; n * 8 as 16 bits
        sta sh_x
        lda #0
        sta sh_x+1
        .for i = 0, i < 3, i += 1
        asl sh_x
        rol sh_x+1
        .next
        lda sh_x+1
        sta sh_in+62
        lda sh_x
        sta sh_in+63

        ldx #31                 ; H = the starting values
_iv     lda sh_ivs,x
        sta sh_hh,x
        sta sh_v,x
        dex
        bpl _iv

        ; the schedule: W[0..15] from the block (big-endian bytes -> little-endian words)
        ldx #0
_w      lda sh_in+3,x
        sta sh_w,x
        lda sh_in+2,x
        sta sh_w+1,x
        lda sh_in+1,x
        sta sh_w+2,x
        lda sh_in,x
        sta sh_w+3,x
        inx
        inx
        inx
        inx
        cpx #64
        bcc _w

        ; W[16..63] = s1(W[i-2]) + W[i-7] + s0(W[i-15]) + W[i-16]
        ldx #64                 ; X = 4 * i
_s      stx sh_i
        .for i = 0, i < 4, i += 1
        lda sh_w - 60 + i,x     ; W[i-15]
        sta sh_x + i
        .next
        #clr32 sh_acc
        #rotx sh_x, 7
        #rotx sh_x, 18
        #shrx sh_x, 3
        #mov32 sh_t1, sh_acc    ; s0
        ldx sh_i
        .for i = 0, i < 4, i += 1
        lda sh_w - 8 + i,x      ; W[i-2]
        sta sh_x + i
        .next
        #clr32 sh_acc
        #rotx sh_x, 17
        #rotx sh_x, 19
        #shrx sh_x, 10
        ldx sh_i
        #addx32 sh_t1, sh_w - 28        ; + W[i-7]
        #addx32 sh_t1, sh_w - 64        ; + W[i-16]
        #add32 sh_t1, sh_t1, sh_acc     ; + s1
        .for i = 0, i < 4, i += 1
        lda sh_t1 + i
        sta sh_w + i,x
        .next
        inx
        inx
        inx
        inx
        beq _sd                 ; X wraps to 0 after word 63
        jmp _s
_sd

        ; the 64 rounds
        ldx #0
_r      stx sh_i
        ; T1 = h + S1(e) + Ch(e,f,g) + K[t] + W[t]
        #clr32 sh_acc
        #rotx sh_v+16, 6
        #rotx sh_v+16, 11
        #rotx sh_v+16, 25
        #add32 sh_t1, sh_v+28, sh_acc
        #xor32 sh_x, sh_v+20, sh_v+24   ; Ch = g ^ (e & (f ^ g))
        #and32 sh_x, sh_x, sh_v+16
        #xor32 sh_x, sh_x, sh_v+24
        #add32 sh_t1, sh_t1, sh_x
        ldx sh_i
        #addx32 sh_t1, sh_k
        #addx32 sh_t1, sh_w
        ; T2 = S0(a) + Maj(a,b,c)
        #clr32 sh_acc
        #rotx sh_v, 2
        #rotx sh_v, 13
        #rotx sh_v, 22
        #mov32 sh_t2, sh_acc
        #or32 sh_x, sh_v, sh_v+4        ; Maj = (a & b) | (c & (a | b))
        #and32 sh_x, sh_x, sh_v+8
        #and32 sh_y, sh_v, sh_v+4
        #or32 sh_x, sh_x, sh_y
        #add32 sh_t2, sh_t2, sh_x
        ; new e = d + T1, new a = T1 + T2
        #add32 sh_x, sh_v+12, sh_t1
        #add32 sh_y, sh_t1, sh_t2
        #mov32 sh_v+28, sh_v+24         ; h = g
        #mov32 sh_v+24, sh_v+20         ; g = f
        #mov32 sh_v+20, sh_v+16         ; f = e
        #mov32 sh_v+16, sh_x            ; e = d + T1
        #mov32 sh_v+12, sh_v+8          ; d = c
        #mov32 sh_v+8, sh_v+4           ; c = b
        #mov32 sh_v+4, sh_v             ; b = a
        #mov32 sh_v, sh_y               ; a = T1 + T2
        ldx sh_i
        inx
        inx
        inx
        inx
        beq _fin
        jmp _r
_fin
        ; H = H + working variables, written out big-endian
        ldx #0
        ldy #0
_h      clc
        lda sh_hh,x
        adc sh_v,x
        sta sh_t1
        lda sh_hh+1,x
        adc sh_v+1,x
        sta sh_t1+1
        lda sh_hh+2,x
        adc sh_v+2,x
        sta sh_t1+2
        lda sh_hh+3,x
        adc sh_v+3,x
        sta sh_t1+3
        lda sh_t1+3
        sta sh_out,x
        lda sh_t1+2
        sta sh_out+1,x
        lda sh_t1+1
        sta sh_out+2,x
        lda sh_t1
        sta sh_out+3,x
        inx
        inx
        inx
        inx
        cpx #32
        bcc _h
        rts

; the starting hash values and the round constants, little-endian
sh_ivs
        .byte $67, $e6, $09, $6a
        .byte $85, $ae, $67, $bb
        .byte $72, $f3, $6e, $3c
        .byte $3a, $f5, $4f, $a5
        .byte $7f, $52, $0e, $51
        .byte $8c, $68, $05, $9b
        .byte $ab, $d9, $83, $1f
        .byte $19, $cd, $e0, $5b
sh_k
        .byte $98, $2f, $8a, $42
        .byte $91, $44, $37, $71
        .byte $cf, $fb, $c0, $b5
        .byte $a5, $db, $b5, $e9
        .byte $5b, $c2, $56, $39
        .byte $f1, $11, $f1, $59
        .byte $a4, $82, $3f, $92
        .byte $d5, $5e, $1c, $ab
        .byte $98, $aa, $07, $d8
        .byte $01, $5b, $83, $12
        .byte $be, $85, $31, $24
        .byte $c3, $7d, $0c, $55
        .byte $74, $5d, $be, $72
        .byte $fe, $b1, $de, $80
        .byte $a7, $06, $dc, $9b
        .byte $74, $f1, $9b, $c1
        .byte $c1, $69, $9b, $e4
        .byte $86, $47, $be, $ef
        .byte $c6, $9d, $c1, $0f
        .byte $cc, $a1, $0c, $24
        .byte $6f, $2c, $e9, $2d
        .byte $aa, $84, $74, $4a
        .byte $dc, $a9, $b0, $5c
        .byte $da, $88, $f9, $76
        .byte $52, $51, $3e, $98
        .byte $6d, $c6, $31, $a8
        .byte $c8, $27, $03, $b0
        .byte $c7, $7f, $59, $bf
        .byte $f3, $0b, $e0, $c6
        .byte $47, $91, $a7, $d5
        .byte $51, $63, $ca, $06
        .byte $67, $29, $29, $14
        .byte $85, $0a, $b7, $27
        .byte $38, $21, $1b, $2e
        .byte $fc, $6d, $2c, $4d
        .byte $13, $0d, $38, $53
        .byte $54, $73, $0a, $65
        .byte $bb, $0a, $6a, $76
        .byte $2e, $c9, $c2, $81
        .byte $85, $2c, $72, $92
        .byte $a1, $e8, $bf, $a2
        .byte $4b, $66, $1a, $a8
        .byte $70, $8b, $4b, $c2
        .byte $a3, $51, $6c, $c7
        .byte $19, $e8, $92, $d1
        .byte $24, $06, $99, $d6
        .byte $85, $35, $0e, $f4
        .byte $70, $a0, $6a, $10
        .byte $16, $c1, $a4, $19
        .byte $08, $6c, $37, $1e
        .byte $4c, $77, $48, $27
        .byte $b5, $bc, $b0, $34
        .byte $b3, $0c, $1c, $39
        .byte $4a, $aa, $d8, $4e
        .byte $4f, $ca, $9c, $5b
        .byte $f3, $6f, $2e, $68
        .byte $ee, $82, $8f, $74
        .byte $6f, $63, $a5, $78
        .byte $14, $78, $c8, $84
        .byte $08, $02, $c7, $8c
        .byte $fa, $ff, $be, $90
        .byte $eb, $6c, $50, $a4
        .byte $f7, $a3, $f9, $be
        .byte $f2, $78, $71, $c6
