; ovl_msgs3.asm - MSGS3.OVL: E n (BOARDS.MEN: entry BASE E, sysop): the text of message n goes through the line editor again.
; ovl_op 32: the text of the file (after the header lines) is put into the editor's page in the REU, the state page gets e_pur = 3 and the number
; of the message (e_sub, two bytes), the caller is in the editor (B_ED). .S there reaches MAIL.OVL's deliver, which hands over to MSGS2.OVL (op 9),
; which chains here with ovl_op 33: the header lines of the file are read again, the text of the editor follows them, and the file is written new.

        .include "msgmac.inc"
        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ms3_entry

REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH            ; the text on its way to the caller
ED_TOP  = (>TR_BASE) + (>ED_MAXTL)  ; (without the parentheses > applies to the sum: $76 and the loader stops after the first 120 bytes)
; the high byte where the text must stop (7,680 bytes)

e_vt    = ED_ST + $9C

ms3_entry
        lda ovl_op
        cmp #36
        bne _n36
        jmp ms3_ren
_n36    cmp #34
        bne _n34
        jmp ms3_move
_n34    cmp #33
        beq _sv
        jmp ms3_begin           ; (a jump: its failure ends in to_prompt)
_sv     jmp ms3_save            ; (a jump: to_prompt may load another overlay, which a return into this window would not survive)

; ---- 32: begin
ms3_begin
        lda $F7
        pha
        lda $F8
        pha
        jsr ms3_go
        pla
        sta $F8
        pla
        sta $F7
        bcc _good
        lda #<m_nomsg           ; (the caller is in the editor state: no editor to come, so the prompt is made here)
        ldy #>m_nomsg
        jsr msg_named
        jsr p_flush
        jmp to_prompt
_good   lda #OVL_VISED          ; a caller who has the visual editor gets it (VISED.OVL op 4 decides; the line editor stays when it does not)
        sta ov_chain
        lda #4
        sta ov_chain+1
        lda #<m_ed
        ldy #>m_ed
        jsr msg_named
        jsr p_flush
        clc
        rts
ms3_go  jsr st_load
        ldx cur
        lda n_fold,x
        cmp #2
        bcc _no                 ; (not in a base)
        lda ovl_op
        cmp #35
        bne _ar
        lda cm                  ; 35: the message read last (the edit of a voting topic)
        sta an
        lda cm+1
        sta an+1
        clc
        bcc _hv
_ar     jsr argmsg
        bcs _no
_hv        lda an
        sta mn
        lda an+1
        sta mn+1
        ora an
        beq _no
        jsr rec_get
        bcs _no
        jsr msg_open
        bcs _no
        lda #<TR_BASE
        sta $F7
        lda #>TR_BASE
        sta $F8
        lda #1
        sta hs
        lda #0
        sta ln
_rd     lda #120
        ldx #0
        jsr dos_read
        lda uci_resp_len
        beq _eof
        sta rc
        ldy #0
_cv     lda uci_resp,y
        cmp #10
        beq _nx
        ldx hs
        cpx #3
        bcs _nx                 ; (the text is full)
        cpx #2
        bcs _bd
        cmp #13                 ; the header: the first empty line ends it
        bne _h0
        cpx #1
        beq _h2
        ldx #1
        bne _hs
_h2     ldx #2
        bne _hs
_h0     ldx #0
_hs     stx hs
        jmp _nx
_bd     jsr ob_put
        cmp #13
        bne _nx
        inc ln
        lda ln
        cmp #ED_MAXNL
        bcc _nx
        lda #3
        sta hs
_nx     iny
        cpy rc
        bcc _cv
        lda $F8
        cmp #ED_TOP
        bcc _rd
        lda #3
        sta hs
        bne _rd
_eof    jsr dos_close
        lda ln                  ; (a last line without CR gets one)
        beq _e0
        ldy #0
        lda $F7
        bne _l1
        dec $F8
_l1     dec $F7
        lda ($F7),y
        inc $F7
        bne _l2
        inc $F8
_l2     cmp #13
        beq _e0
        lda #13
        jsr ob_put
        inc ln
_e0     lda $F7
        sec
        sbc #<TR_BASE
        sta tl
        lda $F8
        sbc #>TR_BASE
        sta tl+1
        ldx #0                  ; a clean state page
        txa
_z      sta ED_ST,x
        inx
        bne _z
        ldx cur
        lda ncols,x
        sec
        sbc #2
        cmp #77
        bcc _c
        lda #76
