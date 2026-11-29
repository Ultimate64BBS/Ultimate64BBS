; Test image for the screen interpreter: just the libraries, driven by tests/mcisim.py
        * = $0801
        .word _n, 10
        .byte $9e
        .text "2061"
        .byte 0
_n      .word 0
        rts
        .include "../src/mux.asm"
        .include "../src/mci.asm"
        .include "../src/screen.asm"
        .include "../src/uci.asm"
