; ovl_zsend.asm - ZSEND.OVL: a file to the caller by ZMODEM (docs/udboards-plan.md, stage 2). Receiving is stage 3.
;
; B_XFER runs op 1 every pass of the node (the core: xf_run), op 2 starts a transfer. The protocol follows the owner's Image BBS module
; (D:/GitHub/ImageMods/Zmodem, zmodem.s): CRC-16 only, hex headers in, binary headers out, ZCRCG subpackets of 512 bytes streamed without waiting, ZRPOS
; goes back (the file is read through a 4 KB window kept in the REU), ZEOF, ZFIN, "OO". Everything that has to last from one pass to the next is the node's
; state page: XS, kept in the REU (bank XS_BANK, page board position * 64 + node) and fetched and stored around each pass. One frame to the caller per pass.
;
; Start (op 2): the overlay that found the file (MSGS4.OVL op 32) leaves in PF_SCRATCH: +64 the folder below the board's (zero ended), +128 the file name
; (zero ended, 12 characters at most), +160 the name the caller gets (zero ended, 31 characters at most). The window of the file: REU bank XW_BANK + board
; position, 16 pages for each node.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp zs_entry

ZPAD    = $2A
ZDLE    = $18
XON     = $11
ZRQINIT = 0
ZRINIT  = 1
ZFILE   = 4
ZSKIP   = 5
ZNAK    = 6
ZABORT  = 7
ZFIN    = 8
ZRPOS   = 9
ZDATA   = 10
ZEOF    = 11
ZFERR   = 12
ZCRC    = 13
ZCRCE   = $68
ZCRCG   = $69
ZCRCW   = $6B

FRAMES  = 6                     ; frames of data one pass sends (each is its own socket write; more is faster, and holds the other callers up longer)
SP_LEN  = 512                   ; a subpacket
RAWMAX  = 240                   ; the bytes of the file one pass reads (the frame stops growing at FRMAX: a frame holds 253)
FRMAX   = 240

XS      = $EE00                 ; the state page (the overlay code ends below it)
EOB     = $EF00                 ; the frame being built (253 bytes at most)
RAW     = $EC00                 ; the bytes of the file of this pass

xs_st   = XS+0                  ; the state (zs_tab)
xs_try  = XS+1
xs_dl   = XS+2                  ; (word) the time the wait ends (secs)
xs_pos  = XS+4                  ; (4) the next byte of the file to send
xs_sz   = XS+8                  ; (4) the size of the file
crch    = XS+12
crcl    = XS+13
xs_bl   = XS+14                 ; (word) the bytes in the subpacket so far
xs_ht   = XS+16                 ; the header that came in this pass: its type + 1, 0 none
xs_hp   = XS+17                 ; (4) its position
xs_ps   = XS+21                 ; the header parser: 0 hunting, 1 after ZPAD, 2 after ZDLE, 3 reading hex digits
xs_pn   = XS+22                 ; hex digits read
xs_pb   = XS+23                 ; (7) type, four position bytes, CRC
xs_cn   = XS+30                 ; ZDLEs in a row (5: the caller cancelled)
xs_pc   = XS+31                 ; the count of rx_poll
xs_fc   = XS+50                 ; frames still to send in this pass
xs_jk   = XS+49                 ; junk bytes since the last header
xs_ws   = XS+32                 ; (4) where the window starts in the file (a multiple of 4,096)
xs_wv   = XS+36                 ; 1 the window is valid
xs_ob   = XS+37                 ; the bytes in EOB
xs_t1   = XS+38
xs_t2   = XS+39
hv      = XS+40                 ; (4) the position of the header being sent
tr      = XS+44                 ; (4) scratch
xs_rm   = XS+48
xs_nm   = XS+64                 ; (32) the name the caller gets
xs_fn   = xs_nm                 ; the file's name is the name the caller gets
xs_dir  = XS+112                ; (64) the folder

zs_entry
        lda ovl_op
        cmp #2
        beq zs_start
        jsr st_in
        lda #1
        sta xf_act
        lda #0
        sta xs_ht
        sta xs_ob
        jsr rx_poll
        lda xs_st
        asl a
        tax
        lda zs_tab+1,x
        pha
        lda zs_tab,x
        pha
        rts
