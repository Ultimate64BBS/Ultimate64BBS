; ovl_ftnw.asm - FTNW.OVL: writes one message of a FidoNet packet into its base (FTNIN.OVL found the message and its base; ovl_op 20)
;
; wr_on 1: the message is written as a post (the file M<nnnn>.TXT: From:, To:, Date:, Subj:, a blank line, the text; the index record; ITEMS; BASE.INF), as a root; res = 1.
; wr_on 0: the text is only read over. Either way tp is left at the start of the next message. The text: SEEN-BY lines and kludge lines are left out
; (the kludges of a netmail are shown with an @: the reply needs their addresses), it is cut at CAP bytes (what the reader holds). The date is the packet's text
; ("12 Dec 26  18:40:00"), the record gets it in binary. The packet is read piece by piece (100 bytes: open, seek, read, close).

        .enc "none"
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp fw_entry

REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH
ZN_TAB  = PF_SCRATCH + 160      ; the zones of the eight networks (the name is read from the network's file when it is needed: ld_name)
ON_TAB  = PF_SCRATCH + 168      ; Y: the network is on
nf_last = PF_SCRATCH + 230      ; the network whose name is in F_NETN ($FF: none)
ft_acct = PF_SCRATCH + 231      ; netmail for a caller (wr_on 2): the account that gets it
ft_fb   = PF_SCRATCH + 232      ; 1: the name is not a caller's, the sysop gets it
ft_op   = PF_SCRATCH + 220      ; FTNIN's state between its calls (FTNW.OVL takes the window in between)
ft_n    = PF_SCRATCH + 221
ft_s    = PF_SCRATCH + 222
ft_e    = PF_SCRATCH + 223
ft_loop = PF_SCRATCH + 224
pz      = PF_SCRATCH + 225
ft_net  = PF_SCRATCH + 226
nets_on = PF_SCRATCH + 227
lt_ok   = PF_SCRATCH + 228      ; the last tag asked for: 1 found, 2 no such base
l_net   = PF_SCRATCH + 229
IP      = $EE00                 ; the strings of the message being read
F_FROM  = IP
F_TO    = IP + 36
F_SUBJ  = IP + 72
F_DATE  = IP + 120
F_TAG   = IP + 140              ; the first line of the text (AREA:TAG): up to 21 characters
F_NETN  = IP + 162
F_BN    = IP + 176              ; the base found (8 letters)
F_LTAG  = IP + 186
F_LBN   = IP + 204
F_NB    = IP + 214              ; the packet's name (the base's name during the walk: +16)
F_SUM   = IP + 230              ; the answer (the end of the run)
tp      = IP + 240              ; where the message goes on in the packet (4 bytes); at the end of the message: where the next one starts
ended   = IP + 244              ; 1: the message was over after the first line
nm      = IP + 245              ; 1: netmail (no AREA: line)
wr_on   = IP + 246              ; 1: the message goes into the base F_BN
res     = IP + 247              ; FTNW's answer: 1 written
OBF     = $EF00                 ; the output of a piece of text; the folder listing before it
CAP     = 8000

fw_entry
        lda #0
        sta res
        lda wr_on
        beq _cp
        cmp #2
        bne _bs
        jsr ml_dir              ; netmail to a caller: his mail folder, the number from NEXT
        bcs _no
        jsr ml_seq
        jsr mk_hdr
        jsr ml_stand
        lda nn
        sta mn
        lda nn+1
        sta mn+1
        jmp _wh
_bs     jsr inf_get
        lda nx
        sta nn
        lda nx+1
        sta nn+1
        ora nn
        beq _no                 ; (65,535 messages: the base is full)
        jsr mk_hdr
        lda nn
        sta mn
        lda nn+1
        sta mn+1
        jsr sh_dir
        jsr ensure
        bcs _no
_wh     jsr mname
        lda #DA_CREATE
        ldx #<NMB
        ldy #>NMB
        jsr dos_open
        bcs _no
        lda #<OBF
        ldx #>OBF
        ldy wl
        jsr wr_buf
        jsr dos_close
        lda wl
        sta msize
        lda #0
        sta msize+1
        beq _cp
_no     lda #0
        sta wr_on
