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
pd_lo    = $034D
pd_hi    = $034E
pd_t     = $034F
pd_f     = $0350

; ---------------------------------------------------------------------------
; kf_boot: copy the code to $A000, set the vectors, switch the ROMs off
kf_boot:
        sei
        lda #<kf_store
        sta Z_SRC
        lda #>kf_store
        sta Z_SRC+1
        lda #<KF_ADDR
        sta Z_DST
        lda #>KF_ADDR
        sta Z_DST+1
        ldx #5                  ; 5 pages: more than the code, never less
_pg     ldy #0
_cp     lda (Z_SRC),y
        sta (Z_DST),y
        iny
        bne _cp
        inc Z_SRC+1
        inc Z_DST+1
        dex
        bne _pg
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

kf_store:
        .logical KF_ADDR
kf_base:

; ---------------------------------------------------------------------------
; interrupt
irq_hw  pha
        txa
        pha
        tya
        pha
        lda $DC0D               ; acknowledge the timer
        inc $A2                 ; the jiffy clock, 3 bytes ($A0 high)
        bne _t
        inc $A1
        bne _t
        inc $A0
_t      jsr kscan
        jsr kblink
        pla
        tay
        pla
        tax
        pla
        rti

; the NMI: RESTORE, or a CIA 2 interrupt. A CIA 2 one is only acknowledged. With RUN/STOP held,
; RESTORE asks the board to quit; RESTORE alone does nothing.
nmi_hw  pha
        lda $DD0D               ; bit 7: CIA 2 was the source (reading acknowledges it)
        bmi _x
        lda #$7F                ; RUN/STOP: column 7, row 7
        sta $DC00
        lda $DC01
        and #$80
        bne _n                  ; not held
        lda #1
        sta kv_quit
_n      lda #$FF
        sta $DC00
_x      pla
        rti

; the jiffy clock: A=low, X=middle, Y=high (the IRQ may roll it over between the reads)
rdtim   php
        sei
        lda $A2
        ldx $A1
        ldy $A0
        plp
        rts

; the cursor blinks every 20 jiffies while K_BLINK is 0
kblink  lda kv_busy
        bne _x
        lda K_BLINK
        bne _x
        dec K_BCNT
        bne _x
        lda #20
        sta K_BCNT
        ldy K_COL
        lda K_PHASE
        beq _draw
        lda K_UNDER
        sta (K_LINE),y
        lda K_UNDERC
        sta (K_CLINE),y
        lda #0
        sta K_PHASE
_x      rts
_draw   lda (K_LINE),y
        sta K_UNDER
        eor #$80
        sta (K_LINE),y
        lda (K_CLINE),y
        sta K_UNDERC
        lda K_INK
        sta (K_CLINE),y
        lda #1
        sta K_PHASE
        rts

; ---------------------------------------------------------------------------
; keyboard: the matrix is read every jiffy; the first key found (no modifiers) is a new
; key when it differs from the one held at the last scan. Cursor keys, DEL and the space
; bar repeat (first after 16 jiffies, then every 4).
kscan   lda #$FD                ; the left shift: column 1, row 7
        sta $DC00
        lda $DC01
        and #$80
        lsr a                   ; bit 7 -> bit 4, to meet the right shift's bit
        lsr a
        lsr a
        sta kv_sh
        lda #$BF                ; the right shift: column 6, row 4
        sta $DC00
        lda $DC01
        and #$10
        and kv_sh
        sta kv_sh               ; 0: a shift key is down
        ldx #0
        lda #$FE
        sta kv_m
_c      lda kv_m
        sta $DC00
        lda $DC01
        eor #$FF
        and kmask,x
        bne _f
        sec
        rol kv_m
        inx
        cpx #8
        bcc _c
        lda #$FF                ; no key
        sta $DC00
        sta kv_prev
        rts
_f      ldy #0                  ; the lowest row pressed in this column
_b      lsr a
        bcs _g
        iny
        bne _b
_g      sty kv_t
        txa
        asl a
        asl a
        asl a
        ora kv_t                ; the key number: column * 8 + row
        sta kv_k
        lda #$FF
        sta $DC00
        lda kv_k
        cmp kv_prev
        beq _held
        sta kv_prev
        tax
        lda kv_sh
        bne _un
        lda ktab_s,x
        jmp _got
_un     lda ktab_u,x
_got    sta kv_ch
        lda #16
        sta kv_rep
        lda kv_ch
        jmp kpush
_held   ldy #5                  ; does this key repeat?
        lda kv_ch
_r      cmp rtab,y
        beq _rep
        dey
        bpl _r
        rts
_rep    dec kv_rep
        bne _q
        lda #4
        sta kv_rep
        lda kv_ch
        jmp kpush
_q      rts
kpush   ldx K_KCNT
        cpx #10
        bcs _no
        sta K_KQ,x
        inc K_KCNT
