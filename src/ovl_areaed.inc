OVL_BASE = $E000
LST      = TR_BASE              ; the list text (zero ended)
OUT      = $8800                ; the text made by X and the new list of AL
TBL      = $9600                ; the places of the entries: low bytes (64), high bytes at TBL + 64
USED     = $9680                ; X: the entries that are copied already
KA       = $96C0                ; X: the titles that are compared (24 characters in capitals)
KB       = $96E0
LNB      = $9700                ; one line (128 bytes)
TB       = $9780                ; one word of the arguments
NM       = $9790                ; a name (8 characters)
DS       = $97A0                ; a title (40 characters)
TT       = $97D0                ; the old title of an entry (40 characters)
KWB      = $9800                ; the kind word of an entry
PB       = $9880                ; a path (64 bytes)
SN       = $98C0                ; the name of an area (9 bytes)
SP       = $98C9                ; the parent of the area of this node, kept while ae_swin changes it
SV       = $98D0                ; the state of the questions of this node (17 bytes, saved in rg_pw)
LIN      = $98E4                ; the line typed (48 bytes)
MAXI     = 60
S        = $F9                  ; pointers (no call of the core keeps them)
D        = $FB
T        = $FD


; ae_msg: AY = the answer (the core shows v108)
ae_msg  jsr put_v108
        ldy #$FF                ; v119: the name of the entry worked on (NM) and a space; EAMSG shows it before the text. (NM stays: a chained part uses it)
_n      iny
        lda NM,y
        sta bi_gstr + 19 * 32,y
        bne _n
        tya
        beq _e
        lda #' '
        sta bi_gstr + 19 * 32,y
        lda #0
        sta bi_gstr + 19 * 32 + 1,y
_e      clc
        rts

; ae_sub: the second word of the operand ("AREAED K"): its first letter in capitals (0 none)
ae_sub  lda cmd_opp
        sta S
        lda cmd_opp+1
        sta S+1
        ldy #0
_a      lda (S),y
        beq _n
        iny
        cmp #' '
        bne _a
_b      lda (S),y
        cmp #' '
        bne _c
        iny
        bne _b
_c      and #$DF
        rts
_n      lda #0
        rts

; ae_tok: the next word of the arguments into TB (capitals, 12 characters at most) -> Y = its length (0: none)
ae_tok  ldx ap
_s      lda cmd_arg,x
        cmp #' '
        bne _w
        inx
        bne _s
_w      ldy #0
_c      lda cmd_arg,x
        beq _d
        cmp #' '
        beq _d
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        and #$DF
_u      cpy #12
        bcs _k
        sta TB,y
        iny
_k      inx
        bne _c
_d      lda #0
        sta TB,y
        stx ap
        rts

        .if AE2 == 0             ; (AREAED only: AREAED2 does not parse an entry)
; ae_rest: the rest of the arguments (the spaces in front of it skipped) into DS (40 characters at most) -> A = its length
ae_rest ldx ap
_s      lda cmd_arg,x
        cmp #' '
        bne _w
        inx
        bne _s
_w      ldy #0
_c      lda cmd_arg,x
        beq _d
        cpy #40
        bcs _d
        sta DS,y
        iny
        inx
        bne _c
_d      lda #0
        sta DS,y
        tya
        rts

; ae_defds: no title was typed: the name is the title
ae_defds
        ldy #0
_n      lda NM,y
        sta DS,y
        beq _e
        iny
        bne _n
_e      rts

; ae_name: the word in TB is a name (capitals and digits, 1-8) -> NM. C=1: it is not
ae_name ldy #0
_a      lda TB,y
        beq _e
        cmp #'.'                ; (NAME.ANS: the ending is left off)
        beq _e
        cmp #'0'
        bcc _bad
        cmp #'9'+1
        bcc _ok
        cmp #'A'
        bcc _bad
        cmp #'Z'+1
        bcs _bad
_ok     cpy #12
        bcs _bad
        sta NM,y
        iny
        bne _a
