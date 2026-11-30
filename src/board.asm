; ---------------------------------------------------------------------------
; board.asm - Ultimate64 BBS, the board program (64tass)
;
; BOARD_NODES nodes share one socket to the relay (mux.asm, host and port from the setup,
; default 192.168.1.2:6400). What a caller sees comes from the text files in the board's
; SYSTEXT folder, read through the UCI DOS target and run by the screen interpreter
; (mci.asm). The board runs with the KERNAL and BASIC ROMs banked out (kfree.asm).
; The screens, for example:
;     MAIN.ASC     the main menu (sent when the call connects, and for M)
;     PROMPT.ASC   the command prompt
;     BYE.ASC      shown for Q, then we hang up
;     UNKNOWN.ASC  any other key
;     ANSI.ASC, ASCII.ASC, CGFX.ASC   shown when the caller's terminal type is detected
; Each can have overrides, shown raw: NAME.ANS (ANSI callers), NAME.P40 / NAME.P80 (PETSCII),
; NAME.P80 (PETSCII, 80 columns, else NAME.P40); see docs/design.md.
; Edit those files and the new text shows up after the board is restarted
; (or press F5 for a reload). Telnet callers get ANSI, raw callers PETSCII.
; RUN/STOP + RESTORE quits (RUN/STOP alone ends a local call). The console shows the status screen
; (systext/status): the nodes and their callers, the date and time.
; ---------------------------------------------------------------------------

        .enc "none"
        .enc "pet"              ; console text: the mixed case character set ($0E)
        .cdef " @", $20
        .cdef "az", $41
        .cdef "AZ", $C1
        .enc "none"

CHROUT = con_putc       ; the board's own console, keyboard and clock: kfree.asm
GETIN  = con_getin
LINPRT = print_dec
ZP_STR = $F9
JIFFY  = $A2            ; low byte of the jiffy clock (TI), kept by kfree.asm

; BOARD_NODES, BUILD and BBSVER (the version text, for example "0.1.0") come from build.sh and release.py (-D)

; per node screen progress
        .include "states.asm"
MOD_COUNT  = 4

print   .macro
        lda #<\1
        ldy #>\1
        jsr print_str
.endm

        * = $0801
        .word _next, 10
        .byte $9e
        .text "2061"
        .byte 0
_next   .word 0
        .cerror * != 2061, "start must be at 2061 for the SYS"

; The per-node text buffers are RAM outside the program file (labels only, nothing is written to the PRG);
; start clears them. MENU_BUF ($A800-$AFFF) lies below.
        .virtual $B000
omsg        .fill 6 * 48            ; the message being typed, per node
inbox       .fill 6 * 48            ; the waiting message, per node (the receiver)
lbuf        .fill 6 * 17            ; the line being typed, per node (like bi_handle)
rg_name     .fill 6 * 17            ; the name chosen so far at New, per node (like lbuf)
rg_pw       .fill 6 * 17            ; the first password typed at New or PW, per node, ASCII
        .endv
TEXTBUF_END = $B400

start:
        ldx #0                  ; clear the text buffers ($B000-$B3FF)
        txa
_zb     sta $B000,x
        sta $B100,x
        sta $B200,x
        sta $B300,x
        inx
        bne _zb
        jsr ovl_reset
        jsr kf_boot             ; the ROMs go off: our own console, keyboard and clock
        lda #0
        sta mux_calls           ; (that page of RAM survives a reset: start counting from zero)
        lda $D020
        sta old_border
        lda $D021
        sta old_bg
        lda $0286
        sta old_ink
        lda #0
        sta $D020
        sta $D021
        lda #$0F
        sta $0286
        lda #$0E                ; upper/lower case character set, and Shift+C= may not change it
        jsr CHROUT
        lda #$08
        jsr CHROUT
        jsr banner
        jsr scr_init
        jsr dos_init            ; where the board's folder is on the SD card
        jsr log_init
        jsr cfg_load            ; BBS.CFG in the board's folder
        bcc _applied
        lda #OVL_SETUP
        jsr ovl_call            ; first run: no U64BBSCFG.SEQ yet, so ask
_applied jsr cfg_apply          ; relay host and port
        jsr banner
go:     jsr uci_detect          ; (setup comes back here after it restarts the link)
        bcc _found
        #print s_nouci
        jmp restore
_found  jsr reu_detect          ; a REU of 1 MB or more is required
        bcc _reu
        #print s_noreu
        jmp restore
_reu    jsr reu_header
        lda #1
        sta reu_ready
        jsr ovl_preload         ; the overlays into the REU now: a caller's command must never read a file for one
        bcc _ovok
        jmp restore
_ovok   jsr ur_load
        lda skip_load           ; coming back from setup with the same folder: the screens are still good
        bne _noscr
        jsr scr_init
        lda #OVL_INIT           ; every screen is read now, before callers arrive, and the command files (INIT.OVL)
        jsr ovl_call
_noscr  lda #0
        sta skip_load
        ldx #1                  ; what the screens may show for every node
_bi     lda #1
        sta bi_area_lo,x
        lda #0
        sta bi_area_hi,x
        sta bi_item_lo,x
        sta bi_item_hi,x
        sta bi_acct_lo,x
        sta bi_acct_hi,x
        sta bstate,x
        inx
        cpx #5
        bcc _bi
        lda JIFFY               ; read the clock at the first status screen
        sec
        sbc #60
        sta clk_last
        lda JIFFY
        sta sec_last
        lda #0
        sta clk_ok
        lda #1                  ; the frame first (without the "link down" note), then the link is tried
        sta link_up
        jsr status_now
        lda #0
        sta link_up
link:   jsr link_try            ; (also the way back after setup restarts the link)
        bcc _up
        jsr link_down           ; no relay: the board still runs, local logon works; retried from the loop
        jmp loop
_up     jsr link_ok

; --- main loop ---
loop:   lda busy_flag           ; a reload is waiting for the last caller to leave
        cmp #2
        bne _rq
        jsr rl_free
        bcc _rq
        jmp reload
_rq     jsr GETIN
        ldx local_on
        bne _lkey               ; a local session owns the keyboard
        cmp #$FD                ; RUN/STOP + RESTORE (RUN/STOP alone does not stop the board)
        beq quit
        cmp #$85                ; F1 = status screen on/off
        beq _f1
        cmp #$86                ; F3 = setup
        beq _f3
        cmp #$87                ; F5 = reload the systext screens
        beq _f5
        cmp #$88                ; F7 = local logon (node 0), like any telnet user
        bne _n7
        lda #0
        sta sysop_auto
        jmp local_start
_n7     cmp #$8C                ; F8 = log on as the sysop, no questions
        bne _nf
        lda #1
        ldx ur_n
        bne _s8
        lda #0                  ; nobody has registered: no sysop to log on, F8 takes the F7 path (he registers)
_s8     sta sysop_auto
        jmp local_start
_f1     jmp status_toggle
_f3     jmp setup
_f5     jmp reload
_nf     and #$7F
        ora #$20
        cmp #'r'                ; R = reload the systext screens
        bne _nk
        jmp reload
_lkey   cmp #$FD                ; RUN/STOP + RESTORE: the board quits, local call or not
        bne _lk1
        jmp quit
_lk1    cmp #$85                ; F1 during a local call: peek at the status screen and back
        beq peek_toggle
        ldx peek
        bne _nk                 ; the peek is up: the session gets no keys
        cmp #0
        beq _nk
        cmp #3                  ; RUN/STOP ends the local call
        bne _lput
        lda #ND_DOWN
        sta node_state
        beq _nk
_lput   ldx #0
        jsr ring_putc
_nk     lda link_up
        bne _poll
        jsr link_retry          ; the link is down: try again now and then (not during a local call)
        jmp _nodes
_poll   jsr mux_poll
        bcs lost
        lda mux_err
        bne lost
_nodes  ldx #0                  ; node 0 is the local console
_node   stx cur
        cpx #0
        bne _nd
        lda peek                ; the status peek holds node 0 still
        bne _next
_nd     lda node_state,x
        cmp #ND_CALL
        beq _call
        lda hup_pend,x          ; the relay ended the call (the caller hung up or it timed out): say so in the log
        beq _nh
        lda #0
        sta hup_pend,x
        lda #<ev_hup
        ldy #>ev_hup
        jsr log_sys
        ldx cur
_nh     lda #B_IDLE             ; no caller: forget this node's progress
        sta bstate,x
        cpx #0
        bne _nl
        lda local_on            ; the local call ended: back to the status screen
        beq _nl
        lda #0
        sta local_on
        jsr banner
        ldx cur
_nl
        lda node_state,x
        bne _next               ; ND_DOWN after a caller dropped: take the next one
        jsr mux_ready
        jmp _next
_call   lda bstate,x
        bne _wk
        jsr new_call            ; first pass of a call: set up and start MAIN
        jmp _next
_wk     jsr idle_check          ; (may start the warning or the log off screen)
        ldx cur
        lda bstate,x
_work   cmp #B_LUSER
        bcs _line               ; typing a user name or password
        cmp #B_DMSGA
        bcs _scr                ; the detection messages are ordinary screens
        cmp #B_DANSI
        bcs _det
        cmp #B_KEY
        beq _key
_scr    jsr run_screen          ; B_MAIN/PROMPT/BYE/UNK and the detection messages
        jmp _next
_det    jsr detect
        jmp _next
_key    ldx cur
        lda olm_from,x          ; a message waits and nothing is being typed: show it now
        beq _kk
        lda llen,x
        bne _kk
        jsr olm_deliver
        jmp _next
_kk     jsr line_key            ; B_KEY: a command line
        jmp _next
_line   jsr line_key
_next   ldx cur
        inx
        lda link_up
        beq _pass               ; the link is down: node 0 only
        cpx mux_nodes
        beq _node
        bcc _node
_pass   jsr cursor_sync
        jsr tick_secs
        jsr clock_tick
        lda local_on
        beq _sd
        lda peek
        beq _noshow             ; the screen belongs to the local session
        jsr status_draw
        jmp loop
_sd     lda stat_on
        beq _noshow
        jsr status_draw
_noshow jmp loop
; F1 during a local call: save the screen, show the status; F1 again puts the screen back
peek_toggle:
        lda peek
        bne _back
        ldx #0
_sv     lda $0400,x
        sta TR_BASE,x
        lda $0500,x
        sta TR_BASE+$100,x
        lda $0600,x
        sta TR_BASE+$200,x
        lda $06E8,x
        sta TR_BASE+$2E8,x
        lda $D800,x
        sta TR_BASE+$400,x
        lda $D900,x
        sta TR_BASE+$500,x
        lda $DA00,x
        sta TR_BASE+$600,x
        lda $DAE8,x
        sta TR_BASE+$6E8,x
        inx
        bne _sv
        lda $D3
        sta peek_col
        lda $D6
        sta peek_row
        lda #1
        sta peek
        sta stat_dirty
        lda #$93
        jsr CHROUT
        jmp loop
_back   ldx #0
_rs     lda TR_BASE,x
        sta $0400,x
        lda TR_BASE+$100,x
        sta $0500,x
        lda TR_BASE+$200,x
        sta $0600,x
        lda TR_BASE+$2E8,x
        sta $06E8,x
        lda TR_BASE+$400,x
        sta $D800,x
        lda TR_BASE+$500,x
        sta $D900,x
        lda TR_BASE+$600,x
        sta $DA00,x
        lda TR_BASE+$6E8,x
        sta $DAE8,x
        inx
        bne _rs
        lda #0
        sta peek
        lda peek_row
        sta st_goto
        lda peek_col
        sta st_gcol
        jsr cur_goto
        jmp loop
peek        .byte 0
peek_col    .byte 0
peek_row    .byte 0
; F1: start the local sysop session on node 0
local_start:
        lda #0
        sta ring_head
        sta ring_tail
        sta node_flags
        sta bstate
        lda #ND_CALL
        sta node_state
        lda #1
        sta local_on
        lda #$93
        jsr CHROUT
        jmp loop
; the relay link broke: drop every call (the relay hangs up its side too) and close the socket.
; The board carries on without the link (local logon works) and link_retry reconnects.
lost:   lda mux_err
        sta link_err
        sta drop_err
        lda mux_why
        sta link_why
        sta drop_why
        inc drop_cnt
        lda #<ev_drop           ; the log keeps the relay link breaks now
        ldy #>ev_drop
        jsr log_sys
        jsr mux_close           ; may fail on a dead socket: no matter
        jsr link_down
        jmp loop

; link_try: connect to the relay. C=0: up (mux_nodes is what it allows). C=1: failed (link_err, link_why).
link_try:
        lda #<cf_host           ; (set here: the screen loader reuses this zero page)
        sta ZP_HOST
        lda #>cf_host
        sta ZP_HOST+1
        lda #BOARD_NODES
        jsr mux_open            ; also the way back after the relay was lost
        bcc _ok
        lda mux_err
        sta link_err
        lda mux_why
        sta link_why
        lda mux_err
        cmp #MERR_HELLO         ; the socket opened but the relay did not answer: close it
        bne _f
        jsr mux_close
_f      sec
        rts
_ok     clc
        rts

; link_ok: the link is up: every node is ready for a call
link_ok:
        lda #1
        sta link_up
        jsr cls_gray            ; the screen again without the "link is down" note
        jsr status_now
        lda #1
        sta cur
_rdy    ldx cur
        jsr mux_ready
        inc cur
        lda cur
        cmp mux_nodes
        beq _rdy
        bcc _rdy
        rts

; link_down: no link. Nobody is connected any more; the next try is in LINK_RETRY seconds.
LINK_RETRY = 5
link_down:
        lda #0
        sta link_up
        ldx #1
_dn     lda #0
        sta node_state,x
        sta bstate,x
        inx
        cpx #5
        bcc _dn
        lda secs
        clc
        adc #LINK_RETRY
        sta retry_lo
        lda secs+1
        adc #0
        sta retry_hi
        lda #1
        sta stat_dirty          ; draw the status screen again, with the message
        rts

; link_retry: called from the main loop while the link is down. Not during a local call (the
; connection attempt holds the board still for a moment).
link_retry:
        lda local_on
        bne _r
        lda secs
        cmp retry_lo
        lda secs+1
        sbc retry_hi
        bcc _r                  ; not yet
        jsr link_try
        bcc _up
        jmp link_down           ; failed: try again later
_up     jmp link_ok
_r      rts

; link_note: on the status screen, while there is no relay link, the bottom line of the frame says so
; (screen codes straight into screen memory, like the title in the top line)
LN_ROW = 6
link_note:
        lda link_up
        bne _r
        ldx #LN_N-1
