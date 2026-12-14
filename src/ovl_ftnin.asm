; ovl_ftnin.asm - FTNIN.OVL: the FidoNet importer (docs/message-ranges.md, "FidoNet and othernets")
;
; Reads the packets (type 2+, *.PKT) a tosser or mailer left in <board>/FTN/IN: for every message the network (the packet's destination zone against the
; zones of FTN1.CFG .. FTN8.CFG, NETS.OVL) and the base that has this network and the echo's area tag (NET.INF and TAG.INF of the bases of BOARDS) are found.
; A message without an AREA: line is netmail: it goes to the base tagged NETMAIL. A message nobody wants is skipped; a packet is deleted when it has been read.
; The message is then written by FTNW.OVL: this overlay returns ovl_op 20 (the core calls FTNW, then FTNIN again with ovl_op 21), so the two never need to be
; in the window together. What they share is in fixed RAM (PF_SCRATCH and $EE00).
;
; ovl_op 1: the nightly maintenance (MAINT.OVL leaves ovl_op 12, the core then calls this), quiet. 2: the sysop typed FTNIN: the answer is left in v108.
; The reading is by position: the file is opened, a piece read, closed (the Ultimate holds one open file).

        .enc "none"
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ft_entry

REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH
ZN_TAB  = PF_SCRATCH + 160      ; the zones of the eight networks (the name is read from the network's file when it is needed: ld_name)
ON_TAB  = PF_SCRATCH + 168      ; Y: the network is on
nf_last = PF_SCRATCH + 230      ; the network whose name is in F_NETN ($FF: none)
ft_acct = PF_SCRATCH + 231      ; netmail for a caller (wr_on 2): the account that gets it
ft_fb   = PF_SCRATCH + 232      ; 1: the name is not a caller's, the sysop gets it
ft_op   = PF_SCRATCH + 220      ; FTNIN's state between its calls (FTNW.OVL takes the window in between)
ft_n    = PF_SCRATCH + 221
ft_s    = PF_SCRATCH + 222
ft_e    = PF_SCRATCH + 223
ft_loop = PF_SCRATCH + 224
pz      = PF_SCRATCH + 225
ft_net  = PF_SCRATCH + 226
nets_on = PF_SCRATCH + 227
lt_ok   = PF_SCRATCH + 228      ; the last tag asked for: 1 found, 2 no such base
l_net   = PF_SCRATCH + 229
IP      = $EE00                 ; the strings of the message being read
F_FROM  = IP
F_TO    = IP + 36
F_SUBJ  = IP + 72
F_DATE  = IP + 120
F_TAG   = IP + 140              ; the first line of the text (AREA:TAG): up to 21 characters
F_NETN  = IP + 162
F_BN    = IP + 176              ; the base found (8 letters)
F_LTAG  = IP + 186
F_LBN   = IP + 204
F_NB    = IP + 214              ; the packet's name (the base's name during the walk: +16)
F_SUM   = IP + 230              ; the answer (the end of the run)
tp      = IP + 240              ; where the message goes on in the packet (4 bytes); at the end of the message: where the next one starts
ended   = IP + 244              ; 1: the message was over after the first line
nm      = IP + 245              ; 1: netmail (no AREA: line)
wr_on   = IP + 246              ; 1: the message goes into the base F_BN
res     = IP + 247              ; FTNW's answer: 1 written
OBF     = $EF00                 ; the output of a piece of text; the folder listing before it
CAP     = 8000

t0      .byte 0
t1      .byte 0
ft_entry
        lda ovl_op
        cmp #21
        bne _st
        lda res                 ; FTNW wrote the message (or left it): counted, then the next one
        beq _sk
        inc ft_n
        jmp ft_msg
_sk     inc ft_s
        jmp ft_msg
_st     sta ft_op
        cmp #1
        bne _cr
        lda #0
        sta cur                 ; (the log line says N0: the nightly run belongs to no node)
_cr     lda #0
        sta ft_n
        sta ft_s
        sta ft_e
        sta lt_ok
        sta nets_on
        sta ft_loop
        jsr mk_dirs
        jsr ld_nets
        lda nets_on
        bne ft_pkt
        lda #<m_nonet
        ldy #>m_nonet
        jmp ft_say
