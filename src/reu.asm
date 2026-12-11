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

REU_MIN_K  = 3          ; the smallest size reu_detect knows (1 MB: reu_k = 3, see reu_detect)
REU_REQ_K  = 7          ; the board needs the 16 MB REU the hardware always has (reu_k = 7): no fallbacks for a smaller one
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
        lda reu_bank            ; the banks of a board (users 1, screens 2, core caches 9, paging tune 10, override screens 11, PFiles 12-14) move up by bk_off
        beq _sb                 ; (16 for each board after the first: board 0 is the map as it always was)
        cmp #3
        bcc _pb
        cmp #9
        bcc _sb
        cmp #15
        bcs _sb                 ; (bank 9: the board's core caches, ctx_go in board.asm; 10: its paging tune; 11-14 as above)
_pb     clc
        adc bk_off
_sb     sta REU_ADDR+2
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

; reu_detect moved to SETUP.OVL (op 7, ovl_reudet.inc): it runs once at boot. The result is in reu_k and reu_mb.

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
reu_len    .word 0         ; (reu_c64 .. reu_len are 7 bytes in a row: a table can load them, sw_gs in board.asm)
bk_off     .byte 0         ; the REU bank offset of the board being served: 16 * its number (docs/profiles-plan.md, multi-board)
reu_tmp    .byte 0
reu_i      .byte 0
reu_j      .byte 0
reu_k      .byte 0         ; size steps that checked out (see reu_detect)
reu_mb     .byte 0         ; size in MB
reu_fresh  .byte 0         ; 1: the REU had no header of ours
reu_magic  .text "U64B"
reu_hdr    .fill RH_LEN, 0
