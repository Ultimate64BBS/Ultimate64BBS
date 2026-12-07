; ---------------------------------------------------------------------------
; muxdemo.asm - echo board over the mux link (64tass)
;
; Connects to the relay (192.168.1.2:6400), runs DEMO_NODES nodes on one
; socket and echoes what each caller types. Q hangs up. RUN/STOP quits.
; The screen shows each node's state and the number of calls.
; ---------------------------------------------------------------------------

        .enc "none"

CHROUT = $FFD2
GETIN  = $FFE4
LINPRT = $BDCD
ZP_STR = $F9

RELAY_PORT = 6400
; DEMO_NODES and BUILD come from build.sh (-D)

print   .macro
        lda #<\1
        ldy #>\1
        jsr print_str
.endm

        * = $0801
        .word _next, 10
        .byte $9e
        .text "2061"
        .byte 0
_next   .word 0
        .cerror * != 2061, "start must be at 2061 for the SYS"

start:
        lda $D020
        sta old_border
        lda $D021
        sta old_bg
        lda $0286
        sta old_ink
        lda #0
        sta $D020
        sta $D021
        lda #$0F
        sta $0286
        lda #$93
        jsr CHROUT
        #print s_banner
        lda #>BUILD
        ldx #<BUILD
        jsr LINPRT
        lda #13
        jsr CHROUT
        jsr uci_detect
        bcc _found
        #print s_nouci
        jmp restore
_found  lda #<default_host
        sta ZP_HOST
        lda #>default_host
        sta ZP_HOST+1
        lda #<RELAY_PORT
        sta net_port
        lda #>RELAY_PORT
        sta net_port+1
        lda #DEMO_NODES
        jsr mux_open
        bcc _up
        #print s_fail
        lda mux_err
        jsr print_hex
        lda #13
        jsr CHROUT
        jmp restore
_up     #print s_up
        lda mux_nodes
        clc
        adc #'0'
        jsr CHROUT
        lda #13
        jsr CHROUT
        lda #1
        sta cur
_rdy    ldx cur
        jsr mux_ready
        inc cur
        lda cur
        cmp mux_nodes
        beq _rdy
        bcc _rdy
; --- main loop ---
loop:   jsr GETIN
        cmp #3                  ; RUN/STOP
        beq quit
        jsr mux_poll
        bcs lost
        lda mux_err
        bne lost
        ldx #1
_node   stx cur
        lda node_state,x
        cmp #ND_CALL
        bne _idle
        lda greeted,x
        bne _in
        lda #1
        sta greeted,x
        lda #<m_hello
        ldy #>m_hello
        jsr node_puts
        ldx cur
        lda cur
        clc
        adc #'0'
        jsr node_putc
        ldx cur
        lda #<m_help
        ldy #>m_help
        jsr node_puts
        ldx cur
_in     lda #0
        sta elen
_get    ldx cur
        jsr node_getc
        bcs _flush
        sta ch
        cmp #'Q'
        beq _quit
        cmp #'q'
        beq _quit
        ldx elen
        lda ch
        sta echobuf,x
        inc elen
        lda elen
        cmp #200
        bne _get
_flush  lda elen                ; echo what was typed in one frame
        beq _next
        sta mux_plen
        lda #<echobuf
        sta ZP_SRC
        lda #>echobuf
        sta ZP_SRC+1
        ldx cur
        lda elen
        jsr node_write
        jmp _next
_quit   lda elen
        beq _bye
        sta mux_plen
        lda #<echobuf
        sta ZP_SRC
        lda #>echobuf
        sta ZP_SRC+1
        ldx cur
        lda elen
        jsr node_write
_bye    ldx cur
        lda #<m_bye
        ldy #>m_bye
        jsr node_puts
        ldx cur
        jsr mux_hangup
        ldx cur
        lda #0
        sta greeted,x
        jsr mux_ready
        jmp _next
_idle   lda #0
        ldx cur
        sta greeted,x
        lda node_state,x
        bne _next               ; ND_DOWN after a caller dropped: take the next one
        jsr mux_ready
_next   ldx cur
        inx
        cpx mux_nodes
        beq _node
        bcc _node
        jsr show
        jmp loop
lost:   #print s_lost
        lda mux_err
        jsr print_hex
        lda #13
        jsr CHROUT
        jmp restore
quit:   lda #1
        sta cur
_dn     ldx cur
        jsr mux_down
        inc cur
        lda cur
        cmp mux_nodes
        beq _dn
        bcc _dn
restore:
        lda old_border
        sta $D020
        lda old_bg
        sta $D021
        lda old_ink
        sta $0286
        rts

; status line: home the cursor and print "N1 x N2 x ... CALLS n"
show:
        lda #$13                ; HOME
        jsr CHROUT
        lda #13
        jsr CHROUT
        lda #13
        jsr CHROUT
        ldx #1
_s      stx cur
        lda #'N'
        jsr CHROUT
        lda cur
        clc
        adc #'0'
        jsr CHROUT
        lda #' '
        jsr CHROUT
        ldx cur
        lda node_state,x
        asl a
        asl a
        sta ti
        lda #4
        sta tn
_t      ldx ti
        lda st_text,x
        jsr CHROUT
        inc ti
        dec tn
        bne _t
        lda #13
        jsr CHROUT
        ldx cur
        inx
        cpx mux_nodes
        beq _s
        bcc _s
        #print s_calls
        lda #0
        ldx mux_calls
        jsr LINPRT
        lda #' '
        jsr CHROUT
        rts

print_str:
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
_p      sty psi
        lda (ZP_STR),y
        beq _e
        jsr CHROUT
        ldy psi
        iny
        bne _p
_e      rts

print_hex:
        pha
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

cur         .byte 0
ti          .byte 0
tn          .byte 0
psi         .byte 0
ch          .byte 0
elen        .byte 0
old_border  .byte 0
old_bg      .byte 0
old_ink     .byte 0
greeted     .fill 6, 0
default_host .text "192.168.1.2", 0
st_text     .text "DOWN", "RDY ", "CALL"
        .byte 0
s_banner    .text "ULTIMATE64 BBS MUX DEMO BUILD ", 0
s_nouci     .text "NO ULTIMATE COMMAND INTERFACE", 13, 0
s_fail      .text "MUX OPEN FAILED ERR $", 0
s_up        .text "LINK UP, NODES ", 0
s_lost      .text "LINK LOST ERR $", 0
s_calls     .text "CALLS ", 0
m_hello     .text 13, "WELCOME TO NODE ", 0
m_help      .text 13, "TYPE; Q TO LEAVE", 13, 0
m_bye       .text 13, "BYE", 13, 0

echobuf     .fill 200

; the hello: FF 03 02 nodes, host H, one board with no ports of its own, named D
mux_hello2  ldx #14
_h          lda dm_hello,x
            sta txbuf,x
            dex
            bpl _h
            lda mux_nodes
            sta txbuf+3
            lda #15
            rts
dm_hello    .byte $FF, 3, 2, 0, 1, 1, 'H', 0, 0, 0, 0, 1, 'D', 0, 0

        .include "mux.asm"
        .include "viewstub.asm"
RDTIM = $FFDE               ; KERNAL jiffy clock
        .include "uci.asm"
