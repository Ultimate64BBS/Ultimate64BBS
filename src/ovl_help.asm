; ovl_help.asm - HELP.OVL: the help prompt. After a help topic the caller is in the state B_HLP ("Help: "): a topic name or its number shows that
; topic (MENU.OVL's hp_try builds the screen, the prompt comes with it), Enter or Q goes back to the main prompt, ? shows the table of topics.
; ovl_op 1: a line was typed (omsg of the node, llen characters; the core's hp_in).

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp hl_entry

hl_entry
        ldx cur                 ; where the topic just shown is in the table: hp_try left a hash of its name in this node's n_ask (the row's hash is
        lda n_ask,x             ; the same: h = h * 3 + letter); ci = its row, 0 if it is not in the table. Nothing here is shared with another caller.
        sta hv
        lda #0
        sta ci
        sta rw
_row    lda rw
        asl a
        asl a
        asl a
        tax
        lda #0
        sta hh
        ldy #0
_hc     lda hl_tab,x
        beq _hd
        sta hch
        lda hh
        sta ht
        asl a
        adc ht
        adc hch
        sta hh
        inx
        iny
        cpy #8
        bcc _hc
_hd     lda hh
        cmp hv
        bne _nx
        lda rw
        clc
        adc #1
        sta ci
        bne _cd
_nx     inc rw
        lda rw
        cmp #hl_n
        bcc _row
_cd     jsr om_base
        sta ob
        ldx cur
        lda llen,x
        sta ln
        ldy #0
_c      cpy ln                  ; the line into cmd_arg (the topic is its first word)
        bcs _d
        cpy #CMD_ARGMAX
        bcs _d
        tya
        clc
        adc ob
        tax
        lda omsg,x
        sta cmd_arg,y
        iny
        bne _c
_d      lda #0
        sta cmd_arg,y
        ldy #0
_s      lda cmd_arg,y           ; leading spaces
        cmp #' '
        bne _f
        iny
        bne _s
_f      cmp #0
        beq _out                ; nothing typed: leave
        cmp #'?'
        beq _lst
        cmp #'>'                ; > the next topic, < the one before (round the table)
        beq _nxt
        cmp #'<'
        bne _nl
        ldx ci
        beq _wr
        dex
        bne _st
_wr     ldx #hl_n
        bne _st
_nxt    ldx ci
        inx
        cpx #hl_n+1
        bcc _st
        ldx #1
_st     stx tn
        bne _n1
_nl
        cmp #'0'
        bcc _txt
        cmp #'9'+1
        bcc _num
_txt    cmp #'Q'
        beq _q
        cmp #'q'
        bne _go
_q      lda cmd_arg+1,y         ; Q alone leaves, QUIT and so on are topics (none: "no help on that topic")
        beq _out
        cmp #' '
        beq _out
        bne _go
_lst    ldx #0
_ln     lda hl_list,x
        sta cmd_arg,x
        beq _go
        inx
        bne _ln
_num    sec                     ; a number: that row of the table (one or two digits)
        sbc #'0'
        sta tn
        lda cmd_arg+1,y
        cmp #'0'
        bcc _n1
        cmp #'9'+1
        bcs _n1
        sec
        sbc #'0'
        sta tn+1
        lda tn
        asl a
        sta tn
        asl a
        asl a
        clc
        adc tn
        clc
        adc tn+1
        sta tn
_n1     lda tn
        beq _go                 ; 0: no such topic
        cmp #hl_n+1
        bcs _go
        sec
        sbc #1
        asl a
        asl a
        asl a
        tax
        ldy #0
_nm     lda hl_tab,x
        sta cmd_arg,y
        beq _go
        inx
        iny
        cpy #8
        bcc _nm
        lda #0
        sta cmd_arg,y
_go     lda #SCR_HELP           ; the topic's screen (hp_try), then "Help: " again
        ldx #B_HLP
        jmp start_screen
_out    jmp to_prompt

ob      .byte 0
ci      .byte 0
rw      .byte 0
hv      .byte 0
hh      .byte 0
hch     .byte 0
ht      .byte 0
ln      .byte 0
tn      .byte 0,0
hl_list .text "LIST", 0
; the topics, in the order of the table in HELP/LIST.TXT (8 bytes each)
hl_tab  .text "MENU", 0, 0, 0, 0
        .text "MAIN", 0, 0, 0, 0
        .text "MAIL", 0, 0, 0, 0
        .text "EDITOR", 0, 0
        .text "MCI", 0, 0, 0, 0, 0
        .text "CHAT", 0, 0, 0, 0
        .text "CC", 0, 0, 0, 0, 0, 0
        .text "OLM", 0, 0, 0, 0, 0
        .text "WHO", 0, 0, 0, 0, 0
        .text "HIDE", 0, 0, 0, 0
        .text "MUFFLE", 0, 0
        .text "PW", 0, 0, 0, 0, 0, 0
        .text "SQ", 0, 0, 0, 0, 0, 0
        .text "EU", 0, 0, 0, 0, 0, 0
        .text "EP", 0, 0, 0, 0, 0, 0
        .text "FEEDBACK"
        .text "PFILES", 0, 0
        .text "OFF", 0, 0, 0, 0, 0
hl_n = (* - hl_tab) / 8