_e      cpy #0
        beq _bad
        lda #0
        sta NM,y
        clc
        rts
_bad    sec
        rts

        .endif
; ae_num: the word in TB is a number 1-255 -> A (0: it is not)
ae_num  ldy #0
        sty nv
_a      lda TB,y
        beq _e
        sec
        sbc #'0'
        cmp #10
        bcs _bad
        sta nd
        lda nv
        cmp #26
        bcs _bad
        asl a
        sta nt
        asl a
        asl a
        clc
        adc nt
        bcs _bad
        adc nd
        bcs _bad
        sta nv
        iny
        bne _a
_e      cpy #0
        beq _bad
        lda nv
        rts
_bad    lda #0
        rts

        .if AE2 == 0
; ae_lv: the word in TB is one digit 0-3: C=0 and lv = it
ae_lv   lda #$FF                ; (wlv = $FF: no write level typed, it is the same as the level)
        sta wlv
        lda TB+1
        beq _one
        cmp #'/'                ; "1/2": the level to read, the level to write (post, respond, upload)
        bne _no
        lda TB+3
        bne _no
        lda TB+2
        sec
        sbc #'0'
        cmp #4
        bcs _no
        sta wlv
_one    lda TB
        sec
        sbc #'0'
        cmp #4
        bcs _no
        sta lv
        clc
        rts
_no     sec
        rts

        .endif
; sk_w: S,Y: the word and the spaces after it are skipped; sk_sp: the spaces only
sk_w    lda (S),y
        beq sk_r
        cmp #' '
        beq sk_sp
        iny
        bne sk_w
sk_sp   lda (S),y
        cmp #' '
        bne sk_r
        iny
        bne sk_sp
sk_r    rts

; ae_next: S = the start of the next line (the end mark stays where it is)
ae_next ldy #0
_l      lda (S),y
        beq _z
        iny
        cmp #10
        bne _l
_z      tya
        clc
        adc S
        sta S
        bcc _r
        inc S+1
_r      rts

; ae_pname: PF_SCRATCH = the list of the caller's area (NAME.LST); ae_cname: PF_SCRATCH = NM.LST
ae_pname
        ldx cur
        lda n_area,x
        jsr ar_nptr
        jsr ar_fn               ; (in a folder: the list of the folder)
        ldy #0
_c      lda (ZP_STR),y
        beq ae_ext
        sta PF_SCRATCH,y
        iny
        bne _c
ae_cname
        ldy #0
_n      lda NM,y
        beq ae_ext
        sta PF_SCRATCH,y
        iny
        bne _n
ae_ext  ldx #0
_x      lda s_lst,x
        sta PF_SCRATCH,y
        beq _d
        inx
        iny
        bne _x
_d      rts
s_lst   .null ".LST"

; ae_swin: the node goes into a folder called NM for a moment (the services of the lists use the folder AREA/NM): n_fold and the name of
; the folder it is in are kept and NM takes their place (PF_SCRATCH is not touched); ae_swout puts them back
ae_swin ldx cur
        lda n_fold,x
        sta SP
        lda #1
        sta n_fold,x
        jsr ar_fn
        ldy #8
_s      lda (ZP_STR),y
        sta SN,y
        lda NM,y
        sta (ZP_STR),y
        dey
        bpl _s
        rts
ae_swout
        jsr ar_fn
        ldy #8
_s      lda SN,y
        sta (ZP_STR),y
        dey
        bpl _s
        ldx cur
        lda SP
        sta n_fold,x
        rts

; ae_load: the list of the caller's area is read and its entries are found (cnt, TBL). ae_nf = 1: there is no such file
ae_load jsr ae_pname
        jsr pa_mrd
        php
        pla
        lsr a
        lda #0
        rol a
        sta ae_nf
; ae_index: the entries of the text at LST (cnt, TBL)
ae_index
        lda #0
        sta cnt
        lda #<LST
        sta S
        lda #>LST
        sta S+1
_ln     ldy #0
        lda (S),y
        beq _dn
        ldy #3
