; ovl_vote.asm - VOTE.OVL, the voting booth (docs/voting-plan.md)
;
; A voting topic is a message of the base VOTING (the only base of the area VOTING); this overlay holds what is special about it: the choices, the vote,
; the results and the notice after the logon. The ops: 8 VOTE (main menu V, everywhere VOTE is "entry SHOWVOTE": GRID.OVL op 3 chains here): the caller
; goes into the area and its base as if he had typed 1 there; 9 a key (the choices, the results or "Delete?", by vt_md); 11 the logon notice, 12 its key
; (welcome_next in the core: the newest topic is offered once per call, then the MAIN screen (main_top) follows); 13 BBSM.OVL is done (the prompt); 15 MSGS2.OVL
; posted a topic: BBSM.OVL asks for its choices; 16 V: the vote on the message read last (cm), as the command (entry SHOWVOTEV) or the key V of MSGS5.OVL.
; Like BBSL.OVL this runs in the editor's state (B_ED, the state page ED_ST) and asks for single keys (e_mode 3).
;
; The vote of message n is the file V<n as four hex digits>.VOT in the _BBS folder of the base, two pages of 256 bytes: page 0 is read into VS (TR_BASE + $100) and
; written back whole; page 1 holds what each account voted, one byte each (vt_vget, vt_vset).
;   0 status (0 not a vote, 1 open, 2 closed)  1 account that made it  2 choices (2-8)  4 the question (the subject of the message: 47 + zero)
;   52 eight choices of 24 (23 + zero)  244 eight counts (one byte each: there are at most 255 accounts)
; An account votes once, and may change its vote. The results are shown after the vote (or when the vote is closed). Level 1 and up make a topic (the write
; level of the base); the one who made it and the sysop (level 3) close, edit or delete it. The texts are sections of the BOARDS module (VOT*): no section is
; said while a slot is in VS.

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

