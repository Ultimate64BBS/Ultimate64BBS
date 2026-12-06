; cfgsave.inc - writing the settings files, shared by SETUP.OVL and BOARDS.OVL (cf_put, cf_build, cf_wr)
cf_put                          ; A onto the text being built
        ldx cf_o
        sta cf_buf,x
        inc cf_o
        rts

; cf_build: A = the first field, X = the end: the lines KEY=value for those fields in cf_buf
cf_build
        stx cf_hi
        sta cf_f
        lda #0
        sta cf_o
_f      lda cf_f
        asl a
        asl a
        asl a
        tay
_key    lda fkeys,y
        beq _eq
        sty cf_x
        jsr cf_put
        ldy cf_x
        iny
        bne _key
_eq     lda #'='
        jsr cf_put
        ldx cf_f
        jsr cf_fp
        ldy #0
_val    lda (ZP_PTR),y
        beq _ln
        sty cf_x
        jsr cf_put
        ldy cf_x
        iny
        bne _val
_ln     lda #13
        jsr cf_put
        lda #10
        jsr cf_put
        inc cf_f
        lda cf_f
        cmp cf_hi
        bcc _f
        rts

; cf_wr: A/Y = the file name in the current folder: write cf_buf there and read a byte back. C=1 failed
cf_wr   sta cf_a
        sty cf_a+1
        lda #DA_CREATE
        ldx cf_a
        ldy cf_a+1
        jsr dos_open
        bcs _fail
        lda #<cf_buf
        sta dos_dp
        lda #>cf_buf
        sta dos_dp+1
        lda cf_o
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        php
        jsr dos_close
        plp
        bcs _fail
        lda #DA_READ            ; read a byte back to prove the file is there
        ldx cf_a
        ldy cf_a+1
        jsr dos_open
        bcs _fail
        lda #1
        ldx #0
        jsr dos_read
        lda uci_resp_len        ; (a good read can carry a status: the byte count decides)
        pha
        jsr dos_close
        pla
        beq _fail
        clc
        rts
_fail   sec
        rts

cf_hi   .byte 0

