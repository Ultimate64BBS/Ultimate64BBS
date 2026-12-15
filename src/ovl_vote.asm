; ovl_vote.asm - VOTE.OVL, the voting booth (docs/voting-plan.md)
;
; VOTE (main menu V, everywhere VOTE) is "entry SHOWVOTE": the core runs GRID.OVL op 3, which sees the V of SHOWVOTE and chains here (op 8).
; After the WELCOME screen the core runs op 11 (welcome_next): a new topic is offered once per call, then the MAIN screen (main_top) follows.
; Like BBSL.OVL this runs in the editor's state (B_ED, the state page ED_ST) and asks for single keys (e_mode 3) or a line (e_mode 2): the op
; says which question the answer is for: 8 the list, 9 a key, 10 a typed number, 11 the logon notice, 12 its key, 13 the question of a new
; vote, 14 each choice, 15 "Are you sure? (y/N/Q)".
;
; The votes are one file, SYSTEM/VOTING/VOTES.BIN, 20 slots of 256 bytes (slot n at n*256): the slot is read into VS (TR_BASE + $100) and written back whole.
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
vt_ty    = ED_ST + $18          ; the ending being tried by vt_art
vt_nt    = ED_ST + $16          ; 1: the booth was entered from the logon notice (leaving it goes on to the MAIN screen)
vt_ed    = ED_ST + $14          ; 1: a vote is being edited (it keeps the slot and the maker; the counts start again)
vt_vc    = ED_ST + $19          ; what this caller voted on the topic on the screen (0: nothing)
vt_mc2   = ED_ST + $15          ; the maker of the vote being edited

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
vt_ol   .byte <(vt_begin-1), <(vt_key-1), <(vt_num-1), <(vt_note-1), <(vt_nkey-1), <(vt_relist-1)
vt_oh   .byte >(vt_begin-1), >(vt_key-1), >(vt_num-1), >(vt_note-1), >(vt_nkey-1), >(vt_relist-1)

; op 13: the list again (BBSM.OVL is done with a topic)
vt_relist
        jsr ed_state_in
        jmp vt_list

; ---------------------------------------------------------------- the slot file
; A slot is two pages of 256 bytes (slot n at n * 512): page 0 is the topic (VS), page 1 holds what each account voted (byte n = account n: 0 none,
; else the number of the choice): it is read for one byte only (vt_vget) and written for one byte only (vt_vset).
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
        asl a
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
        asl a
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
vt_vpos asl a
        ora #1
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
        lda vt_nt
        beq _gr
        jmp main_top
_gr     ldx cur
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
        jsr vt_art              ; the art of the booth (VOTING/_BBS/ENTRY.*), when there is one
vt_list jsr vt_wd
        lda #0
        sta vt_md
        sta sl
        sta rw
_s      lda sl
        cmp #20
        bcs _e
        jsr vt_load
        bcs _e
        lda VS+S_ST
        beq _n
        lda rw
        bne _hd
        lda #<vt_mh             ; "Current Topics (*=You have not voted)" (only when there is a topic)
        ldy #>vt_mh
        jsr ed_msg
_hd     jsr vt_row
        inc rw
_n      inc sl
        jmp _s
_e      lda rw
        bne _k
        lda #<vt_mn             ; "No topics to vote on yet."
        ldy #>vt_mn
        jsr ed_msg
        ldx cur
        lda n_level,x           ; no topic and no right to make one: nothing to do here, back to the main menu
        bne _ad
        jmp vt_quit
_ad     lda #<vt_mkn            ; "(New, Quit) Voting:"
        ldy #>vt_mkn
        bne _ak
_k      lda #<vt_mk             ; "(Topic #, List, New, Quit) Voting:"
        ldy #>vt_mk
_ak     ldx #9
        jmp vt_ask

; vt_row: the topic in VS, number sl + 1: a green * when it is open and this caller has not voted, the number, the topic
vt_row  lda VS+S_ST
        cmp #1
        bne _ns
        ldx cur
        lda n_uidx,x
        beq _ns
        lda sl
        jsr vt_vget
        bne _ns
        lda #<vt_msr
        ldy #>vt_msr
        jsr ed_msg
        jmp _nb
_ns     lda #' '
        jsr ed_pc
_nb     lda sl
        clc
        adc #1
        pha
        cmp #10
        bcs _t
        lda #' '
        jsr ed_pc
_t      pla
        ldx #0
        jsr vt_dec
        lda #'.'
        jsr ed_pc
        lda #' '
        jsr ed_pc
        lda #<(VS+S_Q)
        ldy #>(VS+S_Q)
        jsr vt_pz
        jmp vt_cr

; op 9: a key. vt_md says what it answers
vt_key  jsr ed_state_in
        jsr vt_wd
        lda vt_md
        beq _lk
        cmp #2
        bcc _vp
        beq _rk
        jmp vt_delkey           ; 3: Delete this topic?
