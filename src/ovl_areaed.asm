; ovl_areaed.asm - the area editor, first part: A, AL, AT, K, ML and the prompts (the old PFADM way). The other commands (AO, X) are
; AREAED2.OVL: this overlay chains to it. The code both share is ovl_areaed.inc (every overlay has its own copy).
;
; A command line of an area's .MEN names it: "A, ADD  3  entry AREAED A": the first letter of the operand sends the command to the core
; (ae_start), the second word says which one: A add a PFile, L (AL) add an area, T (AT) change an entry, K remove, M (ML) move, X alphabetize,
; O (AO) adopt the files of the area's folder. Typed after the command (cmd_arg): A folder [level] [title], AL name [level] [title],
; AT n [level] [title], K n, ML from to. With nothing typed the commands ask (B_AEI: the line comes back to ae_inp).

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ae_wrap

fm      .byte 0
ae_wrap jsr ae_entry
        clc                     ; (C=1 from an overlay means: could not run it)
        rts

ae_ch   sta ov_chain            ; A = the overlay and X = the op that run next
        stx ov_chain+1
        clc
        rts
ae_entry:
        lda #0
        sta ap
        sta ea_res
        sta ae_ok
        sta NM                  ; (every message that names an entry sets it in the same call)
        lda ovl_op
        beq _cmd
        cmp #4
        bne _in
        jmp ae_prompt           ; (back from AREAED2 after it listed the folders)
_in     cmp #9
        bne _in1
        jsr ae_ld               ; 9: the key of "Delete the files too?" (the core put it in cmd_arg): AREAED2.OVL op 2 (ae_delf); of "Create it?": ae_cr
        lda cmd_arg
        sta LIN
        lda #OVL_AREAED3        ; AREAED3.OVL op 6: the key of "Create it?", or else AREAED2.OVL op 2
        ldx #6
        jmp ae_ch
_in1    cmp #7
        bne _in5
        jsr ae_ld               ; 7: AREAED3.OVL kept the title of an AT: the entry is read first (no title, no level: nothing changes) for its levels and kind
        jmp ae_f3
_in5    cmp #5
        bne _in3
        jsr ae_ld               ; 5: AREAED3.OVL answered "Are you sure?": the arguments are made and the command runs (LIN = 0), or it was not confirmed (LIN = N)
        lda LIN
        beq _rn
        jmp ae_cnl
_rn     lda SV+15               ; (1, 2 an add, 3 AT; 4: the level to write was asked)
        and #3
        tax
        lda #0
        sta SV+15               ; (AT says Changed.)
        dex
        jmp ae_run
_in3    jmp ae_inp
_cmd    lda #0
        sta SV+15               ; (the level that follows an AT says Changed.)
        ldx cur
        lda n_area,x
        bne _a
        lda #<m_nolist          ; (the main menu has no list of entries)
        ldy #>m_nolist
        bne ae_msg
_a      lda n_fold,x
        cmp #2
        bcc _a1
        lda #OVL_ADOPT          ; inside a base its entries are messages, not a list: ADOPT.OVL (A adds a file of its FILES folder; the rest is "Not in a base.")
        ldx #1
        jmp ae_ch
_a1     jsr ae_sub
        ldx #9
_f      cmp t_sub,x
        beq _g
        dex
        bpl _f
        lda #<m_unk
        ldy #>m_unk
        bne ae_msg
_g      lda #0
        sta fm
        cpx #1                  ; AL is AD: only the P-Files area is an area (an area copies its commands into the 2 KB table: a sub list is a folder)
        bne _g0
        ldx #8
_g0     cpx #7                  ; F: A for one file (the entry kind file), D: A for a folder (fm = 2), B: for a message base (fm = 3)
        bcc _g1
        txa
        sbc #6
        sta fm
        ldx #0
_g1     cpx #5
        bcc _h
        lda #OVL_AREAED2        ; X and O are in the second part
        ldx #0                  ; (its op 0: the command; ov_chain+1 keeps the last op otherwise)
        jmp ae_ch
_h      lda cmd_arg             ; nothing typed after the command: ask for it
        bne _ty
        stx SV
        sta SV+1
        sta SV+2
        lda fm
        sta SV+16
        cpx #0
        bne _pr
        lda fm
        cmp #2
        bcs _pr                 ; (AD, AB: no list of what can be added)
        lda #OVL_AREAED2        ; A: the folders (F: the files) that can be added are listed first (AREAED2 op 3, F op 5), then it asks
        ldx #3
        ldy fm
        beq _o3
        ldx #5
