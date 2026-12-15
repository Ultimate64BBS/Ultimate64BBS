; ovl_bbsm.asm - BBSM.OVL, the BBS list: add, edit and delete an entry (docs/bbslist-plan.md)
;
; BBSL.OVL chains here (ov_run) with ovl_op 8 (add), 9 (edit: the entry on the detail page is replaced when the new one is saved) or 10 (delete).
; Like BBSL.OVL this runs in the editor's state (B_ED, the state page ED_ST): the answers are kept in the editor's text store as they are typed:
;   name|host|place|software|computer|||uid||| note      (the record of the list file; the phone column holds the number of the account that added it)
; Ops: 8 add, 9 edit, 10 delete (asks), 11 its key, 12-17 the line of each answer (name, host, place, software, computer, note), 18 the key of
; "Are you sure? (y/N/Q)" that follows the screen with the answers. A deleted entry is marked in the file: its first byte becomes ;
; (BBSL.OVL passes over a line that starts with it). The list is shown again when this is done (BBSL.OVL op 8).

        .enc "none"
        .include "states.asm"
        .include "msgmac.inc"
OVL_BASE = $E000
        .include "edvars.asm"

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp bm_entry
ED_COLOR = 1
        .include "edmin.asm"

bm_ed    = ED_ST + $29          ; 1: an entry is being replaced (its place in the file is in bm_ro)
bm_ro    = ED_ST + $2A          ; (2) where its line starts in its file
bm_sf    = ED_ST + $2D          ; 1: the file is SYSTEM/BBSLIST/BBSLIST.LST (the sysop deletes there too), 2: PROF/BBSLIST.LST

t1      = PF_SCRATCH + 9
t2      = PF_SCRATCH + 10
t3      = PF_SCRATCH + 14
t4      = PF_SCRATCH + 15
pw      = PF_SCRATCH + 11
pp      = PF_SCRATCH + 16       ; (2) the text being printed
pi      = PF_SCRATCH + 22
fi      = PF_SCRATCH + 23       ; the field being printed
FP      = ZP_PTR                ; (a pointer is put back before each use: ed_pc and the file calls change $FB)

bm_entry
        lda #>(ov_clc-1)        ; the ops end with rts into the core
        pha
        lda #<(ov_clc-1)
        pha
        jsr ed_state_in
        ldx cur
        lda mc_width,x
        sta pw
        lda ovl_op
        cmp #12
        bcs _steps
        cmp #11
        beq bm_dkey
        cmp #10
        beq bm_del
        sec                     ; 8 add: bm_ed 0, 9 edit: 1
        sbc #8
        sta bm_ed
        jmp bm_again
_steps  jmp bm_step

; op 10: delete: asks
bm_del  lda #<bm_msd            ; "Delete this entry? (y/N): "
        ldy #>bm_msd
        ldx #11
        bne bm_ask

; op 11: the key
bm_dkey lda lc
        and #$5F
        cmp #'Y'
        beq _y
        cmp #'N'
        beq bm_home
        cmp #'Q'
        beq bm_home
        lda lc
        cmp #13
        beq bm_home
        cmp #$1B
        beq bm_home
        jsr ed_flush            ; any other key is ignored
        jmp ed_state_out
_y      jsr bm_tomb
bm_home lda #0                  ; the list again (BBSL.OVL op 8)
        sta e_mode
        sta e_len
        sta e_ovl
        jsr ed_state_out
        lda #8
        ldx #OVL_BBSL
        jmp ov_run

; the first question
bm_again
        lda #0                  ; the store is empty
        sta e_tl
        sta e_tl+1
        lda #<bm_mnm            ; "Name of the BBS: "
        ldy #>bm_mnm
        ldx #12
        jmp bm_line

; bm_ask: AY = the question, X = the step that gets the key (mode 3)
bm_ask  sta t3
        sty t4
        stx e_step
        lda #3
        sta e_mode
        lda #0
        sta e_len
        lda #OVL_BBSM
        sta e_ovl
        lda t3
        ldy t4
        jsr ed_msg
        jsr ed_flush
        jmp ed_state_out

; bm_line: AY = the question, X = the step that gets the line (mode 2)
bm_line sta t3
        sty t4
        stx e_step
        lda #2
        sta e_mode
        lda #0
        sta e_len
        lda pw
        sec
        sbc #3
        cmp #78
        bcc _c
        lda #78
_c      sta e_cols
        lda #OVL_BBSM
        sta e_ovl
        lda t3
        ldy t4
        jsr ed_msg
        jsr ed_flush
        jmp ed_state_out

; ops 12-18
bm_step lda ovl_op
        cmp #18
        beq bm_conf
        cmp #12
        beq _name
        cmp #13
        beq _host
        cmp #14
        beq _loc
        cmp #15
        beq _sw
        cmp #16
        beq _cmp
        jmp _note
