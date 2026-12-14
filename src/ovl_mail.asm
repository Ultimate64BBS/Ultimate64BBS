; ovl_mail.asm - mail and feedback, an overlay (see docs/overlay.md)
;
; One file per message in LOCAL/USERS/<account, 3 digits>/MAIL: M<number, 5 hex digits>.TXT, written by this
; overlay from what the line editor (ED.OVL) collected: the first lines are From:, Date:, Subj:, a blank line, then
; the text (CR after every line). NEXT holds the number the next message gets (one per account), PTR the last one read.
;
; The editor and this overlay hand over to each other through the core (ov_chain): the editor's state page
; (REU bank 12, ED_ST in the window) carries what they share. ovl_op:
;   1 W: ask who to      2 the "To" line is typed     3 the subject is typed (then the editor starts)
;   4 F: feedback to account 1: "Want to leave feedback?"    5 its answer (a key in lc)
;   9 the editor saved: deliver    10 R: read mail    11 a key while reading (lc)

        .enc "none"
        .include "states.asm"
        .include "msgmac.inc"
OVL_BASE = $E000
ED_ST    = $EE00
EOB      = $EF00
ED_BANK  = 12
UR_FLAGS = 0
e_mode   = ED_ST+0
e_len    = ED_ST+1
e_cols   = ED_ST+2
e_tl     = ED_ST+4
e_line   = ED_ST+$40
e_pur    = ED_ST+$90
e_to     = ED_ST+$91
e_step   = ED_ST+$92
e_sub    = ED_ST+$A0

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ml_entry

ml_entry:
        jsr ml_main
        clc
        rts
ml_main lda #0
        sta m_oi
        lda ovl_op
        cmp #1
        beq ml_write
        cmp #2
        beq ml_to
        cmp #3
        beq ml_subj
        cmp #4
        beq ml_fb
        cmp #5
        beq ml_fbkey
        cmp #9
        beq ml_deliver
        cmp #10
        beq ml_rstart
        cmp #11
        beq ml_rkey
        cmp #12
        beq ml_notice
        cmp #13
        beq ml_logon
        rts

; --- the state page in the REU ---
m_reu   lda cur
        asl a
        asl a
        asl a
        asl a
        asl a
        sta reu_off+1
        lda #0
        sta reu_off
        lda #ED_BANK
        sta reu_bank
        lda #<ED_ST
        sta reu_c64
        lda #>ED_ST
        sta reu_c64+1
        lda #0
        sta reu_len
        lda #1
        sta reu_len+1
        rts
m_stin  jsr m_reu
        lda #RC_FETCH
        jmp reu_do
m_stout jsr m_reu
        lda #RC_STASH
        jmp reu_do

; --- output, as in the editor ---
m_pc    stx m_sx
        sty m_sy
        ldx m_oi
        cmp #$80                ; $80 + n: a colour (0 normal, 1 red, 2 green, 3 yellow, 4 blue, 5 magenta, 6 cyan, 7 white)
        bcc _n8
        and #7
        sta m_col
        ldy cur
        lda nterm,y
        cmp #TERM_PET
        beq _pcol
        cmp #TERM_ANSI
        bne _skip
        lda #27
        sta EOB,x
        inx
        lda #'['
        sta EOB,x
        inx
        lda m_col
        beq _rs
        lda #'3'
        sta EOB,x
        inx
        lda m_col
        ora #'0'
        bne _a1
_rs     lda #'0'
_a1     sta EOB,x
        inx
        lda #'m'
        bne _st
_pcol   ldy m_col
        lda m_pcol,y
        bne _st
_skip   stx m_oi
        ldx m_sx
        ldy m_sy
        rts
_n8     cmp #13
        bne _c
        ldy cur
        lda nterm,y
        cmp #TERM_PET
        beq _cr
        lda #13
        sta EOB,x
        inx
        lda #10
        bne _st
_cr     lda #13
        bne _st
_c      pha
        ldy cur
        lda nterm,y
        cmp #TERM_PET
        bne _pa
        pla
        cmp #'A'
        bcc _st
        cmp #'Z'+1
        bcs _lo
        adc #$80
        bne _st
_lo     cmp #'a'
        bcc _st
        cmp #'z'+1
        bcs _st
        sbc #$1F
        bne _st
_pa     pla
_st     sta EOB,x
        inx
        stx m_oi
        ldx m_sx
        ldy m_sy
        lda m_oi
        cmp #236
        bcc _x
        jmp m_flush
