; ---------------------------------------------------------------------------
; screen.asm - loads systext screen files through the UCI DOS target (dos.asm) into a
; transient buffer; the board keeps the MODULE.TXT bundles in the REU (bank 2).
;
; Files live in folders below the board's folder: SYSTEXT/<module>/<file>. The loader
; changes into SYSTEXT/<module> only when the module changes, so load all of a module's
; files together.
;
; Use:  scr_init once.  Then put the module folder in sc_dir (length sc_dlen2),
; the file name in sc_name (up to 16 bytes), its length in sc_nlen, and call
; scr_get.  C=0: the screen is cached and
; ms_lo/ms_hi/ms_len_lo/ms_len_hi are set, ready for mci_start.  C=1: the file
; is missing/unreadable, or the cache or directory is full.
;
; Every load is synchronous (one at a time, which also serializes it) and a screen is
; read once and kept.  scr_init (the sysop reload) empties the cache, and must not
; be called while a node is in the middle of a screen.
; ---------------------------------------------------------------------------

SC_BASE     = $A800         ; start of the (unused) RAM cache: screens now live in the REU (bank 2), see board.asm preload
SC_LIMIT_HI = $B6           ; a write pointer at this page is "full"
TR_BASE     = $7600         ; transient buffer for screens read on demand: $7600 - $99FF
TR_LEN      = $2400         ; its size: $7600 - $99FF
TR_LIMIT_HI = $9A
SC_ENTRIES  = 16
SC_NAMEMAX  = 16
SC_LFN      = 2


sc_dev      .byte 8
sc_dlen2    .byte 0         ; length of sc_dir (0 = the root folder)
sc_dir      .fill SC_NAMEMAX
sc_cwdlen   .byte 0         ; the module folder we are in now (valid if sc_cwdok)
sc_cwd      .fill SC_NAMEMAX
sc_cwdok    .byte 0
sc_cmd      .fill 26
sc_dosname  .fill SC_NAMEMAX+1
sc_ci       .byte 0
sc_wp       .word 0
sc_ch       .byte 0
sc_nlen     .byte ?
sc_name     .fill SC_NAMEMAX
sc_toplo    .byte ?
sc_tophi    .byte ?
sc_idx      .byte ?
sc_off      .byte ?
sc_st       .byte ?
sc_loaded   .byte 0         ; 1 when the last scr_get really read the disk
sc_limit    .byte SC_LIMIT_HI   ; the page at which the file being read no longer fits
sc_dyn      .byte 0         ; 1 while scr_dyn reads (not remembered)
sc_res      .byte 0
sc_slo      .byte 0
sc_shi      .byte 0
sc_dlen     .fill SC_ENTRIES
sc_dlo      .fill SC_ENTRIES
sc_dhi      .fill SC_ENTRIES
sc_llo      .fill SC_ENTRIES
sc_lhi      .fill SC_ENTRIES
sc_dname    = $FC60         ; the names of the cached screens: RAM above the PFile service table, not part of the program
sc_ddlen    .fill SC_ENTRIES
sc_ddir     = sc_dname + SC_ENTRIES*SC_NAMEMAX   ; (an entry counts only while its length in sc_dlen is set, so they need no clearing)

scr_init:
        ldx #SC_ENTRIES-1
        lda #0
_c      sta sc_dlen,x
        dex
        bpl _c
        lda #<SC_BASE
        sta sc_toplo
        lda #>SC_BASE
        sta sc_tophi
        lda #0
        sta sc_cwdok
        sta sc_dyn
        lda #SC_LIMIT_HI
        sta sc_limit
        rts

; scr_dyn: read the file (sc_name/sc_dir as for scr_get) into the transient
; buffer, without remembering it. C=0: ms_lo/ms_hi/ms_len_lo/ms_len_hi set. The
; next scr_dyn overwrites it, so a screen read this way has to finish first.
scr_dyn:
        lda sc_toplo
        sta sc_slo
        lda sc_tophi
        sta sc_shi
        lda #<TR_BASE
        sta sc_toplo
        lda #>TR_BASE
        sta sc_tophi
        lda #TR_LIMIT_HI
        sta sc_limit
        lda #1
        sta sc_dyn
        lda #0
        sta sc_loaded
        lda sc_nlen
        beq _nf
        cmp #SC_NAMEMAX+1
        bcs _nf
        jsr scr_loadnow
        jmp _done