_no     rts

; GETIN: A = the next key, 0 when there is none (the flags follow A; X and Y are kept)
con_getin
        stx gt_x
        sty gt_y
        php
        sei
        lda #0
        sta gt_a
        lda kv_quit
        beq _k
        lda #0
        sta kv_quit
        lda #$FD                ; RUN/STOP + RESTORE
        sta gt_a
        jmp _e
_k      lda K_KCNT
        beq _e
        lda K_KQ
        sta gt_a
        ldx #0
_s      lda K_KQ+1,x
        sta K_KQ,x
        inx
        cpx #9
        bcc _s
        dec K_KCNT
_e      plp
        ldx gt_x
        ldy gt_y
        lda gt_a
        rts

kmask   .byte $FF, $7F, $FF, $FF, $FF, $FF, $EF, $DB    ; without the shift, Commodore and Control keys
rtab    .byte $14, $1D, $11, $9D, $91, $20

; the key number is column * 8 + row; the table value of a modifier slot is never used
ktab_u  .byte $14,$0D,$1D,$88,$85,$86,$87,$11
        .byte $33,$57,$41,$34,$5A,$53,$45,$01
        .byte $35,$52,$44,$36,$43,$46,$54,$58
        .byte $37,$59,$47,$38,$42,$48,$55,$56
        .byte $39,$49,$4A,$30,$4D,$4B,$4F,$4E
        .byte $2B,$50,$4C,$2D,$2E,$3A,$40,$2C
        .byte $5C,$2A,$3B,$13,$01,$3D,$5E,$2F
        .byte $31,$5F,$04,$32,$20,$02,$51,$03
ktab_s  .byte $94,$8D,$9D,$8C,$89,$8A,$8B,$91
        .byte $23,$D7,$C1,$24,$DA,$D3,$C5,$01
        .byte $25,$D2,$C4,$26,$C3,$C6,$D4,$D8
        .byte $27,$D9,$C7,$28,$C2,$C8,$D5,$D6
        .byte $29,$C9,$CA,$30,$CD,$CB,$CF,$CE
        .byte $DB,$D0,$CC,$DD,$3E,$5B,$BA,$3C
        .byte $A9,$C0,$5D,$93,$01,$3D,$DE,$3F
        .byte $21,$5F,$04,$22,$A0,$02,$D1,$83

; ---------------------------------------------------------------------------
; the console. con_putc keeps A, X and Y.
con_putc
        sta kv_a
        pha
        txa
        pha
        tya
        pha
        lda #1
        sta kv_busy
        jsr cursor_erase        ; (mux.asm) a drawn cursor goes first
        lda kv_a
        jsr con_do
        lda #0
        sta kv_busy
        pla
        tay
        pla
        tax
        pla
        rts

con_do  cmp #$20
        bcs _hi
        cmp #$0D
        bne +
        jmp con_nl
+       cmp #$13
        bne +
        jmp con_home
+       cmp #$11
        bne +
        jmp con_down
+       cmp #$1D
        bne +
        jmp con_right
+       cmp #$14
        bne +
        jmp con_del
+       cmp #$0E
        bne +
        jmp con_lower
+       cmp #$12
        bne +
        lda #1
        sta kv_rvs
        rts
+       jmp con_colour
_hi     cmp #$80
        bcc _p
        cmp #$A0
        bcs _p
        cmp #$8D
        bne +
        jmp con_nl
+       cmp #$93
        bne +
        jmp con_clr
+       cmp #$91
        bne +
        jmp con_up
+       cmp #$9D
        bne +
        jmp con_left
+       cmp #$8E
        bne +
        jmp con_upper
+       cmp #$92
        bne +
        lda #0
        sta kv_rvs
        rts
+       jmp con_colour
_p      jmp con_print

con_lower
        lda $D018               ; the lower case set
        ora #$02
        sta $D018
        rts
con_upper
        lda $D018
        and #$FD
        sta $D018
        rts

; a colour code: its place in the table is the colour
con_colour
        ldx #15
_c      cmp ctab,x
        beq _f
        dex
        bpl _c
        rts
_f      stx K_INK
        rts
ctab    .byte $90,$05,$1C,$9F,$9C,$1E,$1F,$9E,$81,$95,$96,$97,$98,$99,$9A,$9B

; the printable characters: PETSCII -> screen code
con_print
        cmp #$FF
        bne _a
        lda #$5E
        bne _s
_a      cmp #$C0
        bcc _b
        sec
        sbc #$80
        bne _s
_b      cmp #$A0
        bcc _c
        sec
        sbc #$40
        bne _s
_c      cmp #$60
        bcc _d
        sec
        sbc #$20
        bne _s
_d      cmp #$40
        bcc _s
        sec
        sbc #$40
