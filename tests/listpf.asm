; listpf.asm - test PFile: prints the folders of LOCAL/MODULES/PFILES, a bar, then everything in LOCAL/MODULES/PFILES/LISTPF, then the count
        .enc "none"
        .include "../sdk/u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input
pf_enter:
        lda #<n_a
        ldy #>n_a
        ldx #1
        jsr go
        lda #<s_bar
        ldy #>s_bar
        jsr api_print
        lda #<n_b
        ldy #>n_b
        ldx #0
        jsr go
        lda #<s_bad
        sta PF_SCRATCH
        lda #'.'
        sta PF_SCRATCH
        sta PF_SCRATCH+1
        lda #0
        sta PF_SCRATCH+2
        ldx #0
        jsr api_files
        bcc _x
        lda #<s_ref
        ldy #>s_ref
        jsr api_print
_x      lda #PF_LEAVE
        rts
pf_input:
        lda #PF_LEAVE
        rts
go      sta $FB
        sty $FC
        stx PF_STATE+3
        ldy #0
_c      lda ($FB),y
        sta PF_SCRATCH,y
        beq _d
        iny
        bne _c
_d      ldx PF_STATE+3
        jsr api_files
        bcs _no
        stx PF_STATE+1
        sta PF_STATE+4
        sty PF_STATE+5
_l      lda PF_STATE+1
        beq _no
        lda PF_STATE+4
        ldy PF_STATE+5
        jsr api_print
        lda #'/'
        jsr api_putc
        lda PF_STATE+4
        sta $FB
        lda PF_STATE+5
        sta $FC
        ldy #0
_e      lda ($FB),y
        beq _ee
        iny
        bne _e
_ee     iny
        tya
        clc
        adc PF_STATE+4
        sta PF_STATE+4
        bcc _n
        inc PF_STATE+5
_n      dec PF_STATE+1
        bne _l
_no     rts
n_a     .null "LOCAL/MODULES/PFILES"
n_b     .null "LOCAL/MODULES/PFILES/LISTPF"
s_bar   .null "|"
s_ref   .null "REFUSED"
s_bad   .null ""
