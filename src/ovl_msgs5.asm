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
        bcc _nb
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
_nb     lda #<m_nobase
        ldy #>m_nobase
ms5_say pha
        lda #13
        jsr o_ch
        pla
        jsr p_str
        lda #13
        jsr o_ch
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
rd_show jsr lbl_calc
        jsr show_msg
        lda mn
        sta cm
        lda mn+1
        sta cm+1
        jsr st_put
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
        jsr p_str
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
_pp     jsr p_str
        lda #13
        jsr o_ch
        jsr rd_ln
        jsr o_flush             ; (the record is read into the page the text is written in)
; rd_prompt: the state of the editor page is set for a key and the prompt is written
rd_prompt
        jsr rd_rec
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
_w      jsr p_str
        jmp p_flush
rd_ln   lda #13
        jmp o_ch
; rd_rec: the record of cm -> rv (the replies, 0 for a response), rm (the next message of the thread is there)
rd_rec  lda cm
        sta mn
        lda cm+1
        sta mn+1
        lda #0
        sta rv
        sta rv+1
        sta rm
        jsr rec_get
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
        beq rd_help
        and #$DF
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
rd_help lda #13
        jsr o_ch
        lda #<m_keys
        ldy #>m_keys
        jsr p_str
        jsr o_flush
        jmp rd_prompt
; ENTER: the next response (a deleted one is passed over); none: the item is done
rd_next lda cm
        sta mn
        lda cm+1
        sta mn+1
        jsr rec_get
        bcs rd_pass
_l      lda REC+7
        sta mn
        lda REC+8
        sta mn+1
        ora mn
        beq rd_pass
        jsr rec_get
        bcs rd_pass
        lda REC
        and #2
        bne _l
        jmp rd_show
rd_again
        lda cm
        sta mn
        lda cm+1
        sta mn+1
        jsr rec_get
        bcs rd_pass
        jmp rd_show
; L: the last response of the item
rd_last lda cm
        sta mn
        lda cm+1
        sta mn+1
        jsr rec_get
        bcs rd_pass
        lda REC+1
        sta mn
        lda REC+2
        sta mn+1
        jsr rec_get
        bcs rd_pass
        lda REC+13
        sta mn
        lda REC+14
        sta mn+1
        ora mn
        beq rd_prompt
        jsr rec_get
        bcs rd_prompt
        jmp rd_show
; P, Q: the reading is left
rd_pass lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr p_stout
        jsr rd_ln
        jsr p_flush
        jmp to_prompt
; R: a response to the message read last (as the command RES: MSGS2.OVL, the operand "CPR")
rd_resp lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr p_stout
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
        sta ov_chain
        lda #29
        sta ov_chain+1
        clc
        rts
s_cpr   .null "CPR"

; show_msg: the file of message mn, sent as it is read (Space stops it)
show_msg
        jsr msg_open
        bcs _x
        ldx cur
        lda #ST_RUN
        sta mc_state,x
        lda #0
        sta oi
        lda #13
        jsr o_ch
        jsr lbl_put
_rd     lda #120
        ldx #0
        jsr dos_read
        lda uci_resp_len
        beq _eof
        sta rc
        ldy #0
_cv     lda uci_resp,y
        jsr o_ch
        iny
        cpy rc
        bcc _cv
        jsr o_flush
        lda #15                 ; (sync_keys looks at the relay every 16th call)
        sta sy_cnt
        jsr sync_keys
        ldx cur
        lda mc_state,x
        cmp #ST_RUN
        beq _rd
_eof    jsr dos_close
        lda #13
        jsr o_ch
        jsr o_flush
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
        jmp p_str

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
        lda REC+1
        sta mn
        lda REC+2
        sta mn+1
        jsr rec_get
        bcs _rs
        lda REC+3
        sta lit
        lda REC+6
        sta lit+1
_w      lda REC+7
        sta mn
        lda REC+8
        sta mn+1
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
        jsr p_str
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
_n      lda #13
        jmp o_ch
lm      .word 0
lk      .byte 0
lit     .word 0
m_item  .null "Item "


rv      .word 0
rm      .byte 0
m_nobase .null "No such base."
m_nomsg .null "No such message."
m_nonew .null "No new messages."
m_end   .null "End of the thread."
m_there .null "There has been "
m_r1    .null " response."
m_rn    .null " responses."
m_more  .null "More responses. Respond, Pass, or ENTER to continue>"
m_endi  .null "End of item. Respond or Pass>"
m_keys  .null "Again, Last, Pass, Quit, Respond, ENTER for the next response.",13
rc      .byte 0

        .include "mslib.asm"
