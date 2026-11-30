; ovl_init.asm - start-up work, an overlay (see docs/overlay.md)
;
; Runs once at start and on reload (F5), before callers arrive: every module's CACHED.ASC into the REU
; (preload), then MAIN.MEN and GLOBAL.MEN read and compiled (cmd_load), then the PFiles that MAIN.MEN names
; read into the REU and the PFile service table installed (pf_load). The overlay window is free then:
; nothing here may call another overlay.

        .enc "none"
MOD_COUNT = 4           ; the modules (board.asm)
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD             ; the core build this was made for
        jmp init_entry          ; OVL_BASE+4: the entry point

init_entry:
        lda ovl_op              ; 1: the lists only (the sysop changed an area), the screens stay as they are
        cmp #1
        beq _lists
        jsr preload
_lists
        jsr cmd_load
        jmp pf_load

; --- read the CACHED.ASC of every module at start-up (and for R) ---
preload:
        lda #0
        sta mod
_pl     lda mod
        jsr set_bundle
        lda #0                  ; LOCAL.ASC first: the sysop's own sections, found before the shipped ones
        sta lo_len
        sta lo_len+1
        ldx #8
_ln     lda n_local,x
        sta sc_name,x
        dex
        bpl _ln
        lda #9
        sta sc_nlen
        jsr scr_dyn
        bcs _nl
        lda ms_len_lo           ; a line break after it, so the next file starts on a line of its own
        clc
        adc #<TR_BASE
        sta ZP_STR
        lda ms_len_hi
        adc #>TR_BASE
        sta ZP_STR+1
        ldy #0
        lda #$0A
        sta (ZP_STR),y
        lda ms_len_lo
        clc
        adc #1
        sta lo_len
        sta reu_len
        lda ms_len_hi
        adc #0
        sta lo_len+1
        sta reu_len+1
        ldx mod
        jsr bund_reu
        lda #RC_STASH
        jsr reu_do
_nl     lda mod
        jsr set_bundle
        lda JIFFY
        sta t0
        jsr scr_dyn             ; the bundle into the transient buffer ...
        php
        jsr note_time
        plp
        ldx mod
        bcs _miss
        lda ms_len_lo           ; ... and from there into the REU, after LOCAL.ASC
        sta reu_len
        clc
        adc lo_len
        sta bund_llo,x
        lda ms_len_hi
        sta reu_len+1
        adc lo_len+1
        sta bund_lhi,x
        lda #1
        sta bund_ok,x
        jsr bund_reu
        lda reu_off
        clc
        adc lo_len
        sta reu_off
        lda reu_off+1
        adc lo_len+1
        sta reu_off+1
        lda #RC_STASH
        jsr reu_do
        jmp _nx
_miss   lda #0
        sta bund_ok,x
_nx     inc mod
        lda mod
        cmp #MOD_COUNT
        bcc _pl
        rts


; cmd_load: read MAIN.MEN and GLOBAL.MEN from SYSTEXT/MENU and compile them (start-up and reload).
; A file that is not there leaves the menu table empty; the global list falls back to the built-in one.
cmd_load:
        lda #0
        sta ai_inarea
        sta cmd_menu
        sta cmd_menu+1
        sta cmd_glob
        sta cmd_glob+1
        sta cmd_access
        lda #<CMD_MENU_TAB
        sta ar_end
        lda #>CMD_MENU_TAB
        sta ar_end+1
        sta cmd_dst+1
        lda ar_end
        sta cmd_dst
        lda #CMD_END
        sta cmd_limit
        lda #<n_menucmd
        ldy #>n_menucmd
        jsr lc_pre              ; MAIN.LOC first: the sysop's own commands win
        lda #<n_menucmd
        ldy #>n_menucmd
        jsr cl_read
        bcs _glob
        jsr cmd_compile
        bcs _glob
        sta ar_end
        sty ar_end+1
        lda #<CMD_MENU_TAB
        sta cmd_menu
        lda #>CMD_MENU_TAB
        sta cmd_menu+1
_glob   lda ar_end              ; the global table follows the menu's
        sta cmd_dst
        sta cmd_glob
        lda ar_end+1
        sta cmd_dst+1
        sta cmd_glob+1
        lda #<n_globcmd
        ldy #>n_globcmd
        jsr lc_pre
        lda #<n_globcmd
        ldy #>n_globcmd
        jsr cl_read
        bcc _comp
        lda #<cmd_default       ; no file: the built-in commands
        ldy #>cmd_default
_comp   jsr cmd_compile
        bcs _areas
        sta ar_end
        sty ar_end+1