_ck     lda (S),y
        and #$DF
        cmp s_item,y
        bne _no
        dey
        bpl _ck
        ldx cnt
        cpx #MAXI
        bcs _no
        lda S
        sta TBL,x
        lda S+1
        sta TBL+64,x
        inc cnt
_no     jsr ae_next
        jmp _ln
_dn     rts
s_item  .text "ITEM"

; ae_pl: D = the place of entry X (0 based)
ae_pl   lda TBL,x
        sta D
        lda TBL+64,x
        sta D+1
        rts

; ae_del: entry X is cut out of the text
ae_del  jsr ae_pl
        lda D
        sta S
        lda D+1
        sta S+1
        jsr ae_next
        ldy #0
_m      lda (S),y
        sta (D),y
        beq _d
        iny
        bne _m
        inc S+1
        inc D+1
        bne _m
_d      rts

; ae_ins: the line in LNB (ae_ll bytes) is put in at (D); the rest of the text moves up
ae_ins  lda D
        sta ip
        lda D+1
        sta ip+1
        lda D
        sta S
        lda D+1
        sta S+1
_f      ldy #0                  ; S = the end mark
        lda (S),y
        beq _g
        inc S
        bne _f
        inc S+1
        bne _f
_g      lda S
        clc
        adc ae_ll
        sta D
        lda S+1
        adc #0
        sta D+1
_c      ldy #0                  ; from the end mark down to the place, one byte at a time
        lda (S),y
        sta (D),y
        lda S
        cmp ip
        bne _n
        lda S+1
        cmp ip+1
        beq _cp
_n      lda S
        bne _s1
        dec S+1
_s1     dec S
        lda D
        bne _d1
        dec D+1
_d1     dec D
        jmp _c
_cp     lda ip
        sta D
        lda ip+1
        sta D+1
        ldy #0
_l      cpy ae_ll
        bcs _x
        lda LNB,y
        sta (D),y
        iny
        bne _l
_x      rts

; ae_end: D = the end mark of the text at LST; ae_nz = 1 when the text does not end with a line feed
ae_end  lda #<LST
        sta S
        lda #>LST
        sta S+1
_f      ldy #0
        lda (S),y
        beq _g
        inc S
        bne _f
        inc S+1
        bne _f
_g      lda S
        sta D
        lda S+1
        sta D+1
        lda #0
        sta ae_nz
        lda S
        cmp #<LST
        bne _nz
        lda S+1
        cmp #>LST
        beq _r                  ; (an empty text)
_nz     lda S
        sec
        sbc #1
        sta T
        lda S+1
        sbc #0
        sta T+1
        ldy #0
        lda (T),y
        cmp #10
        beq _r
        inc ae_nz
_r      rts

; ae_mk: LNB = "ITEM  L  kind NAME title" CR LF (the level in lv, the kind word at (T), NM, DS) -> ae_ll
ae_mk   ldx #0
_a      lda s_item,x
        sta LNB,x
        inx
        cpx #4
        bcc _a
        lda #' '
        sta LNB,x
        inx
        sta LNB,x
        inx
        lda lv
        clc
        adc #'0'
        sta LNB,x
        inx
        .if AE2 == 0
        lda wlv                 ; a write level of its own: "1/2"
        bmi _nw
        cmp lv
        beq _nw
        clc
        adc #'0'
        pha
        lda #'/'
        sta LNB,x
        inx
        pla
        sta LNB,x
        inx
_nw     .endif
        lda #' '
        sta LNB,x
        inx
        sta LNB,x
        inx
        ldy #0
_k      lda (T),y
        beq _kd
        sta LNB,x
        inx
        iny
        bne _k
_kd     lda #' '
        sta LNB,x
        inx
        ldy #0
_n      lda NM,y
        beq _nd
        sta LNB,x
        inx
        iny
        bne _n
_nd     lda #' '
        sta LNB,x
        inx
        ldy #0
_t      lda DS,y
        beq _td
        sta LNB,x
        inx
        iny
        bne _t