_c      sta e_cols
        lda #2
        sta e_fl                ; word wrap on
        lda #3
        sta e_pur
        lda ovl_op
        cmp #35
        bne _nv
        lda #2
        sta e_vt                ; (VOTE.OVL op 19 follows the save)
_nv        lda ln
        sta e_nl
        lda tl
        sta e_tl
        lda tl+1
        sta e_tl+1
        lda mn
        sta e_sub
        lda mn+1
        sta e_sub+1
        jsr p_stout
        lda tl
        ora tl+1
        beq _s
        jsr p_reu
        inc reu_off+1           ; the text is in the page after the state
        lda #<TR_BASE
        sta reu_c64
        lda #>TR_BASE
        sta reu_c64+1
        lda tl
        sta reu_len
        lda tl+1
        sta reu_len+1
        lda #RC_STASH
        jsr reu_do
_s      ldx cur
        lda #B_ED
        sta bstate,x
        clc
        rts
_no     sec
        rts

; ---- 33: the editor saved
ms3_save
        jsr sv7
        jsr p_stin
        jsr st_load
        lda e_sub
        sta mn
        lda e_sub+1
        sta mn+1
        jsr msg_open
        bcs _fail
        lda #<TR_BASE
        sta $F7
        lda #>TR_BASE
        sta $F8
        lda #1
        sta hs
_rd     lda #120
        ldx #0
        jsr dos_read
        lda uci_resp_len
        beq _eof
        sta rc
        ldy #0
_cv     lda uci_resp,y
        cmp #10
        beq _nx
        jsr ob_put
        cmp #13
        bne _h0
        ldx hs
        cpx #1
        beq _eof                ; (the empty line: the header is done)
        ldx #1
        bne _hs
_h0     ldx #0
_hs     stx hs
_nx     iny
        cpy rc
        bcc _cv
        bcs _rd
_eof    jsr dos_close
        lda $F7
        sec
        sbc #<TR_BASE
        sta wl
        lda $F8
        sbc #>TR_BASE
        sta wl+1
        lda e_tl
        ora e_tl+1
        beq _w0
        jsr p_reu
        inc reu_off+1
        lda $F7
        sta reu_c64
        lda $F8
        sta reu_c64+1
        lda e_tl
        sta reu_len
        lda e_tl+1
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        lda wl
        clc
        adc e_tl
        sta wl
        lda wl+1
        adc e_tl+1
        sta wl+1
_w0     jsr wr_out
        bcs _fail
        lda #<m_edited
        ldy #>m_edited
        bne _say
_fail   lda #<m_efail
        ldy #>m_efail
_say    pha
        jsr rs7
        pla
        jsr msg_named
        jsr p_flush
        lda e_vt
        cmp #2
        beq rn_ok               ; the topic was edited from the voting booth: its edit menu again
        jmp to_prompt

; wr_out: TR_BASE, wl bytes -> the file of message mn, made new. C=1: failed
wr_out  lda #DA_CREATE
        jsr msg_opn
        bcs _r
        lda #<TR_BASE
        sta wp
        lda #>TR_BASE
        sta wp+1
        jsr wr_seg
        php
        jsr dos_close
        plp
_r      rts
; wr_seg: wl bytes from wp to the open file. C=1: failed (the file stays open)
wr_seg  lda wl+1
        bne _full
        lda wl
        beq _wd
        cmp #200
        bcc _lo
_full   lda #200
_lo     sta wc
        tay
        lda wp
        ldx wp+1
        jsr wr_buf
        bcs _bad
        lda wp
        clc
        adc wc
        sta wp
        bcc _a2
        inc wp+1
_a2     lda wl
        sec
        sbc wc
        sta wl
        bcs wr_seg
        dec wl+1
        jmp wr_seg
_wd     clc
        rts
_bad    sec
        rts

; ---- 36: the topic of a voting message gets a new name (VOTE.OVL: e_sub is the name, the message is the one read last): the title of its index record and the Subj: line of its
; file are made new, then VOTE.OVL op 19 follows
ms3_ren jsr sv7
        jsr p_stin
        jsr st_load
        lda cm
        sta mn
        lda cm+1
        sta mn+1
        jsr rec_get
        bcs rn_fail
        ldx #20
        lda #0
_z      sta REC+41,x
        dex
        bpl _z
        ldx #0
_t      lda e_sub,x
        beq _p
        sta REC+41,x
        inx
        cpx #20
        bcc _t
_p      jsr rec_put
        jsr msg_open
        bcs rn_fail
        lda #<TR_BASE
        sta $F7
        lda #>TR_BASE
        sta $F8
