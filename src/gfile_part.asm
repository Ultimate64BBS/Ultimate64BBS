; (was GFILE.OVL: it shows a G-Files entry of any size; the core calls AREALST.OVL with ovl_op 21 for a file entry)
; gfile_part.asm -  shows an entry of the kind file (G-Files) of any size. The core calls it instead of MENU.OVL op 21 when the
; entry is a file (af_f): the file NAME.ANS (ANSI callers), NAME.P80 / NAME.P40 (PETSCII) is in the FILES folder of the area. It is read in
; pieces of 250 bytes and sent as it is; the files of MENU.OVL op 21 were read whole (9,216 bytes at most). Space ends it, Ctrl-S holds it
; (sync_keys, as for a screen). Not found: raw stays 0 and the core goes on with NAME.ASC (from the same folder, sc_dir).


ST_RUN  = 1
ST_DONE = 5

gf_entry
        lda #0
        sta raw
        sta ovl_op
        ldy #0                  ; the name of the entry
_n      lda it_nm,y
        sta sc_name,y
        beq _nd
        iny
        bne _n
_nd     sty sc_nlen
        sty gf_n
        ldx sc_dlen2            ; the folder: the area's (or the folder's), then FILES (sc_dir is for NAME.ASC after it too)
        ldy #0
_f      lda s_ff,y
        sta sc_dir,x
        beq _fd
        inx
        iny
        bne _f
_fd     stx sc_dlen2
        lda #0
        sta sc_cwdok
        ldy #0                  ; PROF/<sc_dir>
_p0     lda s_pm,y
        sta PF_SCRATCH,y
        iny
        cpy #5
        bcc _p0
        ldx #0
_p1     lda sc_dir,x
        sta PF_SCRATCH,y
        beq _p2
        inx
        iny
        bne _p1
_p2     lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr dos_dir
        bcs _out
        ldx cur                 ; the endings to try: ANSI .ANS, PETSCII 80 columns .P80 then .P40, 40 columns .P40
        lda nterm,x
        ldy #0
        cmp #TERM_ANSI
        beq _go
        ldy #5
        lda ncols,x
        cmp #60
        bcc _go
        ldy #2
_go     sty gf_c
_try    ldy gf_c
        lda c_all,y
        bmi _out
        inc gf_c
        sta gf_t
        asl a
        asl a
        clc
        adc gf_t                ; * 5
        tax
        ldy gf_n
_e      lda x_ext,x
        sta sc_name,y
        beq _ed
        inx
        iny
        bne _e
_ed     lda #DA_READ
        ldx #<sc_name
        ldy #>sc_name
        jsr dos_open
        bcs _try
        ldx cur
        lda #ST_RUN
        sta mc_state,x
_rd     lda #250
        ldx #0
        jsr dos_read            ; (a short read may come with a status, and the carry set: the length decides)
        lda uci_resp_len
        beq _eof
        ldx #0
        stx gf_e
        ldy #0
_z      cpy uci_resp_len
        bcs _s
        lda uci_resp,y
        cmp #$1A                ; (the end mark of an ANSI file: what follows is not shown)
        beq _zz
        iny
        bne _z
_zz     inc gf_e
_s      tya
        beq _after
        pha
        lda #<uci_resp
        sta ZP_SRC
        lda #>uci_resp
        sta ZP_SRC+1
        ldx cur
        pla
        jsr node_write
_after  lda gf_e
        bne _eof
        lda #15                 ; (sync_keys looks at the relay every 16th call)
        sta sy_cnt
        jsr sync_keys
        ldx cur
        lda mc_state,x
        cmp #ST_RUN
        beq _rd
_eof    jsr dos_close
        lda #0
        sta sc_cwdok
        lda #<TR_BASE           ; shown: raw, nothing left for the core to send
        sta ms_lo
        lda #>TR_BASE
        sta ms_hi
        lda #0
        sta ms_len_lo
        sta ms_len_hi
        lda #1
        sta raw
        ldx cur
        lda #ST_DONE
        sta mc_state,x
_out    clc
        rts
s_ff    .null "/FILES"
s_pm    .text "PROF/"
c_all   .byte 0, $FF, 1, 2, $FF, 2, $FF
x_ext   .null ".ANS"
        .null ".P80"
        .null ".P40"
gf_n    .byte 0
gf_c    .byte 0
gf_t    .byte 0
gf_e    .byte 0
