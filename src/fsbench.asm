; ---------------------------------------------------------------------------
; fsbench.asm - how fast are the ways to read and write files on the Ultimate?
;
; Run it from any folder of the C64U (nothing else should be running). It prints the
; time of each test in jiffies (1/50 s on PAL, 1/60 s on NTSC):
;
;   K WRITE / K READ   the KERNAL (CHROUT / CHRIN through the SoftIEC drive), 16 KB
;   D WRITE / D READ   the UCI DOS target ($01), 512 byte blocks, 16 KB
;   D SEEK+READ 64     200 x seek to a record and read 64 bytes (a user record)
;   D SEEK+WRITE 64    200 x seek to a record and write 64 bytes
;   S LOAD 16K         the UCI Software IEC target ($05): LOAD_SU + LOAD_EX straight into RAM
;
; The KERNAL has no random access, so changing one record there means writing the whole
; file again: the cost is K WRITE for the file's size.
; It leaves BENCHK.DAT (drive folder) and BENCHD.DAT (SD card, DOS target folder) behind.
; ---------------------------------------------------------------------------
        .enc "none"
CHROUT = $FFD2
SETLFS = $FFBA
SETNAM = $FFBD
OPEN   = $FFC0
CLOSE  = $FFC3
CHKIN  = $FFC6
CKOUT  = $FFC9
CLRCHN = $FFCC
CHRIN  = $FFCF
PRTINT = $BDCD              ; BASIC: print A (high) X (low) as a number
BUF    = $3000              ; 512 bytes of 00..FF, 00..FF
LOADAT = $4000
SIZE_PAGES = 64             ; 64 x 256 = 16 KB

        * = $0801
        .word _n, 10
        .byte $9E
        .text "2061"
        .byte 0
_n      .word 0
        jmp start

RDTIM = $FFDE               ; KERNAL jiffy clock
        .include "uci.asm"

start:
        jsr uci_detect
        bcc _ok
        lda #<s_nouci
        ldy #>s_nouci
        jmp puts
_ok     lda #200
        sta uci_timeout
        ldx #0
_pat    txa
        sta BUF,x
        sta BUF+256,x
        inx
        bne _pat
        lda #<s_title
        ldy #>s_title
        jsr puts

        ; ---- the KERNAL ----
        lda #<s_kw
        ldy #>s_kw
        jsr puts
        jsr t_start
        lda #n_kw_end - n_kw
        ldx #<n_kw
        ldy #>n_kw
        jsr SETNAM
        lda #3
        ldx #8
        ldy #3
        jsr SETLFS
        jsr OPEN
        ldx #3
        jsr CKOUT
        lda #SIZE_PAGES
        sta cnt
_ko     lda #0
        sta ix
_ki     lda ix
        jsr CHROUT
        inc ix
        bne _ki
        dec cnt
        bne _ko
        jsr CLRCHN
        lda #3
        jsr CLOSE
        jsr t_stop
        jsr result

        lda #<s_kr
        ldy #>s_kr
        jsr puts
        jsr t_start
        lda #0
        sta errs
        sta errs+1
        lda #n_kr_end - n_kr
        ldx #<n_kr
        ldy #>n_kr
        jsr SETNAM
        lda #3
        ldx #8
        ldy #3
        jsr SETLFS
        jsr OPEN
        ldx #3
        jsr CHKIN
        lda #SIZE_PAGES
        sta cnt
_ro     lda #0
        sta ix
_ri     jsr CHRIN
        cmp ix
        beq _rg
        inc errs
_rg     inc ix
        bne _ri
        dec cnt
        bne _ro
        jsr CLRCHN
        lda #3
        jsr CLOSE
        jsr t_stop
        jsr result
        jsr errline

        ; ---- the UCI DOS target ----
        jsr u_cd
        jsr showstat
        lda #<s_dw
        ldy #>s_dw
        jsr puts
        jsr t_start
        lda #$0A                ; write, create always
        jsr u_open
        jsr showstat
        lda #SIZE_PAGES / 2
        sta cnt
_dw     jsr u_write512
        dec cnt
        bne _dw
        jsr u_close
        jsr t_stop
        jsr result
        jsr stline

        lda #<s_dr
        ldy #>s_dr
        jsr puts
        lda #0
        sta errs
        sta errs+1
        jsr t_start
        lda #$01
        jsr u_open
        lda #0
        sta blk
_dr     lda #<512
        ldx #>512
        jsr u_read
        bcs _de
        lda uci_resp_len+1
        cmp #2
        bne _de
        lda uci_resp+1          ; the pattern: byte i of the file is i & 255
        cmp #1
        bne _de
        lda uci_resp+300
        cmp #44
        beq _dk