_cp     jsr copy
        lda wr_on
        beq _x
        cmp #2
        beq _r1                 ; (mail has no index record)
        jsr finish
_r1     lda #1
        sta res
_x      clc
        rts

; pk_at: the packet F_NB is open and at the position sp (4 bytes). C=1: it cannot be read
pk_at   lda #<n_in
        ldy #>n_in
        jsr dos_dir
        bcs _r
        lda #DA_READ
        ldx #<F_NB
        ldy #>F_NB
        jsr dos_open
        bcs _r
        ldx #3
_c      lda sp,x
        sta dos_pos,x
        dex
        bpl _c
        jmp dos_seek
_r      rts
; mk_hdr: OBF = From:, To:, Date:, Subj: and the blank line; wl = its length
mk_hdr  lda #<OBF
        sta $F7
        lda #>OBF
        sta $F8
        lda #<s_from
        ldy #>s_from
        jsr ob_str
        lda #<F_FROM
        ldy #>F_FROM
        jsr ob_str
        jsr ob_cr
        lda wr_on
        cmp #2
        beq _nt                 ; (mail has no To: line)
        lda F_TO
        beq _nt
        lda #<s_to
        ldy #>s_to
        jsr ob_str
        lda #<F_TO
        ldy #>F_TO
        jsr ob_str
        jsr ob_cr
_nt     lda #<s_date
        ldy #>s_date
        jsr ob_str
        lda #<F_DATE
        ldy #>F_DATE
        jsr ob_str
        jsr ob_cr
        lda #<s_subj
        ldy #>s_subj
        jsr ob_str
        lda #<F_SUBJ
        ldy #>F_SUBJ
        jsr ob_str
        jsr ob_cr
        jsr ob_cr
        lda $F7
        sec
        sbc #<OBF
        sta wl
        rts
ob_cr   lda #13
        jmp ob_put

; to_dir: the DOS target is the folder the message file is in
to_dir  lda wr_on
        cmp #2
        bne sh_dir
        jmp ml_dir

; sh_dir: PTH = the folder of the shard of message mn (the posts), the DOS target is there
sh_dir  lda mn
        sec
        sbc #1
        lda mn+1
        sbc #0
        lsr a
        jsr bshard
        lda #<PTH
        ldy #>PTH
        jmp pf_cd

