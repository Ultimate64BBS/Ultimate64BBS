; ovl_init.asm - start-up work, an overlay (see docs/overlay.md)
;
; Runs once at start and on reload (F5), before callers arrive: every module's MODULE.TXT into the REU
; (preload), then MAIN.MEN and GLOBAL.MEN read and compiled (cmd_load), then the PFiles that MAIN.MEN names
; read into the REU and the PFile service table installed (pf_load). The overlay window is free then:
; nothing here may call another overlay.

        .enc "none"
MOD_COUNT = 6           ; the modules (board.asm)
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD             ; the core build this was made for
        jmp init_entry          ; OVL_BASE+4: the entry point

init_entry:
        lda ovl_op              ; 2: read the USERS file (start-up)
        cmp #2
        bne _n2
        jmp ur_load
_n2     cmp #4                  ; 4: the PFiles only (F5 with callers online)
        bne _n4
        jmp pf_load
_n4     cmp #6                  ; 6: the PFiles of a board at start-up, then the paging sound
        bne _n6
        jsr pf_load
        lda bk_off              ; (bank 10 is shared by all boards: the first board's tune or bell stays; a later board without a tune stashed the bell over it)
        bne _rt6
        lda #28                 ; (MENU.OVL op 28: the paging tune)
        sta ovl_op
        lda #OVL_MENU
        jmp ovl_call
_rt6    rts
_n6     cmp #9                  ; 9: the system's line on the boot console (what the first board loaded from the system folder)
        beq _rp                 ; 10: a board's lines (what it has of its own: counted while its screens, menus and PFiles were read)
        cmp #10                 ; (both are MENU.OVL ops 25 and 26: ovl_init.asm has no room for them)
        bne _n10
_rp     clc
        adc #16
        sta ovl_op
        lda #OVL_MENU
        jmp ovl_call
_n10        cmp #1                  ; 1: the lists only (the sysop changed an area), the screens stay as they are
        beq _lists
        cmp #7                  ; 7: the lists, after the screens (MENU.OVL op 27 comes back with it)
        beq _lists
        lda #27                 ; 3: the screens of the modules first (MENU.OVL op 27, start-up: counted for the boot console)
        sta ovl_op
        lda #OVL_MENU
        jmp ovl_call
_lists  jsr cmd_load
        lda ovl_op
        cmp #1
        bne _ok
        jmp pf_load             ; (1: the lists only: the PFiles go on from the lists; the paging tune stays as it is)
_ok     rts

; (the boot console's report is in MENU.OVL, ops 25 and 26)
; (the paging tune, SOUNDS/PAGE/PAGE.SEQ, is loaded by MENU.OVL op 28: INIT.OVL op 6 hands over to it after the PFiles)
; (s_bell, the short bell, is in the core: board.asm)


; cmd_load: read MAIN.MEN and GLOBAL.MEN from SYSTEXT/MENU and compile them (start-up and reload).
; A file that is not there leaves the menu table empty; the global list falls back to the built-in one.
cmd_load:
        ldx pf_from             ; the area editor changed the lists of area X: MAIN, GLOBAL and the areas below X stay as they are (the tables are in discovery order)
        beq _std
        txa
        asl a
        tay
        lda ar_tab+1,y          ; X has a table of its own (an empty area has none: all of it is read again)
        beq _std
        sta ar_end+1
        lda ar_tab,y
        sta ar_end
        stx ar_cnt              ; X and the areas behind it are compiled again, from the one that opened X on (the ones it opened before X are known)
        lda ar_par,x
        sta ar_i
        jmp _ai                 ; (cl_bm is 1: the overlay was just loaded)
_std    lda #0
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
        lda #<CMD_MENU_TAB
        sta cl_ts
        lda #>CMD_MENU_TAB
        sta cl_ts+1
        lda #<n_menucmd
        ldy #>n_menucmd
        jsr cl_read
        bcs _glob
        jsr cmd_compile
        bcs _glob
        sta ar_end
        sty ar_end+1
        lda #<n_menucmd         ; a LOCAL MAIN.MEN: the shipped one is added behind it
        ldy #>n_menucmd
        jsr cl_stock
        lda #<CMD_MENU_TAB
        sta cmd_menu
        lda #>CMD_MENU_TAB
        sta cmd_menu+1
_glob   lda #5                  ; GLOBAL.MEN is in the GLOBAL module
        sta cl_bm
        lda ar_end              ; the global table follows the menu's
        sta cmd_dst
        sta cmd_glob
        lda ar_end+1
        sta cmd_dst+1
        sta cmd_glob+1
        lda cmd_glob
        sta cl_ts
        lda cmd_glob+1
        sta cl_ts+1
        lda #<n_globcmd
        ldy #>n_globcmd
        jsr cl_read
        bcc _comp
        lda #<(n_menucmd+8)     ; no file: no commands (an empty text)
        ldy #>(n_menucmd+8)
_comp   jsr cmd_compile
        bcs _areas
        sta ar_end
        sty ar_end+1
        lda #<n_globcmd         ; a LOCAL GLOBAL.MEN: the shipped one is added behind it
        ldy #>n_globcmd
        jsr cl_stock
; the areas: every "area NAME" command and every entry NAME of the tables read so far that has a NAME.MEN
_areas  lda #1
        sta cl_bm               ; (the areas are read from MAIN again)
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
        ldx #0                  ; an entry of the kind area: an area only if NAME.MEN is there
        cmp #CA_ITEM | CA_AREA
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

; ai_hidt: the TITLE records from ai_t to the end of the table are made inert (the area has the commands of another one)
ai_hidt lda ai_t
        sta ZP_CT
        lda ai_t+1
        sta ZP_CT+1
_h1     ldy #0
        lda (ZP_CT),y
        beq _hx
        pha
        ldy #2
        lda (ZP_CT),y
        cmp #CA_TITLE
        bne _h2
        lda #CA_OFF
        sta (ZP_CT),y
_h2     pla
        clc
        adc ZP_CT
        sta ZP_CT
        bcc _h1
        inc ZP_CT+1
        bne _h1
_hx     rts

; ai_stash: the text at AY (zero ended) goes to the REU, to the area ar_cnt (AREALST.OVL reads it): bank LST_BANK, page bk_off * 4 + ar_cnt * 8,
; at most 2,047 bytes.
ai_stash:
        lda ai_tx
        sta ZP_STR
        sta reu_c64
        lda ai_tx+1
        sta ZP_STR+1
        sta reu_c64+1
        ldy #0
        ldx #0
_s1     lda (ZP_STR),y
        beq _s2
        iny
        bne _s1
        inc ZP_STR+1
        inx
        cpx #8
        bcc _s1
        dec ZP_STR+1            ; 2,048 bytes and no end: cut at 2,047
        ldy #$FF
        lda #0
        sta (ZP_STR),y
        ldx #7
_s2     iny
        sty reu_len
        bne _s3
        inx
_s3     stx reu_len+1
        lda #0
        sta reu_off
        lda bk_off
        asl a
        asl a
        sta reu_off+1
        lda ar_cnt
        asl a
        asl a
        asl a
        ora reu_off+1           ; (64 for each board, 8 for each area: no common bits)
        sta reu_off+1
        lda #LST_BANK
        sta reu_bank
        lda #RC_STASH
        jmp reu_do

; ai_reg: the operand at ai_op starts with an area name (ai_f = 1: it is an area even without NAME.MEN)
ai_reg: lda ai_op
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
        jsr cl_read
        bcc _mine
        ldx ar_i                ; no NAME.MEN: with a NAME.LST the area uses the commands of the one it was opened from (NAME.LST is read once, below)
        lda ar_src,x
        beq _nomen
        sta ai_sx
        lda ai_sx               ; the source: SRC.MEN (read in its own folder: ai_sb)
        sta ai_x
        asl a
        asl a
        asl a
        clc
        adc ai_x
        tax
        sta ai_sb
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
        jsr cl_read
        ldx #$FF                ; (its own folder again)
        stx ai_sb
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
        lda ar_end
        sta cmd_dst
        sta ai_t
        sta cl_ts
        lda ar_end+1
        sta cmd_dst+1
        sta ai_t+1
        sta cl_ts+1
        lda #CMD_END
        sta cmd_limit
        lda ai_tx
        ldy ai_tx+1
        jsr cmd_compile
        bcs _no                 ; the tables are full
        sta ar_end
        sty ar_end+1
        lda #<ai_fn             ; a LOCAL NAME.MEN: the shipped one is added behind it
        ldy #>ai_fn
        jsr cl_stock
        lda ai_src              ; an area that uses the commands of another one: that one's TITLE is not its own (its list may have one)
        cmp ar_cnt
        beq _nh
        jsr ai_hidt
_nh     jsr ai_mkl              ; NAME.LST: the entries the sysop commands maintain, appended to the same table
        lda #<ai_fn
        ldy #>ai_fn
        jsr cl_read
        bcc _hl
        lda ai_src              ; the commands of another area and no list: not an area (an empty one when "area NAME" named it)
        cmp ar_cnt
        beq _el
        lda ai_t
        sta ar_end
        lda ai_t+1
        sta ar_end+1
        jmp _nomen
_el     lda #<(n_menucmd+8)           ; no list: an empty text is stored
        ldy #>(n_menucmd+8)
_hl     sta ai_tx
        sty ai_tx+1
        php
        jsr ai_stash
        plp
        bcs _put
        lda ai_tx
        ldy ai_tx+1
        jsr ai_app
        bcs _no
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
_nd     jsr ai_fold             ; the entries of its folders are compiled behind its own
        inc ar_cnt
_no     rts

; ai_app: the text at A/Y is compiled behind the table (over its end mark). C=1: the tables are full
ai_app  pha
        tya
        pha
        lda ar_end
        sec
        sbc #1
        sta cmd_dst
        lda ar_end+1
        sbc #0
        sta cmd_dst+1
        lda #CMD_END
        sta cmd_limit
        pla
        tay
        pla
        jsr cmd_compile
        bcs _r
        sta ar_end
        sty ar_end+1
_r      rts

; ai_fold: the area just read has a list with entries of the kind folder (records CA_ITEM | CA_FOLDER in its table): each folder's list
; (DATA/<FOLDER>/<FOLDER>.LST, read like an area's) is compiled behind the table, so that its PFiles are loaded and named in the area. A TITLE
; in it is not the area's own. Only the records the area itself had are looked at (a folder in a folder is not followed).
ai_fold lda ai_t+1
        beq _x
        lda ar_end
        sec
        sbc #1
        sta ai_fe
        lda ar_end+1
        sbc #0
        sta ai_fe+1
        lda ai_t
        sta ai_fp
        lda ai_t+1
        sta ai_fp+1
_r      lda ai_fp
        sta ZP_CT
        lda ai_fp+1
        sta ZP_CT+1
        cmp ai_fe+1
        bne _c
        lda ZP_CT
        cmp ai_fe
        beq _x
_c      ldy #0
        lda (ZP_CT),y
        beq _x
        sta ai_rl2
        ldy #2
        lda (ZP_CT),y
        cmp #CA_ITEM | CA_FOLDER
        bne _n
        jsr ai_gnm              ; the operand follows the name (ITEM): the folder's name, then its title
        jsr ai_mkl
        lda ai_x                ; the folder is read from <the area>/<the folder>: the area's name is at 9 * ai_x in ar_name
        asl a
        asl a
        asl a
        clc
        adc ai_x
        sta ai_sb
        lda #1
        sta ai_ff
        lda #<ai_fn
        ldy #>ai_fn
        jsr cl_read
        ldx #$FF
        stx ai_sb
        bcs _n
        pha
        lda ar_end
        sec
        sbc #1
        sta ai_t
        lda ar_end+1
        sbc #0
        sta ai_t+1
        pla
        jsr ai_app
        bcs _x
        jsr ai_hidt
_n      lda ai_fp
        clc
        adc ai_rl2
        sta ai_fp
        bcc _r
        inc ai_fp+1
        bne _r
_x      rts
; ai_gnm: the folder's name of the record at ZP_CT -> ai_nm
ai_gnm  ldy #3
        lda (ZP_CT),y
        clc
        adc #4
        tay
        ldx #0
_m      lda (ZP_CT),y
        beq _me
        cmp #' '
        beq _me
        cpx #8
        beq _me
        sta ai_nm,x
        inx
        iny
        bne _m
_me     lda #0
        sta ai_nm,x
        rts
; ai_mkl: ai_fn = the name in ai_nm and ".LST"
ai_mkl  ldx #0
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
_l3     rts
ai_fe   .word 0
ai_fp   .word 0
ai_rl2  .byte 0

; cl_stock: the commands just compiled came from a LOCAL file (cl_loc = 1; cl_ts = where they start, ar_end = where they
; end): the shipped file of the same name (A/Y, SYSTEM alone) is compiled behind them. A shipped command whose name a
; LOCAL line also has is shadowed (name length 0, level $FF: the lookup never matches it and the lists skip it), and the
; LOCAL "off" lines are hidden the same way, so the name is unknown. With no shipped file the LOCAL lines stand alone.
cl_stock:
        ldx cl_loc
        bne _s
        rts
_s      inc ovr_men             ; (the file came from the board's own folder: counted for the boot console)
        sta cl_fp
        sty cl_fp+1
        lda ar_end              ; the end mark is where the shipped records start
        sec
        sbc #1
        sta cl_mid
        sta cmd_dst             ; (cl_read leaves cmd_dst and cmd_limit alone)
        lda ar_end+1
        sbc #0
        sta cl_mid+1
        sta cmd_dst+1
        lda #CMD_END
        sta cmd_limit
        lda #1
        sta cl_mods             ; SYSTEM alone
        lda cl_fp
        ldy cl_fp+1
        jsr cl_read
        php
        lda #0
        sta cl_mods
        plp
        bcs _off                ; no shipped file
        jsr cmd_compile
        bcs _off                ; full: what fitted stands
        sta ar_end
        sty ar_end+1
        lda cl_mid              ; R (ZP_CT) walks the shipped records
        sta ZP_CT
        lda cl_mid+1
        sta ZP_CT+1
_rr     ldy #0
        lda (ZP_CT),y
        beq _off                ; the end of the table
        ldy #2
        lda (ZP_CT),y
        cmp #CA_ITEM            ; (the entries of an area and its title are not commands)
        bcs _rn
        cmp #CA_TITLE
        beq _rn
        lda cl_ts               ; L (ZP_STR) walks the LOCAL records
        sta ZP_STR
        lda cl_ts+1
        sta ZP_STR+1
_ll     lda ZP_STR+1
        cmp cl_mid+1
        bne _lc
        lda ZP_STR
        cmp cl_mid
        beq _rn                 ; no LOCAL record has this name
_lc     ldy #3
        lda (ZP_STR),y
        cmp (ZP_CT),y
        bne _ln
        tax
        beq _ln
_cm     iny
        lda (ZP_STR),y
        cmp (ZP_CT),y
        bne _ln
        dex
        bne _cm
        jsr cl_hide             ; the same name: the shipped one is out
        beq _rn
_ln     ldy #0
        lda (ZP_STR),y
        clc
        adc ZP_STR
        sta ZP_STR
        bcc _ll
        inc ZP_STR+1
        jmp _ll
_rn     ldy #0
        lda (ZP_CT),y
        clc
        adc ZP_CT
        sta ZP_CT
        bcc _rr
        inc ZP_CT+1
        jmp _rr
_off    lda cl_ts               ; the LOCAL "off" lines
        sta ZP_CT
        lda cl_ts+1
        sta ZP_CT+1
_oo     lda ZP_CT+1
        cmp cl_mid+1
        bne _o1
        lda ZP_CT
        cmp cl_mid
        beq _done
_o1     ldy #2
        lda (ZP_CT),y
        cmp #CA_OFF
        bne _on
        jsr cl_hide
_on     ldy #0
        lda (ZP_CT),y
        clc
        adc ZP_CT
        sta ZP_CT
        bcc _oo
        inc ZP_CT+1
        jmp _oo
_done   rts

; cl_hide: the record at ZP_CT gets name length 0 and level $FF. Z=1 afterwards.
cl_hide:
        lda #0
        ldy #3
        sta (ZP_CT),y
        dey
        dey
        lda #$FF
        sta (ZP_CT),y
        lda #0
        rts

cl_loc      .byte 0         ; 1: the file cl_read found is the sysop's (LOCAL)
cl_mods     .byte 0         ; sc_mods for cl_read (1: SYSTEM alone)
cl_ts       .word 0         ; where the table being built starts
cl_mid      .word 0         ; where the shipped records start
cl_fp       .word 0

ai_inarea   .byte 0         ; 1 while an area is loaded: its files are in the folder of its module
; cl_read: A/Y = the file name (zero ended) in the module's folder (LOCAL, then SYSTEM; cl_mods = 1: SYSTEM alone) -> C=0: the
; text, zero ended, is at A/Y; cl_loc says whether it is the sysop's
cl_read:
        pha
        tya
        pha
        lda cl_bm               ; the module: MAIN, but GLOBAL for GLOBAL.MEN (cmd_load)
        jsr set_bundle
        lda ai_inarea           ; (the MEN files of MAIN and GLOBAL are in the module's folder)
        beq _hd
        ldx ai_sb               ; the area is read in a folder of its own in DATA, named like it (or like the area whose commands it uses: ai_sb)
        ldy #0
        cpx #$FF
        bne _o3
        ldx #0
_o1     lda ai_nm,x
        sta sc_dir,y
        beq _o2
        inx
        iny
        bne _o1
_o3     lda ar_name,x
        sta sc_dir,y
        beq _o4
        inx
        iny
        bne _o3
_o4     lda ai_ff               ; a folder of the area: <the area>/<the folder>
        beq _o2
        lda #0
        sta ai_ff
        lda #'/'
        sta sc_dir,y
        iny
        ldx #0
        beq _o1
_o2     sty sc_dlen2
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
        lda cl_mods
        sta sc_mods
        jsr scr_dyn
        php
        lda #0
        sta sc_mods
        ldx #0                  ; cl_loc = 1 when the file came from LOCAL (place 0)
        lda sc_pre
        bne _nl
        inx
_nl     stx cl_loc
        plp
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

cl_bm       .byte 1                 ; the module cl_read reads from (1 MAIN, 5 GLOBAL)
n_menucmd   .null "MAIN.MEN"
n_globcmd   .null "GLOBAL.MEN"



; --- PFiles (see pfile.asm and docs/pfile-sdk.md) ---
PF_NAMELEN = 9
PF_MAX     = 16
PF_ABI     = 1
PF_API     = $FC00
STORE_BANK = 13

; pf_load: install the service table, then read DATA/<NAME>/<NAME>.PF (and STORE.BIN) for every
; "pfile NAME" command of MAIN.MEN
pf_load:
        lda ovl_op              ; 1: the lists only (a sysop edit): the PFiles that are loaded stay as they are, only new ones are read
        cmp #1
        beq _keep
        lda #0
        sta pf_count
        sta pf_bad
        ldx #PF_MAX-1
_k      sta pf_pfirst,x         ; (no parts yet)
        ldy ovl_op
        cpy #4
        beq _k2                 ; (4: the stores in the REU are live, they stay)
        sta pf_sok,x
_k2     dex
        bpl _k
        lda #PF_MAX-1
        sta pf_pn               ; parts take the slots from the top (16-31 are all PFile parts since VISED moved to slot 33), PFiles from the bottom
_keep   ldx #0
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
        cmp #CA_ITEM | CA_PFILE ; an entry of an area of the kind pfile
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
        cmp pf_pn
        bcs _skip
        lda #0
        sta pf_dig
        lda pf_count
        sta pf_sl
        sta pf_n0
        jsr pf_rd2
        lda pf_count
        cmp pf_n0               ; (a PFile that is in raises the count; pf_sl is changed by its parts)
        bne _skip
        inc pf_bad
_skip   rts

; pf_get: scr_dyn for sc_name in the place pf_gm (2 LOCAL/PFILES/<sc_dir>, 3 LOCAL, 4 SYSTEM/PFILES/<sc_dir>): C=1 not there
pf_get: lda pf_gm
        sta sc_mods
        lda #0
        jsr scr_dyn
        php
        lda #0
        sta sc_mods
        plp
        rts
pf_gm   .byte 2

; pf_read: LOCAL/PFILES/<pf_nm>/<pf_nm>.PF (or SYSTEM/PFILES/<pf_nm>/, for the ones that ship) into the REU (slot 16 + pf_count of the overlay loader), and its LOCAL/PFILES/<pf_nm>/<pf_nm>.BIN
pf_rd2:
        lda #0
        sta pf_ok
        lda pf_dig              ; a part: the folder of its PFile (the slot before the count) is known
        beq _m0
        ldx pf_count
        dex
        txa
        jmp _pre
_m0     sta pf_ci               ; the PFile itself: in <area>/FILES, or in <area>/<folder>/FILES of a folder of the area (tried in turn)
        sta reu_len+1
        ldx pf_count
        lda pf_j
        sta pf_ar,x
_cand   jsr pf_cand
        bcs _out
; (the folder's name goes into the REU for the slot: the core builds the path from it)
        lda #<ai_nm
        sta reu_c64
        lda #>ai_nm
        sta reu_c64+1
        lda pf_count
        asl a
        asl a
        asl a
        asl a
        sta reu_off
        lda #$80
        sta reu_off+1
        lda #STORE_BANK
        sta reu_bank
        lda #9
        sta reu_len
        lda #RC_STASH
        jsr reu_do
        lda pf_count
_pre    jsr pf_pre              ; sc_dir = <area>/[<folder>/]FILES/ (area 0, MAIN: nothing: directly in the board's folder)
        ldx #0
_n      lda pf_nm,x
        sta sc_name,x
        beq _nd
        sta sc_dir,y
        inx
        iny
        bne _n
_nd     sty sc_dlen2
        stx pf_nl
        txa
        tay
        lda pf_dig              ; a part: NAME1.PF .. NAME3.PF in the folder of NAME
        beq _e0
        sta sc_name,y
        iny
_e0     ldx #0
_e      lda pf_ext,x
        beq _ed
        sta sc_name,y
        iny
        inx
        bne _e
_ed     sty sc_nlen
        lda #2                  ; LOCAL/PFILES/<name> first, then the shipped ones in SYSTEM/PFILES/<name>
        sta pf_gm
        jsr pf_get
        bcc _got
        lda #4
        sta pf_gm
        jsr pf_get
        bcc _got
        lda pf_dig              ; not there: the next folder of the area, for the PFile itself
        bne _out
        inc pf_ci
        jmp _cand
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
        lda ms_len_hi           ; a part is never 4096 bytes or more (the window): not loaded
        cmp #$10
        bcs _out
_sz     lda pf_dig
        bne _rd                 ; (a part has no name)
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
_rd     lda pf_sl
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
        lda pf_dig
        beq _main
        inc pf_ok               ; a part is in
        rts
_main   lda pf_gm               ; counted for the boot console: from the system folder (c_pfs); from the board's own and not in
        cmp #4                  ; the system folder too (c_pfl, added); or in both (the system supplies it, the board changed it)
        beq _cs
        lda #4
        sta pf_gm
        jsr pf_get
        bcs _ca
        inc ovr_scr
        bne _cs
_ca     inc c_pfl
        bne _cd
_cs     inc c_pfs
_cd     lda ovl_op
        cmp #4
        bne _st
        jmp _fin                ; (4: never read the store file over the live one)
_st                             ; the store of the PFile, if it has one: LOCAL/PFILES/<name>/<name>.BIN
        jsr pf_sd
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
        ldx #'1'                ; the parts of this PFile: NAME1.PF .. NAME7.PF
_pp     stx pf_dig
        lda pf_pn
        sta pf_sl
        jsr pf_rd2
        lda pf_ok
        beq _pd
        ldy pf_count            ; (the PFile is the one before the count)
        dey
        lda pf_pfirst,y
        bne _hp
        lda pf_pn
        sta pf_pfirst,y         ; part 1: where it is; the next ones follow downwards
_hp     dec pf_pn
        ldx pf_dig
        inx
        cpx #'8'
        bcc _pp
_pd     lda #0
        sta pf_dig
_out    rts
; pf_sd: the store <pf_nm>.BIN next to the program (sc_dir = <area>/<name>, place 3 is the board's folder), read by pf_get. C=1: not there
pf_sd   ldy pf_nl
        ldx #0
_sb     lda n_binext,x
        sta sc_name,y
        beq _sd
        inx
        iny
        bne _sb
_sd     sty sc_nlen
        lda #3
        sta pf_gm
        jmp pf_get
; pf_cand: the folder the PFile is looked for in, number pf_ci (0: none, the area's own FILES; k: the name of the k-th folder entry of the area) -> pf_fb; C=1: no more
pf_cand lda #0
        sta ai_nm
        lda pf_j
        asl a
        tax
        lda ar_tab,x
        sta ZP_CT
        lda ar_tab+1,x
        sta ZP_CT+1
        ldx pf_ci
        beq _ok
_r      ldy #0
        lda (ZP_CT),y
        beq _no                 ; (the record of length 0 ends the table)
        pha
        ldy #2
        lda (ZP_CT),y
        cmp #CA_ITEM | CA_FOLDER
        bne _n
        dex
        bne _n
        pla
        jsr ai_gnm
_ok     clc
        rts
_n      pla
        clc
        adc ZP_CT
        sta ZP_CT
        bcc _r
        inc ZP_CT+1
        bne _r
_no     sec
        rts
pf_ci       .byte 0
pf_nl       .byte 0
pf_dig      .byte 0             ; 0 the PFile itself, else the digit of the part
pf_sl       .byte 0             ; the slot index it is read into
pf_n0       .byte 0
pf_ok       .byte 0

pf_ext      .null ".PF"
pf_tp       .word 0
pf_rl       .byte 0
pf_op       .word 0
pf_nm       .fill 10, 0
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
ai_ff       .byte 0         ; 1: cl_read adds /<ai_nm> to the area name it copied (a folder of the area)
ai_sb       .byte $FF       ; the offset in ar_name of the folder cl_read uses (the source of the commands), or $FF: the area's own
ai_src      .byte 0
pf_j        .byte 0

        .enc "cmdasc"           ; (the command compiler is plain ASCII)
        .cdef " ~", $20
        .include "cmd_const.asm"
        .include "cmd_compile.asm"

; ur_load: read SYSDATA/USERS (start-up). The table is empty when there is no good file.
ur_load:
        lda #0
        sta ur_n
        jsr ur_enter
        lda #DA_READ
        ldx #<n_usr
        ldy #>n_usr
        jsr dos_open
        bcs _none
        lda #8
        ldx #0
        jsr dos_read            ; (the length tells if it worked)
        lda uci_resp_len
        cmp #8
        bne _bad
        ldx #7
_h      lda uci_resp,x
        sta ur_hdr,x
        dex
        bpl _h
        ldx #3
_m      lda ur_hdr,x
        cmp _fm,x
        bne _bad
        dex
        bpl _m
        lda ur_hdr+4
        cmp #UR_VERSION
        bne _bad
        lda ur_hdr+5
        cmp #UR_SIZE
        bne _bad
        lda ur_hdr+6
        sta ur_t                ; the number of users in the file
        lda #1
        sta ur_i
_u      lda ur_t
        cmp ur_i
        bcc _all
        lda #UR_SIZE
        ldx #0
        jsr dos_read            ; (the length tells if it worked)
        lda uci_resp_len
        cmp #UR_SIZE
        bne _bad
        ldx #UR_SIZE - 1
_r      lda uci_resp,x
        sta ur_rec,x
        dex
        bpl _r
        lda ur_i
        jsr ur_put
        inc ur_i
        bne _u
_all    lda ur_t
        sta ur_n
        jsr dos_close
        jsr ur_hput
        clc
        rts
_bad    lda #0
        sta ur_n
_none   jsr dos_close
        jsr ur_hput             ; an empty table in the REU
        sec
        rts
_fm     .text "U64U"
