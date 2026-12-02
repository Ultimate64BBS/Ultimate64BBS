        .enc "none"
        .include "../sdk/u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input
pf_enter
        sta PF_STATE+1
        sty PF_STATE+2
        lda #<s1
        ldy #>s1
        jsr api_print
        lda PF_STATE+1
        ldy #0
        jsr api_num
        lda #<s1b
        ldy #>s1b
        jsr api_print
        lda PF_STATE+2
        ldy #0
        jsr api_num
        lda #2
        ldx #9
        ldy #0
        jsr api_part
        ldy #0
        jsr api_num
        lda #<s2
        ldy #>s2
        jsr api_print
        lda #42
        clc
        rts
pf_input
        clc
        lda #PF_LEAVE
        rts
s1      .text "part1 fn=", 0
s1b     .text " y=", 0
s2      .text " <- part2 returned", 13, 0
