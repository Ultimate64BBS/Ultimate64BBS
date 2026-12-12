; dos.asm - files through the UCI DOS target (target $01), no KERNAL and no IEC bus
;
; The DOS target has its own current folder, so every call here starts from a folder we
; name in full. dos_root is the board's folder (for example /FLASH/U64BBS or /SD/U64BBS):
; the default, or the BBSDIR line of the settings file (config.asm).
;
;   dos_init     dos_root = the default /FLASH/U64BBS (C=0 always)
;   dos_dir      into dos_root or a folder below it (A/Y = name, zero ended, or A=Y=0)
;   dos_mkdir    make the folder A/Y below dos_root
;   dos_open     A = attributes, X/Y = file name (zero ended) in the current folder
;   dos_read     A/X = length (at most 512): the bytes are in uci_resp, uci_resp_len
;   dos_write    dos_dp = the bytes, dos_dn = how many (a command holds about 800)
;   dos_seek     dos_pos (16 bit) = the position in the open file
;   dos_close
; Every call: C=0 done, C=1 failed (dos_rc: the status number, $FF no answer).
; Names are ASCII, upper case.

DA_READ    = $01
DA_WRITE   = $02
DA_RW      = $03
DA_CREATE  = $0A            ; write, and make the file new even if it is there

; dos_root: 48 bytes at $C4AF, see bss.inc
; dos_path: 60 bytes at $C473, see bss.inc
; dos_hdr: 64 bytes at $F962, see bss.inc
; dos_prof: 48 bytes at $FBC0 (bss.inc): the profile folder, a full path ("/SD/PROD"); it is dos_root/LOCAL until the settings name another one
; (dos_setprof). A folder name that starts with PROF (PROF, PROF, ...) is made below it by dos_mkpath, so every path of the board
; (docs/profiles-plan.md, stage 1) goes through the one place.
dos_hl     .byte 0
dos_dn     .word 0
dos_dp     .word 0
dos_rc     .byte 0
dos_tmp    .byte 0
dos_pos    .word 0,0                ; 32 bit (the position dos_seek asks for)
dos_sp     .word 0
dos_auto   .byte 0          ; 1: dos_root was found, 0: the default
dos_to     .byte 0
n_dflt     .text "/FLASH/U64BBS", 0
n_lcl      .text "PROF"

; dos_send: the command in dos_hdr (dos_hl bytes) and dos_dn bytes from dos_dp
dos_send:
        lda uci_timeout
        sta dos_to
        lda #100
        sta uci_timeout
        jsr uci_begin
        ldx #0
_h      lda dos_hdr,x
        sta UCI_CMD
        inx
        cpx dos_hl
        bcc _h
        lda dos_dp
        sta $FD
        lda dos_dp+1
        sta $FE
        ldy #0
_d      lda dos_dn
        ora dos_dn+1
        beq _go
        lda ($FD),y
        sta UCI_CMD
        iny
        bne _nc
        inc $FE
_nc     lda dos_dn
        bne _dl
        dec dos_dn+1
_dl     dec dos_dn
        jmp _d
_go     jsr uci_push
        jsr uci_complete
        bcs _to
        lda uci_status
        sta dos_rc
        jmp _end
_to     lda #$FF
        sta dos_rc
_end    jsr dos_click
        lda dos_to
        sta uci_timeout
        lda dos_rc
        cmp #1                  ; C=1 unless the status was 00
        rts

; dos_click: now and then a short tick from the SID (voice 3, a low noise, a short decay), like a disk drive's head: every fourth DOS call, when
; dos_clkon is '1' (cfg_apply copies the first character of CLICK= into it; the default is on). The paging tune uses voice 1.
dos_click
        lda dos_clkon
        cmp #'1'
        bne _r
        inc dos_clk
        lda dos_clk
        and #3
        bne _r
        lda #$09                ; (the master volume: a little under full; the paging tune sets its own in its first frame)
        sta $D418
        lda #$80                ; gate off, then on again: every tick starts afresh (voice 3)
        sta $D412
        lda #$28                ; a high noise: wide band, no tone
        sta $D40F
        lda #$00                ; no attack, a decay of 6 ms, no sustain: a click
        sta $D413
        lda #0
        sta $D414
        lda #$81                ; noise, gate on
        sta $D412
_r      rts
dos_clk   .byte 0
dos_clkon .byte 0

; dos_str: ZP_STR's zero ended string onto dos_hdr at X; dos_hl = the end, no data
dos_str:
        ldy #0
_l      lda (ZP_STR),y
        beq _e
        sta dos_hdr,x
        inx
        iny
        bne _l
_e      stx dos_hl
        lda #0
        sta dos_dn
        sta dos_dn+1
        rts

; dos_cd: A/Y = the full path
dos_cd:
        sta ZP_STR
        sty ZP_STR+1
        lda #$01
        sta dos_hdr
        lda #$11
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jmp dos_send

