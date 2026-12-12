; ovl_msgs.asm - MSGS.OVL: the message bases, read side (docs/message-bases-plan.md, "Scale design").
;
; A base is an entry `ITEM 0 base NAME title` of a list in the BOARDS area (AREALST.OVL enters it like a folder: n_fold = 2). AREALST op 24 hands
; over here (ovl_op 28) whenever the caller is in a base: with ms_req = 0 the list of the threads (the roots, newest first, ten to a page: `L`
; again goes on), with ms_req = 1 one of the commands `entry BASE R`, `BASE N`, `BASE T` (the letter after the entry name in cmd_opp).
;
; Nothing is held in memory in proportion to the number of messages: every command seeks in the files and reads what it shows.
;   PROF/<NAME>/BASE.INF       "NNNNN RRRRR": the number the next message gets, the newest root (hex)
;   PROF/<NAME>/<hex2>/IDX     512 records of 64 bytes (message n is record (n - 1) mod 512 of shard (n - 1) / 512)
;   PROF/<NAME>/<hex2>/M<5 hex>.TXT   the message (From:, Date:, Subj:, a blank line, the text, CR after every line)
;   PROF/USERS/<acct>/<NAME>.PTR     the last message this caller read (5 hex digits)
; The index record: 0 flags (1 there, 2 deleted, 4 root), 1-3 root, 4-6 parent, 7-9 next in the thread, 10-12 previous root, 13-15 last reply,
; 16-17 replies (roots), 18-29 from, 30-40 date, 41-62 subject (zero ended). Numbers are 16 bit here (65,535 to a base); the third byte is spare.
; The state of the caller in the base is in rg_pw of the node (AREALST clears it when the base is entered): +0 the next root of the list (0 =
; the newest), +2 the message read last.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ms_entry

REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH            ; the text on its way to the caller (while a message is streamed)
ST_RUN  = 1
ST_DONE = 5

ms_entry
        lda ms_req
        sta m_rq
        lda #0
        sta ms_req
        jsr st_load
        lda m_rq
        beq _go
        jsr sub_letter
        cmp #'Z'
        bne _go
        lda #OVL_MSGS4          ; RB: MSGS4.OVL
        jmp ovl_call
_go     jsr inf_get
        bcc _ok
        lda #<m_nobase
        ldy #>m_nobase
        jsr msg_ob
        clc
        rts
_ok     lda m_rq
        beq ms_list
        ; (L, S: the list)

; ---- the list of the threads
ms_list lda #0
        sta lg_op
        lda rt                  ; (an empty base has no header)
        ora rt+1
        bne _h
        lda #<m_none
        ldy #>m_none
        jsr ob_mf
        jmp st_put
_h      jsr ms_hw
        lda #<AL_H
        ldy #>AL_H
        jsr ob_str
        lda cs
        ora cs+1
        bne _c
        lda rt                  ; (from the newest)
        sta cs
        lda rt+1
        sta cs+1
_c      lda #0
        sta ln
_l      lda ln
        cmp #10
        bcs _end
        lda cs
        ora cs+1
        beq _end
        lda cs
        sta mn
        lda cs+1
        sta mn+1
        jsr lst_get
        bcs _end
        lda REC+10              ; the next one down the chain
        sta cs
        lda REC+11
        sta cs+1
        lda REC
        and #2
        bne _l                  ; (deleted)
        jsr emit_line
        inc ln
        jmp _l
_end    jsr lst_close
        lda ln
        bne _ok
        lda #<m_none
        ldy #>m_none
        jsr ob_mf
_ok     jmp st_put

; lst_get: like rec_get, but the IDX file of the shard stays open while the next records come from the same shard (one open for the page, not one for each record)
lst_get lda mn
        ora mn+1
        beq _f
        lda mn
        sec
        sbc #1
        sta t0
        lda mn+1
        sbc #0
        sta t1
        lsr a
        ldx lg_op
        beq _new
        cmp lg_sh
        bne _new
        jsr rec_seek
        jmp _rd
_new    pha
        jsr lst_close
        pla
        sta lg_sh
        lda #DA_READ
        jsr rec_open
        bcs _f
        lda #1
        sta lg_op
_rd     lda #64
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #64
        bcc _f
        ldx #63
_cp     lda uci_resp,x
        sta REC,x
        dex
        bpl _cp
        lda REC
        beq _f
        clc
        rts
_f      sec
        rts
; lst_close: close the IDX file the page was reading
lst_close
        lda lg_op
        beq _x
        lda #0
        sta lg_op
        jmp dos_close
_x      rts
lg_op   .byte 0
lg_sh   .byte 0
; ms_hw: the header bar is as wide as the terminal (the same as as_hw in AREALST.OVL): the tab in AL_H (^Q.39}) gets the columns less one
ms_hw   ldy #0
_f      lda AL_H,y
        beq _x
        cmp #'.'
        bne _n
        lda AL_H+3,y
        cmp #'}'
        beq _d
