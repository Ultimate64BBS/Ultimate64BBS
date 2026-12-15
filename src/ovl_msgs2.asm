; ovl_msgs2.asm - MSGS2.OVL: posting to a message base (docs/message-bases-plan.md). MAIL.OVL's W starts it (BOARDS.MEN: entry WB / WBR), the
; line editor collects the text, and MAIL.OVL's deliver hands over to it again.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ms2_entry

e_vt    = ED_ST + $9C           ; 1: the post is a voting topic (the base is in the area VOTING)
REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH            ; the text on its way to the caller

ms2_entry
        lda ovl_op
        cmp #3
        bne _n3
        jmp ms_subj             ; (jumps: to_prompt may load another overlay, which a return into this window would not survive)
_n3     cmp #9
        bne _n9
        jmp ms_dlv
_n9     jmp ms_post

; ======== posting (P, RES): MAIL.OVL's W starts it (entry WB / WBR), the line editor collects the text, MAIL.OVL's deliver hands over again ========
; ovl_op 29: P / RES: the state page of the editor gets the post (e_pur = 2, e_ovl = this overlay, e_cur = 1 for a reply), then the subject is asked
; (a reply takes "Re: " and the subject of the message read last) and the editor starts. ovl_op 3: the subject typed. ovl_op 9: the editor saved.

ms_post jsr st_load
        ldx #0
        txa
_z      sta ED_ST,x
        inx
        bne _z
        lda #2
        sta e_pur
        lda #OVL_MSGS2
        sta e_ovl
        ldx cur
        lda n_fold,x
        cmp #2
        bcc _lv                 ; (not in a base)
        jsr st_ptr              ; the write level of the base (rg_pw + 7, bit 7 set) against the caller's
        lda rg_pw+7,x
        bpl _wk
        and #$7F
        ldx cur
        cmp n_level,x
        beq _wk
        bcc _wk
        lda #<m_nowr
        ldy #>m_nowr
        bne _say
_wk        lda cmd_opp
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #2
        lda (ZP_STR),y
        cmp #'R'
        beq _rp
        lda #2                  ; a new item: the subject is asked
        sta e_mode
        lda #3
        sta e_step
        lda #0
        sta e_len
        lda #40
        sta e_cols
 ldx cur
        lda #B_ED
        sta bstate,x
        jsr is_vot
        sta e_vt
        jsr p_stout
        lda #<m_subjp
        ldy #>m_subjp
        ldx e_vt
        cpx #1                  ; (a news item (3) has the ordinary subject prompt)
        bne _sj
        lda #<m_votp            ; "Voting Topic: "
        ldy #>m_votp
_sj     jsr msg_named
        jmp p_flush
_rp     lda cm                  ; a response to the message read last
        ora cm+1
        beq _first
        lda cm
        sta mn
        lda cm+1
        sta mn+1
        jsr rec_get
        bcs _first
        lda #1
        sta e_cur
        ldx #0
_re     lda m_re,x
        sta e_sub,x
        beq _rd
        inx
        bne _re
_rd     ldy #41                 ; (a subject that is a response already keeps one "Re: ")
        lda REC,y
        cmp #'R'
        bne _cp
        lda REC+42
        cmp #'e'
        bne _cp
        lda REC+43
        cmp #':'
        bne _cp
        ldx #0
_cp     ldy #41
_c2     lda REC,y
        beq _sd
        sta e_sub,x
        inx
        iny
        cpy #62
        bcc _c2
_sd     lda #0
        sta e_sub,x
        jsr p_stout
        jmp p_ed
_first  lda #<m_first
        ldy #>m_first
        bne _say
_lv     lda #<m_notin
        ldy #>m_notin
        jsr msg_named
        jmp to_prompt
_say    jsr msg_named
        jsr p_flush
        jmp to_prompt

; is_vot: A = 1 when the caller's base is in the area VOTING (the area's name starts with VOT), 3 in the area NEWS (NEW: no To:), else 0
is_vot  ldx cur
        lda n_area,x
        jsr ar_dir
        lda sc_dir+1
        ldx sc_dir
        cpx #'N'
        bne _v
        cmp #'E'
        bne _z
        lda #3
        rts
_v      cpx #'V'
        bne _z
        cmp #'O'
        bne _z
        lda #1
        rts
_z      lda #0
        rts

; ms_subj: the subject is in e_line (e_len characters); nothing typed: no post
ms_subj jsr p_stin
        lda e_len
        bne _t
        lda #<m_canc
        ldy #>m_canc
        jsr msg_named
        jsr p_flush
        jmp to_prompt
_t      ldx #0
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
        jsr p_stout
p_ed    lda #OVL_MSGS           ; (the optional To: is asked, then MSGS.OVL starts the editor)
        sta ov_chain
        lda #5
        ldx e_vt
        beq _o
        lda #0                  ; a voting topic has no To: (MSGS.OVL op 3 with nothing typed goes straight to the editor)
        sta e_len
        jsr p_stout
        lda #3
_o      sta ov_chain+1
        clc
        rts


