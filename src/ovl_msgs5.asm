; ovl_msgs5.asm - MSGS5.OVL: reading in a base, the C-Net way (R n, R n/k, R, N). BOARDS.MEN: entry CR / CN; CC.OVL chains here (ovl_op 40).
; The item is shown (a line "Item n" or "Item n/k", the message, "There has been n responses." after a first post) and a key is asked for (the line editor's
; mode 3: the next key comes back here as ovl_op 41, e_step), as C-Net's "More responses. Respond, Pass, or ENTER to continue>":
;   ENTER the next response   P, Q pass (leave)   R respond   A read the message again   L the last response   ? the list of keys
; The message read last (cm, in the state of the node) is where the reading is; nothing else is kept.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ms5_entry

        .include "msgmac.inc"

REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH            ; the text on its way to the caller (the record is read before anything is written)
ST_RUN  = 1
ST_DONE = 5

ms5_entry
        lda ovl_op
        cmp #41
        bne ms5_start
        jmp ms5_key

; ---- 40: R / N typed: which message?
ms5_start
        jsr st_load
        ldx cur
        lda n_fold,x
        cmp #2
        bcc _ni
        jsr inf_get
        bcs _nb
        lda cmd_opp
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #1
        lda (ZP_STR),y
        cmp #'N'
        beq rd_new
        jsr argmsg
        bcs _nm
        lda an
        ora an+1
        bne _g
        lda cmd_arg             ; (something typed that is no message number: R 0, R x)
        bne _nm
        lda cm
        ora cm+1
        beq _first
        lda cm
        sta mn
        lda cm+1
        sta mn+1
        jsr rec_get
        bcs _nm
        lda REC+7
        sta an
        lda REC+8
        sta an+1
        ora an
        bne _g
        lda #<m_end
        ldy #>m_end
        bne ms5_say
_first  lda rt                  ; nothing read yet: the newest item
        sta an
        lda rt+1
        sta an+1
_g      lda an
        sta mn
        lda an+1
        sta mn+1
        jsr rec_get
        bcs _nm
        lda REC
        and #2
        beq rd_show
_nm     lda #<m_nomsg
        ldy #>m_nomsg
        bne ms5_say
_ni     lda #<m_notin
        ldy #>m_notin
        bne ms5_say
_nb     lda #<m_nobase
        ldy #>m_nobase
ms5_say jsr msg_named           ; (a section of the BOARDS module: RDNM, RDNN, RDEN)
        jsr p_flush
        jmp to_prompt

; N: the next message above the pointer
rd_new  jsr ptr_get
        lda pt
        sta mn
        lda pt+1
        sta mn+1
_n      inc mn
        bne _a
        inc mn+1
_a      lda mn+1
        cmp nx+1
        bcc _t
        bne _none
        lda mn
        cmp nx
        bcs _none
_t      jsr rec_get
        bcs _n
        lda REC
        and #2
        bne _n
        jmp rd_show
_none   lda #<m_nonew
        ldy #>m_nonew
        bne ms5_say

; rd_show: message mn (its record is in REC) goes to the caller, it is the one read last, the pointer moves up, the key is asked for
rd_show lda lsk
        bne _sk                 ; (ENTER: the label is known, lbl_calc would walk the whole thread again)
        jsr lbl_calc
_sk     jsr show_msg
        lda mn
        sta cm
        lda mn+1
        sta cm+1
        jsr st_put
        jsr lk_sv
        jsr ptr_get
        lda pt
        cmp mn
        lda pt+1
        sbc mn+1
        bcs _r
        jsr ptr_put
_r      jsr rd_rec              ; the record of cm again; rv = its replies when it is a root, rm = 1 when a response follows
        lda rv
        ora rv+1
        beq rd_prompt
        lda #<m_there
        ldy #>m_there
        jsr msg_named
        lda rv
        ldy rv+1
        jsr o_dec
        lda rv+1
        bne _pl
        lda rv
        cmp #1
        bne _pl
        lda #<m_r1
        ldy #>m_r1
        bne _pp
_pl     lda #<m_rn
        ldy #>m_rn
_pp     jsr msg_named
; rd_prompt: the state of the editor page is set for a key and the prompt is written
rd_prompt
        jsr rd_rec
        lda PTH+5               ; (PROF/NEWS/...: the news has no responses, no key is asked: the reading is over)
        cmp #'N'
        bne _np
        jmp rd_pass
_np
        ldx #0
        txa
