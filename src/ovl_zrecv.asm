; ovl_zrecv.asm - ZRECV.OVL: a file from the caller by ZMODEM (docs/udboards-plan.md, stage 3). The sending side is ZSEND.OVL.
;
; B_XRCV runs op 1 every pass of the node (the core: xr_run), op 2 starts an upload. CRC-16 only (ZRINIT does not announce CANFC32).
; Per pass: the caller's bytes are read (mux_poll again and again while data keeps coming: 255 bytes a read), unescaped and parsed here; the
; data goes into a window of 16 KB in the REU (bank XW_BANK + board position, 64 pages for each node); when 12 KB of it are confirmed (the CRC of the
; subpackets was good) the window is written to the file. A bad subpacket is dropped and answered with ZRPOS (the position of the last good byte).
; The state of the node is its state page XS in the REU (bank XS_BANK), as in ZSEND.OVL.
;
; Start (op 2): the overlay that found the place (MSGS4.OVL, operand DU) leaves in PF_SCRATCH: +64 the folder, +128 the file name (M<hex>.BIN).
; After a good transfer the description is asked: the line editor starts as for a post (e_pur 2, e_ovl MSGS2), with the File: and Size: lines of the
; message header coming from e_up (the digits of the size) and the name as the subject (MSGS2.OVL mk_head).

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp zr_entry

ZPAD    = $2A
ZDLE    = $18
XON     = $11
ZRQINIT = 0
ZRINIT  = 1
ZACK    = 3
ZFILE   = 4
ZSKIP   = 5
ZFIN    = 8
ZRPOS   = 9
ZDATA   = 10
ZEOF    = 11
ZCRCW   = $6B

FLUSHAT = 12288                 ; confirmed bytes in the window that make it go to the file
READS   = 8                     ; reads of the socket in one pass (each 255 bytes at most)

RXB     = $EB00                 ; the bytes of this read (256)
DSK     = $EC00                 ; the bytes on their way to the file (512)
XS      = $EE00                 ; the state page (the overlay code ends below $EB00); EOB ($EF00, edvars.asm) is the frame to the caller

xs_st   = XS+0                  ; 0 ZRINIT sent, waiting for ZFILE, 1 its subpacket, 2 (unused), 3 data, 4 after ZEOF: ZFILE or ZFIN, 5 after ZFIN: the "OO"
xs_try  = XS+1
xs_dl   = XS+2                  ; (word) the time a wait ends (secs)
xs_pos  = XS+4                  ; (4) the confirmed position: the next byte of the file we want
xs_sz   = XS+8                  ; (4) the size announced
crch    = XS+12
crcl    = XS+13
xs_ht   = XS+14                 ; a header came in: its type + 1
xs_hp   = XS+15                 ; (4) its position
xs_ps   = XS+19                 ; the parser: 0 hunting, 1 after ZPAD, 2 after ZDLE, 3 hex digits, 4 binary header, 5 data, 6 CRC high, 7 CRC low
xs_pn   = XS+20
xs_pb   = XS+21                 ; (7) a header: type, position, CRC
xs_cn   = XS+28                 ; ZDLEs in a row
xs_esc  = XS+29                 ; 1: the byte before was a ZDLE
xs_bi   = XS+30                 ; bytes in RXB
xs_wo   = XS+32                 ; (word) bytes in the window (the unconfirmed ones included)
xs_cf   = XS+34                 ; (word) the confirmed ones
xs_fp   = XS+36                 ; (4) where the window starts in the file
xs_ob   = XS+40
xs_nd   = XS+41                 ; 1: the window is to go to the file
xs_et   = XS+42                 ; the end type of the subpacket
xs_c1   = XS+43                 ; the CRC bytes that came
xs_oo   = XS+44                 ; "O"s seen after ZFIN
xs_ok   = XS+45                 ; 1: the file is complete
xs_got  = XS+46                 ; bytes taken from the caller in this read
xs_rd   = XS+47                 ; reads left in this pass
xs_sp   = XS+62                 ; the stack pointer at the entry
xs_ak   = XS+61                 ; 1: an ack is held back until the window is written
xs_fl   = XS+59                 ; 1: dispatch found the transfer failed
xs_ovf  = XS+58                 ; 1: a subpacket was too long for the window
xs_t1   = XS+48
xs_t2   = XS+49
hv      = XS+50                 ; (4) the position of the header being sent
tr      = XS+54                 ; (4) scratch
xs_nl   = XS+60                 ; the length of the name the caller's program sent
xs_nm   = XS+64                 ; (32) the name the caller's program sent (the file's own name, the subject and the File: line), zero ended
xs_fn   = xs_nm                 ; the file in the base's FILES folder
xs_dir  = XS+96                 ; (64) the folder
xs_dg   = XS+160                ; (8) the digits of the size

        .include "edvars.asm"

