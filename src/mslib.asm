; mslib.asm - shared by MSGS.OVL and MSGS2.OVL: the state of the caller in a base, the paths, BASE.INF, the index records, the read pointer.
; The includer defines REC, PTH and NMB (scratch areas) first.

TN      = PF_SCRATCH + 192      ; the name of the other base (16 letters, zero ended)
        .include "edvars.asm"
; ---- the state of the caller (rg_pw of the node)
st_ptr  lda cur
        asl a
        asl a
        asl a
        asl a
        clc
        adc cur
        tax
        rts
st_load jsr st_ptr
        lda rg_pw,x
        sta cs
        lda rg_pw+1,x
        sta cs+1
        lda rg_pw+2,x
        sta cm
        lda rg_pw+3,x
        sta cm+1
        rts
        .if MS3 == 0
st_put  jsr st_ptr
        lda cs
        sta rg_pw,x
        lda cs+1
        sta rg_pw+1,x
        lda cm
        sta rg_pw+2,x
        lda cm+1
        sta rg_pw+3,x
        rts
        .endif

; ---- paths and names
; bdir: PTH = PROF/<the area>/<the name of the base>, pl = its length: the folder of the base, where its files are (a file base) and its posts (<shard>/M*.TXT)
; bbdir: the same and /_BBS: the meta of the base is there (BASE.INF, ITEMS and the index <shard>/IDX), none of its content (docs/meta-layout-plan.md)
bbdir   jsr bdir
        ldx pl
        ldy #s_bbs-s_bases
        jsr cpz
        stx pl
        rts
; cpz: the zero ended text at s_bases + Y is copied to PTH from X on; X = its end (the zero is there)
cpz     lda s_bases,y
        sta PTH,x
        beq _r
        inx
        iny
        bne cpz
_r      rts
        .if MS_BD == 0          ; (FTNIN.OVL has its own: it does not work for a caller in a base)
bdir    ldx cur
        lda n_area,x
        jsr ar_dir              ; sc_dir = <the area>/<the base the caller is in>
        ldx #0
        ldy #0
        jsr cpz
        ldy #0
_b      lda sc_dir,y
        beq _e
        sta PTH,x
        inx
        iny
        cmp #'/'
        bne _b
        .if MS3
        lda tgt                 ; M: the other base (TN) is in the same area
        beq _b
        ldy #0
_t      lda TN,y
        sta PTH,x
        beq _y
        inx
        iny
        bne _t
        .else
        beq _b                  ; (a slash: the rest of the name goes on)
        .endif
_e      lda #0
        sta PTH,x
_y      stx pl
        rts
        .endif
; bshard: A = a shard number: PTH = the folder of that shard
bshardi pha                     ; (the index of the shard: in _BBS)
        jsr bbdir
        jmp bs_c
bshard  pha                     ; (the posts of the shard: in the folder of the base)
        jsr bdir
bs_c    ldx pl
        lda #'/'
        sta PTH,x
        inx
        pla
        pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta PTH,x
        inx
        pla
        and #15
        jsr hexd
        sta PTH,x
        inx
        lda #0
        sta PTH,x
        rts
hexd    ora #'0'
        cmp #'9'+1
        bcc _r
        adc #6
_r      rts
; mname: NMB = M<mn as 5 hex digits>.TXT
mname   lda #'M'
        sta NMB
        lda #'0'
        sta NMB+1
        lda mn+1
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta NMB+2
        lda mn+1
        and #15
        jsr hexd
        sta NMB+3
        lda mn
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta NMB+4
        lda mn
        and #15
        jsr hexd
        sta NMB+5
        ldx #0
_e      lda s_txt,x
        sta NMB+6,x
        beq _r
        inx
        bne _e
_r      rts

; inf_get: nx = the number the next message gets, rt = the newest root (BASE.INF); an empty base without the file: 1 and 0
inf_get jsr bbdir
        lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcs _f
        lda #DA_READ
        ldx #<n_inf
        ldy #>n_inf
        jsr dos_open
        bcs _f
        lda #11
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #11
        bcc _fc
        ldx #1
        jsr hex4
        sta nx
        sty nx+1
        ldx #7
        jsr hex4
        sta rt
        sty rt+1
        jsr dos_close
        clc
        rts
_fc     jsr dos_close
_f      lda #1                  ; no BASE.INF: a base that has no message yet (it is made by the first post)
        sta nx
        lda #0
        sta nx+1
        sta rt
        sta rt+1
        clc
        rts
