; ovl_msgs4.asm - MSGS4.OVL: the sysop's work on a base. ovl_op 30 / 31: D n, UD n (BOARDS.MEN: entry BASE D / BASE U; AREALST.OVL hands over): a message is deleted or restored.
; RB: the index, ITEMS and BASE.INF of a base made again from its message files (BOARDS.MEN: entry BASE Z, sysop; MSGS.OVL hands over).
; The layout of a base is described in ovl_msgs.asm.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ms4_entry

REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH            ; the text on its way to the caller

ms4_entry
        lda ovl_op
        cmp #30
        bcc _rb
        jmp ms_del              ; D n (30), UD n (31)
_rb     jsr st_load
        jmp ms_rebuild

; ---- RB (BOARDS.MEN: entry BASE Z, sysop): the index and BASE.INF again from the message files. Message 1, 2, ... : the header lines (From:, Date:, Subj:,
; Reply-To:) of the file make the record again (a root gets the next item number, ITEMS follows); a response to a message that is not there becomes a root; the deleted flag stays; a number without a file is
; an empty record until BASE.INF's next number. (The reply counts include responses that were deleted.)
STASH   = PF_SCRATCH + 160
ms_rebuild
        lda #1
        sta nn
        lda #0
        sta nn+1
        sta rr
        sta rr+1
        sta ic
        sta ic+1
_lp     lda nn
        sta mn
        lda nn+1
        sta mn+1
        lda #0
        sta od
        jsr rec_get
        bcs _nf
        lda REC
        and #2
        sta od
_nf     jsr msg_open
        bcs _gap
        ldx #63
        lda #0
_z      sta STASH,x
        dex
        bpl _z
        sta lr
        sta lr+1
        lda #120
        ldx #0
        jsr dos_read
        jsr parse
        jsr dos_close
        lda lr
        ora lr+1
        beq _root
        lda lr
        sta mn
        lda lr+1
        sta mn+1
        jsr rec_get
        bcs _r0
        lda REC
        and #1
        beq _r0
        lda REC
        and #4
        bne _pr
        lda REC+1
        sta tr
        lda REC+2
        sta tr+1
        jmp _rp
_pr     lda lr
        sta tr
        lda lr+1
        sta tr+1
        jmp _rp
_r0     lda #0
        sta lr
        sta lr+1
_root   jsr cp_rec
        lda od
        ora #5
        sta REC
        lda nn
        sta REC+1
        lda nn+1
        sta REC+2
        lda rr
        sta REC+10
        lda rr+1
        sta REC+11
        lda nn
        sta rr
        lda nn+1
        sta rr+1
        inc ic                  ; the item number of the root, and ITEMS
        bne _ic
        inc ic+1
_ic     lda ic
        sta REC+3
        sta it
        lda ic+1
        sta REC+6
        sta it+1
        lda nn
        sta mn
        lda nn+1
        sta mn+1
        jsr itm_put
        jmp _pu
_rp     jsr cp_rec
        lda od
        ora #1
        sta REC
        lda tr
        sta REC+1
        lda tr+1
        sta REC+2
        lda lr
        sta REC+4
        lda lr+1
        sta REC+5
_pu     lda nn
        sta mn
        lda nn+1
        sta mn+1
        jsr rec_put
        lda REC+4
        ora REC+5
        beq _nx
        lda tr
        sta lr
        lda tr+1
        sta lr+1
        jsr lnk_rep
_nx     inc nn
        bne _lp
        inc nn+1
        jmp _lp
_gap    lda nn
        cmp nx
        lda nn+1
        sbc nx+1
        bcs _end
        ldx #63
        lda #0
_g      sta REC,x
        dex
        bpl _g
        jsr rec_put
        jmp _nx
_end    lda nn
        bne _d1
        dec nn+1
_d1     dec nn
        lda rr
        sta rn
        lda rr+1
        sta rn+1
        jsr inf_put
        lda #<m_rb
        ldy #>m_rb
        jsr msg_named
        lda nn
        ldy nn+1
        jsr o_dec
        lda #<m_rbe
        ldy #>m_rbe
        jsr msg_named
        jsr o_flush
        lda ms_lo
        sta $F7
        lda ms_hi
        sta $F8
        rts
; cp_rec: REC = STASH
cp_rec  ldx #63
_c      lda STASH,x
        sta REC,x
        dex
        bpl _c
        rts
; parse: the header lines in uci_resp go to STASH (name, date, subject) and lr (Reply-To)
parse   ldy #0
_ln     cpy uci_resp_len
        bcs _pd
        lda uci_resp,y
        cmp #10                 ; (a line feed after the CR: files from outside)
        bne _l1
        iny
        bne _ln
_l1     cmp #13
        beq _pd
        pha
        lda uci_resp+1,y
        cmp #'i'                ; File: and Size: (the lines of a file post; From: Subj: Date: Reply-To: have another second letter)
        bne _n2
        pla
        cmp #'S'
        bne _sk                 ; File:
        ldx #4                  ; Size: the digits go behind the file name in the subject (the list shows them)
        bne _g
_n2     pla
        ldx #3
_f      cmp t_let,x
        beq _g
        dex
        bpl _f
        bmi _sk
_g      tya
        clc
        adc t_off,x
        tay
        cpx #3
        beq _dg
        lda #0
        cpx #4
        bne _z1
        lda #1
_z1     sta sz_f
        lda t_dst,x
        sta pd
        lda t_max,x
        sta pm
        lda sz_f                ; a file: the name in the list is 12 characters at most (the size starts at byte 54)
        beq _cp
        lda #0
        sta STASH+53
_cp     cpy uci_resp_len
        bcs _pd
        lda uci_resp,y
        cmp #13
        beq _sk
        ldx sz_f
        beq _zz
        cmp #'0'                ; the size: digits only ("3000 bytes")
        bcc _sk
        cmp #'9'+1
        bcs _sk
