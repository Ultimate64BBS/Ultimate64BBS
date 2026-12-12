; ovl_msgs4.asm - MSGS4.OVL: RB, the index, ITEMS and BASE.INF of a base made again from its message files (BOARDS.MEN: entry BASE Z, sysop; MSGS.OVL hands over).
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
        cmp #32
        bcs ms_dl               ; DL n (32): ZSEND.OVL sends the file of item n
        lda #OVL_MSGS           ; D n (30), UD n (31): MSGS.OVL (ranges and lists)
        jmp ovl_call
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
        lda #<AL_3
        ldy #>AL_3
        jsr ob_str
        lda #<m_rb
        ldy #>m_rb
        jsr ob_str
        lda nn
        ldy nn+1
        jsr ob_dec
        lda #<AL_3
        ldy #>AL_3
        jmp ob_str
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
m_rb    .null "Index rebuilt, messages: "


; ---- D n (ovl_op 30) deletes message n, UD n (31) brings it back: the deleted flag of its index record, and the root's count of replies follows.
; The thread links stay as they are: the readers skip a deleted record and go on to the next one.
; ---- DL n: the file of item n (M<hex>.BIN next to its M<hex>.TXT) goes to the caller. ZSEND.OVL gets the folder (PF_SCRATCH+64), the file (+128) and the name the
; caller sees (+160, the File: line of the text)
ms_dl   ldx cur                 ; a directory (the area, a folder) has bases and folders in it: no files to send or to receive
        lda n_fold,x
        cmp #2
        bcs _in
        lda #<m_dir
        ldy #>m_dir
        bne ms_say
_in     jsr st_load
        jsr inf_get
        bcs _lv
        lda cmd_opp             ; entry DU (U, UPLOAD): the operand's second letter
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #1
        lda (ZP_STR),y
        cmp #'U'
        beq ms_up
        jsr argmsg
        bcs _no
        lda an
        sta mn
        lda an+1
        sta mn+1
        ora an
        beq _no
        jsr rec_get
        bcs _no
        lda REC
        and #3
        cmp #1
        bne _no                 ; (not there, or deleted)
        lda mn
        sec
        sbc #1
        lda mn+1
        sbc #0
        lsr a
        jsr bshard              ; PTH = the folder
        jsr msg_open            ; the text: its File: line is the name
        bcs _no
        lda #0
        ldx #1
        jsr dos_read
        jsr dos_close
        lda #0
        sta uci_resp+255        ; (the end of what was read)
        ldx #0
_fl     lda uci_resp,x
        cmp #'F'
        bne _fn
        lda uci_resp+1,x
        cmp #'i'
        bne _fn
        lda uci_resp+4,x
        cmp #':'
        beq _fd
_fn     inx
        cpx #200
        bcc _fl
_no2    jmp _no
_fd     ldy #0
        txa
        clc
        adc #6
        tax
_cp     lda uci_resp,x
        cmp #13
        beq _ce
        cmp #' '
        bcc _ce
        cpy #31
        bcs _ce
        sta STASH,y
        inx
        iny
        bne _cp
_ce     lda #0
        sta STASH,y
        jsr fdir                ; the file is in the base's folder, under the name of the File: line
        lda #2
        sta ovl_op
        lda #OVL_ZSEND
        jmp ovl_call
_no     lda #<m_nofile
        ldy #>m_nofile
        bne ms_say
_lv     lda #<m_nobase
        ldy #>m_nobase
ms_say  ldx cur                 ; (DL and U run outside the list: the message goes to the caller, then the prompt)
        jsr node_puts
        jmp to_prompt
; ---- U: the next message number of the base is where the file goes (M<hex>.BIN); ZRECV.OVL takes it from the caller, then the description is asked
ms_up   jsr st_ptr              ; the write level of the base (rg_pw + 7, bit 7 set) against the caller's
        lda rg_pw+7,x
        bpl _wk
        and #$7F
        ldx cur
        cmp n_level,x
        beq _wk
        bcc _wk
        lda #<m_nowr
        ldy #>m_nowr
        bne ms_say
_wk     lda nx
        sta mn
        lda nx+1
        sta mn+1
        ora nx
        beq _no3                ; (65,535 messages: the base is full)
        lda mn
        sec
        sbc #1
        lda mn+1
        sbc #0
        lsr a
        jsr fdir                ; PTH = the base's folder
        jsr ensure
        bcs _no3
        lda #2
        sta ovl_op
        lda #OVL_ZRECV
        jmp ovl_call
_no3    lda #<m_nofile
        ldy #>m_nofile
        bne ms_say
; fdir: PTH = the folder of the base (the uploaded files, under their own names)
fdir    jmp bdir                ; (the files are in the folder of the base itself)
m_dir   .null 13, 10, "Not in a base.", 13, 10
m_nofile .null 13, 10, "No such file.", 13, 10
m_nowr  .null 13, 10, "Your level may not upload here.", 13, 10
m_nomsg .null "No such message."

m_nobase .null 13, 10, "No such base.", 13, 10

MS3     = 0
MS_PTR  = 0                     ; the parts of mslib.asm this overlay uses (the pointer, lnk_rep, argnum and argmsg)
MS_LNK  = 1
MS_ARG  = 1
MS5     = 0
        .include "mslib.asm"
