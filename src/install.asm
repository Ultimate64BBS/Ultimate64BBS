; ---------------------------------------------------------------------------
; install.asm - Ultimate64 BBS installer (64tass)
;
; Runs from the U64BBS.d81 disk image (LOAD"INSTALL",8 then RUN). The board's files are on
; the disk in packs (PACK1, PACK2, ... made by scripts/mkpak.py): each pack is LOADed whole
; in one go, then its LZ4 compressed files are unpacked in memory and written, through the
; Ultimate's DOS target, into a real folder on flash or the SD card, folders and all.
; The folder is asked for (Enter keeps /FLASH/U64BBS) and must exist (or be made).
; The board makes SYSDATA and LOG itself; its settings file lives in /FLASH/CONFIG.
; ---------------------------------------------------------------------------
        .enc "none"
CHROUT = $FFD2
CHRIN  = $FFCF
GETIN  = $FFE4
SETLFS = $FFBA
SETNAM = $FFBD
OPEN   = $FFC0
CLOSE  = $FFC3
LOAD   = $FFD5
CHKIN  = $FFC6
CLRCHN = $FFCC
READST = $FFB7
ZP_STR = $F9
EP     = $F7                    ; the table entry being copied

        * = $0801
        .word _n, 10
        .byte $9E
        .text "2061"
        .byte 0
_n      .word 0
        jmp start
RDTIM = $FFDE               ; KERNAL jiffy clock
        .include "uci.asm"
        .include "dos.asm"
        .include "lz4.asm"
