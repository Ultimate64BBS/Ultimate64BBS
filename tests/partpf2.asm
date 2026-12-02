        .enc "none"
        .include "../sdk/u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input
pf_enter
        sta PF_STATE+3
        lda #<s1
        ldy #>s1
        jsr api_print
        lda PF_STATE+3
        ldy #0
        jsr api_num
        lda #77
        clc
        rts
pf_input
        clc
        lda #PF_LEAVE
        rts
s1      .text " part2 fn=", 0