_nf     sec
_done   lda #0
        rol a
        sta sc_res
        lda sc_slo
        sta sc_toplo
        lda sc_shi
        sta sc_tophi
        lda #SC_LIMIT_HI
        sta sc_limit
        lda #0
        sta sc_dyn
        lda sc_res
        lsr a                   ; carry = 1 if it failed
        rts

scr_get:
        lda #0
        sta sc_loaded
        lda sc_nlen
        beq _no
        cmp #SC_NAMEMAX+1
        bcs _no
        lda #0
        sta sc_idx
_next   ldx sc_idx
        lda sc_dlen,x
        cmp sc_nlen
        bne _skip
        txa
        asl a
        asl a
        asl a
        asl a
        sta sc_off
        ldx sc_off
        ldy #0
_cl     cpy sc_nlen
        beq _dirchk
        lda sc_name,y
        cmp sc_dname,x
        bne _skip
        inx
        iny
        bne _cl
_dirchk ldx sc_idx              ; same module folder too?
        lda sc_ddlen,x
        cmp sc_dlen2
        bne _skip
        lda sc_off
        tax
        ldy #0
_dc     cpy sc_dlen2
        beq _hit
        lda sc_dir,y
        cmp sc_ddir,x
        bne _skip
        inx
        iny
        bne _dc
_skip   inc sc_idx
        lda sc_idx
        cmp #SC_ENTRIES
        bcc _next
        jmp scr_loadnow
_hit    jmp scr_set
_no     sec
        rts

cf_nolocal  .byte 0         ; 1: LOCAL is ignored (config LOCAL=N): scr_loadnow goes straight to SYSTEM; 2: LOCAL=P, PFiles and lists only

scr_loadnow:
        lda sc_dyn
        beq _find
        ldx #0                  ; (nothing is remembered: no directory slot)
        beq _slot
_find   ldx #0                  ; a free directory slot
_fs     lda sc_dlen,x
        beq _slot
        inx
        cpx #SC_ENTRIES
        bcc _fs
        sec
        rts
_slot   stx sc_idx
        lda #1
        sta sc_loaded
        lda sc_mods
        ldx cf_nolocal
        beq _lc0
        cmp #10                 ; no LOCAL: its own MODULE.TXT is not there, the others start in SYSTEM
        bne _nl1
        jmp _nf
_nl1    cpx #2                  ; P: only the screens (place 0) of a module other than PFILES are the stock ones
        bne _nl3
        cmp #0
        bne _lc0
        ldx sc_dir
        cpx #'P'
        beq _lc0
_nl3    ldx #1
        cmp #0
        beq _nl2
        ldx #6
        cmp #8
        beq _nl2
        ldx #4
        cmp #2
        bne _lc0
_nl2    txa
        jmp _pl
_lc0    lda sc_mods             ; where: see the places below: 0 a screen (LOCAL/DATA, then SYSTEM/DATA), 8 an overlay (LOCAL, then SYSTEM),
        beq _loc                ; any other value is that place alone
        cmp #10
        bne _p8
        lda #0                  ; 10: LOCAL/DATA alone (the sysop's own MODULE.TXT)
        beq _pl
_p8     cmp #8
        bne _pl
        lda #5
_pl     sta sc_pre
        bne _try
_loc    lda #0
        sta sc_pre
_try    jsr scr_enter           ; be in the module's folder
        bcs _nf
        lda sc_toplo
        sta ZP_RG
        lda sc_tophi
        sta ZP_RG+1
        ldy #0                  ; the name, zero ended, for the DOS target
