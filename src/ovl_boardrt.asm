; ovl_boardrt.asm - BOARDRT.OVL: the boards of one C64U (it was in MAINT.OVL). Called with ovl_op:
;   4  at start: read the BOARD= lines of the machine file into bd_tab (folder and flags only; the names are for F3) and list the
;      active boards in bd_ai (bd_na of them). C=1: no machine file or no board in it.
;   5  the board bd_sel is made the current one: dos_prof and cf_prof are its folder; cf_name, cf_via, cf_tp, cf_sp and cf_col are what its BBS.CFG
;      says (the defaults for what it does not say). C=1: its folder is not there.
;   6  the relay hello for every active board (mux v2)
;   8  the boot console tells board bd_sel's number and folder

        .enc "none"
OVL_BASE = $E000
BD_MAX   = 4                    ; the boards table (uiutil.inc has the same constants)
BD_REC   = 67
BD_PATH  = 25
BD_FLG   = 66

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp br_entry

br_entry
        lda ovl_op
        cmp #8
        beq bs_say8             ; 8: the boot console tells board bd_sel's number and folder
        cmp #6
        beq mux_hello2          ; 6: the relay hello for every active board
        cmp #5
        beq bs_entry            ; 5: board bd_sel becomes the one the core serves (its folder, name and relay settings)
        jmp bb_entry            ; 4: the boards list at start (the machine file's BOARD= lines into bd_tab, the active ones into bd_ai)

; ---- op 4: the boards list at start (the same lines BOARDS.OVL reads; bd_parse there)
bb_entry
        lda #0
        sta bd_n
        sta bd_def
        sta bd_na
        jsr dos_dir_root
        bcs _no
        lda #<n_cfg
        ldy #>n_cfg
        jsr bb_rd
        bcs _no
        jsr bb_parse
        lda bd_n
        beq _no
        ldx #0                  ; the active boards, in list order
_a      stx bb_x
        txa
        jsr bb_ptr
        ldy #BD_FLG
        lda (ZP_PTR),y
        and #1
        beq _an
        ldy bd_na
        lda bb_x
        sta bd_ai,y
        inc bd_na
_an     ldx bb_x
        inx
        cpx bd_n
        bcc _a
        lda bd_na
        beq _no
        lda bd_ai               ; the board the console starts on: the first active one
        sta bd_def
        lda bd_def              ; the console's board is the one the core serves: its folder and settings (not what PROFILE= says)
        sta bd_sel
        jsr bs_entry
        clc
        rts
_no     sec
        rts

; bb_rd: A/Y = a file name in the current folder -> cf_buf (zero ended). C=1: not there or empty
bb_rd   tax
        lda #DA_READ
        jsr dos_open
        bcs _no
        lda #255
        ldx #0
        jsr dos_read
        ldx uci_resp_len
        beq _bad
        stx cf_n
        ldx #0
_c      lda uci_resp,x
        sta cf_buf,x
        inx
        cpx cf_n
        bcc _c
        lda #0
        sta cf_buf,x
        sta cf_buf+255
        jmp dos_close
_bad    jsr dos_close
_no     sec
        rts

bb_parse
        ldx #0
_line   lda cf_buf,x
        beq _end
        cmp #'B'
        beq _b
_skip   lda cf_buf,x
        beq _end
        inx
        cmp #10
        beq _line
        cmp #13
        bne _skip
        beq _line
_b      lda cf_buf+1,x
        cmp #'O'
        bne _skip
        lda bd_n
        cmp #BD_MAX
        bcs _skip
        txa
        clc
        adc #6
        tax
        stx bb_x
        lda bd_n
        jsr bb_ptr
        clc
        lda ZP_PTR
        adc #BD_PATH
        sta ZP_PTR
        bcc _pq
        inc ZP_PTR+1
_pq     ldx bb_x
        ldy #0
_bp     lda cf_buf,x            ; the folder
        beq _pz
        cmp #','
        beq _pz
        cmp #13
        beq _pz
        cpy #40
        bcs _bpx
        sta (ZP_PTR),y
        iny
_bpx    inx
        bne _bp
_pz     lda #0
        sta (ZP_PTR),y
        sta bb_f
        lda cf_buf,x
        cmp #','
        bne _fm
        lda cf_buf+1,x
        cmp #'Y'
        bne _fm
        inc bb_f
_fm     lda bd_n
        jsr bb_ptr
        ldy #BD_FLG
        lda bb_f
        sta (ZP_PTR),y
        inc bd_n
        ldx bb_x
        jmp _skip
_end    rts

; bb_ptr: A = a board's index -> ZP_PTR = its record
bb_ptr  tax
        lda #<bd_tab
        sta ZP_PTR
        lda #>bd_tab
        sta ZP_PTR+1
        cpx #0
        beq _d
_l      clc
        lda ZP_PTR
        adc #BD_REC
        sta ZP_PTR
        bcc _n
        inc ZP_PTR+1
_n      dex
        bne _l
_d      rts
bb_x    .byte 0
bb_f    .byte 0

; ---- op 5: the settings of board bd_sel into the core (the part of cfg_load that is not in the start-up code any more)
; bs_say: op 5, then the boot console tells the board's folder (start-up, for every board but the first)
bs_say8 php
        ldy #0
_t      lda s_bfd,y
        beq _p
        jsr CHROUT
        iny
        bne _t
_p      lda bd_sel
        clc
        adc #'1'
        jsr CHROUT
        ldy #0
_u      lda s_bfe,y
        beq _v
        jsr CHROUT
        iny
        bne _u
_v      ldy #0
_l      lda dos_prof,y
        beq _e
        cmp #'A'
        bcc _c
        cmp #'Z'+1
        bcs _lo
        ora #$80
        bne _c
_lo     cmp #'a'
        bcc _c
        cmp #'z'+1
        bcs _c
        and #$DF
_c      jsr CHROUT
        iny
        bne _l
_e      lda #13
        jsr CHROUT
        plp
        rts
        .enc "pet"
        .cdef " @", $20
        .cdef "az", $41
        .cdef "AZ", $C1
s_bfd   .text 13, $9F, "Board ", 0
s_bfe   .text " Folder:", $05, " ", 0
        .enc "none"

bs_entry
        lda bd_sel
        jsr bb_ptr
        clc
        lda ZP_PTR
        adc #BD_PATH
        sta ZP_PTR
        sta bs_p
        lda ZP_PTR+1
        adc #0
        sta ZP_PTR+1
        sta bs_p+1
        ldy #0
_cp     lda (ZP_PTR),y
        sta dos_prof,y
        sta cf_prof,y
        beq _df
        iny
        cpy #40
        bcc _cp
        lda #0
        sta dos_prof,y
        sta cf_prof,y
_df     lda #0
        sta cf_name
        sta cf_tp
        sta cf_sp
        sta cf_col
        sta cf_via+1
        lda #'M'
        sta cf_via
        lda bs_p
        ldy bs_p+1
        jsr dos_cd
        bcs _x
        lda #<n_pcfg
        ldy #>n_pcfg
        jsr bb_rd
        bcs _x                  ; no BBS.CFG: the defaults stay
        ldx #4
_k      stx bs_k
        lda bs_klo,x
        sta ZP_STR
        lda bs_khi,x
        sta ZP_STR+1
        lda bs_dlo,x
        sta ZP_PTR
        lda bs_dhi,x
        sta ZP_PTR+1
        lda bs_max,x
        sta kv_m
        jsr kv_get
        ldx bs_k
        dex
        bpl _k
        clc
        rts
_x      sec
        rts
bs_p    .word 0
bs_k    .byte 0
bs_n    .text "NAME", 0
bs_v    .text "VIA", 0
bs_t    .text "TPORT", 0
bs_s    .text "SPORT", 0
bs_c    .text "COLOR", 0
bs_klo  .byte <bs_n, <bs_v, <bs_t, <bs_s, <bs_c
bs_khi  .byte >bs_n, >bs_v, >bs_t, >bs_s, >bs_c
bs_dlo  .byte <cf_name, <cf_via, <cf_tp, <cf_sp, <cf_col
bs_dhi  .byte >cf_name, >cf_via, >cf_tp, >cf_sp, >cf_col
bs_max  .byte 24, 1, 5, 5, 2

; ---- op 6: the relay hello (it was in board.asm; the core had no room)
; mux_hello2: the hello into txbuf, A = its length (docs/mux-protocol.md, version 2): FF 03 02 nodes, one board; the host's name, the
; board's own ports when its callers come on them (VIA=O), the BBS name; no Busy or Offline text of its own. (The menu ports are the relay's.)
mux_hello2:
        ldx #4
