; msg.inc - msg_say, included in every overlay that says a message of the board (so a sysop can change its words and colours).
; The routine is small, so each overlay has its own copy and the core stays small.

; (MSG_DEF, the screen whose module holds the overlay's messages, is set by the overlay before it includes this file)

; msg_say: A/Y = the name (0 at its end) of a section of the MODULE.TXT of the overlay's module (MSG_DEF: GLOBAL's for most overlays): say it to node cur now, in the state the node
; is in. C=1: the board has no such section (the caller says its own text). The words and colours of the board's
; messages live in MODULE.TXT, so a sysop changes them there.
msg_say:
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
_c      lda (ZP_STR),y
        beq _e
        sta sc_name,y
        iny
        bne _c
_e      sty sc_nlen
        lda which               ; (the screen the node is in stays the one it is in)
        pha
        lda msg_which           ; (the module of MSG_DEF, unless the overlay says another screen)
        sta which
        jsr tb_fetch
        bcs _y
        jsr sect_find
        bcs _y
        ldx cur
        lda bstate,x
        sta want
        lda #2                  ; (2: a message, see begin_screen)
        sta fromb
        jsr begin_screen
        jsr run_sync
        clc
_y      pla
        sta which
        rts

; msg_named: A/Y = a message of the overlay. One made with #named is said as its section (the output the overlay has
; collected is sent first: msg_flush is the overlay's) and C=0 comes back; any other text comes back as it is with C=1.
msg_named:
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        cmp #1
        beq _nm
        lda ZP_STR
        ldy ZP_STR+1
        sec
        rts
_nm     jsr msg_flush
        lda ZP_STR
        ldy ZP_STR+1
        clc
        adc #1
        bcc _s
        iny
_s      jsr msg_say
        clc
        rts
; msg_ob: msg_named for the overlays that run in the area list's protocol (the text goes to ($F7), the core shows ms_lo .. $F7 afterwards): the message
; is said at once (it needs the screen buffer, so what the list had built there is gone) and nothing is left to show, then the prompt follows
        .if MSG_DEF >= SCR_MBD
msg_ob  jsr msg_named
        lda ms_lo
        sta $F7
        lda ms_hi
        sta $F8
        rts
        .endif
msg_which   .byte MSG_DEF