_nm     lda sc_name,y
        sta sc_dosname,y
        iny
        cpy sc_nlen
        bcc _nm
        lda #0
        sta sc_dosname,y
        lda #DA_READ
        ldx #<sc_dosname
        ldy #>sc_dosname
        jsr dos_open
        bcc _opn
_nf     lda sc_mods             ; not in LOCAL: the shipped one in SYSTEM
        beq _n0
        cmp #8
        bne _fail
        lda sc_pre
        cmp #5
        bne _fail
        lda #6                  ; an overlay: LOCAL, then SYSTEM
        sta sc_pre
        jmp _try
_n0     lda sc_pre              ; a screen: LOCAL/DATA, then SYSTEM/DATA
        bne _fail
        lda #1
        sta sc_pre
        jmp _try
_opn    lda sc_toplo            ; (the DOS calls use $FB/$FC themselves: ZP_RG is kept aside)
        sta sc_wp
        lda sc_tophi
        sta sc_wp+1
_rd     lda #0                  ; 256 bytes at a time
        ldx #1
        jsr dos_read
        lda sc_wp
        sta ZP_RG
        lda sc_wp+1
        sta ZP_RG+1
        lda uci_resp_len
        ora uci_resp_len+1
        beq _eof
        lda #0
        sta sc_ci
        sta sc_ch
_cp     lda sc_ci
        cmp uci_resp_len
        bne _more
        lda sc_ch
        cmp uci_resp_len+1
        beq _chunk
_more   lda ZP_RG+1
        cmp sc_limit
        bcs _bad                ; cache full
        ldx sc_ci
        lda sc_ch
        bne _hi
        lda uci_resp,x
        jmp _st
_hi     lda uci_resp+256,x
_st     ldy #0
        sta (ZP_RG),y
        inc ZP_RG
        bne _nc
        inc ZP_RG+1
_nc     inc sc_ci
        bne _cp
        inc sc_ch
        jmp _cp
_chunk  lda ZP_RG
        sta sc_wp
        lda ZP_RG+1
        sta sc_wp+1
        lda uci_resp_len+1      ; a short chunk was the last one
        bne _rd
_eof    lda sc_wp
        sta ZP_RG
        lda sc_wp+1
        sta ZP_RG+1
        jsr _close
        lda sc_wp
        sta ZP_RG
        lda sc_wp+1
        sta ZP_RG+1
        lda ZP_RG               ; empty file counts as missing
        cmp sc_toplo
        bne _ok
        lda ZP_RG+1
        cmp sc_tophi
        beq _no2
_ok     lda #0                  ; sentinel the interpreter stops at
        tay
        sta (ZP_RG),y
        lda sc_dyn
        beq _reg
        lda sc_toplo            ; transient: hand it over, remember nothing
        sta ms_lo
        lda sc_tophi
        sta ms_hi
        lda ZP_RG
        sec
        sbc sc_toplo
        sta ms_len_lo
        lda ZP_RG+1
        sbc sc_tophi
        sta ms_len_hi
        clc
        rts
_reg    ldx sc_idx
        lda sc_toplo
        sta sc_dlo,x
        lda sc_tophi
        sta sc_dhi,x
        lda ZP_RG
        sec
        sbc sc_toplo
        sta sc_llo,x
        lda ZP_RG+1
        sbc sc_tophi
        sta sc_lhi,x
        inc ZP_RG               ; the sentinel byte is part of the cache
        bne _t
        inc ZP_RG+1
_t      lda ZP_RG
        sta sc_toplo
        lda ZP_RG+1
        sta sc_tophi
        lda sc_idx              ; name into the directory
        asl a
        asl a
        asl a
        asl a
        tax
        ldy #0
_cn     lda sc_name,y
        sta sc_dname,x
        inx
        iny
        cpy sc_nlen
        bcc _cn
        lda sc_idx              ; and the module folder
        asl a
        asl a
        asl a
        asl a
        tax
        ldy #0
_cd2    cpy sc_dlen2
        bcs _cdd
        lda sc_dir,y
        sta sc_ddir,x
        inx
        iny
        bne _cd2
