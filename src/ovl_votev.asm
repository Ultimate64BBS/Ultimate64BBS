; ovl_votev.asm - VOTEV.OVL: a voting topic on the screen: Item, Topic, From and Date, then (op 1) the text of the message that frames it.
; The ops: 1 # (the menu of the base VOTING: "# 0 entry CR"): item n is read and shown, then VOTE.OVL (op 16) shows its choices; 2 and 3 are chained to by
; VOTE.OVL (its vt_topic, vt_results): only the heading of the message read last (cm) is shown, then VOTE.OVL goes on with the choices (op 16) or the
; results (op 17). The heading is made of the sections VOTIT, VOTI2, VOTI3 and VOTID of the BOARDS module, the lines in that order, not in the order of the file.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp vv_entry

        .include "msgmac.inc"

REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH            ; the text on its way to the caller (the record is read before anything is written)
ST_RUN  = 1
ST_DONE = 5

vv_entry
        jsr st_load
        lda ovl_op
        cmp #1
        beq vv_read
        jsr inf_get             ; 2, 3: the heading of the message read last
        bcs vv_chn
        jsr vv_gcm
        bcs vv_chn
        jsr vv_head
        jmp vv_chn
vv_read ldx cur
        lda n_fold,x
        cmp #2
        bcc vv_nm
        jsr inf_get
        bcs vv_nm
        jsr argmsg
        bcs vv_nm
        lda an
        ora an+1
        beq vv_nm
        lda an
        sta mn
        lda an+1
        sta mn+1
        jsr rec_get
        bcs vv_nm
        lda REC
        and #2
        bne vv_nm                 ; (a deleted one)
        jsr vv_head
        jsr vv_body
        lda mn
        sta cm
        lda mn+1
        sta cm+1
        jsr st_put
vv_chn  ldy #16                 ; VOTE.OVL goes on: op 16 the choices, op 17 the results
        lda ovl_op
        cmp #3
        bne _a
        iny
_a      lda #OVL_VOTE
        sta ov_chain
        sty ov_chain+1
        clc
        rts
vv_nm     lda #<m_none
        ldy #>m_none
        jsr msg_named
        jsr p_flush
        jmp to_prompt
vv_gcm  lda cm
        sta mn
        lda cm+1
        sta mn+1
        jmp rec_get

; vv_head: the record of mn is in REC: the line Item, then the lines Topic, From and Date of the file (a pass for each)
vv_head lda REC+3
        sta lit
        lda REC+6
        sta lit+1
        lda #<m_item
        ldy #>m_item
        jsr msg_named
        lda lit
        ldy lit+1
        jsr o_dec
        ldx #3
        jsr vv_one
        ldx #0
        jsr vv_one
        ldx #2
vv_one  stx hw
        jsr o_flush             ; (the output buffer is the page the lines of the file are read into: it is sent before and after each pass)
        jsr hdr
        jmp o_flush
lit     .word 0
hw      .byte 0
m_item  #named "VOTIT"
m_none  #named "VOTNOTOP"