_name   lda e_len
        bne _n1
        jmp bm_home             ; an empty name: nothing is added
_n1     ldx #30
        ldy #1
        jsr bm_app
        lda #<bm_mhs            ; "Telnet address, host:port: "
        ldy #>bm_mhs
        ldx #13
        jmp bm_line
_host   ldx #38
        ldy #0
        jsr bm_app
        lda #<bm_ml             ; "City, State, Country: "
        ldy #>bm_ml
        ldx #14
        jmp bm_line
_loc    ldx #46
        ldy #0
        jsr bm_app
        lda #<bm_msw            ; "BBS software: "
        ldy #>bm_msw
        ldx #15
        jmp bm_line
_sw     ldx #22
        ldy #0
        jsr bm_app
        lda #<bm_mcp            ; "Computer: "
        ldy #>bm_mcp
        ldx #16
        jmp bm_line
_cmp    ldx #8                  ; the computer: any text (up to 8 characters)
        ldy #0
        jsr bm_app
        jsr ed_load
        lda #3                  ; nodes, ssh and web are empty
        sta t3
_s3     lda #'|'
        jsr bm_put
        dec t3
        bne _s3
        ldx cur                 ; the phone column: the account that adds it (decimal)
        lda n_uidx,x
        ldx #0
_dv     sta t1                  ; the digits, last one first, on the stack
        lda #0
        ldy #8
_d1     asl t1
        rol a
        cmp #10
        bcc _d2
        sbc #10
        inc t1
_d2     dey
        bne _d1
        pha
        inx
        lda t1
        bne _dv
_dp     pla
        ora #'0'
        jsr bm_put
        dex
        bne _dp
        lda #'|'                ; the end of the phone, the empty login
        jsr bm_put
        jsr bm_put
        jsr ed_store
        lda #<bm_mnt            ; "A short description: "
        ldy #>bm_mnt
        ldx #17
        jmp bm_line
_note   jsr ed_load             ; the description: the last field
        ldx #0
_nc     cpx e_len
        bcs _nd
        lda e_line,x
        cmp #'|'
        bne _nk
        lda #' '
_nk     jsr bm_put
        inx
        bne _nc
_nd     lda #13
        jsr bm_put
        lda #10
        jsr bm_put
        jsr ed_store
        lda #0
        sta e_mode
        sta e_len
        lda #<bm_mcf            ; the screen with the answers
        ldy #>bm_mcf
        jsr ed_msg
        jsr ed_load             ; (ed_msg has used the buffer)
        lda #0
        sta fi
        jsr bm_label            ; the first label
        ldx #0
_pl     cpx e_tl                ; the text up to the last byte (the answers are less than 256)
        bcs _pe
        stx t2
        lda #<TR_BASE           ; (a pointer is put back before each use)
        sta FP
        lda #>TR_BASE
        sta FP+1
        ldy t2
        lda (FP),y
        cmp #'|'
        beq _sep
        cmp #13
        beq _nx
        cmp #10
        beq _nx
        ldx fi                  ; fields 5-9 are not shown
        cpx #5
        bcc _ch
        cpx #10
        bcc _nx
_ch     jsr ed_pc
        jmp _nx
_sep    ldx fi
        cpx #5
        bcc _nl
        cpx #10
        bcc _ni
_nl     lda #13
        jsr ed_pc
_ni     inc fi
        lda fi                  ; a label before the field: 0-4 and 10
        jsr bm_label
_nx     ldx t2
        inx
        bne _pl
_pe     lda #13
        jsr ed_pc
        lda #<bm_msu            ; "Are you sure? (y/N/Q)"
        ldy #>bm_msu
        ldx #18
        jmp bm_ask

; bm_label: A = the field: its label is printed (none for 5-9)
bm_label
        cmp #10
        beq _ab
        cmp #5
        bcs _r
_go     tax
        lda bm_ll,x
        ldy #>bm_lt
        jmp bm_putz
_ab     lda #13                 ; the description has no label: a blank line, as on the detail page
        jmp ed_pc
_r      rts

; bm_putz: AY = a text: printed
bm_putz sta pp
        sty pp+1
        lda #0
        sta pi
_l      lda pp
        sta FP
        lda pp+1
        sta FP+1
        ldy pi
        lda (FP),y
        beq _r
        jsr ed_pc
        inc pi
        bne _l
_r      rts

; op 18: y saves it, Q leaves it, anything else (N, Return) asks again
bm_conf lda lc
        and #$5F
        cmp #'Y'
        beq _y
        cmp #'Q'
        beq _q
        cmp #'N'
        beq _n
        lda lc
        cmp #$1B
        beq _q
        cmp #13
        beq _n
        jsr ed_flush            ; any other key (a line feed after Return, say): ignored
        jmp ed_state_out