_x      rts
m_flush ldx m_oi
        beq _r
        lda #0
        sta EOB,x
        sta m_oi
        ldx cur
        lda #<EOB
        ldy #>EOB
        jsr node_puts
_r      rts
m_msg   jsr msg_named
        bcc _r
        sta m_mp
        sty m_mp+1
        ldy #0
_l      lda m_mp
        sta ZP_STR
        lda m_mp+1
        sta ZP_STR+1
        lda (ZP_STR),y
        beq _r
        sty m_my
        jsr m_pc
        ldy m_my
        iny
        bne _l
_r      rts
m_sx    .byte 0
m_col   .byte 0
m_hc    .byte 0
m_pcol  .byte $9B, $1C, $1E, $9E, $1F, $9C, $9F, $05
m_sy    .byte 0
m_my    .byte 0
m_oi    .byte 0
m_mp    .word 0

; ml_leave: the prompt again
ml_leave
        jsr m_flush
        jmp to_prompt

; ml_ask: AY = the prompt, A step in X, mode in Y... (m_step, m_mode set by the caller): the editor collects a line or a key
ml_ask  jsr m_msg
        lda m_mode
        sta e_mode
        lda m_step
        sta e_step
        lda #0
        sta e_len
        lda #40
        sta e_cols
        ldx cur
        lda #B_ED
        sta bstate,x
        jsr m_flush
        jmp m_stout
m_mode  .byte 0
m_step  .byte 0
m_msgl  jsr m_msg                ; (a message, then the prompt: 9 places jump here)
        jmp ml_leave

; --- W: who to ---
ml_write
        ldx #0
        txa
_z      sta ED_ST,x
        inx
        bne _z
        lda #1
        sta e_pur
        lda cmd_arg             ; MS bob / MS 12: the account is typed with the command, the question is skipped
        beq _ask
        ldx #0
_ca     lda cmd_arg,x
        sta e_line,x
        beq _cd
        inx
        cpx #16
        bcc _ca
_cd     stx e_len
        jsr m_stout
        lda #13                 ; (a blank line: the command line has ended its own)
        jsr m_pc
        jmp ml_to
_ask    lda #2
        sta m_mode
        sta m_step
        lda #<m_to
        ldy #>m_to
        jmp ml_ask

; 2: the line typed: an account number, a handle or (with a slash) a netmail address
ml_to   jsr m_stin
        lda e_len
        bne _t
        lda #<m_canc
        ldy #>m_canc
        jmp m_msgl
_t      ldx #0                  ; a copy for ur_find
        stx m_num
        stx m_dig
_c      cpx e_len               ; the whole line is looked at (an address is longer than a name) ...
        bcs _e
        lda e_line,x
        cmp #'/'
        bne _ns
        sta m_dig               ; a slash: a netmail address
_ns     cmp #'0'
        bcc _nd
        cmp #':'
        bcc _cp
_nd     ldy #2
        sty m_dig+1
_cp     cpx #35                 ; ... but only 35 characters are copied for ur_find (a handle or a username)
        bcs _nx
        sta ur_name,x
_nx     inx
        bne _c
_e      lda #0
        ldx e_len
        cpx #36
        bcc _z
        ldx #35
_z      sta ur_name,x
        lda m_dig
        beq _lc
        lda #OVL_NMAIL          ; zone:net/node: netmail, NMAIL.OVL takes the typed address (op 5)
        sta ov_chain
        lda #5
        sta ov_chain+1
        rts
_lc     lda e_len
        cmp #4
        bcs _nm
        lda m_dig+1             ; all digits: the account number
        bne _nm
        ldx #0
        lda #0
        sta m_num
_dn     cpx e_len
        bcs _ck
        lda m_num
        asl a
        sta m_t
        asl a
        asl a
        clc
        adc m_t
        adc e_line,x
        sec
        sbc #'0'
        sta m_num
        inx
        bne _dn
_ck     lda m_num
        beq _bad
        cmp ur_n
        beq _ok
        bcs _bad
_ok     jsr ur_get
        lda ur_rec+UR_FLAGS
        and #4                  ; UF_DELETED
        bne _bad
        lda m_num
        jmp _have
_nm     jsr ur_find
        bcs _bad
        lda ur_idx
_have   sta e_to
        lda #2
        sta m_mode
        lda #3
        sta m_step
        lda #<m_subjp
        ldy #>m_subjp
        jmp ml_ask
_bad    lda #<m_nouser
        ldy #>m_nouser
        jmp m_msgl
m_num   .byte 0
m_t     .byte 0
m_dig   .byte 0,0

