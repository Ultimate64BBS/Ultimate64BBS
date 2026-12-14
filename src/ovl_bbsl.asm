; ovl_bbsl.asm - BBSL.OVL, the BBS list (docs/bbslist-plan.md)
;
; The command L at the main menu and BBSLIST everywhere are "entry SHOWBBS": the core runs GRID.OVL op 3, which sees the B of
; SHOWBBS and chains here with ovl_op 8. Like EP.OVL this runs in the editor's state (B_ED, the state page ED_ST) and asks for single
; keys (e_mode 3) or a line (e_mode 2): a key comes back as op 9, the search line as op 10, the add steps as ops 11-16.
;
; The list is two text files, one record to a line, fields separated by | (11 of them):
;   name|host:port|location|software|computer|nodes|ssh|web|phone|login|note
; SYSTEM/BBSLIST/BBSLIST.LST is the shipped list (read only), PROF/BBSLIST.LST (the board's profile folder) holds what callers add.
; A page shows 8 entries (the keys 1-8 open one), C cycles the computer (all, C64, C128, C64U, Amiga), S searches the name, place and
; software, A adds an entry (level 1 and up; no approval). Nothing is kept between two keys but the page state in ED_ST.
; The texts are sections of the BOARDS module (BBLHEAD BBLFOOT BBLNONE BBLCOMP BBLSRCH ...), so a board can change them.

        .enc "none"
        .include "states.asm"
        .include "msgmac.inc"
OVL_BASE = $E000
        .include "edvars.asm"

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp bl_entry
ED_COLOR = 1
        .include "edmin.asm"

; the state, in the editor's page (the editor's own bytes are left alone: e_mode e_len e_cols e_tl e_step e_ovl e_line)
bl_pg    = ED_ST + $10          ; the page, 0 on
bl_cf    = ED_ST + $11          ; the computer: 0 all, 1 C64, 2 C128, 3 C64U, 4 Amiga
bl_vw    = ED_ST + $12          ; 1: a detail page is shown
bl_wc    = ED_ST + $13          ; the rows on the page
bl_mo    = ED_ST + $14          ; 1: there is a next page
bl_sr    = ED_ST + $15          ; the search text (20 characters and a zero)
bl_tot   = ED_ST + $26          ; the entries that match (set when a page is made)
bl_pgs   = ED_ST + $27          ; the pages

