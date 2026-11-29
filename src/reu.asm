; reu.asm - the RAM expansion unit: detection, transfers and the fixed map
;
; Ultimate64 BBS needs a REU (there is no fallback). The C64 Ultimate gives it up to 16 MB,
; which the REU registers reach as 256 banks of 64 KB. The map is fixed, one bank
; for each purpose, so every part of the board can find its data without a table:
;
;   bank 0  system: the header below (and room for more system state)
;   bank 1  the user table (256 records of 64 bytes, so it fills 16 KB of the bank)
;   bank 2  the screen cache
;   bank 3+ a context for every node: node n lives in bank RB_NODES + n
;
; Contents of the REU survive a reset of the C64 (not a power-off, or a preload),
; so the header tells a fresh REU from one this program already set up.

REU_STAT   = $DF00      ; status: $20 = compare found a difference, $40 = block done
REU_CMD    = $DF01      ; command: $90 stash, $91 fetch, $92 swap, $93 compare
REU_C64    = $DF02      ; C64 address (lo, hi)
REU_ADDR   = $DF04      ; REU address (lo, hi, bank)
REU_LEN    = $DF07      ; length (lo, hi); 0 means 64 KB
REU_IRQ    = $DF09
REU_CTRL   = $DF0A

RC_STASH   = $90        ; C64 -> REU, run now, registers not reloaded
RC_FETCH   = $91        ; REU -> C64
RC_SWAP    = $92
RC_COMPARE = $93

RB_SYSTEM  = 0
RB_USERS   = 1
RB_SCREENS = 2
RB_NODES   = 3

REU_MIN_K  = 3          ; at least 1 MB: reu_k >= 3 (see reu_detect)
RH_LEN     = 8          ; header bytes: 'U64B', format version, size code, 2 spare

; ---------------------------------------------------------------------------
; reu_do: run one transfer. A = command; the transfer is described by
;   reu_c64 (word), reu_off (word) and reu_bank (byte), reu_len (word, 0 = 64 KB).
; Returns the status byte in A (bit 5 set: a compare found a difference).
reu_do:
        pha
        lda reu_c64
        sta REU_C64
        lda reu_c64+1
        sta REU_C64+1
        lda reu_off
        sta REU_ADDR
        lda reu_off+1
        sta REU_ADDR+1
        lda reu_bank
        sta REU_ADDR+2
        lda reu_len
        sta REU_LEN
        lda reu_len+1
        sta REU_LEN+1
        lda #0
        sta REU_IRQ             ; no interrupts
        sta REU_CTRL            ; both addresses count up
        pla
        sta REU_CMD             ; the CPU waits here until the transfer is done
        lda REU_STAT
        rts

; ---------------------------------------------------------------------------
; reu_detect: C=0 and reu_k set if a REU of 1 MB or more is there, else C=1.
;   reu_k = number of the size steps that checked out: the steps are the REU having
;   banks 3, 7, 15, 31, 63, 127 and 255 (4 banks = 256 KB, up to 256 banks = 16 MB);
;   a REU with 2^n banks passes n-1 steps, so 16 banks = 3 and 256 banks = 7.
;   reu_mb = the size in MB (reu_k >= 3).
reu_detect:
        lda #0
        sta reu_k
        sta reu_mb
        lda #$A5                ; do the registers answer? (without a REU they read $FF)
        sta REU_ADDR+1
        lda REU_ADDR+1
        cmp #$A5
        bne _none
        lda #$5A
        sta REU_ADDR+1
        lda REU_ADDR+1
        cmp #$5A
        bne _none

        ; the last byte of each bank in reu_banks: remember what is there, then
        ; give each its own marker and see that every earlier marker is still intact
        ldx #0
_save   lda reu_banks,x
        sta reu_bank
        stx reu_i
        jsr _at_end
        lda #RC_FETCH
        jsr _byte
        ldx reu_i
        lda reu_tmp
        sta reu_old,x
        inx
        cpx #7
        bcc _save

        ldx #0                  ; X = the step being tried
