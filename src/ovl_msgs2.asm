; ovl_msgs2.asm - MSGS2.OVL: posting to a message base (docs/message-bases-plan.md). MAIL.OVL's W starts it (BOARDS.MEN: entry WB / WBR), the
; line editor collects the text, and MAIL.OVL's deliver hands over to it again.

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ms2_entry

REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH            ; the text on its way to the caller

ms2_entry
        lda ovl_op
        cmp #3
        bne _n3
        jsr ms_subj
        clc
        rts
_n3     cmp #9
        bne _n9
        jsr ms_dlv
        clc
        rts
_n9     cmp #30
        bcc _po
        jsr ms_del
        clc
        rts
_po     jsr ms_post
        clc
        rts

; ======== posting (P, RES): MAIL.OVL's W starts it (entry WB / WBR), the line editor collects the text, MAIL.OVL's deliver hands over again ========
; ovl_op 29: P / RES: the state page of the editor gets the post (e_pur = 2, e_ovl = this overlay, e_cur = 1 for a reply), then the subject is asked
; (a reply takes "Re: " and the subject of the message read last) and the editor starts. ovl_op 3: the subject typed. ovl_op 9: the editor saved.
        .include "edvars.asm"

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
        lda cmd_opp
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
        jsr p_stout
        lda #<m_subjp
        ldy #>m_subjp
        jsr p_str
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
_lv     lda #<m_nobase
        ldy #>m_nobase
_say    jsr p_str
        jsr p_flush
        jmp to_prompt

; ms_subj: the subject is in e_line (e_len characters); nothing typed: no post
ms_subj jsr p_stin
        lda e_len
        bne _t
        lda #<m_canc
        ldy #>m_canc
        jsr p_str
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
p_ed    lda #OVL_ED
        sta ov_chain
        lda #1
        sta ov_chain+1
        clc
        rts

; the state page of the editor in the REU (as MAIL.OVL does)
p_reu   lda cur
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
p_stin  jsr p_reu
        lda #RC_FETCH
        jmp reu_do
p_stout jsr p_reu
        lda #RC_STASH
        jmp reu_do
; p_str: AY = a text to the caller (o_ch), p_flush sends it
p_str   sta ZP_STR
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _r
        sty pq
        jsr o_ch
        ldy pq
        iny
        bne _l
_r      rts
p_flush jsr o_flush
        clc
        rts
pq      .byte 0
pn      .byte 0
pr      .byte 0

; ms_dlv: the text was saved in the editor: it becomes message nn (the next number of BASE.INF)
ms_dlv  jsr p_stin
        jsr st_load
        jsr inf_get
        lda nx
        sta nn
        lda nx+1
        sta nn+1
        ora nn
        beq _fail               ; (65,535 messages: the base is full)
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
        bcs _fail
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
        bcs _fail
        jsr mname
        lda #DA_CREATE
        ldx #<NMB
        ldy #>NMB
        jsr dos_open
        bcs _fail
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
        bcs _bad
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
        jsr bld_rec             ; the index record, then the links, then BASE.INF
        jsr rec_put
        lda e_cur
        beq _root
        jsr lnk_rep
        lda rt
        ldy rt+1
        jmp _inf
_root   lda nn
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
_ps     lda #<m_posted
        ldy #>m_posted
        jsr p_str
        lda #<NMB
        sta $F7
        lda #>NMB
        sta $F8
        lda nn
        ldy nn+1
        jsr ob_dec
        ldx #0
        lda $F7
        sec
        sbc #<NMB
        sta pn
        ldx #0
_pn     cpx pn
        bcs _pe
        stx pr
        lda NMB,x
        jsr o_ch
        ldx pr
        inx
        bne _pn
_pe
        lda #13
        jsr o_ch
        jsr p_flush
        jmp to_prompt
_bad    jsr dos_close
_fail   lda #<m_pfail
        ldy #>m_pfail
        jsr p_str
        jsr p_flush
        jmp to_prompt

; ensure: PTH is a folder, made with the ones on the way when it is not there. C=1: it cannot be made
ensure  lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcc _r
        ldx #9                  ; (PROF/DATA is there)
_m      inx
        lda PTH,x
        beq _l
        cmp #'/'
        bne _m
_l      sta pq
        stx pt0
        lda #0
        sta PTH,x
        lda #<PTH
        ldy #>PTH
        jsr dos_mkdir
        ldx pt0
        lda pq
        sta PTH,x
        bne _m
        lda #<PTH
        ldy #>PTH
        jmp pf_cd
_r      rts
pt0     .byte 0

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
_n      stx pt0
        lda ur_rec+UR_NAME,x
        beq _d
        jsr ob_put
        ldx pt0
        inx
        cpx #16
        bcc _n
_d      lda #13
        jsr ob_put
        lda #<s_date
        ldy #>s_date
        jsr ob_str
        ldx #0
_dt     lda clk_buf,x
        jsr ob_put
        inx
        cpx #23
        bcc _dt
        lda #13
        jsr ob_put
        lda #<s_subj
        ldy #>s_subj
        jsr ob_str
        ldx #0
_s      lda e_sub,x
        beq _se
        jsr ob_put
        inx
        bne _s
_se     lda #13
        jsr ob_put
        lda e_cur
        beq _nr
        lda #<s_rto
        ldy #>s_rto
        jsr ob_str
        lda cm
        ldy cm+1
        jsr ob_dec
        lda #13
        jsr ob_put
