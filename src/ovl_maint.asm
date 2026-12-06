; ovl_maint.asm - the nightly maintenance (see docs/maintenance.md)
;
; Called with ovl_op:
;   1  a new minute began (clock_tick in board.asm): at the hour set in LOCAL/DATA/MAINT.CFG (HOUR=4, default) the
;      log files older than LOGDAYS (default 30, at least 7) are deleted, a few at a time (mt_more says that some may be left)
;   2  the sysop typed MAINT: the same now; the answer is left in v108 (put_v108)
;   3  the paging sound: one frame of the tune for every jiffy (pg_tick in board.asm); see sd_entry below
; Nothing else is touched. No caller is sent away: deleting a few files takes a moment.
; LOCAL/DATA/MAINT.CFG: lines HOUR=n and LOGDAYS=n (other lines are ignored).

        .enc "none"
OVL_BASE = $E000
MB       = $EE00                ; the config text, then the page of the log folder's names (255 bytes)
NB       = $EF00                ; one name
MT_MAX   = 10                   ; files deleted in one go

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp mt_entry

mt_entry
        lda ovl_op
        cmp #3
        beq sd_entry            ; 3: the paging sound (below, it was SOUND.OVL)
        sta mt_op
        jsr mt_main
        clc
        rts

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

; mt_cfg: mt_hour and mt_days from LOCAL/DATA/MAINT.CFG (the defaults when it is not there)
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

mt_txt  .text ".TXT"
mt_cum  .word 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334

n_mcd   .text "PROF/DATA", 0
n_mcf   .text "MAINT.CFG", 0
n_mlog  .text "PROF/DATA/LOG", 0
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

; ---- the paging sound: one frame of the tune for every call (pg_tick). The tune is LOCAL/DATA/STORE/PAGE.SEQ, read into REU bank 10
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
        lda #RC_FETCH
        jsr reu_do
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