; 3: the subject typed: the editor starts
ml_subj jsr m_stin
        ldx #0
_s      cpx e_len
        bcs _d
        cpx #47
        bcs _d
        lda e_line,x
        sta e_sub,x
        inx
        bne _s
_d      lda #0
        sta e_sub,x
        cpx #0
        bne _go
        ldx #0
_n      lda m_none,x
        sta e_sub,x
        beq _go
        inx
        bne _n
_go     jsr m_stout
        lda #OVL_ED
        sta ov_chain
        lda #1
        sta ov_chain+1
        rts

; --- F: feedback is mail to account 1 ---
ml_fb   ldx #0
        txa
_z      sta ED_ST,x
        inx
        bne _z
        lda #1
        sta e_pur
        sta e_to
        ldx #0
_s      lda m_feed,x
        sta e_sub,x
        beq _g
        inx
        bne _s
_g      lda #3
        sta m_mode
        lda #5
        sta m_step
        lda #<m_fbq
        ldy #>m_fbq
        jmp ml_ask
ml_fbkey
        lda lc
        and #$5F
        cmp #'Y'
        bne _no
        lda #<m_yes
        ldy #>m_yes
        jsr m_msg
        ldx cur
        lda n_in,x
        bne _ed                 ; (a caller who is logged on is known by his account: only a guest is asked for his contact information)
        lda #<m_cont
        ldy #>m_cont
        jsr m_msg
_ed     jsr m_flush
        lda #OVL_ED
        sta ov_chain
        lda #1
        sta ov_chain+1
        rts
_no     lda #<m_no
        ldy #>m_no
        jmp m_msgl

; --- 9: deliver: NEXT gives the number, the file is written ---
ml_deliver
        jsr m_stin
        lda e_pur               ; 2: a post to a message base (the editor was asked to deliver here)
        lsr a
        beq _ml
        lda #OVL_MSGS           ; (the date, the poster and the To: are put in the state page first)
        sta ov_chain
        lda #9
        sta ov_chain+1
        rts
_ml
        lda e_to
        sta m_dst
        jsr m_cd
        bcs _fail
        jsr m_next
        jsr m_name              ; M<to><seq>.TXT in m_fn
        jsr m_head              ; the header lines at TR_BASE
        lda e_tl
        ora e_tl+1
        beq _nt
        jsr m_reu               ; the text behind the header
        inc reu_off+1
        lda m_hl
        clc
        adc #<TR_BASE
        sta reu_c64
        lda #>TR_BASE
        adc #0
        sta reu_c64+1
        lda e_tl
        sta reu_len
        lda e_tl+1
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
_nt     lda m_hl
        clc
        adc e_tl
        sta m_wl
        lda #0
        adc e_tl+1
        sta m_wl+1
        lda #<TR_BASE
        sta m_wp
        lda #>TR_BASE
        sta m_wp+1
        lda #<m_fn
        ldx #>m_fn
        jsr m_write1            ; the message
        bcs _fail
        jsr m_bump              ; NEXT = number + 1
        jsr m_flag              ; whoever is online is told at the next prompt
        lda #<m_sent
        ldy #>m_sent
        jmp m_msgl
_fail   lda #<m_sfail
        ldy #>m_sfail
        jmp m_msgl
m_dst   .byte 0
m_seq   .byte 0,0,0
m_hl    .byte 0
m_wl    .word 0
m_wp    .word 0
m_wc    .word 0

; m_cd: into the mail folder of the account m_dst, LOCAL/USERS/NNN/MAIL (the folders on the way are made when they are not there)
m_cd    jsr m_acct
        lda #<n_mail
        ldy #>n_mail
        jsr pf_cd
        bcc _r
        ldx #0
_m      stx m_i                 ; each folder on the way: the name is cut short there for a mkdir
        ldy m_cut,x
        lda n_mail,y
        sta m_sv
        lda #0
        sta n_mail,y
        lda #<n_mail
        ldy #>n_mail
        jsr dos_mkdir
        ldx m_i
        ldy m_cut,x
        lda m_sv
        sta n_mail,y
        inx
        cpx #5
        bcc _m
        lda #<n_mail
        ldy #>n_mail
        jmp pf_cd
_r      rts
m_cut   .byte 4, 4, 10, 14, 19
m_i     .byte 0
m_sv    .byte 0

; m_acct: the account m_dst as three digits in n_mail
m_acct  lda m_dst
        ldx #0
_a      sec
        sbc #100
        bcc _b
        inx
        bcs _a
