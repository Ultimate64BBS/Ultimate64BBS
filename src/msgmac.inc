; msgmac.inc - #named "NAME": a message of an overlay that is the section NAME of MAIN's MODULE.TXT (see msg.inc)
named   .macro
        .byte 1
        .null \1
        .endm
