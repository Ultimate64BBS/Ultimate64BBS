; ---------------------------------------------------------------------------
; probe.asm - design probes for the C64 Ultimate (run it from BASIC, nothing else running)
;
;   1. REU overlay swap: time of 200 REU->RAM fetches of 2, 4 and 8 KB
;   2. Two files open at once on the UCI DOS target: does the second open fail, or replace the first?
;   3. Cost of file access, in jiffies: 100 x (open, read 64, close), 100 x (seek, read 64) on an
;      open file, and 50 x read 512
; Leaves PRB1.DAT and PRB2.DAT in the board folder (default /FLASH/U64BBS, which must exist).
; ---------------------------------------------------------------------------
        .enc "none"
CHROUT  = $FFD2
PRTINT  = $BDCD             ; BASIC: print A (high) X (low) as a number
RDTIM   = $FFDE
ZP_STR  = $F9
OVL     = $A000             ; where the overlay is fetched to (RAM above the program)

REU_STAT = $DF00
REU_CMD  = $DF01
REU_C64  = $DF02
REU_ADDR = $DF04
REU_LEN  = $DF07
REU_IRQ  = $DF09
REU_CTRL = $DF0A

        * = $0801
        .word _n, 10
        .byte $9E
        .text "2061"
        .byte 0
_n      .word 0
        jmp start

        .include "uci.asm"
dos_path = $C473            ; the buffers dos.asm uses (the board has them in bss.inc)
dos_root = $C4AF
dos_hdr  = $F962
dos_prof = $FBC0            ; (dos_setprof fills it: the profile folder)
cf_click .byte 0,0              ; (dos.asm ticks only when this is "1")
        .include "dos.asm"

t0      .word 0
tj      .word 0
cnt     .byte 0
cnt2    .byte 0
ovl_len .word 0
pos     .word 0
errs    .byte 0

start:
        lda #<s_title
        ldy #>s_title
        jsr puts
        jsr uci_detect
        bcc _ok
        lda #<s_nouci
        ldy #>s_nouci
        jmp puts
_ok     lda #200
        sta uci_timeout

        ; ---- 1. REU swap time ----
        lda #<s_reu
        ldy #>s_reu
        jsr puts
        lda #$A5                ; do the registers answer?
        sta REU_ADDR+1
        lda REU_ADDR+1
        cmp #$A5
        beq _reu
        lda #<s_noreu
        ldy #>s_noreu
        jsr puts
        jmp files
_reu    lda #<2048
        ldx #>2048
        jsr reutime
        lda #<4096
        ldx #>4096
        jsr reutime
        lda #<8192
        ldx #>8192
        jsr reutime

files:
        ; ---- 2. two files open at once ----
        lda #<s_two
        ldy #>s_two
        jsr puts
        jsr dos_init
        lda #0
        tay
        jsr dos_dir
        lda #<s_mk
        ldy #>s_mk
        jsr puts
        lda #'A'
        ldx #<512               ; PRB1.DAT: 512 x 'A'
        ldy #>512
        jsr mkfile1
        lda #'B'
        ldx #64                 ; PRB2.DAT: 64 x 'B'
        ldy #0
        jsr mkfile2
        lda #13
        jsr CHROUT

        lda #<s_ctl
        ldy #>s_ctl
        jsr puts
        lda #DA_READ
        ldx #<n_p1
        ldy #>n_p1
        jsr dos_open
        jsr showrc
        lda #1
        ldx #0
        jsr dos_read
        php
        lda uci_resp
        plp
        pha
        jsr showrc
        lda #<s_byte
        ldy #>s_byte
        jsr puts
        pla
        jsr CHROUT
        lda #13
        jsr CHROUT
        jsr dos_close
        lda #13
        jsr CHROUT

        lda #<s_o1
        ldy #>s_o1
        jsr puts
        lda #DA_READ
        ldx #<n_p1
        ldy #>n_p1
        jsr dos_open
        jsr showrc
        lda #<s_o2
        ldy #>s_o2
        jsr puts
        lda #DA_READ
        ldx #<n_p2
        ldy #>n_p2
        jsr dos_open
        jsr showrc
        lda #<s_rd
        ldy #>s_rd
        jsr puts
        lda #1
        ldx #0
        jsr dos_read
        php
        lda uci_resp
        plp
        pha
        jsr showrc
        lda #<s_byte
        ldy #>s_byte
        jsr puts
        pla
        jsr CHROUT              ; A: the first file is still the open one, B: the second replaced it
        lda #13
        jsr CHROUT
        lda #<s_c1
        ldy #>s_c1
        jsr puts
        jsr dos_close
        jsr showrc
        lda #<s_c2
        ldy #>s_c2
        jsr puts
        jsr dos_close
        jsr showrc

        ; ---- 3. file access cost ----
        lda #<s_oc
        ldy #>s_oc
        jsr puts
        lda #100
        sta cnt
        jsr t_start
        lda #0
        sta errs
_oc     lda #DA_READ
        ldx #<n_p1
        ldy #>n_p1
        jsr dos_open
        bcc _o1
        inc errs
_o1     lda #64
        ldx #0
        jsr dos_read            ; (a read leaves no status number: judge it by its length)
        lda uci_resp_len
        cmp #64
        beq _o3
        inc errs
_o3     jsr dos_close
        bcc _o4
        inc errs
_o4     dec cnt
        bne _oc
        jsr t_stop
        jsr result
        jsr errline

        lda #<s_sr
        ldy #>s_sr
        jsr puts
        lda #DA_READ
        ldx #<n_p1
        ldy #>n_p1
        jsr dos_open
        lda #100
        sta cnt
        lda #0
        sta dos_pos
        sta dos_pos+1
        sta errs
        jsr t_start
