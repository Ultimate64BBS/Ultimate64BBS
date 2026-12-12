; ovl_xfer.asm - XFER.OVL: DL n and U in a file base (it was in MSGS4.OVL). DL n: the file of item n (M<hex>.BIN next to its M<hex>.TXT) goes to the caller:
; ZSEND.OVL sends it. U: the next number of the base is where the file goes, ZRECV.OVL takes it, then the description is asked. board.asm dl_start calls it (ovl_op 32).

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ms_dl

REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH            ; the text on its way to the caller
STASH   = PF_SCRATCH + 160      ; the name the caller sees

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

m_nobase .null 13, 10, "No such base.", 13, 10

MS3     = 0
MS_PTR  = 0
MS_LNK  = 0
MS_ARG  = 1
MS5     = 0
        .include "mslib.asm"
