; tests/shatest.asm - runs sha256_one on its own (tests/sha.py drives it)
        * = $0801
        .word _next
        .word 10
        .byte $9E
        .text "2061"
        .byte 0
_next   .word 0
        * = 2061
        jsr sha256_one
        rts
        .include "../src/sha256.asm"
