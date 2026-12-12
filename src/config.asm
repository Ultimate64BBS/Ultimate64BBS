; ---------------------------------------------------------------------------
; config.asm - the board's settings (64tass)
;
; Kept in a plain text file, always /FLASH/CONFIG/U64BBSCFG.SEQ, one "KEY=value" line
; per setting, so it can also be edited on a PC:
;     NAME=...  HOST=192.168.1.2  PORT=6400  BBSDIR=/FLASH/U64BBS
; (unknown lines, such as an old ID=, THEME=, IDLEWRN= or IDLEOUT=, are ignored)
;
;   cfg_defaults  fill in the defaults
;   cfg_load      read /FLASH/CONFIG/U64BBSCFG.SEQ.  C=0 loaded, C=1 no file (defaults stay)
;   cfg_menu      the console setup menu (local keyboard and screen).
;                 C=0 saved, C=1 left without saving
;   cfg_apply     hand the settings to the rest of the board: relay host and
;                 port (ZP_HOST, net_port)
;
; The menu runs on the C64U's own screen, never on a caller's line.
; Text is stored as ASCII (so a PC can read it) and shown/typed as PETSCII in
; the lower case character set.
; ---------------------------------------------------------------------------

K_CKOUT   = $FFC9
CF_FIELDS = 5            ; the settings shown in the menu
CF_KEYS   = 15           ; and the keys of the files: BBSDIR is the old name of SYSDIR; 6-9 are host settings (RELAY, TELNET, SSH, HOSTNAME); 10-12 the board's relay ports (VIA, TPORT, SPORT); 13 its COLOR (0-15: the status frame)