_h      lda hl_head,x
        sta txbuf,x
        dex
        bpl _h
        lda mux_nodes
        sta txbuf+3
        ldx #0
_hn     lda cf_hn,x             ; the host's name
        beq _he
        sta txbuf+6,x
        inx
        cpx #24
        bcc _hn
_he     stx txbuf+5
        txa
        clc
        adc #6
        sta hl_p                ; where the first board starts
        lda bd_na               ; one board per active board of the boards list (one when there is no list)
        bne _nb
        lda #1
_nb     sta hl_nb
        sta txbuf+4
        lda #0
        sta hl_k
_bl     lda bd_na
        beq _o1
        ldy hl_k
        lda bd_ai,y
        jsr ctx_go              ; the board's own name and ports
_o1     jsr hello_one
        sta hl_p
        inc hl_k
        lda hl_k
        cmp hl_nb
        bcc _bl
        lda bd_na
        beq _rt
        lda con_bd              ; the console's board is the one in the core again
        jsr ctx_go
_rt     lda hl_p
        sta hl_len
        clc
        rts

; hello_one: one board of the hello at hl_p (its ports, its name), A = where the next one goes
hello_one:
        ldx hl_p
        lda #0                  ; no own ports unless VIA=O
        sta txbuf,x
        sta txbuf+1,x
        sta txbuf+2,x
        sta txbuf+3,x
        lda cf_via
        cmp #'O'
        bne _nm
        lda #<cf_tp
        ldy #>cf_tp
        ldx hl_p
        jsr hl_port
        lda #<cf_sp
        ldy #>cf_sp
        ldx hl_p
        inx
        inx
        jsr hl_port
