        .enc "none"
        .include "../sdk/u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input
pf_enter
        lda #<s1
        ldy #>s1
        jsr api_print
        lda #1
        ldx #7
        ldy #3
        jsr api_part
        sta PF_STATE
        bcc _ok
        lda #<sbad
        ldy #>sbad
        jsr api_print
_ok     lda PF_STATE
        ldy #0
        jsr api_num
        lda #<s2
        ldy #>s2
        jsr api_print
        lda #3
        ldx #0
        ldy #0
        jsr api_part
        bcs _np
        lda #<sbad
        ldy #>sbad
        jsr api_print
_np     lda #<s3
        ldy #>s3
        jsr api_print
        clc
        lda #PF_STAY
        rts
pf_input
        clc
        lda #PF_LEAVE
        rts
s1      .text "main start", 13, 0
s2      .text " <- part 1 returned, back in main", 13, 0
s3      .text "no part 3: ok. type anything", 13, 0
sbad    .text "BAD", 13, 0