; bdir: PTH = PROF/BOARDS/<the base found>, pl = its length (MS_BD: this overlay does not take it from a node's place)
bdir    ldx #0
        ldy #0
_a      lda s_bb,y
        beq _b
        sta PTH,x
        inx
        iny
        bne _a
_b      ldy #0
_c      lda F_BN,y
        sta PTH,x
        beq _d
        inx
        iny
        bne _c
_d      stx pl
        rts

; ---- the text
; copy: the rest of the message from tp: written to the message file when wr_on, else only read over; pp = where the next message starts
copy    lda #0
        sta st
        lda ended
        bne _fin
_lp     ldx #3
_s      lda tp,x
        sta sp,x
        dex
        bpl _s
        jsr pk_at
        bcs _fin
        lda #100                ; (a piece of 100 bytes gives at most 207 bytes: every CR is two)
        ldx #0
        jsr dos_read
        lda uci_resp_len
        beq _eof
        sta cl
        lda #0
        sta on
        sta cdone
        ldx #0
_f      stx fx
        lda uci_resp,x
        beq _nul
        jsr fl_byte
        ldx fx
        inx
        cpx cl
        bcc _f
        lda cl
        sta cons
        bne _fe
_nul    ldx fx
        inx
        stx cons
        lda #1
        sta cdone
_fe     jsr dos_close
        lda wr_on
        beq _adv
        lda on
        beq _adv
        jsr put_chunk
_adv    clc
        lda tp
        adc cons
        sta tp
        bcc _a1
        inc tp+1
        bne _a1
        inc tp+2
        bne _a1
        inc tp+3
_a1     lda cdone
        beq _lp
        bne _fin
_eof    jsr dos_close
_fin    rts

; put_chunk: on bytes of OBF are added to the message file (up to CAP bytes in all)
put_chunk
        sec
        lda #<CAP
        sbc msize
        sta t0
        lda #>CAP
        sbc msize+1
        bcc _z
        bne _ok
        lda t0
        cmp on
        bcs _ok
        sta on
        beq _z
        bne _ok
_z      lda #0
        sta on
        rts
_ok     lda nn
        sta mn
        lda nn+1
        sta mn+1
        jsr to_dir
        lda #DA_RW
        ldx #<NMB
        ldy #>NMB
        jsr dos_open
        bcs _r
        lda msize
        sta dos_pos
        lda msize+1
        sta dos_pos+1
        lda #0
        sta dos_pos+2
        sta dos_pos+3
        jsr dos_seek
        lda #<OBF
        ldx #>OBF
        ldy on
        jsr wr_buf
        jsr dos_close
        clc
        lda msize
        adc on
        sta msize
        bcc _r
        inc msize+1
_r      rts

; fl_byte: A = a byte of the text: it goes to OBF (on bytes) unless it belongs to a kludge line (1) or a SEEN-BY line. st: 0 the start of a line, 1-7 the
; letters of SEEN-BY: matched so far, 9 a line that is left out, 10 inside a line
fl_byte cmp #10
        beq fl_r
        cmp #$8D
        beq fl_r
        ldx st
        cmp #13
        beq _cr
        cpx #9
        beq fl_r
        cpx #10
        beq emit
        cpx #0
        bne _pf
        cmp #1
        bne _a
        lda nm
        beq _kl
        ldx #10                 ; netmail: the kludge shows, with an @
        stx st
        lda #'@'
        jmp emit
_kl     lda #9
        sta st
        rts
_a      cmp #'S'
        bne _m
        lda #1
        sta st
        rts
_m      ldx #10
        stx st
        jmp emit
_pf     cmp s_seen,x
        bne _mm
        inx
        cpx #8
        bcc _p2
        ldx #9
_p2     stx st
        rts
_mm     pha
        jsr fpx
        pla
        ldx #10
        stx st
        jmp emit
_cr     lda #0
        sta st
        cpx #9
        beq fl_r
        cpx #8
        bcs _nf
        jsr fpx
_nf     lda #13                 ; (a line ends with CR LF: the reader and the terminal want both)
        jsr emit
        lda #10
emit    ldx on
        sta OBF,x
        inc on
fl_r    rts
; fpx: the first X letters of SEEN-BY: are text after all
fpx     stx fpn
        ldy #0
_l      cpy fpn
        bcs _d
        sty fpy
        lda s_seen,y
        jsr emit
        ldy fpy
        iny
        bne _l
_d      rts

; ---- netmail to a caller's mail (wr_on = 2): PROF/USERS/<account>/MAIL/M<number>.TXT, the number from NEXT (as MAIL.OVL does)
; ml_dir: the folder of account ft_acct (made when it is not there), the DOS target is there. C=1: failed
ml_dir  ldx #0
_a      lda s_ml,x
        sta PTH,x
        beq _b
        inx
        bne _a
_b      lda ft_acct
        ldx #'0'-1
_h      inx
        sec
        sbc #100
        bcs _h
        adc #100
        stx PTH+11
        ldx #'0'-1
_t      inx
        sec
        sbc #10
        bcs _t
        adc #10+'0'
        stx PTH+12
        sta PTH+13
        jmp ensure

; ml_seq: nn = the number in NEXT (1 when there is none); NEXT = nn + 1
ml_seq  lda #1
        sta nn
        lda #0
        sta nn+1
        lda #DA_READ
        ldx #<s_next
        ldy #>s_next
        jsr dos_open
        bcs _w
        lda #5
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #5
        bcc _cl
        lda #0
        sta nn
        ldy #1
_d      lda uci_resp,y
        sec
        sbc #'0'
        cmp #10
        bcc _g
        sbc #7
_g      ldx #4
_s      asl nn
        rol nn+1
        dex
        bne _s
        ora nn
        sta nn
        iny
        cpy #5
        bcc _d
_cl     jsr dos_close
_w      lda nn
        clc
        adc #1
        sta mn
        lda nn+1
        adc #0
        sta mn+1
        lda #DA_CREATE
        ldx #<s_next
        ldy #>s_next
        jsr dos_open
        bcs _r
        lda #'0'
        sta OBF
        lda mn+1
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta OBF+1
        lda mn+1
        and #15
        jsr hexd
        sta OBF+2
        lda mn
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta OBF+3
        lda mn
        and #15
        jsr hexd
        sta OBF+4
        lda #13
        sta OBF+5
        lda #<OBF
        ldx #>OBF
        ldy #6
        jsr wr_buf
        jmp dos_close
_r      rts

; ml_stand: a message for a name the board does not know goes to the sysop: its text starts with "(netmail for NAME)"
ml_stand
        lda ft_fb
        beq _r
        lda F_TO
        beq _r
        lda #<s_for
        ldy #>s_for
        jsr ob_str
        lda #<F_TO
        ldy #>F_TO
        jsr ob_str
        lda #')'
        jsr ob_put
        jsr ob_cr
        lda $F7
        sec
        sbc #<OBF
        sta wl
_r      rts

; ---- the index record and the lists
; finish: the message was written: its index record, ITEMS and BASE.INF
finish  lda nn
        sta mn
        lda nn+1
        sta mn+1
        jsr next_item
        lda nn
        sta mn
        lda nn+1
        sta mn+1
        ldx #63
        lda #0
_z      sta REC,x
        dex
        bpl _z
        lda #5                  ; a root, its own thread
        sta REC
        lda nn
        sta REC+1
        lda nn+1
        sta REC+2
        lda it
        sta REC+3
        lda it+1
        sta REC+6
        lda rt
        sta REC+10
        lda rt+1
        sta REC+11
        ldx #0
_a      cpx #11
        bcs _b
        lda F_FROM,x
        beq _b
        sta REC+18,x
        inx
        bne _a
_b      ldx #0
_c      cpx #21
        bcs _d
        lda F_SUBJ,x
        beq _d
        sta REC+41,x
        inx
        bne _c
_d      jsr dt_bin
        jsr rec_put
        jsr itm_put
        lda nn
        ldy nn+1
        sta rn
        sty rn+1
        jmp inf_put

; dt_bin: the packet's date "12 Dec 26  18:40:00" into the record: bytes 30-34 are year - 2000, month, day, hour, minute
dt_bin  lda F_DATE+15
        beq _x
        lda F_DATE+7
        ldx F_DATE+8
        jsr d2
        cmp #80
        bcc _y
        lda #0
_y      sta REC+30
        lda F_DATE
        ldx F_DATE+1
        jsr d2
        sta REC+32
        lda F_DATE+11
        ldx F_DATE+12
        jsr d2
        sta REC+33
        lda F_DATE+14
        ldx F_DATE+15
        jsr d2
        sta REC+34
        ldx #0
        ldy #1
_mm     lda F_DATE+3
        ora #$20
        cmp s_mon,x
        bne _nx
        lda F_DATE+4
        ora #$20
        cmp s_mon+1,x
        bne _nx
        lda F_DATE+5
        ora #$20
        cmp s_mon+2,x
        beq _f
_nx     inx
        inx
        inx
        iny
        cpy #13
        bcc _mm
        ldy #0
_f      sty REC+31
_x      rts
; d2: A, X = two digits (characters) -> the number
d2      sec
        sbc #'0'
        asl a
        sta t0
        asl a
        asl a
        clc
        adc t0
        sta t0
        txa
        sec
        sbc #'0'
        clc
        adc t0
        rts


; ---------------------------------------------------------------- data
n_in    .text "PROF/FTN/IN", 0
s_bb    .text "PROF/BOARDS/", 0
s_seen  .text "SEEN-BY:"
s_mon   .text "janfebmaraprmayjunjulaugsepoctnovdec"
s_ml    .null "PROF/USERS/000/MAIL"
s_next  .null "NEXT"
s_for   .null "(netmail for "
s_from  .null "From: "
s_to    .null "To: "
s_date  .null "Date: "
s_subj  .null "Subj: "

sp      .fill 4                 ; the position asked for
cl      .byte 0
cons    .byte 0
cdone   .byte 0
on      .byte 0
st      .byte 0
fx      .byte 0
fpn     .byte 0
fpy     .byte 0
wl      .byte 0
msize   .word 0

MS3     = 0
MS_PTR  = 0                     ; the parts of mslib.asm this overlay uses
MS_LNK  = 0
MS_ARG  = 0
MS5     = 0
MS_BD   = 1                     ; bdir is this overlay's
        .include "mslib.asm"
