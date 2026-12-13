; ovl_ed.asm - the line editor, an overlay (see docs/overlay.md)
;
; A caller types text a line at a time (every key comes here, state B_ED); a line that starts with a period is a
; dot command (.A abort, .S save, .L list, .R read, .D delete, .E edit, .I insert, .N clear, .W word wrap, .H help).
; The text is kept in REU bank 12: node * $2000 = the state page (256 bytes, in the window at ED_ST while a key
; is handled), node * $2000 + $100 = the text, one CR after every line, as ASCII. Only a dot command that changes
; or lists lines loads the text into TR_BASE (it is a transient buffer: nothing stays there between events).
;
; ovl_op: 1 = begin (the core: entry XED), 2 = one key (in lc, as the caller's terminal sends it)

        .enc "none"
        .include "states.asm"
        .include "msgmac.inc"
OVL_BASE = $E000
        .include "edvars.asm"

        * = OVL_BASE
        .text "OV"
        .word BUILD             ; the core build this was made for
        jmp ed_entry            ; OVL_BASE+4: the entry point

ed_entry:
        jsr ed_main
        clc                     ; carry set means "overlay missing" to the core
        rts
ed_main lda #0
        sta e_oi
        lda ovl_op
        cmp #1
        beq ed_begin
        cmp #2
        beq ed_keyop
        cmp #3
        beq ed_kop
        cmp #4
        beq ed_abkey
        cmp #5
        beq ed_sv
        cmp #7
        beq ed_line
        pla                     ; op 8: leave. A jump, so that nothing runs after the window is replaced (to_prompt may load another overlay)
        pla
        jmp to_prompt

ED_COLOR = 1
        .include "edlib.asm"

; --- begin ---
; ed_kop: ED2.OVL asks for K: the lines of the range (e_set) go, the next lines typed take their place
ed_kop  jsr ed_state_in
        jsr ed_load
        jsr ed_delete
        jsr ed_store
        jsr ed_i2
        jsr ed_flush
        jmp ed_state_out
ed_begin
        lda cmd_opp             ; the command EP is "entry XEP": EP.OVL (the preferences) runs instead
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #2
_ep     lda (ZP_STR),y
        cmp ep_nm,y
        bne _ed
        dey
        bpl _ep
        lda #OVL_EP
        sta ov_ns
        lda #8
        sta ov_no
        rts
_ed     lda ovl_inreu+OVL_VISED ; an ANSI caller may have the visual editor (VISED.OVL decides, op 1; it hands back with op 7)
        beq ed_line
        lda #OVL_VISED
        sta ov_ns
        lda #1
        sta ov_no
        rts
; ed_sv: VISED.OVL saves (op 5): the .S command
ed_sv   jsr ed_state_in
        jsr ed_s
        jsr ed_flush
        jmp ed_state_out
ed_line jsr ed_state_in         ; (MAIL.OVL puts the mail fields there before it starts the editor)
        ldx #0                  ; a clean state page (the mail fields from $90 stay)
        txa
_z      sta ED_ST,x
        inx
        cpx #$90
        bcc _z
        ldx cur
        lda ncols,x
        sec
        sbc #2
        cmp #77
        bcc _c
        lda #76
_c      sta e_cols
        lda #2
        sta e_fl                ; word wrap on
        ldx cur
        lda #B_ED
        sta bstate,x
        lda #<m_head
        ldy #>m_head
        jsr ed_msg
        jsr ed_flush
        jmp ed_state_out

; --- one key ---
ed_keyop
        jsr ed_state_in
        lda lc
        ldy cur
        ldx nterm,y
        cpx #TERM_PET           ; PETSCII: $41-$5A are small letters, $C1-$DA capitals, $14 deletes
        bne _go
        cmp #$14
        bne _p1
        lda #8
        bne _go
_p1     cmp #$C1
        bcc _p2
        cmp #$DB
        bcs _go
        sbc #$7F                ; ($C1 -> $41)
        bne _go
_p2     cmp #$41
        bcc _go
        cmp #$5B
        bcs _p3
        adc #$20                ; $41-$5A: small letters
        bne _go
_p3     cmp #$61                ; $61-$7A: shifted letters too (SyncTERM sends them for Shift+letter), capitals
        bcc _go
        cmp #$7B
        bcs _go
        sbc #$1F                ; (carry clear: minus $20)
_go     cpx #TERM_PET           ; (not on a PETSCII terminal: $11 is cursor down there) ^Y and ^Q are the MCI command characters:
        beq _g                  ; typed as \ and {, as the visual editor keeps them
        cmp #$19
        bne _q
        lda #$5C
        bne _g
_q      cmp #$11
        bne _g
        lda #'{'
_g      jsr ed_key1
        jsr ed_flush
        jmp ed_state_out

ed_key1 ldx e_mode
        cpx #3
        bcs ed_chain            ; 3: a key for MAIL.OVL
        cmp #13
        beq ed_cr
        cmp #8
        beq ed_bs
        cmp #$7F
        beq ed_bs
        cmp #$18
        beq ed_cancel
        cmp #$1B
        beq ed_cancel
        cmp #$20
        bcc ed_kr
        cmp #$7F
        bcs ed_kr
        ldx e_len
        cpx #1                  ; a period alone in the first column is waiting for the command letter
        bne ed_nc
        ldx e_mode
        bne ed_nc
        ldx e_line
        cpx #'.'
        bne ed_nc
        jmp ed_cmdkey
ed_nc   ldx e_len
        cpx e_cols
        bcs ed_wrap
_add    sta e_line,x
        inc e_len
        cpx #0
        bne _ec
        cmp #'.'
        bne _ec
        ldx e_mode
        bne _ec
        lda #<m_cmd             ; a period in the first column asks for a command
        ldy #>m_cmd
        jmp ed_msg
_ec     jmp ed_pc
ed_kr      rts
ed_bs   lda e_len
        beq ed_rts
        cmp #2
        bne _n2
        lda e_line              ; the command letter: its name goes too
        cmp #'.'
        bne _n2
        lda e_mode
        bne _n2
        lda e_nm
        sta e_bc
_nn     jsr ed_bsecho
        dec e_bc
        bne _nn
        lda #1
        sta e_len
        rts
_n2     dec e_len
        beq _z
        jmp ed_bsecho
_z      lda e_line              ; the first character: a period stands for "Command: "
        cmp #'.'
        bne _o
        lda e_mode
        bne _o
        lda #9
        sta e_bc
_c      jsr ed_bsecho
        dec e_bc
        bne _c
        rts
_o      jmp ed_bsecho
ed_cancel
        lda e_len
        beq ed_rts
        jsr ed_bs
        jmp ed_cancel
m_cmd
        #named "EDCMD"


; the margin: a space ends the line; otherwise the last word moves to the next line
ed_wrap sta e_c
        lda e_fl
        and #2
        beq _r                  ; no word wrap: the key is dropped
        lda e_c
        cmp #' '
        beq _nl
        ldy e_len               ; the last space
_f      dey
        bmi _nl1                ; no space: the line breaks here
        lda e_line,y
        cmp #' '
        bne _f
        sty e_p                 ; the line ends at y, the rest moves
        ldx #0
        iny
_t      cpy e_len
        bcs _e
        lda e_line,y
        sta e_tmp,x
        inx
        iny
        bne _t
_e      stx e_tn
_er     cpx #0
        beq _ed
        stx e_tn2
        jsr ed_bsecho
        ldx e_tn2
        dex
        jmp _er
_ed     lda e_p
        sta e_len
        jsr ed_commit
        lda #13
        jsr ed_pc
        ldx #0
_b      cpx e_tn
        bcs _bd
        lda e_tmp,x
        sta e_line,x
        stx e_tn2
        jsr ed_pc
        ldx e_tn2
        inx
        bne _b
_bd     stx e_len
        ldx e_len
        lda e_c
        sta e_line,x
        inc e_len
        jmp ed_pc
_nl1    lda e_c                 ; no space in the line: the key starts the next one
        pha
        jsr ed_commit
        lda #13
        jsr ed_pc
        pla
        sta e_line
        lda #1
        sta e_len
        lda e_line
        jmp ed_pc
_nl     jsr ed_commit           ; a space at the margin
        lda #13
        jmp ed_pc
_r      rts
e_c     .byte 0
e_p     .byte 0
e_tn    .byte 0
e_tn2   .byte 0
e_tmp   .fill 80, 0

; --- Return ---
ed_cr   lda e_len
        cmp #1
        bne _c1
        lda e_line
        cmp #'.'
        bne _c1
        lda e_mode
        bne _c1
        jmp ed_cancel           ; Command: and Enter: back to the text
_c1     lda #13
        jsr ed_pc
        lda e_mode
        cmp #2
        bne _tx
        jmp ed_chain            ; 2: a line for MAIL.OVL (e_line, e_len)
_tx     lda e_len
        beq _blank
        lda e_line
        cmp #'.'
        bne _text
        lda e_ins               ; (a line with a period is a command in insert mode too)
        jmp ed_dot
_blank  lda e_ins
        beq _ib
        lda #0                  ; a blank line ends insert mode
        sta e_ins
        sta e_tgt
        rts
_ib     lda e_tgt               ; E: a blank line leaves the line as it is
        beq _text
        lda #0
        sta e_tgt
        rts
_text   jsr ed_commit
        lda #0
        sta e_len
        rts

; ed_commit: the line being typed goes into the text (appended, or replacing / inserted for E and I)
ed_commit
        lda e_len
        sta e_ll
        lda e_nl
        cmp #ED_MAXNL
        bcs _full
        clc
        lda e_tl
        adc e_len
        tax
        lda e_tl+1
        adc #0
        sta e_x
        cpx #<(ED_MAXTL-1)
        lda e_x
        sbc #>(ED_MAXTL-1)
        bcs _full
        lda e_tgt
        bne _mid
        ldx e_len               ; append: only the line goes to the REU
        lda #13
        sta e_line,x
        jsr ed_reu
        lda e_tl
        sta reu_off
        lda e_tl+1
        clc
        adc reu_off+1
        adc #1
        sta reu_off+1
        lda #<e_line
        sta reu_c64
        lda #>e_line
        sta reu_c64+1
        ldx e_len
        inx
        stx reu_len
        lda #0
        sta reu_len+1
        lda #RC_STASH
        jsr reu_do
        lda e_tl
        sec                     ; (+ len + 1)
        adc e_len
        sta e_tl
        bcc _n
        inc e_tl+1
_n      inc e_nl
        lda #0
        sta e_len
        rts
_mid    jsr ed_load             ; the middle of the text
        lda e_ins
        bne _in
        lda e_tgt               ; E: the old line goes
        jsr ed_delone
_in     lda e_tgt
        jsr ed_insert
        jsr ed_store
        lda e_ins
        beq _ed
        inc e_tgt               ; insert mode: the next line follows this one
        lda #0
        sta e_len
        rts
_ed     lda #0
        sta e_tgt
        sta e_len
        rts
_full   lda #<m_full
        ldy #>m_full
        jsr ed_msg
        lda #0
        sta e_len
        rts

; --- dot commands ---
ed_dot  lda #0
        sta e_len_keep
        lda e_len
        sta e_len_keep
        lda e_line+1
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        sbc #$1F
_u      sta e_cmd
        lda #0
        sta e_len_done
        ldx #0
_f      lda ed_cmds,x
        beq _unk
        cmp e_cmd
        beq _hit
        inx
        inx
        inx
        bne _f
_unk    lda #OVL_ED2            ; not ours: ED2.OVL runs it
        sta ov_ns
        lda #3
        sta ov_no
        rts
_hit    lda ed_cmds+1,x
        sta e_jp
        lda ed_cmds+2,x
        sta e_jp+1
        lda #0
        sta e_len_x
        jsr _go
        lda #0
        sta e_len
        rts
_go     jmp (e_jp)
e_jp    .word 0
ep_nm   .text "XEP"
e_cmd   .byte 0
e_len_keep .byte 0
e_len_done .byte 0
e_len_x .byte 0
; ed_cmdkey: A = the key after "Command: ". A valid letter prints its name; the commands without an argument run at once,
; the others (list, read, delete, edit, insert) take their range and an Enter. Anything else removes "Command: ".
ed_cmdkey
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        sbc #$1F
_u      sta e_cmd
        ldx #0
        ldy #0
_f      lda ed_cmds,x
        beq _bad
        cmp e_cmd
        beq _ok
        inx
        inx
        inx
        iny
        bne _f
_bad    lda e_cmd               ; not one of ours: ED2.OVL (help, ...) or it takes "Command: " back
        sta e_xc
        lda #OVL_ED2
        sta ov_ns
        lda #2
        sta ov_no
        rts
_ok     sty e_ix
        lda e_cmd
        sta e_line+1
        lda #2
        sta e_len
        ldx #0
_sk     lda e_ix
        beq _pn
        dec e_ix
_sn     lda ed_nm,x
        inx
        cmp #0
        bne _sn
        beq _sk
_pn     stx e_ix
        ldy #0
_cn     lda ed_nm,x
        beq _cd
        inx
        iny
        bne _cn
_cd     sty e_nm
        lda e_ix
        clc
        adc #<ed_nm
        pha
        lda #>ed_nm
        adc #0
        tay
        pla
        jsr ed_msg
        ldx #0                  ; the argument commands
_a      lda ed_argc,x
        beq _na
        cmp e_cmd
        beq _arg
        inx
        bne _a
_na     rts                     ; (every command waits for Enter: the name is on the screen, Enter runs it)
_arg    lda #' '
        jsr ed_pc
        inc e_nm
        rts
e_bc2   .byte 0
e_ix    .byte 0
ed_argc .text "LRDEI", 0
ed_nm   .null "Abort"
        .null "Save"
        .null "List"
        .null "Read"
        .null "Delete"
        .null "Edit"
        .null "Insert"
        .null "New"
        .null "Wrap"
        .null "Numbers"
        .null "Visual"
ed_cmds .text "A"
        .word ed_a
        .text "S"
        .word ed_s
        .text "L"
        .word ed_l
        .text "R"
        .word ed_r
        .text "D"
        .word ed_d
        .text "E"
        .word ed_e
        .text "I"
        .word ed_i
        .text "N"
        .word ed_n
        .text "W"
        .word ed_w
        .text "O"
        .word ed_o
        .text "V"
        .word ed_v
        .byte 0

; ed_v: .V, the visual editor (VISED.OVL op 3, with the text as it is) if it is in the REU and the caller's terminal is ANSI (it checks that)
ed_v    lda ovl_inreu+OVL_VISED
        beq _r
        lda #OVL_VISED
        sta ov_ns
        lda #3
        sta ov_no
_r      rts

; ed_leave: back to the main prompt
ed_leave
        jsr ed_flush
        lda #OVL_ED             ; the prompt comes with op 8 of the next run (a return into a window that to_prompt replaced is not survived)
        ldx #8
        ldy e_up
        beq _l
        lda #OVL_ZRECV          ; an upload that is not saved: its file goes (ZRECV.OVL op 3)
        ldx #3
_l      sta ov_ns
        stx ov_no
        rts

ed_a    lda #<m_sure            ; .A asks first
        ldy #>m_sure
        jsr ed_msg
        lda #3
        sta e_mode
        lda #4
        sta e_step
        lda #OVL_ED
        sta e_ovl
        rts
; ed_abkey: the answer (op 4): Y leaves, anything else goes on editing
ed_abkey
        jsr ed_state_in
        lda #0
        sta e_mode
        sta e_ovl
        lda lc
        and #$5F
        cmp #'Y'
        bne _no
        lda #<m_yes
        ldy #>m_yes
        jsr ed_msg
        jsr ed_leave
        jmp ed_state_out
_no     lda #<m_no
        ldy #>m_no
        jsr ed_msg
        jsr ed_flush
        jmp ed_state_out
ed_n    lda #0
        sta e_nl
        sta e_tl
        sta e_tl+1
        lda #<m_clear
        ldy #>m_clear
        jmp ed_msg
ed_w    lda e_fl
        eor #2
        sta e_fl
        and #2
        beq _off
        lda #<m_wrapon
        ldy #>m_wrapon
        jmp ed_msg
_off    lda #<m_wrapoff
        ldy #>m_wrapoff
        jmp ed_msg
ed_o    lda e_fl
        eor #4
        sta e_fl
        and #4
        beq _off
        lda #<m_numon
        ldy #>m_numon
        jmp ed_msg
_off    lda #<m_numoff
        ldy #>m_numoff
        jmp ed_msg
; .L lists with numbers, .R reads
ed_l    lda #1
        bne ed_lr
ed_r    lda e_fl                ; (.O: numbers on for .R too)
        and #4
        lsr a
        lsr a
ed_lr   sta e_numb
        lda e_nl
        bne _t
        lda #<m_none
        ldy #>m_none
        jmp ed_msg
_t      jsr ed_range
        lda e_cnt
        bne _h
        jsr ed_all
_h      jsr ed_load
        lda #<TR_BASE
        sta e_lp
        lda #>TR_BASE
        sta e_lp+1
        lda #1
        sta e_i
_ln     lda e_i
        cmp e_nl
        beq _go
        bcs _end
_go     jsr ed_bit
        sta e_m
        beq _nn
        lda e_numb
        beq _nn
        lda e_i
        jsr ed_dec
        lda #':'
        jsr ed_pc
        lda #' '
        jsr ed_pc
_nn
_ch     lda e_lp
        sta ZP_CT
        lda e_lp+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        inc e_lp
        bne _i
        inc e_lp+1
_i      cmp #13
        beq _eol
        ldx e_m
        beq _ch
        jsr ed_pc
        jmp _ch
_eol    lda e_m
        beq _nx
        lda #13
        jsr ed_pc
_nx     inc e_i
        jmp _ln
_end    rts
e_numb  .byte 0
e_lp    .word 0

ed_d    lda e_nl
        bne _t
        lda #<m_none
        ldy #>m_none
        jmp ed_msg
_t      jsr ed_range
        lda e_cnt
        bne _h
        lda e_nl                ; the default is the last line
        jsr ed_setbit
        inc e_cnt
_h      jsr ed_load
        jsr ed_delete
        jsr ed_store
        lda #<m_deleted
        ldy #>m_deleted
        jmp ed_msg

; .E n: show line n, the next line typed replaces it (blank: it stays)
ed_e    lda e_nl
        bne _t
        lda #<m_none
        ldy #>m_none
        jmp ed_msg
_t      jsr ed_range
        lda e_first
        beq _l
        cmp e_nl
        beq _g
        bcc _g
_l      lda e_nl
        jmp _g
_g      sta e_tgt
        lda #0
        sta e_ins
        lda #<m_edit
        ldy #>m_edit
        jsr ed_msg
        lda e_tgt
        jsr ed_dec
        lda #<m_edit2
        ldy #>m_edit2
        jsr ed_msg
        jsr ed_load
        lda e_tgt
        jsr ed_seek
        lda ZP_CT
        sta e_lp
        lda ZP_CT+1
        sta e_lp+1
_ch     lda e_lp
        sta ZP_CT
        lda e_lp+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        inc e_lp
        bne _i
        inc e_lp+1
_i      cmp #13
        beq _d
        jsr ed_pc
        jmp _ch
_d      lda #13
        jmp ed_pc

; .I n: the lines typed from now on go in before line n (a blank line ends it)
ed_i    jsr ed_range
ed_i2   lda e_first
        bne _a
        lda #1
_a      ldx e_nl
        inx
        stx e_k
        cmp e_k
        bcc _b
        lda e_k
_b      sta e_tgt
        lda #1
        sta e_ins
        lda #<m_ins
        ldy #>m_ins
        jsr ed_msg
        lda e_tgt
        jsr ed_dec
        lda #<m_ins2
        ldy #>m_ins2
        jmp ed_msg

; .S: the text goes to a file; back to the prompt
ed_s    lda e_nl                ; (an upload needs no description)
        ora e_up
        bne _t
        lda #<m_none
        ldy #>m_none
        jsr ed_msg
        jmp ed_leave
_t      lda e_pur
        beq _f
        jmp ed_chainx           ; mail: MAIL.OVL delivers it
_f      jsr ed_load
        lda #<n_dir
        ldy #>n_dir
        jsr pf_cd
        bcs _fail
        lda #DA_CREATE
        ldx #<n_file
        ldy #>n_file
        jsr dos_open
        bcs _fail
        lda #<TR_BASE
        sta e_wp
        lda #>TR_BASE
        sta e_wp+1
        lda e_tl
        sta e_wl
        lda e_tl+1
        sta e_wl+1
_wr     lda e_wl
        ora e_wl+1
        beq _ok
        lda e_wl+1              ; at most 512 at a time
        cmp #2
        bcs _big
        lda e_wl
        sta e_wc
        lda e_wl+1
        sta e_wc+1
        jmp _w
_big    lda #0
        sta e_wc
        lda #2
        sta e_wc+1
_w      lda e_wp
        sta dos_dp
        lda e_wp+1
        sta dos_dp+1
        lda e_wc
        sta dos_dn
        lda e_wc+1
        sta dos_dn+1
        jsr dos_write
        bcs _bad
        lda e_wp
        clc
        adc e_wc
        sta e_wp
        lda e_wp+1
        adc e_wc+1
        sta e_wp+1
        lda e_wl
        sec
        sbc e_wc
        sta e_wl
        lda e_wl+1
        sbc e_wc+1
        sta e_wl+1
        jmp _wr
_ok     jsr dos_close
        lda #<m_saved
        ldy #>m_saved
        jsr ed_msg
        jmp ed_leave
_bad    jsr dos_close
_fail   lda #<m_sfail
        ldy #>m_sfail
        jsr ed_msg
        jmp ed_leave
e_wp    .word 0
e_wl    .word 0
e_wc    .word 0

ed_chainx
        lda #9                  ; (MAIL step 9: deliver)
        sta e_step
        jsr ed_chain
        lda #0
        sta e_len
        rts

; --- a key while a question is open ---
; ed_chain: MAIL.OVL runs next with the step the mail overlay left in e_step
ed_chain
        lda e_ovl
        bne _o
        lda #OVL_MAIL
_o      sta ov_ns
        lda e_step
        sta ov_no
        rts

n_dir   .null "PROF"
n_file  .null "EDITOR.TXT"

m_head
        #named "EDHEAD"
m_abort .text 0
m_clear
        #named "EDCLEAR"
m_none
        #named "EDNONE"
m_full
        #named "EDFULL"
m_unk
        #named "EDUNK"
m_sure
        #named "EDSURE"
m_yes
        #named "EDYES"
m_no
        #named "EDNO"
m_numon
        #named "EDNUMON"
m_numoff
        #named "EDNUMOFF"
m_wrapon
        #named "EDWRAPON"
m_wrapoff
        #named "EDWRAPOFF"
m_deleted
        #named "EDDEL"
m_edit
        #named "EDLINE"
m_edit2
        #named "EDLINE2"
m_ins
        #named "EDINS"
m_ins2
        #named "EDINS2"
m_saved
        #named "EDSAVED"
m_sfail
        #named "EDSFAIL"

msg_flush = ed_flush
MSG_DEF = SCR_PROMPT        ; the messages are sections of the MAIN module (system/main/MODULE.TXT: the editor ones start EDxxx)
        .include "msg.inc"