ft_pkt  jsr find_pkt
        bcs ft_fin
        jsr pk_start
        bcc ft_msg
        inc ft_e
ft_end  jsr del_pkt
        inc ft_loop
        lda ft_loop
        cmp #100
        bcc ft_pkt
ft_fin  lda ft_n                ; the answer: "Imported 12, skipped 3."
        ora ft_s
        ora ft_e
        bne _sum
        lda #<m_nopkt
        ldy #>m_nopkt
        ldx ft_op
        cpx #2
        beq ft_say
        rts
_sum    lda #0
        sta sx
        lda #<s_imp
        ldy #>s_imp
        jsr pstr
        lda ft_n
        jsr pd
        lda #<s_skp
        ldy #>s_skp
        jsr pstr
        lda ft_s
        clc
        adc ft_e
        jsr pd
        lda #'.'
        jsr pput
        lda #0
        jsr pput
        lda #<F_SUM
        ldy #>F_SUM
        jsr log_sys
        lda #<F_SUM
        ldy #>F_SUM
ft_say  ldx ft_op
        cpx #2
        bne _x
        jsr put_v108
_x      lda #0
        sta ovl_op
        clc
        rts
; ft_msg: the next message of the packet: read, routed, handed to FTNW (ovl_op 20)
ft_msg  jsr rd_msg
        bcs ft_end
        lda #0
        sta wr_on
        jsr net_find
        bcs _go
        lda nm
        beq _ec
        jsr find_acct           ; netmail: the mail of the caller it is to (else the sysop's)
        lda #2
        bne _w
_ec     jsr find_base
        bcs _go
        lda #1
_w      sta wr_on
_go     lda #20
        sta ovl_op
        clc
        rts
; find_acct: the account of the name in F_TO (ft_acct): its handle or its username (ur_find); a name nobody has: account 1, the sysop (ft_fb = 1)
find_acct
        ldx #0
_c      lda F_TO,x
        sta ur_name,x
        beq _e
        inx
        cpx #35                 ; (the username: up to 35 characters, a space is a dot)
        bcc _c
        lda #0
        sta ur_name,x
_e      stx ft_fb
        jsr ur_find
        bcs _f
        lda ur_idx
        sta ft_acct
        lda #0
        sta ft_fb
        rts
_f      lda #1
        sta ft_acct
        sta ft_fb
        rts

; pk_start: the packet F_NB: its header is checked, pz = its zone, tp = the first message. C=1: not a packet
pk_start
        lda #0
        sta sp
        sta sp+1
        sta sp+2
        sta sp+3
        jsr pk_at
        bcs _bad
        lda #58
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #58
        bcc _bc
        lda uci_resp+18         ; packet type 2
        cmp #2
        bne _bc
        lda uci_resp+48         ; the destination zone (type 2+), else the old place
        sta pz
        bne _zk
        lda uci_resp+36
        sta pz
_zk     jsr dos_close
        lda #58
        sta tp
        lda #0
        sta tp+1
        sta tp+2
        sta tp+3
        clc
        rts
_bc     jsr dos_close
_bad    sec
        rts
; pstr: A/Y = a text appended to F_SUM; pput: A = a character; pd: A = a number (0-255) in decimal
pstr    sta ZP_STR
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _d
        sty pdy
        jsr pput
        ldy pdy
        iny
        bne _l
_d      rts
pput    ldx sx
        sta F_SUM,x
        inc sx
        rts
pd      sta pdv
        lda #0
        sta pdz
        lda #100
        jsr pdg
        lda #10
        jsr pdg
        lda pdv
        ora #'0'
        jmp pput
pdg     sta pdd
        ldy #'0'
_l      lda pdv
        cmp pdd
        bcc _d
        sbc pdd
        sta pdv
        iny
        bne _l
_d      cpy #'0'
        bne _p
        lda pdz
        beq _x
_p      lda #1
        sta pdz
        tya
        jmp pput
_x      rts
sx      .byte 0
pdv     .byte 0
pdd     .byte 0
pdz     .byte 0
pdy     .byte 0
; ---- the folders and the networks
mk_dirs lda #<n_ftn
        ldy #>n_ftn
        jsr dos_mkdir
        lda #<n_in
        ldy #>n_in
        jsr dos_mkdir
        lda #<n_out
        ldy #>n_out
        jmp dos_mkdir

; ld_nets: FTN1.CFG .. FTN8.CFG of the board: name, zone, on
ld_nets lda #0
        sta nk
        lda #$FF
        sta nf_last
_k      lda nk
        clc
        adc #'1'
        sta n_f+3
        ldx nk
        lda #0
        sta ON_TAB,x
        sta ZN_TAB,x
        lda #<n_prof
        ldy #>n_prof
        jsr dos_dir
        bcs _nx
        lda #<n_f
        ldy #>n_f
        jsr kv_load
        bcs _nx
        lda #0
        sta F_FROM
        lda #<F_FROM
        sta ZP_PTR
        lda #>F_FROM
        sta ZP_PTR+1
        lda #<k_net
        sta ZP_STR
        lda #>k_net
        sta ZP_STR+1
        lda #12
        sta kv_m
        jsr kv_get
        lda F_FROM
        sta nhas
        lda #0
        sta F_FROM
        lda #<F_FROM
        sta ZP_PTR
        lda #>F_FROM
        sta ZP_PTR+1
        lda #<k_adr
        sta ZP_STR
        lda #>k_adr
        sta ZP_STR+1
        lda #21
        sta kv_m
        jsr kv_get
        ldx #0                  ; the zone: the digits before the colon
        ldy #0
_z      lda F_FROM,x
        cmp #':'
        beq _zd
        sec
        sbc #'0'
        cmp #10
        bcs _nz
        sta t0
        tya
        asl a
        sta t1
        asl a
        asl a
        clc
        adc t1
        clc
        adc t0
        tay
        inx
        cpx #4
        bcc _z
        bcs _nz
_nz     ldy #0                  ; (no colon: no zone)
_zd     ldx nk
        tya
        sta ZN_TAB,x
        lda #0
        sta F_FROM
        lda #<F_FROM
        sta ZP_PTR
        lda #>F_FROM
        sta ZP_PTR+1
        lda #<k_on
        sta ZP_STR
        lda #>k_on
        sta ZP_STR+1
        lda #1
        sta kv_m
        jsr kv_get
        lda F_FROM
        cmp #'Y'
        bne _nx
        lda nhas
        beq _nx                 ; (a network without a name is not on)
        ldx nk
        lda #'Y'
        sta ON_TAB,x
        inc nets_on
_nx     inc nk
        lda nk
        cmp #8
        bcc _k
        rts

; net_find: pz = the packet's zone: ft_net = the network, F_NETN its name. C=1: none (more than one is on and none has this zone)
net_find
        ldx #0
_l      lda ON_TAB,x
        cmp #'Y'
        bne _n
        lda ZN_TAB,x
        cmp pz
        beq _y
_n      inx
        cpx #8
        bcc _l
        lda nets_on
        cmp #1
        bne _no
        ldx #0
_o      lda ON_TAB,x
        cmp #'Y'
        beq _y
        inx
        bne _o
_y      stx ft_net
        cpx nf_last
        beq _d                  ; (its name is in F_NETN already)
        stx nf_last
        jsr ld_name
_d      clc
        rts
_no     sec
        rts

; ld_name: the name of network ft_net (the NET line of its file) -> F_NETN
ld_name lda ft_net
        clc
        adc #'1'
        sta n_f+3
        lda #0
        sta F_NETN
        lda #<n_prof
        ldy #>n_prof
        jsr dos_dir
        bcs _x
        lda #<n_f
        ldy #>n_f
        jsr kv_load
        bcs _x
        lda #<F_NETN
        sta ZP_PTR
        lda #>F_NETN
        sta ZP_PTR+1
        lda #<k_net
        sta ZP_STR
        lda #>k_net
        sta ZP_STR+1
        lda #12
        sta kv_m
        jsr kv_get
_x      rts

; ---- the folder of packets
; find_pkt: the first *.PKT of PROF/FTN/IN -> F_NB. C=1: none
find_pkt
        lda #<n_in
        ldy #>n_in
        jsr dos_dir
        bcs _no
        jsr ls_read
        bcs _no
        ldx #0
_ent    cpx ll_len
        bcs _no
        lda OBF,x
        sta ll_at
        inx
        ldy #0
_nm     cpx ll_len
        bcs _nz
        lda OBF,x
        cmp #$21
        bcc _nz
        cpy #12
        bcs _ns
        sta F_NB,y
        iny
_ns     inx
        bne _nm
_nz     lda #0
        sta F_NB,y
        stx ll_x
        lda ll_at
        and #$10
        bne _next               ; a folder
        cpy #5
        bcc _next
        tya
        sec
        sbc #4
        tax
        ldy #0
_ex     lda F_NB,x
        ora #$20                ; any case
        cmp s_pkt,y
        bne _next
        inx
        iny
        cpy #4
        bcc _ex
        clc
        rts
_next   ldx ll_x
        jmp _ent
_no     sec
        rts

; ls_read: the folder the DOS target is in, read: the first block of entries to OBF, ll_len. C=1: nothing
ls_read lda #$13
        jsr dos_c
        bcs _r
        lda #$14
        jsr dos_c
        bcs _r
        ldx uci_resp_len
        lda uci_resp_len+1
        beq _l
        ldx #255
_l      stx ll_len
        ldy #0
_cp     cpy ll_len
        bcs _d
        lda uci_resp,y
        sta OBF,y
        iny
        bne _cp
_d      clc
_r      rts

; dos_c: the DOS command in A without data ($13 open the folder, $14 read it)
dos_c   sta dos_hdr+1
        lda #$01
        sta dos_hdr
        lda #2
        sta dos_hl
        lda #0
        sta dos_dn
        sta dos_dn+1
        jmp dos_send

; del_pkt: the packet is deleted
del_pkt lda #<n_in
        ldy #>n_in
        jsr dos_dir
        lda #<F_NB
        sta ZP_STR
        lda #>F_NB
        sta ZP_STR+1
        lda #$01
        sta dos_hdr
        lda #$09
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jmp dos_send

; pk_at: the packet F_NB is open and at the position sp (4 bytes); cp = sp, nothing buffered. C=1: it cannot be read
pk_at   lda #<n_in
        ldy #>n_in
        jsr dos_dir
        bcs _r
        lda #DA_READ
        ldx #<F_NB
        ldy #>F_NB
        jsr dos_open
        bcs _r
        ldx #3
_c      lda sp,x
        sta dos_pos,x
        sta cp,x
        dex
        bpl _c
        lda #0
        sta bl
        sta bp
        jsr dos_seek
_r      rts

; gb: the next byte of the packet in A. C=1: the end of the file
gb      ldx bp
        cpx bl
        bcc _g
        clc
        lda cp
        adc bl
        sta cp
        bcc _c1
        inc cp+1
        bne _c1
        inc cp+2
        bne _c1
        inc cp+3
_c1     lda #200
        ldx #0
        jsr dos_read
        bcs _e
        lda uci_resp_len
        beq _e
        sta bl
        lda #0
        sta bp
        tax
_g      lda uci_resp,x
        inc bp
        clc
        rts
_e      sec
        rts

; gstr: the text up to a zero byte into (ZP_PTR), at most A characters (the rest is dropped). C=1: the end of the file
gstr    sta gm
        lda #0
        sta gy
_l      jsr gb
        bcs _e
        cmp #0
        beq _z
        ldy gy
        cpy gm
        bcs _l
        sta (ZP_PTR),y
        inc gy
        bne _l
_z      ldy gy
        lda #0
        sta (ZP_PTR),y
        clc
        rts
_e      ldy gy
        lda #0
        sta (ZP_PTR),y
        sec
        rts

; rd_msg: the next message of the packet: the strings and the first line of the text; tp = where the text goes on. C=1: the packet is over
rd_msg  ldx #3
_p      lda tp,x
        sta sp,x
        dex
        bpl _p
        jsr pk_at
        bcs _end
        jsr gb
        bcs _end
        sta t0
        jsr gb
        bcs _end
        ora t0
        beq _end                ; 00 00: the packet's end
        lda #12                 ; (the nodes, the nets, the attributes and the cost)
        sta t1
_sk     jsr gb
        bcs _end
        dec t1
        bne _sk
        lda #<F_DATE
        sta ZP_PTR
        lda #>F_DATE
        sta ZP_PTR+1
        lda #19
        jsr gstr
        bcs _end
        lda #<F_TO
        sta ZP_PTR
        lda #>F_TO
        sta ZP_PTR+1
        lda #35
        jsr gstr
        bcs _end
        lda #<F_FROM
        sta ZP_PTR
        lda #>F_FROM
        sta ZP_PTR+1
        lda #35
        jsr gstr
        bcs _end
        lda #<F_SUBJ
        sta ZP_PTR
        lda #>F_SUBJ
        sta ZP_PTR+1
        lda #47
        jsr gstr
        bcs _end
        clc                     ; where the text starts
        lda cp
        adc bp
        sta tp0
        lda cp+1
        adc #0
        sta tp0+1
        lda cp+2
        adc #0
        sta tp0+2
        lda cp+3
        adc #0
        sta tp0+3
        lda #0
        sta ended
        sta nm
        ldy #0                  ; the first line of the text: AREA:TAG
_fl     sty fy
        jsr gb
        bcs _end
        ldy fy
        cmp #13
        beq _le
        cmp #0
        bne _st
        lda #1
        sta ended               ; (the message is over: there is no text)
        bne _le
_st     cpy #21
        bcs _fl
        sta F_TAG,y
        iny
        bne _fl
_le     lda #0
        sta F_TAG,y
        clc                     ; the position after the line
        lda cp
        adc bp
        sta tp
        lda cp+1
        adc #0
        sta tp+1
        lda cp+2
        adc #0
        sta tp+2
        lda cp+3
        adc #0
        sta tp+3
        jsr dos_close
        ldx #0                  ; "AREA:"?
_ar     lda F_TAG,x
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        and #$DF
_u      cmp s_area,x
        bne _net
        inx
        cpx #5
        bcc _ar
        ldx #5                  ; the tag in capitals
_cu     lda F_TAG,x
        beq _ok
        cmp #'a'
        bcc _nx
        cmp #'{'
        bcs _nx
        and #$DF
        sta F_TAG,x
_nx     inx
        bne _cu
_ok     clc
        rts
_net    ldx #7                  ; netmail: the text starts where it did; the tag is NETMAIL
_nt     lda s_netm,x
        sta F_TAG+5,x
        dex
        bpl _nt
        ldx #3
_tq     lda tp0,x
        sta tp,x
        dex
        bpl _tq
        lda #1
        sta nm
        lda #0
        sta ended
        clc
        rts
_end    jsr dos_close
        sec
        rts

; ---- the base
; find_base: F_BN = the base of network F_NETN and tag F_TAG+5 (the last one found is remembered). C=1: none
find_base
        lda lt_ok
        beq _walk
        lda ft_net
        cmp l_net
        bne _walk
        ldx #0
_c      lda F_TAG+5,x
        cmp F_LTAG,x
        bne _walk
        cmp #0
        beq _hit
        inx
        cpx #17
        bcc _c
_hit    lda lt_ok
        cmp #2
        beq _no
        ldx #8
_h      lda F_LBN,x
        sta F_BN,x
        dex
        bpl _h
        clc
        rts
_walk   ldx #16
_w      lda F_TAG+5,x
        sta F_LTAG,x
        dex
        bpl _w
        lda ft_net
        sta l_net
        jsr walk
        bcs _nf
        ldx #8
_s      lda F_BN,x
        sta F_LBN,x
        dex
        bpl _s
        lda #1
        sta lt_ok
        clc
        rts
_nf     lda #2
        sta lt_ok
_no     sec
        rts

; walk: the folders of PROF/BOARDS: the one whose _BBS has this network and tag
walk    lda #<n_bd
        ldy #>n_bd
        jsr dos_dir
        bcs _no
        jsr ls_read
        bcs _no
        ldx #0
_ent    cpx ll_len
        bcs _no
        lda OBF,x
        sta ll_at
        inx
        ldy #0
_nm     cpx ll_len
        bcs _nz
        lda OBF,x
        cmp #$21
        bcc _nz
        cpy #8
        bcs _ns
        sta F_NB+16,y           ; (a base's name: the packet's name is kept)
        iny
_ns     inx
        bne _nm
_nz     lda #0
        sta F_NB+16,y
        stx ll_x
        lda ll_at
        and #$10
        beq _next
        lda F_NB+16
        beq _next
        cmp #'_'
        beq _next
        cmp #'.'
        beq _next
        jsr chk_base
        bcc _yes
_next   ldx ll_x
        jmp _ent
_yes    ldx #8
_cp     lda F_NB+16,x
        sta F_BN,x
        dex
        bpl _cp
        clc
        rts
_no     sec
        rts

; chk_base: F_NB+16 = a folder of BOARDS: has it TAG.INF and NET.INF like the message's? C=0: yes
chk_base
        ldx #0
        ldy #0
_a      lda s_bb,y
        beq _b
        sta PTH,x
        inx
        iny
        bne _a
_b      ldy #0
_c      lda F_NB+16,y
        beq _d
        sta PTH,x
        inx
        iny
        bne _c
_d      ldy #0
_e      lda s_bbs,y
        sta PTH,x
        beq _f
        inx
        iny
        bne _e
_f      lda #<PTH
        ldy #>PTH
        jsr dos_dir
        bcs _no
        lda #<(F_TAG+5)
        sta cep
        lda #>(F_TAG+5)
        sta cep+1
        ldx #<n_tagf
        ldy #>n_tagf
        jsr cmp_f
        bcs _no
        lda #<F_NETN
        sta cep
        lda #>F_NETN
        sta cep+1
        ldx #<n_netf
        ldy #>n_netf
        jmp cmp_f
_no     sec
        rts

; cmp_f: X/Y = a file of the current folder, ZP_PTR = a text: C=0 when the file holds that text (capitals; a line end after it is fine)
cmp_f   lda cep
        sta _m1+1
        sta _m2+1
        lda cep+1
        sta _m1+2
        sta _m2+2
        lda #DA_READ
        jsr dos_open
        bcs _no
        lda #20
        ldx #0
        jsr dos_read
        ldy #0
_l
_m1     lda $FFFF,y
        beq _e
        cpy uci_resp_len
        bcs _bad
        lda uci_resp,y
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        and #$DF
_u      sta cb
_m2     lda $FFFF,y
        cmp cb
        bne _bad
        iny
        bne _l
_e      cpy uci_resp_len
        bcs _ok
        lda uci_resp,y
        cmp #$21
        bcc _ok
_bad    lda #1
        .byte $2C
_ok     lda #0
        sta cb
        jsr dos_close
        lda cb
        cmp #1
        rts
_no     sec
        rts


        .include "cfgsave.inc"

; ---------------------------------------------------------------- data
k_net   .text "NET", 0
k_adr   .text "ADR", 0
k_on    .text "ON", 0
n_f     .text "FTN1.CFG", 0
n_prof  .text "PROF", 0
n_ftn   .text "PROF/FTN", 0
n_in    .text "PROF/FTN/IN", 0
n_out   .text "PROF/FTN/OUT", 0
n_bd    .text "PROF/BOARDS", 0
s_bb    .text "PROF/BOARDS/", 0
s_bbs   .text "/_BBS", 0
n_tagf  .text "TAG.INF", 0
n_netf  .text "NET.INF", 0
s_pkt   .text ".pkt"
s_area  .text "AREA:"
s_netm  .text "NETMAIL", 0
s_imp   .null "Imported "
s_skp   .null ", skipped "
m_nonet .null "No network is on (F3)."
m_nopkt .null "No packets."
nhas    .byte 0

nk      .byte 0
ll_len  .byte 0
ll_at   .byte 0
ll_x    .byte 0
sp      .fill 4                 ; the position asked for
cp      .fill 4                 ; the position of the piece in uci_resp
tp0     .fill 4
bl      .byte 0
bp      .byte 0
gm      .byte 0
gy      .byte 0
fy      .byte 0
cb      .byte 0
cep     .word 0