; ms_dlv: the text was saved in the editor: it becomes message nn (the next number of BASE.INF)
ms_dlv  jsr p_stin
        lda e_pur               ; 3: the text of a message that was edited (E n): MSGS3.OVL writes the file
        cmp #3
        bne _dl
        lda #OVL_MSGS3
        sta ov_chain
        lda #33
        sta ov_chain+1
        clc
        rts
_dl        jsr st_load
        jsr inf_get
        lda nx
        sta nn
        lda nx+1
        sta nn+1
        ora nn
        beq _f1               ; (65,535 messages: the base is full)
        lda #0
        sta lr
        sta lr+1
        lda e_cur
        beq _hd
        lda cm                  ; a response: the root of the thread of the message read last
        sta mn
        lda cm+1
        sta mn+1
        sta lr+1
        lda cm
        sta lr
        jsr rec_get
        bcs _f2
        lda REC+1
        ora REC+2
        beq _hd                 ; (it is a root: the thread is its own)
        lda REC+1
        sta lr
        lda REC+2
        sta lr+1
_hd     jsr mk_head             ; the header and the text at TR_BASE, wl = its length
        lda nn
        sta mn
        lda nn+1
        sta mn+1
        lda mn
        sec
        sbc #1
        lda mn+1
        sbc #0
        lsr a
        jsr bshard
        jsr ensure
        bcs _f3
        jsr mname
        lda #DA_CREATE
        ldx #<NMB
        ldy #>NMB
        jsr dos_open
        bcs _f4
        lda #<TR_BASE
        sta wp
        lda #>TR_BASE
        sta wp+1
_wr     lda wl
        ora wl+1
        beq _wd
        lda wl+1                ; at most 512 at a time
        cmp #2
        bcs _big
        lda wl
        sta wc
        lda wl+1
        sta wc+1
        jmp _w
_big    lda #0
        sta wc
        lda #2
        sta wc+1
_w      lda wp
        sta dos_dp
        lda wp+1
        sta dos_dp+1
        lda wc
        sta dos_dn
        lda wc+1
        sta dos_dn+1
        jsr dos_write
        bcs _f5
        lda wp
        clc
        adc wc
        sta wp
        lda wp+1
        adc wc+1
        sta wp+1
        lda wl
        sec
        sbc wc
        sta wl
        lda wl+1
        sbc wc+1
        sta wl+1
        jmp _wr
_wd     jsr dos_close
        lda e_cur
        bne _ni
        jsr next_item           ; a root: its item number
_ni     jsr bld_rec             ; the index record, then the links, then BASE.INF
        jsr rec_put
        lda e_cur
        beq _root
        jsr lnk_rep
        lda rt
        ldy rt+1
        jmp _inf
_root   lda nn
        sta mn
        lda nn+1
        sta mn+1
        jsr itm_put
        lda nn
        ldy nn+1
_inf    sta rn
        sty rn+1
        jsr inf_put
        jsr ptr_get             ; the pointer moves up when this caller had read everything
        lda pt
        clc
        adc #1
        sta t0
        lda pt+1
        adc #0
        sta t1
        lda t0
        cmp nn
        bne _ps
        lda t1
        cmp nn+1
        bne _ps
        lda nn
        sta mn
        lda nn+1
        sta mn+1
        jsr ptr_put
_ps     lda e_cur
        bne _rs
        lda #<m_posted
        ldy #>m_posted
        jsr msg_named
        lda it
        ldy it+1
        jsr o_dec
        lda #<m_poste
        ldy #>m_poste
        jsr msg_named
        jmp _pe
_rs     lda #<m_respd
        ldy #>m_respd
        jsr msg_named
_pe     jsr p_flush
        lda e_vt
        cmp #1
        bne _tp
        lda nn                  ; a voting topic: it is the message read last, and VOTE.OVL asks for its choices
        sta cm
        lda nn+1
        sta cm+1
        jsr st_put
        lda #OVL_VOTE
        sta ov_chain
        lda #15
        sta ov_chain+1
        clc
        rts
_tp     jmp to_prompt
_f5     jsr dos_close
        lda #'5'
        bne _fc
_f4     lda #'4'
        bne _fc
_f3     lda #'3'
        bne _fc
_f2     lda #'2'
        bne _fc
_f1     lda #'1'
_fc     sta m_pfail+5           ; (the digit of the section name BDPF1 .. BDPF5)
_fail   lda #<m_pfail
        ldy #>m_pfail
        jsr msg_named
        jsr p_flush
        jmp to_prompt


s_file  .null "File: "
s_size  .null "Size: "
s_byt   .null " bytes", 13

ob_cr   lda #13
        jmp ob_put


; mk_head: TR_BASE = From:, Date:, Subj:, Reply-To: (a response) and a blank line, then the text from the editor's page in the REU; wl = the length
mk_head lda #<TR_BASE
        sta $F7
        lda #>TR_BASE
        sta $F8
        lda #<s_from
        ldy #>s_from
        jsr ob_str
        jsr whoami
        ldx #0
_n      lda ur_rec+UR_NAME,x
        beq _d
        jsr ob_put
        inx
        cpx #16
        bcc _n