cf_name     .fill 25
; cf_host: 41 bytes at $B39B, see bss.inc
cf_port     .fill 6
cf_prof     .fill 41        ; the profile folder: a full path, or a name below the system folder (LOCAL)
cf_rel      .fill 2         ; the Telnet relay: Y or N (host setting, the machine file)
cf_mtel     .fill 6         ; the menu's Telnet port (host setting)
cf_mssh     .fill 6         ; the menu's SSH port (host setting)
cf_click    .fill 2         ; CLICK=: 1 (the default) lets the machine tick like a disk drive when it reads or writes files, 0 is quiet (a host setting: only in the machine file, not in ctx_tab)
cf_via      .fill 2         ; the board's callers come via the host's menu (M) or its own ports (O)
cf_tp       .fill 6         ; the board's own Telnet port
cf_sp       .fill 6         ; the board's own SSH port
cf_col      .fill 4         ; the board's color, 0-15 (the status frame)
cf_hn       .fill 25        ; the host's name (HOSTNAME=): which C64U this is, when there are several
cf_pass     .byte 0         ; 0: the machine file is being read, 1: the profile's file
cf_mh       .byte 0         ; 1: the machine file has HOST/PORT (the profile's own are old and ignored)
cf_old      .byte 0         ; 1: the settings came from the old file (U64BBSCFG.SEQ): the new ones are written at start
; cf_dir: 41 bytes at $B372, see bss.inc
; cf_buf: 256 bytes at $FE60, see bss.inc
cf_key      .fill 9
cf_f        .byte 0
cf_named    .byte 0
cf_a        .word 0
cf_x        .byte 0
cf_n        .byte 0
cf_o        .byte 0
cf_max      .byte 0
cf_dig      .byte 0
cf_ch       .byte 0
cf_in       .fill 41
cf_v        .word 0
cf_t        .word 0

fl_lo       .byte <cf_name, <cf_host, <cf_port, <cf_dir, <cf_prof, <cf_dir, <cf_rel, <cf_mtel, <cf_mssh, <cf_hn, <cf_via, <cf_tp, <cf_sp, <cf_col, <cf_click
fl_hi       .byte >cf_name, >cf_host, >cf_port, >cf_dir, >cf_prof, >cf_dir, >cf_rel, >cf_mtel, >cf_mssh, >cf_hn, >cf_via, >cf_tp, >cf_sp, >cf_col, >cf_click
fl_max      .byte 24, 40, 5, 40, 40, 40, 1, 5, 5, 24, 1, 5, 5, 2, 1
dd_lo       .byte <d_name, <d_host, <d_port, <d_dir, <d_prof, <d_dir, <d_rel, <d_mtel, <d_mssh, <d_hn, <d_via, <d_tp, <d_sp, <d_col, <d_click
dd_hi       .byte >d_name, >d_host, >d_port, >d_dir, >d_prof, >d_dir, >d_rel, >d_mtel, >d_mssh, >d_hn, >d_via, >d_tp, >d_sp, >d_col, >d_click
d_name      .text 0
d_host      .text 0
d_port      .text "6400", 0
d_prof      .text 0
d_rel       .text "N", 0
d_mtel      .text 0
d_mssh      .text 0
d_hn        .text "Ultimate64", 0
d_via       .text "M", 0
d_tp        .text 0
d_sp        .text 0
d_col       .text 0
d_click     .text "1", 0
d_dir       .text 0                 ; (cfg_defaults fills in the folder the board was found in)
fkeys       .text "NAME", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "HOST", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "PORT", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "SYSDIR", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "PROFILE", 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "BBSDIR", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "RELAY", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "TELNET", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "SSH", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "HOSTNAME", 0, 0, 0, 0, 0, 0, 0, 0
            .text "VIA", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "TPORT", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "SPORT", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            .text "COLOR", 0, 0, 0, 0, 0, 0, 0, 0
            .text "CLICK", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
n_cfg       .text "U64BBS.CFG", 0       ; the machine file: SYSDIR= and PROFILE=, always /FLASH/CONFIG/U64BBS.CFG
n_cfgold    .text "U64BBSCFG.SEQ", 0    ; what it was called before profiles: read once, then written as the two new files
n_pcfg      .text "BBS.CFG", 0          ; the profile's own file: NAME=, HOST=, PORT= (in the profile folder)
n_prof      .text "PROF", 0             ; (dos_mkpath: the profile folder)
n_cfgdir    .text "/FLASH/CONFIG", 0

; X = field -> ZP_PTR = its buffer
cf_fp
        lda fl_lo,x
        sta ZP_PTR
        lda fl_hi,x
        sta ZP_PTR+1
        rts

        .section init
cfg_defaults
        ldx #0
_d      stx cf_f
        jsr cf_fp
        ldx cf_f
        lda dd_lo,x
        sta ZP_STR
        lda dd_hi,x
        sta ZP_STR+1
        ldy #0
_c      lda (ZP_STR),y
        sta (ZP_PTR),y
        beq _n
        iny
        bne _c
_n      ldx cf_f
        inx
        cpx #CF_KEYS
        bcc _d
        ldx #0                  ; the folder: where the board was found
_df     cpx #40
        bcs _de
        lda dos_root,x
        sta cf_dir,x
        beq _dd
        inx
        bne _df
_de     lda #0
        sta cf_dir,x
_dd     rts

; ---- load ----
; cfg_load: at a cold boot the file system may not answer yet, so a read that failed is tried
; again (about 0.5 s apart, up to 8 times); a file that was read but has no NAME is final
cfg_load
        lda #8
        sta cf_try
_again  jsr cfg_load1
        bcc _done               ; loaded
        lda cf_read
        bne _done               ; read, but no NAME: the first-run menu (not a failure)
        lda JIFFY
        sta cf_a
_wt     lda JIFFY
        sec
        sbc cf_a
        cmp #30
        bcc _wt
        dec cf_try
        bne _again
        sec
_done   rts

cf_try      .byte 0
cf_read     .byte 0
cf_open     .byte 0
cf_ex       .byte 0         ; the first-run save found the machine file there: nothing is written over it

cfg_load1
        jsr cfg_defaults
        lda #0
        sta cf_named
        sta cf_read
        sta cf_open
        sta cf_old
        sta cf_pass
        sta cf_mh
        jsr dos_dir_root
        bcs _no
        lda #<n_cfg             ; the machine file
        ldy #>n_cfg
        jsr cf_rd
        bcc _mach
        lda cf_read
        bne _no                 ; it is there but could not be used
        lda cf_open
        bne _no                 ; it opens but reads nothing (yet): tried again
        lda #<n_cfgold          ; none: the old file holds everything (the first start after an update)
        ldy #>n_cfgold
        jsr cf_rd
        bcc _oldf
        inc cf_read             ; the folder answers and neither file is there: final, no waiting
        bcs _no
_oldf   inc cf_old              ; (the board writes the two new files at start)
        jsr cf_roots
        lda cf_named
        beq _bad2
        clc
        rts
_mach   jsr cf_roots            ; SYSDIR and PROFILE: now the paths are known
        lda cf_prof
        beq _bad2               ; no board defined yet: the first run
        lda #0
        sta cf_named
        inc cf_pass             ; now the profile's own file (its HOST and PORT are old: ignored when the machine file has them)
        lda #<n_prof            ; the profile's BBS.CFG
        ldy #>n_prof
        jsr dos_dir
        bcs _bad2               ; (no profile folder yet: the first-run menu makes it)
        lda #<n_pcfg
        ldy #>n_pcfg
        jsr cf_rd               ; (a board without its own file yet runs with the defaults)
        clc
        rts
_bad2   sec
        rts
_no     jsr cfg_defaults
        sec
        rts

; cf_rd: A/Y = a file name in the current folder -> read, parse. C=1: not there (cf_read = 1: it was there but empty)
cf_rd   sta cf_a
        sty cf_a+1
        lda #DA_READ
        ldx cf_a
        ldy cf_a+1
        jsr dos_open
        bcs _no
        inc cf_open             ; (it is there: an empty read is a failure to try again, not a missing file)
        lda #255
        ldx #0
        jsr dos_read            ; a short read may come with a status: the length decides
        ldx uci_resp_len
        beq _bad                ; nothing read
        stx cf_n
        ldx #0
_c      lda uci_resp,x
        sta cf_buf,x
        inx
        cpx cf_n
        bcc _c
        lda #0
        sta cf_buf,x
        sta cf_buf+255
        inc cf_read             ; the file was read
        jsr dos_close
        jsr cf_parse
        clc
        rts
_bad    jsr dos_close
_no     sec
        rts

; cf_roots: the folders from the settings: SYSDIR (empty: the one the board was found in) and the profile folder (a full path, or
; a name below the system folder)
cf_roots
        lda cf_dir
        beq _nd
        ldx #0
_dr     lda cf_dir,x
        sta dos_root,x
        beq _nd
        inx
        cpx #47
        bcc _dr
        lda #0
        sta dos_root,x
_nd     ldx #0
        lda cf_prof
        cmp #'/'
        beq _pa
_rr     lda dos_root,x          ; a name: below the system folder
        beq _rs
        sta dos_prof,x
        inx
        cpx #20
        bcc _rr
_rs     lda #'/'
        sta dos_prof,x
        inx
_pa     ldy #0
_pc     lda cf_prof,y
        beq _pe
        cpx #46
        bcs _pe
        sta dos_prof,x
        inx
        iny
        bne _pc
_pe     lda #0
        sta dos_prof,x
        rts

        .send                   ; (dos_dir_root stays: the overlays call it)
; into /FLASH/CONFIG (made when it is not there yet); C=1 failed
dos_dir_root
        lda #<n_cfgdir
        ldy #>n_cfgdir
        jsr dos_cd
        bcc _ok
        lda #<n_cfgdir          ; not there: make it, then go in
        sta ZP_STR
        lda #>n_cfgdir
        sta ZP_STR+1
        lda #$01
        sta dos_hdr
        lda #$16
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jsr dos_send
        bcs _ok
        lda #<n_cfgdir
        ldy #>n_cfgdir
        jmp dos_cd
_ok     rts
        .section init

; parse cf_buf: KEY=value lines (keys in any case, CR, LF or CR LF endings)
cf_parse
        ldx #0
_line   lda cf_buf,x
        beq _done
        cmp #13
        beq _skip
        cmp #10
        bne _key
_skip   inx
        bne _line
        rts
_key    ldy #0                  ; the key, upper-cased
_k      lda cf_buf,x
        beq _done
        cmp #'='
        beq _eq
        cmp #13
        beq _skip
        cmp #10
        beq _skip
        cmp #'a'
        bcc _up
        cmp #'z'+1
        bcs _up
        and #$DF
_up     cpy #8
        bcs _kn
        sta cf_key,y
        iny
_kn     inx
        bne _k
        rts
_eq     lda #0
        sta cf_key,y            ; end of key
        inx
        stx cf_x
        ldx #0                  ; which field?
_f      stx cf_f
        txa
        asl a
        asl a
        asl a
        asl a
        tay
        ldx #0
_cm     lda cf_key,x
        cmp fkeys,y
        bne _nf
        cmp #0
        beq _got
        inx
        iny
        cpx #9
        bcc _cm
_nf     ldx cf_f
        inx
        cpx #CF_KEYS
        bcc _f
        ldx cf_x                ; unknown key: skip its line
_sk     lda cf_buf,x
        beq _done
        cmp #13
        beq _line
        cmp #10
        beq _line
        inx
        bne _sk
        rts
_got    lda cf_f                ; was NAME there? (a file with only BBSDIR= is no setup)
        bne _gn
        inc cf_named
_gn     ldx cf_f
        cpx #14                 ; CLICK: the machine file only
        bne _nk
        lda cf_pass
        beq _gs
        ldx cf_x
        jmp _sk
_nk     cpx #1
        beq _hp
        cpx #2
        bne _gs
_hp     lda cf_pass
        bne _pp
        inc cf_mh               ; the machine file has HOST/PORT
        bne _gs
_pp     lda cf_mh
        beq _gs
        ldx cf_x                ; the profile's own HOST/PORT: old, ignored
        jmp _sk
_gs     ldx cf_f
        jsr cf_fp
        ldx cf_f
        lda fl_max,x
        sta cf_max
        ldx cf_x
        ldy #0
_v      lda cf_buf,x
        beq _ve
        cmp #13
        beq _ve
        cmp #10
        beq _ve
        cpy cf_max
        bcs _vn
        sta (ZP_PTR),y
        iny
_vn     inx
        bne _v
_ve     lda #0
        sta (ZP_PTR),y
        jmp _line
_done   rts

        .send
; ---- apply: relay host and port ----
cfg_apply
        lda #0                  ; (there is no LOCAL Y/N/P any more: the profile folder is the sysop's own files)
        sta cf_nolocal
        lda #<cf_host
        sta ZP_HOST
        lda #>cf_host
        sta ZP_HOST+1
        lda #0                  ; port text -> number (default 6400 when odd)
        sta cf_v
        sta cf_v+1
        ldy #0
_p      lda cf_port,y
        beq _pd
        sec
        sbc #'0'
        cmp #10
        bcs _bp
        sta cf_ch
        lda cf_v                ; v = v*10 + digit
        sta cf_t
        lda cf_v+1
        sta cf_t+1
        asl cf_v
        rol cf_v+1
        asl cf_v
        rol cf_v+1
        asl cf_v
        rol cf_v+1              ; *8
        asl cf_t
        rol cf_t+1              ; *2
        clc
        lda cf_v
        adc cf_t
        sta cf_v
        lda cf_v+1
        adc cf_t+1
        sta cf_v+1
        clc
        lda cf_v
        adc cf_ch
        sta cf_v
        bcc _nx
        inc cf_v+1
_nx     iny
        cpy #5
        bcc _p
_pd     lda cf_v
        ora cf_v+1
        bne _pok
_bp     lda #<6400
        sta cf_v
        lda #>6400
        sta cf_v+1
_pok    lda cf_v
        sta net_port
        lda cf_v+1
        sta net_port+1
        rts
