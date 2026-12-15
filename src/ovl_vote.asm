; ovl_vote.asm - VOTE.OVL, the voting booth (docs/voting-plan.md)
;
; VOTE (main menu V, everywhere VOTE) is "entry SHOWVOTE": the core runs GRID.OVL op 3, which sees the V of SHOWVOTE and chains here (op 8).
; GRID.OVL also chains here after the main menu (op 11): a new vote is offered once per call (n_vote, cleared with the node's other variables).
; Like BBSL.OVL this runs in the editor's state (B_ED, the state page ED_ST) and asks for single keys (e_mode 3) or a line (e_mode 2): the op
; says which question the answer is for: 8 the list, 9 a key, 10 a typed number, 11 the logon notice, 12 its key, 13 the question of a new
; vote, 14 each choice, 15 "Are you sure? (y/N/Q)".
;
; The votes are one file, PROF/VOTES.BIN, 20 slots of 256 bytes (slot n at n*256): the slot is read into VS (TR_BASE + $100) and written back whole.
;   0 status (0 free, 1 open, 2 closed)  1 account that made it  2 choices (2-8)  4 the question (48 + zero)  53 eight choices of 16 (15 + zero)
;   181 eight counts (one byte each: there are at most 255 accounts)  189 a bit for each account that has voted (32 bytes)
; An account votes once. The results are shown after the vote (or when the vote is closed). Level 1 and up make a vote; the one who made it
; and the sysop (level 3) close or delete it. The texts are sections of the BOARDS module (VOT*): no section is said while a slot is in VS.

        .enc "none"
        .include "states.asm"
        .include "msgmac.inc"
OVL_BASE = $E000
        .include "edvars.asm"

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp vt_entry
ED_COLOR = 1
        .include "edmin.asm"

vt_sl    = ED_ST + $10          ; the vote being looked at (0-19)
vt_md    = ED_ST + $11          ; 0 the list, 1 a vote is being cast, 2 the results are shown, 3 "Delete this vote?"
vt_n     = ED_ST + $12          ; the choices typed so far (a new vote), or the choices of the vote being cast
vt_ow    = ED_ST + $13          ; 1: this caller made the vote on the screen, or is the sysop

t1      = PF_SCRATCH + 9
t2      = PF_SCRATCH + 10
pw      = PF_SCRATCH + 11       ; the line width
t3      = PF_SCRATCH + 14
t4      = PF_SCRATCH + 15
sl      = PF_SCRATCH + 16       ; the slot being listed
rw      = PF_SCRATCH + 17       ; the rows listed
pp      = PF_SCRATCH + 18       ; (2) the text being printed
pi      = PF_SCRATCH + 20
pn      = PF_SCRATCH + 21
tot     = PF_SCRATCH + 22       ; the votes cast on the vote on the screen
sx      = PF_SCRATCH + 23
fn      = PF_SCRATCH + 24
dp      = PF_SCRATCH + 25
lm      = PF_SCRATCH + 26
qw      = PF_SCRATCH + 27       ; the width of a question in the list
FP      = ZP_PTR                ; ($FB is changed by every file call and by ed_pc: a pointer is put back before each use)

VS      = TR_BASE + $100        ; the slot
S_ST    = 0
S_CR    = 1
S_N     = 2
S_Q     = 4
S_C     = 53
S_CNT   = 181
S_BM    = 189

vt_entry
        lda #>(ov_clc-1)        ; the ops end with rts into the core
        pha
        lda #<(ov_clc-1)
        pha
        ldx ovl_op
        lda vt_oh-8,x           ; the op's routine: its address - 1 is pushed, the rts below runs it
        pha
        lda vt_ol-8,x
        pha
        rts
vt_ol   .byte <(vt_begin-1), <(vt_key-1), <(vt_num-1), <(vt_note-1), <(vt_nkey-1), <(vt_qline-1), <(vt_cline-1), <(vt_ckey-1)
vt_oh   .byte >(vt_begin-1), >(vt_key-1), >(vt_num-1), >(vt_note-1), >(vt_nkey-1), >(vt_qline-1), >(vt_cline-1), >(vt_ckey-1)

; ---------------------------------------------------------------- the slot file
; vt_open: A = DA_READ / DA_WRITE / DA_CREATE -> VOTES.BIN opened. C=1: not there
vt_open pha
        lda #<n_prof
        ldy #>n_prof
        jsr dos_dir
        pla
        bcs _r
        ldx #<n_fn
        ldy #>n_fn
        jmp dos_open
_r      rts

; vt_pos: A = the slot: dos_pos = A * 256
vt_pos  sta dos_pos+1
        lda #0
        sta dos_pos
        sta dos_pos+2
        sta dos_pos+3
        rts

; vt_load: A = the slot -> VS. C=1: the file or the slot is not there (the end of the votes)
vt_load pha
        lda #DA_READ
        jsr vt_open
        bcc _o
        pla
        rts
_o      pla
        jsr vt_pos
        jsr dos_seek
        lda #0
        ldx #1
        jsr dos_read
        lda uci_resp_len+1      ; (a whole slot: 256 bytes)
        pha
        jsr dos_close
        pla
        beq _no
        ldx #0
_c      lda uci_resp,x
        sta VS,x
        inx
        bne _c
        clc
        rts
_no     sec
        rts

; vt_save: A = the slot <- VS (the file is made for the first one)
vt_save pha
        lda #DA_WRITE
        jsr vt_open
        bcc _o
        lda #DA_CREATE
        jsr vt_open
_o      pla
        jsr vt_pos
        jsr dos_seek
        lda #<VS
        sta dos_dp
        lda #>VS
        sta dos_dp+1
        lda #0
        sta dos_dn
        lda #1
        sta dos_dn+1
        jsr dos_write
        jmp dos_close

; vt_free: A = the first slot that is free (the end of the file counts). C=1: all 20 are in use
vt_free lda #0
        sta t3
_l      lda t3
        jsr vt_load
        bcs _ok
        lda VS+S_ST
        beq _ok
        inc t3
        lda t3
        cmp #20
        bcc _l
        sec
        rts
_ok     lda t3
        clc
        rts

; vt_sum: A = the votes cast on the vote in VS
vt_sum  lda #0
        ldx #7
_l      clc
        adc VS+S_CNT,x
        dex
        bpl _l
        rts

; vt_voted: Z=0 when this caller has voted (a caller with no account is told he has)
vt_voted
        ldx cur
        lda n_uidx,x
        beq _y
        sta t1
        lsr a
        lsr a
        lsr a
        tay
        lda t1
        and #7
        tax
        lda vt_bit,x
        and VS+S_BM,y
        rts
_y      lda #1
        rts
vt_bit  .byte 1, 2, 4, 8, 16, 32, 64, 128

; vt_owner: vt_ow = 1 when this caller made the vote in VS, or is the sysop
vt_owner
        lda #0
        sta vt_ow
        ldx cur
        lda n_level,x
        cmp #3
        bcs _y
        lda n_uidx,x
        beq _r
        cmp VS+S_CR
        bne _r
_y      lda #1
        sta vt_ow
_r      rts

; ---------------------------------------------------------------- output
; vt_pz: AY = a text, zero ended: printed (the pointer is put back before each character)
vt_pz   sta pp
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

; vt_pad: AY = a text, X = the width: cut or filled up with blanks
vt_pad  stx pn
        sta pp
        sty pp+1
        lda #0
        sta pi
_l      ldx pi
        cpx pn
        bcs _r
        lda pp
        sta FP
        lda pp+1
        sta FP+1
        ldy pi
        lda (FP),y
        beq _f
        jsr ed_pc
        inc pi
        bne _l
_f      lda #' '
        jsr ed_pc
        inc pi
        ldx pi
        cpx pn
        bcc _f
_r      rts

; vt_dec: A = 0-255 printed; X = 1: blanks in front to make three characters
vt_dec  sta t1
        stx t2
        ldx #0
_h      lda t1
        cmp #100
        bcc _hd
        sbc #100
        sta t1
        inx
        bne _h
_hd     txa
        beq _h0
        ora #'0'
        jsr ed_pc
        ldy #1
        bne _t
_h0     ldy #0
        lda t2
        beq _t
        lda #' '
        jsr ed_pc
_t      ldx #0
_tl     lda t1
        cmp #10
        bcc _td
        sbc #10
        sta t1
        inx
        bne _tl
_td     txa
        bne _tp
        cpy #0
        bne _tp
        lda t2
        beq _o
        lda #' '
        jsr ed_pc
        jmp _o
_tp     ora #'0'
        jsr ed_pc
_o      lda t1
        ora #'0'
        jmp ed_pc

vt_cr   lda #13
        jmp ed_pc

vt_wd   ldx cur
        lda mc_width,x
        sta pw
        rts

; vt_ask: AY = the question, X = the step that gets the key (mode 3)
vt_ask  sta t3
        sty t4
        stx e_step
        lda #3
        sta e_mode
        lda #0
        sta e_len
        lda #OVL_VOTE
        sta e_ovl
        lda t3
        ldy t4
        jsr ed_msg
        jsr ed_flush
        jmp ed_state_out

; vt_line: AY = the question, X = the step that gets the line (mode 2)
vt_line sta t3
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
        lda #OVL_VOTE
        sta e_ovl
        lda t3
        ldy t4
        jsr ed_msg
        jsr ed_flush
        jmp ed_state_out

; vt_keep: the same question again (the key was not one of those asked for)
vt_keep jsr ed_flush
        jmp ed_state_out

; vt_quit: the booth is left: the grid again when EP says Always, then the prompt
vt_quit lda #13
        jsr ed_pc
        lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr ed_flush
        jsr ed_state_out
        ldx cur
        lda n_in,x
        beq _lo
        lda #4
        ldx #OVL_GRID
        jmp ov_run
_lo     jmp to_prompt

; ---------------------------------------------------------------- the list (ops 8, 9, 10)
vt_begin
        jsr ed_state_in
        ldx #0
        txa
_z      sta ED_ST,x
        inx
        cpx #$40
        bcc _z
        ldx cur
        lda #B_ED
        sta bstate,x
vt_list jsr vt_wd
        lda #0
        sta vt_md
        lda pw                  ; the width of a question: 40 at most, less on a narrow screen
        sec
        sbc #14
        cmp #41
        bcc _w
        lda #40
_w      sta qw
        lda #<vt_mh             ; the heading bar
        ldy #>vt_mh
        jsr ed_msg
        lda #0
        sta sl
        sta rw
_s      lda sl
        cmp #20
        bcs _e
        jsr vt_load
        bcs _e
        lda VS+S_ST
        beq _n
        jsr vt_row
        inc rw
_n      inc sl
        bne _s
_e      lda rw
        bne _k
        lda #<vt_mn             ; "No votes yet."
        ldy #>vt_mn
        jsr ed_msg
_k      lda #<vt_mk             ; "#topic Add Quit:"
        ldy #>vt_mk
        ldx #9
        jmp vt_ask

; vt_row: the vote in VS, number sl + 1: number, question, votes cast, Closed or * (not voted yet)
vt_row  lda sl
        clc
        adc #1
        ldx #1
        jsr vt_dec
        lda #' '
        jsr ed_pc
        lda #<(VS+S_Q)
        ldy #>(VS+S_Q)
        ldx qw
        jsr vt_pad
        lda #' '
        jsr ed_pc
        jsr vt_sum
        ldx #1
        jsr vt_dec
        lda #' '
        jsr ed_pc
        lda VS+S_ST
        cmp #2
        bne _o
        lda #<vt_cl
        ldy #>vt_cl
        jsr vt_pz
        jmp vt_cr
_o      jsr vt_voted
        bne _e
        lda #'*'
        jsr ed_pc
_e      jmp vt_cr
vt_cl   .null "Closed"

; op 9: a key. vt_md says what it answers
vt_key  jsr ed_state_in
        jsr vt_wd
        lda vt_md
        beq _lk
        cmp #2
        bcc _vp
        beq _rk
        jmp vt_delkey           ; 3: Delete this vote?
_vp     jmp vt_pick             ; 1: the vote
_rk     jmp vt_reskey           ; 2: the results
_lk     lda lc
        cmp #13
        beq _q
        cmp #$1B
        beq _q
        cmp #'1'
        bcc _l
        cmp #':'
        bcs _l
        sta t2                  ; a digit: the number of a vote starts here, on the same line
        lda #2
        sta e_mode
        lda #10
        sta e_step
        lda #OVL_VOTE
        sta e_ovl
        lda t2
        sta e_line
        lda #1
        sta e_len
        lda t2                  ; (the digit itself is echoed)
        jsr ed_pc
        jsr ed_flush
        jmp ed_state_out
_l      and #$5F
        cmp #'Q'
        beq _q
        cmp #'A'
        beq vt_add
        jmp vt_keep
_q      jmp vt_quit

; op 10: the number typed
vt_num  jsr ed_state_in
        lda #0
        sta e_mode
        ldx e_len
        sta e_line,x
        jsr vt_atoi             ; t1 = the number
        lda #0
        sta e_len
        lda t1
        beq _no
        cmp #21
        bcs _no
        sec
        sbc #1
        sta vt_sl
        jsr vt_load
        bcs _no
        lda VS+S_ST
        beq _no
        jmp vt_topic
_no     jmp vt_list

; vt_atoi: the digits in e_line -> t1 (255 at most)
vt_atoi lda #0
        sta t1
        tax
_d      lda e_line,x
        sec
        sbc #'0'
        cmp #10
        bcs _e
        sta t2
        lda t1
        asl a
        bcs _big
        asl a
        bcs _big
        adc t1
        bcs _big
        asl a
        bcs _big
        adc t2
        bcs _big
        sta t1
        inx
        bne _d
_big    lda #255
        sta t1
_e      rts

; ---------------------------------------------------------------- a vote: the choices, the results (ops 9 with vt_md 1-3)
; vt_topic: the vote vt_sl (in VS): the question; then the choices to pick from, or the results
vt_topic
        lda #<vt_mt             ; "Voting booth" (clears the screen)
        ldy #>vt_mt
        jsr ed_msg
        lda vt_sl               ; (the section used the buffer)
        jsr vt_load
        lda #<(VS+S_Q)
        ldy #>(VS+S_Q)
        jsr vt_pz
        jsr vt_cr
        jsr vt_cr
        lda VS+S_ST
        cmp #1
        bne vt_results
        jsr vt_voted
        bne vt_results
        lda VS+S_N              ; a vote to cast: the choices, then "Your vote"
        sta vt_n
        lda #0
        sta t3
_c      jsr vt_choice
        inc t3
        lda t3
        cmp vt_n
        bcc _c
        lda #1
        sta vt_md
        lda #<vt_p1             ; "Your vote (1-"
        ldy #>vt_p1
        jsr ed_msg
        lda vt_n
        ldx #0
        jsr vt_dec
        lda #<vt_p2             ; ", Q to skip): "
        ldy #>vt_p2
        ldx #9
        jmp vt_ask

; vt_choice: the choice t3 (0 on): "n) text"
vt_choice
        lda t3
        clc
        adc #'1'
        jsr ed_pc
        lda #')'
        jsr ed_pc
        lda #' '
        jsr ed_pc
        lda t3
        asl a
        asl a
        asl a
        asl a
        clc
        adc #S_C
        ldy #>VS
        jsr vt_pz
        jmp vt_cr

; vt_results: the vote in VS: each choice with its count, the percent and a bar; then Close Delete Quit (or Quit)
vt_results
        lda #2
        sta vt_md
        jsr vt_owner
        jsr vt_sum
        sta tot
        lda #0
        sta t3
_r      lda t3
        cmp VS+S_N
        bcs _d
        lda t3
        clc
        adc #'1'
        jsr ed_pc
        lda #')'
        jsr ed_pc
        lda #' '
        jsr ed_pc
        lda t3
        asl a
        asl a
        asl a
        asl a
        clc
        adc #S_C
        ldy #>VS
        ldx #16
        jsr vt_pad
        ldx t3
        lda VS+S_CNT,x
        sta t4
        jsr vt_pct              ; A = the percent
        pha
        lda t4
        ldx #1
        jsr vt_dec
        lda #' '
        jsr ed_pc
        pla
        pha
        ldx #1
        jsr vt_dec
        lda #'%'
        jsr ed_pc
        lda #' '
        jsr ed_pc
        pla
        lsr a                   ; a bar: a character for each 4 percent
        lsr a
        tax
_b      beq _nb
        txa
        pha
        lda #'#'
        jsr ed_pc
        pla
        tax
        dex
        jmp _b
_nb     jsr vt_cr
        inc t3
        jmp _r
_d      lda #<vt_rk1            ; "Quit:"
        ldy #>vt_rk1
        ldx vt_ow
        beq _k
        lda #<vt_rk2            ; "Close Delete Quit:"
        ldy #>vt_rk2
_k      ldx #9
        jmp vt_ask

; vt_pct: t4 = a count, tot = the votes: A = the percent
vt_pct  lda #0
        sta t1                  ; (low and high of count * 100)
        sta t2
        ldx #100
_m      clc
        lda t1
        adc t4
        sta t1
        bcc _mn
        inc t2
_mn     dex
        bne _m
        lda tot
        beq _z
        ldx #0
_d      lda t2                  ; subtract tot while count * 100 >= tot
        bne _s
        lda t1
        cmp tot
        bcc _e
_s      lda t1
        sec
        sbc tot
        sta t1
        bcs _dn
        dec t2
_dn     inx
        bne _d
_e      txa
        rts
_z      lda #0
        rts

; vt_pick: a key while a vote is being cast: 1-n counts it, Q leaves
vt_pick lda lc
        cmp #13
        beq _q
        cmp #$1B
        beq _q
        and #$5F
        cmp #'Q'
        beq _q
        lda lc
        sec
        sbc #'1'
        cmp vt_n
        bcs _k
        sta t3                  ; the choice: counted, the bit of this account set
        lda vt_sl
        jsr vt_load
        lda VS+S_ST
        cmp #1
        bne _go
        jsr vt_voted
        bne _go
        ldx t3
        inc VS+S_CNT,x
        ldx cur
        lda n_uidx,x
        sta t1
        lsr a
        lsr a
        lsr a
        tay
        lda t1
        and #7
        tax
        lda vt_bit,x
        ora VS+S_BM,y
        sta VS+S_BM,y
        lda vt_sl
        jsr vt_save
_go     jmp vt_topic            ; the results (this caller has voted now)
_k      jmp vt_keep
_q      jmp vt_list

; vt_reskey: a key on the results page
vt_reskey
        lda lc
        cmp #13
        beq _q
        cmp #$1B
        beq _q
        and #$5F
        cmp #'Q'
        beq _q
        ldx vt_ow
        beq _k
        cmp #'C'
        beq _c
        cmp #'D'
        bne _k
        lda #3                  ; Delete this vote?
        sta vt_md
        lda #<vt_dq
        ldy #>vt_dq
        ldx #9
        jmp vt_ask
_c      lda vt_sl               ; Close: the voting stops, the results stay
        jsr vt_load
        lda #2
        sta VS+S_ST
        lda vt_sl
        jsr vt_save
        jmp vt_topic
_k      jmp vt_keep
_q      jmp vt_list

; vt_delkey: y deletes the vote (the slot is free again), any other key goes back to the results
vt_delkey
        lda lc
        and #$5F
        cmp #'Y'
        bne _n
        lda vt_sl
        jsr vt_load
        lda #0
        sta VS+S_ST
        lda vt_sl
        jsr vt_save
        jmp vt_list
_n      cmp #'N'
        beq _b
        lda lc
        cmp #13
        beq _b
        cmp #$1B
        beq _b
        jmp vt_keep
_b      jmp vt_topic

; ---------------------------------------------------------------- a new vote (ops 13-15)
; The answers are kept in the editor's text store: question|choice|choice|...|
vt_add  ldx cur
        lda n_level,x
        bne _ok
        lda #<vt_md1            ; level 0: no
        ldy #>vt_md1
        jsr ed_msg
        jmp vt_keep
_ok     jsr vt_free
        bcc _f
        lda #<vt_mf             ; "All 20 votes are in use."
        ldy #>vt_mf
        jsr ed_msg
        jmp vt_keep
_f      sta vt_sl
        lda #0                  ; the store is empty
        sta e_tl
        sta e_tl+1
        sta vt_n
vt_askq lda #<vt_mq             ; "Question: "
        ldy #>vt_mq
        ldx #13
        jmp vt_line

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

; op 13: the question
vt_qline
        jsr ed_state_in
        lda #0
        sta e_mode
        lda e_len
        bne _q
        jmp vt_list             ; an empty question: nothing is made
_q      ldx #48
        jsr vt_app
        jmp vt_askc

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
        ldx #14
        jmp vt_line

; op 14: a choice
vt_cline
        jsr ed_state_in
        lda #0
        sta e_mode
        lda e_len
        bne _c
        lda vt_n                ; Return: done, when there are two at least
        cmp #2
        bcs vt_confirm
        jmp vt_askc
_c      ldx #15
        jsr vt_app
        inc vt_n
        lda vt_n
        cmp #8
        bcs vt_confirm
        jmp vt_askc

; vt_confirm: the answers are shown, then "Are you sure? (y/N/Q)"
vt_confirm
        lda #<vt_mc             ; "New vote" (clears the screen)
        ldy #>vt_mc
        jsr ed_msg
        jsr ed_load
        lda #0
        sta sx
        sta t3                  ; the field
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
        inc t3
        ldx sx
        cpx e_tl
        bcs _e
        lda t3                  ; "n) " before each choice
        clc
        adc #'0'
        jsr ed_pc
        lda #')'
        jsr ed_pc
        lda #' '
        jsr ed_pc
        jmp _p
_e      lda #<vt_ms             ; "Are you sure? (y/N/Q)"
        ldy #>vt_ms
        ldx #15
        jmp vt_ask

; op 15: y makes the vote, N or Return asks again, Q leaves
vt_ckey jsr ed_state_in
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
_q      jmp vt_list
_n      lda #0
        sta e_tl
        sta e_tl+1
        sta vt_n
        jmp vt_askq
_y      jsr ed_load
        ldx #0                  ; the slot is built from the text
        txa
_z      sta VS,x
        inx
        bne _z
        sta sx
        sta fn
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
        sta VS+S_CR
        lda vt_sl
        jsr vt_save
        jmp vt_list
vt_bs   .byte S_Q, S_C, S_C+16, S_C+32, S_C+48, S_C+64, S_C+80, S_C+96, S_C+112
vt_lm   .byte 48, 15, 15, 15, 15, 15, 15, 15, 15

; ---------------------------------------------------------------- the notice after the logon (ops 11, 12)
; once per call: the newest open vote this caller has not voted on is offered
vt_note jsr ed_state_in
        ldx cur
        lda n_vote,x
        bne vt_nomail
        lda #1
        sta n_vote,x
        lda n_uidx,x
        beq vt_nomail
        lda #$FF
        sta t3                  ; the newest one found
        lda #0
        sta sl
_s      lda sl
        jsr vt_load
        bcs _e
        lda VS+S_ST
        cmp #1
        bne _n
        jsr vt_voted
        bne _n
        lda sl
        sta t3
_n      inc sl
        lda sl
        cmp #20
        bcc _s
_e      lda t3
        bmi vt_nomail
        sta vt_sl
        ldx cur
        lda #B_ED
        sta bstate,x
        lda #<vt_nw             ; "There is a new vote:"
        ldy #>vt_nw
        jsr ed_msg
        lda vt_sl
        jsr vt_load
        lda #<(VS+S_Q)
        ldy #>(VS+S_Q)
        jsr vt_pz
        lda #<vt_nv             ; "Vote now? (y/N)"
        ldy #>vt_nv
        ldx #12
        jmp vt_ask

; the new mail notice and the prompt (what came after the grid before the booth)
vt_nomail
        lda #OVL_MAIL
        sta ov_chain
        lda #13
        sta ov_chain+1
        clc
        rts

; op 12: y goes to the vote, anything else on to the mail notice
vt_nkey jsr ed_state_in
        lda lc
        and #$5F
        cmp #'Y'
        beq _y
        lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr vt_cr
        jsr ed_flush
        jsr ed_state_out
        jmp vt_nomail
_y      lda #0
        sta e_mode
        jmp vt_topic

n_prof  .null "PROF"
n_fn    .null "VOTES.BIN"

vt_mh   #named "VOTHEAD"
vt_mn   #named "VOTNONE"
vt_mk   #named "VOTKEYS"
vt_mt   #named "VOTTHEAD"
vt_p1   #named "VOTPK1"
vt_p2   #named "VOTPK2"
vt_rk1  #named "VOTRK1"
vt_rk2  #named "VOTRK2"
vt_dq   #named "VOTDELQ"
vt_md1  #named "VOTDENY"
vt_mf   #named "VOTFULL"
vt_mq   #named "VOTQ"
vt_c1   #named "VOTC1"
vt_c2   #named "VOTC2"
vt_mc   #named "VOTCONF"
vt_ms   #named "VOTSURE"
vt_nw   #named "VOTNEW"
vt_nv   #named "VOTNOW"
msg_flush = ed_flush
MSG_DEF = SCR_MBD           ; the messages are sections of the BOARDS module (system/boards/MODULE.TXT)
        .include "msg.inc"