_n      jmp bm_again
_q      jmp bm_home
_y      jsr ed_load
        jsr bm_append
        lda bm_ed
        beq _h
        jsr bm_tomb             ; the old one is marked as deleted
_h      lda #<bm_mdn            ; "Saved."
        ldy #>bm_mdn
        jsr ed_msg
        jmp bm_home

; bm_app: the line typed (e_line, e_len) is added to the store, cut to X characters, then a |. Y = 1: capitals
bm_app  stx t1
        sty t2
        jsr ed_load
        ldx #0
_c      cpx e_len
        bcs _e
        cpx t1
        bcs _e
        lda e_line,x
        cmp #'|'
        bne _k
        lda #' '
_k      ldy t2
        beq _p
        cmp #'a'
        bcc _p
        cmp #'z'+1
        bcs _p
        and #$DF
_p      jsr bm_put
        inx
        bne _c
_e      lda #'|'
        jsr bm_put
        jmp ed_store

; bm_put: A = a byte at the end of the text in TR_BASE (e_tl). X is kept
bm_put  sta t4
        lda #<TR_BASE
        clc
        adc e_tl
        sta FP
        lda #>TR_BASE
        adc e_tl+1
        sta FP+1
        ldy #0
        lda t4
        sta (FP),y
        inc e_tl
        bne _r
        inc e_tl+1
_r      rts

; bm_open: the board's file opened for writing. C=1: not there
bm_open lda #<n_prof
        ldy #>n_prof
bm_od   jsr dos_dir
        bcs _r
        lda #0
        sta dos_pos
        sta dos_pos+1
        sta dos_pos+2
        sta dos_pos+3
        lda #DA_WRITE
        ldx #<n_fn
        ldy #>n_fn
        jmp dos_open
_r      rts

; bm_tomb: the first byte of the line at bm_ro becomes ;
bm_tomb lda #<n_prof
        ldy #>n_prof
        ldx bm_sf
        cpx #1
        bne _f
        lda #<n_sys
        ldy #>n_sys
_f      jsr bm_od
        bcs _out
        lda bm_ro
        sta dos_pos
        lda bm_ro+1
        sta dos_pos+1
        jsr dos_seek
        lda #<bm_semi
        sta dos_dp
        lda #>bm_semi
        sta dos_dp+1
        lda #1
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        jmp dos_close
_out    rts
bm_semi .byte ';'

; bm_append: TR_BASE (e_tl bytes) goes to the end of the board's file
bm_append
        jsr bm_open
        bcc _have
        lda #<n_prof            ; the first entry: the file is made
        ldy #>n_prof
        jsr dos_dir
        lda #DA_CREATE
        ldx #<n_fn
        ldy #>n_fn
        jsr dos_open
        bcs _out
        bcc _wr
_have   jsr dos_info
        lda uci_resp_len
        cmp #4
        bcc _clo
        lda uci_resp+2
        ora uci_resp+3
        bne _clo                ; (over 64 KB: nothing more is added)
        lda uci_resp
        sta dos_pos
        lda uci_resp+1
        sta dos_pos+1
        ora dos_pos
        beq _wr
        jsr dos_seek
_wr     lda #<TR_BASE
        sta dos_dp
        lda #>TR_BASE
        sta dos_dp+1
        lda e_tl
        sta dos_dn
        lda e_tl+1
        sta dos_dn+1
        jsr dos_write
_clo    jsr dos_close
_out    rts

n_prof  .null "PROF"
n_sys   .null "SYSTEM/BBSLIST"
n_fn    .null "BBSLIST.LST"

bm_lt   .null "Name     : "    ; the labels of the screen with the answers
        .null "Telnet   : "
        .null "Location : "
        .null "Software : "
        .null "Computer : "
bm_ll   .byte <bm_lt, <bm_lt + 12, <bm_lt + 24, <bm_lt + 36, <bm_lt + 48
        .cerror (>bm_lt) != (>(bm_lt + 48)), "bm_lt must be in one page"

bm_mnm  #named "BBLANAME"
bm_mhs  #named "BBLAHOST"
bm_ml   #named "BBLALOC"
bm_msw  #named "BBLASW"
bm_mcp  #named "BBLACOMP"
bm_mnt  #named "BBLANOTE"
bm_mdn  #named "BBLADDED"
bm_mcf  #named "BBLCONF"
bm_msu  #named "BBLSURE"
bm_msd  #named "BBLDELQ"
msg_flush = ed_flush
MSG_DEF = SCR_MBD           ; the messages are sections of the BOARDS module (system/boards/MODULE.TXT)
        .include "msg.inc"
