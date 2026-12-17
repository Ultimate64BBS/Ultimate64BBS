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
; 16-17 replies (roots), 18-29 from, 30-34 date in binary (year - 2000, month, day, hour, minute), 35 poster's account + 1, 36 the To: account + 1, 37-40 reserved (hash of a
; FTN MsgID), 41-62 subject (zero ended), 63 a second flags byte (reserved); flags 8 and 16 are reserved for FTN (to export, exported), 32 64 128 for favorite, private, free (docs/message-ranges.md). Numbers are 16 bit here (65,535 to a base); the third byte is spare.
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
        lda ovl_op
        cmp #28
        beq _lq
        jmp to_entry            ; (5, 3, 9: the optional To: of a post)
_lq     lda ms_req
        sta m_rq
        lda #0
        sta ms_req
        jsr st_load
        lda m_rq
        beq _go
        jsr sub_letter
        cmp #'Z'
        bne _g1
        lda #OVL_MSGS4          ; RB: MSGS4.OVL
        jmp ovl_call
_g1     cmp #'G'
        beq _tg
        cmp #'H'
        bne _go
_tg     sta tg_l
        jmp ms_tag              ; TAG and NET: the area tag and the network of the base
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
        bcs _hp                 ; (no width tab in the heading: it is shown as it is)
        ldx cur
        lda ncols,x
        cmp #60
        bcc _hp
        dey                     ; wide: the heading up to the tab of the bar, then ALW (From, Date), then the bar
        sty hw_y
        ldy #0
_h1     cpy hw_y
        beq _h2
        lda AL_H,y
        jsr ob_put
        iny
        bne _h1
_h2     lda #<AL_W
        ldy #>AL_W
        jsr ob_str
        ldy hw_y
_h3     lda AL_H,y
        beq _hd
        jsr ob_put
        iny
        bne _h3
_hd     beq _hn
_hp     lda #<AL_H
        ldy #>AL_H
        jsr ob_str
_hn
        lda cs                  ; cs = the next item: oldest first, the newest at the bottom (owner, 2026-12-16)
        ora cs+1
        bne _c
        lda #1
        sta cs
_c      lda #0
        sta ln
_l      lda ln
        cmp #10
        bcs _end
        lda cs
        sta it
        lda cs+1
        sta it+1
        jsr lst_close           ; (ITEMS and the IDX file are not open together)
        jsr itm_get
        bcs _wr
        inc cs
        bne _g
        inc cs+1
_g      jsr lst_get
        bcs _end
        lda REC
        and #2
        bne _l                  ; (deleted)
        jsr emit_line
        inc ln
        jmp _l
_wr     lda #0                  ; (the end of the items: the next L starts again)
        sta cs
        sta cs+1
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
_x      sec
        rts
_d      ldx cur
        lda ncols,x             ; (the bar is as wide as the terminal, 40 or 80: one more and it wraps to a second row)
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
        clc
        rts
hw_y    .byte 0
dt_o    .byte 31, 32, 0, 30, 33, 34     ; the date: the bytes of the record shown, in order (0: "20")
dt_s    .byte '/', '/', 0, ' ', ':', 0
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
        bcc _n4                 ; (40 columns: the date and time at column 23, no author)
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
_n4a    jsr ob_tab
        lda REC+31              ; the date: month/day/year hour:minute (kept in binary: year - 2000, month, day, hour, minute)
        beq _nw
        ldx #0
_dt     stx hw_y
        ldy dt_o,x              ; (0: the century)
        bne _dv
        lda #'2'
        jsr ob_put
        lda #'0'
        bne _dp
_dv     lda REC,y
        jsr o_2
        ldx hw_y
        lda dt_s,x
        beq _nw
_dp     jsr ob_put
        ldx hw_y
        inx
        bne _dt
_nw     lda #<AL_3
        ldy #>AL_3
        jmp ob_str
_n4     lda #23
        bne _n4a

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
MS_BD  = 0
MS_PTR  = 0                     ; the parts of mslib.asm this overlay uses (the pointer, lnk_rep, argnum and argmsg)
MS_LNK  = 0
MS_ARG  = 1
MS5     = 0
MSG_DEF = SCR_MBD            ; the messages of this overlay are sections of the BOARDS module (system/boards/MODULE.TXT)
msg_flush = o_flush
        .include "mslib.asm"
        .include "msg.inc"

; the four texts come twice, 12 bytes each: the second set (+48) is shown in a file base (the folder of the base is PROF/UDBOARDS/...): sections of the BOARDS and the UDBOARDS module
m_none  #named "BDNONE"
        .fill 12-(*-m_none), 0
m_nomsg #named "RDNM"
        .fill 12-(*-m_nomsg), 0
m_deld  #named "BDDELD"
        .fill 12-(*-m_deld), 0
m_rest  #named "BDREST"
        .fill 12-(*-m_rest), 0
m_nonef #named "UDNONE"
        .fill 12-(*-m_nonef), 0
m_nomsgf #named "UDNOMSG"
        .fill 12-(*-m_nomsgf), 0