_b      adc #100
        pha
        txa
        clc
        adc #'0'
        sta n_mail+11
        pla
        ldx #0
_c      sec
        sbc #10
        bcc _d
        inx
        bcs _c
_d      adc #10
        pha
        txa
        clc
        adc #'0'
        sta n_mail+12
        pla
        clc
        adc #'0'
        sta n_mail+13
        rts

; m_next: m_seq = the number in NEXT (1 when there is no such file)
m_next  lda #1
        sta m_seq
        lda #0
        sta m_seq+1
        sta m_seq+2
        lda #<TR_BASE
        sta m_rp
        lda #>TR_BASE
        sta m_rp+1
        lda #<m_nx
        ldx #>m_nx
        jsr m_rd
        bcs _r
        lda m_rl
        cmp #5
        bcc _r
        lda #0
        sta m_seq
        ldy #0
_h      lda TR_BASE,y
        jsr m_hex
        bcs _r1
        asl m_seq
        rol m_seq+1
        rol m_seq+2
        asl m_seq
        rol m_seq+1
        rol m_seq+2
        asl m_seq
        rol m_seq+1
        rol m_seq+2
        asl m_seq
        rol m_seq+1
        rol m_seq+2
        ora m_seq
        sta m_seq
        iny
        cpy #5
        bcc _h
        rts
_r1     lda #1
        sta m_seq
        lda #0
        sta m_seq+1
        sta m_seq+2
_r      rts

; m_rd: A/X = a file name in the current folder: read it to m_rp (m_rl = its length). C=1: not there
m_rd    sta m_np
        stx m_np+1
        ldx m_np
        ldy m_np+1
        lda #DA_READ
        jsr dos_open
        bcs _fail
        lda #0
        sta m_rl
        sta m_rl+1
_rd     lda #0
        ldx #1
        jsr dos_read
        lda uci_resp_len
        ora uci_resp_len+1
        beq _eof
        lda #0
        sta m_ci
        sta m_ch
_cp     lda m_ci
        cmp uci_resp_len
        bne _m
        lda m_ch
        cmp uci_resp_len+1
        beq _rd
_m      ldx m_ci
        lda m_ch
        bne _hi
        lda uci_resp,x
        jmp _st
_hi     lda uci_resp+256,x
_st     pha
        lda m_rp
        sta ZP_CT
        lda m_rp+1
        sta ZP_CT+1
        ldy #0
        pla
        sta (ZP_CT),y
        inc m_rp
        bne _n1
        inc m_rp+1
_n1     inc m_rl
        bne _n2
        inc m_rl+1
_n2     inc m_ci
        bne _cp
        inc m_ch
        jmp _cp
_eof    jsr dos_close
        clc
        rts
_fail   sec
        rts
m_np    .word 0
m_rp    .word 0
m_rl    .word 0
m_ci    .byte 0
m_ch    .byte 0
m_hex   cmp #'0'                ; A = a digit -> A = 0-15, C=1 if it is none
        bcc _x
        cmp #'9'+1
        bcc _d
        cmp #'A'
        bcc _x
        cmp #'F'+1
        bcs _x
        sbc #'A'-11
        clc
        rts
_d      sbc #'0'-1
        clc
        rts
_x      sec
        rts
m_hexd  pha                     ; A = 0-15 -> a digit
        cmp #10
        bcc _d
        pla
        clc
        adc #'A'-10
        rts
_d      pla
        clc
        adc #'0'
        rts

; m_name: m_fn = "M" + the 5 digits of the number + ".TXT" (in the folder of the account)
m_name  lda #'M'
        sta m_fn
        lda m_seq+2
        and #15
        jsr m_hexd
        sta m_fn+1
        lda m_seq+1
        lsr a
        lsr a
        lsr a
        lsr a
        jsr m_hexd
        sta m_fn+2
        lda m_seq+1
        and #15
        jsr m_hexd
        sta m_fn+3
        lda m_seq
        lsr a
        lsr a
        lsr a
        lsr a
        jsr m_hexd
        sta m_fn+4
        lda m_seq
        and #15
        jsr m_hexd
        sta m_fn+5
        ldx #0
_e      lda m_ext,x
        sta m_fn+6,x
        beq _r
        inx
        bne _e
_r      rts

; m_head: From:, Date:, Subj: and a blank line at TR_BASE; m_hl = its length
m_head  lda #<TR_BASE
        sta ZP_CT
        lda #>TR_BASE
        sta ZP_CT+1
        ldy #0
        ldx #0
_f      lda m_from,x
        beq _fn
        sta (ZP_CT),y
        iny
        inx
        bne _f