_o3     jmp ae_ch
_pr     jmp ae_prompt
_ty     cpx #2                  ; AT n and ML n: the number alone is not enough, the rest is asked
        beq _ck
        cpx #4
        bne ae_run
_ck     ldy #0
_s1     lda cmd_arg,y
        beq _one
        cmp #' '
        beq ae_run
        iny
        bne _s1
_one    stx SV
        lda #1
        sta SV+1
        ldy #0
_cp     lda cmd_arg,y
        sta SV+2,y
        beq _cd
        iny
        bne _cp
_cd     cpx #2
        bne _go
        lda #' '                ; AT: the level stays ("-") until the last question
        sta SV+2,y
        lda #'-'
        sta SV+3,y
        lda #0
        sta SV+4,y
_go     jmp ae_prompt
ae_run  txa
        asl a
        tax
        lda t_jmp+1,x
        pha
        lda t_jmp,x
        pha
        rts                     ; (the routine of the letter, through the stack)
t_sub   .text "ALTKMXOFDB"
t_jmp   .word ae_add-1, ae_add-1, ae_at-1, ae_kill-1, ae_mv-1

; ---- A folder [level] [title]
; ae_pr: name [level] [title] -> NM, lv, DS. C=1: the name is bad
ae_pr   jsr ae_tok
        jsr ae_name
        bcs _ba
        lda fm                  ; (a file name may have 12 letters, a PFile's 8, a folder's 8)
        cmp #1
        beq _n
        cpy #9                  ; (Y = the length)
        bcc _n
_ba     sec
        rts
_n      lda #1
        sta lv
        lda ap
        pha
        jsr ae_tok              ; a level 0-3 (or 1/2: read, write) as the second word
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
_h      clc
        rts

ae_add  jsr ae_pr
        bcc _h
        lda #<m_ua
        ldy #>m_ua
        jmp ae_msg
_h      lda fm
        bne _ex                 ; (a file: it is added as typed)
        lda #<NM
        ldy #>NM
        jsr pa_modok
        bcc _ex
        lda #<m_nomod
        ldy #>m_nomod
        jmp ae_msg
_ex     jsr ae_used
        bcc _rm
        lda #<m_used
        ldy #>m_used
        jmp ae_msg
_rm     lda cnt                 ; (ae_used read the list)
        cmp #MAXI
        bcc _rk
        lda #<m_full
        ldy #>m_full
        jmp ae_msg
_rk
        lda #<k_pfile
        ldy #>k_pfile
        ldx fm
        beq _kk
        lda #<k_file
        ldy #>k_file
        dex
        beq _kk
        lda #<k_folder
        ldy #>k_folder
        dex
        beq _kk
        lda #<k_base
        ldy #>k_base
_kk     sta T
        sty T+1
        jsr ae_mk
        jsr ae_append
        bcs ae_fail
        lda cnt
        clc
        adc #1
        sta enum
        inc ae_ok
        lda fm                  ; a folder or a base (AD, A on a Boards list): its folder and list are made at once (AREAED2 op 6: the TITLE line)
        cmp #2
        bcc ae_ma
        lda #OVL_AREAED2
        sta ov_chain
        lda #6
        sta ov_chain+1
ae_ma   lda #<m_added
        ldy #>m_added
        jmp ae_msg

; ae_room: the list is read; it must have room and no entry called NM already (else the command ends here with the message)
; ae_used: C=1 when NM is taken: a folder or a base (fm 2, 3) has a list of its own in the area already (the names of an area are one set,
; AREA/NAME), or an entry of the list is called NM (case ignored)
ae_used lda fm
        cmp #2
        bcc _ld
        cmp #3                  ; (a base has no list of its own: a folder that is there already is adopted, its posts stay)
        beq _ld
        jsr ae_cname
        jsr ae_swin
        jsr pa_mrd
        php
        jsr ae_swout
        plp
        bcc _y
_ld     jsr ae_load
        ldx cnt
_l      dex
        bmi _no
        stx ex
        jsr ae_pl
        ldy #0
        lda #3                  ; the name is the fourth word of ITEM level kind NAME
        sta ey
_w      lda (D),y
        beq _nx
        iny
        cmp #' '
        bne _w
_s      lda (D),y
        cmp #' '
        bne _x
        iny
        bne _s
_x      dec ey
        bne _w
        ldx #0
_c      lda NM,x
        beq _e
        eor (D),y
        and #$DF
        bne _nx
        inx
        iny
        bne _c
_e      lda (D),y
        cmp #'!'
        bcc _y
_nx     ldx ex
        bpl _l
_no     clc
        rts
_y      sec
        rts

ae_mv   lda #OVL_AREAED2        ; ML is in AREAED2 (its op 10)
        ldx #10
        jmp ae_ch

