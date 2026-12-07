; ---------------------------------------------------------------------------
; boot.asm - a Kernal ROM image written from scratch (64tass): it starts the machine and loads and runs
; /FLASH/U64BBS.PRG through the Ultimate's command interface (UCI). Nothing of Commodore's ROM is in it.
;
; The board does not use the KERNAL or BASIC (kfree.asm brings its own console, keyboard, clock and
; interrupt), so this is all the ROM has to do:
;   1. set the hardware up (CPU, memory configuration, VIC, CIA 1 with the 60 Hz timer, CIA 2, SID),
;      clear the screen, zero page, and pages 2 and 3
;   2. read /FLASH/U64BBS.PRG with the UCI DOS target: change folder, open, read, close
;   3. JSR $080D (where the PRG's BASIC line says SYS: the board's start)
;   4. when the board returns (it gives the ROMs back, kf_exit), start again from 1
; When the file cannot be read (no UCI yet at a cold start, or no file) the border flashes red and the
; read is tried again.
;
; Build: 64tass -b -o build/u64bbs_kernal.bin src/boot.asm   (8192 bytes for $E000-$FFFF)
; Install: copy it to /Flash/roms and pick it as the Kernal ROM in the C64 Ultimate's settings.
; ---------------------------------------------------------------------------

UCI_CTRL = $DF1C
UCI_CMD  = $DF1D
UCI_RESP = $DF1E
UCI_SDAT = $DF1F

.weak
DIAG     = 0
.endweak
START    = $080D                ; the SYS address of the PRG (the BASIC line is at $0801)
SCRATCH  = $C000                ; where the first read goes (the load address)
ptr      = $FB                  ; where the next byte goes
cnt      = $FD                  ; counter
cmdp     = $F7                  ; the command being sent
olo      = $F9                  ; where the block started
ohi      = $FA
st       = $FE                  ; the interface state of the last block

        * = $E000

reset:
        sei
        cld
        ldx #$FF
        txs
        lda #1                  ; (stage markers in the stack page, for debugging: $0110)
        sta $0110
        lda #$37                ; the memory configuration: ROMs and I/O on. The data register first, then the
        sta $01                 ; direction register: the other way round, the banks could switch off under the code
        lda #$2F
        sta $00

        ; --- CIA: no interrupts, ports as the screen and keyboard want them ---
        lda #$7F
        sta $DC0D
        sta $DD0D
        lda $DC0D
        lda $DD0D
        lda #0
        sta $DC0E
        sta $DC0F
        sta $DD0E
        sta $DD0F
        sta $DC03               ; port B: keyboard rows in
        lda #$FF
        sta $DC02               ; port A: keyboard columns out
        sta $DC00
        lda #$3F
        sta $DD02               ; the VIC bank bits and the serial lines
        lda #$97
        sta $DD00               ; VIC bank 0

        lda #2
        sta $0110
        ; --- VIC and SID ---
        lda #0
        sta $D015               ; no sprites
        sta $D01A               ; no raster interrupt
        lda #$FF
        sta $D019
        lda #$1B
        sta $D011
        lda #$08
        sta $D016
        lda #$15
        sta $D018               ; screen at $0400, the ROM characters
        lda #14
        sta $D020
        lda #6
        sta $D021
        ldx #$18
        lda #0
_sid    sta $D400,x
        dex
        bpl _sid

        lda #3
        sta $0110
        ; --- the 60 Hz timer: 16421 cycles on a PAL machine, 17045 on an NTSC one ---
        ldx #0
        ldy #24
_pal    lda $D011
        bpl _np                 ; raster line below 256
        lda $D012
        cmp #$20                ; line 288 or more: only PAL has them
        bcs _ispal
_np     dex
        bne _pal
        dey
        bne _pal
        lda #<17045             ; NTSC
        ldx #>17045
        bne _tm
_ispal  lda #<16421
        ldx #>16421
_tm     pha
        lda #4
        sta $0110
        pla
        sta $DC04
        stx $DC05
        lda #$11                ; start, continuous, load now
        sta $DC0E
        lda #$81                ; the timer interrupt (the board's own handler takes over later)
        sta $DC0D

        ; --- RAM: zero page, pages 2 and 3, the screen and colour RAM ---
        lda #0
        tax
_z      cpx #2
        bcc _zs
        sta $00,x
_zs     sta $0200,x
        sta $0300,x
        inx
        bne _z
        lda #$20
        ldx #0
_s      sta $0400,x
        sta $0500,x
        sta $0600,x
        sta $0700,x
        inx
        bne _s
        lda #14
_c      sta $D800,x
        sta $D900,x
        sta $DA00,x
        sta $DB00,x
        inx
        bne _c
        lda #14
        sta $0286               ; the cursor colour
        lda #4
        sta $0288               ; the screen page

        lda #5
        sta $0110
        ; --- load the program ---
load:
        lda #4                  ; no UCI (it is switched off on the host)? Give it about 3 seconds, then say so
        sta st
        ldx #0
        ldy #0
_ut     lda UCI_CMD
        cmp #$C9                ; the interface's id byte
        beq _uok
        cmp #$49
        beq _uok
        dex
        bne _ut
        dey
        bne _ut
        dec st
        bne _ut
        lda #<s_uci
        sta cmdp
        lda #>s_uci
        sta cmdp+1
        jsr msg
        jmp load
