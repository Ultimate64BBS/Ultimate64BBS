; log.asm - the system log: LOG/YYYYMMDD.TXT in the board's folder, one line an event
;
;   21:30:12 N2 LOGON Tester
;
; log_init   make the folder LOG (once, at start-up)
; log_event  A/Y = the event text (zero ended); the line gets node cur and its handle
; log_sys    the same without a handle
; The file is found with the DOS target (size, then write at the end). A log that fails
; is never allowed to disturb the board: every error just drops the line.

; lg_line: 72 bytes at $F91A, see bss.inc
lg_len     .byte 0
lg_fn      .fill 13
lg_h       .byte 0
lg_ep      .word 0
n_log      .text "PROF/DATA/LOG", 0
n_logd     .text "PROF/DATA", 0
n_logl     .text "PROF", 0
n_nolog    .text "NOCLOCK.TXT", 0
n_nolt     .text "--:--:--"

        .section init
n_modl  .text "PROF/MODULES", 0
n_mara  .text "PROF/MODULES/AREAS", 0     ; the folders of the sub-areas (ar_dir)
log_init:
        lda #<n_logl
        ldy #>n_logl
        jsr dos_mkdir
        lda #<n_modl
        ldy #>n_modl
        jsr dos_mkdir
        lda #<n_mara
        ldy #>n_mara
        jsr dos_mkdir
        lda #<n_logd
        ldy #>n_logd
        jsr dos_mkdir
        lda #<n_log
        ldy #>n_log
        jsr dos_mkdir
        lda JIFFY               ; read the clock now so the first line has the date
        sec
        sbc #60
        sta clk_last
        jsr clock_tick
        lda #<ev_start
        ldy #>ev_start
        ldx #0
        stx cur
        jmp log_sys
        .send

log_sys:
        ldx #0
        beq lg_go
log_event:
        ldx #1
lg_go:
        stx lg_h
        sta lg_ep
        sty lg_ep+1
        ; the time
        ldx #0
        lda clk_ok
        beq _nt
_t      lda clk_buf+15,x
        sta lg_line,x
        inx
        cpx #8
        bcc _t
        bcs _tn
_nt     lda n_nolt,x
        sta lg_line,x
        inx
        cpx #8
        bcc _nt
_tn     lda #' '
        sta lg_line,x
        inx
        lda #'N'
        sta lg_line,x
        inx
        lda cur
        clc
        adc #'0'
        sta lg_line,x
        inx
        lda #' '
        sta lg_line,x
        inx
        lda lg_ep               ; the event
        sta ZP_STR
        lda lg_ep+1
        sta ZP_STR+1
        ldy #0
_e      lda (ZP_STR),y
        beq _ed
        sta lg_line,x
        inx
        iny
        cpy #24
        bcc _e
_ed     lda lg_h
        beq _end
        lda #' '
        sta lg_line,x
        inx
        lda cur                 ; the handle: this node's 17 byte slot
        asl a
        asl a
        asl a
        asl a
        clc
        adc cur
        tay
        lda #16
        sta lg_h
_h      lda bi_handle,y
        beq _end
        sta lg_line,x
        inx
        iny
        dec lg_h
        bne _h
_end    lda #13
        sta lg_line,x
        inx
        lda #10
        sta lg_line,x
        inx
        stx lg_len
        ; the file name: YYYYMMDD.TXT from the clock
        lda clk_ok
        beq _nof
        ldx #0
        ldy #4                  ; "SAT 2026/11/28": the year
_y      lda clk_buf,y
        sta lg_fn,x
        inx
        iny
        cpy #8
        bcc _y
        lda clk_buf+9
        sta lg_fn,x
        inx
        lda clk_buf+10
        sta lg_fn,x
        inx
        lda clk_buf+12
        sta lg_fn,x
        inx
        lda clk_buf+13
        sta lg_fn,x
        inx
        ldy #0
_x      lda _txt,y
        sta lg_fn,x
        inx
        iny
        cpy #5
        bcc _x
        lda #<lg_fn
        ldy #>lg_fn
        bne _write
_nof    lda #<n_nolog
        ldy #>n_nolog
_write  sta lg_ep
        sty lg_ep+1
        lda #<n_log
        ldy #>n_log
        jsr dos_dir
        bcs _out
        lda #0
        sta dos_pos
        sta dos_pos+1
        lda #DA_WRITE           ; the day's file, if it is there already
        ldx lg_ep
        ldy lg_ep+1
        jsr dos_open
        bcc _have
        lda #DA_CREATE          ; not yet: the first line of the day
        ldx lg_ep
        ldy lg_ep+1
        jsr dos_open
        bcs _out
        bcc _nos
_have   jsr dos_info            ; how long is it? (FILE_STAT does not find existing files, FILE_INFO does)
        lda uci_resp_len
        cmp #4
        bcc _clo
        lda uci_resp+2          ; (over 64 KB: stop logging into this file)
        ora uci_resp+3
        bne _clo
        lda uci_resp
        sta dos_pos
        lda uci_resp+1
        sta dos_pos+1
        ora dos_pos
        beq _nos
        jsr dos_seek
_nos    lda #<lg_line
        sta dos_dp
        lda #>lg_line
        sta dos_dp+1
        lda lg_len
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
_clo    jsr dos_close
_out    rts
_txt    .text ".TXT", 0
