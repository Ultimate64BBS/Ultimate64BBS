; ---------------------------------------------------------------------------
; mux.asm - mux protocol client for Ultimate64 BBS (64tass)
;
; One TCP socket to the relay carries every node (docs/mux-protocol.md).
; This layer opens it, says hello, parses incoming frames a byte at a time
; and keeps, per node: a state, a 256 byte input ring and the caller flags.
; Needs uci.asm (include it after this file's users, like uci.asm itself).
;
; Nothing here blocks: mux_poll does one UCI read and returns.
;
; Node 0 is the local sysop console: no relay, output to the screen (mux_frame),
; keys put into its ring by the application.
; Node states: ND_DOWN (not taking calls), ND_READY (told the relay READY),
; ND_CALL (a caller is on it). A caller hanging up sets the node to ND_DOWN
; again; the application cleans up and calls mux_ready when it can take
; another caller.
; ---------------------------------------------------------------------------

MUX_MAXNODES = 4
MUX_ANSWER   = 6            ; the relay's answer to the hello: FF 03 02 nodes boards board-status
MUX_TIMEOUT  = 60           ; jiffies any one UCI command may take
ND_DOWN  = 0
ND_READY = 1
ND_CALL  = 2

; errors in mux_err (0 = none); relay ERROR frames store their code (1-3)
MERR_LINK  = $FC            ; the socket failed
MERR_HELLO = $FE            ; no or a wrong hello answer

; Zero page: $F3-$F6 hold the color pointer and keyboard table of the KERNAL layout
; (kfree.asm keeps them), so these share the free bytes uci.asm uses. That is safe because they are never
; in use at the same time: ZP_HOST only inside mux_open, ZP_PTR only inside a
; UCI call, and the ring is only touched between UCI calls.
ZP_SRC  = $FD               ; payload source for mux_frame (shares ZP_HOST)
ZP_RING = $FB               ; ring pointer (shares ZP_PTR)

        .virtual $C400
mux_handle  .byte ?
mux_nodes   .byte ?         ; nodes the relay agreed to
mux_err     .byte ?
mux_plen    .byte ?         ; payload length for mux_frame
rx_state    .byte ?         ; 0 ctl, 1 len, 2 payload
rx_ctl      .byte ?
rx_len      .byte ?
rx_idx      .byte ?
rx_got      .byte ?
rx_ring     .byte ?         ; 1 while a DATA frame's payload goes straight to a ring
hello_tries .byte ?
poll_n      .byte ?
poll_i      .byte ?
rp_i        .byte ?
rp_t        .byte ?
mc_node     .byte ?
np_node     .byte ?
np_char     .byte ?
lc_y        .byte ?         ; local node: index while CHROUT runs
mux_why     .byte ?         ; why the last link failure: the UCI status, or $FF if it did not answer
mux_calls   .byte ?         ; CALL frames seen (low byte), for the demo screen
node_state  .fill 6
hup_pend    .fill 6         ; a call the relay hung up, not yet logged
node_flags  .fill 6         ; bit 0: telnet caller
ring_head   .fill 6
ring_tail   .fill 6
        .endv
        .virtual $C500
frame_buf   .fill 256
txbuf       .fill 260
        .endv
RING_HI = $C7               ; node n's ring is page $C7+n ($C8 to $CB)
rx_need     .byte 0         ; the length of the relay's answer to the hello
node_board  .fill 6         ; the board number the relay routed each call to (CALL payload byte 1); ordinary program data, not in the mux pocket

; ---------------------------------------------------------------------------
; mux_close: close the relay socket (after mux_down for every node)
mux_close:
        lda nw_handle
        sta nc_handle
        jmp uci_net_close

; mux_open: connect to (ZP_HOST):net_port, send the hello for A nodes.
; C=0: ready, mux_nodes is what the relay allows. C=1: failed, see mux_err.
mux_open:
        sta mux_nodes
        lda #MUX_TIMEOUT
        sta uci_timeout
        lda #0
        sta mux_err
        sta rx_state
        ldx #5
_clr    sta node_state,x
        sta ring_head,x
        sta ring_tail,x
        sta node_flags,x
        dex
        bpl _clr
        jsr uci_net_open
        bcc _opened
        jmp mux_linkfail
_opened sta mux_handle
        sta nw_handle
        jsr mux_hello2          ; the includer builds the hello in txbuf (A = its length): see docs/mux-protocol.md, version 2
        jsr tx_send
        bcs _fail
        lda txbuf+4             ; the answer: FF 03 02 nodes boards, then a status byte for each board
        clc
        adc #5
        sta rx_need
        lda #0
        sta rx_got
        lda #75                 ; reads of about 40 ms when idle: a few seconds
        sta hello_tries
_wait   lda mux_handle
        sta nr_handle
        jsr uci_net_read
        bcs _fail
        lda uci_resp+1
        bne _again              ; $FFFF: nothing yet
        lda uci_resp
        beq _again
        sta poll_n
        ldy #0
_cp     lda rx_got
        cmp rx_need
        bcs _full
        tax
        lda uci_resp+2,y
        sta frame_buf,x
        inc rx_got
        iny
        cpy poll_n
        bne _cp
_full   lda rx_got
        cmp rx_need
        bcs _check
_again  dec hello_tries
        bne _wait
_fail   lda #MERR_HELLO
        sta mux_err
        sec
        rts
_check  lda frame_buf
        cmp #$FF
        bne _fail
        lda frame_buf+1
        cmp #$03
        bne _fail
        lda frame_buf+2
        cmp #2
        bne _fail
        lda frame_buf+3
        beq _fail
        sta mux_nodes
        lda frame_buf+4         ; as many boards as the hello had
        cmp txbuf+4
        bne _fail
        ldx rx_need             ; the status of a board: 0 = registered; one at least must be (the others are not offered by the relay)
_st     dex
        cpx #5
        bcc _fail
        lda frame_buf,x
        bne _st
        clc
        rts

; ---------------------------------------------------------------------------
; tx_send: send A bytes of txbuf as one socket write. C=1 on failure.
tx_send:
        sta nw_len
        lda #<txbuf
        sta ZP_DATA
        lda #>txbuf
        sta ZP_DATA+1
        lda mux_handle
        sta nw_handle
        jsr uci_net_write
        bcc _ok
        jmp mux_linkfail
_ok     rts

; the socket failed: record why (the UCI status; $FF = no answer in time). C=1.
mux_linkfail:
        lda uci_status
        bne _w
        lda #$FF
_w      sta mux_why
        lda #MERR_LINK
        sta mux_err
        sec
        rts

; cursor_erase: if the blinking cursor is drawn right now, put the character under it back
cursor_erase:
        lda $CF
        beq _x
        ldy $D3
        lda $CE
        sta ($D1),y
        lda $0287
        sta ($F3),y
        lda #0
        sta $CF
_x      rts

; mux_frame: A = ctl byte (type<<4 | node), payload mux_plen bytes at (ZP_SRC).
mux_frame:
        sta txbuf
        and #$0F
        bne _remote
        lda txbuf
        cmp #$60                ; PONG: type 6 uses node 0 on the wire, it is not the console
        beq _remote
        and #$F0                ; node 0 is the local console, not on the relay:
        bne _lret               ; its control frames do nothing, its data is the screen
        jsr cursor_erase        ; a blinking cursor must not be left in the text
        ldy #0
_lc     cpy mux_plen
        beq _lret
        sty lc_y
        lda (ZP_SRC),y
        jsr CHROUT
        ldy lc_y
        iny
        bne _lc
_lret   clc
        rts
_remote lda view_node           ; F2 View: the data of the node on the console also goes there
        beq _nv
        lda txbuf
        and #$F0
        bne _nv
        lda txbuf
        and #$0F
        cmp view_node
        bne _nv
        jsr view_mirror
_nv     lda mux_plen
        sta txbuf+1
        beq _send
        ldy #0
_c      lda (ZP_SRC),y
        sta txbuf+2,y
        iny
        cpy mux_plen
        bne _c
_send   lda mux_plen
        clc
        adc #2
        jmp tx_send

; frame without payload: A = type<<4, X = node
mux_ctlx   stx mc_node
        ora mc_node
        pha
        lda #0
        sta mux_plen
        pla
        jmp mux_frame

mux_ready:                  ; X = node
        lda #ND_READY
        sta node_state,x
        lda #$30
        bne mux_ctlx
mux_hangup:                 ; X = node: hang the caller up (after what was sent)
        lda #ND_DOWN
        sta node_state,x
        lda #$20
        bne mux_ctlx
mux_down:                   ; X = node: out of service
        lda #ND_DOWN
        sta node_state,x
        lda #$40
        bne mux_ctlx

; node_write: X = node, A = length (max 253), data at (ZP_SRC).
node_write:
        sta mux_plen
        txa                 ; type 0: ctl is just the node
        jmp mux_frame

; node_putc: X = node, A = character.
node_putc:
        sta np_char
        lda #<np_char
        sta ZP_SRC
        lda #>np_char
        sta ZP_SRC+1
        lda #1
        sta mux_plen
        txa
        jmp mux_frame

; node_puts: X = node, A/Y = low/high of a 0 terminated string (max 253 long).
node_puts:
        sta ZP_SRC
        sty ZP_SRC+1
        stx np_node
        ldy #0
_len    lda (ZP_SRC),y
        beq _go
        iny
        cpy #253
        bne _len
_go     tya
        beq _out
        sta mux_plen
        lda np_node
        jmp mux_frame
_out    rts

; node_getc: X = node. C=0 and A = next byte the caller typed, C=1 if none.
node_getc:
        lda ring_head,x
        cmp ring_tail,x
        beq _none
        lda #0
        sta ZP_RING
        txa
        clc
        adc #RING_HI
        sta ZP_RING+1
        ldy ring_head,x
        lda (ZP_RING),y
        inc ring_head,x
        clc
        rts
_none   sec
        rts

; ---------------------------------------------------------------------------
; mux_poll: one read from the relay. Feeds what arrives to the frame parser.
; C=1 if the link failed (mux_err says so).
mux_poll:
        lda #$FF                ; ask for no more than the fullest ring can take
        sta nr_max
        ldx mux_nodes
_free   lda ring_tail,x
        sec
        sbc ring_head,x
        eor #$FF                ; 255 - used
        cmp nr_max
        bcs _fnext
        sta nr_max
_fnext  dex
        bne _free
        lda nr_max
        beq _skip               ; a ring is full: the application has to read it first
        lda mux_handle
        sta nr_handle
        jsr uci_net_read
        bcs _bad
        lda uci_status
        beq _data
        cmp #$02                ; "no data": the normal idle answer
        beq _none
_bad    jmp mux_linkfail
_data   lda uci_resp+1
        bne _none
        lda uci_resp
        beq _none
        sta poll_n
        lda #0
        sta poll_i
_next   ldy poll_i
        lda uci_resp+2,y
        jsr rx_byte
        inc poll_i
        lda poll_i
        cmp poll_n
        bne _next
_none
_skip   clc
        rts

; rx_byte: A = next byte from the relay.
rx_byte:
        ldx rx_state
        beq _ctl
        dex
        beq _len
        ldy rx_idx              ; payload
        ldx rx_ring
        beq _buf
        pha                     ; DATA: straight into the node's ring
        lda rx_ctl
        and #$0F
        tax
        pla
        jsr view_rx             ; (F2 View: locked or in chat mode: not for the node)
        bcs _vr
        jsr ring_putc
_vr     ldy rx_idx
        jmp _cnt
_buf    sta frame_buf,y
_cnt    iny
        sty rx_idx
        cpy rx_len
        bne _more
        lda rx_ring
        beq _done
        lda #0                  ; a DATA frame is complete, nothing left to do
        sta rx_state
        rts
_done   jmp rx_dispatch
_more   rts
_ctl    sta rx_ctl
        lda #1
        sta rx_state
        rts
_len    sta rx_len
        lda #0
        sta rx_idx
        sta rx_ring
        lda rx_ctl              ; DATA for a node we have: payload goes to its ring
        and #$F0
        bne _nd
        lda rx_ctl
        and #$0F
        beq _nd
        cmp #MUX_MAXNODES+1
        bcs _nd
        lda #1
        sta rx_ring
_nd     lda rx_len
        beq _empty
        lda #2
        sta rx_state
        rts
_empty  lda #0
        sta rx_state
        lda rx_ring
        bne _ret
        jmp rx_dispatch
_ret    rts

; rx_dispatch: a whole frame is in rx_ctl, rx_len and frame_buf.
rx_dispatch:
        lda #0
        sta rx_state
        lda rx_ctl
        and #$0F
        tax
        lda rx_ctl
        lsr a
        lsr a
        lsr a
        lsr a
        cmp #15
        beq _error
        cmp #5
        beq _ping
        cpx #1                  ; the rest need a node of 1 to MUX_MAXNODES
        bcc _x
        cpx #MUX_MAXNODES+1
        bcs _x
        cmp #0
        beq _data
        cmp #1
        beq _call
        cmp #2
        beq _hung
_x      rts
_data   rts                     ; DATA never gets here: rx_byte sends it to the ring
_call   lda #ND_CALL
        sta node_state,x
        lda #0
        sta ring_head,x
        sta ring_tail,x
        sta node_flags,x
        sta node_board,x
        lda rx_len
        beq _cnt
        lda frame_buf
        and #1
        sta node_flags,x
        lda rx_len
        cmp #2
        bcc _cnt
        lda frame_buf+1
        sta node_board,x
_cnt    inc mux_calls
        rts
_hung   lda node_state,x        ; the relay ended a call that was on: the board logs it (hup_pend)
        cmp #ND_CALL
        bne _hd
        lda #1
        sta hup_pend,x
_hd     lda #ND_DOWN
        sta node_state,x
        rts
_error  lda frame_buf
        sta mux_err
        rts
_ping   lda #<frame_buf         ; answer with the same payload
        sta ZP_SRC
        lda #>frame_buf
        sta ZP_SRC+1
        lda rx_len
        sta mux_plen
        lda #$60
        jmp mux_frame

; ring_putc: X = node, A = byte for its input ring (dropped if the ring is full,
; which mux_poll's read size prevents).
ring_putc:
        pha
        lda #0
        sta ZP_RING
        txa
        clc
        adc #RING_HI
        sta ZP_RING+1
        lda ring_tail,x
        sta rp_t
        clc
        adc #1
        cmp ring_head,x
        beq _drop
        sta ring_tail,x
        ldy rp_t
        pla
        sta (ZP_RING),y
        rts
_drop   pla
        rts