_s      ldx kv_rvs
        beq _n
        ora #$80
_n      ldy K_COL
        sta (K_LINE),y
        lda K_INK
        sta (K_CLINE),y
        inc K_COL
        lda K_COL
        cmp #40
        bcc _x
        lda #0                  ; the end of the line: the next one (reverse stays on)
        sta K_COL
        jmp con_lf
_x      rts

; RETURN: start of the next line, reverse off
con_nl  lda #0
        sta K_COL
        sta kv_rvs
con_lf  lda K_ROW
        cmp #24
        bcc _d
        jmp scroll              ; (the cursor stays on the last line)
_d      inc K_ROW
        jmp con_setrow

con_home
        lda #0
        sta K_COL
        sta K_ROW
        jmp con_setrow

con_down
        jmp con_lf

con_up  lda K_ROW
        beq _x
        dec K_ROW
        jmp con_setrow
_x      rts

con_right
        inc K_COL
        lda K_COL
        cmp #40
        bcc _x
        lda #0
        sta K_COL
        jmp con_lf
_x      rts

con_left
        lda K_COL
        beq _w
        dec K_COL
        rts
_w      lda K_ROW
        beq _x
        lda #39
        sta K_COL
        jmp con_up
_x      rts

; DEL: the character before the cursor goes, the rest of the line moves left
con_del lda K_COL
        beq _x
        dec K_COL
        ldy K_COL
_l      cpy #39
        bcs _e
        iny
        lda (K_LINE),y
        dey
        sta (K_LINE),y
        iny
        lda (K_CLINE),y
        dey
        sta (K_CLINE),y
        iny
        bne _l
_e      lda #$20
        sta (K_LINE),y
_x      rts

; clear the screen, cursor home
con_clr ldx #0
_l      lda #$20
        sta $0400,x
        sta $0500,x
        sta $0600,x
        sta $06E8,x
        lda K_INK
        sta $D800,x
        sta $D900,x
        sta $DA00,x
        sta $DAE8,x
        inx
        bne _l
        jmp con_home

; K_LINE and K_CLINE for the row in K_ROW
con_setrow
        ldx K_ROW
        lda ln_lo,x
        sta K_LINE
        sta K_CLINE
        lda ln_hi,x
        sta K_LINE+1
        clc
        adc #$D4                ; $0400 -> $D800
        sta K_CLINE+1
        rts

ln_lo   .for r = 0, r < 25, r += 1
        .byte <($0400 + r * 40)
        .next
ln_hi   .for r = 0, r < 25, r += 1
        .byte >($0400 + r * 40)
        .next

; the screen moves up one line, the last line is cleared
scroll  lda #<$0428
        sta Z_SRC
        lda #>$0428
        sta Z_SRC+1
        lda #<$0400
        sta Z_DST
        lda #>$0400
        sta Z_DST+1
        jsr _mv
        lda #<$D828
        sta Z_SRC
        lda #>$D828
        sta Z_SRC+1
        lda #<$D800
        sta Z_DST
        lda #>$D800
        sta Z_DST+1
        jsr _mv
        ldy #39
_cl     lda #$20
        sta $07C0,y
        lda K_INK
        sta $DBC0,y
        dey
        bpl _cl
        rts
_mv     ldx #4                  ; 4 * 240 = 960 bytes, moved upwards
_p      ldy #0
_c      lda (Z_SRC),y
        sta (Z_DST),y
        iny
        cpy #240
        bne _c
        lda Z_SRC
        clc
        adc #240
        sta Z_SRC
        bcc _s
        inc Z_SRC+1
_s      lda Z_DST
        clc
        adc #240
        sta Z_DST
        bcc _d
        inc Z_DST+1
_d      dex
        bne _p
        rts

; ---------------------------------------------------------------------------
; LINPRT: A = high byte, X = low byte -> decimal, no leading zeros and no space
print_dec
        stx pd_lo
        sta pd_hi
        lda #0
        sta pd_f
        ldy #0
_n      ldx #0
_s      lda pd_lo
        sec
        sbc dec_lo,y
        sta pd_t
        lda pd_hi
        sbc dec_hi,y
        bcc _o
        sta pd_hi
        lda pd_t
        sta pd_lo
        inx
        bne _s
_o      txa
        ora pd_f
        bne _p
        cpy #4                  ; the last digit is always printed
        bne _k
_p      lda #1
        sta pd_f
        txa
        clc
        adc #'0'
        jsr con_putc
_k      iny
        cpy #5
        bcc _n
        rts
dec_lo  .byte <10000, <1000, <100, <10, <1
dec_hi  .byte >10000, >1000, >100, >10, >1

kf_end:
        .here
kf_len = kf_end - kf_base
        .cerror kf_len > 1280, "console code too big for the 5 pages kf_boot copies, bytes: ", kf_len