_nm     lda hl_p
        clc
        adc #5
        tax                     ; the name goes after the ports and its length
        ldy #0
_c      lda cf_name,y
        beq _e
        sta txbuf,x
        inx
        iny
        cpy #24
        bcc _c
_e      sty hl_n
        lda #0                  ; Busy and Offline: none (the relay's own)
        sta txbuf,x
        sta txbuf+1,x
        inx
        inx
        ldy hl_p
        lda hl_n
        sta txbuf+4,y           ; the name's length
        txa
        rts
hl_head .byte $FF, 3, 2, 0, 1

; hl_port: A/Y = a port as text, X = where its two bytes (high first) go in txbuf; empty or odd text gives 0 (none)
hl_port sta ZP_STR
        sty ZP_STR+1
        stx hl_x
        lda #0
        sta cf_v
        sta cf_v+1
        ldy #0
_d      lda (ZP_STR),y
        beq _dn
        sec
        sbc #'0'
        cmp #10
        bcs _dn
        sta cf_ch
        lda cf_v                ; v = v*10 + digit
        sta cf_t
        lda cf_v+1
        sta cf_t+1
        asl cf_v
        rol cf_v+1
        asl cf_v
        rol cf_v+1
        asl cf_v
        rol cf_v+1
        asl cf_t
        rol cf_t+1
        clc
        lda cf_v
        adc cf_t
        sta cf_v
        lda cf_v+1
        adc cf_t+1
        sta cf_v+1
        clc
        lda cf_v
        adc cf_ch
        sta cf_v
        bcc _nx
        inc cf_v+1
_nx     iny
        cpy #5
        bcc _d
_dn     ldx hl_x
        lda cf_v+1
        sta txbuf,x
        lda cf_v
        sta txbuf+1,x
        rts
hl_x    .byte 0
hl_p    .byte 0
hl_nb   .byte 0
hl_k    .byte 0
hl_n    .byte 0