zr_entry
        lda ovl_op
        cmp #2
        beq zr_start
        cmp #3
        bne _k3
        jmp zr_kill             ; 3: the editor was left without saving: the file goes
_k3     jsr st_in
        lda #1
        sta xf_act              ; (the core reads the socket one pass in four while a file is on its way)
        lda #0
        sta xs_ht
        sta xs_ob
        lda xs_st
        cmp #5
        beq _fin
        jsr rx_pass
        lda xs_ovf
        beq _ov
        jmp zr_fail
_ov     lda xs_nd
        beq _h
        jsr flush               ; (C=1: the file could not be written)
        bcc _ak
        jmp zr_fail
_ak     lda xs_ak
        beq _h
        lda #0
        sta xs_ak
        jsr ack
_h      jsr dispatch            ; (it returns: to_prompt may load another overlay, which a return into this window would not survive: a failure is told by xs_fl)
        lda xs_fl
        beq _g
        jmp zr_fail
_g      jmp st_out
_fin    jmp h_oo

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
zr_start
        lda #0
        tax
_z      sta XS,x
        inx
        bne _z
        ldx #63
_d      lda PF_SCRATCH+64,x
        sta xs_dir,x
        dex
        bpl _d
        ldx cur
        lda #1
        sta n_muf,x
        lda #B_XRCV
        sta bstate,x
        lda #<m_go
        ldy #>m_go
        ldx cur
        jsr node_puts
        jsr send_rinit
        lda #3
        jsr set_dl
        jsr st_out
        clc
        rts

send_rinit
        jsr zero_hv
        lda #3                  ; ZF0: CANFDX and CANOVIO (not ESCCTL: SyncTERM then drops the CR and $8A that end the hex headers of the board)
        sta hv+3
        lda #$10                ; the buffer: 4096 bytes, then the sender ends a subpacket with ZCRCW and waits for the ack
        sta hv+1
        lda #ZRINIT
        jsr hex_hdr
        jmp ob_flush

; ---- the end: a good transfer asks for the description, anything else is told
zr_ok   jsr ed_setup
        lda #OVL_ED
        sta ov_chain
        lda #1
        sta ov_chain+1
        ldx cur
        lda #0
        sta n_muf,x
        clc
        rts
zr_kill lda e_ad               ; (read before the state page comes in: the same RAM)
        bne _nk                 ; an adopted file stays
        jsr st_in
        jsr del_part
_nk        lda #<m_bad
        ldy #>m_bad
        jmp zr_end
zr_fail jsr cancel_out
        jsr del_part
        lda #<m_bad
        ldy #>m_bad
        jmp zr_end
zr_end  pha
        ldx cur
        lda #0
        sta n_muf,x
        pla
        ldx cur
        jsr node_puts
        jmp to_prompt

cancel_out
        ldx cur                 ; ten CANs: the caller's terminal stops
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
        jmp node_write

; del_part: the file is not wanted (a failed transfer): delete it
del_part
        lda xs_nm               ; (no name: the file is not ours, a name that is there already)
        beq _x
        lda #<xs_dir
        ldy #>xs_dir
        jsr pf_cd
        bcs _x
        lda #<xs_fn
        sta ZP_STR
        lda #>xs_fn
        sta ZP_STR+1
        lda #$01
        sta dos_hdr
        lda #$09
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jmp dos_send
_x      rts

; ed_setup: the line editor's state page gets what MSGS2.OVL needs to write the post (e_pur 2: P in a base; the File: and Size: lines come from e_up)
ed_setup
        jsr digits              ; the size in decimal: xs_dg, y = the number of digits
        sty xs_t2
        ldx #31                 ; (the page of the editor is the same RAM as XS: what is needed is put aside in RXB first)