dos_mkpath:                     ; A/Y = a folder below dos_root (or both 0) -> dos_path
        sta dos_sp
        sty dos_sp+1
        sta ZP_STR
        sty ZP_STR+1
        ldx #0
        lda dos_sp
        ora dos_sp+1
        beq _r                  ; no folder: dos_root itself
        ldy #3
_lc     lda (ZP_STR),y          ; a folder that starts with PROF is below the profile folder (dos_prof) instead:
        cmp n_lcl,y             ; PROF, PROF/USERS, ... -> <profile>, <profile>/DATA/USERS, ...
        bne _r
        dey
        bpl _lc
        ldy #4
        lda (ZP_STR),y
        beq _pf                 ; just PROF
        cmp #'/'
        bne _r                  ; (PROFILES, a different name)
_pf     ldx #0
_pc     lda dos_prof,x
        beq _pd
        sta dos_path,x
        inx
        bne _pc
_pd     ldy #4                  ; what follows PROF
        lda (ZP_STR),y
        beq _z                  ; nothing: the profile folder itself
        lda ZP_STR              ; step over "PROF/" and carry on as below
        clc
        adc #5
        sta ZP_STR
        bcc _sl
        inc ZP_STR+1
        bne _sl
_r      lda dos_root,x
        beq _s
        sta dos_path,x
        inx
        bne _r
_s      lda dos_sp
        ora dos_sp+1
        beq _z
        lda dos_sp
        sta ZP_STR
        lda dos_sp+1
        sta ZP_STR+1
_sl     lda #'/'
        sta dos_path,x
        inx
        ldy #0
_c      lda (ZP_STR),y
        beq _z
        sta dos_path,x
        inx
        iny
        bne _c
_z      lda #0
        sta dos_path,x
        rts

dos_dir:
        jsr dos_mkpath
        lda #<dos_path
        ldy #>dos_path
        jmp dos_cd

dos_mkdir:
        jsr dos_mkpath
        lda #<dos_path
        sta ZP_STR
        lda #>dos_path
        sta ZP_STR+1
        lda #$01
        sta dos_hdr
        lda #$16
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jmp dos_send

; dos_open: A = attributes, X/Y = the name
dos_open:
        sta dos_tmp
        stx ZP_STR
        sty ZP_STR+1
        lda #$01
        sta dos_hdr
        lda #$02
        sta dos_hdr+1
        lda dos_tmp
        sta dos_hdr+2
        ldx #3
        jsr dos_str
        jmp dos_send

dos_close:
        lda #$01
        sta dos_hdr
        lda #$03
        sta dos_hdr+1
        lda #2
        sta dos_hl
        lda #0
        sta dos_dn
        sta dos_dn+1
        jmp dos_send

dos_read:
        sta dos_hdr+2
        stx dos_hdr+3
        lda #$01
        sta dos_hdr
        lda #$04
        sta dos_hdr+1
        lda #4
        sta dos_hl
        lda #0
        sta dos_dn
        sta dos_dn+1
        jmp dos_send

dos_write:
        lda #$01
        sta dos_hdr
        lda #$05
        sta dos_hdr+1
        lda #0
        sta dos_hdr+2
        sta dos_hdr+3
        lda #4
        sta dos_hl
        jmp dos_send

dos_seek:
        lda #$01
        sta dos_hdr
        lda #$06
        sta dos_hdr+1
        lda dos_pos
        sta dos_hdr+2
        lda dos_pos+1
        sta dos_hdr+3
        lda dos_pos+2
        sta dos_hdr+4
        lda dos_pos+3
        sta dos_hdr+5
        lda #6
        sta dos_hl
        lda #0
        sta dos_dn
        sta dos_dn+1
        jmp dos_send

; dos_init: the board's folder starts as the default (/FLASH/U64BBS); the BBSDIR line of the
; config file changes it (cfg_apply). The IEC drive and the KERNAL are no longer asked.
dos_init:
        lda #0
        sta dos_auto
        ldx #0
_df     lda n_dflt,x
        sta dos_root,x
        beq _dd
        inx
        bne _df
_dd     jsr dos_setprof
        sec                     ; (the default, not found out)
        rts

; dos_setprof: the profile folder is dos_root/LOCAL (until the settings name another one)
dos_setprof:
        ldx #0
_sr     lda dos_root,x
        beq _se
        sta dos_prof,x
        inx
        bne _sr
_se     ldy #0
_sl2    lda n_lcdir,y
        sta dos_prof,x
        beq _sd
        inx
        iny
        bne _sl2
_sd     rts
n_lcdir    .text "/LOCAL", 0

; dos_info: the size of the open file: 4 bytes at uci_resp (then date, time, ...)
dos_info:
        lda #$01
        sta dos_hdr
        lda #$07
        sta dos_hdr+1
        lda #2
        sta dos_hl
        lda #0
        sta dos_dn
        sta dos_dn+1
        jmp dos_send