m_deldf #named "UDDELD"
        .fill 12-(*-m_deldf), 0
m_restf #named "UDREST"
        .fill 12-(*-m_restf), 0
        .cerror (>m_none) != (>(m_restf+11)), "the eight texts of ob_mf must be in one page"
        .include "msgmac.inc"
m_nobase #named "BDNOBASE"
m_nonev .byte 1, 0              ; the section [VNONE] or [NNONE]: the first letter of the area (PROF/VOTING, PROF/NEWS) is put in
        .null "NONE"
; ob_mf: A/Y = one of the four texts: the file version in a file base
ob_mf   ldx PTH+6             ; (the file version in a file base: its sections are in the UDBOARDS module; msg_which is SCR_MBD when the overlay is loaded)
        cpx #'D'                ; (PROF/UDBOARDS/...)
        bne _n
        clc
        adc #48                 ; (the eight texts are in one page: the cerror below)
        ldx #SCR_MUD
        stx msg_which
_n      ldx PTH+5               ; (PROF/VOTING/... and PROF/NEWS/...: the text of an empty base is said here: [VNONE] or [NNONE])
        cpx #'V'
        beq _s
        cpx #'N'
        bne _m
_s      stx m_nonev+1
        lda #<m_nonev
        ldy #>m_nonev
_m      jsr msg_ob
        lda #SCR_MBD
        sta msg_which
        rts
m_rep   .null " (+"

; ---- TAG and NET (BOARDS.MEN: entry BASE G and BASE H, sysop): the area tag and the network of the base for FidoNet and the othernets (docs/message-ranges.md). They are
; the files TAG.INF and NET.INF of <base>/_BBS (capitals, up to 16 characters: a typed line is 16 characters long, the command included). TAG or NET alone shows both,
; TAG name sets the tag, NET name the network, TAG - (NET -) clears both.
TG      = PF_SCRATCH + 160      ; the network (up to 20 bytes), the tag from +20
ms_tag  jsr st_load
        ldx cur
        lda n_fold,x
        cmp #2
        bcs _in
        lda #<m_nobase
        ldy #>m_nobase
        bne _say
_in     jsr bbdir
        lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcs _no
        ldy #0
_s0     lda cmd_arg,y
        cmp #' '
        bne _s1
        iny
        bne _s0
_s1     cmp #0
        beq _show
        cmp #'-'
        beq _clr
        ldx #0                  ; the name, capitals
_c      lda cmd_arg,y
        beq _cd
        cmp #' '
        beq _cd
        jsr tg_up
        sta TG,x
        inx
        iny
        cpx #17
        bcc _c
_cd     stx t1
        jsr tg_nm
        lda #DA_CREATE
        jsr dos_open
        bcs _no
        lda #<TG
        ldx #>TG
        ldy t1
        jsr wr_buf
        jsr dos_close
        lda #<m_tset
        ldy #>m_tset
        bne _say
_clr    lda #<n_tag
        ldy #>n_tag
        jsr tg_del
        lda #<n_net
        ldy #>n_net
        jsr tg_del
        lda #<m_tclr
        ldy #>m_tclr
        bne _say
_show   lda #0
        sta TG
        sta TG+20
        sta t1
        ldx #<n_net
        ldy #>n_net
        lda #0
        jsr tg_rd               ; (C = 1: not there; the two are collected in t1)
        rol t1
        ldx #<n_tag
        ldy #>n_tag
        lda #20
        jsr tg_rd
        rol t1
        lda t1
        cmp #3
        beq _no                 ; (neither is there)
        lda #<m_tec
        ldy #>m_tec
        jsr msg_ob
        lda #<TG
        ldy #>TG
        jsr ob_str
        lda #' '
        jsr ob_put
        lda #<(TG+20)
        ldy #>(TG+20)
        jsr ob_str
        lda #13
        jsr ob_put
        clc
        rts
_no     lda #<m_tno
        ldy #>m_tno
_say    jsr msg_ob
        clc
        rts
; tg_nm: X/Y = the file of this command (G: TAG.INF, H: NET.INF)
tg_nm   ldx #<n_tag
        ldy #>n_tag
        lda tg_l
        cmp #'G'
        beq _r
        ldx #<n_net
        ldy #>n_net
_r      rts
; tg_del: A/Y = a file of the base's folder is deleted
tg_del  sta ZP_STR
        sty ZP_STR+1
        lda #1
        sta dos_hdr
        lda #9
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jmp dos_send
; tg_rd: X/Y = a file, A = where in TG its first line goes (zero ended; the network: 0). C=1: not there
tg_rd   pha
        lda #DA_READ
        jsr dos_open
        bcs _e
        lda #17
        ldx #0
        jsr dos_read
        pla
        tax
        ldy #0
_k      cpy uci_resp_len
        bcs _kd
        lda uci_resp,y
        sta TG,x
        inx
        iny
        cpy #17
        bcc _k
_kd     lda #0
        sta TG,x
        jsr dos_close
        clc
        rts
_e      pla
        sec
        rts
tg_up   cmp #'a'
        bcc _u
        cmp #'{'
        bcs _u
        and #$DF