_try    stx reu_i
        lda reu_banks,x
        sta reu_bank
        jsr _at_end
        txa
        clc
        adc #$A1
        sta reu_tmp
        lda #RC_STASH
        jsr _byte               ; marker for this step
        lda #$00
        sta reu_tmp
        lda #RC_FETCH
        jsr _byte               ; read it back
        lda reu_tmp
        ldx reu_i
        txa
        clc
        adc #$A1
        cmp reu_tmp
        bne _end
        ldy #0                  ; every earlier marker must still be there
_prev   cpy reu_i
        beq _ok
        lda reu_banks,y
        sta reu_bank
        sty reu_j
        jsr _at_end
        lda #$00
        sta reu_tmp
        lda #RC_FETCH
        jsr _byte
        lda reu_j
        clc
        adc #$A1
        cmp reu_tmp
        bne _end
        ldy reu_j
        iny
        bne _prev
_ok     ldx reu_i
        inx
        stx reu_k
        cpx #7
        bcc _try

_end    ldx #6                  ; put back what was there
_rest   lda reu_banks,x
        sta reu_bank
        stx reu_i
        jsr _at_end
        ldx reu_i
        lda reu_old,x
        sta reu_tmp
        lda #RC_STASH
        jsr _byte
        ldx reu_i
        dex
        bpl _rest

        lda reu_k
        cmp #REU_MIN_K
        bcc _none
        sec
        sbc #REU_MIN_K-1        ; 3 -> 1 MB, 4 -> 2, 5 -> 4, 6 -> 8, 7 -> 16
        tax
        lda #1
_mb     dex
        beq _got
        asl a
        bne _mb
_got    sta reu_mb
        clc
        rts
_none   sec
        rts

_at_end lda #$FF                ; offset $FFFF in the bank in reu_bank
        sta reu_off
        sta reu_off+1
        rts
; _byte: A = RC_STASH or RC_FETCH for the one byte in reu_tmp
_byte   pha
        lda #<reu_tmp
        sta reu_c64
        lda #>reu_tmp
        sta reu_c64+1
        lda #1
        sta reu_len
        lda #0
        sta reu_len+1
        pla
        jmp reu_do

; ---------------------------------------------------------------------------
; reu_header: look for this program's header in bank 0; write a fresh one when it is
; not there. C=0 when the REU already held a header (reu_fresh = 0), C=1 when it
; was blank or not ours and has been set up now (reu_fresh = 1).
reu_header:
        lda #<reu_hdr
        sta reu_c64
        lda #>reu_hdr
        sta reu_c64+1
        lda #0
        sta reu_off
        sta reu_off+1
        lda #RB_SYSTEM
        sta reu_bank
        lda #RH_LEN
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        ldx #3
_m      lda reu_hdr,x
        cmp reu_magic,x
        bne _new
        dex
        bpl _m
        lda reu_hdr+4           ; this layout?
        cmp #REU_FORMAT
        bne _new
        lda #0
        sta reu_fresh
        clc
        rts
_new    ldx #3
_w      lda reu_magic,x
        sta reu_hdr,x
        dex
        bpl _w
        lda #REU_FORMAT
        sta reu_hdr+4
        lda reu_k
        sta reu_hdr+5
        lda #0
        sta reu_hdr+6
        sta reu_hdr+7
        lda #<reu_hdr
        sta reu_c64
        lda #>reu_hdr
        sta reu_c64+1
        lda #RC_STASH
        jsr reu_do
        lda #1
        sta reu_fresh
        sec
        rts

; reu_clear: zero reu_len bytes at reu_off/reu_bank (a bank is cleared with reu_len = 0)
; using the REU itself: fill a page in RAM with zero, then stash it again and again.
; Not written yet: nothing needs it until the user table is there.

REU_FORMAT = 1

reu_c64    .word 0
reu_off    .word 0
reu_bank   .byte 0
reu_len    .word 0
reu_tmp    .byte 0
reu_i      .byte 0
reu_j      .byte 0
reu_k      .byte 0         ; size steps that checked out (see reu_detect)
reu_mb     .byte 0         ; size in MB
reu_fresh  .byte 0         ; 1: the REU had no header of ours
reu_banks  .byte 3, 7, 15, 31, 63, 127, 255
reu_old    .fill 7, 0
reu_magic  .text "U64B"
reu_hdr    .fill RH_LEN, 0