_l      lda ln_chr,x
        sta $0400+LN_ROW*40+1,x
        lda #10                 ; light red
        sta $D800+LN_ROW*40+1,x
        dex
        bpl _l
_r      rts
            .enc "scr"
ln_chr      .text "Link down: incoming calls not working"
            .enc "none"
LN_N        = * - ln_chr
link_up     .byte 0
retry_lo    .byte 0
retry_hi    .byte 0

; clock_tick: about once a second read the Ultimate's clock into clk_buf
; cursor_sync: the console cursor blinks while the sysop types a line (command, user
; name, password) and is off otherwise
cursor_sync:
        lda local_on
        beq _off
        lda bstate              ; node 0
        cmp #B_LUSER
        bcs _on
        cmp #B_KEY
        beq _on
_off    lda #$FF
        sta $CC                 ; blink switch: off
        jmp cursor_erase
_on     lda #0
        sta $CC
        rts

clock_tick:
        lda JIFFY
        sec
        sbc clk_last
        cmp #60
        bcc _r
        lda JIFFY
        sta clk_last
        jsr uci_get_time
        bcs _bad
        ldy #22
_c      lda uci_resp,y
        sta clk_buf,y
        dey
        bpl _c
        lda #1
        sta clk_ok
        rts
_bad    lda #0
        sta clk_ok
_r      rts

; clock_show: "SAT 2026/11/28 08:46:12" (23 characters) on the status screen
clock_show:
        lda clk_ok
        beq _no
        ldy #0
_p      lda clk_buf,y
        cmp #$61                ; ASCII letters -> the mixed case set
        bcc _u
        and #$DF                ; a-z
        bne _o
_u      cmp #$41
        bcc _o
        cmp #$5B
        bcs _o
        ora #$80                ; A-Z
_o      sty clk_y
        jsr CHROUT
        ldy clk_y
        iny
        cpy #23
        bcc _p
        rts
_no     #print s_noclk
        rts
quit:   jsr all_down
restore:
        jsr kf_exit             ; the ROMs back
        lda old_border
        sta $D020
        lda old_bg
        sta $D021
        lda old_ink
        sta $0286
        rts

; ---------------------------------------------------------------------------
; Where a screen comes from (see docs/design.md):
;   1. an override for this caller's terminal, read from the disk each time and
;      shown raw:   ANSI: NAME.ANS   PETSCII: NAME.P80 (80 columns) then NAME.P40
;   2. the section [NAME] of the module's CACHED.ASC, read once at start-up into the
;      REU (bank 2), fetched into the transient buffer and run to the end at once
;   3. the file NAME.ASC in the module folder, read from the disk each time and
;      run to the end at once (it cannot wait for a key; it simply ends there)
; ---------------------------------------------------------------------------

; base_name: A = screen number -> its name (no extension) in sc_name, length in
; sc_nlen. Also the module folder (sc_dir/sc_dlen2).
base_name:
        sta tmp_a
        lda #<scr_names
        sta ZP_STR
        lda #>scr_names
        sta ZP_STR+1
        ldx tmp_a
        beq _got
_skip   ldy #0                  ; past the names before ours (each ends with a zero)
_s      lda (ZP_STR),y
        iny
        cmp #0
        bne _s
        tya
        clc
        adc ZP_STR
        sta ZP_STR
        bcc _n
        inc ZP_STR+1
_n      dex
        bne _skip
_got    ldy #0
_c      lda (ZP_STR),y
        beq _d
        sta sc_name,y
        iny
        bne _c
_d      sty sc_nlen
        lda tmp_a
; load_dir: A = screen number -> the module folder sc_dir/sc_dlen2 (the module is mod_tab[screen])
load_dir:
        tax
        lda mod_tab,x
        sta tmp_a
        asl a                   ; * 9
        asl a
        asl a
        clc
        adc tmp_a
        tax
        lda scr_dirs,x
        sta sc_dlen2
        ldy #0
_d      cpy sc_dlen2
        bcs _x
        inx
        lda scr_dirs,x
        sta sc_dir,y
        iny
        bne _d
_x      rts

; load_name: A = screen number, var = variant -> sc_name = name + ending, and the folder
load_name:
        pha
        jsr base_name
        ldy sc_nlen
        lda var                 ; + the ending of the variant
        asl a
        asl a
        asl a
        tax
        lda sfx,x
        sta tmp_b
        inx
_e      lda sfx,x
        sta sc_name,y
        inx
        iny
        dec tmp_b
        bne _e
        sty sc_nlen
        pla
        jmp load_dir

; set_bundle: A = module (0 TERMTYPE, 1 MAIN, 2 LOGOFF, 3 CONSOLE) -> sc_name = CACHED.ASC and the folder
set_bundle:
        tax
        lda mod_first,x
        jsr load_dir
        ldx #9
_b      lda n_bundle,x
        sta sc_name,x
        dex
        bpl _b
        lda #10
        sta sc_nlen
        rts

; note_time: jiffies since t0 -> last_load / max_load, if the disk was read
note_time:
        ldx sc_loaded
        beq _n
        lda JIFFY
        sec
        sbc t0
        sta last_load
        cmp max_load
        bcc _n
        sta max_load
_n      rts

; bund_reu: X = module -> the REU transfer for its bundle (the buffer TR_BASE <-> bank RB_SCREENS)
bund_reu:
        lda #<TR_BASE
        sta reu_c64
        lda #>TR_BASE
        sta reu_c64+1
        lda #0
        sta reu_off
        txa
        asl a                   ; * $4000
        asl a
        asl a
        asl a
        asl a
        asl a
        sta reu_off+1
        lda #RB_SCREENS
        sta reu_bank
        rts

; sect_find: the bundle is at ms_lo/ms_hi (length ms_len_lo/hi); find the
; section [NAME] with NAME in sc_name (length sc_nlen). A section runs from the
; line after its marker to the next marker (or the end), without the line
; breaks at its end. C=0: ms_lo/ms_hi/ms_len_lo/ms_len_hi are now that section.
sect_find:
        lda sc_nlen
        sta sf_n
        lda ms_lo
        sta ZP_PTR
        clc
        adc ms_len_lo
        sta sf_end
        lda ms_hi
        sta ZP_PTR+1
        adc ms_len_hi
        sta sf_end+1
        lda #0
        sta sf_found
_line   lda ZP_PTR+1            ; at the start of a line
        cmp sf_end+1
        bcc _inb
        bne _eof
        lda ZP_PTR
        cmp sf_end
        bcs _eof
_inb    jsr sf_marker           ; C=0 and Y = length of the name if this line is a marker
        bcs _next
        lda sf_found
        bne _done               ; the next marker ends our section
        cpy sf_n
        bne _next
        ldx #0
        ldy #1
_cm     lda (ZP_PTR),y
        cmp sc_name,x
        bne _next
        inx
        iny
        cpx sf_n
        bcc _cm
        jsr sf_nextline         ; ours: the section starts after this line
        lda ZP_PTR
        sta sf_slo
        lda ZP_PTR+1
        sta sf_shi
        lda #1
        sta sf_found
        jmp _line
_next   jsr sf_nextline
        jmp _line
_eof    lda sf_found
        beq _no
        lda sf_end
        sta ZP_PTR
        lda sf_end+1
        sta ZP_PTR+1
_done   lda ZP_PTR              ; length = end - start, less the line breaks at the end
        sec
        sbc sf_slo
        sta ms_len_lo
        lda ZP_PTR+1
        sbc sf_shi
        sta ms_len_hi
        lda sf_slo
        sta ms_lo
        lda sf_shi
        sta ms_hi
_trim   lda ms_len_lo
        ora ms_len_hi
        beq _ok
        lda ms_len_lo           ; last byte = start + length - 1
        clc
        adc ms_lo
        sta ZP_PTR
        lda ms_len_hi
        adc ms_hi
        sta ZP_PTR+1
        lda ZP_PTR
        bne _d1
        dec ZP_PTR+1
_d1     dec ZP_PTR
        ldy #0
        lda (ZP_PTR),y
        cmp #$0A
        beq _cut
        cmp #$0D
        bne _ok
_cut    lda ms_len_lo
        bne _d2
        dec ms_len_hi
_d2     dec ms_len_lo
        jmp _trim
_ok     clc
        rts
_no     sec
        rts

; sf_marker: does the line at ZP_PTR read [NAME] (1 to 9 capitals/digits)? C=0: Y = length of NAME
sf_marker:
        ldy #0
        lda (ZP_PTR),y
        cmp #'['
        bne _no
        iny
_n      lda (ZP_PTR),y
        cmp #']'
        beq _close
        cmp #'0'
        bcc _no
        cmp #':'
        bcc _ok
        cmp #'A'
        bcc _no
        cmp #'['
        bcs _no
_ok     iny
        cpy #11
        bcc _n
        bcs _no
_close  dey
        beq _no                 ; empty name
        sty sf_t
        iny
        iny
        lda (ZP_PTR),y          ; the line ends here
        beq _yes
        cmp #$0D
        beq _yes
        cmp #$0A
        beq _yes
_no     sec
        rts
_yes    ldy sf_t
        clc
        rts

; sf_nextline: ZP_PTR to the start of the next line (or the end of the bundle)
sf_nextline:
_l      lda ZP_PTR+1
        cmp sf_end+1
        bcc _ck
        bne _x
        lda ZP_PTR
        cmp sf_end
        bcs _x
_ck     ldy #0
        lda (ZP_PTR),y
        inc ZP_PTR
        bne _n
        inc ZP_PTR+1
_n      cmp #$0A
        bne _l
_x      rts

all_down:
        lda #1
        sta cur
_dn     ldx cur
        jsr mux_down
        inc cur
        lda cur
        cmp mux_nodes
        beq _dn
        bcc _dn
        rts

banner: lda #1
        sta stat_dirty          ; the screen was cleared: the status screen draws again
        lda #$93
        jsr CHROUT
        lda #$9B                ; light gray text again (the setup menu uses colors)
        jsr CHROUT
        #print s_banner
        #print s_bver
        #print s_bbuild
        lda #>BUILD
        ldx #<BUILD
        jsr LINPRT
        lda #13
        jmp CHROUT

; cls_gray: clear the screen, light gray text
cls_gray:
        lda #$93
        jsr CHROUT
        lda #$9B
        jmp CHROUT

; C on the console: the setup menu, but only when nobody is online (the menu
; stops the link for a while). It saves, reconnects and starts again.
setup:  ldx #1
_c      lda node_state,x
        cmp #ND_CALL
        beq _busy
        inx
        cpx mux_nodes
        beq _c
        bcc _c
        lda #0
        sta busy_flag
        jsr all_down
        jsr mux_close
        jsr dir_sum
        sta sum_old
        lda #OVL_SETUP
        jsr ovl_call
        bcc _saved
        jsr cfg_load            ; left without saving: take the file's values back
_saved  jsr cfg_apply
        jsr dir_sum             ; the board's folder is the same: no need to read the screens again
        cmp sum_old
        bne _chg
        lda #1
        sta skip_load
_chg    jsr cls_gray            ; no banner: clear and draw the frame at once
        lda #1                  ; (link_up set so the frame has no "link down" note while the link is tried)
        sta link_up
        jsr status_now
        lda #0
        sta link_up
        jmp go
_busy   lda #1
        sta busy_flag
        jmp loop

; dir_sum: A = a sum of the board's folder name (cf_dir)
dir_sum:
        lda #0
        ldx #0
_s      clc
        adc cf_dir,x
        eor #$5A
        inx
        cpx #41
        bcc _s
        rts
sum_old     .byte 0
skip_load   .byte 0

; R on the console: read every systext screen again, but only when nobody is
; online (a running screen points into the cache that is being rebuilt).
reload: ldx #1
_c      lda node_state,x
        cmp #ND_CALL
        beq _busy
        inx
        cpx mux_nodes
        beq _c
        bcc _c
        lda #0
        sta busy_flag
        sta max_load
        sta last_load
        lda #8                  ; the message goes a line below the frame
        sta st_goto
        lda #0
        sta st_gcol
        jsr cur_goto
        #print s_reload
        jsr scr_init
        jsr ovl_reset           ; the overlays are read again too
        jsr ovl_preload
        lda #OVL_INIT
        jsr ovl_call
        lda #1                  ; redraw the status screen (this clears the message)
        sta stat_dirty
        jmp loop
_busy   lda #2                  ; wait: the reload runs when the last caller has left
        sta busy_flag
        jmp loop

; rl_free: carry set when no caller is online
rl_free:
        ldx #1
_c      lda node_state,x
        cmp #ND_CALL
        beq _b
        inx
        cpx mux_nodes
        beq _c
        bcc _c
        sec
        rts
_b      clc
        rts

; --- nothing of one call may reach the next: node_wipe clears everything the board keeps for node cur ---
; (the typed lines and passwords, the account, the level, the area, a waiting message, the MCI registers).
; It runs when a call starts, and when one ends, so that no password waits in memory for the next caller.
node_wipe:
        ldx cur
        lda #0
        sta n_ean,x
        sta n_ea,x
        sta n_ask,x
        sta n_area,x
        sta n_level,x
        sta n_uidx,x
        sta olm_from,x
        sta olm_to,x
        sta tries,x
        sta warned,x
        sta llen,x
        sta dstate,x
        sta node_where,x
        sta pf_nslot,x
        sta bi_area_hi,x
        sta bi_item_lo,x
        sta bi_item_hi,x
        sta bi_acct_lo,x
        sta bi_acct_hi,x
        lda #0
        cpx #0
        beq _a0                 ; (the console keeps 0, as at start-up)
        lda #1
_a0     sta bi_area_lo,x        ; v48, the sub board number: 1 until he is in an area (the start-up value)
        lda cur                 ; the 17 byte slices: line, name, password
        asl a
        asl a
        asl a
        asl a
        clc
        adc cur
        tax
        ldy #17
_w17    lda #0
        sta lbuf,x
        sta rg_name,x
        sta rg_pw,x
        inx
        dey
        bne _w17
        lda cur                 ; the 48 byte slices: the message typed, the message waiting
        asl a
        asl a
        asl a
        asl a
        sta nw_t
        lda cur
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc nw_t                ; (cur * 16) + (cur * 32)
        tax
        ldy #48
_w48    lda #0
        sta omsg,x
        sta inbox,x
        inx
        dey
        bne _w48
        lda cur                 ; when that message was sent: 6 bytes
        asl a
        sta nw_t
        asl a
        clc
        adc nw_t
        tax
        ldy #6
_w6     lda #0
        sta olm_time,x
        inx
        dey
        bne _w6
        lda cur                 ; the MCI registers: 64 bytes at RG_HI + node * 64
        and #3
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        sta ZP_STR
        lda cur
        lsr a
        lsr a
        clc
        adc #RG_HI
        sta ZP_STR+1
        ldy #63
        lda #0