_zz     ldx pm
        beq _ny
        dec pm
        ldx pd
        sta STASH,x
        inc pd
_ny     iny
        bne _cp
_dg     cpy uci_resp_len
        bcs _pd
        lda uci_resp,y
        sec
        sbc #'0'
        cmp #10
        bcs _sk
        pha
        lda lr
        sta t0
        lda lr+1
        sta t1
        asl lr
        rol lr+1
        asl lr
        rol lr+1
        clc
        lda lr
        adc t0
        sta lr
        lda lr+1
        adc t1
        sta lr+1
        asl lr
        rol lr+1
        pla
        clc
        adc lr
        sta lr
        bcc _dn
        inc lr+1
_dn     iny
        bne _dg
_sk     cpy uci_resp_len
        bcs _pd
        lda uci_resp,y
        iny
        cmp #13
        bne _sk
        jmp _ln
_pd     rts
t_let   .text "FDSR"
t_dst   .byte 18, 30, 41, 0, 54
t_max   .byte 11, 11, 21, 0, 8
t_off   .byte 6, 15, 6, 10, 6
sz_f    .byte 0
rr      .word 0
ic      .word 0
tr      .word 0
od      .byte 0
pd      .byte 0
pm      .byte 0
m_rb    #named "BDRB"
m_rbe   #named "BDRBE"



        .include "msgmac.inc"

MS3     = 0
MS_PTR  = 0                     ; the parts of mslib.asm this overlay uses (the pointer, lnk_rep, argnum and argmsg)
MS_LNK  = 1
MS_ARG  = 1
MS5     = 0
MSG_DEF = SCR_MBD            ; the messages of this overlay are sections of the BOARDS module (system/boards/MODULE.TXT)
msg_flush = o_flush
        .include "mslib.asm"
        .include "msg.inc"

; ---- D / UD (ovl_op 30 / 31): `D n` one item (n/k a response), `D 2-5` a range, `D 1,4,7-9` a list, `D *` every item; the deleted flag of its index record,
; and the root's count of replies follows. The thread links stay as they are: the readers skip a deleted record and go on to the next one.
ms_del  lda ovl_op
        sta dm
        jsr st_load
        ldx cur
        lda n_fold,x            ; D and UD work inside a base only
        cmp #2
        bcc _ni
        jsr inf_get
        bcs _lv
        lda #0
        sta d_c
        sta d_ap
_nx     ldy d_ap
        lda cmd_arg,y
        cmp #'*'
        bne _num
        iny
        lda #1
        sta d_lo
        lda #0
        sta d_lo+1
        lda #$FF
        sta d_hi
        sta d_hi+1
        bne _go1
_num    jsr argnum_y
        lda an
        ora an+1
        beq _no
        lda cmd_arg,y
        cmp #'/'
        beq _old
        lda an
        sta d_lo
        sta d_hi
        lda an+1
        sta d_lo+1
        sta d_hi+1
        lda cmd_arg,y
        cmp #'-'
        bne _go1
        iny
        jsr argnum_y
        lda an
        sta d_hi
        lda an+1
        sta d_hi+1
_go1    sty d_ap
_lp     lda d_hi
        cmp d_lo
        lda d_hi+1
        sbc d_lo+1
        bcc _en
        lda d_lo
        sta it
        lda d_lo+1
        sta it+1
        jsr itm_get
        bcs _en                 ; (no more items)
        jsr del_one
        bcs _sk
        inc d_c
_sk     inc d_lo
        bne _lp
        inc d_lo+1
        jmp _lp
_en     ldy d_ap
        lda cmd_arg,y
        cmp #','
        bne _fin
        inc d_ap
        jmp _nx
_old    jsr argmsg              ; n/k: a response
        bcs _no
        lda an
        sta mn
        lda an+1
        sta mn+1
        jsr del_one
        bcs _no
        inc d_c
_fin    lda d_c
        beq _no
        lda #<m_deld
        ldy #>m_deld
        ldx dm
        cpx #31
        bne _sy
        lda #<m_rest
        ldy #>m_rest
        bne _sy
_no     lda #<m_nomsg
        ldy #>m_nomsg
        bne _sy
_lv     lda #<m_nobs
        ldy #>m_nobs
        jsr msg_ob
        clc
        rts
_ni     lda #<m_notin
        ldy #>m_notin
        jsr msg_ob
        clc
        rts
_sy     jsr ob_mf
        clc
        rts
; del_one: message mn is deleted (restored for UD). C=1: not there, or already in that state
del_one jsr rec_get
        bcs _x
        lda REC
        and #1
        beq _x                  ; (not there)
        lda REC
        and #2
        ldx dm
        cpx #31
        bne _d
        eor #2                  ; (a restore needs a deleted one: 2 became 0)
_d      ora #0
        bne _x                  ; (a delete needs one that is not deleted)
        lda REC
        eor #2
        sta REC
        jsr rec_put
        lda REC+1
        sta mn
        ora REC+2
        beq _ok                 ; (a root has no root to count)
        lda REC+2
        sta mn+1
        jsr rec_get
        bcs _ok
        lda dm
        cmp #31
        bne _dc
        inc REC+16
        bne _pu
        inc REC+17
        bne _pu
_dc     lda REC+16
        ora REC+17
        beq _ok
        lda REC+16
        bne _d1
        dec REC+17
_d1     dec REC+16
_pu     jsr rec_put
_ok     clc
        rts
_x      sec
        rts
dm      .byte 0
d_c     .byte 0
d_ap    .byte 0
d_lo    .word 0
d_hi    .word 0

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
m_nobs #named "BDNOBASE"
m_notin #named "BDNOTIN"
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