_fn     ldx cur
        lda n_in,x
        bne _real
        ldx #0                  ; not logged on (feedback after three failed logons): from Guest
_gs     lda s_guest,x
        beq _nd
        sta (ZP_CT),y
        iny
        inx
        bne _gs
_real   lda n_uidx,x
        jsr ur_get
        ldx #0
_n      cpx #16
        bcs _nd
        lda ur_rec+2,x
        beq _nd
        sta (ZP_CT),y
        iny
        inx
        bne _n
_nd     lda #13
        sta (ZP_CT),y
        iny
        ldx #0
_d1     lda m_date,x
        beq _dd
        sta (ZP_CT),y
        iny
        inx
        bne _d1
_dd     ldx #0
_dt     cpx #23
        bcs _de
        lda clk_buf,x
        sta (ZP_CT),y
        iny
        inx
        bne _dt
_de     lda #13
        sta (ZP_CT),y
        iny
        ldx #0
_s1     lda m_subj,x
        beq _sd
        sta (ZP_CT),y
        iny
        inx
        bne _s1
_sd     ldx #0
_st     lda e_sub,x
        beq _se
        sta (ZP_CT),y
        iny
        inx
        bne _st
_se     lda #13
        sta (ZP_CT),y
        iny
        sta (ZP_CT),y
        iny
        sty m_hl
        rts

; m_write1: A/X = the file name: write m_wl bytes from m_wp (the folder is current)
m_write1
        sta m_np
        stx m_np+1
        ldx m_np
        ldy m_np+1
        lda #DA_CREATE
        jsr dos_open
        bcs _fail
_wr     lda m_wl
        ora m_wl+1
        beq _ok
        lda m_wl+1
        cmp #2
        bcs _big
        lda m_wl
        sta m_wc
        lda m_wl+1
        sta m_wc+1
        jmp _w
_big    lda #0
        sta m_wc
        lda #2
        sta m_wc+1
_w      lda m_wp
        sta dos_dp
        lda m_wp+1
        sta dos_dp+1
        lda m_wc
        sta dos_dn
        lda m_wc+1
        sta dos_dn+1
        jsr dos_write
        bcs _bad
        lda m_wp
        clc
        adc m_wc
        sta m_wp
        lda m_wp+1
        adc m_wc+1
        sta m_wp+1
        lda m_wl
        sec
        sbc m_wc
        sta m_wl
        lda m_wl+1
        sbc m_wc+1
        sta m_wl+1
        jmp _wr
_ok     jsr dos_close
        clc
        rts
_bad    jsr dos_close
_fail   sec
        rts

; m_bump: NEXT = m_seq + 1 (five hex digits)
m_bump  inc m_seq
        bne _g
        inc m_seq+1
        bne _g
        inc m_seq+2
_g      jsr m_fmt5
        lda #<m_nx
        ldx #>m_nx
        jmp m_write1
; m_fmt5: m_seq as five hex digits and a CR at TR_BASE, to be written (m_wl, m_wp)
m_fmt5  lda m_seq+2
        and #15
        jsr m_hexd
        sta TR_BASE
        lda m_seq+1
        lsr a
        lsr a
        lsr a
        lsr a
        jsr m_hexd
        sta TR_BASE+1
        lda m_seq+1
        and #15
        jsr m_hexd
        sta TR_BASE+2
        lda m_seq
        lsr a
        lsr a
        lsr a
        lsr a
        jsr m_hexd
        sta TR_BASE+3
        lda m_seq
        and #15
        jsr m_hexd
        sta TR_BASE+4
        lda #13
        sta TR_BASE+5
        lda #6
        sta m_wl
        lda #0
        sta m_wl+1
        lda #<TR_BASE
        sta m_wp
        lda #>TR_BASE
        sta m_wp+1
        rts

n_mail  .null "PROF/USERS/000/MAIL"
m_dirn  .null "MAIL"
m_nx    .null "NEXT"
m_ext   .null ".TXT"
m_from  .null "From: "
m_date  .null "Date: "
m_subj  .null "Subj: "
m_fn    .fill 14, 0
m_none  .null "(none)"
m_feed  .null "Feedback"
m_to
        #named "MAILTO"
m_subjp
        #named "MAILSUBJ"
m_canc
        #named "MAILCANC"
m_nouser
        #named "MAILNOUSR"
m_fbq
        #named "MAILFBQ"
m_yes
        #named "MAILYES"
m_cont
        #named "MAILCONT"
m_no
        #named "MAILNO"