; hex4: four hex digits at uci_resp + X -> A/Y
hex4    lda #0
        sta h0
        sta h1
        ldy #4
_h      lda uci_resp,x
        sec
        sbc #'0'
        cmp #10
        bcc _o
        sbc #7
_o      and #15
        asl h0
        rol h1
        asl h0
        rol h1
        asl h0
        rol h1
        asl h0
        rol h1
        ora h0
        sta h0
        inx
        dey
        bne _h
        lda h0
        ldy h1
        rts

; rec_open: A = the mode: the IDX file of the shard of message mn is open and at the record of mn. C=1: no shard folder or file
rec_open
        pha
        lda mn
        sec
        sbc #1
        sta t0
        lda mn+1
        sbc #0
        sta t1
        lsr a
        jsr bshardi
        lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcs _p
        pla
        ldx #<n_idx
        ldy #>n_idx
        jsr dos_open
        bcs _f
rec_seek = *
        lda t1                  ; position = ((n - 1) mod 512) * 64
        and #1
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        sta dos_pos+1
        lda t0
        lsr a
        lsr a
        ora dos_pos+1
        sta dos_pos+1
        lda t0
        and #3
        lsr a
        ror a
        ror a
        sta dos_pos
        jmp dos_seek
_p      pla
_f      sec
        rts
; rec_get: the record of message mn -> REC. C=1: there is none
rec_get lda mn
        ora mn+1
        beq _f
        lda #DA_READ
        jsr rec_open
        bcs _f
        lda #64
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #64
        bcc _c
        ldx #63
_cp     lda uci_resp,x
        sta REC,x
        dex
        bpl _cp
        jsr dos_close
        lda REC
        beq _f
        clc
        rts
_c      jsr dos_close
_f      sec
        rts
; rec_put: REC is the record of message mn (the file is made when it is the first of its shard)
rec_put lda #DA_RW
        jsr rec_open
        bcc _w
        jsr ensure              ; (the shard of the index in _BBS is made with the folders on the way)
        lda #DA_CREATE
        jsr rec_open
        bcs _r
_w      lda #<REC
        ldx #>REC
        ldy #64
        jsr wr_buf
        jmp dos_close
_r      rts
; wr_buf: A/X = a buffer, Y = its length (below 256) -> written to the open file
wr_buf  sta dos_dp
        stx dos_dp+1
        sty dos_dn
        lda #0
        sta dos_dn+1
        jmp dos_write

; ---- the pointer: the last message this caller read in this base (an overlay that does not use it sets MS_PTR = 0: MSGS, MSGS3, MSGS4, ADOPT)
        .if MS_PTR
; ptr_dir: PTH = PROF/USERS/<account, 3 digits>, NMB = <base>.PTR; the folder is made when it is not there. C=1: no folder
ptr_dir ldx #0
_a      lda s_users,x
        sta PTH,x
        beq _b
        inx
        bne _a
_b      ldy cur
        lda n_uidx,y
        ldy #'0'-1
_h      iny
        sec
        sbc #100
        bcs _h
        adc #100
        pha
        tya
        sta PTH,x
        inx
        pla
        ldy #'0'-1
_t      iny
        sec
        sbc #10
        bcs _t
        adc #10
        pha
        tya
        sta PTH,x
        inx
        pla
        ora #'0'
        sta PTH,x
        inx
        lda #0
        sta PTH,x
        jsr ar_fn
        ldy #0
_n      lda (ZP_STR),y
        beq _e
        sta NMB,y
        iny
        bne _n
_e      ldx #0
_x      lda s_ptr,x
        sta NMB,y
        beq _g
        inx
        iny
        bne _x
_g      lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcc _r
        lda #<PTH
        ldy #>PTH
        jsr dos_mkdir
        lda #<PTH
        ldy #>PTH
        jmp pf_cd
_r      rts
; ptr_get: pt = the pointer (0 when there is none)
ptr_get lda #0
        sta pt
        sta pt+1
        jsr ptr_dir
        bcs _r
        lda #DA_READ
        ldx #<NMB
        ldy #>NMB
        jsr dos_open
        bcs _r
        lda #5
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #5
        bcc _c
        ldx #1
        jsr hex4
        sta pt
        sty pt+1
