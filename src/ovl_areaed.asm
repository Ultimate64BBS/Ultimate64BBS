; ovl_areaed.asm - the area editor: A, AL, AT, K, ML and X on the list NAME.LST of the caller's area (sysop commands, level 3).
;
; It replaces the PFile PFADM (2026-12-09). A command line of an area's .MEN names it: "A, ADD  3  entry AREAED A": the first letter of
; the operand sends the command to the core (area_edit in board.asm), the second word says which one: A add a PFile, L (AL) add an area,
; T (AT) change an entry, K remove, M (ML) move, X alphabetize. The arguments are typed after the command (cmd_arg, 40 characters):
;   A folder [level] [title]   a PFile of LOCAL/MODULES/PFILES/<folder> as an entry (level 0-3, default 1; the title is the folder's name if none)
;   AL name [title]            a sub-area: its list NAME.LST is made (an existing one is used as it is) and an entry for it is added
;   AT n [level] [title]       entry n gets a new level and/or title (its kind and name stay)
;   K n                        remove entry n
;   ML from to                 entry from becomes the entry number to
;   X                          the entries sorted by their titles
; The list is read and written with the services of the PFiles (pa_mrd, pa_mwr; pa_mwr sets pf_rl: the core reads the lists again after this
; overlay). The text is in the transient buffer (LST), the places of the entries in TBL. The answer is a line in v108 (put_v108, 31 characters
; at most), which the core shows.

        .enc "none"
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
MAXI     = 60
S        = $F9                  ; pointers (no call of the core keeps them)
D        = $FB
T        = $FD

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ae_entry

ae_entry:
        lda #0
        sta ap
        sta ea_res
        lda ovl_op
        beq _cmd
        jmp ae_inp
_cmd    ldx cur
        lda n_area,x
        bne _a
        lda #<m_nolist          ; (the main menu has no list of entries)
        ldy #>m_nolist
        bne ae_msg
_a      jsr ae_sub
        ldx #5
_f      cmp t_sub,x
        beq _g
        dex
        bpl _f
        lda #<m_unk
        ldy #>m_unk
        bne ae_msg
_g      cpx #5
        beq ae_run
        lda cmd_arg             ; nothing typed after the command: ask for it
        bne ae_run
        stx SV
        sta SV+1
        sta SV+2
        jmp ae_prompt
ae_run  txa
        asl a
        tax
        lda t_jmp+1,x
        pha
        lda t_jmp,x
        pha
        rts                     ; (the routine of the letter, through the stack)
t_sub   .text "ALTKMX"
t_jmp   .word ae_add-1, ae_al-1, ae_at-1, ae_kill-1, ae_move-1, ae_sort-1

; ae_msg: AY = the answer (the core shows v108)
ae_msg  jsr put_v108
        clc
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
        cmp #'0'
        bcc _bad
        cmp #'9'+1
        bcc _ok
        cmp #'A'
        bcc _bad
        cmp #'Z'+1
        bcs _bad
_ok     cpy #8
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

; ae_lv: the word in TB is one digit 0-3: C=0 and lv = it
ae_lv   lda TB+1
        bne _no
        lda TB
        sec
        sbc #'0'
        cmp #4
        bcs _no
        sta lv
        clc
        rts
_no     sec
        rts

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

; ae_load: the list of the caller's area is read and its entries are found (cnt, TBL). ae_nf = 1: there is no such file
ae_load jsr ae_pname
        jsr pa_mrd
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
ae_append
        jsr ae_end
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
        jmp ae_save

; ae_fail: the file could not be written
ae_fail lda #<m_fail
        ldy #>m_fail
        jmp ae_msg

; ---- A folder [level] [title]
ae_add  jsr ae_tok
        jsr ae_name
        bcc _n
        lda #<m_ua
        ldy #>m_ua
        jmp ae_msg
_n      lda #1
        sta lv
        lda ap
        pha
        jsr ae_tok              ; a level 0-3 as the second word
        jsr ae_lv
        bcs _nl
        pla
        jmp _t
_nl     pla
        sta ap
        lda #1
        sta lv
_t      jsr ae_rest
        bne _h
        jsr ae_defds
_h      lda #<NM
        ldy #>NM
        jsr pa_modok
        bcc _ex
        lda #<m_nomod
        ldy #>m_nomod
        jmp ae_msg
_ex     jsr ae_load
        lda cnt
        cmp #MAXI
        bcc _ok
        lda #<m_full
        ldy #>m_full
        jmp ae_msg
_ok     lda #<k_pfile
        sta T
        lda #>k_pfile
        sta T+1
        jsr ae_mk
        jsr ae_append
        bcs ae_fail
        lda #<m_added
        ldy #>m_added
        jmp ae_msg

; ---- AL name [title]
ae_al   jsr ae_tok
        jsr ae_name
        bcc _n
        lda #<m_ual
        ldy #>m_ual
        jmp ae_msg
_n      jsr ae_rest
        bne _h
        jsr ae_defds
_h      lda #<NM
        ldy #>NM
        jsr pa_modok
        bcs _nf
        lda #<m_used            ; a PFile has that name
        ldy #>m_used
        jmp ae_msg
_nf     jsr ae_cname            ; a list of that name is there already: it is taken into the list as it is
        jsr pa_mrd
        lda #0
        rol a
        pha
        jsr ae_load
        pla
        sta ae_nf2
        lda cnt
        cmp #MAXI
        bcc _ok
        lda #<m_full
        ldy #>m_full
        jmp ae_msg
_ok     lda ae_nf2
        beq _ent                ; (the list is there)
        ldy #0                  ; its list: TITLE  9  title (n) title, n = the number of the entry in this list
        ldx #0
_t1     lda s_title,x
        sta OUT,y
        inx
        iny
        cpx #s_title_e-s_title
        bcc _t1
        lda cnt
        clc
        adc #1
        jsr ae_dec
        lda #')'
        sta OUT,y
        iny
        lda #' '
        sta OUT,y
        iny
        ldx #0
_t2     lda DS,x
        beq _t3
        sta OUT,y
        inx
        iny
        bne _t2
_t3     lda #13
        sta OUT,y
        iny
        lda #10
        sta OUT,y
        iny
        lda #0
        sta OUT,y
        jsr ae_cname
        lda #<OUT
        ldy #>OUT
        jsr pa_mwr
        bcs ae_fail
        jsr ae_load             ; (the transient buffer was used: the list of the area again)
_ent    lda #1
        sta lv
        lda #<k_area
        sta T
        lda #>k_area
        sta T+1
        jsr ae_mk
        jsr ae_append
        bcs ae_fail
        lda #<m_added
        ldy #>m_added
        jmp ae_msg
s_title .text "TITLE  9  title ("
s_title_e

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

; ---- K n
ae_kill jsr ae_pick
        jsr ae_del
        jsr ae_save
        bcs ae_fail
        lda #<m_gone
        ldy #>m_gone
        jmp ae_msg

; ---- AT n [level] [title]
ae_at   jsr ae_pick
        stx pk                  ; (now the entry's place in the table, 0 based)
        lda ap
        pha
        jsr ae_tok              ; a level 0-3 as the second word
        jsr ae_lv
        bcs _nl
        pla                     ; (a level: the title follows it)
        lda #1
        sta ae_hl
        jmp _r
_nl     lda TB                  ; "-": the level stays, and the word is not a title
        cmp #'-'
        bne _nl0
        lda TB+1
        bne _nl0
        pla
        lda #0
        sta ae_hl
        jmp _r
_nl0    pla
        sta ap
        lda #0
        sta ae_hl
_r      jsr ae_rest
        sta ae_hd
        ldx pk
        jsr ae_pl
        lda D                   ; the old entry: its level, kind, name and title
        sta S
        lda D+1
        sta S+1
        ldy #0
        jsr sk_w                ; ITEM
        lda (S),y
        sec
        sbc #'0'
        cmp #4
        bcc _lo
        lda #1
_lo     sta ol
        jsr sk_w                ; the level
        ldx #0
_k      lda (S),y
        beq _kd
        cmp #' '
        beq _kd
        sta KWB,x
        inx
        iny
        bne _k
_kd     lda #0
        sta KWB,x
        jsr sk_sp
        ldx #0
_nn     lda (S),y
        beq _nd
        cmp #' '
        beq _nd
        cmp #13
        beq _nd
        cmp #10
        beq _nd
        cpx #8
        bcs _nd
        sta NM,x
        inx
        iny
        bne _nn
_nd     lda #0
        sta NM,x
        jsr sk_sp
        ldx #0
_tt     lda (S),y
        beq _td
        cmp #13
        beq _td
        cmp #10
        beq _td
        cpx #40
        bcs _td
        sta TT,x
        inx
        iny
        bne _tt
_td     lda #0
        sta TT,x
        lda ae_hl               ; the new level, or the old one
        bne _nl2
        lda ol
        sta lv
_nl2    lda ae_hd               ; the new title, or the old one
        bne _nt
        ldy #0
_ot     lda TT,y
        sta DS,y
        beq _nt
        iny
        bne _ot
_nt     lda #<KWB
        sta T
        lda #>KWB
        sta T+1
        jsr ae_mk
        ldx pk
        jsr ae_del
        ldx pk
        jsr ae_pl
        jsr ae_ins
        jsr ae_save
        bcs ae_fail
        lda #<m_changed
        ldy #>m_changed
        jmp ae_msg

; ---- ML from to
ae_move jsr ae_pick
        stx pk
        jsr ae_tok
        jsr ae_num
        bne _g
        lda #<m_uml
        ldy #>m_uml
        jmp ae_msg
_g      sta pk2
        ldx pk                  ; the line of the entry into LNB (with its line break)
        jsr ae_pl
        lda D
        sta S
        lda D+1
        sta S+1
        ldy #0
_c      lda (S),y
        beq _ce
        sta LNB,y
        iny
        cmp #10
        bne _c
        jmp _cd
_ce     lda #13
        sta LNB,y
        iny
        lda #10
        sta LNB,y
        iny
_cd     sty ae_ll
        ldx pk
        jsr ae_del
        jsr ae_index
        lda pk2                 ; it becomes the entry number pk2
        cmp cnt
        beq _in
        bcc _in
        jsr ae_end              ; (behind the last one: at the end)
        lda ae_nz
        beq _put
        jmp _brk
_in     tax
        dex
        jsr ae_pl
_put    jsr ae_ins
        jsr ae_save
        bcs ae_fail
        lda #<m_moved
        ldy #>m_moved
        jmp ae_msg
_brk    ldy #0                  ; the last line had no line break: it gets one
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
        jmp _put

; ---- X
ae_sort jsr ae_load
        lda cnt
        bne _y
        lda #<m_none
        ldy #>m_none
        jmp ae_msg
_y      lda #<LST               ; the text in front of the first entry is kept
        sta S
        lda #>LST
        sta S+1
        lda #<OUT
        sta T
        lda #>OUT
        sta T+1
_h      lda S
        cmp TBL
        bne _hc
        lda S+1
        cmp TBL+64
        beq _hd
_hc     ldy #0
        lda (S),y
        sta (T),y
        inc S
        bne _h1
        inc S+1
_h1     inc T
        bne _h
        inc T+1
        jmp _h
_hd     ldx #0
        txa
_u      sta USED,x
        inx
        cpx #64
        bcc _u
        sta oi
_o      lda #$FF                ; the smallest title of the entries that are not copied yet
        sta best
        ldx #0
_i      lda USED,x
        bne _nx
        lda best
        cmp #$FF
        bne _cmp
        stx best
        jmp _nx
_cmp    stx ci
        lda #0
        jsr ae_key
        ldx best
        lda #$20
        jsr ae_key
        ldy #0
_cm     lda KA,y
        cmp KB,y
        bne _df
        iny
        cpy #24
        bcc _cm
        bcs _keep               ; (the same: the first one stays first)
_df     bcs _keep               ; (this one is not smaller)
        lda ci
        sta best
_keep   ldx ci
_nx     inx
        cpx cnt
        bcc _i
        ldx best                ; its line to the output
        lda #1
        sta USED,x
        lda TBL,x
        sta S
        lda TBL+64,x
        sta S+1
        ldy #0
_cl     lda (S),y
        beq _nlb
        sta (T),y
        iny
        cmp #10
        bne _cl
        beq _adv
_nlb    lda #13
        sta (T),y
        iny
        lda #10
        sta (T),y
        iny
_adv    tya
        clc
        adc T
        sta T
        bcc _a1
        inc T+1
_a1     inc oi
        lda oi
        cmp cnt
        bcc _o
        ldy #0
        tya
        sta (T),y
        jsr ae_pname
        lda #<OUT
        ldy #>OUT
        jsr pa_mwr
        bcc _ok
        jmp ae_fail
_ok     lda #<m_sorted
        ldy #>m_sorted
        jmp ae_msg

; ae_key: X = an entry, A = 0 (KA) or $20 (KB): its title in capitals, 24 characters, zero padded
ae_key  sta kx
        lda TBL,x
        sta S
        lda TBL+64,x
        sta S+1
        ldy #0
        jsr sk_w
        jsr sk_w
        jsr sk_w
        jsr sk_w
        ldx kx
        lda #24
        sta kn
_c      lda (S),y
        beq _p
        cmp #13
        beq _p
        cmp #10
        beq _p
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        and #$DF
_u      sta KA,x
        inx
        iny
        dec kn
        bne _c
        rts
_p      lda #0
_pp     sta KA,x
        inx
        dec kn
        bne _pp
        rts

; ---- the prompts (the old PFADM way): SV = this node's state (rg_pw of the node): 0 the command (index), 1 the step,
; 2.. the answers so far as the start of the arguments ("NAME 1"). The last answer is typed to the end: the arguments are then complete.
ae_ld   jsr rn_ptr
        ldy #16
_l      lda (ZP_STR),y
        sta SV,y
        dey
        bpl _l
        rts
ae_sv   jsr rn_ptr
        ldy #16
_l      lda SV,y
        sta (ZP_STR),y
        dey
        bpl _l
        rts

; ae_pidx: X = the number of the prompt of this command and step
ae_pidx ldx SV
        lda pbase,x
        clc
        adc SV+1
        tax
        rts
pbase   .byte 0, 3, 5, 5, 8, 0
nst     .byte 3, 2, 3, 1, 2, 0

ae_prompt
        jsr ae_sv
        jsr ae_pidx
        lda p_hi,x
        tay
        lda p_lo,x
        ldx cur
        jsr node_puts
        ldx cur
        lda #B_AEI
        sta bstate,x
        lda #0
        sta llen,x
        clc
        rts

; ae_inp: a line was typed (omsg of the node, llen characters)
ae_inp  jsr ae_ld
        jsr om_base
        sta ob
        ldx cur
        lda llen,x
        sta ln
        ldy #0
_c      cpy ln
        bcs _d
        tya
        clc
        adc ob
        tax
        lda omsg,x
        sta LIN,y
        iny
        bne _c
_d      lda #0
        sta LIN,y
        jsr ae_pidx
        stx pi
        lda LIN
        bne _got
        lda SV+1                ; nothing typed: the first question cancels, the others have their default
        beq _cancel
        lda pi
        cmp #1
        bne _d6
        lda #'1'                ; the level of a new entry
        bne _def
_d6     cmp #6
        bne _got
        lda #'-'                ; AT: the level stays
_def    sta LIN
        lda #0
        sta LIN+1
_got    ldx SV
        lda nst,x
        sec
        sbc #1
        cmp SV+1
        beq _fin
        ldy #2                  ; not the last: its first word goes to the answers so far
_e      lda SV,y
        beq _ee
        iny
        bne _e
_ee     cpy #2
        beq _nsp
        lda #' '
        sta SV,y
        iny
_nsp    ldx #0
_w      lda LIN,x
        beq _wd
        cmp #' '
        beq _wd
        cmp #'a'
        bcc _wu
        cmp #'z'+1
        bcs _wu
        and #$DF
_wu     cpx #8
        bcs _wd
        sta SV,y
        iny
        inx
        bne _w
_wd     lda #0
        sta SV,y
        inc SV+1
        jmp ae_prompt
_fin    ldy #0                  ; the arguments: the answers so far, a space, the last line
        ldx #0
_a1     lda SV+2,x
        beq _a2
        sta cmd_arg,y
        iny
        inx
        bne _a1
_a2     cpx #0
        beq _a3
        lda #' '
        sta cmd_arg,y
        iny
_a3     ldx #0
_a4     lda LIN,x
        beq _a5
        cpy #CMD_ARGMAX
        bcs _a5
        sta cmd_arg,y
        iny
        inx
        bne _a4
_a5     lda #0
        sta cmd_arg,y
        sta ap
        ldx SV
        jmp ae_run
_cancel lda #<m_cancel
        ldy #>m_cancel
        jmp ae_msg

p_lo    .byte <q0, <q1, <q2, <q3, <q4, <q5, <q6, <q7, <q8, <q9
p_hi    .byte >q0, >q1, >q2, >q3, >q4, >q5, >q6, >q7, >q8, >q9
q0      .null "Folder name: "
q1      .null "Level 0-3 (Enter = 1): "
q2      .null "Title (Enter = folder name): "
q3      .null "New area name: "
q4      .null "Title (Enter = name): "
q5      .null "Item number: "
q6      .null "New level 0-3 (Enter = keep): "
q7      .null "New title (Enter = keep): "
q8      .null "Move item number: "
q9      .null "To place number: "
m_cancel .null "Cancelled."
SV      .fill 17, 0
LIN     .fill 48, 0
ob      .byte 0
ln      .byte 0
pi      .byte 0

; ---- the data
k_pfile .null "pfile"
k_area  .null "area"
m_nolist .null "This area has no list."
m_unk   .null "Unknown editor command."
m_ua    .null "Usage: A folder [0-3] [title]"
m_ual   .null "Usage: AL name [title]"
m_uml   .null "Usage: ML from to"
m_nomod .null "No such add-on."
m_used  .null "That name is in use."
m_full  .null "This list is full."
m_none  .null "Nothing in this list."
m_nonum .null "No such item number."
m_fail  .null "The file could not be written."
m_added .null "Added."
m_gone  .null "Removed."
m_changed .null "Changed."
m_moved .null "Moved."
m_sorted .null "Alphabetized."
ap      .byte 0
cnt     .byte 0
lv      .byte 0
pk      .byte 0
pk2     .byte 0
nv      .byte 0
nd      .byte 0
nt      .byte 0
ol      .byte 0
ae_nf   .byte 0
ae_nf2  .byte 0
ae_nz   .byte 0
ae_ll   .byte 0
ae_hl   .byte 0
ae_hd   .byte 0
ip      .word 0
oi      .byte 0
best    .byte 0
ci      .byte 0
kx      .byte 0
kn      .byte 0