; working variables of one pass (PF_SCRATCH is only valid during one event)
bp      = PF_SCRATCH + 0        ; the read position in uci_resp
bl      = PF_SCRATCH + 1        ; the bytes in uci_resp
fw      = PF_SCRATCH + 2        ; the next file to open (0 the shipped list, 1 the board's)
fo      = PF_SCRATCH + 3        ; 1: a file is open
oo      = PF_SCRATCH + 4        ; the matching entries seen so far
wo      = PF_SCRATCH + 5        ; the first entry of the page (or the one asked for)
rm      = PF_SCRATCH + 6        ; room of the field being read
tmv     = PF_SCRATCH + 7        ; the character that ended the field
t1      = PF_SCRATCH + 9
t2      = PF_SCRATCH + 10
pw      = PF_SCRATCH + 11       ; the line width
rn      = PF_SCRATCH + 12       ; (2) the length of the note (PF_SCRATCH + 12, 13)
t3      = PF_SCRATCH + 14
t4      = PF_SCRATCH + 15

FP      = ZP_PTR                ; ($FB is the UCI's and the output's scratch: every dos_read and every ed_pc may change it, so a pointer is kept in np/pp/fb and put back before each use)
np      = PF_SCRATCH + 16       ; (2) the note, the text being wrapped
pp      = PF_SCRATCH + 18       ; (2) the text being printed
fb      = PF_SCRATCH + 20       ; (2) where the field being read goes
pi      = PF_SCRATCH + 22
pn      = PF_SCRATCH + 23
RB      = TR_BASE               ; the entry being read (ed_msg reads a module into TR_BASE: no text is said while an entry is in it): name 40, host 40, place 48, software 24, computer 8
R_NAME  = RB
R_HOST  = RB + 40
R_LOC   = RB + 80
R_SW    = RB + 128
R_CMP   = RB + 152
R_NODES = RB + 160              ; (8) the rest, for the detail page
R_SSH   = RB + 168              ; (40)
R_WEB   = RB + 208              ; (40)
R_JUNK  = RB + 248              ; (40) phone and login: not shown
R_NOTE  = RB + 288              ; (up to 1,800)
NOTE_MAX = 1800

bl_entry
        lda #>(ov_clc-1)        ; the ops end with rts into the core
        pha
        lda #<(ov_clc-1)
        pha
        lda ovl_op
        cmp #9
        bne _n9
        jmp bl_key
_n9     cmp #10
        bne _n10
        jmp bl_sline
_n10    cmp #11
        bcc bl_begin
        cmp #17
        bne _n17
        jmp bl_nline
_n17    jmp bl_add

; op 8: begin
bl_begin
        jsr ed_state_in
        ldx #0
        txa
_z      sta ED_ST,x
        inx
        cpx #$90
        bcc _z
        ldx cur
        lda #B_ED
        sta bstate,x
        jmp bl_list

; ---------------------------------------------------------------- the list
bl_list jsr bl_wd
        lda #<bl_mh             ; the heading bar (the screen is cleared by the section)
        ldy #>bl_mh
        jsr ed_msg
        lda bl_cf
        ora bl_sr
        beq _nf
        lda #<bl_mf             ; a computer or a search is set: "Computer: C64   Search: ..."
        ldy #>bl_mf
        jsr ed_msg
        lda bl_cf
        jsr bl_cname
        jsr bl_putzay
        lda bl_sr
        beq _ns
        lda #<bl_ms
        ldy #>bl_ms
        jsr ed_msg
        lda #<bl_sr
        ldy #>bl_sr
        jsr bl_putzay
_ns     lda #13
        jsr ed_pc
_nf     jsr bl_open
        lda bl_pg               ; wo = 20 * the page
        asl a
        asl a
        sta t1
        asl a
        asl a
        clc
        adc t1
        sta wo
        lda #0
        sta oo
        sta bl_wc
_nx     jsr bl_rec
        bcs _done
        jsr bl_match
        bcc _nx
        lda oo
        cmp wo
        bcc _skip
        ldx bl_wc
        cpx #20
        bcs _skip
        jsr bl_row
        inc bl_wc
_skip   inc oo
        bne _nx                 ; (more than 255 entries: the rest is not counted)
_done   jsr bl_close
        lda oo
        sta bl_tot
        ldx #0                  ; the pages: (entries + 19) / 20, at least 1
        clc
        adc #19
        bcc _pc
        lda #255
_pc     cmp #20
        bcc _pe
        sbc #20
        inx
        bne _pc
_pe     cpx #0
        bne _pk
        inx
_pk     stx bl_pgs
        lda bl_wc
        bne _any
        lda #<bl_mn             ; "No BBS matches."
        ldy #>bl_mn
        jsr ed_msg
_any    lda #<bl_mg1            ; "Page n of m  <prev >next #bbs  Add Search Quit: "
        ldy #>bl_mg1
        jsr ed_msg
        lda bl_pg
        clc
        adc #1
        ldx #0
        jsr bl_dec
        lda #<bl_mg2
        ldy #>bl_mg2
        jsr ed_msg
        lda bl_pgs
        ldx #0
        jsr bl_dec
        lda #<bl_mk
        ldy #>bl_mk
bl_ask  jsr ed_msg              ; a key is asked for (mode 3, op 9)
        lda #3
        sta e_mode
        lda #9
bl_set  sta e_step
        lda #OVL_BBSL
        sta e_ovl
        lda #0
        sta e_len
        lda #40
        sta e_cols
        jsr ed_flush
        jmp ed_state_out

; bl_row: one line of the list: the key, the name, the computer and (80 columns) the place
bl_row  lda oo
        clc
        adc #1
        ldx #1
        jsr bl_dec
        lda #' '
        jsr ed_pc
        lda #<R_NAME
        ldy #>R_NAME
        ldx #26
        jsr bl_pad
        lda #' '
        jsr ed_pc
        lda #<R_CMP
        ldy #>R_CMP
        ldx #5
        jsr bl_pad
        lda pw
        cmp #60
        bcc _e
        lda #' '
        jsr ed_pc
        lda #<R_LOC
        ldy #>R_LOC
        ldx #40
        jsr bl_pad
_e      lda #13
        jmp ed_pc

; bl_pad: AY = text, X = the width: the text cut or filled up with blanks (the pointer is put back before each character: ed_pc may use the zero page)
bl_pad  stx pn
        sta pp
        sty pp+1
        lda #0
        sta pi
_l      ldx pi
        cpx pn
        bcs _r
        lda pp
        sta ZP_STR
        lda pp+1
        sta ZP_STR+1
        ldy pi
        lda (ZP_STR),y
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

; bl_putzay: AY = a text, zero ended
bl_putzay
        sta pp
        sty pp+1
        lda #0
        sta pi
_l      lda pp
        sta ZP_STR
        lda pp+1
        sta ZP_STR+1
        ldy pi
        lda (ZP_STR),y
        beq _r
        jsr ed_pc
        inc pi
        bne _l
_r      rts

; bl_cname: A = 0-4: ZP_STR = the name of the computer filter
bl_cname
        tax
        lda bl_co,x
        clc
        adc #<bl_cn
        ldy #>bl_cn
        rts

; bl_dec: A = 0-255 printed; X = 1: blanks in front to make three characters
bl_dec  sta t1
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
        ldy #1                  ; a digit was printed: the tens are printed even when they are 0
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

bl_wd   ldx cur
        lda mc_width,x
        sta pw
        rts

; ---------------------------------------------------------------- keys (op 9)
bl_key  jsr ed_state_in
        jsr bl_wd
        lda bl_vw
        beq _lk
        lda #0                  ; a key after a detail page: the list again
        sta bl_vw
        jmp bl_list
_lk     lda lc
        cmp #13
        beq bl_quit
        cmp #$1B
        beq bl_quit
        cmp #'>'
        beq _nx
        cmp #'.'
        beq _nx
        cmp #' '
        beq _nx
        cmp #'<'
        beq _pv
        cmp #','
        beq _pv
        cmp #'#'
        beq _nm
        and #$5F
        cmp #'Q'
        beq bl_quit
        cmp #'N'
        beq _nx
        cmp #'P'
        beq _pv
        cmp #'C'
        beq _cc
        cmp #'S'
        beq _se
        cmp #'A'
        beq _ad
_same   jmp bl_keep             ; any other key: asked again
_nx     lda bl_pg
        clc
        adc #1
        cmp bl_pgs
        bcs _same
        inc bl_pg
        jmp bl_list
_pv     lda bl_pg
        beq _same
        dec bl_pg
        jmp bl_list
_nm     lda #<bl_mnb            ; "BBS number: "
        ldy #>bl_mnb
        ldx #17
        jmp bl_line
_cc     lda #0
        sta bl_pg
        ldx bl_cf
        inx
        cpx #5
        bcc _c1
        ldx #0
_c1     stx bl_cf
        jmp bl_list
_se     lda #<bl_mq             ; "Search for: "
        ldy #>bl_mq
        ldx #10
        jmp bl_line
_ad     ldx cur
        lda n_level,x
        bne _ok
        lda #<bl_md             ; no account: no adding
        ldy #>bl_md
        jsr ed_msg
        jmp bl_keep
_ok     jsr bl_zt
        lda #<bl_mnm            ; "Name of the BBS: "
        ldy #>bl_mnm
        ldx #11
        jmp bl_line
bl_keep jsr ed_flush
        jmp ed_state_out

bl_quit lda #13
        jsr ed_pc
        lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr ed_flush
        jsr ed_state_out
        ldx cur
        lda n_in,x
        beq _lo
        lda #4                  ; GRID.OVL op 4: the grid again when EP says Always, then the prompt
        ldx #OVL_GRID
        jmp ov_run
_lo     jmp to_prompt

; bl_line: AY = the question, X = the step that gets the line (mode 2)
bl_line sta t3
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
        lda #OVL_BBSL
        sta e_ovl
        lda t3
        ldy t4
        jsr ed_msg
        jsr ed_flush
        jmp ed_state_out

; op 10: the search text was typed
bl_sline
        jsr ed_state_in
        ldx #0
_c      cpx e_len
        bcs _e
        cpx #20
        bcs _e
        lda e_line,x
        sta bl_sr,x
        inx
        bne _c
_e      lda #0
        sta bl_sr,x
        sta bl_pg
        sta e_mode
        sta e_len
        jmp bl_list

; op 17: the number of a BBS was typed
bl_nline
        jsr ed_state_in
        lda #0
        sta e_mode
        sta t1
        tax
_d      cpx e_len
        bcs _e
        lda e_line,x
        sec
        sbc #'0'
        cmp #10
        bcs _e
        sta t2                  ; t1 = t1 * 10 + digit (255 at most)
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
_e      ldx #0
        stx e_len
        lda t1
        beq _no
        cmp bl_tot
        beq _ok
        bcs _no
_ok     sec
        sbc #1
        jmp bl_detail
_no     jmp bl_list

; ---------------------------------------------------------------- a detail page
; bl_detail: A = the entry (0 on, among those that match) -> it is read again with all its fields and shown
bl_detail
        pha
        lda #<bl_mh2            ; the cleared screen (before the entry is read: ed_msg uses the buffer)
        ldy #>bl_mh2
        jsr ed_msg
        pla
        sta wo
        jsr bl_open
        lda #0
        sta oo
_nx     jsr bl_rec
        bcs _nf
        jsr bl_match
        bcc _nx
        lda oo
        cmp wo
        beq _got
        inc oo
        bne _nx
_nf     jsr bl_close
        jmp bl_list
_got    jsr bl_rest
        jsr bl_close
        lda #1
        sta bl_vw
        lda #<R_NAME
        ldy #>R_NAME
        jsr bl_putzay
        lda #13
        jsr ed_pc
        lda #13
        jsr ed_pc
        ldx #0
_ln     stx t3                  ; the lines: a label, then the text
        jsr bl_dline
        ldx t3
        inx
        cpx #7
        bcc _ln
        lda #13
        jsr ed_pc
        jsr bl_wrap
        lda #13
        jsr ed_pc
        lda #<bl_mp             ; "Press a key"
        ldy #>bl_mp
        jmp bl_ask

; bl_dline: the line number in X: label, then the text of the field; nothing when the field is empty
bl_dline
        lda bl_fl,x
        sta FP
        lda bl_fh,x
        sta FP+1
        ldy #0
        lda (FP),y
        beq _r
        lda bl_ll,x
        ldy bl_lh,x
        jsr bl_putzay
        ldx t3
        lda bl_fl,x
        ldy bl_fh,x
        jsr bl_putzay
        lda #13
        jmp ed_pc
_r      rts

; bl_wrap: the note, broken at the last blank that fits the line (np = the text left; no ed_pc between a pointer's use and its reload)
bl_wrap lda pw
        sec
        sbc #1
        sta t1                  ; the width of a line
        lda #<R_NOTE
        sta np
        lda #>R_NOTE
        sta np+1
_ln     jsr bl_ldn
        ldy #0
        lda (FP),y
        beq _r
_a      lda (FP),y
        beq _last               ; the rest fits
        iny
        cpy t1
        bcc _a
        lda (FP),y              ; y = the width: what comes next?
        beq _last
        cmp #' '
        beq _brk
_bk     dey
        beq _hard
        lda (FP),y
        cmp #' '
        bne _bk
_brk    jsr _out                ; y characters, then the blank is skipped too
        sec
        bcs _adv
_hard   ldy t1                  ; no blank in the line: it breaks at the width
        jsr _out
        clc
_adv    lda t2
        adc np
        sta np
        bcc _ln
        inc np+1
        bne _ln
_last   jsr _out
_r      rts
_out    sty t2                  ; Y characters of the text and a new line
        lda #0
        sta pi
_p      lda pi
        cmp t2
        bcs _nl
        jsr bl_ldn
        ldy pi
        lda (FP),y
        jsr ed_pc
        inc pi
        bne _p
_nl     lda #13
        jsr ed_pc
        ldy t2
        rts

bl_ldn  lda np                  ; FP = the text again
        sta FP
        lda np+1
        sta FP+1
        rts

; ---------------------------------------------------------------- reading the list
; bl_open: the first file is the next one to read
bl_open lda #0
        sta fw
        sta fo
        sta bp
        sta bl
        rts

bl_close
        lda fo
        beq _r
        jsr dos_close
        lda #0
        sta fo
_r      rts

; gb: the next byte of the list in A (both files in turn). C=1: the end
gb      ldx bp
        cpx bl
        bcc _g
        lda fo
        beq _nf
_rd     lda #200
        ldx #0
        jsr dos_read            ; (the answer is judged by the length: a read can come back with C=1 and a status that is not 0 and still hold the bytes)
        lda uci_resp_len
        beq _eof
        sta bl
        lda #0
        sta bp
        tax
_g      lda uci_resp,x
        inc bp
        clc
        rts
_eof    jsr dos_close
        lda #0
        sta fo
        sta bp
        sta bl
_nf     ldx fw
        cpx #2
        bcs _end
        inc fw
        txa
        jsr bl_of
        bcs _nf                 ; (not there: the next one)
        lda #1
        sta fo
        lda #0                  ; from the start of the file (as the packet reader does)
        sta dos_pos
        sta dos_pos+1
        sta dos_pos+2
        sta dos_pos+3
        jsr dos_seek
        jmp _rd
_end    sec
        rts

; bl_of: A = 0 the shipped list, 1 the board's: opened for reading. C=1: not there
bl_of   bne _b
        lda #<n_sys
        ldy #>n_sys
        bne _d
_b      lda #<n_prof
        ldy #>n_prof
_d      jsr dos_dir
        bcs _r
        lda #DA_READ
        ldx #<n_fn
        ldy #>n_fn
        jmp dos_open
_r      rts

; rf: FP = where, X = room (with the zero): one field up to | or the end of the line. tmv = what ended it (0: the end of the file)
rf      dex
        stx rm
        ldy #0
_l      sty t2
        jsr gb
        php
        pha
        lda fb                  ; (gb reads the file: the pointer is put back)
        sta FP
        lda fb+1
        sta FP+1
        pla
        plp
        ldy t2
        bcs _e
        cmp #'|'
        beq _t
        cmp #10
        beq _t
        cmp #13
        beq _l
        cpy rm
        bcs _l
        sta (FP),y
        iny
        bne _l
_t      sta tmv
        lda #0
        sta (FP),y
        rts
_e      lda #0
        sta tmv
        sta (FP),y
        rts

; bl_f: A/Y = where, X = the room: rf
bl_f    sta fb
        sty fb+1
        sta FP
        sty FP+1
        jmp rf

; bl_rec: the next entry: the five fields. C=1: no more. It stops behind the computer: bl_skip or bl_rest go on
bl_rec  lda #0
        sta R_HOST
        sta R_LOC
        sta R_SW
        sta R_CMP
        lda #<R_NAME
        ldy #>R_NAME
        ldx #40
        jsr bl_f
        lda tmv
        bne _ok
        ldy R_NAME              ; (the end of the file with nothing read)
        bne _ok
        sec
        rts
_ok     lda R_NAME              ; an empty line: the next
        bne _h
        lda tmv
        cmp #10
        beq bl_rec
_h      lda tmv
        cmp #'|'
        bne _s
        lda #<R_HOST
        ldy #>R_HOST
        ldx #40
        jsr bl_f
        lda tmv
        cmp #'|'
        bne _s
        lda #<R_LOC
        ldy #>R_LOC
        ldx #48
        jsr bl_f
        lda tmv
        cmp #'|'
        bne _s
        lda #<R_SW
        ldy #>R_SW
        ldx #24
        jsr bl_f
        lda tmv
        cmp #'|'
        bne _s
        lda #<R_CMP
        ldy #>R_CMP
        ldx #8
        jsr bl_f
        jmp bl_skip
_s      clc                     ; (a short record: what is missing is empty)
        rts

; bl_skip: the rest of the line is dropped (tmv = what ended the last field)
bl_skip lda tmv
        cmp #10
        beq _d
        lda tmv
        beq _d
_l      jsr gb
        bcs _d
        cmp #10
        bne _l
_d      clc
        rts

; bl_rest: the fields behind the computer, for the detail page (the note is the last one)
bl_rest lda #0
        sta R_NODES
        sta R_SSH
        sta R_WEB
        sta R_NOTE
        lda tmv
        cmp #'|'
        bne _r
        lda #<R_NODES
        ldy #>R_NODES
        ldx #8
        jsr bl_f
        lda tmv
        cmp #'|'
        bne _r
        lda #<R_SSH
        ldy #>R_SSH
        ldx #40
        jsr bl_f
        lda tmv
        cmp #'|'
        bne _r
        lda #<R_WEB
        ldy #>R_WEB
        ldx #40
        jsr bl_f
        lda tmv
        cmp #'|'
        bne _r
        lda #<R_JUNK            ; the phone
        ldy #>R_JUNK
        ldx #40
        jsr bl_f
        lda tmv
        cmp #'|'
        bne _r
        lda #<R_JUNK            ; the login
        ldy #>R_JUNK
        ldx #40
        jsr bl_f
        lda tmv
        cmp #'|'
        bne _r
        lda #<R_NOTE
        sta np
        lda #>R_NOTE
        sta np+1
        jmp bl_note             ; (longer than 255: its own loop)
_r      rts

; bl_note: the note into R_NOTE up to the end of the line (NOTE_MAX characters at most)
bl_note lda #0
        sta rn
        sta rn+1
_l      jsr gb
        bcs _e
        cmp #10
        beq _e
        cmp #13
        beq _l
        ldx rn+1
        cpx #>NOTE_MAX
        bcs _l
        pha
        jsr bl_ldn
        pla
        ldy #0
        sta (FP),y
        inc np
        bne _n
        inc np+1
_n      inc rn
        bne _l
        inc rn+1
        bne _l
_e      jsr bl_ldn
        ldy #0
        lda #0
        sta (FP),y
        rts

; bl_match: the entry in RB against the computer and the search text. C=1: it is shown
bl_match
        lda bl_cf
        beq _s
        tax
        dex
        lda bl_cs,x             ; the offset of the name in bl_ct
        tax
        ldy #0
_c      lda bl_ct,x
        jsr bl_up
        sta t1
        lda R_CMP,y
        jsr bl_up
        cmp t1
        bne _no
        lda t1
        beq _s
        inx
        iny
        bne _c
_s      lda bl_sr
        beq _yes
        lda #<R_NAME
        ldy #>R_NAME
        jsr bl_in
        bcs _yes
        lda #<R_LOC
        ldy #>R_LOC
        jsr bl_in
        bcs _yes
        lda #<R_SW
        ldy #>R_SW
        jsr bl_in
        bcs _yes
_no     clc
        rts
_yes    sec
        rts

; bl_up: A = a letter in capitals (any other character stays)
bl_up   cmp #'a'
        bcc _r
        cmp #'z'+1
        bcs _r
        and #$DF
_r      rts

; bl_in: AY = a text: does it hold the search text? C=1: yes
bl_in   sta ZP_STR
        sty ZP_STR+1
        ldy #0
_o      ldx #0
        sty t2
_c      lda bl_sr,x
        beq _f
        jsr bl_up
        sta t1
        lda (ZP_STR),y
        beq _n
        jsr bl_up
        cmp t1
        bne _n
        inx
        iny
        bne _c
_n      ldy t2
        lda (ZP_STR),y
        beq _no
        iny
        bne _o
_no     clc
        rts
_f      sec
        rts

; ---------------------------------------------------------------- adding (ops 11-16)
; The fields are kept in the editor's text store (e_tl bytes in the REU) as they are typed, then one line goes to the file:
; name|host|place|software|computer|||||| note
bl_zt   lda #0                  ; the store is empty
        sta e_tl
        sta e_tl+1
        rts

; bl_app: the line typed (e_line, e_len) is added to the store, cut to X characters, then a |. Y = 1: capitals
bl_app  stx t1
        sty t2
        jsr ed_load
        ldx #0
_c      cpx e_len
        bcs _e
        cpx t1
        bcs _e
        lda e_line,x
        cmp #'|'
        bne _k
        lda #' '
_k      ldy t2
        beq _p
        jsr bl_up
_p      jsr bl_put
        inx
        bne _c
_e      lda #'|'
        jsr bl_put
        jmp ed_store

; bl_put: A = a byte at the end of the text in TR_BASE (e_tl). X is kept
bl_put  sta t4
        lda #<TR_BASE
        clc
        adc e_tl
        sta FP
        lda #>TR_BASE
        adc e_tl+1
        sta FP+1
        ldy #0
        lda t4
        sta (FP),y
        inc e_tl
        bne _r
        inc e_tl+1
_r      rts

bl_add  jsr ed_state_in
        jsr bl_wd
        lda ovl_op
        cmp #11
        beq _name
        cmp #12
        beq _host
        cmp #13
        beq _loc
        cmp #14
        beq _sw
        cmp #15
        beq _cmp
        jmp _note
_name   lda e_len
        bne _n1
        lda #0                  ; an empty name: nothing is added
        sta e_mode
        jmp bl_list
_n1     ldx #30
        ldy #1
        jsr bl_app
        lda #<bl_mhs            ; "Telnet address, host:port: "
        ldy #>bl_mhs
        ldx #12
        jmp bl_line
_host   ldx #38
        ldy #0
        jsr bl_app
        lda #<bl_ml             ; "City, State, Country: "
        ldy #>bl_ml
        ldx #13
        jmp bl_line
_loc    ldx #46
        ldy #0
        jsr bl_app
        lda #<bl_msw            ; "BBS software: "
        ldy #>bl_msw
        ldx #14
        jmp bl_line
_sw     ldx #22
        ldy #0
        jsr bl_app
        lda #<bl_mcp            ; "Computer: 1 C64 2 C128 3 C64U 4 Amiga "
        ldy #>bl_mcp
        ldx #15
        stx e_step
        sta t3                  ; (A and Y hold the text: the state is set first)
        sty t4
        lda #3
        sta e_mode
        lda #0
        sta e_len
        lda #OVL_BBSL
        sta e_ovl
        lda t3
        ldy t4
        jsr ed_msg
        jsr ed_flush
        jmp ed_state_out
_cmp    lda lc                  ; 1-4
        sec
        sbc #'1'
        cmp #4
        bcs _again
        tax
        lda bl_cs,x
        tax
        jsr ed_load
_cl     lda bl_ct,x
        beq _cd
        jsr bl_put
        inx
        bne _cl
_cd     lda #6                  ; the computer, then the six | that follow it in a record (five empty fields)
        sta t3
_s6     lda #'|'
        jsr bl_put
        dec t3
        bne _s6
        jsr ed_store
        lda #<bl_mnt            ; "A short description: "
        ldy #>bl_mnt
        ldx #16
        jmp bl_line
_again  jmp bl_keep
_note   jsr ed_load             ; the description: the last field
        ldx #0
_nc     cpx e_len
        bcs _nd
        lda e_line,x
        cmp #'|'
        bne _nk
        lda #' '
_nk     jsr bl_put
        inx
        bne _nc
_nd     lda #13
        jsr bl_put
        lda #10
        jsr bl_put
        jsr bl_append
        lda #0
        sta e_mode
        sta e_len
        sta bl_pg
        lda #<bl_mdn            ; "Added to the list."
        ldy #>bl_mdn
        jsr ed_msg
        jmp bl_list

; bl_append: TR_BASE (e_tl bytes) goes to the end of the board's file
bl_append
        lda #<n_prof
        ldy #>n_prof
        jsr dos_dir
        bcs _out
        lda #0
        sta dos_pos
        sta dos_pos+1
        lda #DA_WRITE           ; the file, if it is there already
        ldx #<n_fn
        ldy #>n_fn
        jsr dos_open
        bcc _have
        lda #DA_CREATE          ; the first entry
        ldx #<n_fn
        ldy #>n_fn
        jsr dos_open
        bcs _out
        bcc _wr
_have   jsr dos_info
        lda uci_resp_len
        cmp #4
        bcc _clo
        lda uci_resp+2
        ora uci_resp+3
        bne _clo                ; (over 64 KB: nothing more is added)
        lda uci_resp
        sta dos_pos
        lda uci_resp+1
        sta dos_pos+1
        ora dos_pos
        beq _wr
        jsr dos_seek
_wr     lda #<TR_BASE
        sta dos_dp
        lda #>TR_BASE
        sta dos_dp+1
        lda e_tl
        sta dos_dn
        lda e_tl+1
        sta dos_dn+1
        jsr dos_write
_clo    jsr dos_close
_out    rts

; ---------------------------------------------------------------- tables and texts
n_sys   .null "SYSTEM/BBSLIST"
n_prof  .null "PROF"
n_fn    .null "BBSLIST.LST"

bl_cn   .null "All"             ; the names of the filter: bl_co = where each one starts
bl_ct   .null "C64"             ; the names the file has (compared in capitals): bl_cs = where each one starts
        .null "C128"
        .null "C64U"
        .null "Amiga"
bl_cs   .byte 0, 4, 9, 14
bl_co   .byte 0, 4, 8, 13, 18   ; (All, C64, C128, C64U, Amiga: the names are one after the other from bl_cn)

; the lines of the detail page: the label (bl_ll/bl_lh) and the field (bl_fl/bl_fh)
bl_ll   .byte <l_cmp, <l_sw, <l_loc, <l_host, <l_ssh, <l_web, <l_nod
bl_lh   .byte >l_cmp, >l_sw, >l_loc, >l_host, >l_ssh, >l_web, >l_nod
bl_fl   .byte <R_CMP, <R_SW, <R_LOC, <R_HOST, <R_SSH, <R_WEB, <R_NODES
bl_fh   .byte >R_CMP, >R_SW, >R_LOC, >R_HOST, >R_SSH, >R_WEB, >R_NODES
l_cmp   .null "Computer : "
l_sw    .null "Software : "
l_loc   .null "Location : "
l_host  .null "Telnet   : "
l_ssh   .null "SSH      : "
l_web   .null "Web      : "
l_nod   .null "Nodes    : "

bl_mh   #named "BBLHEAD"
bl_mh2  #named "BBLDHEAD"
bl_mf   #named "BBLCOMP"
bl_ms   #named "BBLSRCH"
bl_mn   #named "BBLNONE"
bl_mk   #named "BBLKEYS"
bl_mg1  #named "BBLPG1"
bl_mg2  #named "BBLPG2"
bl_mnb  #named "BBLNUM"
bl_mp   #named "BBLPRESS"
bl_mq   #named "BBLSASK"
bl_md   #named "BBLDENY"
bl_mnm  #named "BBLANAME"
bl_mhs  #named "BBLAHOST"
bl_ml   #named "BBLALOC"
bl_msw  #named "BBLASW"
bl_mcp  #named "BBLACOMP"
bl_mnt  #named "BBLANOTE"
bl_mdn  #named "BBLADDED"
msg_flush = ed_flush
MSG_DEF = SCR_MBD           ; the messages are sections of the BOARDS module (system/boards/MODULE.TXT)
        .include "msg.inc"
