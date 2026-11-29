; ovl_setup.asm - the console setup menu (F3 and the first run), an overlay (see overlay.md)
;
; Assembled for OVL_BASE and loaded into the overlay window by ovl_call. It uses the core's
; variables and routines by name (build/core.inc, made from the core build by scripts/ovl.py),
; so it is only good for the build it was made with: the header carries that build number.
;
; Entry: cfg_menu.  C=0: settings saved, C=1: left without saving.

        .enc "none"
OVL_BASE = $E000
CF_FIELDS = 6           ; as in config.asm
        * = OVL_BASE
        .text "OV"
        .word BUILD             ; the core build this was made for
        jmp cfg_menu            ; OVL_BASE+4: the entry point

; ---- save: /FLASH/CONFIG/U64BBSCFG.SEQ; C=0 saved and read back ----
cf_put                          ; A onto the text being built
        ldx cf_o
        sta cf_buf,x
        inc cf_o
        rts

cfg_save
        lda #0
        sta cf_o
        ldx #0
_f      stx cf_f
        txa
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
        ldx cf_f
        inx
        cpx #CF_FIELDS
        bcc _f
        jsr dos_dir_root
        bcs _fail
        lda #DA_CREATE
        ldx #<n_cfg
        ldy #>n_cfg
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
        ldx #<n_cfg
        ldy #>n_cfg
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


; cf_idlechk: C=1 when the idle warning and log off are both set and the log off is not later
cf_idlechk
        lda #<cf_idlew
        ldy #>cf_idlew
        jsr cf_secs
        lda cf_v
        sta cf_a
        lda cf_v+1
        sta cf_a+1
        lda #<cf_idleo
        ldy #>cf_idleo
        jsr cf_secs
        lda cf_a
        ora cf_a+1
        beq _fine
        lda cf_v
        ora cf_v+1
        beq _fine
        lda cf_a
        cmp cf_v
        lda cf_a+1
        sbc cf_v+1
        rts                     ; C=0: the warning is earlier (fine), C=1: not
_fine   clc
        rts


; ---- the console menu ----
cfg_menu
        lda #$0E                ; lower case character set
        jsr CHROUT
_show   lda #$93
        jsr CHROUT
        lda #<cf_stitle
        ldy #>cf_stitle
        jsr cf_ps
        ldx #0
_l      stx cf_f
        lda #13
        jsr CHROUT
        lda #$9C                ; the number in purple, the label in cyan, the value in white
        jsr CHROUT
        lda cf_f
        clc
        adc #'1'
        jsr CHROUT
        lda #$9F
        jsr CHROUT
        lda #' '
        jsr CHROUT
        ldx cf_f
        lda flab_off,x
        clc
        adc #<flabel
        sta ZP_STR
        lda #>flabel
        adc #0
        sta ZP_STR+1
        lda ZP_STR
        ldy ZP_STR+1
        jsr cf_ps
        lda #<cf_scolon
        ldy #>cf_scolon
        jsr cf_ps
        lda #$05
        jsr CHROUT
        ldx cf_f
        jsr cf_fp
        lda ZP_PTR
        ldy ZP_PTR+1
        jsr cf_ps
        ldx cf_f
        inx
        cpx #CF_FIELDS
        bcc _l
        lda #<cf_skeys
        ldy #>cf_skeys
        jsr cf_ps
_key    jsr GETIN
        beq _key
        and #$7F                ; shifted or not
        ora #$20
        cmp #'s'
        beq _save
        cmp #'q'
        beq _quit
        sec
        sbc #'1'
        cmp #CF_FIELDS
        bcs _key
        sta cf_f
        jsr cf_edit
        jmp _show
_quit   lda #$0E                ; the board runs in the lower case set
        jsr CHROUT
        lda #$93
        jsr CHROUT
        sec
        rts
_save   jsr cf_idlechk
        bcc _sv
        lda #<cf_sidle
        ldy #>cf_sidle
        jsr cf_ps
        jsr cf_wait
        jmp _show
_sv     jsr cfg_save
        bcc _ok
        lda #<cf_sfail
        ldy #>cf_sfail
        jsr cf_ps
        jsr cf_wait
        jmp _show
_ok     lda #$0E
        jsr CHROUT
        lda #$93
        jsr CHROUT
        clc
        rts

cf_wait
_w      jsr GETIN
        beq _w
        rts

; edit field cf_f
cf_edit
        lda #13
        jsr CHROUT
        lda #13
        jsr CHROUT
        lda #<cf_snew
        ldy #>cf_snew
        jsr cf_ps
        ldx cf_f
        lda fl_max,x
        sta cf_max
        lda #0
        ldx cf_f
        cpx #2
        bcc _nd
        cpx #5
        bcs _nd
        lda #1                  ; the port and the minutes take digits only
_nd     sta cf_dig
        lda #0
        sta cf_n
_k      jsr GETIN
        beq _k
        sta cf_ch
        cmp #13
        beq _end
        cmp #$14                ; DEL
        bne _ch
        lda cf_n
        beq _k
        dec cf_n
        lda #$14
        jsr CHROUT
        jmp _k
_ch     cmp #$20
        bcc _k
        cmp #$41
        bcc _ok
        cmp #$5B
        bcc _lo
        cmp #$C1
        bcc _k
        cmp #$DB
        bcs _k
        and #$7F                ; shifted letter: upper case ASCII
        jmp _ok
_lo     ora #$20                ; plain letter: lower case ASCII
_ok     ldx cf_n
        cpx cf_max
        bcs _k
        ldy cf_dig
        beq _st
        cmp #'0'
        bcc _k
        cmp #'9'+1
        bcs _k
_st     sta cf_in,x
        inc cf_n
        lda cf_ch
        jsr CHROUT
        jmp _k
_end    lda cf_n
        beq _keep
        ldx cf_f
        jsr cf_fp
        ldy #0
_cp     cpy cf_n
        bcs _z
        lda cf_in,y
        sta (ZP_PTR),y
        iny
        bne _cp
_z      lda #0
        sta (ZP_PTR),y
_keep   rts

; print the ASCII string at A/Y in the lower case character set
cf_ps   sta ZP_STR
        sty ZP_STR+1
        ldy #0
_p      lda (ZP_STR),y
        beq _e
        cmp #'A'
        bcc _o
        cmp #'Z'+1
        bcs _lc
        ora #$80                ; capitals are $C1-$DA
        bne _o
_lc     cmp #'a'
        bcc _o
        cmp #'z'+1
        bcs _o
        and #$DF                ; lower case letters are $41-$5A
_o      sty cf_x
        jsr CHROUT
        ldy cf_x
        iny
        bne _p
_e      rts

cf_stitle     .text $9E, "Ultimate64 BBS setup", 13, 0
cf_scolon     .text $9F, " : ", 0
cf_skeys      .text 13, 13, $9C, "1-6", $9F, " change a setting", 13, $9C, "S", $9F, " save and go on", 13, $9C, "Q", $9F, " leave without saving", 13, 0
cf_snew       .text $9F, "New value (Enter keeps it): ", $05, 0
cf_sidle      .text 13, 13, $1C, "Log off must be longer than the warning. Press a key.", 13, 0
cf_sfail      .text 13, 13, $1C, "Could not write U64BBSCFG. Press a key.", 13, 0