m_sent
        #named "MAILSENT"
m_sfail
        #named "MAILFAIL"

; ======== notices ========
m_scan  .byte 0
; 12: at a prompt: new mail was delivered to this account
ml_notice
        lda #<m_newm
        ldy #>m_newm
        jmp m_msgl
; m_flag: the nodes that are logged on as the recipient get n_newm; feedback to the sysop makes the border flash
m_flag  ldx cur
        jsr mf_bd
        sta mf_c
        ldx #0                  ; (node 0, the sysop's console, too)
_n      lda bstate,x
        beq _nx
        lda n_uidx,x
        cmp e_to
        bne _nx
        jsr mf_bd               ; (a user of the same number on another board is not the one)
        ldx mf_x
        cmp mf_c
        bne _nx
        lda #1
        sta n_newm,x
_nx     inx
        cpx #5
        bcc _n
        lda e_to
        cmp #1
        bne _r
        lda e_sub
        cmp #'F'
        bne _r
        lda e_sub+1
        cmp #'e'
        bne _r
        lda #1
        sta fb_new
_r      rts
; mf_bd: X = a node -> A = its board (the console's board for node 0); mf_x keeps the node
mf_bd   stx mf_x
        cpx #0
        bne _n
        lda con_bd
        rts
_n      lda node_board,x
        cmp bd_na
        bcc _r
        lda #0
_r      rts
mf_x    .byte 0
mf_c    .byte 0
m_newm
        #named "MAILNEW"

; ======== reading ========
ARR     = TR_BASE + $2000       ; the message numbers of this account while the list is built (3 bytes each)
e_nl    = ED_ST+3
e_cur   = ED_ST+$93

; R: the messages of this account; the first new one is shown
ml_logon
        lda #1                  ; 13: at logon: only a notice, when something is new
        bne ml_rs0
ml_rstart
        lda #0
ml_rs0  sta m_scan
        ldx #0
        txa
_z      sta ED_ST,x
        inx
        bne _z
        ldx cur
        lda n_uidx,x
        sta m_dst
        jsr m_cd
        bcs _none
        ldx #0
_c      lda n_mail,x
        sta PF_SCRATCH,x
        beq _d
        inx
        bne _c
_d      ldx #0
        jsr pa_files
        bcs _none
        lda #<ARR
        sta m_ap
        lda #>ARR
        sta m_ap+1
        lda #<TR_BASE
        sta ZP_CT
        lda #>TR_BASE
        sta ZP_CT+1
_nm     ldy #0
        lda (ZP_CT),y
        beq _got
        cmp #'M'
        bne _skip
        ldy #6
        lda (ZP_CT),y
        cmp #'.'
        bne _skip
        lda #0
        sta m_seq
        sta m_seq+1
        sta m_seq+2
        ldy #1
_h      lda (ZP_CT),y
        jsr m_hex
        bcs _skip
        asl m_seq
        rol m_seq+1
        rol m_seq+2
        asl m_seq
        rol m_seq+1
        rol m_seq+2
        asl m_seq
        rol m_seq+1
        rol m_seq+2
        asl m_seq
        rol m_seq+1
        rol m_seq+2
        ora m_seq
        sta m_seq
        iny
        cpy #6
        bcc _h
        lda e_nl
        cmp #250
        bcs _skip
        lda m_ap
        sta ZP_STR
        lda m_ap+1
        sta ZP_STR+1
        ldy #0
        lda m_seq
        sta (ZP_STR),y
        iny
        lda m_seq+1
        sta (ZP_STR),y
        iny
        lda m_seq+2
        sta (ZP_STR),y
        lda m_ap
        clc
        adc #3
        sta m_ap
        bcc _in
        inc m_ap+1
_in     inc e_nl
_skip   ldy #0
_s      lda (ZP_CT),y
        inc ZP_CT
        bne _s2
        inc ZP_CT+1
_s2     cmp #0
        bne _s
        jmp _nm
_got    lda e_nl
        beq _none
        jsr m_reu               ; the list goes to the REU, behind the state page
        inc reu_off+1
        lda #<ARR
        sta reu_c64
        lda #>ARR
        sta reu_c64+1
        lda e_nl
        asl a
        sta reu_len
        lda #0
        rol a
        sta reu_len+1
        lda reu_len
        clc
        adc e_nl
        sta reu_len
        bcc _l2
        inc reu_len+1
_l2     lda #RC_STASH
        jsr reu_do
        jsr m_getptr            ; m_ptr = the last message read
        lda m_scan
        beq _rd
        lda e_nl                ; logon: is the newest one newer than the pointer?
        sec
        sbc #1
        jsr m_getseq
        jsr m_gt
        bcs _nonew
        jmp ml_notice
_nonew  jmp ml_leave
_rd     ldx cur
        lda #0
        sta n_newm,x
        lda m_dst
        cmp #1
        bne _nf
        lda #0                  ; the sysop reads: the feedback stops flashing
        sta fb_new
        sta $D020
        lda #0                  ; (the sound stops)
        sta $D418
_nf     lda #0
        sta e_cur
_f      lda e_cur
        jsr m_getseq
        jsr m_gt                ; m_seq > m_ptr?
        bcc _show
        inc e_cur
        lda e_cur
        cmp e_nl
        bcc _f
        lda #0                  ; nothing new: from the first
        sta e_cur
_show   jmp m_show
_none   lda m_scan
        bne _nonew
        lda #<m_nomail
        ldy #>m_nomail
        jmp m_msgl

; m_gt: C=0 when m_seq is more than m_ptr
m_gt    lda m_ptr
        cmp m_seq
        lda m_ptr+1
        sbc m_seq+1
        lda m_ptr+2
        sbc m_seq+2
        rts
m_ap    .word 0
m_ptr   .byte 0,0,0

; m_getseq: A = an index -> m_seq (the list is in the REU)
m_getseq
        sta m_t
        asl a
        sta m_il
        lda #0
        rol a
        sta m_ih
        lda m_il
        clc
        adc m_t
        sta m_il
        bcc _a
        inc m_ih
_a      jsr m_reu
        lda m_il
        sta reu_off
        lda reu_off+1
        clc
        adc m_ih
        adc #1
        sta reu_off+1
        lda #<m_seq
        sta reu_c64
        lda #>m_seq
        sta reu_c64+1
        lda #3
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_FETCH
        jmp reu_do
m_il    .byte 0
m_ih    .byte 0

m_pn    .null "PTR"

; m_getptr: m_ptr = what the pointer file of this account says (0 when there is none)
m_getptr
        lda #0
        sta m_ptr
        sta m_ptr+1
        sta m_ptr+2
        lda #<TR_BASE
        sta m_rp
        lda #>TR_BASE
        sta m_rp+1
        lda #<m_pn
        ldx #>m_pn
        jsr m_rd
        bcs _r
        lda m_rl
        cmp #5
        bcc _r
        ldy #0
_h      lda TR_BASE,y
        jsr m_hex
        bcs _bad
        asl m_ptr
        rol m_ptr+1
        rol m_ptr+2
        asl m_ptr
        rol m_ptr+1
        rol m_ptr+2
        asl m_ptr
        rol m_ptr+1
        rol m_ptr+2
        asl m_ptr
        rol m_ptr+1
        rol m_ptr+2
        ora m_ptr
        sta m_ptr
        iny
        cpy #5
        bcc _h
_r      rts
_bad    lda #0
        sta m_ptr
        sta m_ptr+1
        sta m_ptr+2
        rts

; m_show: message e_cur: its text, then the question
m_show  lda e_cur
        jsr m_getseq
        jsr m_name              ; (m_dst = this account)
        jsr m_cd
        lda #<TR_BASE
        sta m_rp
        lda #>TR_BASE
        sta m_rp+1
        lda #<m_fn
        ldx #>m_fn
        jsr m_rd
        bcs _gone
        lda #<m_msg1
        ldy #>m_msg1
        jsr m_msg
        lda e_cur
        clc
        adc #1
        jsr m_dec
        lda #<m_of
        ldy #>m_of
        jsr m_msg
        lda e_nl
        jsr m_dec
        lda #13
        jsr m_pc
        lda #$86
        jsr m_pc
        lda #0
        sta m_hc
        lda #<TR_BASE
        sta m_pp
        lda #>TR_BASE
        sta m_pp+1
_p      lda m_pp
        cmp m_rp
        bne _g
        lda m_pp+1
        cmp m_rp+1
        beq _d
_g      lda m_pp
        sta ZP_CT
        lda m_pp+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        inc m_pp
        bne _q
        inc m_pp+1
_q      cmp #10
        beq _p
        ldx m_hc                ; the previous character: a blank line ends the header, the text is white
        sta m_hc
        cmp #13
        bne _w
        cpx #13
        bne _w
        jsr m_pc
        lda #$87
_w      jsr m_pc
        jmp _p
_d      jsr m_getptr
        jsr m_gt
        bcs _nw
        jsr m_fmt5              ; read: the pointer moves up
        lda #<m_pn
        ldx #>m_pn
        jsr m_write1
_nw     lda #3
        sta e_mode
        lda #11
        sta e_step
        lda #<m_rq
        ldy #>m_rq
        jsr m_msg
        jsr m_flush
        ldx cur
        lda #B_ED
        sta bstate,x
        jmp m_stout
_gone   lda #<m_mgone
        ldy #>m_mgone
        jsr m_msg
        jmp m_next1
m_pp    .word 0
m_dec   ldy #0                  ; A = a number 0-255, printed
        sty m_z
        ldx #100
        jsr _d
        ldx #10
        jsr _d
        clc
        adc #'0'
        jmp m_pc
_d      stx m_dv
        ldx #0
_s      cmp m_dv
        bcc _o
        sbc m_dv
        inx
        bne _s
_o      pha
        txa
        bne _p
        lda m_z
        beq _q
        lda #0
_p      clc
        adc #'0'
        sta m_z
        jsr m_pc
_q      pla
        rts
m_z     .byte 0
m_dv    .byte 0

; 11: a key while reading
ml_rkey jsr m_stin
        ldx cur
        lda n_uidx,x
        sta m_dst
        lda lc
        cmp #13
        beq m_next1
        cmp #$20
        beq m_next1
        and #$5F
        cmp #'N'
        beq m_next1
        cmp #'D'
        beq _del
        cmp #'R'
        beq m_reply
        cmp #'Q'
        bne _r
        lda #<m_bye
        ldy #>m_bye
        jmp m_msgl
_r      rts
_del    lda e_cur
        jsr m_getseq
        jsr m_name
        jsr m_cd
        lda #<m_fn
        sta ZP_STR
        lda #>m_fn
        sta ZP_STR+1
        lda #1
        sta dos_hdr
        lda #9
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jsr dos_send
        lda #<m_deleted
        ldy #>m_deleted
        jsr m_msg
m_next1 inc e_cur
        lda e_cur
        cmp e_nl
        bcs _end
        jmp m_show
_end    lda #<m_nomore
        ldy #>m_nomore
        jmp m_msgl

; R: answer the sender: "Re: <subject>"
m_reply lda e_cur
        jsr m_getseq
        jsr m_name
        jsr m_cd
        lda #<TR_BASE
        sta m_rp
        lda #>TR_BASE
        sta m_rp+1
        lda #<m_fn
        ldx #>m_fn
        jsr m_rd
        bcs m_rts
        ldx #0                  ; line 1: From: name
        ldy #6
_n      lda TR_BASE,y
        cmp #13
        beq _nd
        cpx #16
        bcs _nd
        sta ur_name,x
        inx
        iny
        bne _n
_nd     lda #0
        sta ur_name,x
        sty m_y
        jsr ur_find
        bcs m_rts
        lda ur_idx
        sta e_to
        ldy m_y                 ; line 2 (the date), line 3: Subj:
        ldx #1
_l      iny
        lda TR_BASE,y
        cmp #13
        bne _l
        dex
        bne _l
        iny
        iny
        iny
        iny
        iny
        iny
        iny                     ; behind "Subj: "
        sty m_y
        ldx #0                  ; "Re: " first, once
        lda TR_BASE,y
        cmp #'R'
        bne _re
        lda TR_BASE+1,y
        cmp #'e'
        bne _re
        lda TR_BASE+2,y
        cmp #':'
        beq _nore
_re     lda m_rep,x
        beq _nore
        sta e_sub,x
        inx
        bne _re
_nore   ldy m_y
_c      cpx #47
        bcs _cd
        lda TR_BASE,y
        cmp #13
        beq _cd
        sta e_sub,x
        inx
        iny
        bne _c
_cd     lda #0
        sta e_sub,x
        lda #1
        sta e_pur
        jsr m_stout
        lda #OVL_ED
        sta ov_chain
        lda #1
        sta ov_chain+1
        rts
m_y     .byte 0
m_rts   rts

m_nomail
        #named "MAILNONE"
m_msg1  .text 13, $86, "Message ", 0
m_of    .null " of "
m_rq
        #named "MAILRQ"
m_bye
        #named "MAILBYE"
m_deleted
        #named "MAILDEL"
m_nomore
        #named "MAILEND"
m_mgone
        #named "MAILGONE"
m_rep   .null "Re: "

msg_flush = m_flush
MSG_DEF = SCR_DENIED        ; the messages are sections of the GLOBAL module
        .include "msg.inc"