; ---- K n: a file entry asks whether its files (NAME.ANS .P80 .P40 .ASC) go too
ae_kill lda ap                  ; K * or K 2-5 or K 1,4,7: several entries (a number alone goes on below)
        pha
        jsr ae_tok
        ldy #0
_wc     lda TB,y
        beq _one
        cmp #'*'
        beq _set
        cmp #','
        beq _set
        cmp #'-'
        beq _set
        iny
        bne _wc
_set    pla                     ; (the saved argument position): AREAED2.OVL removes the set (its op 7)
        lda #OVL_AREAED2
        ldx #7
        jmp ae_ch
_one    pla
        sta ap
        jsr ae_pick
        stx pk
        jsr ae_pl
        lda D
        sta S
        lda D+1
        sta S+1
        ldy #0
        jsr sk_w                ; ITEM
        jsr sk_w                ; the level
        lda (S),y
        and #$DF
        sta ae_fk               ; the kind: F is a file or a folder
        iny
        lda (S),y
        and #$DF
        sta ey               ; (O: a folder)
        dey
        jsr sk_w                ; the kind word
        ldx #0
_nm     lda (S),y
        cmp #$21
        bcc _nd
        cpx #12
        bcs _nd
        sta NM,x
        inx
        iny
        bne _nm
_nd     lda #0
        sta NM,x
        ldx pk
        jsr ae_del
        jsr ae_save
        bcs ae_fail
        lda #0
        sta SV+16               ; (1: a folder: the kind word is "folder", not "file"; a base is asked like a folder)
        lda ae_fk
        cmp #'B'
        beq _bs
        cmp #'F'
        bne _gone
        lda ey
        cmp #'O'
        bne _fl
_bs     inc SV+16
_fl     ldx #0                  ; the answer is asked: SV = the command 8 and the name
        stx SV+1
_sn     lda NM,x
        sta SV+2,x
        beq _sd
        inx
        bne _sn