_td     lda #13
        sta LNB,x
        inx
        lda #10
        sta LNB,x
        inx
        stx ae_ll
        rts

; ae_save: the text at LST is written to the list of the caller's area. C=1 failed
ae_save jsr ae_pname
        lda #<LST
        ldy #>LST
        jmp pa_mwr

; ae_append: the line in LNB goes to the end of the list text, which is written. C=1 failed
        .if AE2 == 0
ae_append
        jsr ae_app
        jmp ae_save
        .endif
ae_app  jsr ae_end
        lda ae_nz
        beq _put
        ldy #0                  ; the last line has no line break: one is added first
        lda #13
        sta (D),y
        iny
        lda #10
        sta (D),y
        iny
        lda #0
        sta (D),y
        lda D
        clc
        adc #2
        sta D
        bcc _put
        inc D+1
_put    jsr ae_ins
        rts

; ae_fail: the file could not be written
ae_fail lda #<m_fail
        ldy #>m_fail
        jmp ae_msg

; ae_dec: A = 1-99, Y = the place in OUT: the number is written there
ae_dec  ldx #'0'
_t      cmp #10
        bcc _u
        sbc #10
        inx
        bne _t
_u      pha
        cpx #'0'
        beq _o
        txa
        sta OUT,y
        iny
_o      pla
        clc
        adc #'0'
        sta OUT,y
        iny
        rts

; ae_pick: the first argument is an entry number: the list is read -> X = the entry (0 based), pk = its number.
; A wrong one ends the command (the return into the routine of the letter is dropped).
ae_pick jsr ae_tok
        jsr ae_num
        beq _bad
        sta pk
        jsr ae_load
        lda cnt
        beq _none
        lda pk
        cmp cnt
        beq _ok
        bcs _bad
_ok     ldx pk
        dex
        rts
_none   lda #<m_none
        ldy #>m_none
        bne _x
_bad    lda #<m_nonum
        ldy #>m_nonum
_x      tax
        pla
        pla
        txa
        jmp ae_msg

; ---- the data
        .if AE2 == 0
k_pfile .null "pfile"
        .endif
k_file  .null "file"
        .if AE2 == 0
k_folder .null "folder"
        .endif
m_nolist .null "No list."
        .if AE2 == 0
m_unk   .null "Unknown."
        .endif
        .if AE2 == 0
m_ua    .null "Usage: A name [0-3] [title]"
        .endif
        .if AE2
m_uml   .null "Usage: ML from to"
        .endif
        .if AE2 == 0
m_nomod .null "Not a PFile."
        .endif
        .if AE2 == 0
m_used  .null "Name in use."
        .endif
        .if AE2 == 0
m_full  .null "List full."
        .endif
m_none  .null "Empty."
m_nonum .null "No item."
m_fail  .null "Write failed."
m_added .null "Added."
m_gone  .null "Removed."
        .if AE2
m_changed .null "Changed."
        .endif
        .if AE2
m_moved .null "Moved."
        .endif
        .if AE2                 ; (AREAED2 only: AE2 = 1 there, 0 in AREAED)
m_sorted .null "Sorted."
        .endif
ap      .byte 0
cnt     .byte 0
lv      .byte 0
pk      .byte 0
        .if AE2
pk2     .byte 0
        .endif
nv      .byte 0
nd      .byte 0
nt      .byte 0
        .if AE2 == 0            ; (AREAED only)
ol      .byte 0
ow      .byte 0
wlv     .byte $FF
        .endif
ae_nf   .byte 0
        .if AE2
ae_nf2  .byte 0
        .endif
ae_nz   .byte 0
ae_ll   .byte 0
        .if AE2 == 0
ae_hl   .byte 0
ae_hd   .byte 0
        .endif
ip      .word 0
        .if AE2
oi      .byte 0
best    .byte 0
ci      .byte 0
kx      .byte 0
kn      .byte 0
t_exts  .text "ANSP80P40ASCLST"
        .endif
ex      .byte 0
ey      .byte 0