_wr     sta (ZP_STR),y
        dey
        bpl _wr
        ldy #63                 ; the password work areas shared by all nodes: the plain text of the last one
        lda #0
_wp     sta sh_in,y
        dey
        bpl _wp
        ldy #16
_wq     sta ur_pw,y
        dey
        bpl _wq
        rts
nw_t    .byte 0

; --- a new caller on node cur ---
new_call:
        jsr node_wipe
        jsr set_area_name       ; v49: Main Menu
_h      lda cur
        asl a
        asl a
        asl a
        asl a
        clc
        adc cur
        tax
        ldy #0
_g      lda s_guest,y
        sta bi_handle,x
        sta bi_real,x
        beq _nd
        inx
        iny
        bne _g
_nd     ldx cur
        lda #0
        sta olm_from,x          ; no message waits for the new caller
        jsr note_logon          ; (the arrival time; it also copies the level of the user record that was last loaded: not his)
        ldx cur
        lda #0
        sta n_level,x           ; nobody has logged on yet: no level
        ldx cur
        bne _rem
        jmp new_local           ; node 0: the sysop at the console
_rem    ; who is calling? probe for ANSI first
        jsr idle_reset
        lda #<ev_call
        ldy #>ev_call
        jsr log_sys
        ldx cur
        lda #0
        sta node_where,x        ; in the Logon module
        sta tries,x
        sta dstate,x
        lda #<m_probe
        ldy #>m_probe
        jsr node_puts
        ldx cur
        jsr set_deadline
        ldx cur
        lda #B_DANSI
        sta bstate,x
        rts

; node 0: the sysop is at the keyboard: PETSCII, 40 columns, no detection
new_local:
        lda #TERM_PET
        sta nterm
        lda #39
        sta ncols
        lda sysop_auto
        bne _auto
        lda #0                  ; F7: the banner and the user name and password prompts, like a telnet caller
        sta tries
        jmp begin_banner
_auto   lda #TERM_PET
        sta nterm
        lda #39
        sta ncols
        lda #1                  ; user #1 is the sysop
        sta ur_idx
        sta n_uidx
        jsr ur_get
        ldx #0
_nm     lda ur_rec+UR_NAME,x
        sta ur_name,x
        beq _nz
        inx
        cpx #16
        bcc _nm
        lda #0
        sta ur_name,x
