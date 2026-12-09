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

; o_ch: A = a character of the text -> OUT, as this terminal wants it (CR LF, or CR; letters swapped for PETSCII)
o_ch    sty oy
        cmp #10
        beq _x
        ldx cur
        ldy nterm,x
        cmp #13
        bne _c
        ldx oi
        sta OUT,x
        inx
        cpy #TERM_PET
        beq _s
        lda #10
        sta OUT,x
        inx
_s      stx oi
        jmp _x
_c      cpy #TERM_PET
        bne _p
        cmp #'A'
        bcc _p
        cmp #'Z'+1
        bcs _lo
        adc #$80
        bne _p
_lo     cmp #'a'
        bcc _p
        cmp #'z'+1
        bcs _p
        sbc #$1F
_p      ldx oi
        sta OUT,x
        inc oi
_x      ldy oy
        rts
o_flush lda oi
        beq _r
        pha
        lda #<OUT
        sta ZP_SRC
        lda #>OUT
        sta ZP_SRC+1
        ldx cur
        pla
        jsr node_write
        lda #0
        sta oi
_r      rts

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

; ---- the text to ($F7), as the list of an area appends it
ob_put  sty oy
        ldy #0
        sta ($F7),y
        inc $F7
        bne _r
        inc $F8
_r      ldy oy
        rts
ob_str  sta ZP_STR
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _d
        jsr ob_put
        iny
        bne _l
_d      rts
; ob_msg: AY = a text on a line of its own
ob_msg  pha
        tya
        pha
        lda #<AL_3
        ldy #>AL_3
        jsr ob_str
        pla
        tay
        pla
        jsr ob_str
        lda #<AL_3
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
; ob_dec: AY = a number, in decimal without leading zeros
ob_dec  sta dv
        sty dv+1
        lda #0
        sta dz
        tax
_p      lda #0
        sta dc
_s      lda dv
        sec
        sbc pw_lo,x
        sta dt
        lda dv+1
        sbc pw_hi,x
        bcc _o
        sta dv+1
        lda dt
        sta dv
        inc dc
        bne _s
_o      lda dc
        bne _w
        ldy dz
        bne _w
        cpx #4
        bne _n
_w      ora #'0'
        jsr ob_put
        inc dz
_n      inx
        cpx #5
        bcc _p
        rts
pw_lo   .byte <10000, <1000, <100, <10, <1
pw_hi   .byte >10000, >1000, >100, >10, >1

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

; ---- the state of the caller (rg_pw of the node)
st_ptr  lda cur
        asl a
        asl a
        asl a
        asl a
        clc
        adc cur
        tax
        rts
st_load jsr st_ptr
        lda rg_pw,x
        sta cs
        lda rg_pw+1,x
        sta cs+1
        lda rg_pw+2,x
        sta cm
        lda rg_pw+3,x
        sta cm+1
        rts
st_put  jsr st_ptr
        lda cs
        sta rg_pw,x
        lda cs+1
        sta rg_pw+1,x
        lda cm
        sta rg_pw+2,x
        lda cm+1
        sta rg_pw+3,x
        rts

; ---- paths and names
; bdir: PTH = PROF/DATA/BASES/<the name of the base>, pl = its length
bdir    jsr ar_fn
        ldx #0
_a      lda s_bases,x
        beq _n
        sta PTH,x
        inx
        bne _a
_n      ldy #0
_b      lda (ZP_STR),y
        beq _e
        sta PTH,x
        inx
        iny
        bne _b
_e      lda #0
        sta PTH,x
        stx pl
        rts
; bshard: A = a shard number: PTH = the folder of that shard
bshard  pha
        jsr bdir
        ldx pl
        lda #'/'
        sta PTH,x
        inx
        pla
        pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta PTH,x
        inx
        pla
        and #15
        jsr hexd
        sta PTH,x
        inx
        lda #0
        sta PTH,x
        rts
hexd    ora #'0'
        cmp #'9'+1
        bcc _r
        adc #6
_r      rts
; mname: NMB = M<mn as 5 hex digits>.TXT
mname   lda #'M'
        sta NMB
        lda #'0'
        sta NMB+1
        lda mn+1
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta NMB+2
        lda mn+1
        and #15
        jsr hexd
        sta NMB+3
        lda mn
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta NMB+4
        lda mn
        and #15
        jsr hexd
        sta NMB+5
        ldx #0
_e      lda s_txt,x
        sta NMB+6,x
        beq _r
        inx
        bne _e
_r      rts

; inf_get: nx = the number the next message gets, rt = the newest root (BASE.INF); an empty base without the file: 1 and 0
inf_get jsr bdir
        lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcs _f
        lda #DA_READ
        ldx #<n_inf
        ldy #>n_inf
        jsr dos_open
        bcs _f
        lda #11
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #11
        bcc _fc
        ldx #1
        jsr hex4
        sta nx
        sty nx+1
        ldx #7
        jsr hex4
        sta rt
        sty rt+1
        jsr dos_close
        clc
        rts