zs_tab  .word h_rq-1, h_wri-1, h_file-1, h_wpos-1, h_zdata-1, h_str-1, h_eof-1, h_weof-1, h_fin-1, h_wfin-1

; ---- the state page in the REU
st_in   lda #RC_FETCH
        .byte $2C
st_out  lda #RC_STASH
        pha
        lda #<XS
        sta reu_c64
        lda #>XS
        sta reu_c64+1
        lda #0
        sta reu_off
        sta reu_len
        lda #1
        sta reu_len+1
        lda bk_off
        asl a
        asl a
        clc
        adc cur
        sta reu_off+1
        lda #XS_BANK
        sta reu_bank
        pla
        jmp reu_do

; ---- op 2: begin
zs_start
        lda #0                  ; a clean page
        tax
_z      sta XS,x
        inx
        bne _z
        ldx #63
_d      lda PF_SCRATCH+64,x
        sta xs_dir,x
        dex
        bpl _d
        ldx #31
_n      lda PF_SCRATCH+160,x
        sta xs_nm,x
        dex
        bpl _n
        jsr zs_open             ; the size of the file
        bcs _no
        ldx #3
_s      lda uci_resp,x
        sta xs_sz,x
        dex
        bpl _s
        jsr dos_close
        jsr st_out
        ldx cur
        lda #1
        sta n_muf,x             ; no online messages or mail notices in the middle of a file
        lda #B_XFER
        sta bstate,x
        lda #<m_go
        ldy #>m_go
        jsr msg_named
        clc
        rts
_no     lda #<m_open
        ldy #>m_open
        jsr msg_named
        sec
        rts

; zs_open: into the folder and open the file. C=1: it is not there. A good open leaves the size in uci_resp (dos_info)
zs_open lda #<xs_dir
        ldy #>xs_dir
        jsr pf_cd
        bcs _x
        lda #DA_READ
        ldx #<xs_fn
        ldy #>xs_fn
        jsr dos_open
        bcs _x
        jsr dos_info
        clc
_x      rts

; ---- the end
zs_ok   lda #<m_ok
        ldy #>m_ok
        bne zs_end
zs_fail ldx cur                 ; ten CANs and backspaces: the caller's terminal stops
        ldy #9
_c      lda #ZDLE
        sta EOB,y
        dey
        bpl _c
        lda #<EOB
        sta ZP_SRC
        lda #>EOB
        sta ZP_SRC+1
        lda #10
        jsr node_write
        lda #<m_bad
        ldy #>m_bad
zs_end  ldx cur
        pha
        tya
        pha
        lda #0
        sta n_muf,x
        pla
        tay
        pla
        jsr msg_named
        jmp to_prompt

; ---- the caller's side: headers (hex only) and cancels
rx_poll lda #40                 ; bytes of one pass
_n      sta xs_pc
        ldx cur
        jsr node_getc
        bcs _r
        jsr rx_byte
        lda xs_ht
        bne _r                  ; a header: it is dealt with first
        lda xs_pc
        sec
        sbc #1
        bne _n
_r      rts
rx_byte ldx xs_ps
        cmp #ZDLE
        bne _nz
        inc xs_cn
        ldy xs_cn
        lda xs_st
        cmp #2
        bcs _cn5                ; before the caller's program has answered, one ^X cancels; after, five (a cancel in the protocol)
        cpx #0
        bne _cn5                ; (the ZDLE of a header after its two ZPADs is not a ^X)
        cpy #1
        bcs _can
_cn5    cpy #5
        bcs _can
        cpx #1
        bne _z0
        lda #2
        sta xs_ps
        rts
_z0     lda #0
        sta xs_ps
        rts
_can    pla                     ; five in a row: the caller cancelled (the returns into rx_poll and the entry are dropped)
        pla
        pla
        pla
        jmp zs_fail
_nz     ldy #0
        sty xs_cn
        cpx #0
        bne _s1
        cmp #ZPAD
        beq _zp
        cmp #$11                ; (flow control and line ends are not junk)
        beq _r2
        cmp #$13
        beq _r2
        cmp #13
        beq _r2
        cmp #10
        beq _r2
        inc xs_jk               ; what a ZMODEM receiver never sends: the caller has left the transfer (a cancel that was not seen, keys typed after it)
        lda xs_jk
        cmp #6
        bcc _r2
        jmp _can
_zp     lda #1
        sta xs_ps