; the areas: every "area NAME" command and every entry NAME of the tables read so far that has a NAME.MEN
_areas  lda #1
        sta ar_cnt
        lda cmd_menu
        sta ar_tab
        lda cmd_menu+1
        sta ar_tab+1
        lda #0
        sta ar_i
_ai     lda #0
        sta ai_inarea
        lda ar_i
        cmp ar_cnt
        bcc _aj
        rts
_aj     asl a
        tax
        lda ar_tab,x
        sta ai_p
        lda ar_tab+1,x
        sta ai_p+1
        ora ai_p
        beq _anext
_ar     lda ai_p
        sta ZP_CT
        lda ai_p+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        beq _anext
        sta ai_rl
        ldy #2
        lda (ZP_CT),y
        ldx #1                  ; "area NAME": the area exists even without a file
        cmp #CA_AREA
        beq _reg
        ldx #0                  ; an entry: an area only if NAME.MEN is there
        cmp #CA_ITEM
        bne _anx
_reg    stx ai_f
        ldy #3
        lda (ZP_CT),y
        clc
        adc #4
        adc ai_p
        sta ai_op
        lda ai_p+1
        adc #0
        sta ai_op+1
        jsr ai_reg
_anx    lda ai_p
        clc
        adc ai_rl
        sta ai_p
        bcc _ar
        inc ai_p+1
        jmp _ar
_anext  inc ar_i
        jmp _ai

; ai_reg: the operand at ai_op starts with an area name (ai_f = 1: it is an area even without NAME.MEN)
ai_reg: lda #0
        sta ai_lc
        lda ai_op
        sta ZP_CT
        lda ai_op+1
        sta ZP_CT+1
        ldy #0
_c      lda (ZP_CT),y
        beq _ce
        cmp #' '
        beq _ce
        cpy #8
        bcs _no
        sta ai_nm,y
        iny
        bne _c
_ce     cpy #0
        beq _no
        lda #0
        sta ai_nm,y
        lda ar_cnt
        cmp #8
        bcs _no
        ldx #1                  ; already an area?
_d      cpx ar_cnt
        bcs _new
        stx ai_x
        txa
        asl a
        asl a
        asl a
        clc
        adc ai_x
        tax
        ldy #0
_dc     lda ai_nm,y
        cmp ar_name,x
        bne _dn
        cmp #0
        beq _no                 ; the same name
        inx
        iny
        cpy #9
        bcc _dc
_dn     ldx ai_x
        inx
        bne _d
_new    lda #1
        sta ai_inarea
        ldy #0                  ; NAME.MEN
_f      lda ai_nm,y
        beq _fe
        sta ai_fn,y
        iny
        bne _f
_fe     ldx #0
_g      lda ai_ext,x
        sta ai_fn,y
        beq _fd
        inx
        iny
        bne _g
_fd     lda #<ai_fn
        ldy #>ai_fn
        jsr ai_loc              ; NAME.LOC
        lda #<ai_fn
        ldy #>ai_fn
        jsr cl_read
        bcc _mine
        ldx ar_i                ; no NAME.MEN: with a NAME.LST the area uses the commands of the one it was opened from
        lda ar_src,x
        beq _nomen
        sta ai_sx
        ldy #0
_i1     lda ai_nm,y
        beq _i2
        sta ai_fn,y
        iny
        bne _i1
_i2     ldx #0
_i3     lda ai_extl,x
        sta ai_fn,y
        beq _i4
        inx
        iny
        bne _i3
_i4     lda #<ai_fn
        ldy #>ai_fn
        jsr cl_read
        bcs _nomen              ; no list either: not an area
        lda ai_sx               ; the source: SRC.MEN
        sta ai_x
        asl a
        asl a
        asl a
        clc
        adc ai_x
        tax
        ldy #0
_i5     lda ar_name,x
        beq _i6
        sta ai_fn,y
        inx
        iny
        bne _i5
_i6     ldx #0
_i7     lda ai_ext,x
        sta ai_fn,y
        beq _i8
        inx
        iny
        bne _i7
_i8     lda #<ai_fn
        ldy #>ai_fn
        jsr ai_loc              ; SRC.LOC
        lda #<ai_fn
        ldy #>ai_fn
        jsr cl_read
        bcs _nomen
        pha
        lda ai_sx
        sta ai_src
        pla
        jmp _have
_nomen  lda ai_f                ; no file
        beq _no
        lda #0
        sta ai_t
        sta ai_t+1
        sta ai_src
        beq _put