_uok    sta $0111
        jsr uci_wait            ; (the interface may take a moment after power on)
        lda #<c_cd
        ldx #>c_cd
        ldy #c_cd_n
        jsr cmd
        lda #7
        sta $0110
        lda #<c_open
        ldx #>c_open
        ldy #c_open_n
        jsr cmd
        lda #8
        sta $0110
        lda #<c_hdr             ; the first two bytes: the load address
        ldx #>c_hdr
        ldy #4
        jsr cmd_to_scratch
        lda #9
        sta $0110
        lda SCRATCH
        sta $0112
        lda SCRATCH+1
        sta $0113
        cmp #>START             ; $08 expected
        bne _fail
        lda SCRATCH
        sta ptr
        lda SCRATCH+1
        sta ptr+1
_blk    lda ptr                 ; read 512 bytes at a time until nothing comes any more
        sta olo
        lda ptr+1
        sta ohi
        lda #<c_blk
        ldx #>c_blk
        ldy #4
        jsr cmd_run
        lda ptr
        cmp olo
        bne _blk
        lda ptr+1
        cmp ohi
        bne _blk
        lda ptr+1
        cmp #>START             ; nothing loaded at all
        bcc _fail
        lda #<c_close
        ldx #>c_close
        ldy #2
        jsr cmd
        lda #11
        sta $0110
        .if DIAG == 1
_stop   jmp _stop              ; (diagnostic build: stop here, to compare the RAM with the file)
        .endif
        jsr START               ; the board runs; it returns when it quits
        jmp reset

_fail   lda #<s_nofile         ; the file is not there (or is not a program): say so, a key tries again
        sta cmdp
        lda #>s_nofile
        sta cmdp+1
        jsr msg
        jmp load

; msg: a black screen with the text at (cmdp) and "Press a key.", then waits for a key
msg:    lda #0
        sta $D020
        sta $D021
        lda #$17                ; upper/lower case, like the board
        sta $D018
        lda #$20
        ldx #0
_mc     sta $0400,x
        sta $0500,x
        sta $0600,x
        sta $0700,x
        inx
        bne _mc
        lda #1
_mk     sta $D800,x
        sta $D900,x
        sta $DA00,x
        sta $DB00,x
        inx
        bne _mk
        lda #<($0400 + 10 * 40 + 4)
        sta ptr
        lda #>($0400 + 10 * 40 + 4)
        sta ptr+1
        jsr put
        lda #<s_key
        sta cmdp
        lda #>s_key
        sta cmdp+1
        lda #<($0400 + 12 * 40 + 4)
        sta ptr
        lda #>($0400 + 12 * 40 + 4)
        sta ptr+1
        jsr put
_kr     lda #0                  ; wait until no key is down, then until one is
        sta $DC00
        lda $DC01
        cmp #$FF
        bne _kr
_kd     lda $DC01
        cmp #$FF
        beq _kd
        lda #$FF
        sta $DC00
        rts

put:    ldy #0
_pl     lda (cmdp),y
        beq _pr
        sta (ptr),y
        iny
        bne _pl
_pr     rts

        .enc "lc"
        .cdef " ?", 32          ; screen codes of the upper/lower case set: a-z are 1-26, A-Z are 65-90
        .cdef "az", 1
        .cdef "AZ", 65
s_uci   .text "UCI off: enable it on the host.", 0
s_nofile .text "U64BBS.PRG not found in /FLASH.", 0
s_key   .text "Press a key.", 0
        .enc "none"

; cmd_to_scratch / cmd / cmd_run: A/X = the command, Y = its length. The bytes that come back go to (ptr)
; (cmd and cmd_to_scratch point it at the scratch area first).
cmd_to_scratch:
cmd:    pha
        lda #<SCRATCH
        sta ptr
        lda #>SCRATCH
        sta ptr+1
        pla
cmd_run:
        sta cmdp
        stx cmdp+1
        sty cnt
        lda UCI_CTRL
        and #$08                ; an error from before is cleared
        beq _idle
        lda #$08
        sta UCI_CTRL
_idle   jsr uci_wait
        ldy #0
_src    lda (cmdp),y
        sta UCI_CMD
        iny
        cpy cnt
        bcc _src
        lda #$01                ; push
        sta UCI_CTRL
_stage  lda UCI_CTRL            ; busy: wait for the answer
        and #$30
        cmp #$10
        beq _stage
        ldy #0
_d      bit UCI_CTRL            ; the data, as long as there is any
        bpl _stat
        lda UCI_RESP
        sta (ptr),y
        inc ptr
        bne _d
        inc ptr+1
        jmp _d
_stat   lda UCI_CTRL            ; the status text is read and dropped
        and #$40
        beq _acc
        lda UCI_SDAT
        jmp _stat
_acc    lda UCI_CTRL
        and #$30
        sta st
        lda #$02                ; accept: the interface goes on
        sta UCI_CTRL
        lda st
        cmp #$30
        beq _stage              ; more blocks follow
        rts

; uci_wait: until the interface is idle (it is asked to abort when it takes too long)
uci_wait:
        ldx #0
        ldy #0
_w      lda UCI_CTRL
        and #$30
        beq _ok
        dex
        bne _w
        dey
        bne _w
        lda #$04
        sta UCI_CTRL
        jmp uci_wait
_ok     rts

; the commands: DOS target ($01), then the command and its data
c_cd    .byte $01, $11
        .text "/FLASH"
c_cd_n = * - c_cd
c_open  .byte $01, $02, $01     ; open, read only
        .text "U64BBS.PRG"
c_open_n = * - c_open
c_hdr   .byte $01, $04, $02, $00        ; read 2 bytes
c_blk   .byte $01, $04, $00, $02        ; read 512 bytes
c_close .byte $01, $03

irq_rom:
        pha
        lda $DC0D               ; the timer interrupt is acknowledged
        pla
nmi_rom:
        rti

        .cerror * > $FFFA, "the ROM code runs into the vectors"
        .fill $FFFA - *, $FF
        .word nmi_rom, reset, irq_rom