sc_cwdok .byte 0                ; (dos.asm shares this with the board's screen loader)
scr_root rts

RAW     = $1800                 ; a file is unpacked here (to $7FEF at most)
PACKAT  = $8000                 ; a pack is loaded here (to $CCFF at most: the buffers are at $CD00, I/O at $D000)
devno   .byte 8
nfail   .byte 0
npk     .byte 0                 ; packs loaded
pkn     .byte 0                 ; the pack being loaded (1, 2, ...)
pklen   .byte 0
pkname  .fill 8
pe      .word 0                 ; the end of the packed data of the file being unpacked
rawlen  .word 0
chunk   .word 0
cmplen  .word 0
rem     .word 0
lnx     .byte 0
cl      .byte 0
xi      .byte 0
yo      .byte 0
skip    .byte 0
tmpx    .byte 0
ddir    .fill 40
dname   .fill 24
line    .fill 48

print:  sta ZP_STR
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _e
        jsr CHROUT
        iny
        bne _l
_e      rts

cpstr   .macro                  ; the zero ended string at (EP) into \1, EP moves past it
        ldx #0
_l      ldy #0
        lda (EP),y
        inc EP
        bne _s
        inc EP+1
_s      sta \1,x
        inx
        cmp #0
        bne _l
        .endm

; the folder: type it (a full line is read from the screen), Enter alone keeps the default
ask:    lda #<s_ask
        ldy #>s_ask
        jsr print
        lda #13
        jsr CHROUT
        lda #0
        sta lnx
_g      jsr CHRIN
        cmp #13
        beq _got0
        ldx lnx
        cpx #44
        bcs _g
        sta line,x
        inc lnx
        jmp _g
_got0   ldx lnx
_got    stx lnx
        lda #13
        jsr CHROUT
        ldx lnx
_tr     cpx #0                  ; trailing spaces off
        beq _end
        lda line-1,x
        cmp #' '
        bne _end
        dex
        bne _tr
_end    lda #0
        sta line,x
        cpx #0
        bne _chk
        ldx #0                  ; nothing typed: the default
_d      lda s_def,x
        sta line,x
        inx
        cmp #0
        bne _d
        clc
        rts
_chk    lda line
        cmp #'/'
        beq _ok
        lda #<s_slash
        ldy #>s_slash
        jsr print
        sec
        rts
_ok     clc
        rts

start:  lda $BA                 ; the drive this was loaded from
        sta devno
        lda #0                  ; black screen and border
        sta $D020
        sta $D021
        lda #$93
        jsr CHROUT
        lda #<s_title
        ldy #>s_title
        jsr print
        jsr uci_detect
        bcc _u
        lda #<s_nouci
        ldy #>s_nouci
        jsr print
        jmp finish
_u      lda #200
        sta uci_timeout
_ag     jsr ask
        bcs _ag
        ldx #0                  ; dos_root = the folder
_r      lda line,x
        sta dos_root,x
        beq _rd
        inx
        bne _r
_rd     lda #0                  ; does the folder exist? (nothing is copied before it does)
        tay
        jsr dos_dir
        bcc _have
        lda #<s_nf
        ldy #>s_nf
        jsr print
_yn     jsr GETIN
        beq _yn
        cmp #'N'
        bne _y1
        lda #13
        jsr CHROUT
        jmp _ag
_y1     cmp #'Y'
        bne _yn
        lda #13
        jsr CHROUT
        lda #0
        tay
        jsr dos_mkdir
        lda #0
        tay
        jsr dos_dir
        bcc _have
        lda #<s_nomk
        ldy #>s_nomk
        jsr print
        jmp _ag
_have   lda #<s_mk
        ldy #>s_mk
        jsr print
        lda #0
        sta nfail

        lda #0
        sta nfail
        sta npk
        lda #1
        sta pkn

nextpack:
        lda #'P'                ; PACKn
        sta pkname
        lda #'A'
        sta pkname+1
        lda #'C'
        sta pkname+2
        lda #'K'
        sta pkname+3
        ldx #4
        lda pkn
        cmp #10
        bcc _one
        ldy #0                  ; two digits
        sec
_t      sbc #10
        iny
        cmp #10
        bcs _t
        pha
        tya
        clc
        adc #'0'
        sta pkname,x
        inx
        pla
_one    clc
        adc #'0'
        sta pkname,x
        inx
        stx pklen
        lda #1
        ldx devno
        ldy #1                  ; load where the file says
        jsr SETLFS
        lda pklen
        ldx #<pkname
        ldy #>pkname
        jsr SETNAM
        lda #0
        jsr LOAD
        bcc _loaded
        jmp alldone
_loaded inc npk
        lda #$36                ; BASIC ROM out: the pack runs up into $A000-$BFFF
        sta 1
        lda #<PACKAT
        sta EP
        lda #>PACKAT
        sta EP+1
_rec    ldy #0
        lda (EP),y
        bne _more
        inc pkn
        jmp nextpack
_more   inc EP
        bne _e1
        inc EP+1
_e1     #cpstr ddir
        #cpstr dname
        ldy #0
        lda (EP),y
        sta rawlen
        iny
        lda (EP),y
        sta rawlen+1
        iny
        lda (EP),y
        sta cmplen
        iny
        lda (EP),y
        sta cmplen+1
        clc                     ; the data starts after these 4 bytes
        lda EP
        adc #4
        sta EP
        bcc _e2
        inc EP+1
_e2     clc
        lda EP
        adc cmplen
        sta pe
        lda EP+1
        adc cmplen+1
        sta pe+1
        lda #<dname
        ldy #>dname
        jsr print
        lda #' '
        jsr CHROUT
        jsr unpack
        bcc _okf
        inc nfail
        lda #<s_fail
        ldy #>s_fail
        jsr print
        jmp _next
_okf    lda #<s_ok
        ldy #>s_ok
        jsr print
_next   lda pe                  ; on to the next record
        sta EP
        lda pe+1
        sta EP+1
        jmp _rec

alldone:
        lda #$37                ; BASIC ROM back
        sta 1
        lda #13
        jsr CHROUT
        lda npk
        bne _some
        lda #<s_nopk
        ldy #>s_nopk
        jsr print
        jmp finish
_some   lda nfail
        bne _bad
        jsr cfgupd
        lda #<s_done
        ldy #>s_done
        jsr print
        lda #<line
        ldy #>line
        jsr print
        lda #13
        jsr CHROUT
        lda #<s_run
        ldy #>s_run
        jsr print
        jmp finish
_bad    lda #<s_some
        ldy #>s_some
        jsr print
finish: lda #<s_key
        ldy #>s_key
        jsr print
_w      jsr GETIN
        beq _w
        lda #14                 ; the usual colours back
        sta $D020
        lda #6
        sta $D021
        lda #$9A
        jsr CHROUT
        rts

; cfgupd: the settings file (/FLASH/CONFIG/U64BBSCFG.SEQ), when there is one, names the folder
; the board runs from (BBSDIR=): point it at the folder just installed into.
cfgupd: lda #<n_cfgdir
        ldy #>n_cfgdir
        jsr dos_cd
        bcc _in
        lda #<n_cfgdir          ; /FLASH/CONFIG is not there: make it, then go in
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
        bcs _bad
        lda #<n_cfgdir
        ldy #>n_cfgdir
        jsr dos_cd
        bcs _bad
_in     lda #0
        sta cl                  ; no file yet: start from an empty one
        lda #DA_READ
        ldx #<n_cfgf
        ldy #>n_cfgf
        jsr dos_open
        bcs _new
        lda #200
        ldx #0
        jsr dos_read
        lda uci_resp_len
        sta cl
        jsr dos_close
_new    lda cl
        cmp #200                ; more than this is not rewritten here
        bcc _fit
        lda #<s_cfbig
        ldy #>s_cfbig
        jmp print
_fit    ldx #0
_cp     cpx cl
        bcs _cd
        lda uci_resp,x
        sta cbuf,x
        inx
        bne _cp
_cd     lda #0
        sta cbuf,x
        sta xi
        sta yo
        sta skip
_ln     ldx xi                  ; a line: BBSDIR= is left out, the others are kept
        lda cbuf,x
        beq _app
        ldy #0
_m      lda cbuf,x
        jsr _uc
        cmp n_bbsdir,y
        bne _keep
        inx
        iny
        cpy #7
        bcc _m
        lda #1
        .byte $2C               ; (skips the next lda)
_keep   lda #0
        sta skip
_cl     ldx xi
        lda cbuf,x
        beq _app
        inc xi
        ldy skip
        bne _ck
        ldy yo
        sta obuf,y
        inc yo
_ck     cmp #10
        bne _cl
        jmp _ln
_app    ldy yo
        beq _add
        lda obuf-1,y            ; the last line needs its line end
        cmp #10
        beq _add
        lda #13
        sta obuf,y
        iny
        lda #10
        sta obuf,y
        iny
_add    ldx #0
_b      lda n_bbsdir,x
        sta obuf,y
        iny
        inx
        cpx #7
        bcc _b
        ldx #0
_f      lda line,x
        beq _fe
        sta obuf,y
        iny
        inx
        bne _f
_fe     lda #13
        sta obuf,y
        iny
        lda #10
        sta obuf,y
        iny
        sty yo
        lda #DA_CREATE
        ldx #<n_cfgf
        ldy #>n_cfgf
        jsr dos_open
        bcs _bad
        lda #<obuf
        sta dos_dp
        lda #>obuf
        sta dos_dp+1
        lda yo
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        php
        jsr dos_close
        plp
        bcs _bad
        lda #<s_cfok
        ldy #>s_cfok
        jmp print
_bad    lda #<s_cfbad
        ldy #>s_cfbad
        jmp print
_no     rts
_uc     cmp #'a'                ; upper case
        bcc _ur
        cmp #'z'+1
        bcs _ur
        and #$DF
_ur     rts

; make the folders of ddir (each level), then unpack the file and write it. C=1 failed
unpack:
        lda EP                  ; unpack from EP up to pe into RAW
        sta lz4_src
        lda EP+1
        sta lz4_src+1
        lda pe
        sta lz4_end
        lda pe+1
        sta lz4_end+1
        lda #<RAW
        sta lz4_dst
        lda #>RAW
        sta lz4_dst+1
        jsr lz4
        ldx #0
        lda ddir
        beq _mk
_lv     lda ddir,x
        beq _last
        cmp #'/'
        bne _nx
        lda #0                  ; a level: make the folder up to here
        sta ddir,x
        stx tmpx
        lda #<ddir
        ldy #>ddir
        jsr dos_mkdir
        ldx tmpx
        lda #'/'
        sta ddir,x
_nx     inx
        bne _lv
_last   lda #<ddir
        ldy #>ddir
        jsr dos_mkdir
_mk     lda ddir                ; into the folder (none: the board's own)
        beq _root
        lda #<ddir
        ldy #>ddir
        jmp _cd
_root   lda #0
        tay
_cd     jsr dos_dir
        bcs _fail
        lda #DA_CREATE
        ldx #<dname
        ldy #>dname
        jsr dos_open
        bcs _fail
        lda rawlen
        sta rem
        lda rawlen+1
        sta rem+1
        lda #<RAW
        sta dos_dp
        lda #>RAW
        sta dos_dp+1
_wr     lda rem
        ora rem+1
        beq _done
        lda rem+1               ; 384 bytes at a time (the UCI moves 512 bytes at most per
        cmp #2                  ; command, and the command's own bytes count)
        bcs _big
        cmp #1
        bcc _small
        lda rem
        cmp #$80
        bcs _big
_small  lda rem
        sta dos_dn
        lda rem+1
        sta dos_dn+1
        jmp _go
_big    lda #$80
        sta dos_dn
        lda #1
        sta dos_dn+1
_go     lda dos_dn              ; dos_send counts dos_dn down to 0: keep the size
        sta chunk
        lda dos_dn+1
        sta chunk+1
        jsr dos_write
        bcs _fail
        clc
        lda dos_dp              ; the next bytes
        adc chunk
        sta dos_dp
        lda dos_dp+1
        adc chunk+1
        sta dos_dp+1
        sec
        lda rem
        sbc chunk
        sta rem
        lda rem+1
        sbc chunk+1
        sta rem+1
        jmp _wr
_done   jsr dos_close
        clc
        rts
_fail   jsr dos_close
        sec
        rts

s_title .text 147, $9E, "ULTIMATE64 BBS INSTALLER", 13, 13, $9B, 0
s_ask   .text "INSTALL INTO WHICH FOLDER?", 13, "(ENTER = /FLASH/U64BBS)", 0
s_def   .text "/FLASH/U64BBS", 0
s_slash .text "THE FOLDER MUST START WITH /", 13, 0
s_nouci .text "NO ULTIMATE COMMAND INTERFACE.", 13, 0
s_mk    .text 13, "COPYING...", 13, 0
s_nf    .text "THAT FOLDER IS NOT THERE.", 13, "CREATE IT? (Y/N)", 0
s_nomk  .text "COULD NOT CREATE IT.", 13, 13, 0
s_ok    .text "OK", 13, 0
s_fail  .text "FAILED", 13, 0
s_done  .text "INSTALLED IN ", 0
s_run   .text "RUN U64BBS.PRG FROM THERE.", 13, 0
s_some  .text "SOME FILES FAILED.", 13, 0
s_cfok  .text "SETTINGS NOW POINT HERE.", 13, 0
s_cfbad .text "COULD NOT UPDATE THE SETTINGS.", 13, 0
s_cfbig .text "SETTINGS FILE NOT UPDATED (TOO BIG).", 13, 0
n_cfgdir .text "/FLASH/CONFIG", 0
n_cfgf  .text "U64BBSCFG.SEQ", 0
n_bbsdir .text "BBSDIR="
s_nopk  .text "NO PACK FILES ON THE DISK.", 13, 0
s_key   .text 13, "PRESS A KEY", 0

        .virtual $CD00          ; buffers, not part of the program (packs end below $CD00)
cbuf    .fill 210
obuf    .fill 300
        .endv
        .cerror * > RAW, "the installer reaches into the unpack area"