_mine   pha
        lda ar_cnt
        sta ai_src
        pla
_have   sta ai_tx               ; the text
        sty ai_tx+1
        lda ai_lc
        bne _hl
        lda ar_end
        sta cmd_dst
        sta ai_t
        lda ar_end+1
        sta cmd_dst+1
        sta ai_t+1
        jmp _hd
_hl     lda ai_old              ; the .LOC commands are in the table already: the text follows them
        sta ai_t
        lda ai_old+1
        sta ai_t+1
        lda ar_end
        sec
        sbc #1
        sta cmd_dst
        lda ar_end+1
        sbc #0
        sta cmd_dst+1
_hd
        lda #CMD_END
        sta cmd_limit
        lda ai_tx
        ldy ai_tx+1
        jsr cmd_compile
        bcs _no                 ; the tables are full
        sta ar_end
        sty ar_end+1
        ldx #0                  ; NAME.LST: the entries the sysop commands maintain, appended to the same table
        ldy #0
_l1     lda ai_nm,y
        beq _l2
        sta ai_fn,y
        iny
        bne _l1
_l2     lda ai_extl,x
        sta ai_fn,y
        beq _l3
        inx
        iny
        bne _l2
_l3     lda #<ai_fn
        ldy #>ai_fn
        jsr cl_read
        bcs _put                ; no list
        sta ai_tx
        sty ai_tx+1
        lda ar_end              ; over the end mark of the table
        sec
        sbc #1
        sta cmd_dst
        lda ar_end+1
        sbc #0
        sta cmd_dst+1
        lda #CMD_END
        sta cmd_limit
        lda ai_tx
        ldy ai_tx+1
        jsr cmd_compile
        bcs _no
        sta ar_end
        sty ar_end+1
_put    ldx ar_cnt
        lda ai_src
        sta ar_src,x
        lda ar_i
        sta ar_par,x
        lda ar_cnt
        asl a
        tax
        lda ai_t
        sta ar_tab,x
        lda ai_t+1
        sta ar_tab+1,x
        lda ar_cnt
        sta ai_x
        asl a
        asl a
        asl a
        clc
        adc ai_x
        tax
        ldy #0
_n      lda ai_nm,y
        sta ar_name,x
        beq _nd
        inx
        iny
        bne _n
_nd     inc ar_cnt
_no     lda ai_lc               ; not an area (or no room): take the .LOC commands out again
        beq _nr
        lda ai_old
        sta ar_end
        lda ai_old+1
        sta ar_end+1
        lda #0
        sta ai_lc
_nr     rts

; ai_loc: A/Y = NAME.MEN -> its .LOC compiled at the end of the table, once for an area (ai_old = where it began)
ai_loc: pha
        lda ai_lc
        bne _k
        lda ar_end
        sta ai_old
        lda ar_end+1
        sta ai_old+1
_k      lda #CMD_END
        sta cmd_limit
        lda ar_end
        ldx ar_end+1
        ldy ai_lc
        beq _s
        sec                     ; behind an earlier .LOC: over its end mark
        sbc #1
        bcs _s
        dex
_s      sta cmd_dst
        stx cmd_dst+1
        pla
        jsr lc_pre
        bcs _x
        lda #1
        sta ai_lc
_x      rts