_rd     lda #120
        ldx #0
        jsr dos_read
        lda uci_resp_len
        beq _eof
        sta rc
        ldy #0
_cv     lda uci_resp,y
        jsr ob_put
        iny
        cpy rc
        bcc _cv
        lda $F8
        cmp #ED_TOP
        bcc _rd
_eof    jsr dos_close
        lda #<TR_BASE           ; the Subj: line
        sta ZP_STR
        lda #>TR_BASE
        sta ZP_STR+1
_ln     lda ZP_STR
        cmp $F7
        lda ZP_STR+1
        sbc $F8
        bcs rn_fail             ; (past the end of the file)
        ldy #0
        lda (ZP_STR),y
        cmp #13
        beq rn_fail             ; (the blank line: no subject line in this file)
        cmp #'S'
        beq _fd                 ; (From, Date and To do not start with S)
_s2     lda (ZP_STR),y
        iny
        cmp #13
        bne _s2
        tya
        clc
        adc ZP_STR
        sta ZP_STR
        bcc _ln
        inc ZP_STR+1
        bne _ln
_fd     ldy #0
_e2     lda (ZP_STR),y
        iny
        cmp #13
        bne _e2
        tya
        clc
        adc ZP_STR
        sta tp
        lda ZP_STR+1
        adc #0
        sta tp+1
        lda ZP_STR              ; (the lengths first: opening the file uses ZP_STR and $F7)
        sec
        sbc #<TR_BASE
        sta wl
        lda ZP_STR+1
        sbc #>TR_BASE
        sta wl+1
        lda $F7
        sta te
        lda $F8
        sta te+1
        lda #DA_CREATE
        jsr msg_opn
        bcs rn_fail
        lda #<TR_BASE
        sta wp
        lda #>TR_BASE
        sta wp+1
        jsr wr_seg
        bcs _bad
        lda #<s_subj
        ldx #>s_subj
        ldy #6
        jsr wr_buf
        bcs _bad
        ldy #0
_l      lda e_sub,y
        beq _le
        iny
        bne _l
_le     lda #13                 ; the name and the end of the line
        sta e_sub,y
        iny
        lda #<e_sub
        ldx #>e_sub
        jsr wr_buf
        bcs _bad
        lda tp
        sta wp
        lda tp+1
        sta wp+1
        lda te
        sec
        sbc tp
        sta wl
        lda te+1
        sbc tp+1
        sta wl+1
        jsr wr_seg
_bad    php
        jsr dos_close
        plp
        bcs rn_fail
rn_ok   jsr rs7
        lda #OVL_VOTE
        sta ov_chain
        lda #19
        sta ov_chain+1
        clc
        rts
rn_fail jsr rs7
        lda #<m_efail
        ldy #>m_efail
        jsr msg_named
        jsr p_flush
        jmp to_prompt
tp      .word 0
te      .word 0
s_subj  .text "Subj: "

; ---- 34: M n BASE (BOARDS.MEN: entry BASE M, sysop): message n is copied into the base BASE as a new root (its Reply-To line is dropped), then MSGS2.OVL
; deletes it here (op 30)
ms3_move
        jsr sv7
        jsr st_load
        jsr argmsg
        bcs _nf
        lda an
        ora an+1
        beq _us
        ldx #0
_sk     lda cmd_arg,y
        cmp #' '
        bne _nm
        iny
        bne _sk
_nm     lda cmd_arg,y
        beq _nd
        cmp #' '
        beq _nd
        cmp #'a'
        bcc _up
        cmp #'{'
        bcs _up
        and #$DF
_up     sta TN,x
        inx
        iny
        cpx #16
        bcc _nm
_nd     lda #0
        sta TN,x
        cpx #0
        beq _us
        jsr ar_fn               ; (not the base it is in)
        ldy #0
_sm     lda (ZP_STR),y
        cmp TN,y
        bne _df
        iny
        cmp #0
        bne _sm
        beq _us
_df     lda #1                  ; the other base first: next_item reads its last root into REC, so the record of the message is read after it
        sta tgt
        jsr inf_get
        lda nx
        sta nn
        lda nx+1
        sta nn+1
        ora nn
        beq _mf
        jsr next_item           ; (the item number it gets there)
        dec tgt                 ; (the flag is 1 here: back to this base for the message itself)
        lda an
        sta mn
        lda an+1
        sta mn+1
        jsr rec_get
        bcs _nf
        lda REC
        and #3
        cmp #1
        bne _nf                 ; (it must be there and not deleted)
        jsr msg_open
        bcs _nf
        lda #<TR_BASE
        sta $F7
        lda #>TR_BASE
        sta $F8
        lda #1
        sta hs