_r2     rts
_s1     cpx #1
        bne _s2
        cmp #ZPAD
        beq _r2
        sty xs_ps
        rts
_s2     cpx #2
        bne _s3
        sty xs_ps
        cmp #'B'
        bne _r2
        lda #3
        sta xs_ps
        sty xs_pn
        rts
_s3     jsr hexval
        bcs _bad
        sta tr
        lda xs_pn
        lsr a
        tay
        bcs _lo
        lda tr
        asl a
        asl a
        asl a
        asl a
        sta xs_pb,y
        jmp _nx
_lo     lda xs_pb,y
        ora tr
        sta xs_pb,y
_nx     inc xs_pn
        lda xs_pn
        cmp #14
        bcc _r2
        lda #0
        sta xs_ps
        jsr crc_clr             ; the header is good when its CRC is
        ldy #0
_cr     lda xs_pb,y
        jsr crc_upd
        iny
        cpy #5
        bcc _cr
        lda crch
        cmp xs_pb+5
        bne _r2
        lda crcl
        cmp xs_pb+6
        bne _r2
        lda #0
        sta xs_jk
        lda xs_pb
        clc
        adc #1
        sta xs_ht
        ldx #3
_hp     lda xs_pb+1,x
        sta xs_hp,x
        dex
        bpl _hp
        rts
_bad    lda #0
        sta xs_ps
        rts
hexval  cmp #'0'
        bcc _b
        cmp #'9'+1
        bcs _l
        sec
        sbc #'0'
        clc
        rts
_l      ora #$20
        cmp #'a'
        bcc _b
        cmp #'f'+1
        bcs _b
        sec
        sbc #'a'-10
        clc
        rts
_b      sec
        rts