_cdd    ldx sc_idx
        lda sc_dlen2
        sta sc_ddlen,x
        lda sc_nlen
        sta sc_dlen,x
        jmp scr_set
_badp   pla
_bad    jsr _close
_no2    sec
        rts
_fail   jsr _close
        sec
        rts
_close  jmp dos_close

scr_set ldx sc_idx              ; hand the cached screen to the interpreter
        lda sc_dlo,x
        sta ms_lo
        lda sc_dhi,x
        sta ms_hi
        lda sc_llo,x
        sta ms_len_lo
        lda sc_lhi,x
        sta ms_len_hi
        clc
        rts

; --- folders ---

; scr_enter: make sc_dir the current folder: <place>/<module>, the place by sc_pre (see n_places).
; C=1: the folder is not there
scr_enter:
        lda sc_cwdok
        beq _go
        lda sc_cwdpre
        cmp sc_pre
        bne _go
        lda sc_cwdlen
        cmp sc_dlen2
        bne _go
        ldy #0
_cm     cpy sc_dlen2
        beq _same
        lda sc_dir,y
        cmp sc_cwd,y
        bne _go
        iny
        bne _cm
_same   clc
        rts
_go     lda #0
        sta sc_cwdok            ; unknown until we are there
        lda sc_pre
        cmp #9
        bne _tab
        lda #<FPATH             ; place 9: the folder is in FPATH, below the board's folder ({*n f}); none: the board's folder
        ldy #>FPATH
        ldx FPATH
        bne _jd
        lda #0
        tay
_jd     jmp dos_dir
_tab    lda sc_pre
        asl a
        asl a
        asl a
        asl a
        asl a
        tay
        ldx #0
_sy     lda n_places,y
        beq _sd
        sta sc_cmd,x
        inx
        iny
        bne _sy
_sd     ldy #0
        lda sc_dlen2
        beq _end
        lda #'/'
        sta sc_cmd,x
        inx
_mo     lda sc_dir,y
        sta sc_cmd,x
        inx
        iny
        cpy sc_dlen2
        bcc _mo
_end    lda #0
        sta sc_cmd,x
        lda #<sc_cmd
        ldy #>sc_cmd
        jsr dos_dir
        bcs _out
        ldy #0
        lda sc_dlen2
        beq _ok
_cp     lda sc_dir,y
        sta sc_cwd,y
        iny
        cpy sc_dlen2
        bcc _cp
_ok     lda sc_dlen2
        sta sc_cwdlen
        lda sc_pre
        sta sc_cwdpre
        lda #1
        sta sc_cwdok
        clc
_out    rts

; the places below the board's folder (32 bytes each): see docs/layout.md
n_places   .null "PROF/DATA"                ; 0 (the board's screens and menus: <module>/<file> below it)
           .fill 32-10, 0
           .null "SYSTEM/DATA"               ; 1 (the shipped ones)
           .fill 32-12, 0
           .null "PROF/DATA"                ; 2 (a PFile: <area>/<name> below it)
           .fill 32-10, 0
           .null "PROF/DATA"                ; 3 (the data of the board: <folder>/<file> below it)
           .fill 32-10, 0
           .null "SYSTEM/DATA"               ; 4 (a shipped PFile)
           .fill 32-12, 0
           .null "PROF/OVERLAYS"            ; 5 (an overlay of yours)
           .fill 32-14, 0
           .null "SYSTEM/OVERLAYS"           ; 6 (the shipped overlays)
           .fill 32-16, 0
sc_pre     .byte 0         ; the place scr_enter goes to (see n_places)
sc_cwdpre  .byte 0
sc_mods    .byte 0         ; where scr_loadnow looks: 0 a screen (LOCAL, then SYSTEM), 10 LOCAL/DATA alone, 1 SYSTEM/DATA, 2 LOCAL/DATA/PFILES/<dir>, 3 LOCAL/DATA/STORE, 4 SYSTEM/DATA/PFILES/<dir>, 6 SYSTEM, 8 an overlay (set around a read)
