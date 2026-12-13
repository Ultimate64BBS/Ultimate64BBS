; hello.asm - the smallest PFile: greets, counts visits in the store, echoes lines, Q leaves.
;   64tass -b -C -B -o HELLO.PF examples/hello.asm        (BOARD/PFILES/HELLO/HELLO.PF, and the line ITEM 1 pfile HELLO Hello in PFILES/_BBS/INDEX.LST; or HI 1 pfile HELLO in MAIN.MEN: then BOARD/HELLO/HELLO.PF)
        .enc "none"
        .include "../sdk/u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

pf_enter:
        lda #<s_hello
        ldy #>s_hello
        jsr api_mci
        lda #0                  ; the visit counter is record 0 of the store
        ldx #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_store_get
        bcc _have
        lda #1                  ; (not there yet: a new record, count 0)
        sta PF_SCRATCH
        lda #0
        sta PF_SCRATCH+1
        sta PF_SCRATCH+2
_have   inc PF_SCRATCH+1
        bne _s
        inc PF_SCRATCH+2
_s      lda #0
        ldx #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_store_put
        lda #<s_visit
        ldy #>s_visit
        jsr api_mci
        lda PF_SCRATCH+1
        ldy PF_SCRATCH+2
        jsr api_num
        lda #<s_prompt
        ldy #>s_prompt
        jsr api_mci
        lda #PF_STAY
        rts

pf_input:
        sta PF_STATE            ; (a service call may change $FB-$FE: the line pointer is kept in the state)
        sty PF_STATE+1
        sta $FB
        sty $FC
        ldy #0
        lda ($FB),y
        and #$DF
        cmp #'Q'
        bne _echo
        lda #<s_bye
        ldy #>s_bye
        jsr api_mci
        lda #PF_LEAVE
        rts
_echo   lda #<s_said
        ldy #>s_said
        jsr api_mci
        lda PF_STATE
        ldy PF_STATE+1
        jsr api_print
        lda #<s_prompt
        ldy #>s_prompt
        jsr api_mci
        lda #PF_STAY
        rts

s_hello  .text 25, "n1Hello from a PFile. Type something, Q leaves.", 25, "n1", 0
s_visit  .text "Visit number ", 0
s_prompt .text 25, "n1> ", 0
s_said   .text "You said: ", 0
s_bye    .text "Bye!", 25, "n1", 0