_z      sta ED_ST,x
        inx
        bne _z
        lda #3
        sta e_mode
        lda #41
        sta e_step
        lda #OVL_MSGS5
        sta e_ovl
        lda #40
        sta e_cols
        ldx cur
        lda #B_ED
        sta bstate,x
        jsr p_stout
        lda rm
        bne _mo
        lda #<m_endi
        ldy #>m_endi
        bne _w
_mo     lda #<m_more
        ldy #>m_more
_w      jsr msg_named
        jmp p_flush
; rd_gcm: the record of cm -> REC. lk_ld, lk_sv: the label of the message read last (lk, lit) is kept in the state of the node, after cm
rd_gcm  lda cm
        sta mn
        lda cm+1
        sta mn+1
        jmp rec_get
lk_ld   jsr st_ptr              ; (lk, lit, lit+1 are three bytes in a row: rg_pw + 4 ...)
        ldy #0
_l      lda rg_pw+4,x
        sta lk,y
        inx
        iny
        cpy #3
        bne _l
        rts
lk_sv   jsr st_ptr
        ldy #0
_l      lda lk,y
        sta rg_pw+4,x
        inx
        iny
        cpy #3
        bne _l
        rts
lsk     .byte 0
; rd_rec: the record of cm -> rv (the replies, 0 for a response), rm (the next message of the thread is there)
rd_rec  lda #0
        sta rv
        sta rv+1
        sta rm
        jsr rd_gcm
        bcs _r
        lda REC+7
        ora REC+8
        sta rm
        lda REC+1
        cmp mn
        bne _r
        lda REC+2
        cmp mn+1
        bne _r
        lda REC+16
        sta rv
        lda REC+17
        sta rv+1
_r      rts

; ---- 41: a key
ms5_key jsr p_stin
        jsr st_load
        lda lc
        cmp #13
        beq rd_next
        cmp #'?'
        bne _nq
        lda #'H'                ; (? is the help, like H)
_nq     and #$DF
        sta m_keys+3            ; the key is said as its word: the section RK<key> (RKA Again, RKL Last, RKP Pass, RKQ Quit, RKR Respond, RKH the help; a section name is letters and digits), none for any other
        pha
        lda #<m_keys
        ldy #>m_keys
        jsr msg_named
        pla
        cmp #'H'
        beq rd_prompt
        cmp #'P'
        beq rd_pass
        cmp #'Q'
        beq rd_pass
        cmp #'R'
        beq rd_resp
        cmp #'A'
        beq rd_again
        cmp #'L'
        beq rd_last
        clc                     ; (any other key, a line feed after the CR too: nothing happens, the prompt stays)
        rts
; ENTER: the next response (a deleted one is passed over); none: the item is done
rd_next jsr lk_ld
        jsr rd_gcm
        bcs rd_pass
_l      ldx #7
      jsr ld_mn
        ora mn
        beq rd_pass
        inc lk                  ; (one link down the chain: the label of the next one is lk + 1)
        jsr rec_get
        bcs rd_pass
        lda REC
        and #2
        bne _l
        inc lsk
        jmp rd_show
rd_again
        jsr rd_gcm
        bcs rd_pass
        jmp rd_show
; L: the last response of the item
rd_last jsr rd_gcm
        bcs rd_pass
        ldx #1
        jsr ld_mn
        jsr rec_get
        bcs rd_pass
        ldx #13
        jsr ld_mn
        ora mn
        beq rd_prompt
        jsr rec_get
        bcs rd_prompt
        jmp rd_show
ld_mn   lda REC,x               ; (mn = the word of the record REC at offset X; A = its high byte)
        sta mn
        lda REC+1,x
        sta mn+1
        rts
rd_clr  lda #0                  ; (the editor page is left)
        sta e_mode
        sta e_ovl
        sta e_len
        jmp p_stout
; P, Q: the reading is left
rd_pass jsr rd_clr
        lda #13
        jsr o_ch
        jsr p_flush
        jmp to_prompt
; R: a response to the message read last (as the command RES: MSGS2.OVL, the operand "CPR")
rd_resp jsr rd_clr
        ldx #3
_c      lda s_cpr,x
        sta TN,x
        dex
        bpl _c
        lda #<TN
        sta cmd_opp
        lda #>TN
        sta cmd_opp+1
        lda #OVL_MSGS2
        ldy #29
rd_chn  sta ov_chain
        sty ov_chain+1
        clc
        rts
s_cpr   .null "CPR"

