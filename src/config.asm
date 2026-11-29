; ---------------------------------------------------------------------------
; config.asm - the board's settings (64tass)
;
; Kept in a plain text file, always /FLASH/CONFIG/U64BBSCFG.SEQ, one "KEY=value" line
; per setting, so it can also be edited on a PC:
;     NAME=...  HOST=192.168.1.2  PORT=6400  IDLEWRN=5  IDLEOUT=6  BBSDIR=/FLASH/U64BBS
; (unknown lines, such as an old ID= or THEME=, are ignored)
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
CF_FIELDS = 6

cf_name     .fill 25
cf_host     .fill 41
cf_port     .fill 6
cf_idlew    .fill 4
cf_idleo    .fill 4
cf_dir      .fill 41
cf_buf      .fill 256
cf_key      .fill 9
cf_f        .byte 0
cf_named    .byte 0
cf_a        .word 0
cf_x        .byte 0
cf_st       .byte 0
cf_n        .byte 0
cf_o        .byte 0
cf_max      .byte 0
cf_dig      .byte 0
cf_ch       .byte 0
cf_in       .fill 41
cf_v        .word 0
cf_t        .word 0

fl_lo       .byte <cf_name, <cf_host, <cf_port, <cf_idlew, <cf_idleo, <cf_dir
fl_hi       .byte >cf_name, >cf_host, >cf_port, >cf_idlew, >cf_idleo, >cf_dir
fl_max      .byte 24, 40, 5, 3, 3, 40
dd_lo       .byte <d_name, <d_host, <d_port, <d_idlew, <d_idleo, <d_dir
dd_hi       .byte >d_name, >d_host, >d_port, >d_idlew, >d_idleo, >d_dir
d_name      .text "Ultimate64 BBS", 0
d_host      .text "192.168.1.2", 0
d_port      .text "6400", 0
d_idlew     .text "5", 0
d_idleo     .text "6", 0
d_dir       .text 0                 ; (cfg_defaults fills in the folder the board was found in)
fkeys       .text "NAME", 0, 0, 0, 0
            .text "HOST", 0, 0, 0, 0
            .text "PORT", 0, 0, 0, 0
            .text "IDLEWRN", 0
            .text "IDLEOUT", 0
            .text "BBSDIR", 0, 0
flabel      .text "BBS name", 0
            .text "Relay host", 0
            .text "Relay port", 0
            .text "Idle warning, min", 0
            .text "Idle log off, min", 0
            .text "BBS folder", 0
flab_off    .byte 0, 9, 20, 31, 49, 67
n_cfg       .text "U64BBSCFG.SEQ", 0
n_cfgdir    .text "/FLASH/CONFIG", 0    ; the config file is always /FLASH/CONFIG/U64BBSCFG.SEQ

; X = field -> ZP_PTR = its buffer
cf_fp
        lda fl_lo,x
        sta ZP_PTR
        lda fl_hi,x
        sta ZP_PTR+1
        rts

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
        cpx #CF_FIELDS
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
; again (about 0.5 s apart, up to 20 times); a file that was read but has no NAME is final
cfg_load
        lda #20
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

cfg_load1
        jsr cfg_defaults
        lda #0
        sta cf_named
        sta cf_read
        jsr dos_dir_root
        bcs _no
        lda #DA_READ
        ldx #<n_cfg
        ldy #>n_cfg
        jsr dos_open
        bcs _no
        lda #255
        ldx #0
        jsr dos_read            ; a short read may come with a status: the length decides
        ldx uci_resp_len
        beq _bad                ; nothing read: treat as no file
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
        lda cf_named
        beq _bad2               ; no NAME: the first-run menu still runs
        clc
        rts
_bad2   sec
        rts
_bad    jsr dos_close
_no     jsr cfg_defaults
        sec
        rts

; into /FLASH/CONFIG (made when it is not there yet); C=1 failed
dos_dir_root
        lda #0
        sta sc_cwdok            ; the screen loader no longer knows its folder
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
        cpx #CF_FIELDS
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

; ---- apply: relay host and port ----
cfg_apply
        lda cf_dir              ; the board's folder (empty: keep the one found at start)
        beq _nodir
        ldx #0
_dr     lda cf_dir,x
        sta dos_root,x
        beq _nodir
        inx
        cpx #47
        bcc _dr
        lda #0
        sta dos_root,x
_nodir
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
        lda #<cf_idlew
        ldy #>cf_idlew
        jsr cf_secs
        lda cf_v
        sta idle_warn_s
        lda cf_v+1
        sta idle_warn_s+1
        lda #<cf_idleo
        ldy #>cf_idleo
        jsr cf_secs
        lda cf_v
        sta idle_out_s
        lda cf_v+1
        sta idle_out_s+1
        lda idle_warn_s         ; both set and log off not after the warning (a hand
        ora idle_warn_s+1       ; edited file): log off = warning + 1 minute
        beq _iok
        lda idle_out_s
        ora idle_out_s+1
        beq _iok
        lda idle_warn_s
        cmp idle_out_s
        lda idle_warn_s+1
        sbc idle_out_s+1
        bcc _iok
        clc
        lda idle_warn_s
        adc #60
        sta idle_out_s
        lda idle_warn_s+1
        adc #0
        sta idle_out_s+1
_iok    rts

; cf_secs: A/Y = minutes as digits -> cf_v = seconds (a bad or empty value is 0 = off)
cf_secs sta ZP_STR
        sty ZP_STR+1
        lda #0
        sta cf_v
        sta cf_v+1
        ldy #0
_dg     lda (ZP_STR),y
        beq _dn
        sec
        sbc #'0'
        cmp #10
        bcs _bd
        sta cf_ch
        lda cf_v                ; v = v * 10 + digit
        sta cf_t
        lda cf_v+1
        sta cf_t+1
        asl cf_v
        rol cf_v+1
        asl cf_v
        rol cf_v+1
        asl cf_v
        rol cf_v+1
        asl cf_t
        rol cf_t+1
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
        bcc _nx2
        inc cf_v+1
_nx2    iny
        cpy #3
        bcc _dg
_dn     ldx #6                  ; * 60 = (v * 4 - v) * 16 ... done as v * 64 - v * 4
_m      lda cf_v
        sta cf_t
        lda cf_v+1
        sta cf_t+1
        asl cf_t
        rol cf_t+1
        asl cf_t
        rol cf_t+1              ; t = v * 4
        lda #0
        sta cf_n
        ldx #6
_sh     asl cf_v
        rol cf_v+1
        dex
        bne _sh                 ; v = v * 64
        lda cf_v
        sec
        sbc cf_t
        sta cf_v
        lda cf_v+1
        sbc cf_t+1
        sta cf_v+1
        rts
_bd     lda #0
        sta cf_v
        sta cf_v+1
        rts