_u      rts
tg_l    .byte 0
n_tag   .null "TAG.INF"
n_net   .null "NET.INF"
m_tec   #named "BDECHO"
m_tset  #named "BDECSET"
m_tclr  #named "BDECCLR"
m_tno   #named "BDECNO"
; o_2: A (0 to 99) as two digits
o_2     ldx #0
_l      cmp #10
        bcc _d
        sbc #10
        inx
        bne _l
_d      pha
        txa
        ora #'0'
        jsr ob_put
        pla
        ora #'0'
        jmp ob_put

; ---- posting: the optional To: (docs/message-ranges.md). ovl_op 5: MSGS2.OVL's P / RES hand over here after the subject, the question is asked. ovl_op 3: it was
; answered (e_ovl = this overlay). ovl_op 9: the editor saved (MAIL.OVL's deliver comes here first): the date of the post, the poster and the To: name go into the
; state page for MSGS2.OVL, which writes the file and the index record.
to_entry
        lda ovl_op
        cmp #3
        beq to_typed
        cmp #9
        bne to_ask
        jsr p_stin
        lda e_pur               ; 4: the netmail of NM: NMAIL.OVL writes the packet first
        cmp #4
        bne _sv
        lda #OVL_NMAIL
        sta ov_chain
        lda #9
        sta ov_chain+1
        clc
        rts
_sv     jmp to_save
to_ask  jsr ed_ask
        lda #<m_top
        ldy #>m_top
ask_say jsr msg_ob
        jmp p_flush
; ed_ask: the caller is in the editor's state with a line to type; the answer comes back to this overlay (op 3)
ed_ask  lda #2
        sta e_mode
        lda #3
        sta e_step
        lda #0
        sta e_len
        lda #40
        sta e_cols
        lda #OVL_MSGS
        sta e_ovl
        ldx cur
        lda #B_ED
        sta bstate,x
        jmp p_stout
to_typed
        jsr p_stin
        lda #0
        sta e_ta
        ldx #0
_c      cpx e_len
        bcs _cz
        cpx #16
        bcs _cz
        lda e_line,x
        sta ur_name,x
        inx
        bne _c
_cz     lda #0
        sta ur_name,x
        txa
        beq _go                 ; (nothing typed: no To:)
        jsr ur_find
        bcs _nu
        lda ur_idx
        clc
        adc #1
        sta e_ta
_go     jsr p_stout             ; (e_ovl stays this overlay: the save comes back here, op 9)
        lda #OVL_ED
        sta ov_chain
        lda #1
        sta ov_chain+1
        clc
        rts
_nu     lda #<m_nous
        ldy #>m_nous
        jsr msg_ob
        jsr o_flush
        jmp to_ask
to_save jsr p_stin
        ldy #4                  ; the binary date: year - 2000, month, day, hour, minute (the clock is "TUE 2025/12/30 16:31:12")
_b      ldx t_bx,y
        jsr dig2
        sta e_bd,y
        dey
        bpl _b
        ldx cur
        lda n_uidx,x
        clc
        adc #1
        sta e_fa
        lda e_ta
        sta e_tc
        lda #0
        sta e_tx
        lda e_ta
        beq _dt
        sec
        sbc #1
        jsr ur_get
        ldx #0
_t      lda ur_rec+UR_NAME,x
        sta e_tx,x
        beq _dt
        inx
        cpx #16
        bcc _t
        lda #0
        sta e_tx,x
_dt     ldy #0                  ; "Tue 30-Dec-2025 16:31"
        lda clk_buf
        jsr dt_put
        ldx #1
        lda #4
        jsr dt_r
        ldx #12
        lda #14
        jsr dt_r
        lda #'-'
        jsr dt_put
        ldx #9
        jsr dig2
        sec
        sbc #1
        sta t0
        asl a
        adc t0
        tax
        lda #3
        sta t1
_m      lda s_mon,x
        jsr dt_put
        inx
        dec t1
        bne _m
        lda #'-'
        jsr dt_put
        ldx #4
        lda #8
        jsr dt_r
        lda #' '
        jsr dt_put
        ldx #15
        lda #20
        jsr dt_r
        lda #0
        sta e_dt,y
        jsr p_stout
        lda #OVL_MSGS2
        sta ov_chain
        lda #9
        sta ov_chain+1
        clc
        rts
dt_r    sta t1
_r      lda clk_buf,x
        ora #$20
        jsr dt_put
        inx
        cpx t1
        bcc _r
        rts
dt_put  sta e_dt,y
        iny
        rts
; dig2: X = the place of two digits in clk_buf -> A = their value
dig2    lda clk_buf,x
        and #15
        asl a
        sta t0
        asl a
        asl a
        clc
        adc t0
        sta t0
        lda clk_buf+1,x
        and #15
        clc
        adc t0
        rts
t_bx    .byte 6, 9, 12, 15, 18
s_mon   .text "JanFebMarAprMayJunJulAugSepOctNovDec"
m_top   #named "BDTO"
m_nous  #named "BDNOUSER"

m_rq    .byte 0
ln      .byte 0
rc      .byte 0