_nz     lda #0
        sta cur
        lda ur_rec+UR_LEVEL     ; (the console sysop: user #1)
        sta n_level
        jsr copy_handle
        jsr ur_touch
        lda #SCR_MAIN
        ldx #B_MAIN
        jmp start_screen

set_deadline:
        lda JIFFY
        clc
        adc #DET_JIFFIES
        sta dl_lo,x
        lda JIFFY-1
        adc #0
        sta dl_hi,x
        rts

; --- terminal detection: ANSI probe -> Backspace -> 40/80 columns ---
detect:
        ldx cur
        lda bstate,x
        cmp #B_DBS
        beq _bs
        cmp #B_DCOLS
        beq _cols
_ans    ldx cur                 ; B_DANSI: look for ESC [ digits ; digits R
        jsr node_getc
        bcs _tmo
        ldx cur
        cmp #$1B
        bne _a1
        lda #1
        sta dstate,x
        bne _ans
_a1     ldy dstate,x
        beq _ans
        cpy #1
        bne _a2
        cmp #'['
        bne _reset
        lda #2
        sta dstate,x
        bne _ans
_a2     cmp #'R'
        beq _ansi
        cmp #';'
        beq _ans
        cmp #'0'
        bcc _reset
        cmp #'9'+1
        bcc _ans
_reset  lda #0
        sta dstate,x
        beq _ans
_ansi   lda #TERM_ANSI          ; ANSI answered: 80 columns, straight to the menu
        sta nterm,x
        lda #79
        sta ncols,x
        lda #SCR_ANSI
        ldx #B_DMSGA
        jmp start_screen
_tmo    ldx cur                 ; no answer in time?
        sec
        lda JIFFY
        sbc dl_lo,x
        lda JIFFY-1
        sbc dl_hi,x
        bmi _wait
        lda #<m_bs              ; not ANSI: ask for a Backspace
        ldy #>m_bs
        jsr node_puts
        ldx cur
        lda #B_DBS
        sta bstate,x
_wait   rts

_bs     ldx cur                 ; B_DBS: $14 = Commodore, $08/$7F = ASCII
        jsr node_getc
        bcs _wait
        ldx cur
        cmp #$14
        beq _pet
        cmp #$08
        beq _asc
        cmp #$7F
        bne _wait
_asc    lda #TERM_ASCII
        sta nterm,x
        lda #79                 ; until the caller says otherwise
        sta ncols,x
        lda #SCR_ASCII
        ldx #B_DMSGB
        jmp start_screen
_pet    lda #TERM_PET
        sta nterm,x
        lda #39
        sta ncols,x
        lda #SCR_CGFX
        ldx #B_DMSGB
        jmp start_screen

_cols   ldx cur                 ; B_DCOLS: 4 or 8
        jsr node_getc
        bcs _wait
        ldx cur
        ldy #39
        cmp #'4'
        beq _w
        ldy #79
        cmp #'8'
        bne _wait
_w      tya
        sta ncols,x
        lda #<m_crlf
        ldy #>m_crlf
        jsr node_puts
        jmp begin_banner

; --- start screen A (SCR_*) for node cur and set its next state to X ---
start_screen:
        stx want
        sta which
        cmp #SCR_PROMPT         ; in an area the prompt has its title
        bne _nap
        ldy cur
        lda n_area,y
        beq _nap0
        jmp area_prompt
_nap0   lda which
_nap    tay                     ; the module this screen belongs to
        ldx cur
        lda scr_where,y
        sta node_where,x
        lda #0
        sta raw
        ldx cur
        lda nterm,x
        cmp #TERM_ANSI
        bne _nota
        lda #VAR_ANS
        jsr try_over
        bcc _ran
        jmp _plain
_nota   cmp #TERM_PET
        bne _plain
        ldx cur
        lda ncols,x
        cmp #60
        bcc _40
        lda #VAR_S80
        jsr try_over
        bcc _ran
_40     lda #VAR_SEQ
        jsr try_over
        bcc _ran
_plain        jsr try_bundle          ; [NAME] in the module's CACHED.ASC (in the REU)
        bcc _ran
_dyn    lda #VAR_ASC            ; NAME.ASC from the disk, run to the end now
        sta var
        lda which
        jsr load_name
        lda JIFFY
        sta t0
        jsr scr_dyn
        php
        jsr note_time
        plp
        bcs scr_missing
_ran    jsr begin_screen
        jmp run_sync

; begin_screen: start the screen at ms_lo/ms_hi/ms_len for node cur; its next state is want
begin_screen:
        ldx cur
        lda nterm,x             ; found by the detection at the start of the call
        jsr mci_term_set
        ldx cur
        jsr mci_start
        ldx cur
        lda ncols,x             ; 40 or 80 columns, as the caller said
        sta mc_width,x
        lda raw                 ; an override (.ANS/.P40/.P80) goes out untouched
        beq _nr
        lda mc_flags,x
        ora #64
        sta mc_flags,x
_nr     lda want
        sta bstate,x
        rts

; run_sync: run the screen to its end at once. A screen read on demand has no
; buffer of its own to keep, so where it would wait for a key it just ends.
run_sync:
_s      ldx cur
        jsr mci_run
        ldx cur
        jsr mci_send
        ldx cur
        lda mc_state,x
        cmp #ST_RUN
        beq _s
        cmp #ST_DONE
        beq _d
        lda #ST_DONE
        sta mc_state,x
_d      rts

; try_over: A = variant (VAR_ANS/SEQ/S80). C=0: the override exists and was read
; (raw = 1, ms_ set). A missing one is remembered, so the disk is not asked again.
try_over:
        sta var
        lda which
        jsr load_name           ; (the disk is asked every time: a file added later shows at once)
        lda JIFFY
        sta t0
        jsr scr_dyn
        php
        jsr note_time
        plp
        bcs _no
        lda #1
        sta raw
        clc
        rts
_no     sec
        rts

; try_bundle: C=0: the screen is a section of its module's CACHED.ASC, kept in the REU: the
; bundle is fetched into the transient buffer and the section found there (ms_ set). The
; screen then runs to its end at once (run_sync) before anything else uses the buffer.
try_bundle:
        ldx which
        lda mod_tab,x
        tax
        lda bund_ok,x
        beq _no
        lda bund_llo,x
        sta reu_len
        sta ms_len_lo
        lda bund_lhi,x
        sta reu_len+1
        sta ms_len_hi
        jsr bund_reu
        lda #RC_FETCH
        jsr reu_do
        lda #<TR_BASE
        sta ms_lo
        lda #>TR_BASE
        sta ms_hi
        lda which
        cmp #SCR_MMENU
        beq _mb
        cmp #SCR_HELP
        bne _nm
_mb     jmp menu_build          ; the command lists are made for the caller's level
_nm     lda which
        jsr base_name
        jmp sect_find
_no     sec
        rts

; menu_build: the command list for SCR_MMENU (the main menu table, sections ZM<name>) or SCR_HELP
; (the global table, ZH<name>): the section named like the screen, then the section of every command
; the caller's level reaches (a command without a section is not listed, so are its aliases), then the
; section with Q added. The bundle is in the transient buffer (ms_); the text is put together at
; MENU_BUF and ms_ points to it. C=0.
MENU_BUF = $A800
menu_build:
        lda ms_lo
        sta bm_bl
        lda ms_hi
        sta bm_bh
        lda ms_len_lo
        sta bm_bnl
        lda ms_len_hi
        sta bm_bnh
        lda #<MENU_BUF
        sta bm_o
        lda #>MENU_BUF
        sta bm_o+1
        lda which
        jsr base_name           ; sc_name = MMENU or HELP
        ldx sc_nlen
        stx bm_hl
_sv     lda sc_name-1,x
        sta bm_name-1,x
        dex
        bne _sv
        jsr bm_append
        lda which
        cmp #SCR_MMENU
        beq _m
        lda cmd_glob
        ldx cmd_glob+1
        ldy #'H'
        bne _go
_m      lda cmd_menu
        ldx cmd_menu+1
        ldy #'M'
_go     sta bm_t
        stx bm_t+1
        sta bm_t0
        stx bm_t0+1
        sty bm_pfx
_rec    lda bm_t
        sta ZP_STR
        lda bm_t+1
        sta ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        beq _end
        sta bm_rl
        ldy #1
        lda (ZP_STR),y          ; the access level of this command
        ldx cur
        cmp n_level,x
        beq _show
        bcs _next
_show   ldy #2
        lda (ZP_STR),y
        cmp #CA_ITEM            ; (the entries of an area and its title are not commands)
        beq _next
        cmp #CA_TITLE
        beq _next
        ldy #3
        lda (ZP_STR),y          ; the name length
        cmp #9                  ; (a section name is 10 characters at most, with Z and M or H)
        bcs _next
        sta bm_nl
        lda #'Z'
        sta sc_name
        lda bm_pfx
        sta sc_name+1
        ldx #0
_cn     cpx bm_nl
        beq _nd
        txa
        clc
        adc #4
        tay
        lda (ZP_STR),y
        sta sc_name+2,x
        inx
        bne _cn
_nd     lda bm_nl
        clc
        adc #2
        sta sc_nlen
_look   lda bm_t0               ; a name an earlier record has too (the sysop's own .LOC command): listed once
        sta ZP_CT
        lda bm_t0+1
        sta ZP_CT+1
_dq     lda ZP_CT
        cmp ZP_STR
        bne _dk
        lda ZP_CT+1
        cmp ZP_STR+1
        beq _ap
_dk     ldy #3
        lda (ZP_CT),y
        cmp bm_nl
        bne _dn
        ldx #0
_dc     cpx bm_nl
        beq _next               ; the same name: this record is the shadowed one
        txa
        clc
        adc #4
        tay
        lda (ZP_CT),y
        cmp sc_name+2,x
        bne _dn
        inx
        bne _dc
_dn     ldy #0
        lda (ZP_CT),y
        clc
        adc ZP_CT
        sta ZP_CT
        bcc _dq
        inc ZP_CT+1
        jmp _dq
_ap     jsr bm_append
_next   lda bm_t
        clc
        adc bm_rl
        sta bm_t
        bcc _rec
        inc bm_t+1
        jmp _rec
_end    ldx bm_hl               ; the trailer: the screen's name and Q
_ld     lda bm_name-1,x
        sta sc_name-1,x
        dex
        bne _ld
        ldx bm_hl
        lda #'Q'
        sta sc_name,x
        inx
        stx sc_nlen
        jsr bm_append
        lda bm_o                ; the sentinel the interpreter stops at
        sta ZP_RG
        lda bm_o+1
        sta ZP_RG+1
        ldy #0
        tya
        sta (ZP_RG),y
        lda #<MENU_BUF
        sta ms_lo
        lda #>MENU_BUF
        sta ms_hi
        lda bm_o
        sec
        sbc #<MENU_BUF
        sta ms_len_lo
        lda bm_o+1
        sbc #>MENU_BUF
        sta ms_len_hi
        clc
        rts

; bm_append: sc_name/sc_nlen name a section of the bundle: put it at bm_o if it is there
bm_append:
        lda bm_bl
        sta ms_lo
        lda bm_bh
        sta ms_hi
        lda bm_bnl
        sta ms_len_lo
        lda bm_bnh
        sta ms_len_hi
        jsr sect_find
        bcs _x
        lda ms_lo
        sta ZP_STR
        lda ms_hi
        sta ZP_STR+1
        lda bm_o
        sta ZP_RG
        lda bm_o+1
        sta ZP_RG+1
        ldy #0
_cp     lda ms_len_lo
        ora ms_len_hi
        beq _dn
        lda (ZP_STR),y
        sta (ZP_RG),y
        inc ZP_STR
        bne _a
        inc ZP_STR+1
_a      inc ZP_RG
        bne _b
        inc ZP_RG+1
_b      lda ms_len_lo
        bne _c
        dec ms_len_hi
_c      dec ms_len_lo
        jmp _cp
_dn     lda ZP_RG
        sta bm_o
        lda ZP_RG+1
        sta bm_o+1
_x      rts

scr_missing:
        ldx cur
        lda want
        cmp #B_BANR             ; a missing logon banner is skipped too
        bne _nb
        jmp begin_login
_nb     cmp #B_DMSGA            ; a missing detection message is simply skipped
        beq _mskip
        cmp #B_DMSGB
        bne _mreal
_mskip  sta bstate,x
        jmp det_done
_mreal  ldx cur                 ; no screen file: say so
        lda #<m_nofile
        ldy #>m_nofile
        jsr node_puts
        lda want
        cmp #B_UNK              ; only a missing "unknown command" screen is harmless:
        bne _drop               ; the caller still has the prompt
        ldx cur
        lda #B_KEY
        sta bstate,x
        rts
_drop   jmp finish_bye          ; otherwise hang up, so the line is free for the next caller

; --- keep a running screen going; when it ends, move on ---
run_screen:
        ldx cur
        jsr mci_run
        ldx cur
        jsr mci_send
        ldx cur
        lda mc_state,x
        cmp #ST_DONE
        bne _r
        lda bstate,x
        cmp #B_BANR
        beq _tolog
        cmp #B_YESS
        beq _toyes
        cmp #B_SURES
        beq _tosure
        cmp #B_LOGS
        beq _tolu
        cmp #B_PWS
        beq _topw
        cmp #B_RNS
        beq _torn
        cmp #B_RPS
        beq _torp
        cmp #B_RCS
        beq _torc
        cmp #B_RES
        beq _tores
        cmp #B_RDS
        beq _tords
        cmp #B_OLMS
        beq _toop
        cmp #B_OLMMS
        beq _toom
        cmp #B_OLMRS
        beq _toor
        cmp #B_EAS
        beq _toea
        cmp #B_DMSGA
        bcs det_done            ; B_DMSGA / B_DMSGB
        cmp #B_MAIN
        beq _toprompt
        cmp #B_UNK
        beq _toprompt
        cmp #B_PROMPT
        beq _tokey
        jmp finish_bye          ; B_BYE
_toprompt:
        lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen
_tokey  lda #B_KEY
        sta bstate,x
        lda #0
        sta llen,x
_r      rts
_tores  ldx cur                 ; a failure was shown: the logon again, or goodbye after three
        lda tries,x
        cmp #3
        bcc _tolog
        lda #SCR_BYE
        ldx #B_BYE
        jmp start_screen
_tords  jsr note_logon          ; the new user's welcome was shown
        ldx cur
        lda #0
        sta n_area,x
        lda #SCR_MAIN
        ldx #B_MAIN
        jmp start_screen
_tolog  lda #SCR_LOGIN           ; the banner was shown: ask for the user name
        ldx #B_LOGS
        jmp start_screen
_toyes  ldx cur
        lda n_ask,x             ; "Yes" was shown: to the global commands, or goodbye
        beq _tobye
        lda #0
        sta n_ask,x
        lda #SCR_HELP
        ldx #B_MAIN
        jmp start_screen
_tobye  lda #SCR_BYE
        ldx #B_BYE
        jmp start_screen
_tosure lda #B_SURE
        sta bstate,x
        rts
_torn   lda #B_RNAME
        .byte $2C
_torp   lda #B_RPASS
        .byte $2C
_torc   lda #B_RPAS2
        .byte $2C
_toop   lda #B_OLMP
        .byte $2C
_toom   lda #B_OLMM
        .byte $2C
_toor   lda #B_OLMR
        .byte $2C
_tolu   lda #B_LUSER
        .byte $2C
_topw   lda #B_LPASS
_setst  sta bstate,x
        lda #0
        sta llen,x
        rts
_toea   ldx cur                 ; EA: the state that follows the table or the prompt (n_ean)
        lda n_ean,x
        jmp _setst

; a detection message has been shown (or skipped): go on
det_done:
        ldx cur
        lda bstate,x
        cmp #B_DMSGA
        bne _ask
        jmp begin_banner
_ask    lda #<m_cols
        ldy #>m_cols
        jsr node_puts
        ldx cur
        lda #B_DCOLS
        sta bstate,x
        rts

finish_bye:
        lda #<ev_bye
        ldy #>ev_bye
        jsr log_event
        jsr node_wipe
        ldx cur
        jsr mux_hangup
        ldx cur
        lda #B_IDLE
        sta bstate,x
        jsr mux_ready
        rts

; --- typing a line: user name, password or a command ---
; lb_base: A = cur * 17, the node's slice of lbuf (and of bi_handle)
lb_base:
        lda cur
        asl a
        asl a
        asl a
        asl a
        clc
        adc cur
        rts

; sure_key: "Are you sure?" answered with one key: Y logs off, N goes back to the prompt
sure_key:
        jsr node_getc
        bcs _sr
        cmp #$0A                ; line feed, NUL from telnet: not an answer
        beq _sr
        cmp #0
        beq _sr
        and #$5F
        cmp #'Y'
        beq _yes
        lda #SCR_NO             ; any other key is No
        ldx #B_MAIN
        jmp start_screen
_sr     rts
_yes    ldx cur
        lda n_ask,x
        cmp #2
        beq ea_delete_yes       ; "Delete <handle>?" answered Y
        lda #SCR_YES
        ldx #B_YESS
        jmp start_screen

; to_ascii: A = a key typed on this node's terminal, returned as ASCII (X is kept).
; A PETSCII caller's letters: $41-$5A are lower case, $C1-$DA upper case.
to_ascii:
        ldy cur
        pha
        lda nterm,y
        cmp #TERM_PET
        bne _ta_o
        pla
        cmp #$C1
        bcc _ta_l
        cmp #$DB
        bcs _ta_r
        sbc #$7F                ; upper case
        rts
_ta_l   cmp #$41
        bcc _ta_r
        cmp #$5B
        bcs _ta_r
        adc #$20                ; lower case
_ta_r   rts
_ta_o   pla
        rts

; norm_name: the typed user name in lbuf as stored: a PETSCII caller's letters become ASCII
; ($41-$5A lower case, $C1-$DA upper case), and the first letter is always a capital
norm_name:
        ldx cur
        lda nterm,x
        sta tmp_a
        jsr lb_base
        tax
        lda #0
        sta tmp_b               ; characters done
_nl     lda lbuf,x
        beq _nd
        ldy tmp_a
        cpy #TERM_PET
        bne _asc
        cmp #$C1
        bcc _lo
        cmp #$DB
        bcs _asc
        sbc #$7F                ; $C1-$DA: upper case
        jmp _asc
_lo     cmp #$41
        bcc _asc
        cmp #$5B
        bcs _asc
        adc #$20                ; $41-$5A: lower case
_asc    ldy tmp_b
        bne _st
        cmp #$61                ; the first letter
        bcc _st
        cmp #$7B
        bcs _st
        sbc #$1F                ; a capital
_st     sta lbuf,x
        inx
        inc tmp_b
        jmp _nl
_nd     rts

; num_to_name: the typed line is the number of an account that is not deleted: it becomes that account's handle
; (so "3" logs on as account 3). Anything else is left as it is.
num_to_name:
        jsr all_digits
        bcc _r
        jsr lb_base
        tax
        lda #0
        sta tmp_a
_n      lda lbuf,x
        beq _go
        sec
        sbc #'0'
        sta tmp_b
        lda tmp_a               ; tmp_a = tmp_a * 10 + digit, leaving at 255 or more
        asl a
        bcs _r
        sta tmp_c
        asl a
        bcs _r
        asl a
        bcs _r
        clc
        adc tmp_c
        bcs _r
        adc tmp_b
        bcs _r
        sta tmp_a
        inx
        bne _n
_go     lda tmp_a
        beq _r
        cmp ur_n
        beq _ok
        bcs _r
_ok     jsr ur_get
        lda ur_rec+UR_FLAGS
        and #UF_DELETED
        bne _r
        jsr lb_base
        tax
        ldy #0
_c      lda ur_rec+UR_NAME,y
        sta lbuf,x
        beq _r
        inx
        iny
        cpy #16
        bcc _c
        lda #0
        sta lbuf,x
_r      rts

; begin_banner: the logon banner for this caller's terminal, then the user name prompt
begin_banner:
        lda #SCR_LOGON
        ldx #B_BANR
        jmp start_screen

begin_login:
        lda #SCR_LOGIN
        ldx #B_LOGS
        jmp start_screen

line_key:
        ldx cur
        lda bstate,x
        cmp #B_SURE
        beq sure_key
        cmp #B_OLMR
        beq olmr_key
        jsr node_getc
        bcs _r
        pha                     ; a PFile that asked for single keys gets every byte
        ldx cur
        lda bstate,x
        cmp #B_PFK
        bne _nk
        pla
        jmp pf_key
_nk     pla
        cmp #$0D
        beq _enter
        cmp #$0A                ; line feed, NUL from telnet: ignore
        beq _r
        cmp #0
        beq _r
        cmp #$08
        beq _bs
        cmp #$7F
        beq _bs
        cmp #$14
        beq _bs
        cmp #$20
        bcc _r
        cmp #$7F
        bcc _ch
        cmp #$A0
        bcc _r
_ch     sta lc
        ldx cur
        lda llen,x
        bne _nc
        lda bstate,x            ; the first letter of a user name is shown as a capital
        cmp #B_LUSER
        beq _cap
        cmp #B_RNAME
        beq _cap
        cmp #B_EAN
        bne _nc
_cap    lda lc
        ldy nterm,x
        cpy #TERM_PET
        bne _cA
        cmp #$41                ; PETSCII lower case $41-$5A becomes $C1-$DA
        bcc _nc
        cmp #$5B
        bcs _nc
        adc #$80
        sta lc
        jmp _nc
_cA     cmp #$61                ; ASCII a-z becomes A-Z
        bcc _nc
        cmp #$7B
        bcs _nc
        sbc #$1F
        sta lc
_nc     ldx cur
        lda bstate,x
        cmp #B_OLMM
        beq _om
        lda llen,x
        cmp #16
        bcs _r
        jsr lb_base
        ldx cur
        clc
        adc llen,x
        tax
        lda lc
        sta lbuf,x
        ldx cur
        inc llen,x
        lda lc
        ldy bstate,x
        cpy #B_LPASS
        beq _star
        cpy #B_RPASS
        beq _star
        cpy #B_PF               ; a PFile line shows as typed
        bcs _e
        cpy #B_PWO              ; (PW and EA passwords are the highest states below B_PF)
        bcs _star
        cpy #B_RPAS2
        bne _e
_star   lda #'*'                ; a password shows as stars
_e      jmp node_putc
_om     lda llen,x              ; the online message: up to 47 characters in omsg
        cmp #47
        bcs _r
        jsr om_base
        ldx cur
        clc
        adc llen,x
        tax
        lda lc
        jsr to_ascii            ; stored as ASCII, shown through the reader's terminal
        sta omsg,x
        ldx cur
        inc llen,x
        lda lc
        jmp node_putc
_bs     ldx cur
        lda llen,x
        beq _r
        dec llen,x
        lda nterm,x
        cmp #TERM_PET
        beq _bp
        lda #<m_back
        ldy #>m_back
        jmp node_puts
_bp     lda #$14
        jmp node_putc
_r      rts
_enter  ldx cur
        lda bstate,x
        cmp #B_OLMM
        bne _enl
        jmp olm_send
_enl    jsr lb_base
        ldx cur
        clc
        adc llen,x
        tax
        lda #0
        sta lbuf,x              ; end of the line
        ldx cur
        lda bstate,x
        cmp #B_LPASS
        beq _pw
        cmp #B_LUSER
        beq _user
        cmp #B_RNAME
        bne _n1
        lda #OP_REGNAME
        jmp reg_ovl
_n1     cmp #B_RPASS
        bne _n2
        lda #OP_REGPASS
        jmp reg_ovl
_n2     cmp #B_RPAS2
        bne _n3
        lda #OP_REGAGAIN
        jmp reg_ovl
_n3
        cmp #B_OLMP
        bne _n4
        jmp olm_pick
_n4     cmp #B_EAL
        bne _n5
        jmp ea_apply
_n5     cmp #B_EAC
        bne _n6
        jmp ea_choose
_n6     cmp #B_EAN
        bne _n7
        jmp ea_rename_in
_n7     cmp #B_PWO
        bne _n8
        lda #OP_PWOLD
        jmp reg_ovl
_n8     cmp #B_PWN
        bne _n9
        lda #OP_PWNEW
        jmp reg_ovl
_n9     cmp #B_PWA
        bne _n10
        lda #OP_PWAGAIN
        jmp reg_ovl
_n10    cmp #B_EAP
        bne _npf
        jmp ea_setpw
_npf    cmp #B_PF
        bne _dcm
        lda #PF_INPUT
        jmp pf_event
_dcm    jmp do_command
_user   lda llen,x
        bne _name
        inc tries,x             ; a user name is required: three empty tries and they are logged off
        lda tries,x
        cmp #3
        bcc _again
        lda #SCR_BYE
        ldx #B_BYE
        jmp start_screen
_again  jmp begin_login
_name   jsr norm_name           ; first letter capital
        jsr is_new
        bcc _known
        lda ur_n                ; New: only once the sysop has registered (at the console: he registers first)
        bne _newok
        lda cur
        bne _closed
_newok  lda #SCR_NEWUSER
        ldx #B_RNS
        jmp start_screen
_closed lda #SCR_NEWCLOSE
        ldx #B_RES
        jmp start_screen
_known  jsr num_to_name         ; an account number works as the handle
        jsr ur_from_lbuf        ; is there such a user? no guests: an unknown name is turned away
        lda ur_n
        beq _inval
        jsr ur_find
        bcs _inval
        ldx cur
        lda ur_idx
        sta n_uidx,x
        jmp _guest
_inval  lda #<ev_baduser
        ldy #>ev_baduser
        jsr log_event
        ldx cur
        inc tries,x             ; three tries per call, as with a wrong password
        lda #SCR_BADUSER
        ldx #B_RES
        jmp start_screen
_guest  jsr lb_base             ; the name is a real user
        tax
        ldy #17
_cp     lda lbuf,x
        sta bi_handle,x
        sta bi_real,x
        inx
        dey
        bne _cp
        jsr lock_check
        bcc _askpw
        lda #<ev_locked
        ldy #>ev_locked
        jsr log_event
        ldx cur
        lda #3                  ; locked: say so, then hang up
        sta tries,x
        lda #SCR_LOCKED
        ldx #B_RES
        jmp start_screen
_askpw  lda #SCR_PASS
        ldx #B_PWS
        jmp start_screen
_pw     lda ur_n                ; nobody registered yet: any password will do
        beq _accept
        jsr logon_check
        bcc _accept
        jsr lock_fail
        lda #<ev_badpw
        ldy #>ev_badpw
        jsr log_event
        ldx cur
        inc tries,x             ; wrong: three tries per call
        lda #SCR_BADLOGIN
        ldx #B_RES
        jmp start_screen
_accept jsr lock_clear
        lda #<ev_logon
        ldy #>ev_logon
        jsr log_event
        jsr note_logon
        ldx cur
        lda #0
        sta n_area,x            ; a new call starts at the main menu, not where the last caller left
        lda #SCR_MAIN
        ldx #B_MAIN
        jmp start_screen

; do_command: the command line in lbuf, run through the command tables (cmd.asm): the menu's own
; commands (SYSTEXT/MENU/MAIN.MEN) and the global ones (GLOBAL.MEN), or the built-in list.
; Only the first command of a stacked line runs for now.
do_command:
        lda llen,x
        bne _t
        lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen
_t      jsr lb_base             ; the line as ASCII, zero ended, in cmd_line
        tax
        ldy #0
_cp     lda lbuf,x
        beq _end
        cmp #$C1                ; PETSCII capitals ($C1-$DA) are ASCII $41-$5A
        bcc _st
        cmp #$DB
        bcs _st
        and #$7F
_st     sta cmd_line,y
        inx
        iny
        cpy #16
        bcc _cp
_end    lda #0
        sta cmd_line,y
        ldx cur
        lda n_area,x            ; the commands of the area he is in (0 = the main menu)
        asl a
        tax
        lda ar_tab,x
        sta cmd_menu
        lda ar_tab+1,x
        sta cmd_menu+1
        ldx cur
        lda n_level,x           ; commands that need more than the caller's level do not exist for him
        sta cmd_access
        lda #<cmd_line
        ldy #>cmd_line
        jsr cmd_start
        jsr cmd_step
        cmp #0
        bne _no                 ; unknown (2) or not cleared (3)
        lda cmd_act
        cmp #CA_HANGUP
        beq _hang
        cmp #CA_SCREEN
        beq _scr
        cmp #CA_ENTRY
        beq _ent
        cmp #CA_PFILE
        beq pf_start
        cmp #CA_AREA
        beq area_start
        cmp #CA_BACK
        beq area_back
        cmp #CA_LIST
        bne _nl
        jmp area_show
_nl
        cmp #CA_SELECT
        beq area_select
_no     cmp #3
        bne _unk
        lda #SCR_DENIED
        ldx #B_UNK
        jmp start_screen
_unk    lda #SCR_UNK
        ldx #B_UNK
        jmp start_screen
_hang   lda cmd_bang            ; O! logs off now, O asks first
        bne _bye
        ldx cur
        lda #0
        sta n_ask,x             ; (this question is "Are you sure?")
        lda #SCR_SURE
        ldx #B_SURES
        jmp start_screen
_bye    lda #SCR_BYE
        ldx #B_BYE
        jmp start_screen
_scr    jsr opp_first           ; the operand names the screen: HELP or WHO

        cmp #'W'
        beq _who
        cmp #'H'
        bne _unk
        lda #SCR_HELP
        ldx #B_MAIN             ; like the welcome screen: the prompt follows
        jmp start_screen
_who    jsr fill_who            ; the who list, then the prompt
        lda #SCR_WHO
        ldx #B_MAIN
        jmp start_screen
_ent    jsr opp_first           ; the operand names the entry point: OLM or UL

        cmp #'U'
        beq _ul
        cmp #'E'
        beq _ea
        cmp #'M'
        beq _mm
        cmp #'P'
        beq pw_start
        cmp #'O'
        bne _unk
        lda cmd_alen
        beq _olm
        ldx cur                 ; "OLM2": the argument is the whole line, as if typed at "Send to port"
        jsr lb_base
        tax
        lda cmd_arg
        sta lbuf,x
        ldx cur
        lda #1
        sta llen,x
        jmp olm_pick
_olm    jsr fill_who            ; OLM: who is online, then "Send to port"
        lda #SCR_OLM
        ldx #B_OLMS
        jmp start_screen

_mm     ldx cur                 ; ?: the main menu commands, then the question
        lda #1
        sta n_ask,x
        lda #SCR_MMENU
        ldx #B_SURES
        jmp start_screen
_ul     lda #0                  ; UL [page]: the overlay fills the list, the screen shows it
        sta ovl_op
        lda #OVL_USERS
        jsr ovl_call
        bcs _ulx
        lda #SCR_ULIST
        ldx #B_MAIN
        jmp start_screen
_ulx    jsr ovl_unavail         ; the overlay could not be loaded: one line, then the prompt
        jmp ea_show_msg
_ea     lda #2                  ; EA n: the overlay checks the account and names it
        sta ovl_op
        lda #OVL_USERS
        jsr ovl_call
        bcs _ulx
        lda ea_res
        bne ea_show_msg
        ldx cur
        lda ea_num
        sta n_ea,x
        lda #0
        sta ea_note
ea_table:                       ; the table of fields, then "Field:"
        ldx cur
        lda #B_EAC
        sta n_ean,x
        lda #SCR_EAUSER
        ldx #B_EAS
        jmp start_screen
ea_show_msg  lda #SCR_EAMSG          ; the overlay left its text in v108
        ldx #B_MAIN
        jmp start_screen

; The rest of EA (the field typed, the level, the handle, the delete answered, the new password) is
; ovl_users.asm: ea_ovl hands it the op (OP_EA*). Without the overlay the caller is told so.
ea_choose   lda #OP_EACHOOSE
            bne ea_ovl
ea_delete_yes lda #OP_EADELYES
            bne ea_ovl
ea_apply    lda #OP_EAAPPLY
            bne ea_ovl
ea_rename_in lda #OP_EARENAME
            bne ea_ovl
ea_setpw    lda #OP_EASETPW
ea_ovl      sta ovl_op
            lda #OVL_USERS
            jsr ovl_call
            bcc _ok
            jsr ovl_unavail
            jmp ea_show_msg
_ok         rts

; put_v108: AY = a zero ended text (31 characters at most) into v108, ea_res = 1
put_v108:
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
_p      lda (ZP_STR),y
        sta bi_gstr + 8 * 32,y
        beq _d
        iny
        bne _p
_d      lda #1
        sta ea_res
        rts

s_pwbad     .text "That is not your password.", 0
s_pwshort   .text "At least 4 characters.", 0
s_pwdiff    .text "The two do not match.", 0
s_pwdone    .text "Password changed.", 0
s_pwnone    .text "That account is deleted.", 0

; --- PW: the caller changes his own password; EA 3: the sysop sets one ---
pw_start:
        ldx cur
        lda #B_PWO
        sta n_ean,x
        lda #SCR_PWOLD
        ldx #B_EAS
        jmp start_screen

; reg_ovl: A = what to do (OP_*): the REG overlay (new users, PW) does it. Without the overlay a
; registration is told the board is closed to new users, and PW says it is not available.
reg_ovl:
        sta ovl_op
        pha
        lda #OVL_REG
        jsr ovl_call
        pla
        bcc _ok
        cmp #OP_PWOLD
        bcs _pw
        lda #SCR_NEWCLOSE
        ldx #B_RES
        jmp start_screen
_pw     jsr ovl_unavail
        jmp ea_show_msg
_ok     rts

ea_note     .fill 32, 0         ; the message shown above "Field:" (kept while the overlay makes the table again)
n_ean       .fill 6, 0          ; the typing state that follows the screen being shown (EA)
n_ea        .fill 6, 0          ; the account being edited, per node
n_ask       .fill 6, 0          ; the y/N question of a node: 0 "Are you sure?" (log off), 1 "see the global commands?"

n_area      .fill 6, 0              ; the area each node is in: 0 = the main menu
ar_cnt      .byte 1                 ; areas (the INIT overlay fills the tables)
ar_tab      .fill 16, 0             ; the command table of each area (area 0 = MAIN.MEN)
ar_name     .fill 72, 0             ; its name, 9 bytes each
ar_par      .fill 8, 0              ; the area it was opened from
ar_src      .fill 8, 0              ; the area whose NAME.MEN holds its commands (its own, or its parent's); 0 none
it_nm       .fill 10, 0
al_n        .byte 0
al_h        .byte 0
al_rl       .byte 0

; ---- areas: a menu with its own art, entries and prompt (SYSTEXT/MENU/<NAME>.MEN and .ASC) ----
; ar_find: AY = a name (zero ended; a space ends it too) -> C=0, A = the area; C=1 none
ar_find:
        sta ZP_STR
        sty ZP_STR+1
        ldx #1
_a      cpx ar_cnt
        bcs _no
        stx al_n
        txa
        asl a
        asl a
        asl a
        clc
        adc al_n                ; * 9
        tax
        ldy #0
_c      lda (ZP_STR),y
        cmp #' '
        bne _nsp
        lda #0
_nsp    cmp ar_name,x
        bne _nx
        cmp #0
        beq _hit
        inx
        iny
        cpy #9
        bcc _c
_nx     ldx al_n
        inx
        bne _a
_hit    lda al_n
        clc
        rts
_no     sec
        rts

; ar_nptr: A = an area -> ZP_STR = its name
ar_nptr:
        sta al_n
        asl a
        asl a
        asl a
        clc
        adc al_n
        clc
        adc #<ar_name
        sta ZP_STR
        lda #>ar_name
        adc #0
        sta ZP_STR+1
        rts

; ar_dir: A = an area (1 or more) -> the module folder of its files in sc_dir/sc_dlen2: the name of the area
; at the top of its chain (the one the main menu opens), so ANSIGAME, opened from PFILES, is in PFILES
ar_dir: tax
_up     lda ar_par,x
        beq _top
        tax
        bne _up
_top    txa
        jsr ar_nptr
        ldy #0
_c      lda (ZP_STR),y
        sta sc_dir,y
        beq _d
        iny
        bne _c
_d      sty sc_dlen2
        lda #0
        sta sc_cwdok
        rts

; ar_ct: ZP_CT = the command table of the area of this node (C=1: none)
ar_ct:  ldx cur
        lda n_area,x
        asl a
        tax
        lda ar_tab,x
        sta ZP_CT
        lda ar_tab+1,x
        sta ZP_CT+1
        ora ZP_CT
        bne _ok
        sec
        rts
_ok     clc
        rts

; the text goes to ($F7)
ob_put: sty al_y
        ldy #0
        sta ($F7),y
        inc $F7
        bne _r
        inc $F8
_r      ldy al_y
        rts

ob_str: sta ZP_STR
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _d
        jsr ob_put
        iny
        bne _l
_d      rts

ob_dec: cmp #10
        bcs _t
        pha
        lda #' '
        jsr ob_put
        pla
        ora #'0'
        jmp ob_put
_t      ldx #'0'
_l      cmp #10
        bcc _u
        sbc #10
        inx
        bne _l
_u      pha
        txa
        jsr ob_put
        pla
        ora #'0'
        jmp ob_put

area_start:
        lda cmd_opp
        ldy cmd_opp+1
        jsr ar_find
        bcs area_unk
area_go ldx cur
        sta n_area,x
        jsr set_area_name
        jmp area_show
area_unk:
        lda #SCR_UNK
        ldx #B_UNK
        jmp start_screen

area_back:
        ldx cur
        ldy n_area,x
        lda ar_par,y            ; one level up
        ldy cmd_bang            ; Q! goes all the way to the main prompt
        beq _ab
        lda #0
_ab
        sta n_area,x
        jsr set_area_name
        ldx cur
        lda n_area,x
        bne _up
        lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen
_up     jmp area_show

; a number typed in an area: its n-th entry (an area or a PFile)
area_select:
        lda cmd_alen
        beq area_unk
        lda #0
        sta al_n
        tay
_d      lda cmd_arg,y
        beq _dn
        sec
        sbc #'0'
        cmp #10
        bcs area_unk
        sta al_h
        lda al_n
        asl a
        asl a
        clc
        adc al_n
        asl a
        clc
        adc al_h
        sta al_n
        iny
        bne _d
_dn     lda al_n
        beq area_unk
        sta al_y
        jsr ar_ct
        bcs area_unk
        lda #0
        sta al_h
_r      ldy #0
        lda (ZP_CT),y
        beq area_unk
        sta al_rl
        ldy #2
        lda (ZP_CT),y
        cmp #CA_ITEM
        bne _nx
        ldy #1
        lda (ZP_CT),y
        ldx cur
        cmp n_level,x
        beq _v
        bcs _nx
_v      inc al_h
        lda al_h
        cmp al_y
        bne _nx
        ldy #3
        lda (ZP_CT),y
        clc
        adc #4
        tay
        ldx #0
_cp     lda (ZP_CT),y
        beq _ce
        cmp #' '
        beq _ce
        sta it_nm,x
        iny
        inx
        cpx #9
        bcc _cp
_ce     lda #0
        sta it_nm,x
        lda #<it_nm
        ldy #>it_nm
        jsr ar_find
        bcc area_go
        lda #<it_nm             ; not an area: a PFile
        sta cmd_opp
        lda #>it_nm
        sta cmd_opp+1
        jmp pf_start
_nx     lda ZP_CT
        clc
        adc al_rl
        sta ZP_CT
        bcc _r
        inc ZP_CT+1
        jmp _r

; area_show: the art of the area (NAME.ASC, if there is one), the list of its entries, then its prompt
area_show:
        lda #1
        jsr set_bundle
        ldx cur
        lda n_area,x
        jsr ar_dir              ; the files of an area are in its module's folder
        ldx cur
        lda n_area,x
        jsr ar_nptr
        ldy #0
_n      lda (ZP_STR),y
        beq _nd
        sta sc_name,y
        iny
        bne _n
_nd     ldx #0
_e      lda s_asc,x
        sta sc_name,y
        beq _ed
        inx
        iny
        bne _e
_ed     sty sc_nlen
        jsr scr_dyn
        bcc _have
        lda #<TR_BASE
        sta ms_lo
        lda #>TR_BASE
        sta ms_hi
        lda #0
        sta ms_len_lo
        sta ms_len_hi
_have   clc
        lda ms_lo
        adc ms_len_lo
        sta $F7
        lda ms_hi
        adc ms_len_hi
        sta $F8
        jsr area_list
        sec
        lda $F7
        sbc ms_lo
        sta ms_len_lo
        lda $F8
        sbc ms_hi
        sta ms_len_hi
        lda ms_len_lo
        ora ms_len_hi
        bne _show
        lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen
_show   lda #B_MAIN             ; the prompt follows
        sta want
        lda #0
        sta raw
        jsr begin_screen
        jmp run_sync

; area_list: the entries of the area as a numbered list, appended at ($F7)
area_list:
        jsr ar_ct
        bcs _done
        lda #0
        sta al_n
        sta al_h
_rec    ldy #0
        lda (ZP_CT),y
        beq _done
        sta al_rl
        ldy #2
        lda (ZP_CT),y
        cmp #CA_ITEM
        bne _next
        ldy #1
        lda (ZP_CT),y
        ldx cur
        cmp n_level,x
        beq _vis
        bcs _next
_vis    lda al_h
        bne _row
        inc al_h
        lda #<s_alh
        ldy #>s_alh
        jsr ob_str
_row    inc al_n
        lda #<s_al1
        ldy #>s_al1
        jsr ob_str
        lda al_n
        jsr ob_dec
        lda #<s_al2
        ldy #>s_al2
        jsr ob_str
        ldy #3                  ; the description: after the name and the spaces
        lda (ZP_CT),y
        clc
        adc #4
        adc ZP_CT
        sta ZP_STR
        lda ZP_CT+1
        adc #0
        sta ZP_STR+1
        ldy #0
_w      lda (ZP_STR),y          ; the name of the entry
        beq _dd
        cmp #' '
        beq _sp
        iny
        bne _w
_sp     lda (ZP_STR),y          ; the spaces
        cmp #' '
        bne _dd
        iny
        bne _sp
_dd     tya
        clc
        adc ZP_STR
        pha
        lda ZP_STR+1
        adc #0
        tay
        pla
        jsr ob_str
        lda #<s_al3
        ldy #>s_al3
        jsr ob_str
_next   lda ZP_CT
        clc
        adc al_rl
        sta ZP_CT
        bcc _rec
        inc ZP_CT+1
        jmp _rec
_done   rts

; area_prompt: the prompt of an area: its TITLE (or its name) in the colours of the main prompt
area_prompt:
        lda #<TR_BASE
        sta $F7
        lda #>TR_BASE
        sta $F8
        lda #<s_ap1
        ldy #>s_ap1
        jsr ob_str
        ldx cur
        lda n_area,x
        jsr ar_title            ; al_rl/al_y: the title of the area, or its name
lda al_rl
        ldy al_y
        jsr ob_str
        lda #<s_ap2
        ldy #>s_ap2
        jsr ob_str
        lda #<TR_BASE
        sta ms_lo
        lda #>TR_BASE
        sta ms_hi
        sec
        lda $F7
        sbc ms_lo
        sta ms_len_lo
        lda $F8
        sbc ms_hi
        sta ms_len_hi
        lda #0
        sta raw
        jsr begin_screen
        jmp run_sync

; ar_title: A = an area number -> al_rl/al_y = its title (the last TITLE of its commands and list), else its name.
; (The command table found is the one of the area of node cur.)
ar_title:
        jsr ar_nptr             ; (the name, unless there is a title)
        lda ZP_STR
        sta al_rl
        lda ZP_STR+1
        sta al_y
        jsr ar_ct
        bcs _tt
_t      ldy #0
        lda (ZP_CT),y
        beq _tt
        sta al_h
        ldy #2
        lda (ZP_CT),y
        cmp #CA_TITLE
        bne _nx
        ldy #3
        lda (ZP_CT),y
        clc
        adc #4
        adc ZP_CT
        sta al_rl
        lda ZP_CT+1
        adc #0
        sta al_y
        jmp _nx                 ; (the last TITLE counts: the list file overrides the command file)
_nx     lda ZP_CT
        clc
        adc al_h
        sta ZP_CT
        bcc _t
        inc ZP_CT+1
        jmp _t
_tt     rts

; set_area_name: v49 (bi_name) of node cur = the title of its area, "Main Menu" at the main menu
set_area_name:
        ldx cur
        lda n_area,x
        beq _main
        jsr ar_title
        lda al_rl
        sta ZP_STR
        lda al_y
        sta ZP_STR+1
        jmp _go
_main   lda #<s_area
        sta ZP_STR
        lda #>s_area
        sta ZP_STR+1
_go     lda cur
        asl a
        asl a
        asl a
        asl a
        clc
        adc cur
        tax
        ldy #0
_c      lda (ZP_STR),y
        beq _e
        sta bi_name,x
        inx
        iny
        cpy #16
        bcc _c
_e      lda #0
        sta bi_name,x
        rts

; who_area: X = a port that is in an area or a PFile: its name (at most 8 characters) to (ZP_RG)
who_area:
        lda cur
        pha
        stx cur
        lda bstate,x
        cmp #B_PF
        bne _ar
        lda pf_nslot,x          ; the PFile: pf_names + slot * 9
        asl a
        asl a
        asl a
        clc
        adc pf_nslot,x
        clc
        adc #<pf_names
        sta ZP_STR
        lda #>pf_names
        adc #0
        sta ZP_STR+1
        jmp _cp
_ar     lda n_area,x
        jsr ar_title
        lda al_rl
        sta ZP_STR
        lda al_y
        sta ZP_STR+1
_cp     pla
        sta cur
        ldy #0
_l      lda (ZP_STR),y
        beq _e
        sta (ZP_RG),y
        iny
        cpy #8
        bcc _l
_e      lda #0
        sta (ZP_RG),y
        rts

al_y        .byte 0
s_asc       .byte 46, 65, 83, 67, 0                     ; .ASC
s_ap1       .byte 25, 110, 49, 25, 99, 53, 0            ; ^Yn1 ^Yc5
s_ap2       .byte 25, 99, 54, 58, 32, 25, 99, 55, 0     ; ^Yc6 ": " ^Yc7
s_alh       .byte 25, 110, 49, 25, 99, 55, 35, 35, 32, 68, 101, 115, 99, 114, 105, 112, 116, 105, 111, 110, 25, 110, 49, 0   ; ^Yc7 "## Description" ^Yn1
s_al1       .byte 25, 99, 102, 0                        ; ^Ycf
s_al2       .byte 32, 25, 99, 51, 0                     ; " " ^Yc3
s_al3       .byte 25, 110, 49, 0                        ; ^Yn1

; opp_first: A = the first letter of the operand, upper case
opp_first:
        lda cmd_opp
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        jmp cmd_upc

cmd_line    .fill 20, 0
n_level     .fill 6, 0              ; the access level of the user on each node (users.asm UR_LEVEL)

; --- status: node states, calls, last disk read ---
show:
        lda #$13                ; HOME
        jsr CHROUT
        lda #13
        jsr CHROUT
        jsr clock_show          ; second line: the date and time
        lda #13
        jsr CHROUT
        ldx #1
_s      stx cur
        lda #$CE                ; N (a capital in the mixed case set)
        jsr CHROUT
        lda cur
        clc
        adc #'0'
        jsr CHROUT
        lda #':'
        jsr CHROUT
        lda #' '
        jsr CHROUT
        ldx cur
        lda node_state,x
        asl a
        asl a
        asl a
        sta ti
        lda #8
        sta tn
_t      ldx ti
        lda st_text,x
        jsr CHROUT
        inc ti
        dec tn
        bne _t
        lda #13
        jsr CHROUT
        ldx cur
        inx
        cpx mux_nodes
        beq _s
        bcc _s
        #print s_calls
        lda #0
        ldx mux_calls
        jsr LINPRT
        #print s_drops
        lda #0
        ldx drop_cnt
        jsr LINPRT
        lda drop_cnt
        beq _nodrop
        lda #' '
        jsr CHROUT
        lda #'$'
        jsr CHROUT
        lda drop_err
        jsr print_hex
        lda #'/'
        jsr CHROUT
        lda drop_why
        jsr print_hex
_nodrop
        #print s_disk
        lda #0
        ldx last_load
        jsr LINPRT
        #print s_max
        lda #0
        ldx max_load
        jsr LINPRT
        lda busy_flag
        beq _nb
        cmp #2
        beq _w
        #print s_busy
        rts
_w      #print s_wait
        rts
_nb     #print s_cmenu
        rts

; --- the status screen: CONSOLE/CACHED.ASC [STATUS], or the built-in one (show) ---
; F1: status screen on/off
status_toggle:
        lda stat_on
        eor #1
        sta stat_on
        bne _on
        lda #$93                ; off: a blank screen, no text at all
        jsr CHROUT
        jmp loop
_on     lda #1
        sta stat_dirty
        jmp loop

; status_draw: draw the status screen when something on it changed (or the screen was cleared)
status_draw:
        jsr status_sig
        cmp last_sig
        bne _go
        lda stat_dirty
        beq _r
_go     sta last_sig
        lda stat_dirty
        beq status_now
        lda #0
        sta stat_dirty
        lda #$93                ; clear: whatever was on the screen is gone
        jsr CHROUT
        jmp status_now
_r      rts
; status_art: show the logon banner (LOGON.P40) raw at the top; st_row = the row below it
status_art:
        lda #0
        sta st_row
        ldx #0
        stx cur
        lda #SCR_LOGON
        sta which
        lda #B_IDLE
        sta want
        lda #TERM_PET
        sta nterm
        lda #39
        sta ncols
        lda #VAR_SEQ
        jsr try_over
        bcs _none
        jsr begin_screen
        jsr run_sync
        lda $D6                 ; the cursor row after the banner
        sta st_row
_none   lda #0
        sta raw
        rts
st_row      .byte 0
st_goto     .byte 0
st_gcol     .byte 0
; cur_to_row: cursor to the row below the banner, column 0 (home, then down)
cur_to_row:
        lda st_row
        sta st_goto
        lda #0
        sta st_gcol
; cur_goto: cursor to row st_goto, column st_gcol (home, down, right)
cur_goto:
        lda #$13
        jsr CHROUT
        lda st_goto
        sta tmp_a
_dn     lda tmp_a
        beq _rt
        lda #$11
        jsr CHROUT
        dec tmp_a
        jmp _dn
_rt     lda st_gcol
        sta tmp_a
_rr     lda tmp_a
        beq _rd
        lda #$1D
        jsr CHROUT
        dec tmp_a
        jmp _rr
_rd     rts
; status_now: draw it now (below the banner)
status_now:
        jsr status_screen
        bcc _box
        jsr show                ; no STATUS screen on the drive: the built-in one
        jmp link_note
_box    jsr draw_box            ; the frame goes straight into screen memory
        jmp link_note           ; and below it, "link is down" while there is no relay

; the title in the top line: cap, "Ultimate64 BBS v<version>", cap (screen codes; the version is text made at assembly)
TTL_N       = 18 + len(BBSVER)
TTL_COL     = 1 + ((38 - TTL_N) >> 1)
ttl_chr     .byte $73
            .byte $55, $0C, $14, $09, $0D, $01, $14, $05, $36, $34, $20, $42, $42, $53, $20   ; Ultimate64 BBS
            .byte $16                   ; v
            .enc "scr"
            .cdef " @", $20
            .cdef "az", $01
            .cdef "AZ", $41
            .text BBSVER
            .enc "none"
            .byte $6B
ttl_col     .byte 3
            .fill 15, 7
            .byte 4
            .fill len(BBSVER), 1
            .byte 3
; draw_box: a line-drawing frame around rows 0-6, all 40 columns, in cyan
draw_box:
        lda #$70
        sta $0400
        lda #$6E
        sta $0400+39
        lda #$6D
        sta $0400+6*40
        lda #$7D
        sta $0400+6*40+39
        ldx #38
_h      lda #$40
        sta $0400,x
        sta $0400+6*40,x
        lda #3
        sta $D800,x
        sta $D800+6*40,x
        dex
        bne _h
        lda #3
        sta $D800
        sta $D800+39
        sta $D800+6*40
        sta $D800+6*40+39
        ldx #TTL_N-1            ; the title, centered in the top line
_t      lda ttl_chr,x
        sta $0400+TTL_COL,x
        lda ttl_col,x
        sta $D800+TTL_COL,x
        dex
        bpl _t
        .for r = 1, r < 6, r += 1
        lda #$5D
        sta $0400+r*40
        sta $0400+r*40+39
        lda #3
        sta $D800+r*40
        sta $D800+r*40+39
        .next
        lda #11                 ; reserved keys, dark gray: F2 View, F4 Resv (row 4), F6 Resv (row 5)
        .for c = 11, c < 18, c += 1
        sta $D800+4*40+c
        sta $D800+5*40+c
        .next
        .for c = 28, c < 35, c += 1
        sta $D800+4*40+c
        .next
        jsr rl_free             ; a caller is online: setup and reload are refused, show them dark gray
        bcs _ok
        lda #11
        .for c = 19, c < 27, c += 1
        sta $D800+4*40+c        ; F3 Setup
        .next
        .for c = 1, c < 10, c += 1
        sta $D800+5*40+c        ; F5 Reload
        .next
_ok     jmp draw_up

; status_sig: A = a checksum of everything the status screen shows
status_sig:
        lda node_state+1
        clc
        adc node_state+2
        rol a
        adc node_state+3
        rol a
        adc node_state+4
        rol a
        adc mux_calls
        rol a
        adc drop_cnt
        rol a
        adc last_load
        rol a
        adc max_load
        rol a
        adc busy_flag
        rol a
        adc clk_ok
        rol a
        adc clk_buf+22
        rol a
        adc clk_buf+21
        rts

; status_screen: run [STATUS] on the console (node 0). C=1: there is no such screen.
status_screen:
        lda bund_ok+3
        beq _no
        jsr fill_globals
        ldx #0
        stx cur
        lda #SCR_STATUS
        sta which
        lda #0
        sta raw
        lda #B_IDLE
        sta want
        lda #TERM_PET
        sta nterm
        lda #39
        sta ncols
        jsr try_bundle
        bcs _no
        jsr begin_screen
        jsr run_sync
        clc
        rts
_no     sec
        rts

; fill_globals: copy what the STATUS screen may show into the interpreter's globals
fill_globals:
        lda mux_calls
        sta bi_gnum
        lda drop_cnt
        sta bi_gnum+2
        lda last_load
        sta bi_gnum+4
        lda max_load
        sta bi_gnum+6
        lda mux_nodes
        sta bi_gnum+8
        lda #<BUILD
        sta bi_gnum+10
        lda #>BUILD
        sta bi_gnum+11
        lda #0
        sta bi_gnum+1
        sta bi_gnum+3
        sta bi_gnum+5
        sta bi_gnum+7
        sta bi_gnum+9
        ldx #1                  ; node states: 8 characters each
_ns     stx tmp_a
        dex                     ; the slot: bi_gstr + (node - 1) * 32
        txa
        asl a
        asl a
        asl a
        asl a
        asl a
        tax
        ldy tmp_a
        lda node_state,y
        cmp #2
        beq _call
        cmp #3
        bcc _sok
        lda #0
_sok    asl a                   ; Down / Ready: the 8 character state text
        asl a
        asl a
        tay
        lda #8
        sta tmp_b
_nc     lda st_asc,y
        sta bi_gstr,x
        iny
        inx
        dec tmp_b
        bne _nc
        jmp _hz
_call   lda tmp_a               ; a caller is on: user name, module, logon time
        asl a
        asl a
        asl a
        asl a
        clc
        adc tmp_a               ; * 17 = this node's slice of bi_handle
        tay
_hn     txa                     ; the user name, at most 10 characters
        and #$1F
        cmp #10
        bcs _hm
        lda bi_handle,y
        beq _hp
        sta bi_gstr,x
        inx
        iny
        bne _hn
_hp     txa                     ; pad the name to 10 characters
        and #$1F
        cmp #10
        bcs _hm
        lda #' '
        sta bi_gstr,x
        inx
        bne _hp
_hm     lda #' '
        sta bi_gstr,x
        inx
        ldy tmp_a
        lda node_where,y        ; the module, 4 characters
        asl a
        asl a
        tay
        lda #4
        sta tmp_b
_mn     lda mod_short,y
        bne _mk
        lda #' '
_mk     sta bi_gstr,x
        inx
        iny
        dec tmp_b
        bne _mn
_hz     lda #0
        sta bi_gstr,x
        ldx tmp_a
        inx
        cpx #5
        bcc _ns
        lda #0                  ; the clock: all, the date, the time
        sta bi_gstr+128
        sta bi_gstr+160
        sta bi_gstr+192
        lda clk_ok
        beq _busy
        ldy #3                  ; the short clock for the status screen: SUN 11/29 04:21:33
_k1     lda clk_buf,y
        sta bi_gstr+128,y
        dey
        bpl _k1
        ldy #4
_k2     lda clk_buf+9,y
        sta bi_gstr+132,y
        dey
        bpl _k2
        ldy #8
_k3     lda clk_buf+14,y
        sta bi_gstr+137,y
        dey
        bpl _k3
        lda #0
        sta bi_gstr+146
        ldy #0
_c2     lda clk_buf,y
        sta bi_gstr+160,y
        iny
        cpy #14
        bcc _c2
        lda #0
        sta bi_gstr+174
        ldy #0
_c3     lda clk_buf+15,y
        sta bi_gstr+192,y
        iny
        cpy #8
        bcc _c3
        lda #0
        sta bi_gstr+200
_busy   lda #0
        sta bi_gstr+224
        lda busy_flag
        beq _x
        ldy #0
        cmp #2
        bne _b
_w      lda m_wait,y
        sta bi_gstr+224,y
        beq _x
        iny
        cpy #31
        bcc _w
        bcs _z
_b      lda m_online,y
        sta bi_gstr+224,y
        beq _x
        iny
        cpy #31
        bcc _b
_z      lda #0
        sta bi_gstr+255
_x      rts

; note_logon: remember the time (HH:MM) at which node cur's caller arrived
note_logon:
        ldx cur
        lda ur_rec+UR_LEVEL     ; the access level of the user who logged on
        sta n_level,x
        lda #1
        sta stat_dirty          ; the console shows the name and time: draw it again
        lda cur
        asl a
        sta tmp_b
        asl a
        clc
        adc tmp_b               ; * 6
        tax
        lda clk_ok
        beq _none
        ldy #0
_c      lda clk_buf+15,y
        sta logon_t,x
        inx
        iny
        cpy #5
        bcc _c
        lda #0
        sta logon_t,x
        rts
_none   ldy #0
_d      lda s_nolog,y
        sta logon_t,x
        inx
        iny
        cpy #6
        bcc _d
        rts

; fill_who: what the WHO screen shows, for ports 0-4: v108-v112 the user name (or what the
; port is doing), v113-v117 the logon time (empty when nobody is on)
fill_who:
        ldx #0
_n      stx tmp_a
        lda tmp_a               ; the name slot: bi_gstr + 256 + port * 32
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<(bi_gstr+256)
        sta ZP_RG
        lda #>(bi_gstr+256)
        adc #0
        sta ZP_RG+1
        ldx tmp_a
        lda node_state,x
        cmp #2
        beq _user
        txa
        beq _local
        lda node_state,x
        cmp #1
        beq _wait
        lda #<s_down
        ldy #>s_down
        bne _fix
_local  lda #<s_who0
        ldy #>s_who0
        bne _fix
_wait   lda #<s_waiting
        ldy #>s_waiting
_fix    sta ZP_STR
        sty ZP_STR+1
        jsr who_copy
        jmp _time
_user   lda tmp_a               ; the handle: bi_handle + port * 17
        asl a
        asl a
        asl a
        asl a
        clc
        adc tmp_a
        clc
        adc #<bi_handle
        sta ZP_STR
        lda #>bi_handle
        adc #0
        sta ZP_STR+1
        jsr who_copy
_time   lda tmp_a               ; the time slot: bi_gstr + 416 + port * 32
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<(bi_gstr+416)
        sta ZP_RG
        lda #>(bi_gstr+416)
        adc #0
        sta ZP_RG+1
        ldx tmp_a
        lda node_state,x
        cmp #2
        bne _none
        lda tmp_a               ; logon_t + port * 6
        asl a
        sta tmp_b
        asl a
        clc
        adc tmp_b
        clc
        adc #<logon_t
        sta ZP_STR
        lda #>logon_t
        adc #0
        sta ZP_STR+1
        jsr who_copy
        jmp _mod
_none   ldy #0
        lda #0
        sta (ZP_RG),y
_mod    lda tmp_a               ; the module slot: bi_gstr + 576 + port * 32
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<(bi_gstr+576)
        sta ZP_RG
        lda #>(bi_gstr+576)
        adc #0
        sta ZP_RG+1
        ldy #0
        tya
        sta (ZP_RG),y
        ldx tmp_a
        lda node_state,x
        cmp #2
        bne _next
        lda bstate,x            ; in a PFile or an area: its name instead of "Main"
        cmp #B_PF
        beq _inar
        lda n_area,x
        beq _inmod
_inar   jsr who_area            ; (X = the port; (ZP_RG) = the module slot)
        jmp _next
_inmod  lda node_where,x        ; mod_names + where * 8
        asl a
        asl a
        asl a
        clc
        adc #<mod_names
        sta ZP_STR
        lda #>mod_names
        adc #0
        sta ZP_STR+1
        jsr who_copy
_next   ldx tmp_a
        inx
        cpx #5
        bcs _end
        jmp _n
_end    rts

; who_copy: the zero terminated string at (ZP_STR) to (ZP_RG), at most 31 characters
who_copy:
        ldy #0
_l      lda (ZP_STR),y
        beq _e
        sta (ZP_RG),y
        iny
        cpy #31
        bcc _l
_e      lda #0
        sta (ZP_RG),y
        rts

; --- online messages (OLM) ---
; om_base: A = cur * 48, the node's slice of omsg
om_base:
        lda cur
mul48:  asl a
        asl a
        asl a
        asl a
        sta tmp_c
        asl a
        clc
        adc tmp_c
        rts

; olm_cancel: nothing sent, back to the prompt
olm_cancel:
        lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen
olm_bad lda #SCR_OLMNO          ; no such user, busy, or yourself
        ldx #B_MAIN
        jmp start_screen

; olm_pick: the port typed after "Send to port": must be another caller with no message waiting
olm_pick:
        ldx cur
        lda llen,x
        beq olm_cancel
        jsr lb_base
        tax
        lda lbuf,x
        sec
        sbc #'0'
        bcc olm_bad             ; (port 0 is the console: fine while the sysop is logged on there)
        cmp mux_nodes
        beq _ok
        bcs olm_bad
_ok     tay                     ; (yourself is fine too)
        lda node_state,y
        cmp #2
        bne olm_bad
        lda olm_from,y
        bne olm_bad
        ldx cur
        tya
        sta olm_to,x
        lda #SCR_OLMMSG
        ldx #B_OLMMS
        jmp start_screen

; olm_send: the message is typed: queue it for the other caller (shown at their next idle prompt)
olm_send:
        ldx cur
        lda llen,x
        beq olm_cancel
        jsr om_base
        clc
        adc llen,x
        tax
        lda #0
        sta omsg,x
        ldx cur
        ldy olm_to,x
        lda node_state,y
        cmp #2
        bne olm_bad
        lda olm_from,y
        bne olm_bad
        sty tmp_a
        jsr om_base
        tax                     ; the message, 48 bytes, into the inbox of the other caller
        lda tmp_a
        jsr mul48
        tay
        lda #48
        sta tmp_b
_cp     lda omsg,x
        sta inbox,y
        inx
        iny
        dec tmp_b
        bne _cp
        lda tmp_a               ; the time it was sent: olm_time + target * 6
        asl a
        sta tmp_b
        asl a
        clc
        adc tmp_b
        tay
        ldx #0
        lda clk_ok
        beq _none
_t      lda clk_buf+15,x
        sta olm_time,y
        inx
        iny
        cpx #5
        bcc _t
        lda #0
        sta olm_time,y
        beq _fin
_none   lda s_nolog,x
        sta olm_time,y
        inx
        iny
        cpx #6
        bcc _none
_fin    ldy tmp_a
        lda cur
        clc
        adc #1                  ; (0 = no message)
        sta olm_from,y
        ldx tmp_a               ; show it to the sender too: "Message to NAME at TIME:"
        ldy tmp_a
        jsr olm_fill
        lda #SCR_OLMOK
        ldx #B_MAIN
        jsr start_screen
        jmp run_sync

; olm_fill: X = the node whose handle is shown, Y = the node whose inbox text and time are shown:
; v123 name, v124 text (two slots), v126 time
olm_fill:
        sty tmp_b
        txa
        asl a
        asl a
        asl a
        asl a
        stx tmp_a
        clc
        adc tmp_a               ; * 17: the handle
        tax
        ldy #0
_n      lda bi_handle,x
        beq _ne
        sta bi_gstr+736,y
        inx
        iny
        bne _n
_ne     lda #0
        sta bi_gstr+736,y
        lda tmp_b               ; the text: inbox + node * 48
        jsr mul48
        tax
        ldy #0
_m      lda inbox,x
        sta bi_gstr+768,y
        beq _me
        inx
        iny
        bne _m
_me     lda tmp_b               ; the time: olm_time + node * 6
        asl a
        sta tmp_a
        asl a
        clc
        adc tmp_a
        tax
        ldy #0
_tm     lda olm_time,x
        sta bi_gstr+832,y
        beq _te
        inx
        iny
        bne _tm
_te     rts

; olm_deliver: node cur is idle at the prompt and a message waits
olm_deliver:
        ldx cur
        lda olm_from,x
        sec
        sbc #1
        sta olm_to,x            ; a reply goes back to the sender
        tax
        ldy cur
        jsr olm_fill
        ldx cur
        lda #0
        sta olm_from,x
        lda #SCR_OLMRX
        ldx #B_OLMRS
        jsr start_screen
        jmp run_sync

; olmr_key: a message was shown. Y replies, any other key (Enter) goes on to the prompt
olmr_key:
        jsr node_getc
        bcs _x
        cmp #$0A
        beq _x
        cmp #0
        beq _x
        and #$5F
        cmp #'Y'
        beq _y
        jmp olm_cancel
_y      lda #<m_crlf            ; the Y is not echoed: a blank line before "Message:"
        ldy #>m_crlf
        jsr node_puts
        lda #SCR_OLMMSG
        ldx #B_OLMMS
        jmp start_screen
_x      rts

olm_from    .fill 6, 0              ; per node: the sender + 1 of a waiting message (0: none)
olm_to      .fill 6, 0              ; per node: who it is writing to (or replying to)
olm_time    .fill 6 * 6, 0          ; when the waiting message was sent, HH:MM

print_str:
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
_p      sty psi
        lda (ZP_STR),y
        beq _e
        jsr CHROUT
        ldy psi
        iny
        bne _p
_e      rts

print_hex:
        pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr _nib
        pla
        and #$0F
_nib    cmp #10
        bcc _d
        adc #6
_d      adc #'0'
        cmp #$41
        bcc _o
        ora #$80                ; A-F as capitals in the mixed case set
_o      jmp CHROUT

cur         .byte 0
ti          .byte 0
tn          .byte 0
psi         .byte 0
want        .byte 0
which       .byte 0
tmp_a       .byte 0
lc          .byte 0
ck_i        .byte 0
tries       .fill 6, 0              ; empty user names entered so far, per node

; --- seconds, idle timeout and account lockout ---
secs        .word 0                 ; seconds since start (wraps after 18 hours: only differences are used)
sec_last    .byte 0
ts_n        .byte 60
idle_warn_s .word 0                 ; 0 = off: the idle timeout is switched off until it is rebuilt as part of the access levels (it was 300 and 360)
idle_out_s  .word 0
act_lo      .fill 6, 0              ; per node: when the caller last sent anything
act_hi      .fill 6, 0
a_tail      .fill 6, 0              ; per node: the ring's write position at that time
warned      .fill 6, 0
ic_lo       .byte 0
ic_hi       .byte 0
LK_SLOTS    = 8
LK_FAILS    = 5
LK_SECS     = 600
lk_idx      .fill LK_SLOTS, 0       ; user number (0 = free slot)
lk_cnt      .fill LK_SLOTS, 0       ; failed passwords
lk_lo       .fill LK_SLOTS, 0       ; locked until (seconds)
lk_hi       .fill LK_SLOTS, 0
lk_next     .byte 0
lk_slot     .byte 0

; tick_secs: count whole seconds (60 jiffies a second, 50 on a PAL machine)
tick_secs:
        ldx $02A6
        lda jps_tab,x
        sta ts_n
_t      lda JIFFY
        sec
        sbc sec_last
        cmp ts_n
        bcc _r
        lda sec_last
        clc
        adc ts_n
        sta sec_last
        inc secs
        bne _u
        inc secs+1
_u      jsr up_tick
        jmp _t
_r      rts
jps_tab     .byte 60, 50

; up_tick: one more second of uptime (days, hours, minutes, seconds since the board started)
up_tick:
        inc up_s
        lda up_s
        cmp #60
        bcc _r
        lda #0
        sta up_s
        inc up_m
        lda up_m
        cmp #60
        bcc _r
        lda #0
        sta up_m
        inc up_h
        lda up_h
        cmp #24
        bcc _r
        lda #0
        sta up_h
        lda up_d
        cmp #99
        bcs _r
        inc up_d
_r      rts
up_s        .byte 0
up_m        .byte 0
up_h        .byte 0
up_d        .byte 0
up_n        .byte 0
up_txt      .fill 24, 0

; put_num: A = 0-99 as one or two digits at up_txt,x.  put_two: always two digits
put_num:
        sec
        ldy #0
_l      sbc #10
        bcc _d
        iny
        jmp _l
_d      adc #10
        pha
        tya
        beq _o
        ora #$30
        sta up_txt,x
        inx
_o      pla
        ora #$30
        sta up_txt,x
        inx
        rts
put_two:
        sec
        ldy #0
_l      sbc #10
        bcc _d
        iny
        jmp _l
_d      adc #10
        pha
        tya
        ora #$30
        sta up_txt,x
        inx
        pla
        ora #$30
        sta up_txt,x
        inx
        rts

; draw_up: "Up 0d 03:04:05" next to the clock on the first line, in screen codes
UP_COL = 22
draw_up:
        ldx #0
        lda #$55                ; U
        sta up_txt,x
        inx
        lda #$10                ; p
        sta up_txt,x
        inx
        lda #$20
        sta up_txt,x
        inx
        lda up_d
        jsr put_num
        lda #$04                ; d
        sta up_txt,x
        inx
        lda #$20
        sta up_txt,x
        inx
        lda up_h
        jsr put_two
        lda #$3A
        sta up_txt,x
        inx
        lda up_m
        jsr put_two
        lda #$3A
        sta up_txt,x
        inx
        lda up_s
        jsr put_two
        stx up_n
        ldx #0
_cp     lda up_txt,x
        sta $0400+40+UP_COL,x
        lda #15
        sta $D800+40+UP_COL,x
        inx
        cpx up_n
        bcc _cp
        rts

; idle_reset: node cur has just been heard from (or has just called)
idle_reset:
        ldx cur
        lda secs
        sta act_lo,x
        lda secs+1
        sta act_hi,x
        lda ring_tail,x
        sta a_tail,x
        lda #0
        sta warned,x
        rts

; idle_check: node cur (not the console): warn at the prompt, log off after the limit
idle_check:
        ldx cur
.if TESTCON == 0
        beq _r                  ; the console is exempt (a test build, -D TESTCON=1, is not)
.endif
        lda bstate,x            ; only where a caller is typing or waiting for a key
        cmp #B_KEY
        beq _ok
        cmp #B_LUSER
        bcc _r
_ok     lda ring_tail,x
        cmp a_tail,x
        beq _same
        jmp idle_reset          ; they sent something
_same   lda secs                ; ic = seconds since the last byte
        sec
        sbc act_lo,x
        sta ic_lo
        lda secs+1
        sbc act_hi,x
        sta ic_hi
        lda idle_out_s
        ora idle_out_s+1
        beq _w                  ; 0 = no limit
        lda ic_lo
        cmp idle_out_s
        lda ic_hi
        sbc idle_out_s+1
        bcc _w
        lda #3                  ; log off: show the notice, then goodbye
        sta tries,x
        lda #<ev_idle
        ldy #>ev_idle
        jsr log_event
        lda #SCR_IDLEOUT
        ldx #B_RES
        jmp start_screen
_w      ldx cur
        lda warned,x
        bne _r
        lda idle_warn_s
        ora idle_warn_s+1
        beq _r
        lda ic_lo
        cmp idle_warn_s
        lda ic_hi
        sbc idle_warn_s+1
        bcc _r
        lda bstate,x
        cmp #B_KEY
        bne _r
        lda llen,x
        bne _r
        lda #1
        sta warned,x
        lda #SCR_IDLEWARN
        ldx #B_PROMPT
        jmp start_screen
_r      rts

; lk_find: A = user number -> C=0 and Y = its slot, C=1 none
lk_find:
        ldy #LK_SLOTS-1
_f      cmp lk_idx,y
        beq _y
        dey
        bpl _f
        sec
        rts
_y      clc
        rts

; lock_check: C=1 if the user of node cur is locked out (callers only, not the console)
lock_check:
        ldx cur
.if TESTCON == 0
        beq _no
.endif
        lda n_uidx,x
        beq _no
        jsr lk_find
        bcs _no
        lda lk_cnt,y
        cmp #LK_FAILS
        bcc _no
        lda secs
        cmp lk_lo,y
        lda secs+1
        sbc lk_hi,y
        bcs _exp
        sec
        rts
_exp    lda #0                  ; the time is up: a fresh start
        sta lk_idx,y
        sta lk_cnt,y
_no     clc
        rts

; lock_fail: a wrong password for the user of node cur
lock_fail:
        ldx cur
.if TESTCON == 0
        beq _r
.endif
        lda n_uidx,x
        beq _r
        jsr lk_find
        bcc _have
        lda #0                  ; a free slot, or the oldest one in turn
        jsr lk_find
        bcc _have
        ldy lk_next
        inc lk_next
        lda lk_next
        and #LK_SLOTS-1
        sta lk_next
        ldx cur
        lda n_uidx,x
        sta lk_idx,y
        lda #0
        sta lk_cnt,y
_have   ldx cur
        lda n_uidx,x
        sta lk_idx,y
        lda lk_cnt,y
        cmp #LK_FAILS
        bcs _r
        clc
        adc #1
        sta lk_cnt,y
        cmp #LK_FAILS
        bcc _r
        lda secs                ; the fifth: locked for ten minutes
        clc
        adc #<LK_SECS
        sta lk_lo,y
        lda secs+1
        adc #>LK_SECS
        sta lk_hi,y
_r      rts

; lock_clear: a good password
lock_clear:
        ldx cur
        lda n_uidx,x
        beq _r
        jsr lk_find
        bcs _r
        lda #0
        sta lk_idx,y
        sta lk_cnt,y
_r      rts

ev_call     .text "CALL", 0
ev_logon    .text "LOGON", 0
ev_badpw    .text "BAD PASSWORD", 0
ev_locked   .text "LOCKED OUT", 0
ev_idle     .text "IDLE LOG OFF", 0
ev_bye      .text "LOG OFF", 0
ev_new      .text "NEW USER", 0
ev_baduser  .text "UNKNOWN HANDLE", 0
ev_start    .text "BOARD START", 0
ev_drop     .text "LINK DROP", 0
ev_hup      .text "RELAY HANGUP", 0
llen        .fill 6, 0              ; characters typed so far, per node
m_back       .byte 8, 32, 8, 0
tmp_b       .byte 0
tmp_c       .byte 0
var         .byte 0         ; screen variant being loaded or shown (VAR_xxx)
got         .byte 0
bund_ok     .fill MOD_COUNT+1, 0   ; the module has a CACHED.ASC (1)
bm_t0       .word 0                ; menu_build: the start of the table
bm_bl       .byte 0                ; menu_build: the bundle (address, length)
bm_bh       .byte 0
bm_bnl      .byte 0
bm_bnh      .byte 0
bm_o        .word 0                ; where the next section goes
bm_t        .word 0                ; the next record of the command table
bm_hl       .byte 0
bm_name     .fill 10, 0
bm_pfx      .byte 0
bm_rl       .byte 0
bm_nl       .byte 0
bund_llo    .fill MOD_COUNT+1, 0   ; its length
bund_lhi    .fill MOD_COUNT+1, 0
mod         .byte 0
raw         .byte 0
t0          .byte 0
sf_n        .byte 0
sf_t        .byte 0
sf_found    .byte 0
sf_slo      .byte 0
sf_shi      .byte 0
sf_end      .word 0
last_load   .byte 0
max_load    .byte 0
busy_flag   .byte 0
stat_on     .byte 1         ; F1 turns the status screen on and off
stat_dirty  .byte 1         ; draw it again (the screen was cleared)
last_sig    .byte 0
wait_lo     .byte 0
sysop_auto  .byte 0         ; 1: F8 logs the console on as the sysop, 0: F7 asks for a name
local_on    .byte 0         ; 1 while the sysop is on the local console (node 0)
clk_last    .byte 0
clk_ok      .byte 0
clk_y       .byte 0
link_err    .byte 0
drop_cnt    .byte 0         ; relay links lost since start, and the last error code
drop_err    .byte 0
drop_why    .byte 0
link_why    .byte 0         ; the UCI status behind link_err ($FF: no answer in time)
clk_buf     .fill 24, 32
wait_hi     .byte 0
old_border  .byte 0
old_bg      .byte 0
old_ink     .byte 0
bstate      .fill 6, 0
dstate      .fill 6, 0
dl_lo       .fill 6, 0
dl_hi       .fill 6, 0
nterm       .fill 6, 0
ncols       .fill 6, 79

        .enc "pet"
st_text     .text "Down    ", "Ready   ", "Call    "
        .byte 0
s_banner    .text "Ultimate64 BBS v", 0
s_bver      .text BBSVER, 0
s_bbuild    .text " build ", 0
s_noreu     .text 13, "No REU of 1 MB or more: enable the", 13, "RAM expansion unit in the C64 settings.", 13, 0
s_nouci     .text "No Ultimate command interface", 13, 0
s_fail      .text "Mux open failed err $", 0
s_noclk     .text "Clock not available    ", 0
s_calls     .text "Calls ", 0
s_drops     .text " Link drops ", 0
s_disk      .text 13, "Disk read, jiffies: last ", 0
s_max       .text " max ", 0
s_setup     .text "Press C for setup", 13, 0
s_cmenu     .text 13, "F1=Status F3=Setup F5=Reload F7=Logon", 0
s_off       .text 13, 13, "Status screen off.  F1=Status", 13, "F3=Setup  F5=Reload  F7=Local logon", 13, "F8=Sysop logon", 0
s_busy      .text 13, "Callers online: no setup or reload", 0
s_wait      .text 13, "Callers online: reload waits", 0
s_reload    .text "Reloading systext...", 0
        .enc "none"
st_asc      .text "Down    ", "--      ", "Call    "
mod_names   .text "Logon", 0, 0, 0     ; the modules, 8 bytes each (node_where indexes them)
            .text "Main", 0, 0, 0, 0
            .text "Logoff", 0, 0
mod_short   .text "Logn", "Main", "Bye "      ; the status screen: 4 characters each
node_where  .fill 6, 0                  ; the module each node is in
scr_where   .byte 0, 0, 0, 1, 1, 1, 2, 1, 1, 1, 0, 0, 1, 2, 1, 0, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1   ; the module of each screen
            .cerror * - scr_where != SCR_COUNT, "scr_where needs one entry per screen"
logon_t     .fill 5 * 6, 0              ; HH:MM, zero terminated, per port
s_nolog     .null "--:--"
s_who0      .null "Local Sysop Port"
s_waiting   .null "Waiting for caller"
s_down      .null "Down"
m_online    .text "Callers online: no setup/reload", 0
m_wait      .text "Reload waits for last caller", 0
s_area      .text "Main Menu", 0
s_guest     .text "Guest", 0
s_sysop     .text "Sysop", 0
; detection prompts use capitals only: they read the same on ASCII and on
; Commodore terminals. ESC[6n shows as junk on a Commodore terminal, so the
; next line starts with a carriage return.
m_probe     .byte $1B
            .text "[6n", 0
m_bs        .byte 13, 10
            .text "PRESS BACKSPACE: ", 0
m_cols      .byte 13, 10
            .text "40 OR 80 COLUMNS (4/8)? ", 0
m_crlf      .byte 13, 10, 0
m_nofile    .text 13, "(SCREEN FILE MISSING)", 13, 0

; screen names without the extension, each ended by a zero, in the order of the screen numbers
; (the extension comes from the variant: see sfx)
scrname .macro
        .text \1, 0
.endm
mod_tab     .byte 0, 0, 0, 1, 1, 1, 2, 3, 1, 1, 1, 1, 1, 1, 1, 4, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1    ; module of each screen (4: LOGON, no bundle)
            .cerror * - mod_tab != SCR_COUNT, "mod_tab needs one entry per screen"
mod_first   .byte 0, 3, 6, 7               ; the first screen of each module
n_bundle    .text "CACHED.ASC"
scr_names
        #scrname "ANSI"
        #scrname "ASCII"
        #scrname "CGFX"
        #scrname "MAIN"
        #scrname "PROMPT"
        #scrname "UNKNOWN"
        #scrname "BYE"
        #scrname "STATUS"
        #scrname "HELP"
        #scrname "WHO"
        #scrname "LOGIN"
        #scrname "PASSWORD"
        #scrname "SURE"
        #scrname "YES"
        #scrname "NO"
        #scrname "LOGON"
        #scrname "OLM"
        #scrname "OLMMSG"
        #scrname "OLMSENT"
        #scrname "OLMNO"
        #scrname "OLMRX"
        #scrname "NEWUSER"
        #scrname "NEWPASS"
        #scrname "NEWAGAIN"
        #scrname "NEWDONE"
        #scrname "NEWTAKEN"
        #scrname "NEWMISS"
        #scrname "NEWSHORT"
        #scrname "NEWCLOSE"
        #scrname "NEWFULL"
        #scrname "BADLOGIN"
        #scrname "NEWNAME"
        #scrname "LOCKED"
        #scrname "IDLEWARN"
        #scrname "IDLEOUT"
        #scrname "BADUSER"
        #scrname "ULIST"
        #scrname "EAUSER"
        #scrname "EAMSG"
        #scrname "DENIED"
        #scrname "MMENU"
        #scrname "EANAME"
        #scrname "EALVL"
        #scrname "EADEL"
        #scrname "PWOLD"
        #scrname "PWNEW"
        #scrname "PWAGAIN"

; module folders (SYSTEXT/<module>), 9 bytes each: length, name, padded; in the order of mod_tab
scrdir  .macro
        .byte len(\1)
        .text \1
        .fill 8 - len(\1), 0
.endm
scr_dirs
        #scrdir "TERMTYPE"
        #scrdir "MAIN"
        #scrdir "LOGOFF"
        #scrdir "CONSOLE"
        #scrdir "LOGON"

; file name endings per variant, 8 bytes each: length, text, padded
; variant 0 is the plain ASCII source, the others are shown raw
VAR_ASC = 0
VAR_ANS = 1
VAR_SEQ = 2
VAR_S80 = 3
sfx     .byte 4
        .text ".ASC"
        .fill 3, 0
        .byte 4
        .text ".ANS"
        .fill 3, 0
        .byte 4
        .text ".P40"            ; (not .SEQ: the Ultimate's drive hides that extension)
        .fill 3, 0
        .byte 4
        .text ".P80"
        .fill 3, 0

        .include "mux.asm"
        .include "mci.asm"
        .include "screen.asm"
        .include "config.asm"
RDTIM = rdtim              ; the board has no KERNAL: kfree.asm keeps the clock
        .include "uci.asm"
        .include "reu.asm"
        .include "sha256vars.asm"
        .include "dos.asm"
        .include "log.asm"
        .include "users.asm"
        .include "register.asm"
        .include "kfree.asm"
CMD_VARS = $9E00            ; the parser's variables (512 free bytes)
CMD_MENU_TAB = $B600        ; the compiled menu table ($B600-$BBFF), then the global one ($BC00-$BFFF)
CMD_GLOB_TAB = $BC00
CMD_END = $C0
        .include "cmd.asm"
        .include "ovl.asm"
        .include "pfile.asm"
        .enc "none"

program_end:
        .cerror program_end > TR_BASE, "the program has grown into the screen buffers at TR_BASE"
