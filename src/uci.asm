; ---------------------------------------------------------------------------
; uci.asm - Ultimate Command Interface layer (64tass)
;
; Talks to the Ultimate's UCI through the cartridge I/O registers and wraps
; the Network Target ($03): open, read, write and close TCP sockets.
;
; Rules this layer follows, because the BBS is cooperative (see docs):
;   * nothing here blocks forever: every wait has a timeout, and a command
;     that times out is aborted so the interface is idle again;
;   * no interrupts are disabled and no state is kept between calls except
;     the result variables below, so a node's context can be swapped freely.
;
; Register map (Ultimate documentation, "Core UCI Architecture"):
;   $DF1C write: control   read: status
;   $DF1D write: command   read: identification ($C9, or $49 with IRQ on)
;   $DF1E read : response data      $DF1F read: status data (ASCII "00,OK")
; ---------------------------------------------------------------------------

UCI_CTRL = $DF1C
UCI_CMD  = $DF1D
UCI_RESP = $DF1E
UCI_SDAT = $DF1F

CTL_PUSH   = $01
CTL_ACC    = $02
CTL_ABORT  = $04
CTL_CLRERR = $08

ST_DATAAV = $80
ST_STATAV = $40
ST_STATE  = $30
ST_ERROR  = $08

STATE_IDLE = $00
STATE_BUSY = $10
STATE_LAST = $20
STATE_MORE = $30

RESP_MAX = 512              ; response buffer size (a 255 byte read is 257)
STAT_MAX = 40               ; status text buffer size

; RDTIM (A=jiffy low, X=middle, Y=high) is defined by the program that includes this file:
; $FFDE (KERNAL) for most, kfree.asm's rdtim for the board.

; zero page used by this layer ($FB-$FE are free for user programs)
ZP_PTR  = $FB               ; scratch pointer into the response buffer
ZP_HOST = $FD               ; host string for uci_net_open
ZP_DATA = $F7               ; data for uci_net_write

        .virtual $C000      ; variables and buffers, not part of the program
uci_resp_len   .word ?      ; bytes stored in uci_resp
uci_stat_len   .byte ?      ; bytes stored in uci_stat
uci_status     .byte ?      ; parsed status code, $FF if unparseable
uci_timeout    .byte ?      ; jiffies to wait for a reply (max 255)
uci_t0         .byte ?
uci_laststate  .byte ?
net_port       .word ?      ; port for uci_net_open
nw_handle      .byte ?      ; socket for uci_net_write
nw_len         .byte ?      ; bytes for uci_net_write (data at ZP_DATA)
nr_handle      .byte ?      ; socket for uci_net_read
nr_max         .byte ?      ; most bytes to ask for (0 means 255)
nc_handle      .byte ?      ; socket for uci_net_close
uci_stat       .fill STAT_MAX
uci_resp       .fill RESP_MAX+256   ; a page of slack: the copy loop checks the end per page
        .endv

; ---------------------------------------------------------------------------
; uci_detect: C=0 if a UCI answers, C=1 if not.
uci_detect:
        lda #0
        sta nr_max          ; reads ask for 255 bytes unless a caller says less
        lda UCI_CMD
        cmp #$C9
        beq _ok
        cmp #$49
        beq _ok
        sec
        rts
_ok     clc
        rts

; ---------------------------------------------------------------------------
; uci_begin: get the interface idle before a command. C=1 if it never was
; (an abort has been requested in that case).
uci_begin:
        lda UCI_CTRL
        and #ST_ERROR
        beq _noerr
        lda #CTL_CLRERR
        sta UCI_CTRL
_noerr  ldx #0
        ldy #0
_w      lda UCI_CTRL
        and #ST_STATE
        beq _idle
        dey
        bne _w
        dex
        bne _w
        lda #CTL_ABORT
        sta UCI_CTRL
        sec
        rts
_idle   clc
        rts

; uci_push: send the command bytes written to UCI_CMD so far.
uci_push:
        lda #CTL_PUSH
        sta UCI_CTRL
        rts

; ---------------------------------------------------------------------------
; uci_complete: wait for the reply to a pushed command and collect it.
; Fills uci_resp / uci_resp_len, uci_stat / uci_stat_len and uci_status.
; C=1 if the Ultimate did not answer within uci_timeout jiffies; the
; command is aborted and the interface left idle.
uci_complete:
        lda #0
        sta uci_resp_len
        sta uci_resp_len+1
        sta uci_stat_len
        lda #$FF
        sta uci_status
_stage  jsr RDTIM
        sta uci_t0
_poll   lda UCI_CTRL
        and #ST_STATE
        cmp #STATE_BUSY
        bne _data
        jsr RDTIM
        sec
        sbc uci_t0
        cmp uci_timeout
        bcc _poll
        lda #CTL_ABORT      ; no answer: abort and return to idle
        sta UCI_CTRL
        jsr uci_begin
        sec
        rts
_data
_rd     lda UCI_CTRL
        bpl _stat           ; DATA_AV (bit 7) clear: no more data
        lda uci_resp_len+1
        cmp #>RESP_MAX
        bcs _drain0         ; buffer already full
        lda uci_resp_len    ; dest = uci_resp + uci_resp_len
        clc
        adc #<uci_resp
        sta ZP_PTR
        lda uci_resp_len+1
        adc #>uci_resp
        sta ZP_PTR+1
        ldy #0
_fast   bit UCI_CTRL        ; the hot loop: about 20 cycles a byte
        bpl _fend
        lda UCI_RESP
        sta (ZP_PTR),y
        iny
        bne _fast
        inc ZP_PTR+1
        lda ZP_PTR+1
        cmp #>(uci_resp+RESP_MAX)
        bcc _fast