_s1     lda xs_nm,x
        sta RXB,x
        dex
        bpl _s1
        ldx #7
_s2     lda xs_dg,x
        sta RXB+32,x
        dex
        bpl _s2
        lda xs_t2
        sta RXB+40
        ldx #0
        txa
_z      sta ED_ST,x
        inx
        bne _z
        lda #2
        sta e_pur
        lda #OVL_MSGS2
        sta e_ovl
        ldx #0
_n      lda RXB,x
        sta e_sub,x
        beq _nd
        inx
        cpx #31
        bcc _n
        lda #0
        sta e_sub,x
_nd     lda RXB+40
        sta e_up
        ldx #0
_dg     cpx e_up
        bcs _go
        lda RXB+32,x
        sta e_ud,x
        inx
        bne _dg
_go     jsr ed_reu
        lda #<ED_ST
        sta reu_c64
        lda #>ED_ST
        sta reu_c64+1
        lda #0
        sta reu_len
        lda #1
        sta reu_len+1
        lda #RC_STASH
        jmp reu_do
ed_reu  lda cur
        asl a
        asl a
        asl a
        asl a
        asl a
        sta reu_off+1
        lda #0
        sta reu_off
        lda #ED_BANK
        sta reu_bank
        rts

; digits: xs_dg = the size (xs_sz) as ASCII digits, most significant first; Y = how many
digits  ldx #3
_c      lda xs_sz,x
        sta tr,x
        dex
        bpl _c
        ldy #0
_dv     lda #0
        sta xs_t1
        ldx #32
_b      asl tr
        rol tr+1
        rol tr+2
        rol tr+3
        rol xs_t1
        lda xs_t1
        cmp #10
        bcc _nb
        sbc #10
        sta xs_t1
        inc tr
_nb     dex
        bne _b
        lda xs_t1
        ora #'0'
        pha
        iny
        lda tr
        ora tr+1
        ora tr+2
        ora tr+3
        bne _dv
        sty xs_t2
        ldx #0
_pp     pla
        sta xs_dg,x
        inx
        dey
        bne _pp
        ldy xs_t2
        rts

; ---- the caller's bytes: read the socket, parse what is in the node's ring; up to READS reads
rx_pass lda #READS
        sta xs_rd
_rd     lda #0
        sta xs_got
        jsr mux_poll
_n      ldx cur
        jsr node_getc
        bcs _e
        inc xs_got
        jsr rx_byte
        lda xs_ht
        bne _done               ; a header: dealt with first
        lda xs_nd
        bne _done               ; the window is to be written first
        jmp _n
_e      jsr win_put             ; (the bytes of this read go to the window: RXB does not last between passes)
        lda xs_got
        beq _done
        dec xs_rd
        bne _rd
_done   jmp win_put

; win_put: the bytes in RXB go to the window, at xs_wo
win_put lda xs_bi
        beq _x
        lda xs_wo+1
        cmp #62                 ; (the window is 64 pages: a subpacket that long is refused)
        bcc _wp
        lda #1
        sta xs_ovf
        lda #0
        sta xs_bi
        rts
_wp     lda xs_bi
        sta reu_len
        lda #0
        sta reu_len+1
        sta reu_c64
        lda #<RXB
        sta reu_c64
        lda #>RXB
        sta reu_c64+1
        lda xs_wo
        sta reu_off
        jsr wpage
        sta reu_off+1
        lda #RC_STASH
        jsr reu_do
        lda xs_wo
        clc
        adc xs_bi
        sta xs_wo
        bcc _z
        inc xs_wo+1
_z      lda #0
        sta xs_bi
