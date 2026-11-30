; tests/cmdtest.asm - the command parser on its own (tests/cmdsim.py drives it)
        * = $0801
        .word _next
        .word 10
        .byte $9E
        .text "2061"
        .byte 0
_next   .word 0
        * = 2061
        rts
        .enc "none"
CMD_VARS = $9E00
        .include "../src/cmd.asm"
        .include "../src/cmd_compile.asm"