_c      jmp dos_close
_r      rts
; ptr_put: the pointer file says mn
ptr_put jsr ptr_dir
        bcs _r
        lda #DA_CREATE
        ldx #<NMB
        ldy #>NMB
        jsr dos_open
        bcs _r
        lda #'0'
        sta PTH
        lda mn+1
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta PTH+1
        lda mn+1
        and #15
        jsr hexd
        sta PTH+2
        lda mn
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexd
        sta PTH+3
        lda mn
        and #15
        jsr hexd
        sta PTH+4
        lda #<PTH
        sta dos_dp
        lda #>PTH
        sta dos_dp+1
        lda #5
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        jmp dos_close
_r      rts
        .endif
s_bases .null "PROF/"
s_bbs   .null "/_BBS"
s_users .null "PROF/USERS/"
s_txt   .null ".TXT"
s_ptr   .null ".PTR"
n_idx   .null "IDX"
n_inf   .null "BASE.INF"

cs      .word 0                 ; the next item of the list (0: the first, the oldest)
cm      .word 0                 ; the message read last
mn      .word 0                 ; the message at hand
nx      .word 0
rt      .word 0
pt      .word 0
pl      .byte 0
t0      .byte 0
t1      .byte 0
h0      .byte 0
h1      .byte 0

; o_ch: A = a character of the text -> OUT, as this terminal wants it (CR LF, or CR; letters swapped for PETSCII)
o_ch    sty oy
        cmp #10
        beq _x
        ldx cur
        ldy nterm,x
        cmp #13
        bne _c
        ldx oi
        sta OUT,x
        inx
        cpy #TERM_PET
        beq _s
        lda #10
        sta OUT,x
        inx
_s      stx oi
        jmp _x
_c      cpy #TERM_PET
        bne _p
        cmp #'A'
        bcc _p
        cmp #'Z'+1
        bcs _lo
        adc #$80
        bne _p
_lo     cmp #'a'
        bcc _p
        cmp #'z'+1
        bcs _p
        sbc #$1F
_p      ldx oi
        sta OUT,x
        inc oi
_x      ldy oy
        rts
o_flush lda oi
        beq _r
        pha
        lda #<OUT
        sta ZP_SRC
        lda #>OUT
        sta ZP_SRC+1
        ldx cur
        pla
        jsr node_write
        lda #0
        sta oi
_r      rts


; ---- the text to ($F7), as the list of an area appends it
ob_put  sty oy
        ldy #0
        sta ($F7),y
        inc $F7
        bne _r
        inc $F8
_r      ldy oy
        rts
        .if MS5 == 0
ob_str  sta ZP_STR
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _d
        jsr ob_put
        iny
        bne _l
_d      rts
; ob_msg: AY = a text on a line of its own
ob_msg  pha
        tya
        pha
        lda #<AL_3
        ldy #>AL_3
        jsr ob_str
        pla
        tay
        pla
        jsr ob_str
        lda #<AL_3
        ldy #>AL_3
        jmp ob_str
        .endif

; ob_dec: AY = a number, in decimal without leading zeros
ob_dec  sta dv
        sty dv+1
        lda #0
        sta dz
        tax
_p      lda #0
        sta dc
_s      lda dv
        sec
        sbc pw_lo,x
        sta dt
        lda dv+1
        sbc pw_hi,x
        bcc _o
        sta dv+1
        lda dt
        sta dv
        inc dc
        bne _s
_o      lda dc
        bne _w
        ldy dz
        bne _w
        cpx #4
        bne _n
_w      ora #'0'
        jsr ob_put
        inc dz
_n      inx
        cpx #5
        bcc _p
        rts
pw_lo   .byte <10000, <1000, <100, <10, <1
pw_hi   .byte >10000, >1000, >100, >10, >1


oi      .byte 0
oy      .byte 0
dv      .word 0
dc      .byte 0
dt      .byte 0
dz      .byte 0

        .if MS_LNK              ; (MSGS2 and MSGS4 only)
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

        .endif
; inf_put: BASE.INF = the number after nn and rn, the newest root
inf_put jsr bbdir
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
tgt     .byte 0
lr      .word 0
ll      .word 0
rn      .word 0

; msg_open: the file of message mn, open for reading. C=1: not there. msg_opn: A = the mode (DA_CREATE writes it again)
msg_open
        lda #DA_READ
msg_opn pha
        lda mn
        sec
        sbc #1
        lda mn+1
        sbc #0
        lsr a
        jsr bshard
        lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcs _x
        jsr mname
        pla
        ldx #<NMB
        ldy #>NMB
        jmp dos_open
_x      pla
        rts

        .if MS_ARG              ; (not MSGS2 and ADOPT)