_nr     lda #13
        jsr ob_put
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
_b      ldx #0
_c      lda clk_buf+9,x         ; "MM/DD HH:MM" of the clock
        sta REC+30,x
        inx
        cpx #11
        bcc _c
        ldx #0
_d      lda e_sub,x
        beq _e
        sta REC+41,x
        inx
        cpx #21
        bcc _d
_e      rts

; lnk_rep: the response nn is the new end of its thread (root lr): the one before it points to it, the root counts it and has it as the last
lnk_rep lda lr
        sta mn
        lda lr+1
        sta mn+1
        jsr rec_get
        bcs _x
        lda REC+13
        ora REC+14
        bne _l
        lda lr
        sta ll
        lda lr+1
        sta ll+1
        jmp _u
_l      lda REC+13
        sta ll
        lda REC+14
        sta ll+1
_u      lda nn
        sta REC+13
        lda nn+1
        sta REC+14
        inc REC+16
        bne _c
        inc REC+17
_c      lda ll
        cmp lr
        bne _s
        lda ll+1
        cmp lr+1
        bne _s
        lda nn
        sta REC+7
        lda nn+1
        sta REC+8
_s      jsr rec_put
        lda ll
        cmp lr
        bne _o
        lda ll+1
        cmp lr+1
        beq _x
_o      lda ll
        sta mn
        lda ll+1
        sta mn+1
        jsr rec_get
        bcs _x
        lda nn
        sta REC+7
        lda nn+1
        sta REC+8
        jmp rec_put
_x      rts

; inf_put: BASE.INF = the number after nn and rn, the newest root
inf_put jsr bdir
        lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcs _r
        lda #DA_CREATE
        ldx #<n_inf
        ldy #>n_inf
        jsr dos_open
        bcs _r
        lda nn
        clc
        adc #1
        pha
        lda nn+1
        adc #0
        tay
        pla
        sta t0
        ldx #1
        lda t0
        jsr hw4
        lda rn
        ldy rn+1
        ldx #7
        jsr hw4
        lda #'0'
        sta NMB
        sta NMB+6
        lda #' '
        sta NMB+5
        lda #<NMB
        ldx #>NMB
        ldy #11
        jsr wr_buf
        jmp dos_close
_r      rts
; hw4: A/Y = a number -> four hex digits at NMB + X
hw4     pha
        tya
        jsr hw2
        pla
hw2     pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta NMB,x
        inx
        pla
        and #15
        jsr hexd
        sta NMB,x
        inx
        rts

nn      .word 0
lr      .word 0
ll      .word 0
rn      .word 0
wl      .word 0
wp      .word 0
wc      .word 0
s_from  .null "From: "
s_date  .null "Date: "
s_subj  .null "Subj: "
s_rto   .null "Reply-To: "
m_re    .null "Re: "
m_subjp .null "Subject: "
m_canc  .null "Cancelled."
m_posted .null "Posted as message "
m_pfail .null "The post could not be saved."

; ---- D n (ovl_op 30) deletes message n, UD n (31) brings it back: the deleted flag of its index record, and the root's count of replies follows.
; The thread links stay as they are: the readers skip a deleted record and go on to the next one.
ms_del  lda ovl_op
        sta dm
        jsr st_load
        jsr inf_get
        bcs _lv
        jsr argnum
        lda an
        sta mn
        lda an+1
        sta mn+1
        ora an
        beq _no
        jsr rec_get
        bcs _no
        lda REC
        and #1
        beq _no                 ; (not there)
        lda REC
        and #2
        ldx dm
        cpx #31
        bne _d
        eor #2                  ; (a restore needs a deleted one: 2 became 0)
_d      ora #0
        bne _no                 ; (a delete needs one that is not deleted)
        lda REC
        eor #2
        sta REC
        jsr rec_put
        lda REC+1
        sta mn
        ora REC+2
        beq _ok                 ; (a root has no root to count)
        lda REC+2
        sta mn+1
        jsr rec_get
        bcs _ok
        lda dm
        cmp #31
        bne _dc
        inc REC+16
        bne _pu
        inc REC+17
        bne _pu
_dc     lda REC+16
        ora REC+17
        beq _ok
        lda REC+16
        bne _d1
        dec REC+17
_d1     dec REC+16
_pu     jsr rec_put
_ok     lda #<m_deld
        ldy #>m_deld
        ldx dm
        cpx #31
        bne _sy
        lda #<m_rest
        ldy #>m_rest
        bne _sy
_no     lda #<m_nomsg
        ldy #>m_nomsg
        bne _sy
_lv     lda #<m_nobase
        ldy #>m_nobase
_sy     jmp ob_msg
; argnum: the number typed after the command (cmd_arg) -> an (0: none)
argnum  lda #0
        sta an
        sta an+1
        ldy #0
_a      lda cmd_arg,y
        sec
        sbc #'0'
        cmp #10
        bcs _e
        pha
        asl an
        rol an+1
        lda an
        sta t0
        lda an+1
        sta t1
        asl an
        rol an+1
        asl an
        rol an+1
        clc
        lda an
        adc t0
        sta an
        lda an+1
        adc t1
        sta an+1
        pla
        clc
        adc an
        sta an
        bcc _i
        inc an+1
_i      iny
        bne _a
_e      rts
an      .word 0
dm      .byte 0
m_deld  .null "Message deleted."
m_rest  .null "Message restored."
m_nomsg .null "No such message."

        .include "mslib.asm"
m_nobase .null "No such base."
m_first .null "Read a message first (R n)."