_n      iny
        bne _f
_x      rts
_d      ldx cur
        lda ncols,x
        sec
        sbc #1
        cmp #100
        bcs _x
        ldx #'0'-1
_t      inx
        sec
        sbc #10
        bcs _t
        adc #'0'+10
        sta AL_H+2,y
        txa
        sta AL_H+1,y
        rts
; ---- the lines of the list
; emit_line: message mn (REC): the number, the subject, (+replies), and on 80 columns the author and the date
emit_line
        lda #<AL_1
        ldy #>AL_1
        jsr ob_str
        lda REC+3               ; (the item number)
        ldy REC+6
        jsr ob_dec
        lda #<AL_2
        ldy #>AL_2
        jsr ob_str
        ldx #0
_s      lda REC+41,x
        beq _e
        jsr ob_put
        inx
        cpx #22
        bcc _s
_e      lda REC+53              ; a file: the size (digits at the subject's byte 13, the byte before is the end of the name)
        bne _nz
        lda REC+54
        cmp #'0'
        bcc _nz
        cmp #'9'+1
        bcs _nz
        lda #22
        jsr ob_tab
        ldx #0
_sz     lda REC+54,x
        beq _nz
        jsr ob_put
        inx
        cpx #9
        bcc _sz
_nz     lda REC+16
        ora REC+17
        beq _nr
        lda #<m_rep
        ldy #>m_rep
        jsr ob_str
        lda REC+16
        ldy REC+17
        jsr ob_dec
        lda #')'
        jsr ob_put
_nr     ldx cur
        lda ncols,x
        cmp #60
        bcc _nw
        lda #34
        jsr ob_tab
        ldx #18
_f      lda REC,x
        beq _fd
        jsr ob_put
        inx
        cpx #30
        bcc _f
_fd     lda #48
        jsr ob_tab
        ldx #30
_d      lda REC,x
        beq _nw
        jsr ob_put
        inx
        cpx #41
        bcc _d
_nw     lda #<AL_3
        ldy #>AL_3
        jmp ob_str

; ob_tab: A = a column: the tab command
ob_tab  pha
        lda #$11
        jsr ob_put
        lda #'.'
        jsr ob_put
        pla
        ldx #'0'
_t      cmp #10
        bcc _u
        sbc #10
        inx
        bne _t
_u      pha
        txa
        jsr ob_put
        pla
        ora #'0'
        jsr ob_put
        lda #'}'
        jmp ob_put
; ---- arguments
; sub_letter: the letter after the entry name in cmd_opp (BASE R): A = it, capital
sub_letter
        lda cmd_opp
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #0
_a      lda (ZP_STR),y
        beq _n
        iny
        cmp #' '
        bne _a
_b      lda (ZP_STR),y
        cmp #' '
        bne _c
        iny
        bne _b
_c      and #$DF
        rts
_n      lda #0
        rts


MS3     = 0
MS_PTR  = 0                     ; the parts of mslib.asm this overlay uses (the pointer, lnk_rep, argnum and argmsg)
MS_LNK  = 0
MS_ARG  = 1
MS5     = 0
MSG_DEF = SCR_MBD            ; the messages of this overlay are sections of the BOARDS module (system/boards/MODULE.TXT)
msg_flush = o_flush
        .include "mslib.asm"
        .include "msg.inc"

; the four texts come twice, 16 bytes each: the second set (+64) is shown in a file base (the folder of the base is PROF/UDBOARDS/...): sections of the BOARDS and the UDBOARDS module
m_none  #named "BDNONE"
        .fill 16-(*-m_none), 0
m_nomsg #named "RDNM"
        .fill 16-(*-m_nomsg), 0
m_deld  #named "BDDELD"
        .fill 16-(*-m_deld), 0
m_rest  #named "BDREST"
        .fill 16-(*-m_rest), 0
m_nonef #named "UDNONE"
        .fill 16-(*-m_nonef), 0
m_nomsgf #named "UDNOMSG"
        .fill 16-(*-m_nomsgf), 0
m_deldf #named "UDDELD"
        .fill 16-(*-m_deldf), 0
m_restf #named "UDREST"
        .fill 16-(*-m_restf), 0
        .include "msgmac.inc"
m_nobase #named "BDNOBASE"
; ob_mf: A/Y = one of the four texts: the file version in a file base
ob_mf   pha                     ; (the file version in a file base: its sections are in the UDBOARDS module)
        lda #SCR_MBD
        sta msg_which
        pla
        ldx PTH+6             ; (PROF/UDBOARDS/...)
        cpx #'D'
        bne _n
        clc
        adc #64
        bcc _f
        iny
_f      ldx #SCR_MUD
        stx msg_which
_n      jsr msg_ob
        lda #SCR_MBD
        sta msg_which
        rts
m_rep   .null " (+"

m_rq    .byte 0
ln      .byte 0
rc      .byte 0