; argnum: the number typed after the command (cmd_arg) -> an (0: none)
argnum  ldy #0
argnum_y lda #0
        sta an
        sta an+1
_d      lda cmd_arg,y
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
        bne _d
_e      rts
        .endif
an      .word 0

; ---- the items: a root has the item number (REC+3 low, REC+6 high), ITEMS in the folder of the base maps item n to the number of its root (two bytes at 2 * (n - 1)).
; A response is addressed as n/k: the k-th message down the chain of item n.
n_itm   .null "ITEMS"
it      .word 0
rk      .byte 0
ay      .byte 0
; itm_open: A = the mode: ITEMS is open and at the entry of item it. C=1: no file, or an item above 32,768
itm_open
        pha
        lda it
        sec
        sbc #1
        sta t0
        lda it+1
        sbc #0
        bmi _p
        sta t1
        jsr bbdir
        lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcs _p
        pla
        ldx #<n_itm
        ldy #>n_itm
        jsr dos_open
        bcs _f
        lda t0
        asl a
        sta dos_pos
        lda t1
        rol a
        sta dos_pos+1
        jmp dos_seek
_p      pla
_f      sec
        rts
; itm_get: the root of item it -> mn. C=1: there is none
itm_get lda #DA_READ
        jsr itm_open
        bcs _f
        lda #2
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #2
        bcc _c
        lda uci_resp
        sta mn
        lda uci_resp+1
        sta mn+1
        jsr dos_close
        lda mn
        ora mn+1
        beq _f
        clc
        rts
_c      jsr dos_close
_f      sec
        rts
; itm_put: message mn is the root of item it
itm_put lda #DA_RW
        jsr itm_open
        bcc _w
        lda #DA_CREATE
        jsr itm_open
        bcs _r
_w      lda mn
        sta NMB
        lda mn+1
        sta NMB+1
        lda #<NMB
        ldx #>NMB
        ldy #2
        jsr wr_buf
        jmp dos_close
_r      rts
; next_item: it = the number the next root gets (the newest root's, rt, plus one)
next_item
        lda #1
        sta it
        lda #0
        sta it+1
        lda rt
        ora rt+1
        beq _r
        lda rt
        sta mn
        lda rt+1
        sta mn+1
        jsr rec_get
        bcs _r
        lda REC+3
        clc
        adc #1
        sta it
        lda REC+6
        adc #0
        sta it+1
_r      rts
        .if MS_ARG
; argmsg: "n" or "n/k" after the command -> an = the message (n alone: the root of item n), Y = after it. C=0 and an=0: nothing typed; C=1: there is no such message
argmsg  jsr argnum
        lda an
        ora an+1
        beq _z
        sty ay
        lda #0
        sta rk
        lda cmd_arg,y
        cmp #'/'
        bne _go
        iny
_k      lda cmd_arg,y
        sec
        sbc #'0'
        cmp #10
        bcs _e
        sta t0
        lda rk
        asl a
        sta t1
        asl a
        asl a
        clc
        adc t1
        adc t0
        sta rk
        iny
        bne _k
_e      sty ay
_go     lda an
        sta it
        lda an+1
        sta it+1
        jsr itm_get
        bcs _x
_w      lda rk
        beq _d
        dec rk
        jsr rec_get
        bcs _x
        lda REC+7
        sta mn
        lda REC+8
        sta mn+1
        ora mn
        bne _w
        beq _x
_d      lda mn
        sta an
        lda mn+1
        sta an+1
        ldy ay
_z      clc
        rts
_x      lda #0
        sta an
        sta an+1
        ldy ay
        sec
        rts
        .endif
; o_dec: A/Y = a number, written to the caller (o_ch)
o_dec   pha
        lda $F7
        sta od7
        lda $F8
        sta od7+1
        lda #<NMB
        sta $F7
        lda #>NMB
        sta $F8
        pla
        jsr ob_dec
        lda $F7
        sec
        sbc #<NMB
        sta odn
        lda od7
        sta $F7
        lda od7+1
        sta $F8
        ldx #0
_l      cpx odn
        bcs _r
        stx odx
        lda NMB,x
        jsr o_ch
        ldx odx
        inx
        bne _l
_r      rts
od7     .word 0
odn     .byte 0
odx     .byte 0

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

; ensure: PTH is a folder, made with the ones on the way when it is not there. C=1: it cannot be made
ensure  lda #<PTH
        ldy #>PTH
        jsr pf_cd
        bcc _r
        ldx #4                  ; (PROF is there)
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