; show_msg: message mn goes to the caller in the colours of the palette: the label "Item n", the lines From, Date and Subj (from the index record, whose bytes are
; copied first: the text on its way out is written over the record), then the text of the file through the MCI interpreter (so the codes in it work)
show_msg
        lda lsk
        beq _g
        lda #0                  ; (ENTER: the record of mn is in REC still)
        sta lsk
        lda #'N'                ; (the key was not echoed: the section RKN, a line break, so that the item starts after a blank line; not o_ch: its buffer is the record REC)
        sta m_keys+3
        lda #<m_keys
        ldy #>m_keys
        jsr msg_named
        jmp _h
_g      jsr rec_get
        bcs _x
_h      jsr lbl_put
        jsr hdr                 ; (From, To, On and Subject, as the message file has them)
        lda #<m_hb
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
        lda #<m_he
        ldy #>m_he
        jsr msg_named
        ldx cur
        lda #ST_DONE
        sta mc_state,x
        lda ms_lo               ; (the text pointer $F7 is ZP_SRC: nothing is left for the core to show)
        sta $F7
        lda ms_hi
        sta $F8
        rts
_x      lda #<m_nomsg
        ldy #>m_nomsg
        jmp msg_named
; pr_fld: A = where in hb, X = how many characters at most: up to the first zero, control characters left out
; hdr: the header lines of the file of message mn (From:, To:, Date:, Subj:) as From, To, On and Subject; no To: line when the post has none, no subject for a
; response. The lines are copied to HB first: saying a section (msg_named) reads through the buffers the file's answer is in.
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
_f      cpx #3                  ; (a response has no subject line)
        bne _pf
        lda lk
        bne _sk
_pf     sty hy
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
_sn     iny
        jmp _ln
_r      rts
hk1     .text "FTDS"
hk2     .text "roau"
hy      .byte 0
HB      = PF_SCRATCH + 64       ; (the file's name and folder are not needed any more: 192 bytes)
hs_t    .word m_hf, m_ht, m_hd, m_hs
sk      .byte 0
dp      .word 0
pfn     .byte 0
m_hf    #named "RDF"
m_ht    #named "RDTO"
m_hd    #named "RDD"
m_hs    #named "RDJ"
m_hb    #named "RDB"
m_he    #named "RDX"

; lbl_calc: the line before a message is "Item n" (a root) or "Item n/k" (the k-th response): lit = n, lk = k (0 for a root). The record of mn is in REC; mn
; stays. (It is done before the file is opened: the printing uses the scratch page the records are read into.)
lbl_calc
        lda #0
        sta lk
        lda REC+3
        sta lit
        lda REC+6
        sta lit+1
        lda REC+1
        cmp mn
        bne _re
        lda REC+2
        cmp mn+1
        beq _x                  ; (a root)
_re     lda mn
        sta lm
        lda mn+1
        sta lm+1
        ldx #1
        jsr ld_mn
        jsr rec_get
        bcs _rs
        lda REC+3
        sta lit
        lda REC+6
        sta lit+1
_w      ldx #7
      jsr ld_mn
        ora mn
        beq _rs
        inc lk
        lda mn
        cmp lm
        bne _g
        lda mn+1
        cmp lm+1
        beq _rs
_g      jsr rec_get
        bcc _w
_rs     lda lm
        sta mn
        lda lm+1
        sta mn+1
_x      rts
; lbl_put: the line to the caller
lbl_put lda #<m_item
        ldy #>m_item
        jsr msg_named
        lda lit
        ldy lit+1
        jsr o_dec
        lda lk
        beq _n
        lda #'/'
        jsr o_ch
        lda lk
        ldy #0
        jsr o_dec
_n      rts                     ; (the section RDF that follows starts a new line)
lm      .word 0
lk      .byte 0
lit     .word 0
m_item  #named "RDI"


rv      .word 0
rm      .byte 0
m_nobase #named "BDNOBASE"
m_notin #named "BDNOTIN"
m_nomsg #named "RDNM"
m_nonew #named "RDNN"
m_end   #named "RDEN"
m_there #named "RDT"
m_r1    #named "RDU1"
m_rn    #named "RDUN"
m_more  #named "RDM"
m_endi  #named "RDE"
m_keys  .byte 1
        .text "RKH", 0
rc      .byte 0

msg_flush = o_flush
MSG_DEF = SCR_MBD            ; the sections are in the BOARDS module (system/boards/MODULE.TXT)
MS3     = 0
MS_BD  = 0
MS_PTR  = 1                     ; the parts of mslib.asm this overlay uses (the pointer, lnk_rep, argnum and argmsg)
MS_LNK  = 0
MS_ARG  = 1
MS5     = 1                     ; (mslib.asm leaves out the list texts this overlay does not use)
        .include "mslib.asm"
        .include "msg.inc"
