; keys.asm - a key code tester: every byte the caller sends is shown as $hh; Q leaves.
;   64tass -b -C -B -o KEYS.PF examples/keys.asm        (MODULES/KEYS/KEYS.PF, PFILES.lst: ITEM 3 item KEYS Key Code Test)
; Shows what a terminal sends for Ctrl-X, Ctrl-P, the cursor keys, F1 and so on (PETSCII callers: what the C64 keyboard or SyncTERM's C64 mode sends).
        .enc "none"
        .include "../sdk/u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

pf_enter:
        lda #<s_hello
        ldy #>s_hello
        jsr api_print
        lda #1                  ; every byte at once
        jsr api_mode
        lda #PF_STAY
        rts

pf_input:
        cmp #'Q'
        beq _q
        cmp #'q'
        beq _q
        pha
        lda #'$'
        jsr api_putc
        pla
        pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr _hex
        pla
        and #$0F
        jsr _hex
        lda #' '
        jsr api_putc
        lda #PF_STAY
        rts
_q      lda #<s_bye
        ldy #>s_bye
        jsr api_print
        lda #PF_LEAVE
        rts
_hex    cmp #10
        bcc _d
        adc #6
_d      adc #'0'
        jmp api_putc

s_hello .text 13, "Key code test: press keys, each byte is shown as $hh. Q leaves.", 13, 0
s_bye   .text 13, "Bye.", 13, 0