_drain  bit UCI_CTRL        ; buffer full: read and drop what is left
        bpl _fend
        lda UCI_RESP
        jmp _drain
_drain0 bit UCI_CTRL
        bpl _stat
        lda UCI_RESP
        jmp _drain0
_fend   tya                 ; uci_resp_len = ZP_PTR + Y - uci_resp
        clc
        adc ZP_PTR
        sta uci_resp_len
        lda ZP_PTR+1
        adc #0
        sta uci_resp_len+1
        sec
        lda uci_resp_len
        sbc #<uci_resp
        sta uci_resp_len
        lda uci_resp_len+1
        sbc #>uci_resp
        sta uci_resp_len+1
_stat   lda UCI_CTRL
        and #ST_STATAV
        beq _acc
        lda UCI_SDAT
        jsr _store_stat
        jmp _stat
_acc    lda UCI_CTRL
        and #ST_STATE
        sta uci_laststate
        lda #CTL_ACC
        sta UCI_CTRL
        lda uci_laststate
        cmp #STATE_MORE
        beq _stage          ; more blocks follow
        jsr uci_parse_status
        clc
        rts

_store_stat:
        ldy uci_stat_len
        cpy #STAT_MAX-1
        bcs _ss_done
        sta uci_stat,y
        inc uci_stat_len
_ss_done
        rts

; uci_parse_status: "84,UNRESOLVED HOST" -> uci_status = $84.
uci_parse_status:
        lda #$FF
        sta uci_status
        lda uci_stat_len
        cmp #2
        bcc _ps_done
        lda uci_stat
        jsr _hex
        bcs _ps_done
        asl a
        asl a
        asl a
        asl a
        sta uci_status
        lda uci_stat+1
        jsr _hex
        bcs _ps_bad
        ora uci_status
        sta uci_status
        rts
_ps_bad lda #$FF
        sta uci_status
_ps_done
        rts
_hex    sec
        sbc #'0'
        bcc _hex_bad
        cmp #10
        bcc _hex_ok
        sbc #7              ; carry is set here
        cmp #16
        bcs _hex_bad
_hex_ok clc
        rts
_hex_bad
        sec
        rts

; ---------------------------------------------------------------------------
; Network Target commands. All return C=1 on failure (no answer, or a
; status other than 00); uci_status says which.

; uci_net_open: host string (0 terminated) at (ZP_HOST), port in net_port.
; Returns the socket handle in A.
uci_net_open:
        jsr uci_begin
        bcs _no
        lda #$03
        sta UCI_CMD
        lda #$07
        sta UCI_CMD
        lda net_port
        sta UCI_CMD
        lda net_port+1
        sta UCI_CMD
        ldy #0
_h      lda (ZP_HOST),y
        sta UCI_CMD
        beq _sent
        iny
        bne _h
_sent   jsr uci_push
        jsr uci_complete
        bcs _no
        lda uci_status
        bne _no
        lda uci_resp_len
        beq _no
        lda uci_resp
        clc
        rts
_no     sec
        rts

; uci_net_write: nw_len bytes (<256) from (ZP_DATA) to socket nw_handle.
uci_net_write:
        jsr uci_begin
        bcs _no
        lda #$03
        sta UCI_CMD
        lda #$11
        sta UCI_CMD
        lda nw_handle
        sta UCI_CMD
        ldy #0
_l      cpy nw_len
        beq _go
        lda (ZP_DATA),y
        sta UCI_CMD
        iny
        bne _l
_go     jsr uci_push
        jsr uci_complete
        bcs _no
        lda uci_status
        bne _no
        clc
        rts
_no     sec
        rts

; uci_net_read: ask socket nr_handle for up to 255 bytes. On success
; uci_resp holds a 2 byte count (low first) and then that many bytes.
uci_net_read:
        jsr uci_begin
        bcs _no
        lda #$03
        sta UCI_CMD
        lda #$10
        sta UCI_CMD
        lda nr_handle
        sta UCI_CMD
        lda nr_max
        bne _len
        lda #$FF
_len    sta UCI_CMD
        lda #$00
        sta UCI_CMD
        jsr uci_push
        jsr uci_complete
        rts                 ; caller looks at C, uci_status, uci_resp
_no     sec
        rts

; uci_net_close: close socket nc_handle.
uci_net_close:
        jsr uci_begin
        bcs _no
        lda #$03
        sta UCI_CMD
        lda #$09
        sta UCI_CMD
        lda nc_handle
        sta UCI_CMD
        jsr uci_push
        jsr uci_complete
        rts
_no     sec
        rts

; uci_net_identify: the cheapest command there is, no socket involved
; ("ULTIMATE-II NETWORK INTERFACE V1.0"). Used to measure the per command cost.
uci_net_identify:
        jsr uci_begin
        bcs _no
        lda #$03
        sta UCI_CMD
        lda #$01
        sta UCI_CMD
        jsr uci_push
        jsr uci_complete
        rts
_no     sec
        rts

; uci_get_time: the Ultimate's clock through the DOS target ($01), command $26
; with format 1: "Sat 2026/11/28 08:46:12" (weekday, date, time). C=0: the
; text is in uci_resp, its length in uci_resp_len (at least 23).
uci_get_time:
        jsr uci_begin
        bcs _no
        lda #$01
        sta UCI_CMD
        lda #$26
        sta UCI_CMD
        lda #$01
        sta UCI_CMD
        jsr uci_push
        jsr uci_complete
        bcs _no
        lda uci_status
        bne _no
        lda uci_resp_len+1
        bne _no
        lda uci_resp_len
        cmp #23
        bcc _no
        clc
        rts
_no     sec
        rts