; lc_pre: A/Y = a name ending in .MEN -> the same name ending in .LOC read and compiled at cmd_dst (the
; sysop's own commands, ahead of the shipped ones: the first match wins). C=0: compiled, cmd_dst/ar_end
; are now behind it; C=1: no such file (nothing changed).
lc_pre:
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
_c      lda (ZP_STR),y
        sta lc_fn,y
        beq _e
        iny
        bne _c
_e      cpy #5
        bcc _x
        lda #'L'
        sta lc_fn-3,y
        lda #'O'
        sta lc_fn-2,y
        lda #'C'
        sta lc_fn-1,y
        lda #<lc_fn
        ldy #>lc_fn
        jsr cl_read
        bcs _x
        jsr cmd_compile
        bcs _x
        sta ar_end
        sty ar_end+1
        sec
        sbc #1
        sta cmd_dst
        lda ar_end+1
        sbc #0
        sta cmd_dst+1
        clc
        rts
_x      sec
        rts

lc_fn       .fill 14, 0
ai_lc       .byte 0
ai_inarea   .byte 0         ; 1 while an area is loaded: its files are in the folder of its module
ai_old      .word 0

; cl_read: A/Y = the file name (zero ended) in SYSTEXT/MENU -> C=0: the text, zero ended, is at A/Y
cl_read:
        pha
        tya
        pha
        lda #1
        jsr set_bundle
        lda ai_inarea           ; (MAIN.MEN, GLOBAL.MEN and their .LOC are in MENU)
        beq _hd
        lda ar_i                ; the area is read in its module's folder: its parent's, or its own name at the main menu
        beq _own
        jsr ar_dir
        jmp _hd
_own    ldy #0
_o1     lda ai_nm,y
        sta sc_dir,y
        beq _o2
        iny
        bne _o1
_o2     sty sc_dlen2
        lda #0
        sta sc_cwdok
_hd     pla
        sta ZP_STR+1
        pla
        sta ZP_STR
        ldy #0
_n      lda (ZP_STR),y
        sta sc_name,y
        beq _d
        iny
        bne _n
_d      sty sc_nlen
        jsr scr_dyn
        bcs _r
        lda ms_lo
        clc
        adc ms_len_lo
        sta ZP_STR
        lda ms_hi
        adc ms_len_hi
        sta ZP_STR+1
        ldy #0
        tya
        sta (ZP_STR),y
        lda ms_lo
        ldy ms_hi
        clc
_r      rts

n_local     .text "LOCAL.ASC"
lo_len      .word 0
n_menucmd   .null "MAIN.MEN"
n_globcmd   .null "GLOBAL.MEN"

cmd_default                 ; the global commands when GLOBAL.MEN is not there
        .text "?, H, HELP   0  screen HELP", 10
        .text "WHO          0  screen WHO", 10
        .text "OLM          1  entry OLM", 10
        .text "O, OFF       0  hangup", 10, 0


; --- PFiles (see pfile.asm and docs/pfile-sdk.md) ---
PF_NAMELEN = 9
PF_MAX     = 16
PF_ABI     = 1
PF_API     = $FC00
STORE_BANK = 13

; pf_load: install the service table, then read MODULES/<NAME>/<NAME>.PF (and STORE.BIN) for every
; "pfile NAME" command of MAIN.MEN
pf_load:
        lda #0
        sta pf_count
        ldx #PF_MAX-1
_k      sta pf_sok,x
        dex
        bpl _k
        ldx #0
_ai     lda pf_api_img,x        ; the service table
        sta PF_API,x
        inx
        cpx #pf_api_end - pf_api_img
        bcc _ai
        lda #0
        sta pf_j
_aj     lda pf_j
        cmp ar_cnt
        bcs _done
        asl a
        tax
        lda ar_tab,x
        sta pf_tp
        lda ar_tab+1,x
        sta pf_tp+1
        ora pf_tp
        beq _anext
_rec    lda pf_tp
        sta ZP_CT
        lda pf_tp+1
        sta ZP_CT+1
        ldy #0
        lda (ZP_CT),y
        beq _anext              ; the record of length 0 ends the table
        sta pf_rl
        ldy #2
        lda (ZP_CT),y
        cmp #CA_PFILE
        beq _op
        cmp #CA_ITEM            ; an entry of an area: a PFile unless it is an area
        bne _next
_op     ldy #3                  ; the operand follows the name: record + 4 + name length
        lda (ZP_CT),y
        clc
        adc #4
        adc pf_tp
        sta pf_op
        lda pf_tp+1
        adc #0
        sta pf_op+1
        jsr pf_one
_next   lda pf_tp
        clc
        adc pf_rl
        sta pf_tp
        bcc _rec
        inc pf_tp+1
        jmp _rec
_anext  inc pf_j
        jmp _aj
_done   rts

; pf_one: the operand (at pf_op) names a PFile: load it unless it is loaded already
pf_one:
        lda pf_op
        sta ZP_CT
        lda pf_op+1
        sta ZP_CT+1
        ldy #0
_c      lda (ZP_CT),y
        beq _ce
        cmp #' '                ; (an entry: the name, then its description)
        beq _ce
        cpy #8
        bcs _skip               ; names are 8 characters at most
        sta pf_nm,y
        iny
        bne _c
_ce     lda #0
        sta pf_nm,y
        cpy #0
        beq _skip
        lda #<pf_nm
        ldy #>pf_nm
        jsr pf_find
        bcc _skip               ; loaded already (the same PFile under another word)
        lda pf_count
        cmp #PF_MAX
        bcs _skip
        jmp pf_read
_skip   rts

; pf_get: scr_dyn for sc_name in the place pf_gm (2 LOCAL/MODULES/PFILES/<sc_dir>, 3 LOCAL/DATA/STORE, 4 SYSTEM/MODULES/PFILES/<sc_dir>): C=1 not there
pf_get: lda pf_gm
        sta sc_mods
        lda #0
        sta sc_cwdok
        jsr scr_dyn
        php
        lda #0
        sta sc_mods
        sta sc_cwdok
        plp
        rts
pf_gm   .byte 2

; pf_read: LOCAL/MODULES/PFILES/<pf_nm>/<pf_nm>.PF (or SYSTEM/MODULES/PFILES/<pf_nm>/, for the ones that ship) into the REU (slot 16 + pf_count of the overlay loader), and its LOCAL/DATA/STORE/<pf_nm>.BIN
pf_read:
        ldy #0
_n      lda pf_nm,y
        beq _nd
        sta sc_name,y
        sta sc_dir,y
        iny
        bne _n
_nd     sty sc_dlen2
        ldx #0
_e      lda pf_ext,x
        beq _ed
        sta sc_name,y
        iny
        inx
        bne _e
_ed     sty sc_nlen
        lda #2                  ; LOCAL/MODULES/PFILES/<name> first, then the shipped ones in SYSTEM/MODULES/PFILES/<name>
        sta pf_gm
        jsr pf_get
        bcc _got
        lda #4
        sta pf_gm
        jsr pf_get
        bcs _out
_got    lda ms_lo
        sta ZP_CT
        lda ms_hi
        sta ZP_CT+1
        ldy #0                  ; the header: "PF" and an ABI this board has
        lda (ZP_CT),y
        cmp #'P'
        bne _out
        iny
        lda (ZP_CT),y
        cmp #'F'
        bne _out
        iny
        lda (ZP_CT),y
        cmp #PF_ABI+1
        bcs _out
        lda ms_len_hi           ; at most 4 KB
        cmp #$11
        bcs _out
        lda pf_count            ; the name, in the table
        asl a
        asl a
        asl a
        adc pf_count
        tax
        ldy #0
_r      lda pf_nm,y
        sta pf_names,x
        beq _rd
        inx
        iny
        bne _r
_rd     lda pf_count
        clc
        adc #16
        sta ovl_want
        jsr ovl_reuset
        lda ms_lo
        sta reu_c64
        lda ms_hi
        sta reu_c64+1
        lda ms_len_lo
        sta reu_len
        lda ms_len_hi
        sta reu_len+1
        ldx ovl_want
        lda ms_len_lo
        sta ovl_llo,x
        lda ms_len_hi
        sta ovl_lhi,x
        lda #RC_STASH
        jsr reu_do
        ldy #0                  ; the store of the PFile, if it has one: LOCAL/DATA/STORE/<name>.BIN
_s      lda pf_nm,y
        beq _sa
        sta sc_name,y
        iny
        bne _s
_sa     ldx #0
_sb     lda pf_nst,x
        sta sc_name,y
        beq _sd
        inx
        iny
        bne _sb
_sd     sty sc_nlen
        lda #0
        sta sc_dlen2
        lda #3
        sta pf_gm
        jsr pf_get
        bcs _fin
        lda ms_len_hi           ; exactly 2048 bytes
        cmp #8
        bne _fin
        lda ms_len_lo
        bne _fin
        lda ms_lo
        sta reu_c64
        lda ms_hi
        sta reu_c64+1
        lda pf_count
        asl a
        asl a
        asl a
        sta reu_off+1
        lda #0
        sta reu_off
        lda #STORE_BANK
        sta reu_bank
        lda #0
        sta reu_len
        lda #8
        sta reu_len+1
        lda #RC_STASH
        jsr reu_do
        ldx pf_count
        lda #1
        sta pf_sok,x
_fin    inc pf_count
_out    rts

pf_ext      .null ".PF"
pf_nst      .null ".BIN"
pf_tp       .word 0
pf_rl       .byte 0
pf_op       .word 0
pf_nm       .fill 10, 0
pf_t        .byte 0
ar_end      .word 0
ar_i        .byte 0
ai_p        .word 0
ai_rl       .byte 0
ai_f        .byte 0
ai_op       .word 0
ai_x        .byte 0
ai_t        .word 0
ai_tx       .word 0
ai_nm       .fill 10, 0
ai_fn       .fill 14, 0
ai_ext      .null ".MEN"
ai_extl     .null ".LST"
ai_sx       .byte 0
ai_src      .byte 0
pf_j        .byte 0

        .enc "cmdasc"           ; (the command compiler is plain ASCII)
        .cdef " ~", $20
        .include "cmd_const.asm"
        .include "cmd_compile.asm"
