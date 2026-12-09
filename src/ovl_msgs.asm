; ovl_msgs.asm - MSGS.OVL: the message bases, read side (docs/message-bases-plan.md, "Scale design").
;
; A base is an entry `ITEM 0 base NAME title` of a list in the BOARDS area (AREALST.OVL enters it like a folder: n_fold = 2). AREALST op 24 hands
; over here (ovl_op 28) whenever the caller is in a base: with ms_req = 0 the list of the threads (the roots, newest first, ten to a page: `L`
; again goes on), with ms_req = 1 one of the commands `entry BASE R`, `BASE N`, `BASE T` (the letter after the entry name in cmd_opp).
;
; Nothing is held in memory in proportion to the number of messages: every command seeks in the files and reads what it shows.
;   PROF/DATA/BASES/<NAME>/BASE.INF       "NNNNN RRRRR": the number the next message gets, the newest root (hex)
;   PROF/DATA/BASES/<NAME>/<hex2>/IDX     512 records of 64 bytes (message n is record (n - 1) mod 512 of shard (n - 1) / 512)
;   PROF/DATA/BASES/<NAME>/<hex2>/M<5 hex>.TXT   the message (From:, Date:, Subj:, a blank line, the text, CR after every line)
;   PROF/DATA/USERS/<acct>/<NAME>.PTR     the last message this caller read (5 hex digits)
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
        jsr inf_get
        bcc _ok
        lda #<m_nobase
        ldy #>m_nobase
_m      jsr ob_msg
        clc
        rts
_ok     lda m_rq
        beq ms_list
        jsr sub_letter
        cmp #'R'
        beq ms_read
        cmp #'N'
        beq ms_new
        cmp #'T'
        beq ms_thread
        ; (not a command: the list)

; ---- the list of the threads
ms_list lda rt                  ; (an empty base has no header)
        ora rt+1
        bne _h
        lda #<m_none
        ldy #>m_none
        jsr ob_msg
        jmp st_put
_h      lda #<AL_H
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
        jsr rec_get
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
_end    lda ln
        bne _ok
        lda #<m_none
        ldy #>m_none
        jsr ob_msg
_ok     jmp st_put

; ---- T [n]: the thread of the message read last (or of n): the chain from the root, twelve to a page
ms_thread
        jsr argnum
        lda an
        ora an+1
        bne _go
        lda cm
        ora cm+1
        bne _m
        lda #<m_first
        ldy #>m_first
        jmp ob_msg
_m      lda cm
        sta mn
        lda cm+1
        sta mn+1
        jsr rec_get
        bcs _go
        lda REC+1               ; its root
        ora REC+2
        beq _go                 ; (it is a root itself)
        lda REC+1
        sta an
        lda REC+2
        sta an+1
_go     lda an
        sta mn
        lda an+1
        sta mn+1
        ora mn
        beq _no
        lda #<AL_H
        ldy #>AL_H
        jsr ob_str
        lda #0
        sta ln
_t      jsr rec_get
        bcs _no
        lda REC
        and #2
        bne _sk
        jsr emit_line
        inc ln
_sk     lda REC+7
        sta mn
        lda REC+8
        sta mn+1
        ora mn
        beq _end
        lda ln
        cmp #12
        bcc _t
_more   lda #<m_more
        ldy #>m_more
        jsr ob_str
        lda mn
        ldy mn+1
        jsr ob_dec
        lda #<AL_3
        ldy #>AL_3
        jsr ob_str
_end    rts
_no     lda #<m_nomsg
        ldy #>m_nomsg
        jmp ob_msg

; ---- R [n]: read message n, or the next one of the thread
ms_read jsr argnum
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
        jmp ob_msg
_first  lda rt                  ; nothing read yet: the newest thread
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
        beq do_read
_nm     lda #<m_nomsg
        ldy #>m_nomsg
        jmp ob_msg

; ---- N: the next message above the pointer
ms_new  jsr ptr_get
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
        jmp do_read
_none   lda #<m_nonew
        ldy #>m_nonew
        jmp ob_msg

; do_read: message mn (its record is in REC) goes to the caller, then it is the one read last and the pointer moves up
do_read jsr show_msg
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
        jmp ptr_put
_r      rts

; show_msg: the file of message mn, sent as it is read (Space stops it)
show_msg
        lda mn
        sec
        sbc #1
        lda mn+1
        sbc #0
        lsr a
        jsr bshard
        lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcs _x
        jsr mname
        lda #DA_READ
        ldx #<NMB
        ldy #>NMB
        jsr dos_open
        bcs _x
        ldx cur
        lda #ST_RUN
        sta mc_state,x
        lda #0
        sta oi
        lda #13
        jsr o_ch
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
        jmp ob_msg

; ---- the lines of the list
; emit_line: message mn (REC): the number, the subject, (+replies), and on 80 columns the author and the date
emit_line
        lda #<AL_1
        ldy #>AL_1
        jsr ob_str
        lda mn
        ldy mn+1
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
_e      lda REC+16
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
; argnum: the number typed after the command (cmd_arg) -> an (0: none)
argnum  lda #0
        sta an
        sta an+1
        ldy #0
_d      lda cmd_arg,y
        sec
        sbc #'0'
        cmp #10
        bcs _e
        pha
        asl an
        rol an+1
        lda an
        sta t0
        lda an+1
        sta t1
        asl an
        rol an+1
        asl an
        rol an+1
        clc
        lda an
        adc t0
        sta an
        lda an+1
        adc t1
        sta an+1
        pla
        clc
        adc an
        sta an
        bcc _i
        inc an+1
_i      iny
        bne _d
_e      rts


        .include "mslib.asm"

m_nobase .null "No such base."
m_none  .null "There are no messages."
m_nomsg .null "No such message."
m_nonew .null "No new messages."
m_end   .null "End of the thread."
m_first .null "Read a message first (R n), or T n."
m_rep   .null " (+"
m_more  .null "More: T "

m_rq    .byte 0
an      .word 0
ln      .byte 0
rc      .byte 0