_de     inc errs
_dk     inc blk
        lda blk
        cmp #SIZE_PAGES / 2
        bcc _dr
        jsr u_close
        jsr t_stop
        jsr result
        jsr errline

        lda #<s_ds
        ldy #>s_ds
        jsr puts
        lda #0
        sta errs
        sta errs+1
        lda #$03                ; read and write the file that is there
        jsr u_open
        jsr t_start
        lda #0
        sta pos
        sta pos+1
        lda #200
        sta cnt
_sr     jsr u_seek
        lda #64
        ldx #0
        jsr u_read
        bcs _se
        lda uci_resp_len
        cmp #64
        beq _sk
_se     inc errs
_sk     lda pos
        clc
        adc #64
        sta pos
        bcc _sn
        inc pos+1
_sn     dec cnt
        bne _sr
        jsr t_stop
        jsr result
        jsr errline

        lda #<s_dsw
        ldy #>s_dsw
        jsr puts
        jsr t_start
        lda #0
        sta pos
        sta pos+1
        lda #200
        sta cnt
_sw     jsr u_seek
        jsr u_write64
        lda pos
        clc
        adc #64
        sta pos
        bcc _sx
        inc pos+1
_sx     dec cnt
        bne _sw
        jsr t_stop
        jsr u_close
        jsr result
        jsr stline

        ; ---- the UCI Software IEC target: where is this drive's folder? ----
        lda #<n_f1
        ldy #>n_f1
        ldx #n_f1_end - n_f1
        jsr fatname
        lda #<n_f2
        ldy #>n_f2
        ldx #n_f2_end - n_f2
        jsr fatname
        lda #<n_f3
        ldy #>n_f3
        ldx #n_f3_end - n_f3
        jsr fatname
        lda #<s_done
        ldy #>s_done
        jmp puts

; fatname: GET_FATNAME for the IEC name at A/Y (X = its length): prints name, status, answer
fatname:
        sta $FD
        sty $FE
        stx fl
        ldy #0
_p      lda ($FD),y
        jsr CHROUT
        iny
        cpy fl
        bcc _p
        lda #':'
        jsr CHROUT
        lda #13
        jsr CHROUT
        jsr uci_begin
        lda #$05
        sta UCI_CMD
        lda #$22
        sta UCI_CMD
        lda #$02
        sta UCI_CMD
        ldy #0
_c      lda ($FD),y
        sta UCI_CMD
        iny
        cpy fl
        bcc _c
        jsr uci_push
        jsr uci_complete
        lda #'>'
        jsr CHROUT
        ldx #0
_r      cpx uci_resp_len
        bcs _rd
        lda uci_resp,x
        beq _rd
        stx ix
        cmp #$61                ; lower case shows as upper case
        bcc _o
        cmp #$7B
        bcs _o
        and #$DF
_o      jsr CHROUT
        ldx ix
        inx
        bne _r
_rd     lda #13
        jsr CHROUT
        lda #'<'
        jsr CHROUT
        ldx #0
_s      cpx uci_stat_len
        bcs _e
        lda uci_stat,x
        stx ix
        jsr CHROUT
        ldx ix
        inx
        bne _s
_e      lda #13
        jmp CHROUT

; ---- time ----
t_start:
        jsr RDTIM
        sta t0
        stx t0+1
        rts

t_stop:
        jsr RDTIM
        sec
        sbc t0
        sta tj
        txa
        sbc t0+1
        sta tj+1
        rts

; result: the time as "nnn J" and a new line
result:
        lda tj+1
        ldx tj
        jsr PRTINT
        lda #<s_j
        ldy #>s_j
        jmp puts

errline:
        lda #<s_er
        ldy #>s_er
        jsr puts
        lda errs+1
        ldx errs
        jsr PRTINT
        lda #13
        jmp CHROUT

stline:
        lda #<s_st
        ldy #>s_st
        jsr puts
        lda uci_status
        jsr phex
        lda #13
        jmp CHROUT

; showstat: the status text of the last command
showstat:
        lda #' '
        jsr CHROUT
        lda #'<'
        jsr CHROUT
        ldx #0
_s      cpx uci_stat_len
        bcs _e
        lda uci_stat,x
        stx ix
        jsr CHROUT
        ldx ix
        inx
        bne _s
_e      lda #'>'
        jsr CHROUT
        lda #13
        jmp CHROUT

phex:   pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr _nib
        pla
        and #$0F
_nib    cmp #10
        bcc _d
        adc #6
_d      adc #'0'
        jmp CHROUT

puts:   sta $FD
        sty $FE
        ldy #0
