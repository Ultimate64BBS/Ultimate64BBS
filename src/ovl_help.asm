; ovl_help.asm - HELP.OVL: the help prompt. After a help topic the caller is in the state B_HLP ("Help: "): a topic name or its number shows that
; topic (MENU.OVL's hp_try builds the screen, the prompt comes with it), Enter or Q goes back to the main prompt, ? shows the table of topics.
; ovl_op 2: terminal detection (ANSI probe, Backspace, 40/80 columns: was core `detect`, moved here 2026-12-11 to free 225 core bytes).
; ovl_op 3: read SYSDATA/USERS at start-up (ur_load, moved here from INIT.OVL 2026-12-11; INIT op 2 hands over).
; ovl_op 1: a line was typed (omsg of the node, llen characters; the core's hp_in).

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp hl_entry

hl_entry
        lda ovl_op
        cmp #2
        bne _h0
        jmp dt_entry
_h0     cmp #3
        bne _h1
        jmp ur_load
_h1     ldx cur                 ; where the topic just shown is in the table: hp_try left a hash of its name in this node's n_ask (the row's hash is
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

; --- terminal detection: ANSI probe -> Backspace -> 40/80 columns ---
dt_entry:
        ldx cur
        lda bstate,x
        cmp #B_DBS
        beq _bs
        cmp #B_DCOLS
        beq _cols
_ans    ldx cur                 ; B_DANSI: look for ESC [ digits ; digits R
        jsr node_getc
        bcs _tmo
        ldx cur
        ldy dstate,x
        cpy #$10
        bcs _da                 ; (the cursor report is in: the CTerm check, $10 and up)
        cmp #$1B
        bne _a1
        lda #1
        sta dstate,x
        bne _ans
_a1     ldy dstate,x
        beq _ans
        cpy #1
        bne _a2
        cmp #'['
        bne _reset
        lda #2
        sta dstate,x
        bne _ans
_a2     cmp #'R'
        beq _ansi
        cmp #';'
        beq _ans
        cmp #'0'
        bcc _reset
        cmp #'9'+1
        bcc _ans
_reset  lda #0
        sta dstate,x
        beq _ans
_ansi   lda #TERM_ANSI          ; ANSI answered: 80 columns
        sta nterm,x
        lda #79
        sta ncols,x
        lda #<m_da              ; now ESC[c: a CTerm (SyncTERM) answers ESC[=67;84;101;114;109;type;revision c (the bytes of "CTerm"). The check has a short
        ldy #>m_da              ; time of its own (DA_JIFFIES); its result is bit 7 of dstate, which nothing else uses once the detection is over
        jsr node_puts
        ldx cur
        lda JIFFY
        clc
        adc #DA_JIFFIES
        sta dl_lo,x
        lda JIFFY-1
        adc #0
        sta dl_hi,x
        lda #$10
        sta dstate,x
        rts
_tmo    ldx cur                 ; no answer in time?
        sec
        lda JIFFY
        sbc dl_lo,x
        lda JIFFY-1
        sbc dl_hi,x
        bmi _wait
        lda dstate,x
        cmp #$10
        bcc _nobs
        lda #0                  ; the CTerm check ran out of time: not a CTerm
        beq _fin
_nobs
        lda #<m_bs              ; not ANSI: ask for a Backspace
        ldy #>m_bs
        jsr node_puts
        ldx cur
        lda #B_DBS
        sta bstate,x
_wait   rts

; _da: a byte of the answer to ESC[c (A = the byte, Y = dstate). $10: waiting for the ESC; $11 to $24: the next character of da_t is expected;
; $30: all of "[=67;84;101;114;109;" came, waiting for the final c; $31: something else came (a plain VT answers ESC[?1;2c), waiting for the c
_da     cpy #$30
        beq _dc
        cpy #$31
        beq _dc
        cpy #$10
        bne _dm
        cmp #$1B
        bne _dback
        lda #$11
        sta dstate,x
_dback  jmp _ans
_dm     cmp da_t-$11,y
        bne _dx
        iny
        cpy #$11 + DA_LEN
        bcc _ds
        ldy #$30
        bne _ds
_dx     ldy #$31
_ds     tya
        sta dstate,x
        jmp _ans
_dc     cmp #'c'
        bne _dback
        lda #0
        cpy #$30
        bne _fin
        lda #1
; _fin: A = 1 a CTerm answered, 0 not: the notice. A CTerm gets the section ANSIM of the TERMTYPE module ("ANSI music terminal detected!"), everyone else
; (and a board whose TERMTYPE has no ANSIM section) the section ANSI as before. Bit 7 of dstate is kept: the terminal can play ANSI music.
_fin    ldx cur
        cmp #0
        beq _nct
        lda #$80
        sta dstate,x
        lda #B_DMSGA
        sta bstate,x
        lda #<n_ansim
        ldy #>n_ansim
        jsr msg_say
        bcs _nct2               ; (no such section: the plain notice)
        jmp begin_banner
_nct    sta dstate,x
_nct2   lda #SCR_ANSI
        ldx #B_DMSGA
        jmp start_screen

_bs     ldx cur                 ; B_DBS: $14 = Commodore, $08/$7F = ASCII
        jsr node_getc
        bcs _wait
        ldx cur
        cmp #$14
        beq _pet
        cmp #$08
        beq _asc
        cmp #$7F
        bne _wait
_asc    lda #TERM_ASCII
        sta nterm,x
        lda #79                 ; until the caller says otherwise
        sta ncols,x
        lda #SCR_ASCII
        ldx #B_DMSGB
        jmp start_screen
_pet    lda #TERM_PET
        sta nterm,x
        lda #39
        sta ncols,x
        lda #SCR_CGFX
        ldx #B_DMSGB
        jmp start_screen

_cols   ldx cur                 ; B_DCOLS: 4 or 8
        jsr node_getc
        bcs _wait
        ldx cur
        ldy #39
        cmp #'4'
        beq _w
        ldy #79
        cmp #'8'
        bne _wait
_w      tya
        sta ncols,x
        lda #<s_crlf
        ldy #>s_crlf
        jsr node_puts
        jmp begin_banner


; ur_load: read SYSDATA/USERS (start-up). The table is empty when there is no good file.
ur_load:
        lda #0
        sta ur_n
        jsr ur_enter
        lda #DA_READ
        ldx #<n_usr
        ldy #>n_usr
        jsr dos_open
        bcs _none
        lda #8
        ldx #0
        jsr dos_read            ; (the length tells if it worked)
        lda uci_resp_len
        cmp #8
        bne _bad
        ldx #7
_h      lda uci_resp,x
        sta ur_hdr,x
        dex
        bpl _h
        ldx #3
_m      lda ur_hdr,x
        cmp _fm,x
        bne _bad
        dex
        bpl _m
        lda ur_hdr+4
        cmp #UR_VERSION
        bne _bad
        lda ur_hdr+5            ; the record size: 0 is 256 (version 2)
        bne _bad
        lda ur_hdr+6
        sta ur_t                ; the number of users in the file
        lda #1
        sta ur_i
_u      lda ur_t
        cmp ur_i
        bcc _all
        lda #0                  ; the record in four pieces of 64 bytes, each into the REU at record * 256 + piece * 64
        sta ur_s
_p      lda #UR_SIZE
        ldx #0
        jsr dos_read            ; (the length tells if it worked)
        lda uci_resp_len
        cmp #UR_SIZE
        bne _bad
        ldx #UR_SIZE - 1
_r      lda uci_resp,x
        sta ur_rec,x
        dex
        bpl _r
        lda ur_i
        sta reu_off+1
        lda ur_s
        sta reu_off
        lda #<ur_rec
        sta reu_c64
        lda #>ur_rec
        sta reu_c64+1
        lda #RB_USERS
        sta reu_bank
        lda #UR_SIZE
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_STASH
        jsr reu_do
        lda ur_s
        clc
        adc #UR_SIZE
        sta ur_s
        bne _p
        inc ur_i
        bne _u
_all    lda ur_t
        sta ur_n
        jsr dos_close
        jsr ur_hput
        clc
        rts
_bad    lda #0
        sta ur_n
_none   jsr dos_close
        jsr ur_hput             ; an empty table in the REU
        sec
        rts
_fm     .text "U64U"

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
        .text "CONF", 0, 0, 0, 0
        .text "OLM", 0, 0, 0, 0, 0
        .text "WHO", 0, 0, 0, 0, 0
        .text "HIDE", 0, 0, 0, 0
        .text "MUFFLE", 0, 0
        .text "EU", 0, 0, 0, 0, 0, 0
        .text "EP", 0, 0, 0, 0, 0, 0
        .text "FEEDBACK"
        .text "PFILES", 0, 0
        .text "OFF", 0, 0, 0, 0, 0
hl_n = (* - hl_tab) / 8

; the CTerm check (ANSI music): the answer to ESC[c must start with these characters
DA_LEN     = 20
DA_JIFFIES = 45                 ; 0.75 s for the answer; a terminal that does not answer just gets the plain notice
da_t       .text "[=67;84;101;114;109;"
m_da       .null 27, "[c"
n_ansim    .null "ANSIM"
msg_flush  rts
MSG_DEF = SCR_ANSI              ; the TERMTYPE module
        .include "msg.inc"
