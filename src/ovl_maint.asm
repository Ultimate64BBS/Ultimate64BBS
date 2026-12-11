; ovl_maint.asm - the nightly maintenance (see docs/maintenance.md)
;
; Called with ovl_op:
;   1  a new minute began (clock_tick in board.asm): at the hour set in LOCAL/MAINT.CFG (HOUR=4, default) the
;      log files older than LOGDAYS (default 30, at least 7) are deleted, a few at a time (mt_more says that some may be left)
;   2  the sysop typed MAINT: the same now; the answer is left in v108 (put_v108)
;   3  the paging sound: one frame of the tune for every jiffy (pg_tick in board.asm); see sd_entry below
;   4  at start: read the BOARD= lines of the machine file into bd_tab (folder and flags only; the names are for F3) and list the
;      active boards in bd_ai (bd_na of them). C=1: no machine file or no board in it.
;   5  the board bd_sel is made the current one: dos_prof and cf_prof are its folder; cf_name, cf_via, cf_tp, cf_sp and cf_col are what its BBS.CFG
;      says (the defaults for what it does not say). C=1: its folder is not there.
;  12  the prompt in an area as a breadcrumb (area_prompt in board.asm; it was in MENU.OVL)
;  11  the board's colour palette: the section PALETTE (ANSI) and PALETTEP (PETSCII) of PALETTE.TXT (the board's LOCAL, else SYSTEM), lines like "t=6 PTEXT": a role
;      letter g-z, =, a colour 0-9 a-f (the name after it is for people), into pal_tab (20 ANSI values, 20 PETSCII ones). A role that is missing is 0.
; Nothing else is touched. No caller is sent away: deleting a few files takes a moment.
; LOCAL/MAINT.CFG: lines HOUR=n and LOGDAYS=n (other lines are ignored).

        .enc "none"
OVL_BASE = $E000
MB       = $EE00                ; the config text, then the page of the log folder's names (255 bytes)
NB       = $EF00                ; one name
MT_MAX   = 10                   ; files deleted in one go
BD_MAX   = 4                    ; the boards table (uiutil.inc has the same constants)
BD_REC   = 67
BD_PATH  = 25
BD_FLG   = 66

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp mt_entry