_fc     jsr dos_close
_f      lda #1                  ; no BASE.INF: a base that has no message yet (it is made by the first post)
        sta nx
        lda #0
        sta nx+1
        sta rt
        sta rt+1
        clc
        rts
; hex4: four hex digits at uci_resp + X -> A/Y
hex4    lda #0
        sta h0
        sta h1
        ldy #4
_h      lda uci_resp,x
        sec
        sbc #'0'
        cmp #10
        bcc _o
        sbc #7
_o      and #15
        asl h0
        rol h1
        asl h0
        rol h1
        asl h0
        rol h1
        asl h0
        rol h1
        ora h0
        sta h0
        inx
        dey
        bne _h
        lda h0
        ldy h1
        rts

; rec_get: the record of message mn -> REC. C=1: there is none
rec_get lda mn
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
        jsr bshard
        lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcs _f
        lda #DA_READ
        ldx #<n_idx
        ldy #>n_idx
        jsr dos_open
        bcs _f
        lda t1                  ; position = ((n - 1) mod 512) * 64
        and #1
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        sta dos_pos+1
        lda t0
        lsr a
        lsr a
        ora dos_pos+1
        sta dos_pos+1
        lda t0
        and #3
        lsr a
        ror a
        ror a
        sta dos_pos
        jsr dos_seek
        bcs _c
        lda #64
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #64
        bcc _c
        ldx #63
_cp     lda uci_resp,x
        sta REC,x
        dex
        bpl _cp
        jsr dos_close
        lda REC
        beq _f
        clc
        rts
_c      jsr dos_close
_f      sec
        rts

; ---- the pointer: the last message this caller read in this base
; ptr_dir: PTH = PROF/DATA/USERS/<account, 3 digits>, NMB = <base>.PTR; the folder is made when it is not there. C=1: no folder
ptr_dir ldx #0
_a      lda s_users,x
        sta PTH,x
        beq _b
        inx
        bne _a
_b      ldy cur
        lda n_uidx,y
        ldy #'0'-1
_h      iny
        sec
        sbc #100
        bcs _h
        adc #100
        pha
        tya
        sta PTH,x
        inx
        pla
        ldy #'0'-1
_t      iny
        sec
        sbc #10
        bcs _t
        adc #10
        pha
        tya
        sta PTH,x
        inx
        pla
        ora #'0'
        sta PTH,x
        inx
        lda #0
        sta PTH,x
        jsr ar_fn
        ldy #0
_n      lda (ZP_STR),y
        beq _e
        sta NMB,y
        iny
        bne _n
_e      ldx #0
_x      lda s_ptr,x
        sta NMB,y
        beq _g
        inx
        iny
        bne _x
_g      lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcc _r
        lda #<PTH
        ldy #>PTH
        jsr dos_mkdir
        lda #<PTH
        ldy #>PTH
        jmp pf_cd
_r      rts
; ptr_get: pt = the pointer (0 when there is none)
ptr_get lda #0
        sta pt
        sta pt+1
        jsr ptr_dir
        bcs _r
        lda #DA_READ
        ldx #<NMB
        ldy #>NMB
        jsr dos_open
        bcs _r
        lda #5
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #5
        bcc _c
        ldx #1
        jsr hex4
        sta pt
        sty pt+1
_c      jmp dos_close
_r      rts
; ptr_put: the pointer file says mn
ptr_put jsr ptr_dir
        bcs _r
        lda #DA_CREATE
        ldx #<NMB
        ldy #>NMB
        jsr dos_open
        bcs _r
        lda #'0'
        sta PTH
        lda mn+1
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta PTH+1
        lda mn+1
        and #15
        jsr hexd
        sta PTH+2
        lda mn
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta PTH+3
        lda mn
        and #15
        jsr hexd
        sta PTH+4
        lda #<PTH
        sta dos_dp
        lda #>PTH
        sta dos_dp+1
        lda #5
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        jmp dos_close
_r      rts

s_bases .null "PROF/DATA/BASES/"
s_users .null "PROF/DATA/USERS/"
s_txt   .null ".TXT"
s_ptr   .null ".PTR"
n_idx   .null "IDX"
n_inf   .null "BASE.INF"
m_nobase .null "No such base."
m_none  .null "There are no messages."
m_nomsg .null "No such message."
m_nonew .null "No new messages."
m_end   .null "End of the thread."
m_first .null "Read a message first (R n), or T n."
m_rep   .null " (+"
m_more  .null "More: T "

m_rq    .byte 0
cs      .word 0                 ; the next root of the list (0: the newest)
cm      .word 0                 ; the message read last
mn      .word 0                 ; the message at hand
an      .word 0
nx      .word 0
rt      .word 0
pt      .word 0
ln      .byte 0
pl      .byte 0
oi      .byte 0
oy      .byte 0
rc      .byte 0
t0      .byte 0
t1      .byte 0
h0      .byte 0
h1      .byte 0
dv      .word 0
dc      .byte 0
dt      .byte 0
dz      .byte 0
