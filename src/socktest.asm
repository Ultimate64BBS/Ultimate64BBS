; ---------------------------------------------------------------------------
; socktest.asm - UCI socket concurrency test for Ultimate64 BBS (64tass)
;
; Answers the question the whole platform depends on: can one C64 Ultimate
; hold several TCP sockets open at once, and how fast can they be polled?
;
; It asks for a host and a node count, opens that many sockets to the host
; on port 6400 (the relay's BBS port), sends the relay's modem hello
; ($FF $02) on each so the relay keeps them all instead of replacing the
; previous one, then polls every socket round robin for 600 jiffies and
; reports how many polls it managed.
;
; If a READ blocks when no data is waiting, the poll times out and the test
; says so: that would mean sockets cannot be polled cooperatively.
; ---------------------------------------------------------------------------

        .enc "none"

CHROUT = $FFD2
GETIN  = $FFE4
LINPRT = $BDCD              ; BASIC: print unsigned number, A=high X=low

ZP_STR = $F9                ; string pointer for print_str

MAX_NODES   = 8
LINE_MAX    = 40
TEST_JIFFIES = 600          ; 10 seconds NTSC, 12 PAL
PHASE_JIFFIES = 300         ; length of the identify and write phases
RELAY_PORT  = 6400
; BUILD (set by build.sh with -D) is the build number shown in the banner.
; PROMPT_HOST (set by build.sh with -D): 1 asks for host[:port]; 0 always
; uses default_host and RELAY_PORT.
READ_TIMEOUT = 60           ; jiffies a single read may take

print .macro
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

; ---------------------------------------------------------------------------
start:
        lda $D020           ; remember the colors, then go black with grey text
        sta old_border
        lda $D021
        sta old_bg
        lda $0286
        sta old_ink
        lda #0
        sta $D020
        sta $D021
        #print s_banner
        lda #>BUILD
        ldx #<BUILD
        jsr LINPRT
        lda #13
        jsr CHROUT
        lda #13
        jsr CHROUT
        jsr uci_detect
        bcc _found
        #print s_nouci
        jmp restore_colors
_found
.if PROMPT_HOST != 0
        #print s_host
        jsr input_line
.else
        jsr use_default_host
.endif
        #print s_nodes
_key    jsr GETIN
        beq _key
        sec
        sbc #'0'
        cmp #1
        bcc _key
        cmp #MAX_NODES+1
        bcs _key
        sta nnodes
        clc
        adc #'0'
        jsr CHROUT
        lda #13
        jsr CHROUT

        lda #<linebuf
        sta ZP_HOST
        lda #>linebuf
        sta ZP_HOST+1
        jsr parse_port      ; "host:port" -> host string and net_port
        #print s_relay
        lda #<linebuf
        ldy #>linebuf
        jsr print_str
        lda #':'
        jsr CHROUT
        lda net_port+1
        ldx net_port
        jsr LINPRT
        lda #13
        jsr CHROUT

; ---- open the sockets -----------------------------------------------------
        lda #0
        sta nopen
_open   #print s_open
        lda nopen
        clc
        adc #1
        jsr print_a
        lda #250            ; opening can take a while (DNS, connect)
        sta uci_timeout
        jsr uci_net_open
        bcc _opened
        #print s_fail
        jmp _openfail
_opened ldx nopen
        sta handles,x
        sta nw_handle
        lda #<s_hello
        sta ZP_DATA
        lda #>s_hello
        sta ZP_DATA+1
        lda #2
        sta nw_len
        jsr uci_net_write
        bcc _hello_ok
        #print s_hellofail
        inc nopen           ; this one is open, so close it too
        jmp _closeall
_hello_ok
        #print s_ok
        inc nopen
        lda nopen
        cmp nnodes
        bcc _open
        jmp _poll_start
_openfail
        jsr print_status
        jmp _closeall

; ---- poll them ------------------------------------------------------------
_poll_start
        lda #READ_TIMEOUT
        sta uci_timeout
        lda #0
        sta polls
        sta polls+1
        sta rx
        sta rx+1
        sta rx+2
        sta timeouts
        sta empty
        sta empty+1
        sta lastst
        jsr RDTIM
        sta t0lo
        stx t0hi
_loop   ldx #0
_node   stx cur
        lda handles,x
        sta nr_handle
        jsr uci_net_read
        bcs _timeout
        inc polls
        bne _p1
        inc polls+1
_p1     lda uci_status
        sta lastst
        cmp #$02            ; measured on hardware: an empty read answers
        beq _empty          ; status $02 with a count of $FFFF
        lda uci_resp_len+1
        bne _hdr            ; 256 bytes or more: there is a header
        lda uci_resp_len
        cmp #2
        bcc _nodata         ; no count header at all
_hdr
        lda uci_resp+1
        cmp #$FF
        beq _empty
        lda uci_resp
        ora uci_resp+1
        beq _nodata
        clc                 ; got payload: add its count to rx
        lda rx
        adc uci_resp
        sta rx
        lda rx+1
        adc uci_resp+1
        sta rx+1
        lda rx+2
        adc #0
        sta rx+2
        jmp _nodata
_empty  inc empty
        bne _nodata
        inc empty+1
_nodata ldx cur
        inx
        cpx nnodes
        bcc _node
        jsr calc_elapsed
        lda ehi
        cmp #>TEST_JIFFIES
        bcc _loop
        bne _done
        lda elo
        cmp #<TEST_JIFFIES
        bcc _loop
        jmp _done
_timeout
        inc timeouts
        jsr calc_elapsed
        #print s_blocks

; ---- report ---------------------------------------------------------------
_done   #print s_r_nodes
        lda nnodes
        jsr print_a
        #print s_r_polls
        lda polls+1
        ldx polls
        jsr LINPRT
        #print s_r_empty
        lda empty+1
        ldx empty
        jsr LINPRT
        #print s_r_jiff
        lda ehi
        ldx elo
        jsr LINPRT
        #print s_r_rx
        lda rx+1
        ldx rx
        jsr LINPRT
        #print s_r_kb
        lda rx+2            ; kilobytes = rx / 1024 = (rx+2:rx+1) >> 2
        lsr a
        sta tmp+1
        lda rx+1
        ror a
        sta tmp
        lsr tmp+1
        ror tmp
        lda tmp+1
        ldx tmp
        jsr LINPRT
        #print s_r_tmo
        lda timeouts
        jsr print_a
        #print s_r_last
        lda lastst
        jsr print_hex
        lda #13
        jsr CHROUT

; ---- per command cost: identify (no socket) and 1 byte writes ----------
        lda timeouts
        bne _closeall
        jsr phase_identify
        jsr phase_write

; ---- close ---------------------------------------------------------------
_closeall
        lda #0
        sta cur
_c      lda cur
        cmp nopen
        bcs _end
        tax
        lda handles,x
        sta nc_handle
        lda #60
        sta uci_timeout
        jsr uci_net_close
        inc cur
        jmp _c
_end    #print s_done
        jmp restore_colors

; ---------------------------------------------------------------------------
; restore_colors: put back the border, background and text colors we found.
restore_colors:
        lda old_border
        sta $D020
        lda old_bg
        sta $D021
        lda old_ink
        sta $0286
        rts

; ---------------------------------------------------------------------------
; phase_identify: run the identify command back to back for PHASE_JIFFIES.
phase_identify:
        lda #0
        sta cnt
        sta cnt+1
        lda #READ_TIMEOUT
        sta uci_timeout
        jsr RDTIM
        sta t0lo
        stx t0hi
_l      jsr uci_net_identify
        bcs _x
        inc cnt
        bne _t
        inc cnt+1
_t      jsr calc_elapsed
        lda ehi
        cmp #>PHASE_JIFFIES
        bcc _l
        bne _x
        lda elo
        cmp #<PHASE_JIFFIES
        bcc _l
_x      #print s_r_id
        lda cnt+1
        ldx cnt
        jsr LINPRT
        jmp print_phase_time

; phase_write: write 1 byte (a NUL, which the relay's modem link ignores)
; to each node in turn for PHASE_JIFFIES.
phase_write:
        lda #0
        sta cnt
        sta cnt+1
        lda #<s_nul
        sta ZP_DATA
        lda #>s_nul
        sta ZP_DATA+1
        lda #1
        sta nw_len
        jsr RDTIM
        sta t0lo
        stx t0hi
_loop   ldx #0
_n      stx cur
        lda handles,x
        sta nw_handle
        jsr uci_net_write
        bcs _x
        inc cnt
        bne _nx
        inc cnt+1
_nx     ldx cur
        inx
        cpx nnodes
        bcc _n
        jsr calc_elapsed
        lda ehi
        cmp #>PHASE_JIFFIES
        bcc _loop
        bne _x
        lda elo
        cmp #<PHASE_JIFFIES
        bcc _loop
_x      #print s_r_wr
        lda cnt+1
        ldx cnt
        jsr LINPRT
; falls into print_phase_time

; print_phase_time: " IN n JIFFIES" and a newline.
print_phase_time:
        #print s_in
        lda ehi
        ldx elo
        jsr LINPRT
        lda #13
        jmp CHROUT

; calc_elapsed: elo/ehi = jiffies since t0lo/t0hi.
calc_elapsed:
        jsr RDTIM
        sec
        sbc t0lo
        sta elo
        txa
        sbc t0hi
        sta ehi
        rts

; print_str: A=low Y=high of a 0 terminated string.
print_str:
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _d
        sty save_y
        jsr CHROUT
        ldy save_y
        iny
        bne _l
_d      rts

; print_a: A as an unsigned decimal number.
print_a:
        tax
        lda #0
        jsr LINPRT
        rts

; print_hex: A as two hex digits, preceded by "$".
print_hex:
        pha
        lda #'$'
        jsr CHROUT
        pla
        pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr _nib
        pla
        and #$0F
_nib    cmp #10
        bcc _dig
        adc #6              ; carry is set: +7 in total
_dig    adc #'0'
        jmp CHROUT

; print_status: " ST=$xx" then a newline, for a failed command.
print_status:
        #print s_st
        lda uci_status
        jsr print_hex
        lda #13
        jmp CHROUT

; use_default_host: copy default_host into linebuf.
use_default_host:
        ldx #0
_c      lda default_host,x
        sta linebuf,x
        beq _fin
        inx
        bne _c
_fin    rts

; parse_port: split "host:port" in linebuf. net_port is RELAY_PORT unless
; a colon and a valid decimal port follow the host.
parse_port:
        lda #<RELAY_PORT
        sta net_port
        lda #>RELAY_PORT
        sta net_port+1
        ldx #0
_f      lda linebuf,x
        beq _none
        cmp #':'
        beq _colon
        inx
        bne _f
_none   rts
_colon  lda #0
        sta linebuf,x       ; end the host string at the colon
        inx
        lda linebuf,x
        beq _def            ; "host:" with no number
        lda #0
        sta net_port
        sta net_port+1
_d      lda linebuf,x
        beq _done
        sec
        sbc #'0'
        cmp #10
        bcs _def            ; not a digit
        sta tmpd
        lda net_port        ; net_port = net_port * 10 + digit
        sta tmp
        lda net_port+1
        sta tmp+1
        asl net_port
        rol net_port+1
        asl net_port
        rol net_port+1      ; * 4
        clc
        lda net_port
        adc tmp
        sta net_port
        lda net_port+1
        adc tmp+1
        sta net_port+1      ; * 5
        asl net_port
        rol net_port+1      ; * 10
        clc
        lda net_port
        adc tmpd
        sta net_port
        bcc _nc
        inc net_port+1
_nc     inx
        bne _d
_done   lda net_port
        ora net_port+1
        bne _ok
_def    lda #<RELAY_PORT    ; 0 or garbage: back to the default
        sta net_port
        lda #>RELAY_PORT
        sta net_port+1
_ok     rts

; input_line: read a line into linebuf (0 terminated); RETURN alone gives
; the default host. The length lives in linelen, not in a register: GETIN
; clobbers X and Y.
input_line:
        lda #0
        sta linelen
_k      jsr GETIN
        beq _k
        cmp #13
        beq _end
        cmp #$14            ; DEL
        bne _ch
        lda linelen
        beq _k
        dec linelen
        lda #$14
        jsr CHROUT
        jmp _k
_ch     ldy linelen
        cpy #LINE_MAX
        bcs _k
        sta linebuf,y
        inc linelen
        jsr CHROUT          ; echo (A still holds the key)
        jmp _k
_end    lda #13
        jsr CHROUT
        lda linelen
        bne _term
        jmp use_default_host ; empty: use the default
_term   ldy linelen
        lda #0
        sta linebuf,y
_fin    rts

RDTIM = $FFDE               ; KERNAL jiffy clock
        .include "uci.asm"

; ---------------------------------------------------------------------------
default_host .null "192.168.1.2"
s_hello      .byte $ff, $02
s_nul        .byte $00

s_banner     .null 155, 147, "ULTIMATE64 BBS SOCKET TEST BUILD "   ; 155 = light grey, 147 = clear
s_nouci      .null "NO UCI FOUND. ENABLE COMMAND", 13, "INTERFACE IN THE ULTIMATE MENU.", 13
s_host       .null "RELAY HOST[:PORT] (RETURN=192.168.1.2)? "
s_relay      .null "RELAY "
s_nodes      .null "NODES (1-8)? "
s_open       .null "OPEN NODE "
s_ok         .null " OK", 13
s_fail       .null " FAILED"
s_hellofail  .null " HELLO FAILED", 13
s_st         .null " ST="
s_blocks     .null 13, "A READ TIMED OUT: READS BLOCK", 13, "WHEN NO DATA IS WAITING.", 13
s_r_nodes    .null 13, "NODES    "
s_r_polls    .null 13, "POLLS    "
s_r_id       .null 13, "ID CMDS  "
s_r_wr       .null 13, "WRITES   "
s_in         .null " IN "
s_r_empty    .null 13, "EMPTY    "
s_r_jiff     .null 13, "JIFFIES  "
s_r_rx       .null 13, "RX BYTES "
s_r_kb       .null 13, "RX KB    "
s_r_tmo      .null 13, "TIMEOUTS "
s_r_last     .null 13, "LAST ST  "
s_done       .null 13, "DONE.", 13

; ---------------------------------------------------------------------------
        .virtual $C400
nnodes   .byte ?
nopen    .byte ?
cur      .byte ?
save_y   .byte ?
old_border .byte ?
old_bg   .byte ?
old_ink  .byte ?
linelen  .byte ?
tmp      .word ?
tmpd     .byte ?
lastst   .byte ?
timeouts .byte ?
t0lo     .byte ?
t0hi     .byte ?
elo      .byte ?
ehi      .byte ?
polls    .word ?
rx       .fill 3
empty    .word ?
cnt      .word ?
handles  .fill MAX_NODES
linebuf  .fill LINE_MAX+2
        .endv

        .cerror * > $C000, "program too big"
