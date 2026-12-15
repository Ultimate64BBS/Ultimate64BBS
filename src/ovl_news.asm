; ovl_news.asm - NEWS.OVL, the news (docs/news-plan.md)
;
; The news is the message base NEWS, the only base of the area NEWS (read level 0, write level 3: the sysop posts). N / NEWS at the main menu goes straight into it
; (op 3, as VOTE.OVL op 8 does for the voting booth); its art is NEWS/_BBS/ENTRY.*. After the logon (the core calls op 1 first, VOTE.OVL op 11 follows): a caller with
; an account who has not read all of it is told "News: n unread. Read now? (y/N)" (op 2 takes the key). n is the newest message number less the caller's pointer
; (PROF/USERS/<account>/NEWS.PTR, five hex digits, kept by the reader): a message killed since is counted too.
; Like VOTE.OVL this runs in the editor's state (B_ED, the state page ED_ST) and asks through the editor's key mode (mode 3, e_ovl = this overlay, e_step = the op).

        .enc "none"
        .include "states.asm"
        .include "msgmac.inc"
OVL_BASE = $E000
        .include "edvars.asm"

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp nw_entry
ED_COLOR = 1
        .include "edmin.asm"

vt_ty    = ED_ST + $18          ; the ending being tried by vt_art

t1      = PF_SCRATCH + 9
t2      = PF_SCRATCH + 10
t3      = PF_SCRATCH + 14
t4      = PF_SCRATCH + 15
pw      = PF_SCRATCH + 11       ; the line width
nw_v    = PF_SCRATCH + 40       ; a hex number read (word)
nw_t    = PF_SCRATCH + 42       ; the newest message number (word)
nw_c    = PF_SCRATCH + 44       ; the unread count

nw_entry
        lda #>(ov_clc-1)        ; the ops end with rts into the core
        pha
        lda #<(ov_clc-1)
        pha
        ldx ovl_op
        lda nw_oh-1,x           ; the op's routine: its address - 1 is pushed, the rts below runs it
        pha
        lda nw_ol-1,x
        pha
        rts
nw_ol   .byte <(nw_note-1), <(nw_key-1), <(vt_begin-1)
nw_oh   .byte >(nw_note-1), >(nw_key-1), >(vt_begin-1)

; ---------------------------------------------------------------- op 1: the notice after the logon
nw_note ldx cur
        lda n_uidx,x
        beq nw_next             ; (no account: nothing to count)
        jsr nw_count
        beq nw_next
        sta nw_c
        jsr vt_init
        lda #<nw_m1             ; "News: "
        ldy #>nw_m1
        jsr ed_msg
        lda nw_c
        ldx #0
        jsr vt_dec
        lda #<nw_m2             ; " unread. Read now? (y/N)"
        ldy #>nw_m2
        ldx #2
        jmp vt_ask

; nw_next: on to VOTE.OVL op 11 (a new vote is offered), then the MAIN screen
nw_next lda #OVL_VOTE
        sta ov_chain
        lda #11
        sta ov_chain+1
        clc
        rts

; op 2: y goes into the news, anything else on to the vote notice
nw_key  jsr ed_state_in
        lda lc
        and #$5F
        cmp #'Y'
        bne _n
        lda #0
        sta e_mode
        jmp vt_begin
_n      lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr vt_cr
        jsr ed_flush
        jsr ed_state_out
        jmp nw_next

; nw_count: A = the messages this caller has not read (0 when none; 255 at most), the Z flag set for none
nw_count
        lda #<nw_pb             ; the newest message: BASE.INF (the next number first, five hex digits)
        ldy #>nw_pb
        jsr dos_dir
        bcs _z
        lda #DA_READ
        ldx #<nw_bi
        ldy #>nw_bi
        jsr dos_open
        bcs _z
        lda #5
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #5
        bcs _o
        jsr dos_close
        jmp _z
_o      ldx #1
        jsr nw_hex
        jsr dos_close
        lda nw_v                ; the next number less one
        sec
        sbc #1
        sta nw_t
        lda nw_v+1
        sbc #0
        sta nw_t+1
        bcc _z
        jsr nw_ptr              ; the pointer: nw_v (0 when there is none)
        lda nw_t
        sec
        sbc nw_v
        tax
        lda nw_t+1
        sbc nw_v+1
        bcc _z
        bne _m                  ; (more than 255)
        txa
        rts
_m      lda #255
        rts
_z      lda #0
        rts

; nw_ptr: nw_v = the last message this caller read in the news
nw_ptr  lda #0
        sta nw_v
        sta nw_v+1
        ldx cur
        lda n_uidx,x
        ldx #'0'-1
_h      inx
        sec
        sbc #100
        bcs _h
        adc #100
        stx nw_up+11
        ldx #'0'-1
_t      inx
        sec
        sbc #10
        bcs _t
        adc #10
        stx nw_up+12
        ora #'0'
        sta nw_up+13
        lda #<nw_up
        ldy #>nw_up
        jsr dos_dir
        bcs _r
        lda #DA_READ
        ldx #<nw_pf
        ldy #>nw_pf
        jsr dos_open
        bcs _r
        lda #5
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #5
        bcc _c
        ldx #1
        jsr nw_hex
_c      jmp dos_close
_r      rts

; nw_hex: four hex digits at uci_resp,x -> nw_v
nw_hex  lda #0
        sta nw_v
        sta nw_v+1
        ldy #4
_h      lda uci_resp,x
        cmp #'A'
        bcc _d
        sbc #7
_d      and #15
        asl nw_v
        rol nw_v+1
        asl nw_v
        rol nw_v+1
        asl nw_v
        rol nw_v+1
        asl nw_v
        rol nw_v+1
        ora nw_v
        sta nw_v
        inx
        dey
        bne _h
        rts

; ---------------------------------------------------------------- the news (op 3)
; NEWS (main menu N): the caller goes into the area NEWS and its only base, as if he had typed 1 there
vt_begin
        jsr vt_init
        jsr vt_enter
        jsr vt_art              ; the art of the news (NEWS/_BBS/ENTRY.*), when there is one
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

; vt_enter: the caller is in the area NEWS (its commands: L, N, a number, ?, Q), when the board has it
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
vt_an   .null "NEWS"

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
        lda #OVL_NEWS
        sta e_ovl
        lda t3
        ldy t4
        jsr ed_msg
        jsr ed_flush
        jmp ed_state_out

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

; vt_art: NEWS/_BBS/ENTRY.ANS (ANSI; the board's own LOCAL folder first, then SYSTEM/NEWS/_BBS), .P80 then .P40 (PETSCII; 40 columns: .P40 only), then .ASC: shown when the booth is entered
vt_art  ldx #9
_d      lda vt_dn,x
        sta sc_dir,x
        dex
        bpl _d
        lda #9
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
vt_dn   .null "NEWS/_BBS"
vt_en   .text "ENTRY"
vt_sf   .null ".ANS"
        .null ".P80"
        .null ".P40"
        .null ".ASC"

nw_pb   .null "PROF/NEWS/NEWS/_BBS"
nw_bi   .null "BASE.INF"
nw_up   .null "PROF/USERS/000"
nw_pf   .null "NEWS.PTR"
nw_m1   #named "NEWN1"
nw_m2   #named "NEWN2"
msg_flush = ed_flush
MSG_DEF = SCR_MBD           ; the messages are sections of the BOARDS module (system/boards/MODULE.TXT)
        .include "msg.inc"
