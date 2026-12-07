; ---------------------------------------------------------------------------
; kfree.asm - the board's own console, keyboard, clock and interrupt (64tass)
;
; The KERNAL and BASIC ROMs are banked out while the board runs ($01 = $35), so
; everything the board used from them is here:
;
;   con_putc   CHROUT: the PETSCII console on the C64U's own screen (40 x 25)
;   con_getin  GETIN: the next key from the keyboard queue, A = 0 when there is none
;   print_dec  LINPRT: A/X = a 16 bit number, printed in decimal
;   the IRQ    the 60 Hz timer: jiffy clock ($A0-$A2), keyboard scan, cursor blink
;
; The KERNAL's own variables keep their addresses, so the code that still looks at
; them (the cursor blink switch $CC, the cursor position $D3/$D6, the colour
; $0286, the key queue $0277 and its count $C6, the jiffy clock $A2) needs no change,
; and a key put in the queue from outside (the MCP tools do) is read like a real one.
;
; The code is stored at the end of the program and copied to $A000, the RAM under
; the BASIC ROM, by kf_boot before the ROMs are switched off. kf_exit gives the
; ROMs back for the return to BASIC. Both run from the main program (below $A000).
;
; Left out on purpose: quote and insert mode, the Commodore and Control keys, the
; SHIFT+C= character set switch (the board sets the set itself with $0E and $8E).
; ---------------------------------------------------------------------------

KF_ADDR  = $A000

; the KERNAL's variables, kept at their addresses
K_BLINK  = $CC          ; 0: the cursor blinks
K_BCNT   = $CD          ; blink counter
K_UNDER  = $CE          ; the character under the cursor while it is drawn
K_PHASE  = $CF          ; non zero: the cursor is drawn
K_LINE   = $D1          ; screen RAM of the cursor's line (2 bytes)
K_COL    = $D3
K_ROW    = $D6
K_CLINE  = $F3          ; colour RAM of the cursor's line (2 bytes)
K_INK    = $0286
K_UNDERC = $0287        ; the colour under the cursor
K_KCNT   = $C6          ; keys in the queue
K_KQ     = $0277        ; the queue (10 keys)

; scratch zero page of the console (the board does not use these)
Z_SRC    = $AC
Z_DST    = $AE

; the board's own variables for this code (the cassette buffer)
kv_rvs   = $0340        ; reverse on
kv_busy  = $0341        ; a CHROUT is running: the IRQ leaves the cursor alone
kv_a     = $0342
kv_prev  = $0343        ; the key held down at the last scan ($FF none)
kv_rep   = $0344        ; repeat counter
kv_ch    = $0345        ; the character of the key held down
kv_sh    = $0346        ; 0: a shift key is down
kv_m     = $0347
kv_k     = $0348
kv_t     = $0349
kv_quit = $034D         ; RUN/STOP + RESTORE was pressed: GETIN hands the board a $FD
gt_x     = $034A
gt_y     = $034B
gt_a     = $034C
pd_lo    = $0351
pd_hi    = $0352
pd_t     = $0353
pd_f     = $0354
kv_last  = $0355        ; the last row the cursor reaches (24; the F2 view keeps 22: two rows below are its own)
kv_chunk = $0356        ; a quarter of the bytes scroll moves (240; 220 with kv_last 22)

; ---------------------------------------------------------------------------
; kf_boot: set the vectors, switch the ROMs off (the code is in the program file at $A000, see kfcode.asm)
        .section init
kf_boot:
        sei
        lda #<irq_hw            ; the vectors in the RAM under the KERNAL
        sta $FFFE
        lda #>irq_hw
        sta $FFFF
        lda #<nmi_hw
        sta $FFFA
        lda #>nmi_hw
        sta $FFFB
        lda #0
        sta kv_rvs
        sta kv_busy
        sta K_KCNT
        sta K_PHASE
        sta kv_quit
        lda #24
        sta kv_last
        lda #240
        sta kv_chunk
        lda #$FF
        sta kv_prev
        lda #20
        sta K_BCNT
        lda #$7F                ; no CIA 2 interrupt source: the NMI is the RESTORE key's
        sta $DD0D
        lda $DD0D
        lda $DC0D               ; a pending timer interrupt is acknowledged
        lda $01
        and #$F8
        ora #$05                ; RAM at $A000 and $E000, I/O at $D000
        sta $01
        jsr con_setrow          ; (only now visible: the copy sits under the BASIC ROM)
        cli
        rts
        .send

; kf_exit: the ROMs back, for the return to BASIC
kf_exit:
        jsr cursor_erase        ; (no cursor left drawn)
        sei
        lda $01
        ora #$07
        sta $01
        lda #0
        sta K_KCNT
        sta K_BLINK             ; the KERNAL blinks the cursor again
        sta K_PHASE
        lda #20
        sta K_BCNT
        cli
        rts

kf_store = KF_ADDR