_l      lda ($FD),y
        beq _e
        jsr CHROUT
        iny
        bne _l
_e      rts

; ---- the DOS target ----
; u_send: header in uhdr (uhl bytes), then udn bytes from BUF; C=1 if no answer
u_send:
        jsr uci_begin
        ldx #0
_h      lda uhdr,x
        sta UCI_CMD
        inx
        cpx uhl
        bcc _h
        lda #<BUF
        sta $FD
        lda #>BUF
        sta $FE
        ldy #0
_d      lda udn
        ora udn+1
        beq _go
        lda ($FD),y
        sta UCI_CMD
        iny
        bne _nc
        inc $FE
_nc     lda udn
        bne _dl
        dec udn+1
_dl     dec udn
        jmp _d
_go     jsr uci_push
        jmp uci_complete

; u_open: A = attribute, the name BENCHD.DAT
u_open:
        sta uhdr+2
        lda #$01
        sta uhdr
        lda #$02
        sta uhdr+1
        ldx #0
_n      lda n_dd,x
        sta uhdr+3,x
        inx
        cpx #n_dd_end - n_dd
        bcc _n
        txa
        clc
        adc #3
        sta uhl
        lda #0
        sta udn
        sta udn+1
        jsr u_send
        jmp keep

; u_cd: the DOS target into /SD/U64BBS
u_cd:
        lda #$01
        sta uhdr
        lda #$11
        sta uhdr+1
        ldx #0
_n      lda n_cd,x
        sta uhdr+2,x
        inx
        cpx #n_cd_end - n_cd
        bcc _n
        txa
        clc
        adc #2
        sta uhl
        lda #0
        sta udn
        sta udn+1
        jmp u_send

u_close:
        lda #$01
        sta uhdr
        lda #$03
        sta uhdr+1
        lda #2
        sta uhl
        lda #0
        sta udn
        sta udn+1
        jsr u_send
        jmp keep

; u_read: A/X = length (lo/hi)
u_read:
        sta uhdr+2
        stx uhdr+3
        lda #$01
        sta uhdr
        lda #$04
        sta uhdr+1
        lda #4
        sta uhl
        lda #0
        sta udn
        sta udn+1
        jmp u_send

u_write512:
        lda #<512
        ldx #>512
        bne u_wr
u_write64:
        lda #64
        ldx #0
u_wr:   sta udn
        stx udn+1
        lda #$01
        sta uhdr
        lda #$05
        sta uhdr+1
        lda #0
        sta uhdr+2
        sta uhdr+3
        lda #4
        sta uhl
        jsr u_send
        jmp keep

; u_seek: to pos
u_seek:
        lda #$01
        sta uhdr
        lda #$06
        sta uhdr+1
        lda pos
        sta uhdr+2
        lda pos+1
        sta uhdr+3
        lda #0
        sta uhdr+4
        sta uhdr+5
        lda #6
        sta uhl
        lda #0
        sta udn
        sta udn+1
        jsr u_send
        jmp keep

keep:   php                     ; remember a status that is not 00 for the report
        lda uci_status
        beq _z
        sta lastbad
_z      plp
        rts

; ---- data ----
t0      .word 0
tj      .word 0
cnt     .byte 0
ix      .byte 0
blk     .byte 0
pos     .word 0
errs    .word 0
st1     .byte 0
lastbad .byte 0
uhl     .byte 0
udn     .word 0
uhdr    .fill 40

n_kw    .text "@0:BENCHK.DAT,S,W"
n_kw_end
n_kr    .text "BENCHK.DAT"
n_kr_end
n_cd    .text "/SD/U64BBS"
n_cd_end
n_dd    .text "BENCHD.DAT"
n_dd_end
n_f1    .text "BBS.CFG"
n_f1_end
n_f2    .text "SYSTEXT"
n_f2_end
n_f3    .text "NOSUCH.FILE"
n_f3_end
fl      .byte 0

s_title .text 13, "FILE SPEED TEST, 16 KB", 13, 13, 0
s_kw    .text "K WRITE        ", 0
s_kr    .text "K READ         ", 0
s_dw    .text "D WRITE        ", 0
s_dr    .text "D READ         ", 0
s_ds    .text "D SEEK+READ 64 ", 0
s_dsw   .text "D SEEK+WRITE 64", 0
s_sl    .text "S LOAD 16K     ", 0
s_j     .text " J", 13, 0
s_er    .text "   ERRORS ", 0
s_st    .text "   STATUS ", 0
s_at    .text "  DATA ", 0
s_nouci .text "NO ULTIMATE COMMAND INTERFACE", 13, 0
s_done  .text 13, "DONE", 13, 0
