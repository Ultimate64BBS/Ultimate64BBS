; Test image for the screen interpreter: just the libraries, driven by tests/mcisim.py
        * = $0801
        .word _n, 10
        .byte $9e
        .text "2061"
        .byte 0
_n      .word 0
        rts
CHROUT = $FFD2
RDTIM  = $FFDE
ZP_STR = $F9
ZP_CT  = $FB
        .include "../src/mux.asm"
        .include "../src/viewstub.asm"
        .include "../src/mci.asm"
        .include "../src/screen.asm"
        .include "../src/uci.asm"
        .include "../src/dos.asm"
cf_click .byte 0
        .include "../src/bss.inc"

mux_hello2  lda #0              ; (the test image has no relay hello)
            rts
            .dsection init