_vp     jmp vt_pick             ; 1: the topic: the choices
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
        sta t2                  ; a digit: the number of a topic starts here, on the same line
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
        beq _qq
        cmp #'N'
        beq _aa
        cmp #'L'
        beq _ll
        jmp vt_keep
_ll     lda #<vt_tl             ; the key is answered with its word
        ldy #>vt_tl
        jsr vt_pz
        jmp vt_list
_aa     lda #<vt_ta
        ldy #>vt_ta
        jsr vt_pz
        jmp vt_add
_qq     lda #<vt_tq
        ldy #>vt_tq
        jsr vt_pz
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

; ---------------------------------------------------------------- a topic: the choices, the results (ops 9 with vt_md 1-3)
; vt_hdr: the screen is cleared, then Item, Topic and From of the topic in VS
vt_hdr  lda #<vt_i1
        ldy #>vt_i1
        jsr ed_msg
        lda vt_sl
        clc
        adc #1
        ldx #0
        jsr vt_dec
        lda #<vt_i2
        ldy #>vt_i2
        jsr ed_msg
        lda #<(VS+S_Q)
        ldy #>(VS+S_Q)
        jsr vt_pz
        lda #<vt_i3
        ldy #>vt_i3
        jsr ed_msg
        lda VS+S_CR
        jsr ur_get              ; the handle of the one who made it
        lda #<(ur_rec+2)
        ldy #>(ur_rec+2)
        ldx #16
        jmp vt_pad

; vt_topic: the topic vt_sl: its choices (the one this caller voted for marked) and "Your choice", or the results
vt_topic
        jsr vt_wd
        lda vt_sl
        jsr vt_load
        jsr vt_owner
        ldx cur
        lda n_uidx,x
        beq _res                ; no account: the results only
        lda VS+S_ST
        cmp #1
        bne _res                ; closed: the results
        lda vt_sl
        jsr vt_vget
        sta vt_vc
        jsr vt_hdr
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
_np     lda VS+S_N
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
_p      ldx #9
        jmp vt_ask
_res    jmp vt_results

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
vt_results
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
_nv     jsr vt_hdr
        jsr vt_sum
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
_d      lda #<vt_rk1            ; "Press any key to continue..."
        ldy #>vt_rk1
        ldx vt_ow
        beq _k
        lda #<vt_rk2            ; "(Edit, Delete, Close) or any key..."
        ldy #>vt_rk2
_k      ldx #9
        jmp vt_ask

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
        beq _q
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
_nc     cmp #'C'
        bne _v
        jmp vt_close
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
_l      jmp vt_list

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
_l      jmp vt_list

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

; vt_edit: the topic in VS is asked for again (the question, the choices); the counts and the voters start from nothing
vt_edit lda VS+S_CR
        sta vt_mc2
        lda #1
        sta vt_ed
        lda #20
        bne vt_go
; vt_add: a new topic (level 1 and up): BBSM.OVL asks for it
vt_add  ldx cur
        lda n_level,x
        bne _ok
        lda #<vt_md1            ; level 0: no
        ldy #>vt_md1
        jsr ed_msg
        jmp vt_keep
_ok     lda #19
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

; ---------------------------------------------------------------- the notice after the logon (ops 11, 12)
; once per call: the newest open vote this caller has not voted on is offered
vt_note jsr ed_state_in
        lda #0
        sta vt_nt
        sta vt_ed
        sta vt_md
        ldx cur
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
        lda sl
        jsr vt_vget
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
        lda #1
        sta vt_nt
        jmp vt_topic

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

n_prof  .null "SYSTEM/VOTING"
n_fn    .null "VOTES.BIN"

vt_co   .byte S_C, S_C+24, S_C+48, S_C+72, S_C+96, S_C+120, S_C+144, S_C+168   ; where the choices are in the slot
vt_mh   #named "VOTHEAD"
vt_mn   #named "VOTNONE"
vt_mk   #named "VOTKEYS"
vt_mkn  #named "VOTKEYN"
vt_ta   .null "New"
vt_tl   .null "List"
vt_tq   .null "Quit"
vt_msr  #named "VOTSTAR"
vt_i1   #named "VOTI1"
vt_i2   #named "VOTI2"
vt_i3   #named "VOTI3"
vt_pa   #named "VOTPA"
vt_yv   #named "VOTYV"
vt_uv   #named "VOTUV"
vt_rh   #named "VOTRH"
vt_rn   #named "VOTRN"
vt_p1   #named "VOTPK1"
vt_p2   #named "VOTPK2"
vt_p3   #named "VOTPK3"
vt_rk1  #named "VOTRK1"
vt_rk2  #named "VOTRK2"
vt_dq   #named "VOTDELQ"
vt_md1  #named "VOTDENY"
vt_nw   #named "VOTNEW"
vt_nv   #named "VOTNOW"
msg_flush = ed_flush
MSG_DEF = SCR_MBD           ; the messages are sections of the BOARDS module (system/boards/MODULE.TXT)
        .include "msg.inc"
