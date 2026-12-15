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
        cmp #19
        bcs _vt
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
_vt      jmp vt_ops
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
; ================================================================ the voting booth: a new or an edited topic (VOTE.OVL chains here)
; Ops: 19 the choices of a new topic (the message is posted: VOTE.OVL has set vt_mm and e_sub), 20 of an edited one (vt_ed, vt_mc2 too), 22 each choice, 23 "Are you sure? (y/N/Q)".
; The answers are kept in the editor's text store: choice|choice|...|  When it is done the base's prompt follows (VOTE.OVL op 13).
VS      = $9800                 ; the slot (VOTE.OVL: page 0 of the slot, then the voters' page)
S_ST    = 0
S_CR    = 1
S_N     = 2
S_Q     = 4
S_C     = 52
S_CNT   = 244
vt_sl   = ED_ST + $10
vt_n    = ED_ST + $12
vt_ed   = ED_ST + $14
vt_mc2  = ED_ST + $15
vt_mm   = ED_ST + $1A           ; the message the vote belongs to (its file is V<hex>.VOT in the base's _BBS)
sx      = PF_SCRATCH + 28
fn      = PF_SCRATCH + 29
dp      = PF_SCRATCH + 30
lm      = PF_SCRATCH + 31
pf      = PF_SCRATCH + 32

vt_ops  lda ovl_op
        cmp #24
        bcs vt_ox
        cmp #22
        beq vt_cline
        cmp #23
        beq vt_ckey
        cmp #20
        beq vt_start
        lda #0                  ; 19: the options of a new topic (the message was just posted: VOTE.OVL has set vt_mm and e_sub)
        sta vt_ed
vt_start
        lda #0                  ; the store is empty
        sta e_tl
        sta e_tl+1
        sta vt_n
vt_askq lda #<vt_mo             ; "Now the choices for your topic"
        ldy #>vt_mo
        jsr ed_msg
        jmp vt_askc

; vt_home: the list again (VOTE.OVL op 13)
vt_home lda #0
        sta e_mode
        sta e_len
        sta e_ovl
        jsr ed_state_out
        lda #13
        ldx #OVL_VOTE
        jmp ov_run
vt_keep jsr ed_flush
        jmp ed_state_out
vt_cr   lda #13
        jmp ed_pc

; vt_app: the line typed (e_line, e_len) is added to the store, cut to X characters, then a |
vt_app  stx t1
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
_k      jsr vt_put
        inx
        bne _c
_e      lda #'|'
        jsr vt_put
        jmp ed_store

; vt_put: A = a byte at the end of the text in TR_BASE (e_tl). X is kept
vt_put  sta t4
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

; the question of choice vt_n + 1
vt_askc lda #<vt_c1             ; "Choice "
        ldy #>vt_c1
        jsr ed_msg
        lda vt_n
        clc
        adc #'1'
        jsr ed_pc
        lda #<vt_c2             ; " (Return when done): "
        ldy #>vt_c2
        ldx #22
        jmp bm_line

; op 22: a choice
vt_cline
        lda #0
        sta e_mode
        lda e_len
        bne _c
        lda vt_n                ; Return: done, when there are two at least; with fewer nothing is made or changed (the prompt of the base)
        cmp #2
        bcs vt_confirm
        jmp vt_home
_c      ldx #23
        jsr vt_app
        inc vt_n
        lda vt_n
        cmp #8
        bcs vt_confirm
        jmp vt_askc

; vt_confirm: the answers are shown, then "Are you sure? (y/N/Q)"
vt_confirm
        lda #<vt_mc             ; "New topic" (clears the screen)
        ldy #>vt_mc
        jsr ed_msg
        jsr ed_load
        lda #0
        sta sx
        sta t3                  ; the field
        jsr vt_pfx
_p      ldx sx
        cpx e_tl
        bcs _e
        lda TR_BASE,x
        inc sx
        cmp #'|'
        beq _f
        jsr ed_pc
        jmp _p
_f      jsr vt_cr
        ldx sx
        cpx e_tl
        bcs _e
        inc t3
        jsr vt_pfx
        jmp _p
_e      lda #<vt_ms             ; "Are you sure? (y/N/Q)"
        ldy #>vt_ms
        ldx #23
        jmp bm_ask

; vt_pfx: "n) " before choice t3 + 1
vt_pfx  lda t3
        clc
        adc #'1'
        jsr ed_pc
        lda #')'
        jsr ed_pc
        lda #' '
        jmp ed_pc

; op 23: y makes the topic, N or Return asks again, Q leaves
; vt_say: the word of the key pressed (Yes, No, Quit) and a blank line; X = its place in vt_ys
vt_say  lda vt_ys,x
        beq _d
        stx sx
        jsr ed_pc
        ldx sx
        inx
        bne vt_say
_d      jmp ed_flush
vt_ys   .text "Yes", 13, 13, 0
vt_sn   .text "No", 13, 13, 0
vt_sq   .text "Quit", 13, 13, 0
vt_ckey
        lda lc
        and #$5F
        cmp #'Y'
        beq _y
        cmp #'Q'
        beq _q
        lda lc
        cmp #$1B
        beq _q
        and #$5F
        cmp #'N'
        beq _n
        lda lc
        cmp #13
        beq _n
        jmp vt_keep
_q      ldx #vt_sq - vt_ys
        jsr vt_say
        jmp vt_home
_n      ldx #vt_sn - vt_ys
        jsr vt_say
        lda #0
        sta e_tl
        sta e_tl+1
        sta vt_n
        jmp vt_askq
_y      ldx #0                  ; "Yes"
        jsr vt_say
        jsr ed_load
        ldx #0                  ; the slot is built from the text
        txa
_z      sta VS,x
        inx
        bne _z
        sta sx
        lda #1                  ; (the first field is the first choice)
        sta fn
        ldx #0                  ; the question is the subject of the message
_sq     lda e_sub,x
        sta VS+S_Q,x
        beq _sd
        inx
        cpx #47
        bcc _sq
_sd
_f      ldx fn
        lda vt_bs,x
        sta dp
        lda vt_lm,x
        sta lm
_c      ldx sx
        cpx e_tl
        bcs _d
        lda TR_BASE,x
        inc sx
        cmp #'|'
        beq _nf
        ldx lm
        beq _c
        dec lm
        ldy dp
        sta VS,y
        inc dp
        jmp _c
_nf     inc fn
        lda fn
        cmp #9
        bcc _f
_d      dec fn                  ; the choices: the fields less the question
        lda fn
        sta VS+S_N
        lda #1
        sta VS+S_ST
        ldx cur
        lda n_uidx,x
        ldy vt_ed
        beq _mk
        lda vt_mc2
_mk     sta VS+S_CR
        lda #0
        sta vt_ed
        lda #0
        ldx #1                  ; (a topic that is made or edited starts with nobody having voted)
        jsr vt_save
        jmp vt_home
vt_bs   .byte S_Q, S_C, S_C+24, S_C+48, S_C+72, S_C+96, S_C+120, S_C+144, S_C+168
vt_co   = vt_bs+1
vt_lm   .byte 47, 23, 23, 23, 23, 23, 23, 23, 23


; vt_open: A = DA_READ / DA_WRITE / DA_CREATE -> VOTES.BIN opened. C=1: not there
vt_open pha
        jsr vt_fn
        lda #<vt_np
        ldy #>vt_np
        jsr dos_dir
        pla
        bcs _r
        ldx #<vt_nf
        ldy #>vt_nf
        jmp dos_open
_r      rts

; vt_pos: A = the page: dos_pos = A * 256
vt_pos  sta dos_pos+1
        lda #0
        sta dos_pos
        sta dos_pos+2
        sta dos_pos+3
        rts

; vt_load: A = the slot -> VS (page 0). C=1: the file or the slot is not there (the end of the votes)
vt_load pha
        ldy #0
        beq vt_ldp
vt_ld1  pha                     ; page 1 (what each account voted) -> VS + 256
        ldy #1
vt_ldp  sty lm
        lda #DA_READ
        jsr vt_open
        bcc _o
        pla
        rts
_o      pla
        lda lm
        jsr vt_pos
        jsr dos_seek
        lda #0
        ldx #1
        jsr dos_read
        lda uci_resp_len+1      ; (a whole page: 256 bytes)
        pha
        jsr dos_close
        pla
        beq _no
        lda #<VS
        sta FP
        lda #>VS
        clc
        adc lm
        sta FP+1
        ldy #0
_c      lda uci_resp,y
        sta (FP),y
        iny
        bne _c
        clc
        rts
_no     sec
        rts


; ================================================================ the options of a topic (VOTE.OVL: the edit menu, key O)
; ops 24 the list of the options and its keys, 25 the key (A add, D delete, C change, Return done), 26 the text of a new option, 27 the number of the option to delete,
; 28 the number of the one to change, 29 its new text. The votes stay: only a deleted option loses its votes (what the voters chose after it moves up one).
vt_ox   lda ovl_op
        cmp #25
        bcc vt_o24
        beq vt_o25
        cmp #27
        bcc vt_o26
        beq vt_o27
        cmp #29
        bcc vt_o28
        jmp vt_o29
vt_o24  lda #0
        jsr vt_load
        bcs vt_odone
        lda #<vt_mh             ; the screen is cleared: "Options of the topic"
        ldy #>vt_mh
        jsr ed_msg
        lda #0
        sta t3
_l      lda t3
        cmp VS+S_N
        bcs _k
        jsr vt_pfx
        ldx t3
        lda vt_co,x
        sta sx
_t      ldx sx
        lda VS,x
        beq _e
        jsr ed_pc
        inc sx
        bne _t
_e      jsr vt_cr
        inc t3
        bne _l
_k      lda #<vt_mk             ; "(A)dd, (D)elete, (C)hange or Return when done: "
        ldy #>vt_mk
        ldx #25
        jmp bm_ask
vt_odone
        lda #0
        sta e_mode
        sta e_len
        jsr ed_state_out
        lda #19                 ; VOTE.OVL: the edit menu again
        ldx #OVL_VOTE
        jmp ov_run
vt_o25  lda lc
        and #$5F
        cmp #'A'
        beq _a
        cmp #'D'
        beq _d
        cmp #'C'
        beq _c
        lda lc
        cmp #13
        beq vt_odone
        cmp #$1B
        beq vt_odone
        jmp vt_keep             ; (any other key: nothing happens, the key is asked for again)
_a      lda #0
        jsr vt_load
        lda VS+S_N
        cmp #8
        bcs vt_o24              ; (eight at most)
        lda #<vt_mn             ; "New option: "
        ldy #>vt_mn
        ldx #26
        jmp bm_line
_d      lda #0
        jsr vt_load
        lda VS+S_N
        cmp #3
        bcc vt_o24              ; (two at least)
        lda #<vt_mq             ; "Delete which option? "
        ldy #>vt_mq
        ldx #27
        jmp bm_ask
_c      lda #<vt_mr             ; "Change which option? "
        ldy #>vt_mr
        ldx #28
        jmp bm_ask
vt_o26  lda #0
        sta e_mode
        lda e_len
        beq vt_o24
        lda #0
        jsr vt_load
        ldx VS+S_N
        stx t3
        jsr vt_ot               ; the text into the choice VS+S_N
        inc VS+S_N
        jmp vt_osave
; vt_ot: the line typed (e_line, e_len) -> the choice t3 (23 characters at most)
vt_ot   ldx t3
        lda vt_co,x
        tay
        ldx #0
_c      cpx e_len
        bcs _z
        cpx #23
        bcs _z
        lda e_line,x
        sta VS,y
        iny
        inx
        bne _c
_z      lda #0
        sta VS,y
        rts
vt_osave
        lda #0
        ldx #0                  ; (the votes stay)
        jsr vt_save
        jmp vt_o24
; vt_okey: the key of op 27 / 28: a number of an option -> t3 (0 based); C=1: there is no such option (the list again)
vt_okey lda #0
        sta e_mode
        lda #0
        jsr vt_load
        lda lc
        sec
        sbc #'1'
        cmp VS+S_N
        sta t3
        rts
vt_o27  jsr vt_okey
        bcs _x
        jsr vt_ld1              ; page 1: the voters
        ldx t3
        stx sx
_s      ldx sx                  ; the choices after it move up one (the text and the count)
        inx
        cpx VS+S_N
        bcs _l
        lda VS+S_CNT,x
        dex
        sta VS+S_CNT,x
        inx
        lda vt_co,x
        sta dp
        dex
        lda vt_co,x
        sta fn
        ldy #24
_m      ldx dp
        lda VS,x
        ldx fn
        sta VS,x
        inc dp
        inc fn
        dey
        bne _m
        inc sx
        bne _s
_l      dec VS+S_N
        ldx VS+S_N              ; the last one is cleared
        lda #0
        sta VS+S_CNT,x
        lda vt_co,x
        tax
        ldy #24
_k      sta VS,x
        inx
        dey
        bne _k
        lda t3                  ; the voters: the one who chose it has no vote any more, those after it move up
        clc
        adc #1
        sta t1
        ldx #0
_r      lda VS+256,x
        cmp t1
        bcc _n
        bne _g
        lda #0
        beq _w
_g      sbc #1
_w      sta VS+256,x
_n      inx
        bne _r
        lda #0
        ldx #2                  ; (page 1 as it is)
        jsr vt_save
_x      jmp vt_o24
vt_o28  jsr vt_okey
        bcs _x
        lda t3
        sta vt_n
        lda #<vt_mt             ; "New text: "
        ldy #>vt_mt
        ldx #29
        jmp bm_line
_x      jmp vt_o24
vt_o29  lda #0
        sta e_mode
        lda e_len
        beq _x
        lda #0
        jsr vt_load
        lda vt_n
        sta t3
        jsr vt_ot
        jmp vt_osave
_x      jmp vt_o24

; vt_save: A = the slot <- VS (page 0); X = 1: and page 1 with nobody voted (the file is made for the first one)
vt_save stx t2
        pha
        lda #DA_WRITE
        jsr vt_open
        bcc _o
        lda #DA_CREATE
        jsr vt_open
_o      pla
        lda #0
        sta pf
        lda #>VS
        jsr vt_wr
        lda t2
        beq _c
        cmp #2                  ; (2: page 1 as it is in VS + 256)
        beq _p1
        lda #0
        tax
_z      sta VS+256,x
        inx
        bne _z
_p1     inc pf
        lda #>(VS+256)
        jsr vt_wr
_c      jmp dos_close

; vt_wr: A = the high byte of a page in memory, pf = the page of the file: 256 bytes written
vt_wr   sta dos_dp+1
        lda #0
        sta dos_dp
        lda pf
        jsr vt_pos
        jsr dos_seek
        lda #0
        sta dos_dn
        lda #1
        sta dos_dn+1
        jmp dos_write

; vt_fn: vt_nf = V<the message number as four hex digits>.VOT
vt_fn   ldx #1
        lda vt_mm+1
        jsr _b
        lda vt_mm
_b      pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr _d
        pla
        and #15
_d      ora #'0'
        cmp #'9'+1
        bcc _s
        adc #6
_s      sta vt_nf,x
        inx
        rts

vt_np   .null "PROF/VOTING/VOTING/_BBS"
vt_nf   .null "V0000.VOT"
vt_mh   #named "VOTOHD"
vt_mk   #named "VOTOMK"
vt_mq   #named "VOTODQ"
vt_mr   #named "VOTOCQ"
vt_mn   #named "VOTONQ"
vt_mt   #named "VOTOTQ"
vt_mo   #named "VOTOPT"
vt_c1   #named "VOTC1"
vt_c2   #named "VOTC2"
vt_mc   #named "VOTCONF"
vt_ms   #named "VOTSURE"

msg_flush = ed_flush
MSG_DEF = SCR_MBD           ; the messages are sections of the BOARDS module (system/boards/MODULE.TXT)
        .include "msg.inc"