; vv_body: the blank line, the text of the file through the MCI interpreter (the part of MSGS5.OVL's show_msg that follows the heading)
vv_body lda #<m_hb
        ldy #>m_hb
        jsr msg_named
        jsr msg_open            ; the file into the transient buffer (the sections above were read through it: now it is free), without its header lines
        bcs _x
        lda #<TR_BASE
        sta dp
        lda #>TR_BASE
        sta dp+1
_rd     lda #120
        ldx #0
        jsr dos_read            ; (the DOS routines use ZP_STR: dp is the place in the buffer)
        lda uci_resp_len
        beq _eof
        sta rc
        lda dp
        sta ZP_STR
        lda dp+1
        sta ZP_STR+1
        ldy #0
_cv     lda uci_resp,y
        cmp #10                 ; CR and LF swap places (13 eor 7 = 10): the text interpreter ends a line on LF and ignores CR, the board's files have CR only
        beq _fl
        cmp #13
        bne _st
_fl     eor #7
_st     sta (ZP_STR),y
        iny
        cpy rc
        bcc _cv
        lda dp
        clc
        adc rc
        sta dp
        bcc _nc
        inc dp+1
_nc     lda dp+1
        cmp #(>TR_BASE) + $20   ; (8 KB at most)
        bcc _rd
_eof    jsr dos_close
        lda dp
        sta ZP_STR
        lda dp+1
        sta ZP_STR+1
        ldy #0
        tya
        sta (ZP_STR),y
        lda #<TR_BASE           ; the text starts after the blank line that ends the header (CR CR)
        sta ms_lo
        lda #>TR_BASE
        sta ms_hi
        sta ZP_STR+1
        lda #<TR_BASE
        sta ZP_STR
        lda #0
        sta sk
_sk     ldy #0
        lda (ZP_STR),y
        beq _go
        cmp #13                 ; (the copy swapped CR and LF: a CR counts for nothing, two LF in a row end the header)
        beq _sn
        cmp #10
        bne _sc
        lda sk
        bne _se                 ; the second CR in a row: the header is over
        inc sk
        bne _sn
_sc     lda #0
        sta sk
_sn     inc ZP_STR
        bne _sk
        inc ZP_STR+1
        bne _sk
_se     inc ZP_STR
        bne _s3
        inc ZP_STR+1
_s3     lda ZP_STR
        sta ms_lo
        lda ZP_STR+1
        sta ms_hi
_go     lda dp                  ; the length of the text: its end minus its start (the MCI interpreter runs from ms_lo for ms_len bytes)
        sec
        sbc ms_lo
        sta ms_len_lo
        lda dp+1
        sbc ms_hi
        sta ms_len_hi
        ldx cur
        lda bstate,x
        sta want
        lda #0
        sta fromb
        sta raw
        jsr begin_screen
        jsr run_sync
        ldx cur
        lda #ST_DONE
        sta mc_state,x
        lda ms_lo               ; (the text pointer $F7 is ZP_SRC: nothing is left for the core to show)
        sta $F7
        lda ms_hi
        sta $F8
        rts
        rts
_x      rts

hdr     jsr msg_open
        bcs _r
        lda #120
        ldx #0
        jsr dos_read
        ldx #0
_cp     cpx uci_resp_len
        bcs _cd
        lda uci_resp,x
        sta HB,x
        inx
        bne _cp
_cd     lda #0
        sta HB,x
        jsr dos_close
        ldy #0
_ln     lda HB,y
        beq _r
        cmp #13                 ; a blank line: the header is over
        beq _r
        cmp #10                 ; (a line feed after the CR: files from outside)
        bne _k0
        iny
        bne _ln
_k0     ldx #3
_k      lda HB,y
        cmp hk1,x
        bne _nk
        lda HB+1,y
        cmp hk2,x
        beq _f
_nk     dex
        bpl _k
        bmi _sk
_f      cpx hw                  ; (only the line wanted in this pass)
        bne _sk
        sty hy
        txa
        asl a
        tax
        lda hs_t,x
        ldy hs_t+1,x
        jsr msg_named
        ldy hy
_v      lda HB,y                ; the value: behind the first colon and the space after it
        beq _r
        iny
        cmp #':'
        bne _v
        iny
_pv     lda HB,y
        beq _r
        cmp #13
        beq _sn
        jsr o_ch
        iny
        bne _pv
_sk     lda HB,y
        beq _r
        iny
        cmp #13
        bne _sk
        beq _ln                 ; (past the line: no more to skip)
_sn     iny
        jmp _ln
_r      rts
hk1     .text "FTDS"
hk2     .text "roau"
hy      .byte 0
HB      = PF_SCRATCH + 64
hs_t    .word m_hf, m_hf, m_hd, m_hs
sk      .byte 0
dp      .word 0
rc      .byte 0
m_hf    #named "VOTI3"
m_hd    #named "VOTID"
m_hs    #named "VOTI2"
m_hb    #named "VOTIB"

msg_flush = o_flush
MSG_DEF = SCR_MBD            ; the sections are in the BOARDS module (system/boards/MODULE.TXT)
MS3     = 0
MS_BD  = 0
MS_PTR  = 0
MS_LNK  = 0
MS_ARG  = 1
MS5     = 1
        .include "mslib.asm"
        .include "msg.inc"