; ---- CRC-16 (CCITT, G. Cook's table-free version), A = a byte; A, X and Y are kept
crc_clr lda #0
        sta crch
        sta crcl
        rts
crc_upd pha
        stx xs_t1
        eor crch
        sta crch
        lsr a
        lsr a
        lsr a
        lsr a
        tax
        asl a
        eor crcl
        sta crcl
        txa
        eor crch
        sta crch
        asl a
        asl a
        asl a
        tax
        asl a
        asl a
        eor crch
        sta xs_t2
        txa
        rol a
        eor crcl
        sta crch
        lda xs_t2
        sta crcl
        ldx xs_t1
        pla
        rts

; ---- building the frame in EOB
ob_put  stx xs_t1
        ldx xs_ob
        sta EOB,x
        inc xs_ob
        ldx xs_t1
        rts
zput    cmp #ZDLE               ; the byte with its escape: ZDLE, then the byte xor $40 (for ZDLE, XON, XOFF and the like, also with the high bit)
        beq _e
        pha
        and #$7F
        cmp #$10
        beq _e1
        cmp #$11
        beq _e1
        cmp #$13
        beq _e1
        pla
        jmp ob_put
_e1     pla
_e      pha
        lda #ZDLE
        jsr ob_put
        pla
        eor #$40
        jmp ob_put
d_put   jsr crc_upd
        jmp zput
crc_out lda crch
        jsr zput
        lda crcl
        jmp zput
ob_flush
        lda xs_ob
        beq _x
        lda #<EOB
        sta ZP_SRC
        lda #>EOB
        sta ZP_SRC+1
        ldx cur
        lda xs_ob
        jsr node_write
_x      rts
; hex_hdr: A = the type, hv = the position: a hex header
hex_hdr pha
        lda #ZPAD
        jsr ob_put
        jsr ob_put
        lda #ZDLE
        jsr ob_put
        lda #'B'
        jsr ob_put
        jsr crc_clr
        pla
        jsr hx_b
        ldy #0
_p      lda hv,y
        jsr hx_b
        iny
        cpy #4
        bcc _p
        lda crch
        pha
        lda crcl
        sta xs_t2
        pla
        jsr hx_p
        lda xs_t2
        jsr hx_p
        lda #13
        jsr ob_put
        lda #$8A
        jmp ob_put
hx_b    jsr crc_upd
hx_p    pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hx_d
        pla
        and #15
hx_d    cmp #10
        bcc _d
        adc #$26                ; (lower case: 10 -> 'a')
_d      adc #'0'
        jmp ob_put
; bin_hdr: A = the type, hv = the position: a binary header (CRC-16)
bin_hdr pha
        lda #ZPAD
        jsr ob_put
        lda #ZDLE
        jsr ob_put
        lda #'A'
        jsr ob_put
        jsr crc_clr
        pla
        jsr d_put
        ldy #0
_p      lda hv,y
        jsr d_put
        iny
        cpy #4
        bcc _p
        jmp crc_out
zero_hv lda #0
        ldx #3
_z      sta hv,x
        dex
        bpl _z
        rts
; set_dl: A = seconds from now. chk_dl: C=1 when the time is up
set_dl  clc
        adc secs
        sta xs_dl
        lda secs+1
        adc #0
        sta xs_dl+1
        rts
chk_dl  lda secs
        cmp xs_dl
        lda secs+1
        sbc xs_dl+1
        rts
; the position the header sent us is the next one to send (C=1: it is past the end of the file)
get_hp  ldx #3
_g      lda xs_hp,x
        sta xs_pos,x
        dex
        bpl _g
        ldx #3
_c      lda xs_hp,x
        cmp xs_sz,x
        bne _d
        dex
        bpl _c
        clc                     ; (equal: the end, which is fine)
        rts
_d      lda xs_sz
        cmp xs_hp
        lda xs_sz+1
        sbc xs_hp+1
        lda xs_sz+2
        sbc xs_hp+2
        lda xs_sz+3
        sbc xs_hp+3
        rts                     ; (C=0: the size is smaller)

; ---- the states
; 0: ZRQINIT
h_rq    lda xs_try
        cmp #12
        bcc _g
        jmp zs_fail
_g      inc xs_try
        jsr zero_hv
        lda #ZRQINIT
        jsr hex_hdr
        jsr ob_flush
        lda #1
        sta xs_st
        lda #5
        jsr set_dl
        jmp st_out
; 1: waiting for ZRINIT
h_wri   lda xs_ht
        cmp #ZRINIT+1
        beq _go
        jsr chk_dl
        bcc _w
        lda #0
        sta xs_st
_w      jmp st_out
_go     lda #2
        sta xs_st
        lda #0
        sta xs_try
        jmp st_out
; 2: ZFILE and its subpacket: the name, the size in digits
h_file  jsr zero_hv
        lda #ZFILE
        jsr bin_hdr
        jsr crc_clr
        ldy #0
_n      lda xs_nm,y
        beq _z
        jsr d_put
        iny
        bne _n
_z      lda #0
        jsr d_put
        ldx #3
_c      lda xs_sz,x
        sta tr,x
        dex
        bpl _c
        ldy #0
_dv     lda #0
        sta xs_rm
        ldx #32
_b      asl tr
        rol tr+1
        rol tr+2
        rol tr+3
        rol xs_rm
        lda xs_rm
        cmp #10
        bcc _nb
        sbc #10
        sta xs_rm
        inc tr
_nb     dex
        bne _b
        lda xs_rm
        ora #'0'
        pha
        iny
        lda tr
        ora tr+1
        ora tr+2
        ora tr+3
        bne _dv
_pp     pla
        jsr d_put
        dey
        bne _pp
        lda #0
        jsr d_put
        lda #ZDLE
        jsr ob_put
        lda #ZCRCW
        jsr crc_upd
        jsr ob_put
        jsr crc_out
        lda #XON
        jsr ob_put
        jsr ob_flush
        lda #3
        sta xs_st
        lda #10
        jsr set_dl
        jmp st_out
; 3: waiting for ZRPOS (where to begin), ZSKIP (the caller has it), ZCRC (answered with a CRC that never matches: the whole file is sent)
h_wpos  lda xs_ht
        beq _t
        cmp #ZRPOS+1
        beq _pos
        cmp #ZSKIP+1
        beq _skip
        cmp #ZNAK+1
        beq _again
        cmp #ZRINIT+1
        beq _t
        cmp #ZCRC+1
        bne _fl
        jsr zero_hv
        lda #ZCRC
        jsr hex_hdr
        jsr ob_flush
        jmp st_out
_fl     jmp zs_fail
_pos    jsr get_hp
        bcc _fl                 ; (past the end)
        lda #4
        sta xs_st
        jmp st_out
_skip   lda #8
        sta xs_st
        jmp st_out
_again  lda #2
        sta xs_st
        jmp st_out
_t      jsr chk_dl
        bcc _w
        inc xs_try
        lda xs_try
        cmp #6
        bcs _fl
        lda #2
        sta xs_st
_w      jmp st_out
; 4: ZDATA at the position
h_zdata ldx #3
_h      lda xs_pos,x
        sta hv,x
        dex
        bpl _h
        lda #ZDATA
        jsr bin_hdr
        jsr ob_flush
        lda #0
        sta xs_bl
        sta xs_bl+1
        jsr crc_clr
        lda #5
        sta xs_st
        jmp st_out
; 5: the data, a piece each pass
h_str   lda #FRAMES
        sta xs_fc
        lda xs_ht
        beq _s
        cmp #ZRPOS+1
        bne _n1
        jsr get_hp
        bcc _fl
        lda #4
        sta xs_st
        jmp st_out
_n1     cmp #ZSKIP+1
        beq _sk
        cmp #ZABORT+1
        beq _fl
        cmp #ZFERR+1
        beq _fl
        cmp #ZFIN+1
        bne _s
_fl     jmp zs_fail
_sk     lda #8
        sta xs_st
        jmp st_out
_s      lda xs_sz               ; the bytes left, to tr (the high bytes only tell "more than 255")
        sec
        sbc xs_pos
        sta tr
        lda xs_sz+1
        sbc xs_pos+1
        sta tr+1
        lda xs_sz+2
        sbc xs_pos+2
        ora tr+1
        sta tr+1
        lda xs_sz+3
        sbc xs_pos+3
        ora tr+1
        sta tr+1
        lda #RAWMAX             ; n = the least of RAWMAX, the rest of the subpacket, the rest of the file, the rest of the window
        sta tr+2
        lda #<SP_LEN
        sec
        sbc xs_bl
        tax
        lda #>SP_LEN
        sbc xs_bl+1
        bne _w1
        cpx tr+2
        bcs _w1
        stx tr+2
_w1     lda tr+1
        bne _w2
        lda tr
        cmp tr+2
        bcs _w2
        sta tr+2
_w2     lda xs_pos              ; the window: 4,096 bytes from a multiple of 4,096
        lda #0
        sec
        sbc xs_pos
        sta xs_t2               ; the bytes to the end of the page
        lda xs_pos+1
        and #15
        eor #15
        bne _w3
        lda xs_t2
        beq _w4
        cmp tr+2
        bcs _w4
        sta tr+2
        jmp _w4
_w3     nop
_w4     jsr win_ok
        bcc _rd
        jsr fill_win
        bcc _rd
        jmp zs_fail
_rd     lda tr+2
        beq _tr
        sta reu_len
        lda #0
        sta reu_len+1
        lda #<RAW
        sta reu_c64
        lda #>RAW
        sta reu_c64+1
        lda xs_pos
        sta reu_off
        jsr win_page
        sta reu_off+1
        lda #RC_FETCH
        jsr reu_do
        ldy #0
_l      lda RAW,y               ; the bytes go into the frame until it is nearly full (escapes make it longer)
        jsr d_put
        inc xs_pos
        bne _p1
        inc xs_pos+1
        bne _p1
        inc xs_pos+2
        bne _p1
        inc xs_pos+3
_p1     inc xs_bl
        bne _p2
        inc xs_bl+1
_p2     iny
        cpy tr+2
        bcs _tr
        lda xs_ob
        cmp #FRMAX
        bcc _l
_tr     ldx #3                  ; the end of the file?
_e      lda xs_pos,x
        cmp xs_sz,x
        bne _ne
        dex
        bpl _e
        lda #ZCRCE
        bne _t
_ne     lda xs_bl+1
        cmp #>SP_LEN
        bcc _nt
        lda #ZCRCG
        bne _t
_nt     jmp _fx
_t      pha
        lda #ZDLE
        jsr ob_put
        pla
        pha
        jsr crc_upd
        jsr ob_put
        jsr crc_out
        jsr crc_clr
        lda #0
        sta xs_bl
        sta xs_bl+1
        pla
        cmp #ZCRCE
        bne _fx
        lda #6
        sta xs_st
_fx     jsr ob_flush
        lda xs_st
        cmp #5
        bne _fo                 ; (the end of the file: the state moved on)
        dec xs_fc
        beq _fo
        lda #0
        sta xs_ob
        jmp _s
_fo     jmp st_out
; the window of the file (4,096 bytes of the REU): win_ok C=0 when it holds xs_pos
win_ok  lda xs_wv
        beq _n
        lda xs_pos+1
        and #$F0
        cmp xs_ws+1
        bne _n
        lda xs_pos+2
        cmp xs_ws+2
        bne _n
        lda xs_pos+3
        cmp xs_ws+3
        bne _n
        clc
        rts
_n      sec
        rts
; xw: the REU bank and the page of the node's window
xw_bank lda bk_off
        lsr a
        lsr a
        lsr a
        lsr a
        clc
        adc #XW_BANK
        sta reu_bank
        rts
win_page
        lda cur                 ; the page: node * 16 + the page of the window the position is in
        asl a
        asl a
        asl a
        asl a
        sta xs_t1
        lda xs_pos+1
        and #15
        ora xs_t1
        pha
        jsr xw_bank
        pla
        rts
fill_win
        lda #0
        sta xs_ws
        lda xs_pos+1
        and #$F0
        sta xs_ws+1
        lda xs_pos+2
        sta xs_ws+2
        lda xs_pos+3
        sta xs_ws+3
        jsr zs_open
        bcs _bad
        ldx #3
_s      lda xs_ws,x
        sta dos_pos,x
        dex
        bpl _s
        lda xs_ws+1
        ora xs_ws+2
        ora xs_ws+3
        beq _rd0                ; (the start: no seek)
        jsr dos_seek
_rd0    ldy #0
_rd     sty xs_t2
        lda #0
        ldx #1
        jsr dos_read
        lda uci_resp_len
        ora uci_resp_len+1
        beq _end
        lda #<uci_resp
        sta reu_c64
        lda #>uci_resp
        sta reu_c64+1
        lda uci_resp_len
        sta reu_len
        lda uci_resp_len+1
        sta reu_len+1
        lda #0
        sta reu_off
        lda cur
        asl a
        asl a
        asl a
        asl a
        clc
        adc xs_t2
        sta reu_off+1
        jsr xw_bank
        lda #RC_STASH
        jsr reu_do
        lda uci_resp_len+1
        beq _end                ; (less than 256: the end of the file)
        ldy xs_t2
        iny
        cpy #16
        bcc _rd
_end    jsr dos_close
        lda #0
        sta dos_pos
        sta dos_pos+1
        sta dos_pos+2
        sta dos_pos+3
        lda #1
        sta xs_wv
        clc
        rts
_bad    sec
        rts
; 6: ZEOF
h_eof   ldx #3
_h      lda xs_sz,x
        sta hv,x
        dex
        bpl _h
        lda #ZEOF
        jsr bin_hdr
        jsr ob_flush
        lda #7
        sta xs_st
        lda #15
        jsr set_dl
        jmp st_out
; 7: the caller asks for the next file (ZRINIT): the end; ZRPOS: from there again
h_weof  lda xs_ht
        beq _t
        cmp #ZRINIT+1
        beq _n
        cmp #ZRPOS+1
        beq _p
        cmp #ZSKIP+1
        beq _n
        cmp #ZABORT+1
        bne _t
        jmp zs_fail
_p      jsr get_hp
        bcc _n
        lda #4
        sta xs_st
        jmp st_out
_t      jsr chk_dl
        bcc _w
_n      lda #8
        sta xs_st
_w      jmp st_out
; 8: ZFIN
h_fin   jsr zero_hv
        lda #ZFIN
        jsr hex_hdr
        jsr ob_flush
        lda #9
        sta xs_st
        lda #5
        jsr set_dl
        jmp st_out
; 9: ZFIN back, then "OO"
h_wfin  lda xs_ht
        cmp #ZFIN+1
        beq _o
        jsr chk_dl
        bcc _w
_o      lda #'O'
        jsr ob_put
        jsr ob_put
        jsr ob_flush
        jmp zs_ok
_w      jmp st_out

        .include "msgmac.inc"
m_go    #named "UDGO"
m_ok    #named "UDOK"
m_bad   #named "UDBAD"
m_open  #named "UDOPEN"
msg_flush rts                   ; (the output of a transfer is flushed where it is made)
MSG_DEF = SCR_MUD               ; the messages are sections of the UDBOARDS module (system/udboards/MODULE.TXT)
        .include "msg.inc"