_sr     jsr dos_seek
        bcc _s1
        inc errs
_s1     lda #64
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #64
        beq _s3
        inc errs
_s3
        lda dos_pos             ; next record, back to 0 after 512 bytes
        clc
        adc #64
        sta dos_pos
        bcc _sn
        inc dos_pos+1
_sn     lda dos_pos+1
        cmp #2
        bcc _sd
        lda #0
        sta dos_pos
        sta dos_pos+1
_sd     dec cnt
        bne _sr
        jsr t_stop
        jsr result
        jsr errline

        lda #<s_b5
        ldy #>s_b5
        jsr puts
        lda #50
        sta cnt
        jsr t_start
        lda #0
        sta errs
_b5     lda #0
        sta dos_pos
        sta dos_pos+1
        jsr dos_seek
        bcc _b6
        inc errs
_b6     lda #<512
        ldx #>512
        jsr dos_read
        lda uci_resp_len+1
        cmp #2
        beq _b8
        inc errs
_b8
        dec cnt
        bne _b5
        jsr t_stop
        jsr dos_close
        jsr result
        jsr errline

        lda #<s_done
        ldy #>s_done
        jmp puts

; ---------------------------------------------------------------------------
; reutime: A/X = length. 200 fetches of that many bytes from the REU into OVL; prints jiffies.
reutime:
        sta ovl_len
        stx ovl_len+1
        jsr PRTLEN
        lda #200
        sta cnt
        jsr t_start
_f      lda #<OVL
        sta REU_C64
        lda #>OVL
        sta REU_C64+1
        lda #0
        sta REU_ADDR
        sta REU_ADDR+1
        sta REU_ADDR+2          ; bank 0
        lda ovl_len
        sta REU_LEN
        lda ovl_len+1
        sta REU_LEN+1
        lda #0
        sta REU_IRQ
        sta REU_CTRL
        lda #$91                ; fetch, run now
        sta REU_CMD
        dec cnt
        bne _f
        jsr t_stop
        jmp result

PRTLEN: lda ovl_len+1
        ldx ovl_len
        jsr PRTINT
        lda #<s_bytes
        ldy #>s_bytes
        jmp puts

; mkfile1 / mkfile2: create PRB1.DAT / PRB2.DAT of Y/X bytes (<= 512) filled with A
mkfile1:
        sta fillch
        stx fillln
        sty fillln+1
        lda #<n_p1
        sta fnm
        lda #>n_p1
        sta fnm+1
        jmp mkfile
mkfile2:
        sta fillch
        stx fillln
        sty fillln+1
        lda #<n_p2
        sta fnm
        lda #>n_p2
        sta fnm+1
mkfile: lda #DA_CREATE
        ldx fnm
        ldy fnm+1
        jsr dos_open
        php
        lda #'.'
        jsr CHROUT
        plp
        bcs _x
        ldx #0                  ; fill BUFP with the character
        lda fillch
_f      sta bufp,x
        sta bufp+256,x
        inx
        bne _f
        lda #<bufp
        sta dos_dp
        lda #>bufp
        sta dos_dp+1
        lda fillln
        sta dos_dn
        lda fillln+1
        sta dos_dn+1
        jsr dos_write
        jsr dos_close
_x      rts

; showrc: prints "ok" or "FAIL rc=xx" and a new line (C from the call)
showrc: bcs _bad
        lda #<s_ok
        ldy #>s_ok
        jsr puts
        lda #13
        jmp CHROUT
_bad    lda #<s_fail
        ldy #>s_fail
        jsr puts
        lda dos_rc
        jsr phex
        lda #13
        jmp CHROUT

t_start:
        jsr RDTIM
        sta t0
        stx t0+1
        rts
t_stop: jsr RDTIM
        sec
        sbc t0
        sta tj
        txa
        sbc t0+1
        sta tj+1
        rts
result: lda tj+1
        ldx tj
        jsr PRTINT
        lda #<s_j
        ldy #>s_j
        jmp puts

errline:
        lda #<s_er
        ldy #>s_er
        jsr puts
        lda #0
        ldx errs
        jsr PRTINT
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

fillch  .byte 0
fillln  .word 0
fnm     .word 0

n_p1    .text "PRB1.DAT", 0
n_p2    .text "PRB2.DAT", 0
s_title .byte 147
        .text "PROBE", 13, 0
s_nouci .text "NO UCI", 13, 0
s_reu   .text "REU FETCH, 200 TIMES", 13, 0
s_noreu .text "NO REU", 13, 0
s_bytes .text " BYTES: ", 0
s_two   .text "TWO FILES OPEN", 13, 0
s_ctl   .text "CONTROL: ONE FILE", 13, 0
s_er    .text " ERRORS=", 0
s_mk    .text "MAKE ", 0
s_o1    .text "OPEN 1: ", 0
s_o2    .text "OPEN 2: ", 0
s_rd    .text "READ 1: ", 0
s_byte  .text "FIRST BYTE: ", 0
s_c1    .text "CLOSE: ", 0
s_c2    .text "CLOSE AGAIN: ", 0
s_oc    .text "100 OPEN+READ64+CLOSE: ", 0
s_sr    .text "100 SEEK+READ64: ", 0
s_b5    .text "50 SEEK+READ512: ", 0
s_ok    .text "OK", 0
s_fail  .text "FAIL RC=", 0
s_j     .text " J", 13, 0
s_done  .text "DONE", 13, 0

bufp    = $9000