vt_sl    = ED_ST + $10          ; (unused: the vote is the message vt_mm)
vt_md    = ED_ST + $11          ; 0 the list, 1 a vote is being cast, 2 the results are shown, 3 "Delete this vote?"
vt_n     = ED_ST + $12          ; the choices typed so far (a new vote), or the choices of the vote being cast
vt_ow    = ED_ST + $13          ; 1: this caller made the vote on the screen, or is the sysop
vt_ty    = ED_ST + $18          ; the ending being tried by vt_art
vt_ed    = ED_ST + $14          ; 1: a vote is being edited (it keeps the slot and the maker; the counts start again)
vt_vc    = ED_ST + $19          ; what this caller voted on the topic on the screen (0: nothing)
vt_mc2   = ED_ST + $15          ; the maker of the vote being edited
vt_mm    = ED_ST + $1A          ; the message the vote belongs to (its file is V<hex>.VOT in the base's _BBS)

t1      = PF_SCRATCH + 9
t2      = PF_SCRATCH + 10
pw      = PF_SCRATCH + 11       ; the line width
t3      = PF_SCRATCH + 14
t4      = PF_SCRATCH + 15
pf      = PF_SCRATCH + 28       ; the tenth of a percent / the page of a write
sm      = PF_SCRATCH + 29       ; the votes cast
vt_val  = PF_SCRATCH + 30       ; what the caller voted (written by vt_vset)
aw      = PF_SCRATCH + 31       ; the width of an answer in the results
ip      = PF_SCRATCH + 32
rl      = PF_SCRATCH + 33
rh      = PF_SCRATCH + 34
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

VS      = $9800                 ; the slot (page 0) and its voters (page 1): above the module bundle that the messages are read into (TR_BASE .. $89FF)
S_ST    = 0
S_CR    = 1
S_N     = 2
S_Q     = 4
S_C     = 52                    ; eight choices of 24 (23 + zero)
S_CNT   = 244                   ; eight counts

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
vt_ol   .byte <(vt_begin-1), <(vt_key-1), <(vt_relist-1), <(vt_note-1), <(vt_nkey-1), <(vt_relist-1), <(vt_relist-1), <(vt_opts-1), <(vt_vote-1), <(vt_vres-1), <(vt_home-1), <(vt_emback-1)
vt_oh   .byte >(vt_begin-1), >(vt_key-1), >(vt_relist-1), >(vt_note-1), >(vt_nkey-1), >(vt_relist-1), >(vt_relist-1), >(vt_opts-1), >(vt_vote-1), >(vt_vres-1), >(vt_home-1), >(vt_emback-1)

; op 13: BBSM.OVL is done with the choices: the prompt of the base
vt_relist
        jsr ed_state_in
        jmp vt_quit

; op 15: MSGS2.OVL posted a voting topic (the message is the one read last, its subject is in e_sub): BBSM.OVL asks for the choices
vt_opts jsr ed_state_in
        jsr vt_cm
        lda #19
        bne vt_go

; op 16 / 17: VOTEV.OVL showed the heading of the message read last (cm): its choices (16), or the results (17)
vt_vres ldy #1
        .byte $2C
vt_vote ldy #0
        sty fr
        jsr vt_init
        jsr vt_cm
        lda #0
        jsr vt_load
        bcs _n
        lda VS+S_ST
        bne _t
_n      lda #<vt_nt             ; "That message is not a vote."
        ldy #>vt_nt
        jsr ed_msg
        jmp vt_quit
_t      lda fr
        bne _r
        jmp vt_topic2
_r      jmp vt_results2
fr      = PF_SCRATCH + 35

; op 18: Q in the base: the area and the base are one place, so the caller goes to the main menu
vt_home ldx cur
        lda #0
        sta n_fold,x
        sta n_area,x
        jsr set_area_name
        jmp main_top

; vt_cm: vt_mm = the message read last (cm, rg_pw + 2 of the node)
vt_cm   lda cur
        asl a
        asl a
        asl a
        asl a
        adc cur
        tax
        lda rg_pw+2,x
        sta vt_mm
        lda rg_pw+3,x
        sta vt_mm+1
        rts

; ---------------------------------------------------------------- the slot file
; The file of a vote is two pages of 256 bytes: page 0 is the topic (VS), page 1 holds what each account voted (byte n = account n: 0 none,
; else the number of the choice): it is read for one byte only (vt_vget) and written for one byte only (vt_vset).
; vt_open: A = DA_READ / DA_WRITE / DA_CREATE -> VOTES.BIN opened. C=1: not there
vt_open pha
        jsr vt_fn
        lda #<n_prof
        ldy #>n_prof
        jsr dos_dir
        pla
        bcs _r
        ldx #<n_fn
        ldy #>n_fn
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
        lda #DA_READ
        jsr vt_open
        bcc _o
        pla
        rts
_o      pla
        lda #0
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
        ldx #0
_c      lda uci_resp,x
        sta VS,x
        inx
        bne _c
        clc
        rts
_no     sec
        rts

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
        lda #0
        tax
_z      sta VS+256,x
        inx
        bne _z
        inc pf
        lda #>(VS+256)
        jsr vt_wr
_c      jmp dos_close

; vt_fn: n_fn = V<the message number as four hex digits>.VOT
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
_s      sta n_fn,x
        inx
        rts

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

; vt_vpos: A = the slot: the file is open and positioned on this account's byte in page 1
vt_vpos lda #1
        sta dos_pos+1
        ldx cur
        lda n_uidx,x
        sta dos_pos
        lda #0
        sta dos_pos+2
        sta dos_pos+3
        jmp dos_seek

; vt_vget: A = the slot -> A = what this caller voted there (0: nothing)
vt_vget pha
        lda #DA_READ
        jsr vt_open
        bcc _o
        pla
        lda #0
        rts
_o      pla
        jsr vt_vpos
        lda #1
        ldx #0
        jsr dos_read
        lda uci_resp_len
        beq _z
        lda uci_resp
_z      pha
        jsr dos_close
        pla
        rts

; vt_vset: A = the slot, vt_val = what this caller voted
vt_vset pha
        lda #DA_WRITE
        jsr vt_open
        pla
        jsr vt_vpos
        lda #<vt_val
        sta dos_dp
        lda #>vt_val
        sta dos_dp+1
        lda #1
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        jmp dos_close

; vt_sum: A = the votes cast on the vote in VS
vt_sum  lda #0
        ldx #7
_l      clc
        adc VS+S_CNT,x
        dex
        bpl _l
        rts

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
        lda vt_md
        cmp #5
        bne _np
        jsr vt_load             ; the name of the topic is already there: it can be changed or accepted with Return
        ldx #0
_pf     lda VS+S_Q,x
        beq _np
        sta e_line,x
        inc e_len
        stx t3
        jsr ed_pc
        ldx t3
        inx
        cpx #46
        bcc _pf
_np     jsr ed_flush
        jmp ed_state_out

; vt_keep: the same question again (the key was not one of those asked for)
vt_keep jsr ed_flush
        jmp ed_state_out

; vt_quit: the area's prompt (Voting)
vt_quit lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr ed_flush
        jsr ed_state_out
        jmp to_prompt

; vt_init: the state page is cleared and the node is in the editor's state
vt_init jsr ed_state_in
        ldx #0
        txa
_z      sta ED_ST,x
        inx
        cpx #$40
        bcc _z
        ldx cur
        lda #B_ED
        sta bstate,x
        rts

; vt_enter: the caller is in the area VOTING (its commands: L, N, a number, ?, Q), when the board has it
vt_enter
        lda #<vt_an
        ldy #>vt_an
        jsr ar_find
        bcs _r
        ldx cur
        sta n_area,x
        lda #0
        sta n_fold,x
        jmp set_area_name
_r      rts
vt_an   .null "VOTING"

; ---------------------------------------------------------------- the booth (op 8)
; VOTE (main menu V): the caller goes into the area VOTING and its only base, as if he had typed 1 there
vt_begin
        jsr vt_init
        jsr vt_enter
        jsr vt_art              ; the art of the booth (VOTING/_BBS/ENTRY.*), when there is one
        lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr ed_flush
        jsr ed_state_out
        lda #'1'
        sta cmd_arg
        lda #0
        sta cmd_arg+1
        lda #1
        sta cmd_alen
        jmp area_select

; op 9: a key. vt_md says what it answers
vt_key  jsr ed_state_in
        jsr vt_wd
        lda vt_md
        cmp #5
        bne _n5
        jmp vt_tkey
_n5     cmp #4
        bne _n4
        jmp vt_ekey
_n4     cmp #2
        bcc _vp
        beq _rk
        jmp vt_delkey           ; 3: Delete this topic?
_vp     jmp vt_pick             ; 1: the topic: the choices
_rk     jmp vt_reskey           ; 2: the results

; ---------------------------------------------------------------- a topic: the choices, the results (ops 9 with vt_md 1-3)
; vt_topic, vt_results: VOTEV.OVL shows the heading (Item, Topic, From, Date), then VOTE.OVL goes on at op 16 (vt_topic2) or 17 (vt_results2)
vt_topic
        ldy #2
        .byte $2C
vt_results
        ldy #3
        lda #OVL_VOTEV
        sta ov_chain
        sty ov_chain+1
        clc
        rts

; vt_topic: the topic vt_sl: its choices (the one this caller voted for marked) and "Your choice", or the results
vt_topic2
        jsr vt_wd
        lda vt_sl
        jsr vt_load
        jsr vt_owner
        ldx cur
        lda n_uidx,x
        beq _res                ; no account: the results only
        lda VS+S_ST
        cmp #1
        beq _op
        lda vt_ow
        beq _res                ; closed: the results (the one who made it, and the sysop, can open it again: C)
_op
        lda vt_sl
        jsr vt_vget
        sta vt_vc
        lda #<vt_pa             ; "#:Possible Answers"
        ldy #>vt_pa
        jsr ed_msg
        lda #0
        sta t3
_k      lda t3
        cmp VS+S_N
        bcs _d
        lda pw
        cmp #60
        bcc _l                  ; (40 columns: one choice on each row)
        lda t3
        and #1
        bne _r
_l      jsr vt_cr
        lda #' '
        jsr ed_pc
        jsr vt_mark
        lda #' '
        jsr ed_pc
        lda #' '
        jsr ed_pc
        lda #' '
        jsr ed_pc
        jmp _c
_r      jsr vt_mark
        lda #' '
        jsr ed_pc
_c      lda t3
        clc
        adc #'1'
        jsr ed_pc
        lda #':'
        jsr ed_pc
        lda pw
        cmp #60
        bcc _pl
        lda t3
        and #1
        bne _pl
        ldx t3                  ; the left one of two: padded to the second column
        lda vt_co,x
        ldy #>VS
        ldx #36
        jsr vt_pad
        jmp _nx
_pl     ldx t3
        lda vt_co,x
        ldy #>VS
        jsr vt_pz
_nx     inc t3
        jmp _k
_d      lda vt_vc
        beq _np
        lda #<vt_yv             ; "Your Vote: " and the choice
        ldy #>vt_yv
        jsr ed_msg
        ldx vt_vc
        dex
        lda vt_co,x
        ldy #>VS
        jsr vt_pz
_np     lda VS+S_ST
        cmp #2
        bne _nc
        lda #<vt_cl             ; "This topic is closed."
        ldy #>vt_cl
        jsr ed_msg
_nc     lda VS+S_N
        sta vt_n
        lda #1
        sta vt_md
        lda #<vt_p1             ; "Your choice (1-"
        ldy #>vt_p1
        jsr ed_msg
        lda vt_n
        ldx #0
        jsr vt_dec
        lda #<vt_p2             ; "): "
        ldy #>vt_p2
        ldx vt_ow
        beq _p
        lda #<vt_p3             ; ", Edit, Delete, Close): "
        ldy #>vt_p3
        ldx VS+S_ST
        cpx #2
        bne _p
        lda #<vt_p4             ; ", Edit, Delete, Open): " (it is closed)
        ldy #>vt_p4
_p      ldx #9
        jmp vt_ask
_res    jmp vt_results2

; vt_mark: a green * when the choice t3 is the one this caller voted for, else a blank
vt_mark lda t3
        clc
        adc #1
        cmp vt_vc
        bne _s
        lda #<vt_msr
        ldy #>vt_msr
        jmp ed_msg
_s      lda #' '
        jmp ed_pc

; vt_results: Item, Topic, From; the share of the accounts that voted; each choice that got a vote: its count and percent
vt_results2
        jsr vt_wd
        lda #2
        sta vt_md
        lda vt_sl
        jsr vt_load
        jsr vt_owner
        lda #0
        sta vt_vc
        ldx cur
        lda n_uidx,x
        beq _nv
        lda vt_sl
        jsr vt_vget
        sta vt_vc
_nv     jsr vt_sum
        sta sm
        lda #<vt_uv             ; "Users voting: "
        ldy #>vt_uv
        jsr ed_msg
        lda ur_n
        sta tot
        lda sm
        sta t4
        jsr vt_pct
        jsr vt_pp
        lda sm
        sta tot
        ldx #41                 ; the width of an answer: 40 columns have less room
        lda pw
        cmp #60
        bcs _a
        ldx #16
_a      stx aw
        lda #<vt_rh             ; "#:Possible Answers   :Votes:Percent"
        ldy #>vt_rh
        ldx pw
        cpx #60
        bcs _h
        lda #<vt_rn
        ldy #>vt_rn
_h      jsr ed_msg
        lda #0
        sta t3
_r      lda t3
        cmp VS+S_N
        bcs _d
        ldx t3
        lda VS+S_CNT,x
        beq _nr                 ; (a choice nobody voted for is not listed)
        sta t4
        jsr vt_cr
        lda #' '
        jsr ed_pc
        jsr vt_mark
        lda #' '
        jsr ed_pc
        lda #' '
        jsr ed_pc
        lda #' '
        jsr ed_pc
        lda t3
        clc
        adc #'1'
        jsr ed_pc
        lda #':'
        jsr ed_pc
        ldx t3
        lda vt_co,x
        ldy #>VS
        ldx aw
        jsr vt_pad
        lda #':'
        jsr ed_pc
        lda #' '
        jsr ed_pc
        lda #' '
        jsr ed_pc
        lda t4
        ldx #1
        jsr vt_dec
        lda #':'
        jsr ed_pc
        jsr vt_pct
        jsr vt_pp
_nr     inc t3
        jmp _r
_d      jsr vt_cr               ; (a blank line, then the prompt of the base: no key is asked for)
        jmp vt_quit

; vt_pct: t4 = a count, tot = what it is a share of -> A = the percent, pf = the tenth
vt_pct  lda #0
        sta pf
        sta t1
        sta t2
        lda tot
        beq _z
        ldx #100
_m      clc
        lda t1
        adc t4
        sta t1
        bcc _mn
        inc t2
_mn     dex
        bne _m
        ldx #0
_d      lda t2                  ; subtract tot while count * 100 >= tot: x = the percent, t1 = what is left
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
_e      stx ip
        lda #0                  ; the tenth: what is left * 10 / tot
        sta rl
        sta rh
        ldx #10
_t      clc
        lda rl
        adc t1
        sta rl
        bcc _tn
        inc rh
_tn     dex
        bne _t
        ldx #0
_f      lda rh
        bne _fs
        lda rl
        cmp tot
        bcc _fe
_fs     lda rl
        sec
        sbc tot
        sta rl
        bcs _fn
        dec rh
_fn     inx
        bne _f
_fe     stx pf
        lda ip
        rts
_z      lda #0
        rts

; vt_pp: A = the percent, pf = its tenth: "XXX.D %"
vt_pp   ldx #1
        jsr vt_dec
        lda #'.'
        jsr ed_pc
        lda pf
        ora #'0'
        jsr ed_pc
        lda #' '
        jsr ed_pc
        lda #'%'
        jmp ed_pc

; vt_pick: a key while the choices are shown: 1-n votes, Q leaves, E D C for the one who made the topic
vt_pick lda lc
        cmp #13
        bne _e
        jmp vt_results          ; ENTER: the results
_e
        cmp #$1B
        beq _q
        and #$5F
        cmp #'Q'
        beq _q
        ldx vt_ow
        beq _v
        cmp #'E'
        bne _nd
        jmp vt_edit
_nd     cmp #'D'
        bne _nc
        jmp vt_delask
_nc     cmp #'O'                ; Open (the prompt of a closed topic) and Close do the same: the other one
        beq _cl
        cmp #'C'
        bne _v
_cl     jmp vt_close
_v      lda lc
        sec
        sbc #'1'
        cmp vt_n
        bcs _k
        sta t3                  ; the choice
        lda vt_sl
        jsr vt_load
        lda VS+S_ST
        cmp #1
        bne _go
        lda vt_sl
        jsr vt_vget
        sta t2                  ; what was voted before (0: nothing)
        lda t3
        clc
        adc #1
        cmp t2
        beq _go                 ; the same choice again: nothing changes
        sta vt_val
        lda t2
        beq _nn
        tax
        dex
        dec VS+S_CNT,x          ; a vote that is changed leaves its old choice
_nn     ldx t3
        inc VS+S_CNT,x
        lda vt_sl
        ldx #0
        jsr vt_save
        lda vt_sl
        jsr vt_vset
_go     jmp vt_results
_k      jmp vt_keep
_q      lda vt_vc
        beq _l
        jmp vt_results
_l      jmp vt_quit

; vt_reskey: a key on the results page: E D C for the one who made the topic, any other key goes back to the list
vt_reskey
        ldx vt_ow
        beq _l
        lda lc
        and #$5F
        cmp #'E'
        bne _d
        jmp vt_edit
_d      cmp #'D'
        bne _c
        jmp vt_delask
_c      cmp #'C'
        bne _l
        jmp vt_close
_l      jmp vt_quit

; vt_close: Close or open again: the voting stops, the results stay
vt_close
        lda vt_sl
        jsr vt_load
        lda VS+S_ST
        eor #3
        sta VS+S_ST
        lda vt_sl
        ldx #0
        jsr vt_save
        jmp vt_topic

; vt_delask: "Delete this topic?"
vt_delask
        lda #3
        sta vt_md
        lda #<vt_dq
        ldy #>vt_dq
        ldx #9
        jmp vt_ask

; vt_edit: the edit menu (E at the choices): T the name of the topic, M its text (the line editor, MSGS3.OVL op 35), O its options (BBSM.OVL ops 24-29)
vt_edit lda #4
        sta vt_md
        lda #<vt_em             ; "Edit: Topic, Message, Options, Quit: "
        ldy #>vt_em
        ldx #9
        jmp vt_ask
; vt_ekey: the key of the edit menu
vt_ekey lda lc
        and #$5F
        cmp #'O'
        beq _o
        cmp #'M'
        beq _m
        cmp #'T'
        beq _t
        jmp vt_topic            ; (any other key: the topic again)
_t      lda #5
        sta vt_md
        lda #<vt_nq             ; "New topic name: "
        ldy #>vt_nq
        ldx #9
        jmp vt_line
_o      lda #24
        bne vt_go
_m      jsr vt_quitst
        lda #OVL_MSGS3
        sta ov_chain
        lda #35
        sta ov_chain+1
        clc
        rts
; vt_tkey: the new name typed (vt_md 5): the question of the vote and the title of the message are changed (MSGS3.OVL op 36)
vt_tkey lda #0
        sta e_mode
        lda e_len
        beq _b                  ; (nothing typed: the name stays)
        cmp #47
        bcc _l
        lda #46
_l      sta t3
        ldx #0
_c      lda e_line,x
        sta e_sub,x
        inx
        cpx t3
        bcc _c
        lda #0
        sta e_sub,x
        lda #0
        jsr vt_load
        ldx #0
_q      lda e_sub,x
        sta VS+S_Q,x
        beq _w
        inx
        cpx #47
        bcc _q
_w      lda #0
        sta VS+S_Q+47
        ldx #0
        jsr vt_save
        jsr ed_flush
        jsr ed_state_out
        lda #OVL_MSGS3
        sta ov_chain
        lda #36
        sta ov_chain+1
        clc
        rts
_b      jmp vt_edit
vt_quitst
        lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        rts
; op 19: the edit menu again (an option was changed, the text was saved)
vt_emback
        jsr vt_init
        jsr vt_cm
        jmp vt_edit
vt_go   pha                     ; BBSM.OVL op 19 (new) or 20 (edit): the questions, the answers, the slot
        jsr ed_flush
        jsr ed_state_out
        pla
        ldx #OVL_BBSM
        jmp ov_run

; vt_delkey: y deletes the topic (the slot is free again), any other key goes back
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
        ldx #0
        jsr vt_save
        jmp vt_quit
_n      cmp #'N'
        beq _b
        lda lc
        cmp #13
        beq _b
        cmp #$1B
        beq _b
        jmp vt_keep
_b      jmp vt_topic

; ---------------------------------------------------------------- the notice after the logon (ops 11, 12)
; once per call: the newest open vote this caller has not voted on is offered
vt_note jsr ed_state_in
        lda #0
        sta vt_ed
        sta vt_md
        ldx cur
        lda n_uidx,x
        beq vt_nomail
        jsr vt_newest           ; the newest topic of the base (vt_mm)
        lda vt_mm
        ora vt_mm+1
        beq vt_nomail
        lda #0
        jsr vt_load
        bcs vt_nomail
        lda VS+S_ST
        cmp #1
        bne vt_nomail
        lda #0
        jsr vt_vget
        bne vt_nomail
        ldx cur
        lda #B_ED
        sta bstate,x
        lda #<vt_nw             ; "There is a new vote:"
        ldy #>vt_nw
        jsr ed_msg
        lda #<(VS+S_Q)
        ldy #>(VS+S_Q)
        jsr vt_pz
        lda #<vt_nv             ; "Go and vote? (y/N)"
        ldy #>vt_nv
        ldx #12
        jmp vt_ask

; vt_newest: vt_mm = the newest root of the base (BASE.INF: the next number and the newest root, five hex digits each), 0 when there is none
vt_newest
        lda #0
        sta vt_mm
        sta vt_mm+1
        lda #<n_prof
        ldy #>n_prof
        jsr dos_dir
        bcs _r
        lda #DA_READ
        ldx #<n_bi
        ldy #>n_bi
        jsr dos_open
        bcs _r
        lda #12
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #11
        bcc _c
        ldx #7                  ; the last four of the five digits
_h      lda uci_resp,x
        cmp #'A'
        bcc _d
        sbc #7
_d      and #15
        asl vt_mm
        rol vt_mm+1
        asl vt_mm
        rol vt_mm+1
        asl vt_mm
        rol vt_mm+1
        asl vt_mm
        rol vt_mm+1
        ora vt_mm
        sta vt_mm
        inx
        cpx #11
        bcc _h
_c      jmp dos_close
_r      rts

; the MAIN screen (and then the prompt)
vt_nomail
        jmp main_top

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
        jmp vt_begin

; vt_art: VOTING/_BBS/ENTRY.ANS (ANSI; the board's own LOCAL folder first, then SYSTEM/VOTING/_BBS), .P80 then .P40 (PETSCII; 40 columns: .P40 only), then .ASC: shown when the booth is entered
vt_art  ldx #11
_d      lda vt_dn,x
        sta sc_dir,x
        dex
        bpl _d
        lda #11
        sta sc_dlen2
        ldx cur
        ldy #15
        lda nterm,x
        cmp #TERM_ANSI
        bne _p
        ldy #0
        beq _t
_p      cmp #TERM_PET
        bne _t
        ldy #10
        lda ncols,x
        cmp #60
        bcc _t
        ldy #5
_t      sty vt_ty
_try    ldx #4
_e      lda vt_en,x
        sta sc_name,x
        dex
        bpl _e
        ldx vt_ty
        ldy #5
_s      lda vt_sf,x
        sta sc_name,y
        beq _sd
        inx
        iny
        bne _s
_sd     sty sc_nlen
        jsr scr_dyn
        bcc _got
        lda vt_ty
        cmp #15
        beq _none
        cmp #5
        bne _a
        lda #10
        bne _n
_a      lda #15
_n      sta vt_ty
        bne _try
_got    lda vt_ty
        cmp #15
        beq _nr
        lda #1                  ; an override of ANSI or PETSCII goes out untouched
        sta raw
_nr     ldx cur
        lda bstate,x
        sta want
        lda #1
        sta fromb
        jsr begin_screen
        jsr run_sync
        lda #0
        sta raw
        jmp vt_cr               ; (the art has no line end of its own)
_none   rts
vt_dn   .null "VOTING/_BBS"
vt_en   .text "ENTRY"
vt_sf   .null ".ANS"
        .null ".P80"
        .null ".P40"
        .null ".ASC"

n_prof  .null "PROF/VOTING/VOTING/_BBS"
n_fn    .null "V0000.VOT"
n_bi    .null "BASE.INF"

vt_co   .byte S_C, S_C+24, S_C+48, S_C+72, S_C+96, S_C+120, S_C+144, S_C+168   ; where the choices are in the slot
vt_mh   #named "VOTHEAD"
vt_mn   #named "VOTNONE"
vt_msr  #named "VOTSTAR"
vt_pa   #named "VOTPA"
vt_yv   #named "VOTYV"
vt_uv   #named "VOTUV"
vt_rh   #named "VOTRH"
vt_rn   #named "VOTRN"
vt_p1   #named "VOTPK1"
vt_p2   #named "VOTPK2"
vt_p3   #named "VOTPK3"
vt_p4   #named "VOTPK4"
vt_cl   #named "VOTCLS"
vt_dq   #named "VOTDELQ"
vt_nt   #named "VOTNOTV"
vt_em   #named "VOTEMN"
vt_nq   #named "VOTENQ"
vt_nw   #named "VOTNEW"
vt_nv   #named "VOTNOW"
msg_flush = ed_flush
MSG_DEF = SCR_MBD           ; the messages are sections of the BOARDS module (system/boards/MODULE.TXT)
        .include "msg.inc"
