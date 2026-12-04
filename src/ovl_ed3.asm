; ovl_ed3.asm - the line editor's help (ED2.OVL chains here for H and ?).
;
; ED2.OVL chains here (core ov_run) with ovl_op 1 (start) and 4 (a key while a help question is open).
; The help file SYSTEM/MODULES/EDITOR/HELP.TXT is shown page by page: a line that starts with @ ends a page, the rest of it
; is the question that asks for the next page.

        .enc "none"
        .include "states.asm"
OVL_BASE = $E000
        .include "edvars.asm"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp e3_entry
ED_COLOR = 0
        .include "edlib.asm"

e3_entry
        jsr e3_main
        clc
        rts
e3_main jsr ed_state_in
        lda ovl_op
        cmp #4
        beq e2_hkey
        lda #0
        sta e_hp
        sta e_len
        jmp e2_page
e2_done jsr ed_flush
        jmp ed_state_out
e2_fin  lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        beq e2_done

; e2_page: page e_hp of the help file; a question follows it unless it was the last page
e2_page lda #<n_dir
        ldy #>n_dir
        jsr pf_cd
        bcs _nf
        lda #<TR_BASE
        sta e_rp
        lda #>TR_BASE
        sta e_rp+1
        jsr e2_rd
        bcs _nf
        lda #<TR_BASE           ; e_pp = the start of the page wanted
        sta e_pp
        lda #>TR_BASE
        sta e_pp+1
        lda e_hp
        sta e_k
_sk     lda e_k
        beq _show
        jsr e2_nextat           ; to the line after the next @ line
        bcs _past
        dec e_k
        jmp _sk
_past   dec e_hp                ; no such page: the last one was the end
        jmp e2_fin
_show   lda #13
        jsr ed_pc
_pl     jsr e2_more
        bcs _fin                ; the end of the text: the last page
        jsr e2_peek
        cmp #'@'
        beq _q
_ln     jsr e2_get
        bcs _fin
        sta e_t
        jsr ed_pc
        lda e_t
        cmp #13
        bne _ln
        jmp _pl
_q      jsr e2_adv              ; the question: the rest of the @ line
_qc     jsr e2_get
        bcs _qe
        cmp #13
        beq _qe
        cmp #10
        beq _qc
        jsr ed_pc
        jmp _qc
_qe     lda #<m_more
        ldy #>m_more
        jsr ed_msg
        lda #3                  ; a single key: back to this overlay, op 4
        sta e_mode
        lda #4
        sta e_step
        lda #OVL_ED3
        sta e_ovl
        jmp e2_done
_fin    jmp e2_fin
_nf     lda #<m_nohelp
        ldy #>m_nohelp
        jsr ed_msg
        jmp e2_fin

; e2_more: C=1 when e_pp is at the end of the text
e2_more lda e_pp
        cmp e_rp
        bne _m
        lda e_pp+1
        cmp e_rp+1
        beq _e
_m      clc
        rts
_e      sec
        rts
; e2_get: the next byte of the text in A (C=1 at the end)
e2_get  jsr e2_more
        bcs e2_rts
        jsr e2_peek
e2_adv  inc e_pp
        bne _a
        inc e_pp+1
_a      clc
e2_rts  rts
e2_peek lda e_pp
        sta ZP_CT
        lda e_pp+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        rts
; e2_nextat: e_pp goes past the next line that starts with @ (and that line); C=1 when there is none
e2_nextat
_l      jsr e2_more
        bcs e2_rts2
        jsr e2_peek
        pha
_s      jsr e2_get              ; to the end of this line
        bcs _x
        cmp #13
        bne _s
        pla
        cmp #'@'
        bne _l
        clc
        rts
_x      pla
e2_rts2 sec
        rts

; e2_rd: the file HELP.TXT (in the current folder) to e_rp (the end afterwards)
e2_rd   lda #DA_READ
        ldx #<n_file
        ldy #>n_file
        jsr dos_open
        bcs _fail
_rd     lda #0
        ldx #1
        jsr dos_read
        lda uci_resp_len
        ora uci_resp_len+1
        beq _eof
        lda #0
        sta e_ci
        sta e_ch
_cp     lda e_ci
        cmp uci_resp_len
        bne _m
        lda e_ch
        cmp uci_resp_len+1
        beq _rd
_m      ldx e_ci
        lda e_ch
        bne _hi
        lda uci_resp,x
        jmp _st
_hi     lda uci_resp+256,x
_st     cmp #13                 ; (lines end with a LF in the file: a CR here)
        beq _n2
        cmp #10
        bne _sp
        lda #13
_sp     pha
        lda e_rp
        sta ZP_CT
        lda e_rp+1
        sta ZP_CT+1
        ldy #0
        pla
        sta (ZP_CT),y
        inc e_rp
        bne _n1
        inc e_rp+1
_n1     inc e_ci
        bne _cp
        inc e_ch
        jmp _cp
_n2     jmp _n1
_eof    jsr dos_close
        clc
        rts
_fail   sec
        rts


e2_hkey lda lc
        and #$5F
        cmp #'Y'
        bne _no
        lda #<m_yes
        ldy #>m_yes
        jsr ed_msg
        inc e_hp
        jmp e2_page
_no     lda #<m_no
        ldy #>m_no
        jsr ed_msg
        jmp e2_fin

e_rp    .word 0
e_pp    .word 0
e_ci    .byte 0
e_ch    .byte 0
n_dir   .null "SYSTEM/MODULES/EDITOR"
n_file  .null "HELP.TXT"
m_name  .text "Help", 13, 0
m_more  .text " [No]? ", 0
m_yes   .text "Yes", 13, 0
m_no    .text "No", 13, 0
m_nohelp .text "No help file.", 13, 0