_sd     lda #8
        sta SV
        ldx cur                 ; (the key that answers goes to the core's sure_key: n_ask 4)
        lda #4
        sta n_ask,x
        jmp ae_prompt
_gone   lda #<m_gone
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
        ldx #$FF                ; (its write level, when it has one: "1/2")
        iny
        lda (S),y
        cmp #'/'
        bne _o1
        iny
        lda (S),y
        sec
        sbc #'0'
        tax
        dey
_o1     dey
        stx SV+13               ; (its write level, $FF none: AT of a base asks for it next)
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
        cpx #12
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
        lda ae_hl               ; the new level, or the old one (and its write level)
        bne _nl2
        lda ol
        sta lv
_nl2    lda wlv                 ; no write level typed: the old one stays
        bpl _nl3
        lda SV+13
        sta wlv
_nl3    lda ae_hd               ; the new title, or the old one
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
        lda pk
        clc
        adc #1
        sta enum
        inc ae_ok
        lda #OVL_AREAED2        ; Changed., or Added. when this is the level asked after an add (AREAED2 op 8)
        ldx #8
        jmp ae_ch

; ---- the prompts (the old PFADM way): SV = this node's state (rg_pw of the node): 0 the command (index), 1 the step,
; 2.. the answers so far as the start of the arguments ("NAME 1"). The last answer is typed to the end: the arguments are then complete.
ae_ld   jsr rn_ptr
        ldy #16
_l      lda (ZP_STR),y
        sta SV,y
        dey
        bpl _l
        lda SV+16
        sta fm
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
        bne _x                  ; (the first question of A: the name of what it adds; a folder (AL) and a base (A in Boards) say which)
        lda SV+16
        cmp #2
        bcc _r
        adc #7                  ; (the carry is set: fm + 8 = 10 or 11, q12 and q13)
        tax
        rts
_x      cpx #8                  ; the level question of an add that waits asks the level to write second (SV+15 = 3, 4)
        bne _r
        lda SV+15
        and #4
        beq _r
        ldx #13
_r      rts
pbase   .byte 0, 2, 4, 4, 6, 0, 0, 8, 9, 12
nst     .byte 2, 2, 2, 1, 2, 0, 0, 1, 1, 1

ae_prompt
        jsr ae_sv
        jsr ae_pidx
        lda p_lo,x              ; (the offset of the question from q0)
        clc
        adc #<q0
        pha
        lda #>q0
        adc #0
        tay
        pla
        jsr put_v108            ; (Y = the end of the question)
        lda SV
        cmp #7
        bne _nlv
        lda SV+14               ; the level question names the level it keeps: "(Enter keeps 2)"
        clc
        adc #'0'
        sta bi_gstr + 8 * 32,y
        iny
        lda #')'
        sta bi_gstr + 8 * 32,y
        lda #0
        sta bi_gstr + 8 * 32 + 1,y
_nlv    ldy #0                  ; v119: a blank line in front of the first question of a command only
        lda ovl_op              ; (1: a line was typed at the previous question; 4: AREAED3.OVL asks the next one)
        cmp #1
        beq _nb
        cmp #4
        beq _nb
        lda #13
        sta bi_gstr + 19 * 32
        lda #10
        iny
        sta bi_gstr + 19 * 32,y
        iny
_nb     lda #0
        sta bi_gstr + 19 * 32,y
        ; v108 = the question (the screen AEQ of GLOBAL's MODULE.TXT shows it in the board's colours, then v109)
        jsr ae_pre              ; the answer starts with the value it has now (or the default): it is in the line, and shown, to be edited
        sty ln
        jsr om_base
        sta ob
        ldy #0
_c      cpy ln
        bcs _d
        tya
        clc
        adc ob
        tax
        lda PB,y
        sta omsg,x
        iny
        bne _c
_d      ldy #0                  ; v109 = what the answer starts with
_v      lda PB,y
        sta bi_gstr + 9 * 32,y
        beq _vd
        iny
        bne _v
_vd     ldx cur
        lda ln
        sta llen,x
        lda #0                  ; the first question (the name, or an item number) is typed as capitals, A-Z and 0-9, 8 at most (n_mask in the core)
        ldx SV+1
        bne _mk
        ldx SV
        cpx #7
        bcs _mk                 ; (7, 8, 9: not only capitals and digits: the level takes 1/2)
        lda #$88
_mk     ldx cur
        sta n_mask,x
        lda SV                  ; (the core shows the screen AEQ, then waits for the line: B_AEI; 3: for the one key of the question 8)
        cmp #8
        lda #2
        adc #0
        sta ea_res
        clc
        rts

; ae_pre: PB = the text the question starts with -> Y = its length: the level in SV+14, the name for a new entry's title, the old title for AT
ae_pre  lda #0
        sta PB
        ldy #0
        lda SV+1                ; (the levels and the one key are asked at step 0: nothing in the line; a 0-3 typed replaces it, Enter alone keeps it)
        cmp #1
        bne _no
        lda SV
        cmp #2
        beq _t
        cmp #2
        bcs _no
        ldy #0                  ; A and AL: the title starts as the name
_nm     lda SV+2,y
        beq _nd
        cmp #' '
        beq _nd
        cmp #'.'
        beq _nd
        cpy #0                  ; (Sysops, not SYSOPS)
        beq _nc
        ora #$20                ; (letters and digits only: digits keep their code)
_nc     sta PB,y
        iny
        bne _nm
_nd     lda #0
        sta PB,y
        rts
_t      ldy #0                  ; AT: the number, then the title of that entry
_tn     lda SV+2,y
        beq _td
        cmp #' '
        beq _td
        sta TB,y
        iny
        bne _tn
_td     lda #0
        sta TB,y
        jsr ae_num
        beq _no
        sta pk
        jsr ae_load
        lda pk
        cmp cnt
        beq _ok
        bcs _no
_ok     ldx pk
        dex
        jsr ae_pl
        lda D
        sta S
        lda D+1
        sta S+1
        ldy #0
        jsr sk_w
        jsr sk_w
        jsr sk_w
        jsr sk_w
        ldx #0
_tt     lda (S),y
        beq _te
        cmp #13
        beq _te
        cmp #10
        beq _te
        cpx #40
        bcs _te
        sta PB,x
        inx
        iny
        bne _tt
_te     lda #0
        sta PB,x
        txa
        tay
        rts
_no     ldy #0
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
        lda SV                  ; nothing typed: the first question cancels, a level asked last leaves it as it is
        cmp #7
        beq _p5                 ; (a level: Enter keeps the one shown)
        lda SV+1
        beq ae_cnl
_got    ldx SV
        lda nst,x
        sec
        sbc #1
        cmp SV+1
        beq _fin
        jsr ae_chk              ; (the answer is checked before the next question)
        bcc _ck1
        ldx cur
        jsr node_puts
        ldx cur
        lda #<s_crlf
        ldy #>s_crlf
        jsr node_puts
        jmp ae_prompt
_ck1    ldy #2                  ; not the last: its first word goes to the answers so far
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
_wd     ldx SV                  ; AT: the level stays ("-") until its question
        cpx #2
        bne _w0
        lda #'-'
        pha
        lda #' '
        sta SV,y
        iny
        pla
        sta SV,y
        iny
_w0     lda #0
        sta SV,y
        inc SV+1
        jmp ae_prompt
_fin    ldx SV
        cpx #3
        bcc _t4
        cpx #7
        bne ae_f3
_p5     lda #OVL_AREAED3        ; a level was answered (op 5)
        ldx #5
        jmp ae_ch
_t4     lda #OVL_AREAED3        ; A, AL, AT: AREAED3.OVL op 4 keeps the title typed in the REU; the levels are asked, then "Are you sure?" (nothing is made or changed before it)
        ldx #4
        jmp ae_ch
ae_f3   ldy #0                  ; the arguments: the answers so far, a space, the last line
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
_go     jsr ae_run
        lda ae_ok
        beq _out
        ldy #0
        lda enum
        jsr ae_dec
        sty ae_y
        ldx #0
_en     lda OUT,x
        sta SV+2,x
        inx
        cpx ae_y
        bcc _en
        lda #0
        sta SV+2,x
        lda lv                  ; (the level of the entry now: the question tells it)
        sta SV+14
        ldx #3                  ; (AT: SV+15 = 3, 8 more for a base, which is asked the level to write as well)
        lda KWB
        and #$DF
        cmp #'B'
        bne _nb
        ldx #11
_nb     stx SV+15
        lda #7
        sta SV
        lda #0
        sta SV+1
        sta ea_res
        jmp ae_prompt
_out    clc
        rts
ae_cnl
        lda #<m_cancel
        ldy #>m_cancel
        jmp ae_msg

; ae_chk: the first answer (LIN) is a good folder name (A), a new area name (AL) or an item number (AT, ML). C=0 good; C=1 AY = what is wrong
ae_chk  ldy #0
_c      lda LIN,y
        sta cmd_arg,y
        beq _d
        iny
        cpy #40
        bcc _c
_d      lda #0
        sta cmd_arg,y
        sta ap
        jsr ae_tok
        ldx SV
        cpx #2
        beq _num
        cpx #4
        beq _num
        jsr ae_name
        bcs _bq
        ldx #5                  ; FILES is reserved: the folder of the files of a place is called so
_fc     lda NM,x
        cmp s_files,x
        bne _fo
        dex
        bpl _fc
        bmi _bq
_fo     lda fm
        cmp #1                  ; (a file name may have 12 letters; a PFile, a folder and a base 8: letters and digits)
        beq _nm
        cpy #9
        bcc _nm
_bq     lda #<m_badname
        ldy #>m_badname
        sec
        rts
_nm     ldx SV
        bne _n2
        jsr ae_used             ; (in use: before the title is asked)
        bcs _us
_nu     lda fm
        bne _ok                 ; (F: a file, not a PFile folder)
_n2     lda #<NM
        ldy #>NM
        jsr pa_modok
        ldx SV
        bne _al
        bcc _ok
        lda #<m_nomod
        ldy #>m_nomod
        sec
        rts
_al     bcc _us
_nf     lda #<NM
        ldy #>NM
        jsr ar_find
        bcs _ok
_us     lda #<m_used
        ldy #>m_used
        sec
        rts
_num    jsr ae_num
        beq _bn
        sta pk
        jsr ae_load
        lda cnt
        beq _none
        lda pk
        cmp cnt
        beq _ok
        bcc _ok
_bn     lda #<m_nonum
        ldy #>m_nonum
        sec
        rts
_none   lda #<m_none
        ldy #>m_none
        sec
        rts
_ok     clc
        rts
k_base  .null "base"
s_files .null "FILES"
m_badname .null "Bad name."
s_crlf  .byte 13, 10, 0

p_lo    .byte q0-q0, q2-q0, q3-q0, q4-q0, q5-q0, q7-q0, q8-q0, q9-q0, q1-q0, q11-q0, q12-q0, q13-q0, q14-q0, q15-q0
q0      .null "Name"
q1      .null "Read level 0-3 (keeps "
q2      .null "Title"
q3      .null "New area name"
q4 = q2
q5      .null "Item number"
q7 = q2
q8      .null "Move item"
q9      .null "To number"
m_cancel .null "Cancel."
q11     .null "Delete files too? (y/N)"
q12     .null "Name of folder"
q13     .null "Name of base"
q15     .null "Write level 0-3 (keeps "
q14     .null "Are you sure? (y/N)"
ae_fk   .byte 0
ae_ok   .byte 0
enum    .byte 0
ae_y    .byte 0
ob      .byte 0
ln      .byte 0
pi      .byte 0

AE2     = 0
        .include "ovl_areaed.inc"
