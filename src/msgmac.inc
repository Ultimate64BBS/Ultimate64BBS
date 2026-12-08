; msgmac.inc - #named "NAME": a message of an overlay that is the section NAME of a MODULE.TXT (GLOBAL's for most overlays: MSG_DEF) (see msg.inc)
named   .macro
        .byte 1
        .null \1
        .endm
