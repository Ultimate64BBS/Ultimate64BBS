; cfgsave.inc - writing the settings files, shared by SETUP.OVL, BOARDS.OVL and BEDIT.OVL
;
; A settings file is read whole into cf_buf (kv_load), single KEY=value lines are set (kv_set: the old line is removed, the new one
; is added at the end), and the text is written back (cf_wr). Every program therefore changes only its own keys and keeps the others.

cf_put                          ; A onto the text being built
        ldx cf_o
        sta cf_buf,x
        inc cf_o
        rts

; kv_load: A/Y = a file name in the current folder -> cf_buf and cf_o (empty when the file is not there)
kv_load sta cf_a
        sty cf_a+1
        lda #5                  ; (a file that opens but reads nothing is tried again: a cold file system must not look like no settings)
        sta kv_t
_try    lda #0
        sta cf_o
        sta cf_buf
        lda #DA_READ
        ldx cf_a
        ldy cf_a+1
        jsr dos_open
        bcs _no
        lda #255
        ldx #0
        jsr dos_read
        ldx uci_resp_len
        bne _got
        jsr dos_close
        lda JIFFY
        sta kv_w
_w      lda JIFFY
        sec
        sbc kv_w
        cmp #30
        bcc _w
        dec kv_t
        bne _try
_no     sec
        rts
_got    stx cf_o
        ldx #0
_c      lda uci_resp,x
        sta cf_buf,x
        inx
        cpx cf_o
        bcc _c
        lda #0
        sta cf_buf,x
        jsr dos_close
        clc
        rts

; kv_fkey: X = a setting of the core: ZP_STR = its key
kv_fkey txa
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<fkeys
        sta ZP_STR
        lda #>fkeys
        adc #0
        sta ZP_STR+1
        rts

; kv_fdel: X = a setting of the core: its lines go. kv_del: the same for the key in ZP_STR
kv_fdel jsr kv_fkey
kv_del  lda #1
        sta kv_nf
        jsr kv_set
        lda #0
        sta kv_nf
        rts

; kv_field: X = a setting of the core (fl_lo..): its key and its value are set
kv_field
        jsr cf_fp               ; ZP_PTR = the value
        jsr kv_fkey
; kv_set: ZP_STR = the key (ASCII, 0 at the end), ZP_PTR = the value. C=1: no room
kv_set  ldx #0
_ln     lda cf_buf,x
        beq _app
        stx kv_s
        ldy #0
_cm     lda (ZP_STR),y
        beq _eq
        sta kv_c
        lda cf_buf,x
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        and #$DF
_u      cmp kv_c
        bne _next
        inx
        iny
        bne _cm
_eq     lda cf_buf,x
        cmp #'='
        bne _next
        ldx kv_s                ; the key is there: that line goes
        stx kv_d
_e      lda cf_buf,x
        beq _del
        inx
        cmp #10
        beq _del
        cmp #13
        bne _e
        lda cf_buf,x
        cmp #10
        bne _del
        inx
_del    ldy kv_d
_cp     lda cf_buf,x
        sta cf_buf,y
        beq _cd
        inx
        iny
        bne _cp
_cd     sty cf_o
        jmp kv_set              ; (again: the key may have been there twice)
_next   ldx kv_s
_nl     lda cf_buf,x
        beq _app
        inx
        cmp #10
        bne _nl
        beq _ln
_app    lda kv_nf               ; (kv_del: only the removing)
        beq _ap2
        clc
        rts
_ap2    ldx cf_o
        cpx #200
        bcs _full
        cpx #0
        beq _w
        lda cf_buf-1,x
        cmp #10
        beq _w
        lda #13
        jsr cf_put
        lda #10
        jsr cf_put
_w      ldy #0
_k      lda (ZP_STR),y
        beq _es
        sty kv_y
        jsr cf_put
        ldy kv_y
        iny
        bne _k
_es     lda #'='
        jsr cf_put
        ldy #0
_v      lda (ZP_PTR),y
        beq _le
        sty kv_y
        jsr cf_put
        ldy kv_y
        iny
        bne _v
_le     lda #13
        jsr cf_put
        lda #10
        jsr cf_put
        ldx cf_o
        lda #0
        sta cf_buf,x
        clc
        rts
_full   sec
        rts

kv_s    .byte 0
kv_t    .byte 0
kv_w    .byte 0
kv_nf   .byte 0
kv_d    .byte 0
kv_c    .byte 0
kv_y    .byte 0

; cf_wr: A/Y = the file name in the current folder: write cf_buf (cf_o bytes) there and read a byte back. C=1 failed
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