_rd     lda #120
        ldx #0
        jsr dos_read
        lda uci_resp_len
        beq _eof
        sta rc
        ldy #0
_cv     lda uci_resp,y
        cmp #10
        beq _nx
        ldx hs
        cpx #2
        bcs _bd
        cpx #1
        bne _ob                 ; (the start of a header line: where it goes)
        ldx $F7
        stx lpp
        ldx $F8
        stx lpp+1
_ob     jsr ob_put
        cmp #13
        bne _h0
        ldx hs
        cpx #1
        beq _h2                 ; (the empty line: the header is done)
        jsr rt_chk
        lda #1
        sta hs
        bne _nx
_h2     lda #2
        sta hs
        bne _nx
_h0     lda #0
        sta hs
        beq _nx
_bd     jsr ob_put
_nx     iny
        cpy rc
        bcc _cv
        lda $F8
        cmp #$98                ; (the buffer ends at $99FF)
        bcc _rd
_eof    jsr dos_close
        lda $F7
        sec
        sbc #<TR_BASE
        sta wl
        lda $F8
        sbc #>TR_BASE
        sta wl+1
        inc tgt                 ; from here on the base is the other one
        lda #5                  ; the record: a root of its own
        sta REC
        lda nn
        sta REC+1
        lda nn+1
        sta REC+2
        ldx #4
        lda #0
_zr     sta REC,x
        inx
        cpx #10
        bcc _zr
        ldx #13
_z2     sta REC,x
        inx
        cpx #18
        bcc _z2
        lda rt
        sta REC+10
        lda rt+1
        sta REC+11
        lda it
        sta REC+3
        lda it+1
        sta REC+6
        lda nn
        sta mn
        lda nn+1
        sta mn+1
        lda mn
        sec
        sbc #1
        lda mn+1
        sbc #0
        lsr a
        jsr bshard
        jsr ensure
        bcs _mf
        jsr wr_out
        bcs _mf
        jsr rec_put
        jsr itm_put
        lda nn
        sta rn
        lda nn+1
        sta rn+1
        jsr inf_put
        dec tgt
        jsr rs7
        lda #<m_copied
        ldy #>m_copied
        jsr msg_ob
        lda #30
        sta ovl_op
        lda #OVL_MSGS4
        jmp ovl_call
_mf     lda #0
        sta tgt
        lda #<m_mfail
        ldy #>m_mfail
        bne _ms
_us     lda #<m_usage
        ldy #>m_usage
        bne _ms
_nf     lda #<m_nomsg
        ldy #>m_nomsg
_ms      pha
        jsr rs7
        pla
        jsr msg_ob
        clc
        rts

; rt_chk: the line that began at lpp is "Reply-To: ...": it is taken out ($F7 goes back to its start)
rt_chk  sty ry
        lda lpp
        sta ZP_STR
        lda lpp+1
        sta ZP_STR+1
        ldy #8
_c      lda (ZP_STR),y
        cmp s_rt,y
        bne _x
        dey
        bpl _c
        lda lpp
        sta $F7
        lda lpp+1
        sta $F8
_x      ldy ry
        rts
s_rt    .text "Reply-To:"
lpp     .word 0
ry      .byte 0
m_usage #named "BDUSAGE"
m_copied #named "BDCOPIED"
m_mfail #named "BDMFAIL"

; sv7 / rs7: the text pointer ($F7) is the core's: it comes back as it was
sv7     lda $F7
        sta s7
        lda $F8
        sta s7+1
        rts
rs7     lda s7
        sta $F7
        lda s7+1
        sta $F8
        rts
s7      .word 0
hs      .byte 0
ln      .byte 0
rc      .byte 0
tl      .word 0
wl      .word 0
wp      .word 0
wc      .byte 0
m_ed    #named "BDED"
m_edited #named "BDEDITED"
m_efail #named "BDEFAIL"
m_nomsg #named "RDNM"

MS3     = 1                     ; (this overlay does not save the state of a caller: mslib.asm leaves st_put out)
MS_BD  = 0
MS_PTR  = 0                     ; the parts of mslib.asm this overlay uses (the pointer, lnk_rep, argnum and argmsg)
MS_LNK  = 0
MS_ARG  = 1
MS5     = 0
MSG_DEF = SCR_MBD            ; the messages of this overlay are sections of the BOARDS module (system/boards/MODULE.TXT)
msg_flush = o_flush
        .include "mslib.asm"
        .include "msg.inc"