_x      rts
; wpage: A = the REU page of the window at xs_wo (the page of the node's window plus the high byte); the bank is set
wpage   jsr xw_bank
        lda cur                 ; (the callers' nodes are 1-4: 64 pages each)
        sec
        sbc #1
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc xs_wo+1
        rts
xw_bank lda bk_off
        lsr a
        lsr a
        lsr a
        lsr a
        clc
        adc #XW_BANK
        sta reu_bank
        rts

; rx_byte: A = a byte from the caller
rx_byte ldx xs_ps
        cpx #4
        bcs _bin                ; 4-7: bytes that can be escaped
        cmp #ZDLE
        bne _nz
        inc xs_cn
        lda xs_cn
        cmp #5
        bcs _can
        cpx #1
        bne _z0
        lda #2
        sta xs_ps
        rts
_z0     lda #0
        sta xs_ps
        rts
_can    pla                     ; five in a row: the caller cancelled (the returns into rx_pass and the entry are dropped)
        pla
        pla
        pla
        jmp zr_fail
_nz     ldy #0
        sty xs_cn
        cpx #0
        bne _s1
        cmp #ZPAD
        bne _r2
        lda #1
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
        beq _hexh
        cmp #'A'
        bne _r2
        lda #4                  ; a binary header: 7 bytes
        sta xs_ps
        sty xs_pn
        sty xs_esc
        rts
_hexh   lda #3
        sta xs_ps
        sty xs_pn
        rts
_s3     jsr hexval              ; ps 3: a hex digit of a header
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
        jmp hdr_done
_bad    lda #0
        sta xs_ps
        rts

_bin    cmp #ZDLE               ; ps 4-7
        bne _bn
        inc xs_cn
        lda xs_cn
        cmp #5
        bcs _can
        lda #1
        sta xs_esc
        rts
_bn     ldy #0
        sty xs_cn
        ldy xs_esc
        beq _pl
        ldy #0
        sty xs_esc
        cpx #5
        bne _un
        cmp #$68                ; a ZCRCx after a ZDLE in data: the subpacket ends
        bcc _un
        cmp #$6C
        bcs _un
        sta xs_et
        ldy #6
        sty xs_ps
        jmp crc_upd             ; the end type is in the CRC
_un     cmp #$6C                ; ZDLE l = $7F and ZDLE m = $FF (ZRUB0, ZRUB1)
        bne _u2
        lda #$7F
        bne _pl
_u2     cmp #$6D
        bne _u3
        lda #$FF
        bne _pl
_u3     eor #$40
_pl     ldx xs_ps
        cpx #5
        beq _data
        cpx #4
        beq _bh
        cpx #6
        beq _c6
        sta xs_c1               ; ps 7: the low CRC byte
        jmp sp_end
_c6     sta xs_c1
        lda #7
        sta xs_ps
        lda xs_c1
        sta xs_t2
        rts
_bh     ldy xs_pn               ; ps 4: a byte of a binary header
        sta xs_pb,y
        iny
        sty xs_pn
        cpy #7
        bcc _r3
        jmp hdr_done
_r3     rts
_data   jsr crc_upd
        ldy xs_bi
        sta RXB,y
        iny
        sty xs_bi
        cpy #250
        bcc _r4
        jsr win_put
_r4     rts

; hdr_done: a header is in xs_pb (type, position, CRC): good: xs_ht, xs_hp
hdr_done
        lda #0
        sta xs_ps
        jsr crc_clr
        ldy #0
_cr     lda xs_pb,y
        jsr crc_upd
        iny
        cpy #5
        bcc _cr
        lda crch
        cmp xs_pb+5
        bne _x
        lda crcl
        cmp xs_pb+6
        bne _x
        lda xs_pb
        clc
        adc #1
        sta xs_ht
        ldx #3
_hp     lda xs_pb+1,x
        sta xs_hp,x
        dex
        bpl _hp
_x      rts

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

; sp_end: the second CRC byte came (xs_t2 the first, xs_c1 the second): the subpacket is good or not
sp_end        lda #0
        sta xs_ps
        lda crch
        cmp xs_t2
        bne _bad
        lda crcl
        cmp xs_c1
        bne _bad
        jsr win_put
        lda xs_st
        cmp #1
        bne _dat
        jmp zfile_got           ; the ZFILE subpacket
_dat    lda xs_wo               ; the data: confirmed
        sec
        sbc xs_cf
        sta tr
        lda xs_wo+1
        sbc xs_cf+1
        sta tr+1
        lda xs_wo
        sta xs_cf
        lda xs_wo+1
        sta xs_cf+1
        lda xs_pos
        clc
        adc tr
        sta xs_pos
        lda xs_pos+1
        adc tr+1
        sta xs_pos+1
        bcc _p
        inc xs_pos+2
        bne _p
        inc xs_pos+3
_p      lda xs_cf+1
        cmp #>FLUSHAT
        bcc _nf
        lda #1
        sta xs_nd
_nf     lda #0                  ; progress: the waits start again
        sta xs_try
        lda #5
        jsr set_dl
        lda xs_et
        cmp #$6A                ; ZCRCQ: acknowledged, the frame goes on
        beq _q
        cmp #$6B                ; ZCRCW: acknowledged, a header follows
        beq _w
        cmp #$68                ; ZCRCE: a header follows
        beq _ne
_cont   lda #5                  ; ZCRCG: the next subpacket follows at once
        sta xs_ps
        jmp crc_clr
_q      jsr ack_hold
        jmp _cont
_w      jmp ack_hold
_ne     rts
_bad
        lda #0                  ; the bytes of the bad subpacket still in RXB go with it
        sta xs_bi
        lda xs_cf               ; dropped: back to the last good byte, and ask for it again
        sta xs_wo
        lda xs_cf+1
        sta xs_wo+1
        ldx #3
_h      lda xs_pos,x
        sta hv,x
        dex
        bpl _h
        lda #ZRPOS
        jsr hex_hdr
        jmp ob_flush
ack_hold lda xs_nd             ; a write to the file is due: the sender waits for the ack until it is done (it would stream into the pause)
        beq ack
        lda #1
        sta xs_ak
        rts
ack     ldx #3
_a      lda xs_pos,x
        sta hv,x
        dex
        bpl _a
        lda #ZACK
        jsr hex_hdr
        jmp ob_flush

; zfile_got: the subpacket after ZFILE: the name, then the size in digits. (Bytes 0 .. xs_wo - 1 of the window)
zfile_got
        lda xs_wo+1
        bne _no
        lda xs_wo
        beq _no
        sta reu_len
        lda #0
        sta reu_len+1
        sta xs_wo               ; (the window is empty again)
        sta xs_wo+1
        sta xs_cf
        sta xs_cf+1
        sta reu_off
        lda #<RXB
        sta reu_c64
        lda #>RXB
        sta reu_c64+1
        jsr wpage
        sta reu_off+1
        lda #RC_FETCH
        jsr reu_do
        ldx #0                  ; the name after its last "/" (or ":"), as the caller's program wrote it, 31 characters at most
        stx xs_t1
_nm     lda RXB,x
        beq _ne
        cmp #'/'
        beq _sl
        cmp #':'
        beq _sl
        inx
        bne _nm
_sl     inx
        stx xs_t1               ; the name starts here
        jmp _nm
_ne     stx xs_t2               ; the end of the name (the zero)
        lda #0
        sta xs_nl               ; (the length so far)
        ldx xs_t1
_cp     cpx xs_t2
        bcs _cd
        lda xs_nl
        cmp #31
        bcs _cd
        lda RXB,x
        inx
        cmp #' '                ; (control characters go; the others the disk takes or refuses: an upload that fails)
        bcc _cp
        cmp #$7F
        bcs _cp
        ldy xs_nl
        sta xs_nm,y
        inc xs_nl
        jmp _cp
_cd     ldy xs_nl
        lda #0
        sta xs_nm,y
        tya
        beq _no                 ; (no name)
        ldx xs_t2
        inx                     ; the size: digits after the zero
        lda #0
        sta xs_sz
        sta xs_sz+1
        sta xs_sz+2
        sta xs_sz+3
_dg     lda RXB,x
        sec
        sbc #'0'
        cmp #10
        bcs _sd
        pha
        lda xs_sz               ; size * 10 + digit
        sta tr
        lda xs_sz+1
        sta tr+1
        lda xs_sz+2
        sta tr+2
        lda xs_sz+3
        sta tr+3
        ldy #2                  ; * 8: three shifts of tr, and * 2 added: x*10 = x*8 + x*2
        asl xs_sz
        rol xs_sz+1
        rol xs_sz+2
        rol xs_sz+3             ; x * 2
        asl tr
        rol tr+1
        rol tr+2
        rol tr+3
        asl tr
        rol tr+1
        rol tr+2
        rol tr+3
        asl tr
        rol tr+1
        rol tr+2
        rol tr+3                ; x * 8
        lda xs_sz
        clc
        adc tr
        sta xs_sz
        lda xs_sz+1
        adc tr+1
        sta xs_sz+1
        lda xs_sz+2
        adc tr+2
        sta xs_sz+2
        lda xs_sz+3
        adc tr+3
        sta xs_sz+3
        pla
        clc
        adc xs_sz
        sta xs_sz
        bcc _ni
        inc xs_sz+1
        bne _ni
        inc xs_sz+2
        bne _ni
        inc xs_sz+3
_ni     inx
        bne _dg
_sd        lda xs_sz
        ora xs_sz+1
        ora xs_sz+2
        beq _no                 ; (an empty file is no upload)
        lda #<xs_dir            ; the file is made now, empty
        ldy #>xs_dir
        jsr pf_cd
        bcs _no
        lda #DA_READ            ; a file of that name is there already: refused
        ldx #<xs_fn
        ldy #>xs_fn
        jsr dos_open
        bcs _nx
        jsr dos_close
        lda #0
        sta xs_nm               ; (the file is not ours: del_part leaves it alone)
        lda #<m_dup
        ldy #>m_dup
        jsr node_puts_cur
        jmp _no
_nx     lda #DA_CREATE
        ldx #<xs_fn
        ldy #>xs_fn
        jsr dos_open
        bcs _no
        jsr dos_close
        lda #3
        sta xs_st
        lda #0
        sta xs_ht
        sta xs_try
        lda #5
        jsr set_dl
        ldx #3
        lda #0
_z      sta hv,x
        sta xs_pos,x
        sta xs_fp,x
        dex
        bpl _z
        lda #ZRPOS
        jsr hex_hdr
        jmp ob_flush
_big    lda #<m_big
        ldy #>m_big
        jsr node_puts_cur
_no     pla
        pla
        pla
        pla
        jmp zr_fail
node_puts_cur
        ldx cur
        jmp node_puts

; ---- flush: the confirmed bytes of the window go to the file at xs_fp. C=1: failed
flush   lda xs_cf
        ora xs_cf+1
        beq _ok
        lda #<xs_dir
        ldy #>xs_dir
        jsr pf_cd
        bcs _bad
        lda #DA_WRITE
        ldx #<xs_fn
        ldy #>xs_fn
        jsr dos_open
        bcs _bad
        ldx #3
_s      lda xs_fp,x
        sta dos_pos,x
        dex
        bpl _s
        lda xs_fp
        ora xs_fp+1
        ora xs_fp+2
        ora xs_fp+3
        beq _w0
        jsr dos_seek
_w0     lda #0
        sta xs_t1               ; the offset in the window: 512 at a time
        sta xs_t2
_lp     lda xs_cf               ; bytes left = cf - offset
        sec
        sbc xs_t1
        sta tr
        lda xs_cf+1
        sbc xs_t2
        sta tr+1
        ora tr
        beq _end
        lda tr+1
        cmp #2
        bcs _full
        jmp _part
_full   lda #0
        sta tr
        lda #2
        sta tr+1
_part   lda tr                  ; (tr = this chunk)
        sta reu_len
        lda tr+1
        sta reu_len+1
        lda #<DSK
        sta reu_c64
        lda #>DSK
        sta reu_c64+1
        lda xs_t1
        sta reu_off
        lda xs_t2
        sta xs_wo+1             ; (wpage uses xs_wo+1 as the high byte; kept in tr+2 and put back)
        jsr wpage
        sta reu_off+1
        lda #RC_FETCH
        jsr reu_do
        lda #<DSK
        sta dos_dp
        lda #>DSK
        sta dos_dp+1
        lda tr
        sta dos_dn
        lda tr+1
        sta dos_dn+1
        jsr dos_write
        bcs _bad2
        lda xs_t1
        clc
        adc tr
        sta xs_t1
        lda xs_t2
        adc tr+1
        sta xs_t2
        jmp _lp
_end    jsr dos_close
        lda #0                  ; (the file position was more than 16 bits: the readers of the next files only set two bytes)
        sta dos_pos+2
        sta dos_pos+3
        lda xs_fp               ; the window starts after what went out
        clc
        adc xs_cf
        sta xs_fp
        lda xs_fp+1
        adc xs_cf+1
        sta xs_fp+1
        bcc _f2
        inc xs_fp+2
        bne _f2
        inc xs_fp+3
_f2     lda #0
        sta xs_cf
        sta xs_cf+1
        sta xs_wo
        sta xs_wo+1
        sta xs_nd
_ok     lda #0
        sta xs_nd
        clc
        rts
_bad2   jsr dos_close
        lda #0
        sta dos_pos+2
        sta dos_pos+3
_bad    sec
        rts

; ---- what the header that came in asks for
dispatch
        lda xs_ht
        beq _t                  ; none: the time-outs
        sec
        sbc #1
        cmp #ZRQINIT
        bne _n0
        jmp send_rinit
_n0     cmp #ZFILE
        bne _n1
        lda xs_st
        cmp #3
        bcs _x                  ; (a second ZFILE when a file is on its way: ignored)
        lda #1
        sta xs_st
        lda #5
        sta xs_ps
        lda #0
        sta xs_bi
        sta xs_wo
        sta xs_wo+1
        sta xs_cf
        sta xs_cf+1
        jmp crc_clr
_n1     cmp #ZDATA
        bne _n2
        lda xs_st
        cmp #3
        bne _x
        ldx #3                  ; the position it starts at must be the one we want
_c      lda xs_hp,x
        cmp xs_pos,x
        bne _rp
        dex
        bpl _c
        lda #5
        sta xs_ps
        lda #0
        sta xs_bi
        jmp crc_clr
_rp     ldx #3
_r2     lda xs_pos,x
        sta hv,x
        dex
        bpl _r2
        lda #ZRPOS
        jsr hex_hdr
        jmp ob_flush
_n2     cmp #ZEOF
        bne _n3
        lda xs_st
        cmp #3
        bne _x
        ldx #3
_e      lda xs_hp,x
        cmp xs_pos,x
        bne _x                  ; (a ZEOF of the stream before a resend: ignored)
        dex
        bpl _e
        lda xs_pos              ; the size must be what was announced
        cmp xs_sz
        bne _bd
        lda xs_pos+1
        cmp xs_sz+1
        bne _bd
        lda xs_pos+2
        cmp xs_sz+2
        bne _bd
        lda xs_pos+3
        cmp xs_sz+3
        bne _bd
        jsr flush
        bcs _bd
        lda #1
        sta xs_ok
        lda #4
        sta xs_st
        lda #5
        jsr set_dl
        jmp send_rinit
_bd     lda #1
        sta xs_fl
        rts
_n3     cmp #ZFIN
        bne _x
        jsr zero_hv
        lda #ZFIN
        jsr hex_hdr
        jsr ob_flush
        lda #5
        sta xs_st
        lda #0
        sta xs_oo
        lda #2
        jsr set_dl
_x      rts
_t      jsr chk_dl              ; no header: ZRINIT again now and then, a wait that ends
        bcc _x
        lda xs_st
        beq _w0
        cmp #4
        beq _w0
        cmp #3
        beq _w3
        rts
_w0     inc xs_try
        lda xs_try
        cmp #12
        bcs _tf
        lda #3
        jsr set_dl
        jmp send_rinit
_w3     inc xs_try              ; data: nothing for 15 seconds is a failure (the caller's program has gone)
        lda xs_try
        cmp #3
        bcs _tf
        lda #5
        jsr set_dl
        rts
_tf     lda #1
        sta xs_fl
        rts

; h_oo: after ZFIN the sender's "OO" is eaten (or 2 seconds pass), then the transfer is over
h_oo    ldx cur
        jsr node_getc
        bcs _t
        cmp #'O'
        bne h_oo
        inc xs_oo
        lda xs_oo
        cmp #2
        bcc h_oo
        jmp _end
_t      jsr mux_poll
        jsr chk_dl
        bcc _w
_end    lda xs_ok
        beq _f
        jmp zr_ok
_f      jmp zr_fail
_w      jmp st_out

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

; ---- frames to the caller (hex headers only)
ob_put  stx xs_t1
        ldx xs_ob
        sta EOB,x
        inc xs_ob
        ldx xs_t1
        rts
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
        lda #0
        sta xs_ob
_x      rts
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
zero_hv lda #0
        ldx #3
_z      sta hv,x
        dex
        bpl _z
        rts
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

m_go    .null 13, 10, "Start your ZMODEM upload. ^X aborts.", 13, 10
m_bad   .null 13, 10, "Not saved.", 13, 10
m_big   .null 13, 10, "File too big.", 13, 10
m_dup   .null 13, 10, "Name exists.", 13, 10

        .cerror * > RXB, "ZRECV.OVL is longer than $EB00: the buffers would overwrite its end"
