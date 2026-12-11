; ovl_help.asm - HELP.OVL: the help prompt. After a help topic the caller is in the state B_HLP ("Help: "): a topic name or its number shows that
; topic (MENU.OVL's hp_try builds the screen, the prompt comes with it), Enter or Q goes back to the main prompt, ? shows the table of topics.
; ovl_op 1: a line was typed (omsg of the node, llen characters; the core's hp_in).

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp hl_entry

hl_entry
        jsr om_base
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