mt_entry
        lda ovl_op
        cmp #11
        beq pal_load            ; 11: the board's palette
        cmp #12
        bne _n12
        jmp mp_run              ; 12: the prompt in an area (the core's area_prompt)
_n12
        cmp #3
        beq sd_entry            ; 3: the paging sound (below, it was SOUND.OVL)
        cmp #8
        beq bs_say8             ; 8: the boot console tells board bd_sel's number and folder
        cmp #7
        beq pk_toggle           ; 7: F1 during a local call (the status peek on and off)
        cmp #6
        beq mux_hello2          ; 6: the relay hello for every active board (below)
        cmp #5
        beq bs_entry            ; 5: board bd_sel becomes the one the core serves (its folder, name and relay settings)
        cmp #4
        beq bb_entry            ; 4: the boards list at start (the machine file's BOARD= lines into bd_tab, the active ones into bd_ai)
        sta mt_op
        cmp #2
        bne _nm
        lda #0
        sta bi_gstr + 19 * 32   ; MAINT typed: the EAMSG screen shows v119 in green before the text, and v119 still holds the WHO list's module of port 2 ("Main")
_nm     jsr mt_main
        clc
        rts

; pal_load: ovl_op 11 (start-up, F5 and R, for the board that is current)
pal_load:
        ldx #39
        lda #0
_z      sta pal_tab,x
        dex
        bpl _z
        ldx #0                  ; ANSI: the section PALETTE, into pal_tab
        jsr pl_one
        ldx #20                 ; PETSCII: PALETTEP, into pal_tab+20
        jsr pl_one
        clc
        rts
; pl_fetch: PALETTE.TXT into the transient buffer: the board's own (LOCAL), else the shipped one (SYSTEM). C=1: neither is there.
pl_fetch:
        ldx #10
_fn     lda pl_fn,x
        sta sc_name,x
        dex
        bpl _fn
        lda #11
        sta sc_nlen
        lda #0
        sta sc_dlen2            ; (no module folder: MODULES itself)
        sta sc_mods             ; (screen rules: the board's LOCAL first, then SYSTEM)
        jsr scr_dyn
_fd     rts
pl_one  stx pl_i                ; (the offset in pal_tab: 0 ANSI, 20 PETSCII)
        jsr pl_fetch
        bcs _x
        ldy #7                  ; the name PALETTE (ANSI) or PALETTEP (PETSCII)
        ldx pl_i
        beq _nm
        iny
_nm     sty sc_nlen
_c      lda pl_nm-1,y
        sta sc_name-1,y
        dey
        bne _c
        jsr sect_find
        bcs _x
        lda ms_lo
        sta ZP_STR
        lda ms_hi
        sta ZP_STR+1
        ldy #0
        sty pl_pc
_w      jsr pl_next
        bcs _x
        cmp #'='
        beq _eq
        sta pl_pc               ; (the letter before the = is the role)
        bne _w
_eq     jsr pl_next             ; the colour after the =
        bcs _x
        jsr mc_hexval
        and #15
        pha
        lda pl_pc
        and #$DF                ; the letter g-z (either case) is the role: g is the first of the 20
        sec
        sbc #'G'
        cmp #20
        bcs _sk
        clc
        adc pl_i
        tax
        pla
        sta pal_tab,x
        jmp _w
_sk     pla
        jmp _w
_x      rts
pl_next lda ms_len_lo           ; the next byte of the section (C=1: none left)
        ora ms_len_hi
        beq _e
        lda ms_len_lo
        bne _d
        dec ms_len_hi
_d      dec ms_len_lo
        lda (ZP_STR),y
        inc ZP_STR
        bne _k
        inc ZP_STR+1
_k      clc
        rts
_e      sec
        rts
pl_i    .byte 0
pl_pc   .byte 0
pl_nm   .text "PALETTEP"
pl_fn   .text "PALETTE.TXT"

mt_main lda clk_ok
        bne _ck
        lda mt_op               ; no clock
        cmp #2
        bne _x
        lda #<m_noclk
        ldy #>m_noclk
        jmp put_v108
_ck     jsr mt_cfg
        lda mt_op
        cmp #2
        beq _go
        lda mt_more
        bne _go
        jsr mt_hnow
        cmp mt_hour
        bne _x
        lda clk_buf+12
        cmp mt_day
        bne _new
        lda clk_buf+13
        cmp mt_day+1
        beq _x
_new    lda clk_buf+12
        sta mt_day
        lda clk_buf+13
        sta mt_day+1
_go     jsr mt_prune
        lda mt_op
        cmp #2
        beq _lg
        lda #0
        sta cur                 ; (between two nodes: the log line says N0, not the node that happened to be last)
_lg     lda mt_del
        beq _done
        lda #1
        sta mt_more
        lda #<ev_mt
        ldy #>ev_mt
        jsr log_sys
        lda mt_op
        cmp #2
        bne _x
        lda #<m_del
        ldy #>m_del
        jmp put_v108
_done   lda #0
        sta mt_more
        lda mt_op
        cmp #2
        bne _x
        lda #<m_none
        ldy #>m_none
        jmp put_v108
_x      rts

; the clock hour 0-23
mt_hnow lda clk_buf+15
        sec
        sbc #'0'
        asl a
        sta mt_t
        asl a
        asl a
        clc
        adc mt_t
        sta mt_t
        lda clk_buf+16
        sec
        sbc #'0'
        clc
        adc mt_t
        rts

; mt_cfg: mt_hour and mt_days from LOCAL/MAINT.CFG (the defaults when it is not there)
mt_cfg  lda #4
        sta mt_hour
        lda #30
        sta mt_days
        lda #<n_mcd
        ldy #>n_mcd
        jsr dos_dir
        bcs _r
        lda #DA_READ
        ldx #<n_mcf
        ldy #>n_mcf
        jsr dos_open
        bcs _r
        lda #60
        ldx #0
        jsr dos_read
        ldy uci_resp_len
        cpy #60
        bcc _ln
        ldy #60
_ln     sty mt_t
        ldx #0
_cp     cpx mt_t
        bcs _z
        lda uci_resp,x
        sta MB,x
        inx
        bne _cp
_z      lda #0
        sta MB,x
        jsr dos_close
        ldx #0
_line   lda MB,x
        beq _end
        and #$DF
        ldy #0
        cmp #'H'
        beq _k
        iny
        cmp #'L'
        bne _sk
_k      sty mt_k
_eq     inx
        lda MB,x
        beq _end
        cmp #'='
        bne _eq
        lda #0
        sta mt_v
_dg     inx
        lda MB,x
        sec
        sbc #'0'
        cmp #10
        bcs _dn
        sta mt_t
        lda mt_v
        asl a
        sta mt_u
        asl a
        asl a
        clc
        adc mt_u
        clc
        adc mt_t
        sta mt_v
        jmp _dg
_dn     ldy mt_k
        lda mt_v
        sta mt_hour,y
_sk     lda MB,x
        beq _end
        inx
        cmp #10
        bne _sk
        beq _line
_end    lda mt_days
        cmp #7
        bcs _r
        lda #7                  ; (a typo must not delete everything)
        sta mt_days
_r      rts

; mt_prune: delete up to MT_MAX old log files; mt_del = how many
mt_prune
        lda #0
        sta mt_del
        ldx #4                  ; today
        jsr mt_clkdn
        lda mt_r
        sta mt_tl
        lda mt_r+1
        sta mt_th
        lda #<n_mlog
        ldy #>n_mlog
        jsr dos_dir
        bcs _out
        lda #$13
        jsr mt_c
        bcs _out
        lda #$14
        jsr mt_c
        bcs _out
        ldx uci_resp_len
        lda uci_resp_len+1
        beq _l
        ldx #255
_l      stx mt_len
        ldy #0
_cp     cpy mt_len
        bcs _go
        lda uci_resp,y
        sta MB,y
        iny
        bne _cp
_go     ldx #0
_ent    cpx mt_len
        bcs _out
        lda MB,x                ; the attribute byte
        sta mt_at
        inx
        ldy #0
_nm     cpx mt_len
        bcs _nz
        lda MB,x
        cmp #$21                ; the next attribute byte (or a separator) ends the name
        bcc _nz
        cpy #12
        bcs _ns
        sta NB,y
        iny
_ns     inx
        bne _nm
_nz     lda #0
        sta NB,y
        stx mt_x
        lda mt_at
        and #$10
        bne _next               ; a folder
        cpy #12
        bne _next               ; YYYYMMDD.TXT
        lda NB+8
        cmp #'.'
        bne _next
        ldy #7
_dd     lda NB,y
        sec
        sbc #'0'
        cmp #10
        bcs _next
        dey
        bpl _dd
        ldy #11                 ; .TXT
_ex     lda NB,y
        ora #$20                ; any case: .TXT or .txt
        cmp mt_txt-8,y
        bne _next
        dey
        cpy #8
        bcs _ex
        lda NB                  ; 20yy only
        cmp #'2'
        bne _next
        lda NB+1
        cmp #'0'
        bne _next
        jsr mt_age              ; C=1: old enough
        bcc _next
        jsr mt_del1
        inc mt_del
        lda mt_del
        cmp #MT_MAX
        bcs _out
_next   ldx mt_x
        jmp _ent
_out    rts

; mt_age: the file NB = YYYYMMDD.TXT: C=1 when it is more than mt_days older than today
mt_age  ldx #0
        lda #<NB
        sta ZP_STR
        lda #>NB
        sta ZP_STR+1
        lda NB+2
        sec
        sbc #'0'
        asl a
        sta mt_t
        asl a
        asl a
        clc
        adc mt_t
        sta mt_t
        lda NB+3
        sec
        sbc #'0'
        clc
        adc mt_t
        sta mt_y
        lda NB+4
        sec
        sbc #'0'
        asl a
        sta mt_t
        asl a
        asl a
        clc
        adc mt_t
        sta mt_t
        lda NB+5
        sec
        sbc #'0'
        clc
        adc mt_t
        sta mt_m
        lda NB+6
        sec
        sbc #'0'
        asl a
        sta mt_t
        asl a
        asl a
        clc
        adc mt_t
        sta mt_t
        lda NB+7
        sec
        sbc #'0'
        clc
        adc mt_t
        sta mt_dd
        jsr mt_dn
        lda mt_tl               ; today - file
        sec
        sbc mt_r
        sta mt_r
        lda mt_th
        sbc mt_r+1
        sta mt_r+1
        bcc _no                 ; in the future
        lda mt_r+1
        bne _yes
        lda mt_r
        cmp mt_days
        beq _no
        bcs _yes
_no     clc
        rts
_yes    sec
        rts

; mt_clkdn: the day number of the clock's date (clk_buf: "Sat 2026/11/28 ...") into mt_r
mt_clkdn
        lda clk_buf+6
        sec
        sbc #'0'
        asl a
        sta mt_t
        asl a
        asl a
        clc
        adc mt_t
        sta mt_t
        lda clk_buf+7
        sec
        sbc #'0'
        clc
        adc mt_t
        sta mt_y
        lda clk_buf+9
        sec
        sbc #'0'
        asl a
        sta mt_t
        asl a
        asl a
        clc
        adc mt_t
        sta mt_t
        lda clk_buf+10
        sec
        sbc #'0'
        clc
        adc mt_t
        sta mt_m
        lda clk_buf+12
        sec
        sbc #'0'
        asl a
        sta mt_t
        asl a
        asl a
        clc
        adc mt_t
        sta mt_t
        lda clk_buf+13
        sec
        sbc #'0'
        clc
        adc mt_t
        sta mt_dd
; mt_dn: days since 1 Jan 2000 (up to a constant) of mt_y (0-99), mt_m (1-12), mt_dd -> mt_r
mt_dn   lda #0
        sta mt_r
        sta mt_r+1
        ldx mt_y
        beq _y0
_yl     lda mt_r
        clc
        adc #<365
        sta mt_r
        lda mt_r+1
        adc #>365
        sta mt_r+1
        dex
        bne _yl
_y0     lda mt_y                ; the leap days of the years before: (y + 3) / 4
        clc
        adc #3
        lsr a
        lsr a
        clc
        adc mt_r
        sta mt_r
        bcc _m
        inc mt_r+1
_m      lda mt_m
        beq _mx
        cmp #13
        bcs _mx
        sec
        sbc #1
        asl a
        tax
        lda mt_cum,x
        clc
        adc mt_r
        sta mt_r
        lda mt_cum+1,x
        adc mt_r+1
        sta mt_r+1
        lda mt_y                ; a leap year after February
        and #3
        bne _mx
        lda mt_m
        cmp #3
        bcc _mx
        inc mt_r
        bne _mx
        inc mt_r+1
_mx     lda mt_r
        clc
        adc mt_dd
        sta mt_r
        bcc _r
        inc mt_r+1
_r      rts

; mt_del1: delete the file NB in the log folder
mt_del1 lda #<NB
        sta ZP_STR
        lda #>NB
        sta ZP_STR+1
        lda #$01
        sta dos_hdr
        lda #$09
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jmp dos_send

; mt_c: the DOS command in A without data ($13 open the folder, $14 read it)
mt_c    sta dos_hdr+1
        lda #$01
        sta dos_hdr
        lda #2
        sta dos_hl
        lda #0
        sta dos_dn
        sta dos_dn+1
        jmp dos_send

mt_txt  .text ".txt"                ; (compared in lower case)
mt_cum  .word 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334

n_mcd   .text "PROF", 0
n_mcf   .text "MAINT.CFG", 0
n_mlog  .text "PROF/LOG", 0
ev_mt   .text "MAINT OLD LOGS DELETED", 0
m_del   .text "Old logs deleted.", 0
m_none  .text "No old logs to delete.", 0
m_noclk .text "Clock not available.", 0

mt_op   .byte 0
mt_hour .byte 4                 ; (mt_hour and mt_days must stay together: mt_cfg indexes them)
mt_days .byte 30
mt_k    .byte 0
mt_v    .byte 0
mt_u    .byte 0
mt_t    .byte 0
mt_y    .byte 0
mt_m    .byte 0
mt_dd   .byte 0
mt_r    .word 0
mt_tl   .byte 0
mt_th   .byte 0
mt_del  .byte 0
mt_len  .byte 0
mt_at   .byte 0
mt_x    .byte 0

; ---- the paging sound: one frame of the tune for every call (pg_tick). The tune is LOCAL/STORE/PAGE.SEQ, read into REU bank 10
; at start-up by INIT.OVL (sd_load); a frame: N, then N pairs (SID register, value); $FF ends the tune. sd_ptr (core) is where the next frame is.
SD_BANK  = 10
sd_entry
        lda sd_ptr              ; the frame (51 bytes at most) from the REU
        sta reu_off
        lda sd_ptr+1
        cmp #$FF
        beq _done               ; (played twice: silent until the next page)
        and #$7F                ; (bit 7 = the second time through)
        sta reu_off+1
        lda #SD_BANK
        sta reu_bank
        lda #<sd_buf
        sta reu_c64
        lda #>sd_buf
        sta reu_c64+1
        lda #51
        sta reu_len
        lda #0
        sta reu_len+1
        ldx bk_off              ; (the tune of the board of the caller who is paging: its REU bank 10 + the board's offset)
        lda sd_bk
        sta bk_off
        lda #RC_FETCH
        jsr reu_do
        stx bk_off
        lda sd_buf
        cmp #$FF
        beq _end
        cmp #26
        bcs _end                ; (not a frame: from the start again)
        sta sd_n
        ldy #1
_w      lda sd_n
        beq _adv
        dec sd_n
        ldx sd_buf,y            ; the register
        lda sd_buf+1,y          ; and its value
        sta $D400,x
        iny
        iny
        bne _w
_adv    tya                     ; the next frame follows this one
        clc
        adc sd_ptr
        sta sd_ptr
        bcc _d
        inc sd_ptr+1
_d      clc
        rts
_end    lda #0
        sta sd_ptr
        lda sd_ptr+1
        bmi _stop
        lda #$80                ; the tune starts again, once
        sta sd_ptr+1
        clc
        rts
_stop   lda #0                  ; the second time ends it: about 12 seconds in all
        sta $D418
        lda #$FF
        sta sd_ptr+1
_done   clc
        rts
sd_n    .byte 0
sd_buf  .fill 52, 0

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

; ---- op 7: the status peek during a local call (it was in board.asm; peek, peek_col, peek_row and pk_buf stay there)
; F1 during a local call: save the screen, show the status; F1 again puts the screen back
pk_toggle:
        lda peek
        bne _back
        lda #RC_STASH           ; the console's screen and colors go to the REU (the status screen is loaded into TR_BASE: a copy there would be lost)
        jsr peek_xfer
        jsr peek_state
        lda $D3
        sta peek_col
        lda $D6
        sta peek_row
        lda #1
        sta peek
        sta stat_dirty
        lda #$93
        jsr CHROUT
        clc
        rts
_back   lda #RC_FETCH
        jsr peek_xfer
        jsr peek_state          ; (the status screen ran on node 0: its state and registers are put back)
        lda #0
        sta peek
        lda peek_row
        sta st_goto
        lda peek_col
        sta st_gcol
        jsr cur_goto
        clc
        rts
; peek_xfer: A = RC_STASH or RC_FETCH: the screen ($0400) and the color RAM ($D800) of the console, REU bank 0 from $8000
peek_xfer:
        pha
        lda #<$0400
        sta reu_c64
        lda #>$0400
        sta reu_c64+1
        lda #0
        sta reu_off
        lda #$80
        sta reu_off+1
        lda #RB_SYSTEM
        sta reu_bank
        lda #<1000
        sta reu_len
        lda #>1000
        sta reu_len+1
        pla
        pha
        jsr reu_do
        lda #<$D800
        sta reu_c64
        lda #>$D800
        sta reu_c64+1
        lda #$84
        sta reu_off+1
        pla
        jmp reu_do
; peek_state: node 0's session state, which the status screen overwrites: the first call (the peek starts) keeps it, the second puts it back
pk_sv   .macro
        lda \1
        sta pk_buf+\2
        .endm
pk_ld   .macro
        lda pk_buf+\2
        sta \1
        .endm
peek_state:
        lda peek
        bne _put
        #pk_sv bstate, 0
        #pk_sv mc_state, 1
        #pk_sv mc_col, 2
        #pk_sv mc_flags, 3
        #pk_sv mc_indent, 4
        #pk_sv mc_inword, 5
        #pk_sv mc_kol, 6
        #pk_sv mc_pdir, 7
        #pk_sv mc_width, 8
        #pk_sv mc_olen, 9
        #pk_sv mc_ests, 10
        lda #RC_STASH
        jmp pk_regs
_put    #pk_ld bstate, 0
        #pk_ld mc_state, 1
        #pk_ld mc_col, 2
        #pk_ld mc_flags, 3
        #pk_ld mc_indent, 4
        #pk_ld mc_inword, 5
        #pk_ld mc_kol, 6
        #pk_ld mc_pdir, 7
        #pk_ld mc_width, 8
        #pk_ld mc_olen, 9
        #pk_ld mc_ests, 10
        lda #RC_FETCH
pk_regs pha                     ; the 64 registers of node 0 (the screens' own), REU bank 0 at $8800
        lda #<(RG_HI * 256)
        sta reu_c64
        lda #>(RG_HI * 256)
        sta reu_c64+1
        lda #0
        sta reu_off
        lda #$88
        sta reu_off+1
        lda #RB_SYSTEM
        sta reu_bank
        lda #64
        sta reu_len
        lda #0
        sta reu_len+1
        pla
        jmp reu_do

; mp_run (op 12): the prompt in an area as a breadcrumb: [P-Files/Games]: put at TR_BASE, ms_ points to it.
; The chain is the areas from the one the main menu opened down to this one; each shows its title (ar_title
; looks in the table of the area of node cur, so n_area is set to each area in turn and put back).
mp_run:
        jsr mp_fb
        jmp mp_run2
; mp_fb: the bundle of MAIN's MODULE.TXT into the transient buffer (mp_bn = its length, mp_hb = 1; 0: none)
mp_fb:
        lda #SCR_PROMPT         ; the parts of the prompt are its sections APO (open), APS (between two areas), APC (close)
        sta which
        tax
        lda mod_tab,x
        tax
        lda bund_ok,x
        beq _nb
        lda bund_llo,x
        sta reu_len
        sta mp_bn
        lda bund_lhi,x
        sta reu_len+1
        sta mp_bn+1
        jsr bund_reu
        lda #RC_FETCH
        jsr reu_do
        lda #1
        sta mp_hb
        rts
_nb     lda #0
        sta mp_hb
        rts
mp_run2 ldx cur
        lda n_area,x
        sta mp_a
        ldy #0
_c      sta mp_ch,y             ; this area, its parent, ... up to the first one
        iny
        tax
        lda ar_par,x
        bne _c
        sty mp_k
        lda #<MENU_BUF
        sta mp_o
        lda #>MENU_BUF
        sta mp_o+1
        ldx #0
        jsr mp_part
_lp     dec mp_k
        ldx mp_k
        lda mp_ch,x
        ldx cur
        sta n_area,x
        jsr ar_title
        lda al_rl
        ldy al_y
        jsr mp_title
        lda mp_k
        beq _end
        ldx #1
        jsr mp_part
        jmp _lp
_end    ldx cur
        lda mp_a
        sta n_area,x
        lda n_fold,x            ; in a folder: its title (bi_name of the node) comes last, after those of the folders it is in
        beq _nf
        jsr mp_stk
        ldx #1
        jsr mp_part
        lda cur
        asl a
        asl a
        asl a
        asl a
        adc cur
        adc #<bi_name
        pha
        lda #>bi_name
        adc #0
        tay
        pla
        jsr mp_title
_nf     ldx #2
        jsr mp_part
        lda #<MENU_BUF
        sta ms_lo
        lda #>MENU_BUF
        sta ms_hi
        lda mp_o
        sec
        sbc #<MENU_BUF
        sta ms_len_lo
        lda mp_o+1
        sbc #>MENU_BUF
        sta ms_len_hi
        clc
        rts

; mp_stk: the titles of the folders on the stack of the node (AREALST.OVL: REU bank LST_BANK + 1, page bk_off * 4 + 48 + node), each after a separator
mp_fio  pha                     ; A = the REU command, X = the offset in the page, Y = the length, reu_c64 set
        stx reu_off
        sty reu_len
        lda #0
        sta reu_len+1
        lda bk_off
        asl a
        asl a
        clc
        adc #48
        adc cur
        sta reu_off+1
        lda #LST_BANK + 1
        sta reu_bank
        pla
        jmp reu_do
mp_stk  lda #<mp_d
        sta reu_c64
        lda #>mp_d
        sta reu_c64+1
        lda #RC_FETCH
        ldx #0
        ldy #1
        jsr mp_fio
        lda #18                 ; the title of the first entry: offset 1 + 17 (34 for each entry)
        sta mp_i
_sl     lda mp_d
        beq _sd
        dec mp_d
        ldx #1
        jsr mp_part
        lda #<mp_tb
        sta reu_c64
        lda #>mp_tb
        sta reu_c64+1
        lda #RC_FETCH
        ldx mp_i
        ldy #17
        jsr mp_fio
        lda mp_i
        clc
        adc #34
        sta mp_i
        lda #<mp_tb
        ldy #>mp_tb
        jsr mp_title
        jmp _sl
_sd     rts
mp_d    .byte 0
mp_i    .byte 0
mp_tb   = sd_buf              ; (17 bytes of a buffer another op uses)

; mp_put: AY = a zero ended text, appended at mp_o
mp_put  sta ZP_STR
        sty ZP_STR+1
        lda mp_o
        sta ZP_RG
        lda mp_o+1
        sta ZP_RG+1
        ldy #0
_p      lda (ZP_STR),y
        beq _d
        sta (ZP_RG),y
        iny
        bne _p
_d      tya
        clc
        adc mp_o
        sta mp_o
        bcc _x
        inc mp_o+1
_x      rts

; mp_part: X = 0 open, 1 between, 2 close, 3 before the number of a title "(n) name", 4 before its name -> the section APO/APS/APC/APN/APT of the bundle appended at mp_o; none: the plain text
mp_part:
        stx mp_x
        lda mp_hb
        beq _d
        lda #'A'
        sta sc_name
        lda #'P'
        sta sc_name+1
        lda mp_ltr,x
        sta sc_name+2
        lda #3
        sta sc_nlen
        lda #<TR_BASE
        sta ms_lo
        lda #>TR_BASE
        sta ms_hi
        lda mp_bn
        sta ms_len_lo
        lda mp_bn+1
        sta ms_len_hi
        jsr sect_find
        bcs _d
        jmp mp_cpy
_d      ldx mp_x
        lda mp_dl,x
        ldy #>mp_dt
        jmp mp_put
mp_ltr  .byte 'O', 'S', 'C', 'N', 'T'
mp_dl   .byte <mp_dt, <mp_dt+4, <mp_dt+6, <mp_dt+9, <mp_dt+11
        .align 16
mp_dt   .byte $19, 'n', '1', 0, '/', 0, ':', ' ', 0, '(', 0, ')', ' ', 0
mp_x    .byte 0
mp_hb   .byte 0
mp_bn   .word 0
; mp_cpy: the section at ms_ is copied to mp_o (mp_o moves behind it)
mp_cpy  lda ms_lo
        sta ZP_STR
        lda ms_hi
        sta ZP_STR+1
        lda mp_o
        sta ZP_RG
        lda mp_o+1
        sta ZP_RG+1
        ldy #0
_c      lda ms_len_lo
        ora ms_len_hi
        beq _e
        lda (ZP_STR),y
        sta (ZP_RG),y
        inc ZP_STR
        bne _a
        inc ZP_STR+1
_a      inc ZP_RG
        bne _b
        inc ZP_RG+1
_b      lda ms_len_lo
        bne _f
        dec ms_len_hi
_f      dec ms_len_lo
        jmp _c
_e      lda ZP_RG
        sta mp_o
        lda ZP_RG+1
        sta mp_o+1
        rts
mp_ch   .fill 8, 0
mp_a    .byte 0
mp_k    .byte 0
mp_o    .word 0

; mp_title: AY = the title of an area, appended at mp_o. A title of the form "(n) name" is put out as "(", the section APN, the digits,
; the section APT (default ") "), the name; the sections colour the number and the name. Any other title goes out as it is.
mp_title:
        sta mp_tp
        sty mp_tp+1
        jsr mp_zs
        ldy #0
        lda (ZP_STR),y
        cmp #'('
        bne _pl
        iny
_dg     lda (ZP_STR),y
        cmp #')'
        beq _nm
        cmp #'0'
        bcc _pl
        cmp #':'
        bcs _pl
        iny
        cpy #6
        bcc _dg
_pl     lda mp_tp
        ldy mp_tp+1
        jmp mp_put
_nm     cpy #2                  ; (at least one digit)
        bcc _pl
        sty mp_y
        ldx #3
        jsr mp_part
        jsr mp_zs
        ldy #1
_cd     lda (ZP_STR),y
        cmp #')'
        beq _cz
        sta mp_nb-1,y
        iny
        bne _cd
_cz     lda #0
        sta mp_nb-1,y
        lda #<mp_nb
        ldy #>mp_nb
        jsr mp_put
        ldx #4
        jsr mp_part
        jsr mp_zs
        ldy mp_y
        iny
        lda (ZP_STR),y
        cmp #' '
        bne _nn
        iny
_nn     tya
        clc
        adc mp_tp
        pha
        lda mp_tp+1
        adc #0
        tay
        pla
        jmp mp_put
mp_zs   lda mp_tp
        sta ZP_STR
        lda mp_tp+1
        sta ZP_STR+1
        rts
mp_tp   .word 0
mp_y    .byte 0
mp_nb   .fill 6, 0