_d      jsr ob_cr
        lda e_tc                ; the optional To:
        beq _nt
        lda #<s_to
        ldy #>s_to
        jsr ob_str
        lda #<e_tx
        ldy #>e_tx
        jsr ob_str
        jsr ob_cr
_nt     lda #<s_date
        ldy #>s_date
        jsr ob_str
        lda #<e_dt
        ldy #>e_dt
        jsr ob_str
        jsr ob_cr
        lda #<s_subj
        ldy #>s_subj
        jsr ob_str
        ldx #0
_s      lda e_sub,x
        beq _se
        jsr ob_put
        inx
        bne _s
_se     jsr ob_cr
        lda e_up                ; an upload: the file's name and size
        beq _nu
        lda #<s_file
        ldy #>s_file
        jsr ob_str
        ldx #0
_fn     lda e_sub,x
        beq _fe
        jsr ob_put
        inx
        bne _fn
_fe     jsr ob_cr
        lda #<s_size
        ldy #>s_size
        jsr ob_str
        ldx #0
_sd     cpx e_up
        bcs _sb
        lda e_ud,x
        jsr ob_put
        inx
        bne _sd
_sb     lda #<s_byt
        ldy #>s_byt
        jsr ob_str
_nu     lda e_cur
        beq _nr
        lda #<s_rto
        ldy #>s_rto
        jsr ob_str
        lda cm
        ldy cm+1
        jsr ob_dec
        jsr ob_cr
_nr     jsr ob_cr
        lda $F7
        sec
        sbc #<TR_BASE
        sta wl
        lda $F8
        sbc #>TR_BASE
        sta wl+1
        lda e_tl
        ora e_tl+1
        beq _x
        jsr p_reu
        inc reu_off+1           ; the text is in the page after the state
        lda $F7
        sta reu_c64
        lda $F8
        sta reu_c64+1
        lda e_tl
        sta reu_len
        lda e_tl+1
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        lda wl
        clc
        adc e_tl
        sta wl
        lda wl+1
        adc e_tl+1
        sta wl+1
_x      rts
; whoami: ur_rec = the record of this caller
whoami  ldx cur
        lda n_uidx,x
        jmp ur_get

; bld_rec: REC = the index record of message nn
bld_rec ldx #63
        lda #0
_z      sta REC,x
        dex
        bpl _z
        lda #1
        ldx e_cur
        bne _f
        lda #5                  ; a root
_f      sta REC
        lda nn
        sta mn
        lda nn+1
        sta mn+1
        lda e_cur
        bne _r
        lda nn                  ; a root is its own thread; the root before it is the one BASE.INF has
        sta REC+1
        lda nn+1
        sta REC+2
        lda it
        sta REC+3
        lda it+1
        sta REC+6
        lda rt
        sta REC+10
        lda rt+1
        sta REC+11
        jmp _n
_r      lda lr
        sta REC+1
        lda lr+1
        sta REC+2
        lda cm
        sta REC+4
        lda cm+1
        sta REC+5
_n      jsr whoami
        ldx #0
_a      lda ur_rec+UR_NAME,x
        beq _b
        sta REC+18,x
        inx
        cpx #11
        bcc _a
_b      ldx #6
_c      lda e_bd,x              ; the date in binary, the poster and the To: (MSGS.OVL put them in the state page)
        sta REC+30,x
        dex
        bpl _c
        ldx #0
_d      lda e_sub,x
        beq _e
        sta REC+41,x
        inx
        cpx #21
        bcs _e
        cpx #12                 ; (an upload: the list shows the name's first 12 characters, the size follows)
        bcc _d
        lda e_up
        beq _d
_e      lda e_up                ; an upload: the size in digits at the subject's byte 13 (the list shows it)
        beq _x
        cmp #9
        bcs _x
        ldx #0
_g      lda e_ud,x
        sta REC+54,x
        inx
        cpx e_up
        bcc _g
_x      rts

wl      .word 0
wp      .word 0
wc      .word 0
s_from  .null "From: "
s_date  .null "Date: "
s_to    .null "To: "
s_subj  .null "Subj: "
s_rto   .null "Reply-To: "
m_re    .null "Re: "

MS3     = 0
MS_BD  = 0
MS_PTR  = 1                     ; the parts of mslib.asm this overlay uses (the pointer, lnk_rep, argnum and argmsg)
MS_LNK  = 1
MS_ARG  = 0
MS5     = 0
MSG_DEF = SCR_MBD            ; the messages of this overlay are sections of the BOARDS module (system/boards/MODULE.TXT)
msg_flush = o_flush
        .include "mslib.asm"
        .include "msg.inc"
        .include "msgmac.inc"
m_notin #named "BDNOTIN"
m_nowr  #named "BDNOWR"
m_first #named "BDFIRST"
m_subjp #named "BDSUBJ"
m_votp  #named "VOTSUBJ"
m_canc  #named "BDCANC"
m_posted #named "BDPOSTED"
m_poste #named "BDPOSTE"
m_respd #named "BDRESPD"
m_pfail #named "BDPF0"

