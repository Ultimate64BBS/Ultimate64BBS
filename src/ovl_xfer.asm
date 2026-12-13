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
ms_dl   lda ovl_op
        cmp #36                 ; 36 / 37: the key that answers a question of K (see ms_kill)
        bcc _d0
        jmp ms_ans
_d0     ldx cur                 ; a directory (the area, a folder) has bases and folders in it: no files to send or to receive
        lda n_fold,x
        cmp #2
        bcs _in
        lda #<m_dir
        ldy #>m_dir
        bne ms_say
_in     jsr st_load
        jsr inf_get
        bcs ms_lv
        lda cmd_opp             ; entry DU (U, UPLOAD): the operand's second letter
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #1
        lda (ZP_STR),y
        cmp #'U'
        beq ms_up
        ldx #0                  ; xk 0: DL, 3: K (entry DK)
        cmp #'K'
        bne _xk
        ldx #3
_xk     stx xk
        jsr argmsg
        bcs ms_no
        lda an
        sta mn
        lda an+1
        sta mn+1
        ora an
        beq ms_no
ms_find jsr rec_get             ; (K: the answers come back here with mn from the line buffer)
        bcs ms_no
        lda REC
        and #3
        ldx xk
        cpx #2                  ; (the second answer: the post is deleted already)
        bne _c1
        cmp #3
        bne ms_no
        beq _c2
_c1     cmp #1
        bne ms_no                 ; (not there, or deleted)
_c2
        lda mn
        sec
        sbc #1
        lda mn+1
        sbc #0
        lsr a
        jsr bshard              ; PTH = the folder
        jsr msg_open            ; the text: its File: line is the name
        bcs ms_no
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
_no2    jmp ms_no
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
        lda xk
        beq _dl
        cmp #3
        bne _k1
        jmp ms_kill
_k1     jmp ms_k12
_dl     lda #2
        sta ovl_op
        lda #OVL_ZSEND
        jmp ovl_call
ms_no     lda #<m_nofile
        ldy #>m_nofile
        bne ms_say
ms_lv     lda #<m_nobase
        ldy #>m_nobase
        jsr msg_named
        jmp to_prompt
ms_say  jsr msg_named          ; (DL and U run outside the list: the message goes to the caller, then the prompt)
        jmp to_prompt

; ---- K n (entry DK, sysop): "Remove this file from the base? (y/N)", then "Delete this file from disk? (y/N)". The questions are answered with one key
; (n_ask 5 and 6: the core sends the key here as op 36 / 37 in cmd_arg); the item number waits in the node's line buffer (omsg) in between.
; xk: 3 asks the first question; 1 the first answer was Y (the post is marked deleted, the second question follows); 2 the second answer was Y (the file goes).
xk      .byte 0
ms_kill jsr om_base
        tax
        lda mn
        sta omsg,x
        lda mn+1
        sta omsg+1,x
        ldx cur
        lda #5
        sta n_ask,x
        lda #B_SURES
        sta bstate,x
        lda #<m_kq1
        ldy #>m_kq1
        jsr msg_named
        clc
        rts
ms_ans  jsr st_load
        jsr inf_get
        bcs _al
        jsr om_base
        tax
        lda omsg,x
        sta mn
        lda omsg+1,x
        sta mn+1
        lda cmd_arg
        and #$DF
        cmp #'Y'
        bne _nope
        lda #<m_yes
        ldy #>m_yes
        jsr msg_named
        lda ovl_op
        cmp #37
        beq _f2
        lda #1
        sta xk
        sta ak                  ; (the post is marked deleted first: ms_find runs this once with xk 1)
        jmp ms_find
_f2     lda #2
        sta xk
        jmp ms_find
_nope   lda #<m_no
        ldy #>m_no
        jsr msg_named
        lda ovl_op
        cmp #37
        bne _al
        lda #<m_kept
        ldy #>m_kept
        jsr msg_named
_al     jmp to_prompt
; ms_kill's second half: the record is there (ms_find found it), STASH is the file, PTH the folder
ms_k12  lda xk
        cmp #2
        beq _gone
        jsr del_one             ; the post: marked deleted, its root's reply count goes down
        ldx cur
        lda #6
        sta n_ask,x
        lda #B_SURES
        sta bstate,x
        lda #<m_kq2
        ldy #>m_kq2
        jsr msg_named
        clc
        rts
_gone   lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcs _fl
        lda #1
        sta dos_hdr
        lda #9
        sta dos_hdr+1
        lda #<STASH
        sta ZP_STR
        lda #>STASH
        sta ZP_STR+1
        ldx #2
        jsr dos_str
        jsr dos_send
        bcs _fl
        lda #<m_gone
        ldy #>m_gone
        jsr msg_named
        jmp to_prompt
_fl     lda #<m_nofile
        ldy #>m_nofile
        jsr msg_named
        jmp to_prompt
ak      .byte 0
; del_one: message mn is marked deleted (the flag of its index record) and its root's count of replies goes down. C=1: not there
del_one jsr rec_get
        bcs _x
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
        lda REC+16
        ora REC+17
        beq _ok
        lda REC+16
        bne _d1
        dec REC+17
_d1     dec REC+16
        jsr rec_put
_ok     clc
        rts
_x      sec
        rts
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
        .include "msgmac.inc"
m_dir   #named "UDNOTIN"
m_nofile #named "UDNOFILE"
m_nowr  #named "UDNOWR"
m_kq1   #named "UDKQ1"
m_kq2   #named "UDKQ2"
m_yes   #named "UDYES"
m_no    #named "UDNO"
m_kept  #named "UDKEPT"
m_gone  #named "UDDELD"
m_nobase #named "UDNOBASE"

MS3     = 0
MS_BD  = 0
MS_PTR  = 0
MS_LNK  = 0
MS_ARG  = 1
MS5     = 0
MSG_DEF = SCR_MUD            ; the messages of this overlay are sections of the UDBOARDS module (system/udboards/MODULE.TXT)
msg_flush = o_flush
        .include "mslib.asm"
        .include "msg.inc"
