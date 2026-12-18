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
MOD_COUNT  = 12          ; 0 TERMTYPE, 1 MAIN, 2 LOGOFF, 3 CONSOLE, 4 NEWUSER, 5 GLOBAL, 6 LOGON (no bundle), 7 BOARDS, 8 UDBOARDS, 9 GFILES, 10 PFILES, 11 AREAED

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
; start clears them. MENU_BUF ($A860-$AFFF) lies below.
        .virtual $B000
omsg        .fill 6 * 48            ; the message being typed, per node
inbox       .fill 6 * 48            ; the waiting message, per node (the receiver)
lbuf        .fill 6 * 17            ; the line being typed, per node (like bi_handle)
rg_name     .fill 6 * 17            ; the name chosen so far at New, per node (like lbuf)
rg_pw       .fill 6 * 17            ; the first password typed at New or PW, per node, ASCII
        .endv
TEXTBUF_END = $B400

start:  jmp init              ; (the start-up code is in the init section: it runs once, then the screen buffer takes its place)
        .section init
init:   jsr bss_clear           ; the buffers that live outside the program image (bss.inc)
        ldx #0                  ; clear the text buffers ($B000-$B3FF)
        txa
_zb     sta $B000,x
        sta $B100,x
        sta $B200,x
        sta $B300,x
        inx
        bne _zb
        txa                     ; and the MCI variables: bi_gstr ($A500-$A85F), bi_gnum ($CF80)
_zg     sta $A500,x
        sta $A600,x
        sta $A700,x
        sta $A800,x
        inx
        bne _zg
        ldx #11
_zn     sta $CF80,x
        dex
        bpl _zn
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
        jsr uci_wait            ; no UCI (disabled on the host): nothing below can read a file, so ask before going on
        jsr scr_init
        jsr dos_init            ; where the board's folder is on the SD card
cfgl    jsr cfg_load            ; the machine file, then the profile's BBS.CFG
        php
        lda #0                  ; the system folder must be there before an overlay is asked for
        tay
        jsr dos_dir
        bcc _sd
        #print s_nosd
        ldx #0
_sp     lda dos_root,x          ; the folder that failed is the start of the line, in the same letters as the F3 summary
        beq _se
        cpx #40
        bcs _se
        sta cf_in,x
        cmp #'A'
        bcc _sq
        cmp #'Z'+1
        bcs _sl
        ora #$80
        bne _sq
_sl     cmp #'a'
        bcc _sq
        cmp #'z'+1
        bcs _sq
        and #$DF
_sq     jsr CHROUT
        inx
        bne _sp
_se     stx cf_n
        jsr sd_edit             ; changed: saved to the machine file as SYSDIR=; unchanged: the settings are read again
        beq _nsv
        ldx #0
_ch     cpx cf_n
        bcs _cs
        lda cf_in,x
        cmp dos_root,x
        bne _cs
        inx
        bne _ch
_cs     lda dos_root,x          ; (the same folder: the stored one ends where the typed one does)
        cpx cf_n
        bne _sv2
        cmp #0
        beq _nsv
_sv2    jsr sd_save
_nsv    plp
        jmp cfgl
_sd     plp
        bcc _ld
        lda #8                  ; first run: a basic machine file at once (no board yet), then the F3 summary
        sta ovl_op              ; (the board starts when one is defined: the settings are read again)
        lda #OVL_SETUP
        jsr ovl_call
        jsr ovl_chk
        lda cf_ex               ; the file is there but could not be read: not written over, read again
        beq _fr1
        #print s_cfgbad
        jmp cfgl
_fr1    jsr setup_ui
        jmp cfgl
_ld     lda cf_old              ; read from the old file (U64BBSCFG.SEQ): write the two new files now
        beq _applied
        lda #8
        ldx #OVL_SETUP
        jsr ov_x
_applied jsr log_init           ; the log (BOARD START) goes to the profile folder the settings named, so not before them
        jsr cfg_apply          ; relay host and port
        jsr banner
        jsr boot_log
        jmp go

; sd_edit: a line of up to 40 characters into cf_in (cf_n long): Z=1 when nothing was typed
sd_edit
_k      jsr GETIN
        beq _k
        sta cf_ch
        cmp #13
        beq _e
        cmp #$14                ; DEL
        bne _c
        lda cf_n
        beq _k
        dec cf_n
        lda #$14
        jsr CHROUT
        jmp _k
_c      cmp #$20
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
        cpx #40
        bcs _k
        sta cf_in,x
        inc cf_n
        lda cf_ch
        jsr CHROUT
        jmp _k
_e      lda #13
        jsr CHROUT
        lda cf_n
        rts

; sd_save: SYSDIR=<cf_in> added to the machine file (the other lines stay; the last SYSDIR wins)
sd_save jsr dos_dir_root
        bcs _x
        lda #0
        sta cf_o
        lda #DA_READ
        ldx #<n_cfg
        ldy #>n_cfg
        jsr dos_open
        bcs _nf
        lda #200
        ldx #0
        jsr dos_read
        ldx uci_resp_len
        stx cf_o
        beq _cl
        ldx #0
_c1     lda uci_resp,x
        sta cf_buf,x
        inx
        cpx cf_o
        bcc _c1
_cl     jsr dos_close
_nf     ldx cf_o
        beq _ap
        lda cf_buf-1,x
        cmp #10
        beq _ap
        lda #13
        sta cf_buf,x
        inx
        lda #10
        sta cf_buf,x
        inx
_ap     ldy #0
_k1     lda s_sysdir,y
        beq _k2
        sta cf_buf,x
        inx
        iny
        bne _k1
_k2     ldy #0
_k3     cpy cf_n
        bcs _k4
        lda cf_in,y
        sta cf_buf,x
        inx
        iny
        bne _k3
_k4     lda #13
        sta cf_buf,x
        inx
        lda #10
        sta cf_buf,x
        inx
        stx cf_o
        lda #DA_CREATE
        ldx #<n_cfg
        ldy #>n_cfg
        jsr dos_open
        bcs _x
        lda #<cf_buf
        sta dos_dp
        lda #>cf_buf
        sta dos_dp+1
        lda cf_o
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        jmp dos_close
_x      rts
        .enc "pet"
s_nosd  .text 13, $9F, "The system folder was not found.", 13, 13, "Enter the path to the system folder", 13, "and press ", $9C, "Enter", $9F, ".", 13, $9C, ": ", $05, 0
s_cfgbad .text 13, $1C, "Settings file not readable. Trying again.", 13, $9B, 0
        .enc "none"
s_sysdir .text "SYSDIR=", 0

; boot_log: what the start found (after the banner): the settings file, the system folder, the board's folder
boot_log
        lda #<s_bl1
        ldy #>s_bl1
        jsr bl_str
        lda #<n_cfgp
        ldy #>n_cfgp
        jsr bl_asc
        lda #<s_bl2
        ldy #>s_bl2
        jsr bl_str
        lda #<dos_root
        ldy #>dos_root
        jmp bl_asc
bl_str  sta ZP_STR
        sty ZP_STR+1
        ldy #0
_s      lda (ZP_STR),y
        beq _e
        jsr CHROUT
        iny
        bne _s
_e      rts
bl_asc  sta ZP_STR              ; an ASCII path, in the letters of the F3 summary
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _x2
        cmp #'A'
        bcc _p
        cmp #'Z'+1
        bcs _lo
        ora #$80
        bne _p
_lo     cmp #'a'
        bcc _p
        cmp #'z'+1
        bcs _p
        and #$DF
_p      jsr CHROUT
        iny
        bne _l
_x2     lda #13
        jmp CHROUT
        .enc "pet"
s_bl1   .text 13, $9F, "Host Settings:", $05, " ", 0
s_bl2   .text 13, $9F, "System Folder:", $05, " ", 0
        .enc "none"
n_cfgp  .text "/FLASH/CONFIG/U64BBS.CFG", 0
        .send
go:     jsr uci_wait            ; (setup comes back here after it restarts the link)
        lda #7                  ; a REU of 16 MB is required (SETUP.OVL op 7 sets reu_k)
        ldx #OVL_SETUP
        jsr ov_x
        bcs _nr
        lda reu_k
        cmp #REU_REQ_K
        bcs reu_ok
_nr     lda ovl_cur             ; $FF: SETUP.OVL itself failed to load (ovl_say has told which file is missing and where it looked):
        cmp #$FF                ; the REU was never checked, so it is not blamed
        beq _nrx
        #print s_noreu
        jsr keywait             ; no REU: the board does not quit (the boot ROM would only start it again, and again):
        jmp go                  ; it asks the sysop to enable the REU on the host and tries again on any key
_nrx    jmp failkey
uci_wait jsr uci_detect
        bcc _uw
        #print s_nouci
        jsr keywait
        jmp uci_wait
_uw     rts
failkey ; a file is missing: say so and try again on a key (quitting would only start the boot ROM again, and again)
        jsr keywait
        jmp go
keywait #print s_pk
_kf     jsr GETIN
        bne _kf
_kw     jsr GETIN
        beq _kw
        rts
reu_ok  jsr reu_header
        lda #1
        sta reu_ready
        jsr ld_start            ; (Loading, and a dot for every overlay and every step: ovl_try2, dot)
        jsr ovl_preload         ; the overlays into the REU now: a caller's command must never read a file for one
        bcc _ovok
        jmp failkey             ; (ovl_say has told which file is missing)
_ovok   jsr dot                 ; (the overlays are in)
        jsr boot_list           ; the boards list (MAINT op 4): the console's board sets the REU bank offset before anything is read
        jsr cnt_clr             ; (INIT.OVL counts what the board loads and has of its own, for the boot console)
        lda #3                  ; (3: the screens and the menus)
        sta ovl_op
        lda skip_load           ; coming back from setup with the same folder: the screens are still good
        bne _noscr
        jsr scr_reset
        lda #OVL_INIT           ; every screen is read now, before callers arrive, and the command files (INIT.OVL)
        jsr ovl_call
        jsr dot
_noscr  jsr pal_run             ; the palette of the board, also after setup (skip_load): what the core holds may be another board's
        lda con_bd              ; (the default board's color, for the host view)
        jsr cc_save
        lda #2                  ; (INIT: read the USERS file)
        jsr ini_dot
        lda skip_load
        bne _nopf
        lda #6                  ; (INIT: the PFiles)
        jsr ini_dot
_nopf   jsr ld_erase
        lda #9                  ; the boot console: the system's counts, then the board's folder and counts
        jsr rl_ov
        lda con_bd
        jsr bd_rep
        lda #0
        sta ovl_op
        sta skip_load
        jsr boot_boards         ; the other active boards: set up now, their caches kept in the REU
.if BOOTSECS > 0
        #print s_bpk            ; the boot text stays up for 5 seconds, counted down: Enter goes on, Space pauses (and resumes)
        lda #BOOTSECS
        sta bw_s
_bwt    lda #'0'                ; the seconds, two digits
        ldx bw_s
        cpx #10
        bcc _bw0
        lda #'1'
_bw0    jsr CHROUT
        lda bw_s
        cmp #10
        bcc _bw1
        sbc #10
_bw1    clc
        adc #'0'
        jsr CHROUT
        lda $A2
        clc
        adc #60
        sta bw_t
_bww    jsr GETIN
        cmp #13
        beq _bwd
        cmp #' '
        beq _bwp
        lda $A2
        cmp bw_t
        bne _bww
        dec bw_s
        beq _bwd
        lda #$9D                ; back over the two digits
        jsr CHROUT
        jsr CHROUT
        jmp _bwt
_bwp    #print s_bpz            ; paused: Space goes on counting, Enter starts the board now
_bwk    jsr GETIN
        cmp #13
        beq _bwd
        cmp #' '
        bne _bwk
        lda #7
        sta rub_n
        jsr rub                 ; (the word Paused is written over)
        lda $A2
        clc
        adc #60
        sta bw_t
        jmp _bww
_bwd
.endif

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
        beq _ks
        ldx #$FF                ; any key on the console stops the paging sound
        stx sd_ptr+1
        inx
        stx $D418
_ks     ldx local_on
        bne _lkey               ; a local session owns the keyboard
        ldx view_node
        beq _nv
        cmp #$FD                ; RUN/STOP + RESTORE quits (not from inside view_key: quit returns to BASIC)
        bne _vk
        jmp quit
_vk     jsr view_key            ; a caller is shown (F2 View): its keys, and the rest of the loop goes on
        jmp _nk
_nv     cmp #VK_F2              ; F2 = look at the first caller
        bne _nv2
        jsr view_next
        jmp _nk
_nv2
        cmp #$FD                ; RUN/STOP + RESTORE (RUN/STOP alone does not stop the board)
        beq quit
        cmp #$85                ; F1 = status screen on/off
        beq _f1
        cmp #$86                ; F3 = setup
        beq _f3
        cmp #$87                ; F5 = reload the systext screens
        beq _f5
_n4     cmp #$88                ; F7 = local logon (node 0), like any telnet user
        bne _n7
        lda con_host            ; (the host view has no board to log on to)
        bne _nf2
        jsr con_ctx
        lda #0
        sta sysop_auto
        jmp local_start
_n7     cmp #$8B                ; F6 = Avail / Away: is the sysop interested in chatting
        bne _n6
        lda sysop_away
        eor #1
        sta sysop_away
        sta stat_dirty
        jmp _nk
_n6     cmp #$8C                ; F8 = log on as the sysop, no questions
        bne _nf
        lda con_host
        bne _nf2
        jsr con_ctx
        lda #1
        ldx ur_n
        bne _s8
        lda #0                  ; nobody has registered: no sysop to log on, F8 takes the F7 path (he registers)
_s8     sta sysop_auto
        jmp local_start
_nf2    jmp _nk
_f1     jmp status_toggle
_f3     jmp setup
_f5     jmp reload
_nf     jmp _nk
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
_poll   lda xf_act               ; a file is on its way (ZSEND.OVL sets this every pass): an empty read costs the firmware's 40 ms wait, so only one pass in four reads
        beq _rd
        lda #0
        sta xf_act
        inc xf_ph
        lda xf_ph
        and #3
        bne _nodes
_rd     jsr mux_poll
        bcs lost
        lda mux_err
        bne lost
_nodes  ldx #0                  ; node 0 is the local console
_node   stx cur
        jsr node_ctx            ; (the board of the node's call)
        ldx cur                 ; (the load sets the flags: no compare)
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
_nh     jsr lc_off
        ldx cur
        lda #B_IDLE             ; no caller: forget this node's progress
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
_det    lda #2                  ; terminal detection: HELP.OVL op 2 (dt_entry)
        ldx #OVL_HELP
        jsr ov_run
        jmp _next
_key    ldx cur
        lda n_muf,x             ; muffled: a message or a mail note waits until MUF is off
        bne _kl
        lda olm_from,x          ; a message waits and nothing is being typed: show it now
        beq _kk
        lda llen,x
        bne _kk
        jsr olm_deliver
        jmp _next
_kk     lda n_newm,x            ; mail came in and nothing is being typed: say so now (MAIL.OVL, then the prompt again)
        beq _kl
        lda llen,x
        bne _kl
        lda #0
        sta n_newm,x
        lda #12
        ldx #OVL_MAIL
        jsr ov_run
        jmp _next
_kl     jsr line_key            ; B_KEY: a command line
        jmp _next
_line   jsr line_key
_next   ldx cur
        inx
        lda link_up
        beq _pass               ; the link is down: node 0 only
        cpx mux_nodes
        beq _node
        bcc _node
_pass   jsr pg_tick
        jsr cursor_sync
        jsr tick_secs
        jsr clock_tick
        lda view_node
        bne _noshow             ; a caller is shown: the status screen waits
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
; F1 during a local call: save the screen, show the status; F1 again puts the screen back (MAINT.OVL op 7)
ov_x:   sta ovl_op              ; A = the op, X = the overlay slot (the call sites' four instructions in three)
        txa
        jmp ovl_call
su_call: sta ovl_op              ; A = the op: SYSUI.OVL (the console and prompt services)
        lda #OVL_SYSUI
        jmp ovl_call
peek_toggle:
        lda #7
        jsr su_call
        jmp loop
pk_buf      .fill 11, 0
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

; mux_hello2: the hello into txbuf, A = its length (docs/mux-protocol.md, version 2): built by MAINT.OVL op 6 (all the active boards)
mux_hello2:
        lda #6
        ldx #OVL_BOARDRT
        jsr ov_x
        lda hl_len
        rts
hl_len  .byte 0

; ---------------------------------------------------------------------------
; The boards side by side (docs/profiles-plan.md): bctx is the board (its bd_tab index) whose caches are in the core now. A board's
; REU banks are 16 * its number higher (bk_off, reu_do); its core caches (the list below) are kept in REU bank 9 (the same shift) and
; swapped by ctx_go when the next node to be served belongs to another board.
; ctx_leave: A = the board to go to: the caches of the board in the core are stashed, the new one is current (its caches are not
; loaded: the start sets them up). A comes back.
ctx_leave:
        pha
        lda #RC_STASH
        jsr ctx_do
        pla
        sta bctx
        pha
        asl
        asl
        asl
        asl
        sta bk_off
        pla
        rts
; ctx_go: A = the board to serve: its caches are loaded
ctx_go  cmp bctx
        beq _r
        jsr ctx_leave
        lda #RC_FETCH
        jsr ctx_do
_r      rts
; ctx_do: A = RC_STASH or RC_FETCH for every range of ctx_tab (one after the other in bank 9)
ctx_do  sta ctx_c
        lda #0
        sta reu_off
        sta reu_off+1
        lda #9
        sta reu_bank
        ldx #0
_l      lda ctx_tab,x
        sta reu_c64
        lda ctx_tab+1,x
        sta reu_c64+1
        lda ctx_tab+2,x
        sta reu_len
        lda ctx_tab+3,x
        sta reu_len+1
        txa
        pha
        lda ctx_c
        jsr reu_do
        pla
        tax
        clc
        lda reu_off
        adc reu_len
        sta reu_off
        lda reu_off+1
        adc reu_len+1
        sta reu_off+1
        inx
        inx
        inx
        inx
        cpx #CTX_N*4
        bcc _l
        rts
; node_ctx: X = the node about to be served: the core is switched to its board (not while it has no call)
node_ctx:
        lda bd_na
        cmp #2                  ; (one board, or no list: the core is already on it)
        bcc _r
        lda node_state,x
        cmp #ND_CALL
        bne _r
        lda con_bd              ; (the local console: the board F4 chose)
        cpx #0
        beq _go
        lda node_board,x
        cmp bd_na
        bcc _ok
        lda #0                  ; (a board number the list does not have: the first)
_ok     tay
        lda bd_ai,y
_go     jsr ctx_go
        ldx cur
_r      rts
; con_ctx: the console's board is in the core (the status screen, F7 and F8 work on it)
con_ctx:
        lda bd_na
        beq _r
        lda con_bd
        jmp ctx_go
_r      rts
; con_next: F4: the console's board is the next active one (not during a local call)
con_next:                       ; the views: the host, then every board, then the host again
        lda #1
        sta stat_dirty
        lda con_host
        beq _in
        lda #0                  ; from the host view to the first board
        sta con_host
        tax
        beq _s
_in     lda bd_na               ; (no list: one board)
        bne _n1
        lda #1
_n1     sta bb_i
        ldx #0
_f      lda bd_ai,x
        cmp con_bd
        beq _g
        inx
        cpx bb_i
        bcc _f
        ldx #0
_g      inx
        cpx bb_i
        bcc _s
        lda #1                  ; after the last board: a blank screen (no text at all); the host view is next
        sta con_host
        lda #0
        sta stat_on
        lda #$93
        jmp CHROUT
_s      lda bd_ai,x
        sta con_bd
        jmp ctx_go
; boot_boards: the other active boards are set up one after the other (settings, users, screens, PFiles), then the console's board is
; in the core again
boot_boards:
        lda bd_na
        cmp #2
        bcc _r
        ldx #0
_l      stx bb_i
        lda bd_ai,x
        cmp bctx
        beq _n
        jsr ctx_leave
        sta bd_sel
        jsr ld_start
        lda #5                  ; (MAINT op 5: its folder and BBS.CFG)
        ldx #OVL_BOARDRT
        jsr ov_x
        jsr cnt_clr
        lda bd_sel
        jsr cc_save
        lda #2                  ; (INIT: the USERS file)
        jsr ini_dot
        lda #3                  ; (3: the screens and the menus)
        sta ovl_op
        jsr scr_reset
        lda #OVL_INIT
        jsr ovl_call
        jsr pal_run
        jsr dot
        lda #6                  ; (6: the PFiles)
        jsr ini_dot
        jsr ld_erase
        lda bd_sel
        jsr bd_rep
        lda #0
        sta ovl_op
_n      ldx bb_i
        inx
        cpx bd_na
        bcc _l
        lda con_bd
        jsr ctx_go
_r      rts
; the boards list at start: C=1 when there is none (one board, as always)
boot_list:
        lda #4
        ldx #OVL_BOARDRT
        jsr ov_x
        bcs _no
        lda bd_def
        sta con_bd
        sta bctx
        asl
        asl
        asl
        asl
        sta bk_off
        clc
        rts
_no     lda #0
        sta bd_na
        sta bctx
        sta con_bd
        sta bk_off
        sec
        rts
bd_rep  sta bd_sel              ; the boot console: the board's number and folder (MAINT op 8), then its counts (INIT op 10)
        lda #8
        ldx #OVL_BOARDRT
        jsr ov_x
        lda #10
        jmp rl_ov
cnt_clr lda #0                  ; the counts of the boot console (INIT.OVL fills them)
        sta c_scn
        sta c_pfs
        sta c_pfl
        sta ovr_scr
        sta ovr_men
        rts
bb_i    .byte 0
bd_cc   .fill 8, 0             ; the color characters of each board's BBS.CFG (the host view paints its callers with them)
cc_save asl a                   ; A = the board: the colors of the board in the core are kept
        tax
        lda cf_col
        sta bd_cc,x
        lda cf_col+1
        sta bd_cc+1,x
        rts
ld_n    .byte 0                 ; the dots of the Loading line
ld_start lda #0                 ; a Loading line: it is written over with spaces when the board's counts are told
        sta ld_n
        #print s_bov
        rts
ld_erase lda ld_n
        clc
        adc #9
        sta rub_n
rub     lda #$9D                ; rub_n characters are written over with spaces (the cursor ends where they began)
        jsr _er
        lda #' '
        jsr _er
        lda #$9D
_er     ldx rub_n
_e1     jsr CHROUT
        dex
        bne _e1
        rts
dot     lda #'.'                ; one more dot on the Loading line: a step of the start is done
        jsr CHROUT
        inc ld_n
        rts
ovr_scr .byte 0                 ; what a board has of its own, and what the system supplied (the boot console's counts)
ovr_men .byte 0
c_scn   .byte 0
c_pfl   .byte 0
c_pfs   .byte 0
ctx_c   .byte 0
bctx    .byte 0                 ; the board whose caches are in the core
con_host .byte 1                ; 1: the console shows the host view (F4: the host, then every board)
con_bd  .byte 0                 ; the board of the local console
CTX_N = 18               ; (ar_name was the 17th and was left out: 16 ranges were switched)
ctx_tab .word cf_name, 25
        .word cf_prof, 41
        .word cf_via, 18
        .word dos_prof, 64
        .word ur_n, 1
        .word ur_hdr, 64
        .word $B400, $0200      ; the PFile tables and scratch
        .word $B600, $0300      ; the compiled menus of MAIN and GLOBAL (the areas' tables are in the REU: CMD_P is a slot)
        .word pal_tab, 40       ; the colour roles g-z: ANSI, then PETSCII (a board's palette)
        .word bund_ok, 3 * (MOD_COUNT + 1) ; the module bundles' lengths: each board has its own (its MODULE.TXT files differ)
        .word CMD_VARS, $0100
        .word $CB00, $0100      ; the PFile state block
        .word sc_dlen, 96       ; the screen cache directory
        .word $FC00, $0060      ; the PFile service table
        .word sc_dname, $0200   ; the names of the cached screens
        .word ar_cnt, 33        ; the areas (ar_cnt, ar_tab, ar_par, ar_src): the lists of the PFiles and the menus of each board
        .word mt_more, 3        ; the nightly maintenance: more to delete, the day of the last run
        .word ar_name, 72       ; the area names (also each board's own: without them the name of the area an entry opens came from the board built last)



; link_try: connect to the relay. C=0: up (mux_nodes is what it allows). C=1: failed (link_err, link_why).
; link_test: F3's Test button (BOARDS.OVL): the hello is built by MAINT.OVL, which leaves the window: BOARDS.OVL is read back before we return to it
link_test:
        jsr link_try
        php
        bcs _s
        jsr mux_close
_s      lda #OVL_BOARDS
        jsr ovl_ensure
        plp
        rts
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
        lda dn_shown            ; the message is drawn once: not again at every retry (the screen would flash)
        bne _dr
        lda #1
        sta stat_dirty          ; draw the status screen again, with the message
_dr     rts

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
dn_shown    .byte 0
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
        ldy #4                  ; v106 = the board's HH:MM (the console); the prompts replace it with the caller's own time (SYSUI.OVL op 15 at Main, op 12 in an area:
_tm     lda clk_buf+15,y        ; an overlay call here would replace the overlay that called start_screen). bi_gstr + 6 * 32
        sta bi_gstr+192,y
        dey
        bpl _tm
        lda #1
        sta clk_ok
        lda clk_buf+19          ; a new minute: the nightly maintenance looks at the clock (MAINT.OVL)
        cmp mt_min
        beq _r
        ldx ovl_nodisk          ; (not before the overlays are read at start-up)
        beq _r
        sta mt_min
        lda bd_na
        cmp #2
        bcc mt_run              ; (one board: the core is on it)
        lda bctx                ; several boards: every board has its logs and its MAINT.CFG, and its state (mt_more, mt_day: in ctx_tab)
        pha
        lda #0
        sta mt_bi
_mb     ldx mt_bi
        lda bd_ai,x
        jsr ctx_go
        jsr mt_run
        inc mt_bi
        lda mt_bi
        cmp bd_na
        bcc _mb
        pla
        jmp ctx_go
_bad    lda #0
        sta clk_ok
_r      rts
mt_run  lda #1
        sta ovl_op
        lda #OVL_MAINT
        jsr ovl_call            ; (nothing is said when it is missing: it is in the REU or not at all)
        lda ovl_op
        cmp #12                 ; MAINT left 12: the nightly work began, the FidoNet packets come in too
        bne _z
        lda #1
        sta ovl_op
        lda #OVL_FTNIN
        jsr ft_go
_z      lda #0
        sta ovl_op
        rts
mt_bi   .byte 0
mt_min  .byte 0
mt_more .byte 0                 ; (per board: ctx_tab) 1: old logs are still being deleted (a few at a time)
mt_day  .byte 0, 0              ; the day of the month of the last run
; MAINT: the sysop runs the maintenance now (MAINT.OVL, op 2 leaves a line in v108)
mt_cmd  lda #OVL_MAINT
        .byte $2C
ft_cmd  lda #OVL_FTNIN
        pha
        lda #2
        sta ovl_op
        pla
        jsr ft_go
        bcc _ok
        jsr ovl_unavail
_ok     lda #0
        sta ovl_op
        jmp ea_show_msg
; ft_go: A = an overlay, run with ovl_op; FTNIN.OVL leaves 20 for each message: FTNW.OVL writes it, then FTNIN goes on (21)
ft_go   jsr ovl_call
        bcs _x
        lda ovl_op
        cmp #20
        bne _ok
        lda #OVL_FTNW
        jsr ovl_call
        lda #21
        sta ovl_op
        lda #OVL_FTNIN
        bne ft_go
_ok     clc
_x      rts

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
;   2. the section [NAME] of the module's MODULE.TXT, read once at start-up into the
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

; set_bundle: A = module (0 TERMTYPE, 1 MAIN, 2 LOGOFF, 3 CONSOLE, 4 NEWUSER, 5 GLOBAL) -> sc_name = MODULE.TXT and the folder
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

; bund_off: where the bundle of each module starts in REU bank RB_SCREENS (a bundle is at most TR_LEN bytes)
; the slot of each module (the page it starts at, and the most it may hold: pages): the big ones are MAIN and GLOBAL, one screen buffer (TR_LEN) each
bund_off    .byte $00, $30, $08, $10, $18, $54, $78, $78, $98, $AC, $C0, $D4
        .cerror * - bund_off != MOD_COUNT, "bund_off needs one entry per module"
bund_max    .byte $08, $24, $08, $08, $18, $24, $00, $20, $14, $14, $14, $14
        .cerror * - bund_max != MOD_COUNT, "bund_max needs one entry per module"
; bund_cap: X = module, A = the high byte of the length of its bundle -> A = the high byte to keep (at most bund_max); C=1 when it was cut (the low byte is 0 then)
bund_cap cmp bund_max,x
        bcc _k
        lda #0
        sta bund_llo,x
        lda bund_max,x
        sec
        rts
_k      clc
        rts
; bund_lo: X = module: the board's own MODULE.TXT (lo_len, reu_len) is cut to the slot of the module
bund_lo  lda lo_len+1
        cmp bund_max,x
        bcc _r
        lda bund_max,x
        sta lo_len+1
        sta reu_len+1
        lda #0
        sta lo_len
        sta reu_len
_r      rts
lo_len   .word 0               ; the length of the board's own MODULE.TXT of the module being read (MENU.OVL preload)
; bund_reu: X = module -> the REU transfer for its bundle (the buffer TR_BASE <-> bank RB_SCREENS)
bund_reu:
        lda #<TR_BASE
        sta reu_c64
        lda #>TR_BASE
        sta reu_c64+1
        lda #0
        sta reu_off
        lda bund_off,x          ; (a bundle is at most TR_LEN bytes: module n starts at n * TR_LEN)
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
sf_nextline:                    ; (Y runs through the page, ZP_PTR is the page's start: 14 cycles a byte; only the last page of the bundle checks the end)
        ldy ZP_PTR
        lda #0
        sta ZP_PTR
_pg     lda ZP_PTR+1
        cmp sf_end+1
        bcc _f
        bne _e                  ; (already beyond the end: stay)
_s      cpy sf_end
        bcs _e
        lda (ZP_PTR),y
        iny
        cmp #$0A
        bne _s
_e      sty ZP_PTR
        rts
_f      lda (ZP_PTR),y
        iny
        beq _w
        cmp #$0A
        bne _f
        beq _e
_w      inc ZP_PTR+1
        cmp #$0A
        beq _e
        bne _pg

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
BAN_DIG = 1 + (BUILD > 9) + (BUILD > 99) + (BUILD > 999)
BAN_PAD = (40 - 23 - len(BBSVER) - BAN_DIG) / 2         ; the banner line is centred
        ldx #BAN_PAD
_sp     lda #' '
        jsr CHROUT
        dex
        bne _sp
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
        lda bd_ai               ; the start (go) serves the first active board as the core's: its caches must be in the core when
        jsr ctx_go              ; the screens are not read again (skip_load), not the console's or the last served board's
        jsr all_down
        jsr mux_close
        jsr dir_sum
        sta sum_old
        jsr setup_ui            ; F3: the summary of the boards
        jsr cfg_apply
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
        lda #8                  ; what the start prints goes below the frame, not over its last line
        sta st_goto
        lda #0
        sta st_gcol
        jsr cur_goto
        jmp go
_busy   lda #1
        sta busy_flag
        jmp loop

; ovl_chk: an overlay that could not be loaded (ovl_say has told which and why): wait for a key, so a missing or old file
; does not loop at full speed
ovl_chk lda ovl_cur
        cmp #$FF
        bne _oc
        jsr keywait
_oc     rts

; setup_ui: the F3 summary of the boards and what it opens (a board's editor, the relay screen); also the first run
setup_ui:
        lda #0
        sta bd_loaded
        sta bd_dirty
_bl     lda #0                  ; (ovl_op back: 2 done, 3 a board's editor, 4 the host's relay screen, 5 a new board)
        ldx #OVL_BOARDS
        jsr ov_x
        jsr ovl_chk
        lda ovl_op
        cmp #3
        bcc _ux
        sec
        sbc #3
        sta ovl_op
_be     lda #OVL_BEDIT
        jsr ovl_call
        jsr ovl_chk
        lda ovl_op
        cmp #9                  ; 9: the editor's Networks row (NETS.OVL, then the editor again)
        bne _bl
        lda #OVL_NETS
        jsr ovl_call
        jsr ovl_chk
        jmp _be                 ; (the editor sets ovl_op back to 0 when it starts)
_ux     rts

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
        ldx #0                  ; the board's folder too: another board has other screens
_p      clc
        adc cf_prof,x
        eor #$5A
        inx
        cpx #41
        bcc _p
        eor cf_nolocal          ; (a change of LOCAL Y/N/P reads the screens again too)
        rts
sum_old     .byte 0
skip_load   .byte 0

; F5 on the console: read every systext screen again, but only when nobody is online (a running screen points into the cache that is being
; rebuilt). The logic is SYSUI.OVL op 13 (2026-12-12; it was ~430 bytes of core): a step at a time, because INIT and MAINT run in the same window and
; cannot be called from inside an overlay: the overlay sets rl_rq and returns, and this driver does it: 0 done, 1 the overlays are read again
; (ovl_reset, ovl_preload), 2 the palette, 3 + n INIT op n.
reload: lda #0
        sta rl_st
_rd     lda #13
        jsr su_call
        ldx rl_rq
        beq _end
        dex
        bne _r2
        jsr ovl_reset
        jsr ovl_preload
        jmp _rd
_r2     dex
        bne _r3
        jsr pal_run
        jmp _rd
_r3     dex
        txa
        jsr rl_ov
        jmp _rd
_end    lda #0
        sta ovl_op
        jmp loop
rl_ov   sta ovl_op
        lda #OVL_INIT
        jmp ovl_call
ini_dot jsr rl_ov               ; an INIT op, then the boot console's dot
        jmp dot
pal_run lda #11                 ; MAINT.OVL op 11: the board's palette (the sections PALETTE and PALETTEP) into pal_tab
        sta ovl_op
        lda #OVL_MAINT
        jmp ovl_call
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
        jsr lc_off              ; (a caller who was logged on has left: LASTC.OVL op 2)
        ldx cur
        jsr pg_clear
        ldx cur
        lda #0
        sta n_ean,x
        sta n_ea,x
        sta n_ask,x
        sta n_area,x
        sta n_fold,x
        sta n_level,x
        sta n_uidx,x
        sta n_wel,x
        sta n_in,x
        sta sw_go,x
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
        sta bi_acct_hi,x        ; (A is still 0)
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
_h      jsr lb_base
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
        sta n_in                ; (his name may be shown: the status screen said "Logging on")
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
_nz     lda ur_rec+UR_LEVEL     ; (the console sysop: user #1, at the keyboard)
        sta n_level
        jsr copy_handle
        jsr ur_touch
        jmp to_welcome          ; (F8 too: the WELCOME screen, then the main menu)

set_deadline:
        lda JIFFY
        clc
        adc #DET_JIFFIES
        sta dl_lo,x
        lda JIFFY-1
        adc #0
        sta dl_hi,x
        rts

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
_nap0   lda #15                 ; the Main prompt: {v106} is the caller's own time (SYSUI.OVL op 15)
        jsr su_call
_np1    lda which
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
_plain        jsr try_bundle          ; [NAME] in the module's MODULE.TXT (in the REU)
        bcc _ran
_dyn    lda #VAR_ASC            ; NAME.ASC (from the REU cache, or read from the disk once), run to the end now
        jsr ov_get
        bcs scr_missing
_ran    lda #1
        ldx cur
        sta sw_ok,x             ; this screen can be put aside while it waits for a key (sw_suspend)
        jsr begin_screen
        jsr run_sync
        ldx cur
        lda #0
        sta sw_ok,x
        rts

; begin_screen: start the screen at ms_lo/ms_hi/ms_len for node cur; its next state is want
begin_screen:
        ldx cur
        lda nterm,x             ; found by the detection at the start of the call
        jsr mci_term_set
        ldx cur
        lda resume_f
        beq _new
        pha
        lda #0
        sta resume_f            ; (only this screen: a PFile that the screen runs has screens of its own)
        lda sw_lo,x             ; a screen that waited for a key goes on: only where it was changes
        sta numtmp
        lda sw_hi,x
        sta numtmp+1
        jsr mci_reattach
        pla
        cmp #2
        bne _rr
        ldx cur                 ; after a PFile: the PFile's own screens reset the interpreter: the screen runs again
        lda #ST_RUN
        sta mc_state,x
        jmp _rr
_new    jsr mci_start
_rr     ldx cur
        lda ncols,x             ; 40 or 80 columns, as the caller said
        sta mc_width,x
        lda raw                 ; an override (.ANS/.P40/.P80) goes out untouched
        beq _nr
        lda mc_flags,x
        ora #64
        sta mc_flags,x
        lda #0                  ; (used up: a message said later is no override, raw would be stale)
        sta raw
_nr     lda mc_flags,x          ; {*n f}: n is ORed into the flags of the file it shows
        ora mc_shfl
        sta mc_flags,x
        lda fromb               ; a section of a MODULE.TXT: \ and { } are commands in it (mci.asm, flag 128)
        bne _tf
        lda ms_lo               ; any other screen file that starts with \+ opts in to the same text form
        sta ZP_MP
        lda ms_hi
        sta ZP_MP+1
        ldy #0
        lda (ZP_MP),y
        cmp #$5C
        bne _nf
        iny
        lda (ZP_MP),y
        cmp #'+'
        bne _nf
_tf     lda #0
        sta fromb
        ldx cur
        lda mc_flags,x
        ora #128
        sta mc_flags,x
_nf     lda want
        sta bstate,x
        rts

; run_sync: run the screen to its end at once. A screen read on demand has no
; buffer of its own to keep, so where it would wait for a key it just ends. A W (wait n seconds) is
; waited out here: the board stands still for those seconds, every node (keep W short in such screens).
run_sync:
_s      ldx cur
        jsr mci_run
        ldx cur
        jsr mci_send
        jsr sync_keys           ; every 16th pass: Space aborts the text, Ctrl-S pauses it
        ldx cur
        lda mc_state,x
        cmp #ST_RUN
        beq _s
        cmp #ST_WAIT
        beq _s
; sync_tail: X = node, A = its state, after a pass that stopped the text (not running, not waiting): run_sync and run_screen
sync_tail:
        cmp #ST_DONE
        beq _d
        cmp #ST_PF
        beq _p
        cmp #ST_FILE
        beq _fl
        cmp #ST_KEY
        beq _k
        cmp #ST_YN
        bne _f
_k      lda sw_ok,x
        bne sw_suspend          ; a screen of a module: wait for the key, then go on
        beq _f
_p      lda sw_ok,x
        bne sw_runpf            ; {#0 NAME}: run the PFile, then go on
        beq _f
_fl     lda sw_ok,x
        bne sw_runfile          ; {*n f}: show the file, then go on
_f      lda #ST_DONE            ; any other (a PFile's text): ends where it would wait
        sta mc_state,x
_d      lda #0
        sta sw_ok,x             ; the screen is over: it cannot be put aside any more
        rts

; sync_keys: while run_sync streams the text the main loop does not run, so the relay is read here (mux_poll: one read) every
; 4th pass. Space ends the screen (and the keys typed behind it are dropped), Ctrl-S holds the text until a key comes (at most
; SY_HOLD reads: the board stands still meanwhile, so it must not wait for ever), then it goes on. Not for the local console.
sync_keys:
        inc sy_cnt
        lda sy_cnt
        and #15
        bne _r
        jsr mux_poll
        ldx cur
        lda ring_head,x         ; the keys waiting are read, and put back unless one is Space or Ctrl-S
        sta sy_t
        lda #0
        sta sy_h                ; (1 once a key other than CR and LF is seen)
_f      jsr node_getc
        bcs _put
        cmp #$13
        beq _s
        cmp #' '
        bne _o
        lda sy_h                ; a Space aborts only if nothing typed comes before it (typed-ahead text, a paste, has spaces in it)
        beq sync_abort
        bne _f
_o      cmp #$0A
        beq _f
        cmp #$0D
        beq _f
        sta sy_h
        bne _f
_put    lda sy_t
        sta ring_head,x
_r      rts
_s      lda #0                  ; Ctrl-S (the keys before it are gone): wait for a key
        sta sy_hold
        lda #SY_HOLD
        sta sy_hold+1
_hold   jsr mux_poll
        ldx cur
        lda node_state,x
        cmp #ND_CALL
        bne sync_abort          ; (the call ended while it was held)
        jsr node_getc
        bcc _r
        inc sy_hold
        bne _hold
        dec sy_hold+1
        bne _hold
        rts
sync_abort                      ; X = the node: the screen ends, the keys waiting go, and for an ANSI caller the reset ESC [ 0 m is sent
        lda #ST_DONE            ; (no overlay is called here: the screen may be run by an overlay, SETUP.OVL op 3, which would be overwritten)
        sta mc_state,x
        lda ring_tail,x
        sta ring_head,x
        lda mc_term,x
        lsr                     ; (TERM_ANSI = 1: only it leaves the bit)
        bcc _x
        lda #<sy_rs
        ldy #>sy_rs
        jmp node_puts
_x      rts
sy_rs   .byte 27, '[', 'm', 0

; sw_suspend: the screen of node cur waits for a key (G or ?). The text buffer is shared, so nothing is kept in it:
; the board notes where the screen was (offset from its start), which screen it was and what follows it. When a
; key arrives (swait_key) the same screen is read again and goes on from there; the registers and the state of the
; interpreter (colours, flags, the key variable) are the node's own and stay.
sw_suspend:
        lda mc_ptr_lo,x
        sec
        sbc mc_base_lo,x
        sta sw_lo,x
        lda mc_ptr_hi,x
        sbc mc_base_hi,x
        sta sw_hi,x
        lda which
        sta sw_which,x
        lda want
        sta sw_want,x
        lda #B_SWAIT
        sta bstate,x
                                ; the MCI string variables v100-v126 are one block for all nodes: this node's are put aside (REU bank 120, 864 bytes
                                ; at node * 1 KB; sw_st follows) and come back before its screen goes on (swait_key); X is kept
; sw_st / sw_fe: stash / fetch the MCI string variables (bi_gstr, $A500-$A85F) of node cur; a table loads reu_c64 .. reu_len (7 bytes)
sw_st   lda #RC_STASH
        .byte $2C
sw_fe   lda #RC_FETCH
        pha
        ldy #6
_l      lda sw_t,y
        sta reu_c64,y
        dey
        bpl _l
        lda cur
        asl a
        asl a
        sta reu_off+1
        pla
        jmp reu_do
sw_t    .word bi_gstr, 0
        .byte 120
        .word $0360

; sw_runpf: the screen of node cur has a {#0 NAME}: put it aside (it goes on where it was) and start the PFile whose name
; is in lit. When the PFile leaves (pf_run) or if there is none, swait_key goes on with the screen.
sw_runpf:
        lda #ST_RUN
        sta mc_state,x          ; after the PFile the screen runs on
        jsr sw_suspend
        lda mc_runk             ; {#1 NAME}: a command, not a PFile (GRID.OVL op 5 chains to its overlay)
        beq _pf
        lda #5
        ldx #OVL_GRID
        jsr ov_run
        ldx cur
        jmp sw_nopf
_pf
        lda #<lit
        ldy #>lit
        jsr pf_find             ; C=1: no such PFile
        ldx cur
        bcs _no
        lda #1                  ; 1: the PFile runs, 2: go on
        sta sw_go,x
        lda #<lit
        sta cmd_opp
        lda #>lit
        sta cmd_opp+1
        lda #0
        sta cmd_arg
        jmp pf_start
_no
sw_nopf lda #2
        sta sw_go,x
        rts

; sw_runfile: the screen of node cur has a {*n f}: put it aside, show the file (SETUP.OVL, op 3), go on with the screen
sw_runfile:
        lda #ST_RUN
        sta mc_state,x
        jsr sw_suspend
        lda #3
        sta ovl_op
        lda #OVL_STATUS
        jsr ovl_call            ; (the overlay clears ovl_op)
        ldx cur
        jmp sw_nopf

; swait_key: node cur is in B_SWAIT. When a key has arrived (or the PFile it started is done), read the screen again
; and go on (the interpreter takes the key)
swait_key:
        ldx cur
        lda sw_go,x
        cmp #2
        beq _go
        lda ring_head,x
        cmp ring_tail,x
        beq _r
_go     lda sw_go,x             ; 2: after a PFile
        cmp #2
        lda #1
        bcc _rf
        lda #2
_rf     sta resume_f
        jsr sw_fe               ; (this node's string variables back)
        lda #0
        sta sw_go,x
        lda sw_want,x
        pha
        lda sw_which,x
        tay
        pla
        tax
        tya
        jsr start_screen
        lda #0
        sta resume_f
_r      rts

; try_over: A = variant (VAR_ANS/SEQ/S80). C=0: the override exists and was read
; (raw = 1, ms_ set). Found or missing, the answer is kept (ov_get): a file added later shows after F5 on the console.
try_over:
        jsr ov_get
        bcs _no
        lda #1
        sta raw
        clc
        rts
_no     sec
        rts

; The override and .ASC screens are kept in the REU (bank RB_OVR): a table of 8 byte entries, one for each
; screen and variant (screen * 4 + variant, 384 entries = $0C00 bytes), then the files one after the other.
; Entry: +0 state (0 not asked yet, 1 no such file, 2 kept), +1/+2 length, +3/+4 place in the bank.
RB_OVR  = 11
OV_DATA = $0C00                 ; the first file goes here (room for 384 entries)

; ov_get: A = variant (VAR_*), which = the screen. C=0: ms_ is the file (in the transient buffer); C=1: none
ov_get:
        sta var
        lda #0
        sta ov_ea+1
        lda which               ; screen * 4 + variant: 16 bit (the screens past 63 did share the entries of the first ones)
        asl a
        rol ov_ea+1
        asl a
        rol ov_ea+1
        ora var
        sta ov_ea
        ldx #3
_m      asl ov_ea               ; * 8
        rol ov_ea+1
        dex
        bne _m
        lda #RC_FETCH
        jsr ov_xfer
        lda ov_ent
        cmp #1
        beq _no
        cmp #2
        beq _hit
        lda which               ; first time: the disk
        jsr load_name
        lda JIFFY
        sta t0
        jsr scr_dyn
        php
        jsr note_time
        plp
        bcs _miss
        lda ov_top              ; keep it, if it fits in the bank
        clc
        adc ms_len_lo
        tax
        lda ov_top+1
        adc ms_len_hi
        bcs _ok                 ; (full: it is read again every time)
        sta ov_new+1
        stx ov_new
        lda ms_len_lo
        sta ov_ent+1
        lda ms_len_hi
        sta ov_ent+2
        lda ov_top
        sta ov_ent+3
        sta reu_off
        lda ov_top+1
        sta ov_ent+4
        sta reu_off+1
        lda ms_lo
        sta reu_c64
        lda ms_hi
        sta reu_c64+1
        lda ms_len_lo
        sta reu_len
        lda ms_len_hi
        sta reu_len+1
        lda #RB_OVR
        sta reu_bank
        lda #RC_STASH
        jsr reu_do
        lda ov_new
        sta ov_top
        lda ov_new+1
        sta ov_top+1
        lda #2
        sta ov_ent
        lda #RC_STASH
        jsr ov_xfer
_ok     clc
        rts
_miss   lda #1
        sta ov_ent
        lda #RC_STASH
        jsr ov_xfer
_no     sec
        rts
_hit    lda ov_ent+1
        sta reu_len
        sta ms_len_lo
        lda ov_ent+2
        sta reu_len+1
        sta ms_len_hi
        lda ov_ent+3
        sta reu_off
        lda ov_ent+4
        sta reu_off+1
        lda #<TR_BASE
        sta reu_c64
        sta ms_lo
        lda #>TR_BASE
        sta reu_c64+1
        sta ms_hi
        lda #RB_OVR
        sta reu_bank
        lda #0
        sta sc_loaded           ; (no disk read: note_time ignores it)
        lda #RC_FETCH
        jsr reu_do
        clc
        rts

; ov_xfer: A = RC_STASH / RC_FETCH: the 8 byte entry at ov_ea <-> ov_ent
ov_xfer:
        pha
        lda #<ov_ent
        sta reu_c64
        lda #>ov_ent
        sta reu_c64+1
        lda ov_ea
        sta reu_off
        lda ov_ea+1
        sta reu_off+1
        lda #RB_OVR
        sta reu_bank
        lda #8
        sta reu_len
        lda #0
        sta reu_len+1
        pla
        jmp reu_do

; scr_reset: the screens are read again (F5 on the console, start-up): the file cache of the REU starts empty too
scr_reset:
        jsr scr_init
ov_clear:
        ldx #7
        lda #0
_z      sta ov_ent,x
        dex
        bpl _z
        sta ov_ea
        sta ov_ea+1
        sta ov_top
        lda #>OV_DATA
        sta ov_top+1
_e      lda #RC_STASH           ; zero every entry
        jsr ov_xfer
        lda ov_ea
        clc
        adc #8
        sta ov_ea
        bcc _e
        inc ov_ea+1
        lda ov_ea+1
        cmp #>OV_DATA
        bne _e
        rts

ov_ent  .fill 8, 0
ov_ea   .word 0
ov_top  .word 0
ov_new  .word 0

; try_bundle: C=0: the screen is a section of its module's MODULE.TXT, kept in the REU: the
; bundle is fetched into the transient buffer and the section found there (ms_ set). The
; screen then runs to its end at once (run_sync) before anything else uses the buffer.
try_bundle:
        jsr tb_find
        bcs _x
        lda #1
        sta fromb               ; (begin_screen takes it)
        clc
_x      rts
; cmd_mset: cmd_menu = the command table of the area of the node being served (0 = the main menu)
cmd_mset:
        ldx cur
        lda n_area,x
        jsr ar_get
        lda ZP_CT
        sta cmd_menu
        lda ZP_CT+1
        sta cmd_menu+1
        rts
; ar_get: A = an area number -> ZP_CT = its command table, C=1 when it has none. The main menu's table (area 0) is in RAM for good; the tables of the
; areas are in the REU (bank TAB_BANK, 8 pages for each area, 64 for each board; ar_tab holds a table's length) and are fetched into CMD_P: one slot, so
; what points into it is good only for the pass that fetched it.
ar_get: pha
        asl a
        tax
        lda ar_tab,x
        sta ZP_CT
        lda ar_tab+1,x
        sta ZP_CT+1
        ora ZP_CT
        beq _no                 ; (none)
        pla
        beq _ok                 ; (area 0: ar_tab is the address)
        pha
        lda ZP_CT
        sta reu_len
        lda ZP_CT+1
        sta reu_len+1
        lda #<CMD_P
        sta reu_c64
        sta ZP_CT
        lda #>CMD_P
        sta reu_c64+1
        sta ZP_CT+1
        lda #0
        sta reu_off
        pla
        asl a
        asl a
        asl a
        sta reu_off+1
        lda bk_off
        asl a
        asl a
        ora reu_off+1
        sta reu_off+1
        lda #TAB_BANK
        sta reu_bank
        lda #RC_FETCH
        jsr reu_do
_ok     clc
        rts
_no     pla
        sec
        rts
tb_find:
        jsr tb_fetch
        bcs _x2
        lda which
        cmp #SCR_MAINMENU
        beq _mb
        cmp #SCR_HELP
        beq _mb
        cmp #SCR_HELPC
        bne _nm
_mb     jsr cmd_mset            ; (the table of this caller's area: cmd_menu is global, another caller's command changes it while this one waits at the question)
        jmp menu_build          ; the command lists are made for the caller's level
_nm     lda which
        jsr base_name
        jmp sect_find
_x2     rts
; tb_fetch: the bundle of the module of screen "which" into the transient buffer (ms_ set). C=1: it has none
tb_fetch:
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
        clc
        rts
_no     sec
        rts

; menu_build: the command list for SCR_MAINMENU (the main menu table, sections ZM<name>) or SCR_HELP
; (the global table, ZH<name>): made by mb_run in INIT.OVL (ovl_init.asm): the bundle is in the transient buffer
; (ms_), the text is put together at MENU_BUF and ms_ points to it. C=0; C=1 when the overlay is missing.
AL_H = MENU_BUF               ; the areas list's strings (MODULE.TXT sections ALH, AL1, AL2, ALD, AL3), put here by MENU.OVL op 22
AL_1 = MENU_BUF + 48
AL_2 = MENU_BUF + 96
AL_D = MENU_BUF + 144
AL_3 = MENU_BUF + 192
AL_W = MENU_BUF + 288         ; the section ALW: the column headings the message list adds (From, Date) before the end of the heading bar
AL_N = MENU_BUF + 240         ; the section ALN: the note when an area has no entries
MENU_BUF = $A860                ; ($A500-$A85F: the MCI string variables, bi_gstr)
menu_build:
        lda #3
        sta ovl_op
        lda #OVL_MENU           ; (MENU.OVL: the menu or help list)
        jsr ovl_call
        php
        lda #0
        sta ovl_op
        plp
        rts

scr_missing:
        ldx cur
        lda want
        cmp #B_BANR             ; a missing logon banner is skipped too
        bne _nb
        jmp begin_login
_nb     cmp #B_RDS              ; a missing WELCOME is skipped too
        bne _nw
        lda n_wel,x
        beq _nw
        sta scr_mm              ; (2: the MAIN screen is missing, GRID.OVL clears the screen before the grid)
        jmp welcome_next
_nw     lda want
        cmp #B_DMSGA            ; a missing detection message is simply skipped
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
        jsr sync_keys           ; (Space aborts the text, Ctrl-S pauses it)
        ldx cur
        lda mc_state,x
        cmp #ST_DONE
        bne _r
        lda #0
        sta sw_ok,x             ; the screen is over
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
        cmp #B_MAIN             ; a command has finished: the prompt (the MAIN screen is for coming back from a PFile or an area)
        beq _toprompt
        cmp #B_UNK
        beq _toprompt
        cmp #B_PROMPT
        beq _tokey
        jmp finish_bye          ; B_BYE
_toprompt:
        ldx cur
        lda n_ulk,x             ; the user list page was shown: wait for < > Q
        beq _tpn
        lda #0
        sta n_ulk,x
        sta llen,x
        lda #B_ULK
        sta bstate,x
        rts
_tpn    lda n_muf,x
        bne _tp
        lda n_newm,x
        beq _tp
        lda #0
        sta n_newm,x
        lda #12                 ; new mail came in: a note first (MAIL.OVL), then the prompt
        ldx #OVL_MAIL
        jmp ov_run
_tp     lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen
_tokey  lda #B_KEY
        sta bstate,x
        lda #0
        sta llen,x
_r      rts
_tores  ldx cur                 ; a failure was shown: the logon again; after three: the feedback offer, then goodbye
        lda tries,x
        cmp #3
        bcc _tolog
        cmp #4
        beq _fbk
        bcs _tobye              ; (5: locked or idle: goodbye)
        inc tries,x
        lda #SCR_FBHINT         ; 3: the reminder, then this runs again with 4
        ldx #B_RES
        jmp start_screen
_fbk    lda #'F'                ; MAIL.OVL: "Want to leave feedback?" (it ends with the goodbye: not logged on)
        jmp ml_start
_tords  jmp welcome_next        ; the new user's registration screen, or the WELCOME screen, was shown
_tolog  lda #SCR_LOGIN           ; the banner was shown: ask for the user name
        ldx #B_LOGS
        jmp start_screen
_toyes  ldx cur
        lda n_ask,x             ; "Yes" was shown: to the global commands, or goodbye
        beq _tobye
        cmp #3                  ; the second question: the ways to talk to other callers
        beq _tohc
        lda #3
        sta n_ask,x
        lda #SCR_HELP
        ldx #B_SURES
        jmp start_screen
_tohc   lda #0
        sta n_ask,x
        lda #SCR_HELPC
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
        cmp #B_EAN
        beq _keep
        cmp #B_EAL
        bne _setst
_keep   sta bstate,x            ; the new handle or level starts with the old one in the line (USERS.OVL put it there): he edits it
        rts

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
        jmp mux_ready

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

; sure_key: "Are you sure?" answered with one key: Y logs off, N goes back to the prompt (the questions of ? and help default to Yes: Enter)
sure_key:
        jsr node_getc
        bcs _sr
        cmp #$0A                ; line feed, NUL from telnet: not an answer
        beq _sr
        cmp #0
        beq _sr
        ldx cur
        ldy n_ask,x
        cpy #5                  ; 5 and 6: the questions of K in a file base (XFER.OVL op 36 / 37)
        bcc _n5
        sta cmd_arg
        tya
        adc #30
        ldx #OVL_XFER
        jmp ov_run
_n5     cpy #4                  ; 4: "Delete the files too?" of the area editor: the key goes to AREAED.OVL
        bne _n4
        sta cmd_arg
        jmp ae_key
_n4     cmp #$0D                ; Enter: Yes for the two questions of "?" and help (n_ask 1 and 3: odd), No for the others
        bne _ky
        tya
        lsr a
        bcs _yes
        lda #$0D
_ky     and #$5F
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
        jsr pf_tick             ; a PFile asked to be called back (api_after): the keys wait, then it runs
        bcc _nt
        rts
_nt     ldx cur
        lda bstate,x
        cmp #B_CC               ; in the conference: lines others sent wait while nothing is being typed
        bne _nocc
        lda cc_len,x
        beq _nocc
        lda llen,x
        bne _nocc
        lda #3
        bne cc_op
_nocc   lda bstate,x
        cmp #B_SWAIT
        beq swait_key
        cmp #B_XFER             ; a file is on its way: ZSEND.OVL every pass
        beq xf_run
        cmp #B_XRCV             ; a file is coming in: ZRECV.OVL every pass
        beq xr_run
        cmp #B_SURE
        beq sure_key
        cmp #B_OLMR
        beq olmr_key
        cmp #B_ULK
        beq ul_key
        jsr node_getc
        bcs _r
        pha                     ; a PFile that asked for single keys gets every byte
        ldx cur
        lda bstate,x
        cmp #B_PFK
        bne _nk
        pla
        jmp pf_key
_nk     cmp #B_ED               ; the line editor takes every key
        bne _ne
        pla
        jmp ed_key
_ne     pla
        ldx cur
        ldy esc_st,x            ; a cursor key (ESC [ A, ESC O A) is not typed text: its bytes are dropped
        bne _xs
        cmp #$1B
        bne _n0
        lda bstate,x            ; Esc at a question of the area editor cancels it (the line is the Esc itself; AREAED.OVL ae_inp says Cancelled.)
        cmp #B_AEI
        bne _ei
        jsr om_base
        tax
        lda #$1B
        sta omsg,x
        ldx cur
        lda #1
        sta llen,x
        jmp ae_in
_ei     inc esc_st,x
        rts
_xs     cpy #2
        bcs _xin
        cmp #'['
        beq _xb
        cmp #'O'
        bne _xfin
_xb     inc esc_st,x
        rts
_xin    cmp #$40
        bcc _r
_xfin   lda #0
        sta esc_st,x
        rts
_n0     cmp #$0D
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
        bne _ch
        lda #$20                ; a shifted space ($A0: PETSCII with Shift held, or a non-breaking space) is a space
_ch     ldx cur
        ldy nterm,x             ; a PETSCII terminal sends a shifted letter as $61-$7A (SyncTERM): the same capital as $C1-$DA
        cpy #TERM_PET
        bne _c0
        cmp #$61
        bcc _c0
        cmp #$7B
        bcs _c0
        adc #$60
_c0     sta lc
        lda llen,x
        bne _nc
        lda bstate,x            ; the first letter of a user name is shown as a capital
        cmp #B_LUSER
        beq _cap
        cmp #B_RNAME
        beq _cap
        cmp #B_RFROM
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
        ldy #lg_n - 1           ; the lines typed like an online message (lg_st): up to 47 characters in omsg
_lt     cmp lg_st,y
        beq _om
        dey
        bpl _lt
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
        cpy #B_RA               ; (the security answers are the highest states: stars)
        bcs _star
        cpy #B_PF               ; a PFile line shows as typed
        bcs _e
        cpy #B_PWO              ; (PW and EA passwords are the highest states below B_PF)
        bcs _star
        cpy #B_RPAS2
        bne _e
_star   lda #'*'                ; a password shows as stars
_e      jsr node_putc
lk_more = *
        ldx cur                 ; more waiting (a paste): take the next key now, not on the next pass of the main loop
        lda ring_head,x
        cmp ring_tail,x
        beq _r
        jmp line_key
_om     lda #46                 ; the online message: up to 47 characters in omsg (the compare below stops at limit + 1)
        ldy bstate,x
        cpy #B_RQ
        bne _nq
        lda #26                 ; the security question: 27 characters, what fits left of the answer on the EU screen
        bne _lm
_nq     cpy #B_EUB
        bne _lm
        ldy n_ea,x              ; (EU/EA: the field being edited; 2 is the banner, 26 characters)
        cpy #2
        bne _lm
        lda #25
_lm     cmp llen,x
        bcc _r
        cpy #B_AEI              ; the area editor's name questions: n_mask = $80 + the longest line: A-Z and 0-9 only, shown and kept as capitals
        bne _nm
        lda n_mask,x
        beq _nm
        and #$0F
        cmp llen,x
        beq _r
        lda lc
        jsr to_ascii
        cmp #'a'
        bcc _k
        cmp #'z'+1
        bcs _k
        and #$DF
_k      cmp #'0'
        bcc _r
        cmp #'9'+1
        bcc _kc
        cmp #'A'
        bcc _r
        cmp #'Z'+1
        bcs _r
        ldy nterm,x             ; (a PETSCII terminal shows the capitals as $C1-$DA)
        cpy #TERM_PET
        bne _kc
        adc #$80
_kc     sta lc
_nm     ldx cur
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
_enter  ldx cur                 ; the typed line ends here, for every state but the ones that end it themselves:
        lda bstate,x            ; the logon (user name, password), a PFile, the conference and the page reason
        cmp #B_LUSER
        beq _ecr
        cmp #B_LPASS
        beq _ecr
        cmp #B_PF
        beq _ecr
        cmp #B_CC
        beq _ecr
        cmp #B_PGR
        beq _ecr
        jsr dc_nl               ; (so a screen can start with ^Yn1 whatever was typed: one blank line)
_ecr    ldx cur
        lda bstate,x
        cmp #B_OLMM
        bne _eb
        jmp olm_send
_eb     cmp #B_PGR
        bne _eb2
        jmp pg_enter
_eb2    cmp #B_CC
        bne _eb3
        jmp cc_enter
_eb3    cmp #B_EUB
        bne _eb4
        jmp eu_enter
_eb4    cmp #B_AEI
        bne _eb6
        jmp ae_in
_eb6    cmp #B_HLP              ; a help topic typed (HELP.OVL)
        bne _eb5
        lda #1
        ldx #OVL_HELP
        jmp ov_run
_eb5    cmp #B_RQ               ; the security question typed (omsg)
        bne _enl
        lda llen,x              ; (kept to 27 characters, as it is typed)
        cmp #28
        bcc _qk
        lda #27
        sta llen,x
_qk     lda #OP_QSET
        jmp reg_ovl
_enl    jsr lb_base
        ldx cur
        clc
        adc llen,x
        tax
        lda #0
        sta lbuf,x              ; end of the line
        ldx cur
        lda bstate,x
        ldy #1                  ; the handle (op 1) and the password (op 2) are LOGON.OVL's
        cmp #B_LUSER
        beq _lo
        iny
        cmp #B_LPASS
        bne _nlo
_lo     sty ovl_op
        lda #OVL_LOGON
        jmp ovl_call
_nlo    ldy #rg_n - 1           ; the states whose line goes to REG.OVL (a table: rg_st state, rg_op what it does)
_rt     cmp rg_st,y
        beq _rh
        dey
        bpl _rt
        bmi _n3
_rh     lda rg_op,y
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
_n7
        cmp #B_EAP
        bne _n11
        jmp ea_setpw
_n11    cmp #B_RFROM
        bne _n13
        jmp from_enter
_n13    cmp #B_RREAL
        bne _n12
        jmp real_enter
_n12    cmp #B_PF
        bne _dcm
        lda #PF_INPUT
        jmp pf_event
_dcm    jmp do_command
logon_accept = *
_accept jsr lock_clear
        lda #<ev_logon
        ldy #>ev_logon
        jsr log_event
        jsr note_logon
        lda #OP_REAL            ; v2 = his real name from his profile
        ldx #OVL_REG
        jsr ov_x
        ldx cur
        lda #1
        sta n_in,x              ; the password was right: his name may be shown now (status screen, WHO, the view)
        lda #0
        sta n_area,x            ; a new call starts at the main menu, not where the last caller left
        jsr lc_on
        jmp to_welcome

; to_welcome: the WELCOME screen (LOGON/WELCOME.*, skipped if there is none), then the main menu.
; Shown after a logon and after a registration.
to_welcome:
        ldx cur
        lda #1
        sta n_wel,x
        lda #SCR_WELCOME
        ldx #B_RDS
        jmp start_screen
; welcome_next: a B_RDS screen has ended (or WELCOME was missing). A new user's registration screen is followed by
; his logon and the WELCOME screen; WELCOME is followed by the main menu.
welcome_next:
        ldx cur
        lda n_wel,x
        bne _wn
        lda #3                  ; a new user's registration screen was shown: "Where are you from?" next
        sta n_wel,x
        lda #SCR_NEWFROM
        ldx #B_RDS
        jmp start_screen
_wn     cmp #4
        bne _w3
        ; (the banner of New was shown: the handle; n_wel goes back to 0 when the account is made, in REG.OVL)
        lda #SCR_NEWUSER
        ldx #B_RNS
        jmp start_screen
_w3     cmp #3
        bne _w5
        lda #B_RFROM            ; "Where are you from" was shown: the caller types it
        bne _ws
_w5     cmp #5
        bne _w2
        lda #B_RREAL            ; "Your real name" was shown: the caller types it
_ws     sta bstate,x
        lda #0
        sta llen,x
        rts
_w2     lsr a                   ; 2: the MAIN screen was shown: the prompt; 1: WELCOME was shown (the greeting)
        bcc _pr
        lda #1                  ; NEWS.OVL op 1: the unread news is announced, then VOTE.OVL op 11 offers a new topic to vote on, then the MAIN screen (main_top)
        ldx #OVL_NEWS
        jmp ov_run
_pr     lda #0
        sta n_wel,x
        sta n_newm,x
        sta n_muf,x             ; (every call starts unmuffled)
        sta n_hide,x            ; (and visible)
        sta n_ulp,x             ; (and UL starts at page 1)
        lda #1                  ; the command grid (GRID.OVL), then the new mail notice (MAIL.OVL op 13) and the prompt
        ldx #OVL_GRID
        jmp ov_run

; real_enter: the name typed by a new user (his username, first and last name): REG.OVL checks it and keeps it in the pending page
real_enter:
        lda #OP_REGUN
        sta ovl_op
        lda #OVL_REG
        jmp ovl_call
; rn_ptr: ZP_STR = the real name of a new user (rg_pw of this node); rn_show: and it is copied to v111 (the review)
rn_ptr:
        jsr lb_base
        clc
        adc #<rg_pw
        sta ZP_STR
        lda #>rg_pw
        adc #0
        sta ZP_STR+1
        rts
; from_enter: the real name typed by a new user (it may be empty): the REG overlay writes his profile file, then
; the registration goes on: he is logged on now
from_enter:
        lda #OP_REGFROM
        sta ovl_op
        lda #OVL_REG
        jmp ovl_call            ; (REG.OVL shows the review of the registration, and ends in from_done)
from_done:
        ldx cur
        lda #0
        sta n_wel,x
        jsr note_logon          ; the new user is logged on now
        ldx cur
        lda #1
        sta n_in,x              ; (registered: his name may be shown)
        lda #0
        sta n_area,x
        jsr lc_on
        jmp to_welcome

; lc_on: a caller is logged on (n_in is set): LASTC.OVL op 1 adds him to the last callers. lc_off: he has left (the log off, or the relay
; ended the call): op 2 gives his call its minutes. Only a caller whose password was accepted counts (n_in).
lc_on   lda #1
        ldx #OVL_LASTC
        jmp ov_run
lc_off  ldx cur
        lda n_in,x
        beq _r
        lda #0
        sta n_in,x
        lda #2
        ldx #OVL_LASTC
        jmp ov_run
_r      rts

; --- EU: the caller edits his profile (LOCAL/PROFILE/NNN.TXT; the REG overlay reads and writes it) ---
; Two fields for now, asked one after the other: 1 where he is from (16 characters), 2 his banner (47). Enter keeps what
; is there, a minus clears it. n_ea (the account an EA edits) is the field number here.
eu_start:
        ldx cur
        lda n_uidx,x
        beq _no                 ; (the console has no account)
        sta n_eup,x             ; (his own profile: the table of EA with the items of an ordinary caller, n_eum)
        lda #1
        sta n_eum,x
        jmp ea_back
_no     lda #SCR_UNK
        ldx #B_UNK
        jmp start_screen
; eu_enter: the value typed (B_EUB, in omsg): the overlay changes the line; then the next field, or done
eu_enter:
        ldx cur
        lda bstate,x
        cmp #B_EUB
        bne _sv
        lda n_ea,x              ; (the field: 2 is the banner, kept to 26 characters under the name)
        cmp #2
        bne _bz
        lda llen,x
        cmp #27
        bcc _bz
        lda #26
        sta llen,x
_bz     jsr om_base             ; (the banner ends with a zero, as a message does)
        clc
        adc llen,x
        tax
        lda #0
        sta omsg,x
_sv     lda #OP_EUSAVE
        sta ovl_op
        lda #OVL_REG
        jsr ovl_call            ; (without the overlay nothing is kept)
        ldx cur                 ; (then the table again)
; ea_back: the table of the account n_eup again (an item was saved, or EU starts)
ea_back:
        lda #0
        sta n_eaf,x
        lda n_eup,x
        sta n_ea,x
        sta ea_num
        lda #7                  ; (the table's own lines again: the overlay fills v108-v111 for ea_num)
        ldx #OVL_USERS
        jsr ov_x
        bcs _bx
        lda ea_res
        bne _bx
        jmp ea_table
_bx     jmp ea_show_msg
; main_top: the caller is at the main menu (after his logon, or back from a command or an area): the MAIN screen
; (MAIN.ANS, .P40, .P80, .ASC or [MAIN] of the MAIN module; skipped when there is none), then the prompt.
main_top:
        ldx cur
        lda #2
        sta n_wel,x             ; (shared with WELCOME: 1 = WELCOME was shown, 2 = MAIN)
        lda #SCR_MAIN
        ldx #B_RDS
        jmp start_screen

; ck_feed: the zero ended text at ZP_CS goes into the node's input ring, then a CR
ck_feed ldy #0
        lda (ZP_CS),y
        beq _cf
        ldx cur
        jsr ring_putc
        inc ZP_CS
        bne ck_feed
        inc ZP_CS + 1
        bne ck_feed
_cf     lda #13
        ldx cur
        jmp ring_putc

; do_command: the command line in lbuf, run through the command tables (cmd.asm): the menu's own
; commands (SYSTEXT/MENU/MAIN.MEN) and the global ones (GLOBAL.MEN), or the built-in list.
; A stacked line (SB;L;1): the first command runs and the rest of the line goes back into the node's input ring as typed-ahead text with a CR, so the
; prompt that follows reads it as the next line (the same as typing the commands one after the other; an unknown or denied one drops its own rest).
do_command:
        ldx cur
        lda llen,x
        bne _t
        lda #4                  ; Enter on an empty line: GRID.OVL op 4 (the grid again when EP says Always, then the prompt)
        ldx #OVL_GRID
        jmp ov_run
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
        jsr cmd_mset
        ldx cur
        lda n_level,x           ; commands that need more than the caller's level do not exist for him
        sta cmd_access
        lda #<cmd_line
        ldy #>cmd_line
        jsr cmd_start
        jsr cmd_step
        cmp #0
        bne _no                 ; unknown (2) or not cleared (3)
        lda cmd_alen            ; an area typed with a number (B1): the number is the next command, as in B;1
        beq _ns
        lda cmd_act
        cmp #CA_AREA
        bne _ns
        lda #<cmd_arg
        sta ZP_CS
        lda #>cmd_arg
        sta ZP_CS + 1
        jsr ck_feed
_ns     jsr cmd_ld_sp           ; ZP_CS = what is left of the line
        ldy #0
        lda (ZP_CS),y
        beq _nr
        jsr ck_feed
_nr     lda cmd_act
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
_unk    lda #2                  ; unknown: GRID.OVL op 2 (a number of the numbered main menu runs that command, else the unknown screen)
        ldx #OVL_GRID
        jmp ov_run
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
        beq _hlp
        cmp #'U'                ; UNDERCON: the stub areas
        bne _unk
        lda #SCR_UC
        ldx #B_MAIN
        jmp start_screen
_hlp    ldx cur
        lda #3
        sta n_ask,x             ; the global commands, then "the ways to talk to other callers?"
        lda #SCR_HELP
        ldx #B_SURES
        jmp start_screen
_who    jsr fill_who            ; the who list, then the prompt
        lda #SCR_WHO
        ldx #B_MAIN
        jmp start_screen
_ent    jsr opp_first           ; the operand names the entry point: OLM or UL

        cmp #'B'
        bne _nbs
        lda #1                  ; BASE R / N / T: a message base command: the list view of MSGS.OVL does it (ms_req)
        sta ms_req
        jmp area_show
_nbs    cmp #'U'
        beq _ul
        cmp #'E'
        beq _ea
        cmp #'M'
        beq _mm
        cmp #'I'
        beq eu_start            ; EU (entry INFO): the caller edits his profile
        cmp #'S'
        bne _nsq
        lda #3                  ; SHOWGRID (the unlisted command GRID): GRID.OVL op 3 (the grid at the main menu, in an area the screen is cleared and its art and entries shown again)
        ldx #OVL_GRID
        jmp ov_run
_nsq    cmp #'T'
        beq tk_start            ; TALK: page the sysop (TALK.OVL)
        cmp #'X'
        beq ed_start            ; XED: the line editor (ED.OVL)
        cmp #'A'
        beq ae_start            ; AREAED: A, AL, AT, K, ML, X on the list of the area (AREAED.OVL)
        cmp #'C'
        beq cc_start            ; CONF: the conference (CC.OVL)
        cmp #'W'
        beq ml_start            ; WRITEMAIL, FEEDBACK, READMAIL (MAIL.OVL)
        cmp #'F'
        beq ml_start
        cmp #'R'
        beq ml_start
        cmp #'N'
        beq mt_cmd              ; NIGHT: the maintenance now (MAINT.OVL)
        cmp #'Q'
        bne _nq
        jmp mu_cmd              ; QUIET (MUF): muffle online messages and mail notices
_nq     cmp #'H'
        beq hi_cmd              ; HIDE: WHO shows this caller as waiting
        cmp #'D'
        beq dl_start            ; DL n: download item n of a file base (MSGS4.OVL op 32 finds the file, then ZSEND.OVL sends it)
        cmp #'G'
        beq ft_cmd              ; GETFTN: the FidoNet importer now (FTNIN.OVL)
        cmp #'P'
        beq pr_cmd              ; PFREL (REL n in the P-Files area): the PFile n is loaded again, or unloaded when its file is gone (pfile.asm)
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
        lda #SCR_MAINMENU
        ldx #B_SURES
        jmp start_screen
_ul     lda #0                  ; UL [page]: the overlay fills the list, the screen shows it
        ldx #OVL_USERS
        jsr ov_x
        bcs _ulx
        ldx cur
        lda #1
        sta n_ulk,x             ; after the page: < > Q
        lda #SCR_ULIST
        ldx #B_MAIN
        jmp start_screen
_ulx    jsr ovl_unavail         ; the overlay could not be loaded: one line, then the prompt
        jmp ea_show_msg
_ea     lda cmd_alen
        bne _eg
        ldx cur                 ; EA alone: ask for the handle or number (the line goes to ea_choose: no account chosen yet)
        lda #0
        sta n_ea,x
        sta n_eum,x
        lda #B_EAC
        sta n_ean,x
        lda #SCR_EAWHO
        ldx #B_EAS
        jmp start_screen
_eg     lda #2                  ; EA n: the overlay checks the account and names it
        ldx #OVL_USERS
        jsr ov_x
        bcs _ulx
        lda ea_res
        bne ea_show_msg
        ldx cur
        lda ea_num
        sta n_ea,x
        lda #0
        sta n_eum,x             ; (EA: all the items)
        sta ea_note
ea_table:                       ; the table of fields, then "Field:"
        lda #0                  ; (its profile lines: the REG overlay fills v112-v115; none without it)
        sta bi_gstr + 12 * 32
        sta bi_gstr + 13 * 32
        sta bi_gstr + 14 * 32
        sta bi_gstr + 15 * 32
        sta bi_gstr + 16 * 32
        lda #OP_EAPROF
        ldx #OVL_REG
        jsr ov_x
        ldx cur
        lda #B_EAC
        sta n_ean,x
        lda n_eum,x
        beq _ea
        ldx #3                  ; EU: v120 and v121 are the numbers "1) " and "2) " of the two read only rows (blank without colour)
_nn     lda s_eun,x
        sta bi_gstr + 20 * 32,x
        lda s_eun + 4,x
        sta bi_gstr + 21 * 32,x
        dex
        bpl _nn
        ldx cur
        lda nterm,x
        bne _nk                 ; (ASCII: nothing tells a grey row from the others)
        lda #' '
        ldx #1
_nb     sta bi_gstr + 20 * 32,x
        sta bi_gstr + 21 * 32,x
        dex
        bpl _nb
_nk     ldy #SCR_EUTAB80        ; EU: the caller's own items
        lda #SCR_EUTAB
        bne _w
_ea     ldx cur
        lda n_ea,x              ; account 1, the sysop's: the level is shown in grey (EAOWN), whoever edits it
        cmp #1
        beq _own
        ldy #SCR_EAUS80
        lda #SCR_EAUSER
        bne _w
_own    ldy #SCR_EAOWN80
        lda #SCR_EAOWN
_w      ldx cur
        pha
        lda mc_width,x
        cmp #60
        pla                     ; (pla keeps the carry)
        bcc _40                 ; (a line of 40 columns: one item to a line)
        tya
_40     ldx #B_EAS
        jmp start_screen
ae_key  lda #9                  ; the key that answers "Delete the files too?" (cmd_arg)
        .byte $2C
ae_in   lda #1                  ; B_AEI: a line typed at a prompt of the area editor
        .byte $2C
ae_start lda #0                 ; the command itself (ovl_op 0)
        ldx #OVL_AREAED
        jsr ov_run              ; (a missing overlay leaves its message in v108: ea_res)
        lda pf_rl               ; (the list was written: the lists are read again; not while a question waits: its answer ends the command)
        beq _aer
        lda ea_res
        cmp #2
        beq _aer
        ldx cur
        lda n_area,x
        sta pf_from
        jsr pf_rebuild
_aer    lda ea_res              ; 0: the overlay set the state itself, 2: it asks (screen AEQ), else its answer is in v108
        beq _aeb
        cmp #2
        bcc ea_show_msg
        ldx #B_AEI
        cmp #3                  ; 3: a question answered with one key (the state "Are you sure?")
        bcc _aeq
        ldx #B_SURES
_aeq    lda #SCR_AEQ
        jmp start_screen
_aeb    rts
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


; put_ae: AY = the name (zero ended) of a section of the AREAED module (system/areaed/MODULE.TXT) -> its text (31 characters at most; % is the number
; in ae_n) is in v108, ea_res = 1. A missing section puts its name there (the build check scripts/chkmsg.py keeps that from shipping).
put_ae:
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
_c      lda (ZP_STR),y
        beq _e
        sta sc_name,y
        iny
        bne _c
_e      sty sc_nlen
        lda which
        pha
        lda #SCR_MAE
        sta which
        jsr tb_fetch
        bcs _f
        jsr sect_find
        bcs _f
        lda ms_lo
        sta ZP_STR
        lda ms_hi
        sta ZP_STR+1
        ldx #0                  ; Y = the text, X = v108
        ldy #0
_l      cpy ms_len_lo
        bcs _x
        lda (ZP_STR),y
        iny
        cmp #'%'
        bne _s
        sty pa_x
        lda ae_n
        ldy #'0'
_t      cmp #10
        bcc _u
        sbc #10
        iny
        bne _t
_u      pha
        cpy #'0'
        beq _o
        tya
        sta bi_gstr + 8 * 32,x
        inx
_o      pla
        clc
        adc #'0'
        ldy pa_x
_s      sta bi_gstr + 8 * 32,x
        inx
        cpx #31
        bcc _l
        bcs _x
_f      ldx #0
_g      lda sc_name,x
        sta bi_gstr + 8 * 32,x
        inx
        cpx sc_nlen
        bcc _g
_x      lda #0
        sta bi_gstr + 8 * 32,x
        lda #1
        sta ea_res
        pla
        sta which
        rts
ae_n    .byte 0                 ; the number a % in a message of the area editor says
pa_x    .byte 0

; --- PW: the caller changes his own password; EA 3: the sysop sets one ---
pw_start:
        ldx cur
        lda #B_PWO
        sta n_ean,x
        lda #SCR_PWOLD
        ldx #B_EAS
        jmp start_screen

lg_st   .byte B_OLMM, B_EUB, B_PGR, B_CC, B_RQ, B_AEI, B_HLP, B_RREAL     ; (the lines of up to 47 characters)
lg_n = * - lg_st

; the typing states whose line goes to REG.OVL, and the op of each (a new one costs two bytes here)
rg_st   .byte B_RNAME, B_RPASS, B_RPAS2, B_PWO, B_PWN, B_PWA, B_RA, B_FQ
rg_op   .byte OP_REGNAME, OP_REGPASS, OP_REGAGAIN, OP_PWOLD, OP_PWNEW, OP_PWAGAIN, OP_ASET, OP_FANS
rg_n = * - rg_op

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

; ea_note: 32 bytes at $C4DF, see bss.inc  the message shown above "Field:" (kept while the overlay makes the table again)
n_ean       .fill 6, 0          ; the typing state that follows the screen being shown (EA)
n_ea        .fill 6, 0          ; the account being edited, per node
n_eup       .fill 6, 0          ; the account whose profile EU or EA edits (n_ea is then the field)
n_eaf       .fill 6, 0          ; 1: the profile field is edited from EA or EU
n_eum       .fill 6, 0          ; 1: the table is the caller's own (EU): no level, password or delete
n_mask      .fill 6, 0          ; the input mask of a node's line in B_AEI (see line_key): 0 none, $80 + n = A-Z 0-9 only, n characters at most
n_ask       .fill 6, 0          ; the y/N question of a node: 0 "Are you sure?" (log off), 1 "see the global commands?"

n_area      .fill 6, 0              ; the area each node is in: 0 = the main menu
ar_cnt      .byte 1                 ; areas (the INIT overlay fills the tables)
ar_tab      .fill 16, 0             ; the command table of each area (area 0 = MAIN.MEN)
; ar_name: 72 bytes at $FF60, see bss.inc  its name, 9 bytes each
ar_par      .fill 8, 0              ; the area it was opened from
ar_src      .fill 8, 0              ; the area whose NAME.MEN holds its commands (its own, or its parent's); 0 none
it_nm       = $FBF0             ; the name of the entry picked (16 bytes; $FBC0-$FBEF is dos_prof)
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

; ar_dir: A = an area (1 or more) -> the folder of its files in sc_dir/sc_dlen2: <its name>, and <its name>/<the folder or base the node is in>.
; Every folder and base is a child of its area's folder, flat there (a name is used once in an area): PFILES/GAMES, GFILES/ANSIANIM, BOARDS/GENERAL.
ar_dir: jsr ar_nptr
        ldx #0
        jsr ar_cp               ; the area's name
        ldy cur
        lda n_fold,y
        beq _d
        lda #'/'
        sta sc_dir,x
        inx
        stx al_n
        jsr ar_fn               ; ZP_STR = the folder's name
        ldx al_n
        jsr ar_cp
_d      stx sc_dlen2
        rts

; ar_cp: (ZP_STR) is copied to sc_dir from X on, zero ended; X = the end
ar_cp   ldy #0
_c      lda (ZP_STR),y
        sta sc_dir,x
        beq _r
        inx
        iny
        bne _c
_r      rts

; ar_meta: sc_dir = <place>/_BBS: the structure of an area or a folder (its list INDEX.LST, its commands INDEX.MEN, its art ENTRY.*), see docs/meta-layout-plan.md
ar_meta ldx sc_dlen2
        ldy #0
_m      lda s_meta,y
        sta sc_dir,x
        beq _d
        inx
        iny
        bne _m
_d      stx sc_dlen2
        rts
s_meta  .null "/_BBS"
s_entry .null "ENTRY"

; ar_cont: append the name of a place's content folder to the zero ended path at (ZP_STR) + Y: Y = its end, the path stays zero ended. Today it is "/FILES"; this
; one routine and its text are all the overlays know of it (docs/meta-layout-plan.md: the content moves to the place's own folder, the structure to _BBS).
ar_cont ldx #0
_ac     lda s_cont,x
        sta (ZP_STR),y
        beq _ar
        inx
        iny
        bne _ac
_ar     rts
s_cont  .null ""                ; (the content is in the place itself: step 5 of the plan, 2026-12-12)

; ar_fn: node cur is in a folder: ZP_STR = the folder's name (rg_name + cur * 17: free after the registration), else it is left as it is.
; A folder is a list inside the area (its files are in DATA/<FOLDER>, the programs of its PFiles in the folder of the area).
ar_fn   ldx cur
        lda n_fold,x
        beq _r
        txa
        asl a
        asl a
        asl a
        asl a
        adc cur
        adc #<rg_name
        sta ZP_STR
        lda #>rg_name
        adc #0
        sta ZP_STR+1
_r      rts
n_fold      .fill 6, 0              ; 1: the node is in a folder of its area (the name is in rg_name, the title in bi_name)

; ar_ct: ZP_CT = the command table of the area of this node (C=1: none)
ar_ct:  ldx cur
        lda n_area,x
        jmp ar_get

; the text goes to ($F7)
area_start:
        lda cmd_opp
        ldy cmd_opp+1
        jsr ar_find
        bcs area_unk
area_go ldx cur
        sta n_area,x
        lda #0
        sta n_fold,x            ; (an area is entered at its own list, not in a folder)
        inc ar_art
        jsr set_area_name
        jmp area_show
area_unk:                       ; a number at the main menu (CA_SELECT there) may be a command of the numbered grid: GRID.OVL op 2
        lda #2                  ; (it shows the unknown screen when it is not)
        ldx #OVL_GRID
        jmp ov_run

area_back:
        ldx cur
        lda n_fold,x            ; in a folder: Q goes up to the area's own list (Q! goes on to the main menu)
        beq _ab0
        lda cmd_bang
        bne _bg
        lda #3                  ; one folder up (AREALST.OVL, op 26, pops the stack: an empty one is the list of the area)
        sta n_fold,x
        jsr set_area_name
        inc ar_art
        jmp area_show
_bg     lda #0
        sta n_fold,x
_ab0    ldx cur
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
        jmp main_top            ; back at the main menu
_up     inc ar_art
        jmp area_show

; a number typed in an area: its n-th entry (an area or a PFile)
area_select:
        jsr as_get
        bcs area_unk
        lda al_h
        cmp #CA_ITEM | CA_AREA
        bne _np
        lda #<it_nm
        ldy #>it_nm
        jsr ar_find
        bcc area_go
        bcs area_unk
_np     cmp #CA_ITEM | CA_FOLDER
        bne _nfo
        inc ar_art              ; a folder: AREALST.OVL entered it (n_fold, its name and title)
        jmp area_show
_nfo
        cmp #CA_ITEM | CA_FILE
        beq area_file           ; a file of the area: NAME.ANS, .P80, .P40 or .ASC, shown like the area's art
        cmp #CA_ITEM | CA_PFILE
        bne area_unk
        jsr as_opp
        jmp pf_start

; as_opp: the name of the entry that as_get found is the operand of the command (pf_start, pf_reload)
as_opp  lda #<it_nm
        sta cmd_opp
        lda #>it_nm
        sta cmd_opp+1
        rts

; as_get: the number typed (cmd_arg) -> the n-th entry of the list (AREALST.OVL op 25): its name in it_nm and its kind in al_h. C=1: no number, or no such entry
as_get:
        lda cmd_alen
        beq _bad
        lda #0
        sta al_n
        tay
_d      lda cmd_arg,y
        beq _dn
        sec
        sbc #'0'
        cmp #10
        bcs _bad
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
        beq _bad
        sta al_y
        lda #0
        sta al_h
        lda #25                 ; the n-th entry of the list text (AREALST.OVL): it_nm and its kind in al_h
        ldx #OVL_AREALST
        jsr ov_x
        clc
        rts
_bad    sec
        rts

; area_show: the art of the area (NAME.ASC, if there is one), the list of its entries, then its prompt
ar_art  .byte 0
area_show:
        lda #26                 ; a folder's list is read first, then the strings of the list (MENU.OVL op 22) (AREALST.OVL)
        ldx #OVL_AREALST
        jsr ov_x
as_go   ldx cur
        lda af_f
        bne _sh
        jsr node_getc           ; keys are waiting (a stacked line, typed-ahead text): no art and no list, only the prompt; a lone LF or NUL
        bcs _sh                 ; (telnet: CR LF, CR NUL) only ends the typed line and is no stacked command
        cmp #$0A
        beq _w
        tay                     ; (flags of the byte: node_getc ends with clc after the inc)
        bne _dc
_w      lda ring_head,x
        cmp ring_tail,x
        beq _sh
        bne _kw
_dc     dec ring_head,x         ; (a real key: put back)
_kw     lda #0
        sta ar_art
        lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen
_sh     lda #1
        jsr set_bundle
        ldx cur
        lda n_area,x
        jsr ar_dir              ; the files of an area are in its module's folder
        lda af_f                ; (a file entry is always shown: its own name, from the folder, AREALST.OVL op 21)
        bne _fe
        jsr ar_meta             ; the art of an area or a folder: <place>/_BBS/ENTRY.ANS / .P80 / .P40 / .ASC
_fe     lda #<s_entry
        sta ZP_STR
        lda #>s_entry
        sta ZP_STR+1
        lda af_f
        bne _ar
        lda ar_art              ; the art only when the area or folder is entered (not for L, S, a redisplay or the way back)
        beq _na
_ar
        lda #0
        sta ar_art
        tay
_n      lda (ZP_STR),y
        beq _nd
        sta sc_name,y
        iny
        bne _n
_nd     sty sc_nlen             ; a banner NAME.ANS / .P80 / .P40 (MENU.OVL, op 21) goes out untouched, else NAME.ASC
        lda #0
        sta raw
        lda #21
        sta ovl_op
        lda #OVL_MENU
        ldx af_f
        beq _oc
        lda #OVL_AREALST        ; a file entry: AREALST.OVL (op 21) shows it (any size)
_oc     jsr ovl_call
        lda raw
        bne _have
        ldy sc_nlen
        ldx #0
_e      lda s_asc,x
        sta sc_name,y
        beq _ed
        inx
        iny
        bne _e
_ed     sty sc_nlen
        jsr scr_dyn
        bcc _have
_na     lda #0
        sta raw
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
        lda raw
        beq _rl
        jsr ar_len              ; a banner goes out untouched and at once (a list that says "no files" needs the buffer: the art stays)
        jsr ar_run
        lda ms_lo               ; (the list starts at an empty buffer)
        sta $F7
        lda ms_hi
        sta $F8
_rl     lda #24                 ; the list of the entries (AREALST.OVL)
        ldx #OVL_AREALST
        jsr ov_x
        jsr ar_len
        bne ar_run
        lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen
ar_len  sec                     ; ms_len = the text from ms_lo to ($F7); Z=1: none
        lda $F7
        sbc ms_lo
        sta ms_len_lo
        lda $F8
        sbc ms_hi
        sta ms_len_hi
        ora ms_len_lo
        rts
ar_run  lda #B_MAIN             ; the prompt follows
        sta want
        jsr begin_screen
        jmp run_sync

; area_file: the entry kind file (it_nm = its name): shown like the area's art, from the folder of the area; the prompt follows
area_file:
        lda #1                  ; (MENU.OVL ops 21 and 24 see the flag: the name is it_nm, and no list follows; op 24 clears it)
        sta af_f
        bne as_go
af_f    .byte 0
ms_req  .byte 0

; area_list (the entries of the area as a numbered list, appended at ($F7)) is AREALST.OVL op 24


; dc_nl: a new line to the caller of node cur (CR LF; PETSCII: CR)
dc_nl:
        ldx cur
        ldy nterm,x
        lda #<s_cr
        cpy #TERM_PET
        beq _p
        lda #<s_crlf
_p      ldy #>s_cr
        jmp node_puts
        .if (* & $FF) > $FA             ; (the two strings below must be in one page)
        .align 256
        .endif
s_cr        .byte 13, 0
s_crlf      .byte 13, 10, 0
            .cerror (>s_cr) != (>s_crlf), "dc_nl: the two strings must be in one page"

; area_prompt: the prompt of an area: its TITLE (or its name) in the colours of the main prompt
area_prompt:                    ; the prompt in an area: a breadcrumb, made by MAINT.OVL (op 12, ovl_maint.asm mp_run)
        lda #12
        jsr su_call
        lda #0
        sta ovl_op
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
                                ; (the last TITLE counts: the list file overrides the command file)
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
_go     jsr lb_base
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

; who_area: X = a port that is in an area or a PFile: ZP_STR = its name (the caller copies at most 8 characters)
who_area:
        lda cur
        pha
        stx cur
        lda bstate,x
        cmp #B_PF
        bne _ar
        lda pf_nslot,x          ; the PFile: its record in pf_rec, the name is the first thing in it
        jsr pf_rr
        lda #<pf_rec
        sta ZP_STR
        lda #>pf_rec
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
        rts                     ; (the caller copies it: ar_title uses ZP_RG, which is ZP_CT)

al_y        .byte 0
s_asc       .byte 46, 65, 83, 67, 0                     ; .ASC
al_dir      .byte 0

; opp_first: A = the first letter of the operand, upper case
opp_first:
        lda cmd_opp
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        jmp cmd_upc

; cmd_line: 20 bytes at $FFA8, see bss.inc
n_level     .fill 6, 0              ; the access level in force on each node: the user's own (users.asm UR_LEVEL)
n_newm      .fill 6, 0              ; 1: mail came in for this node's caller: said at the next prompt
n_muf       .fill 6, 0              ; 1: muffled (MUF): no online messages or mail notices for this caller
n_mufs      .fill 6, 0              ; the n_muf a PFile found at its start (put back when it ends)
n_ulk       .fill 6, 0              ; 1: the UL page on screen asks for < > Q when it ends
n_ulp       .fill 6, 0              ; UL: the page this caller saw last (UL alone shows the next one)
fb_new      .byte 0                 ; 1: feedback for the sysop is unread: the border flashes
n_wel       .fill 6, 0              ; 1: the WELCOME screen is showing (then the main menu)
n_in        .fill 6, 0              ; 1: the password was right (or he registered): only then the status screen, WHO and the view show his name

; --- status: node states, calls, last disk read ---
; --- the status screen: CONSOLE/MODULE.TXT [STATUS], or the built-in one (show) ---
; F1: status screen on/off
status_toggle:                  ; F1: the views, one after the other: the host, every board, a blank screen, the host again
        lda stat_on
        bne _nx
        lda #1                  ; from the blank screen: the host view
        sta stat_on
        sta con_host
        sta stat_dirty
        jmp loop
_nx     jsr con_next
        jmp loop

; status_draw: draw the status screen when something on it changed (or the screen was cleared)
status_draw:
        jsr status_sig
        cmp last_sig
        bne _go
        lda stat_dirty
        beq status_tick         ; nothing changed: only the clock and the uptime move, in place
_go     sta last_sig
        lda stat_dirty
        beq status_now
        lda #0
        sta stat_dirty
        lda #$93                ; clear: whatever was on the screen is gone
        jsr CHROUT
        jmp status_now
_r      rts
; status_tick: once a second the clock and the uptime are written over themselves (the whole screen is not drawn again:
; that made the frame, the key names and the uptime flash). A STATUS screen that has its clock somewhere else is drawn again.
status_tick:
        lda up_s
        cmp tick_s
        beq _r
        sta tick_s
        lda #9                  ; (SETUP.OVL op 9: the clock and the uptime in place; C=1: the screen is not the status screen any more)
        ldx #OVL_STATUS
        jsr ov_x
        lda #0
        sta ovl_op
        bcs _full
_r      rts
_full   jmp status_now
tick_s      .byte 0
st_goto     .byte 0
st_gcol     .byte 0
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
        jsr con_ctx             ; (the frame shows the console's board: its name and color, whatever board a node is in)
        lda #3                  ; (TALK.OVL: the F6 text for the status screen)
        jsr tk_op
        jsr status_screen
        lda #1                  ; (SETUP.OVL: 1 the frame goes straight into screen memory, 2 no STATUS screen on the drive: the built-in one)
        bcc _op
        lda #2
_op     sta ovl_op
        lda #OVL_STATUS
        jsr ovl_call
        lda #0
        sta ovl_op
        jsr link_note           ; and below it, "link is down" while there is no relay
        lda link_up
        eor #1
        sta dn_shown            ; (the note is on the screen now, or it was left out)
        lda pg_any
        beq _npg
        lda #4                  ; (TALK.OVL: who pages the sysop)
        jmp tk_op
_npg    rts

; the title in the top line: cap, "Ultimate64 BBS v<version> #<build>", cap (screen codes; the version is text made at assembly)
TTL_N       = 18 + len(BBSVER) + 2 + BAN_DIG
TTL_COL     = 1 + ((38 - TTL_N) >> 1)
ttl_chr     .byte $73
            .byte $55, $0C, $14, $09, $0D, $01, $14, $05, $36, $34, $20, $42, $42, $53, $20   ; Ultimate64 BBS
            .byte $16                   ; v
            .enc "scr"
            .cdef " @", $20
            .cdef "az", $01
            .cdef "AZ", $41
            .text BBSVER, " #", format("%d", BUILD)
            .enc "none"
            .byte $6B
ttl_col     .byte 3
            .fill 15, 7
            .byte 4
            .fill len(BBSVER) + 2 + BAN_DIG, 1
            .byte 3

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
        ldx #4                  ; (the module of each node: the status screen names it)
_w      adc node_where,x
        rol a
        adc n_area,x
        rol a
        dex
        bne _w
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
        adc pg_any
        rol a
        adc sysop_away
        rts

; status_screen: run [STATUS] on the console (node 0). C=1: there is no such screen.
status_screen:
        lda bund_ok+3
        beq _no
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
; port is doing), v113-v117 the logon time (empty when nobody is on): MENU.OVL op 23 (fw_run)
fill_who:
        lda #23
        sta ovl_op
        lda #OVL_MENU
        jmp ovl_call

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

; --- the line editor (ED.OVL) and mail (MAIL.OVL) ---
; ov_run: A = the op, X = the overlay. An overlay that wants another one next (the editor handing a line or a key
; to MAIL.OVL) sets ov_chain (the overlay, its op); the window is replaced, so it never returns into itself
ed_start:
        lda #1
        ldx #OVL_ED
        bne ov_run
ed_key  sta lc
        lda #2
        ldx #OVL_ED
ov_run  sta ovl_op
        stx ov_cs
_go     lda ov_cs
        jsr ovl_call
        bcs _miss
        lda ov_chain
        beq _x
        sta ov_cs
        lda ov_chain+1
        sta ovl_op
        lda #0
        sta ov_chain
        beq _go
_x      lda #0
        sta ovl_op
        rts
_miss   lda #0
        sta ovl_op
        sta ov_chain
        jmp ovl_unavail
ov_chain .byte 0,0
scr_mm   .byte 0
ov_clc  clc                     ; (an overlay that ends in the core's prompt pushes ov_clc-1: its own frame is gone from the window by then, and C=1 would say it is missing)
        rts
esc_st   .fill 6, 0              ; per node: 0, 1 after ESC, 2 inside ESC [ ... (line_key)
ov_cs    .byte 0
to_prompt:                      ; the end of a MAIL/ED action: the prompt, or goodbye when not logged on (feedback after three failed logons)
        ldx cur
        lda n_in,x
        beq _bye
        lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen
_bye    lda #SCR_BYE            ; (the goodbye screen starts with ^Yn1 like every screen: no cursor tricks)
        ldx #B_BYE
        jmp start_screen
        .if (* & $FF) > $F9
        .align 256
        .endif
ml_start:                       ; A = W (entry WRITEMAIL), F (FEEDBACK) or R (READMAIL): MAIL.OVL
        ldx #OVL_MAIL
        cmp #'F'
        beq _f
        cmp #'R'
        beq _r
        lda #1
        bne ov_run
_f      lda #4
        bne ov_run
_r      lda #10
        bne ov_run

; --- paging the sysop (the rest is TALK.OVL) ---
; tk_start: the caller typed the entry TALK. pg_enter: the reason is typed. tk_op: A = the op of TALK.OVL
cc_start:
        lda #1
        .byte $2C               ; (bit: skips the next lda)
cc_enter:
        lda #2
cc_op:
        ldx #OVL_CC
        jmp ov_run
cc_len  .fill 6, 0              ; per node: the bytes waiting in its conference inbox (REU bank 12, $C000 + node * 256)
cc_room .fill 6, 0              ; per node: its conference room (0 the lobby, 1-3 the sysop's rooms; CC.OVL)
cc_mask .fill 12, 0             ; conference: per node the ports it muffled (6), then the ports it hides from (6), a bit per port (CC.OVL)
cc_inv  .fill 6, 0              ; conference: per node the port + 1 of the caller it paged for a private chat (0: none; CCR.OVL)
cc_rf   .fill 6, 0              ; conference: per port the private room of that port: $80 in use, $40 everybody invited, $20 permanent, $10 real names (CCP.OVL)
cc_rc   .fill 6, 0              ; conference: per port the controller of its private room (node + 1, 0 none)
cc_pf   .fill 6, 0              ; conference: per node the caller's /X bits (user record byte 63): 1 no join and leave notices, 2 handle in real-name rooms
cc_ra   .fill 6, 0              ; conference: per port the access and capacity of its private room (CCX.OVL: bits 0-1 lowest level, 2-3 highest xor 3, 4-6 capacity)
cc_lk   .fill 6, 0              ; conference: per port the lurk timeout of its private room in minutes (0 = none; /XR 13)
cc_nr   .fill 6, 0              ; conference: per node 1 = uses the handle in a real-name room (/NA)
xf_run: lda #1
        ldx #OVL_ZSEND
        jmp ov_run
xr_run: lda #1
        ldx #OVL_ZRECV
        jmp ov_run
dl_start:
        lda #32
        ldx #OVL_XFER
        jmp ov_run
tk_start:
        lda #1
        bne tk_op
pg_enter:
        lda #2
tk_op:
        ldx #OVL_TALK           ; (ov_run also follows a chain: a page left for the away sysop goes on to MAIL.OVL)
        jmp ov_run
; pg_tick: while someone pages the sysop the border flashes red and the SID beeps
pg_tick:
        lda pg_any
        ora fb_new
        beq _r
        lda JIFFY
        and #$20
        beq _off
        lda #2
        .byte $2C
_off    lda #0
        sta $D020
_s      lda sd_ptr+1            ; (the tune is over: no call into MAINT.OVL, which swapped the window every jiffy for nothing)
        cmp #$FF
        beq _r
        lda JIFFY               ; the paging sound: one frame of the tune for every jiffy (SOUND.OVL),
        sec                     ; and the frames the main loop was too slow for are played too
        sbc sd_last
        beq _r
        cmp #4
        bcc _i
        lda JIFFY               ; (much too late: start again from now)
        sta sd_last
        dec sd_last
_i      inc sd_last
        lda #3                  ; MAINT.OVL op 3: the paging sound
        jsr su_call
        jmp _s
_r      rts
bd_fold cmp #'a'
        bcc _f
        cmp #'{'
        bcs _f
        and #$DF
_f      rts
; bd_nm: A/Y = a board record (the BBS name, then the folder at +25): an empty name becomes the folder's last name, 24 letters at most
bd_nm   sta ZP_PTR
        sty ZP_PTR+1
        ldy #0
        lda (ZP_PTR),y
        bne _r
        ldy #25
_e      lda (ZP_PTR),y
        beq _b
        iny
        bne _e
_b      dey
        lda (ZP_PTR),y
        cmp #'/'
        bne _b
        iny
        sty bd_cx
        sec
        lda ZP_PTR
        sbc bd_cx
        sta ZP_STR
        lda ZP_PTR+1
        sbc #0
        sta ZP_STR+1
_c      lda (ZP_PTR),y
        beq _d
        jsr bd_fold
        sta (ZP_STR),y
        iny
        tya
        sec
        sbc bd_cx
        cmp #24
        bcc _c
_d      lda #0
        sta (ZP_STR),y
_r      rts
; kv_get: ZP_STR = the key, ZP_PTR = where the value goes (kv_m characters at most; it stays as it is when the key is not there)
kv_get  ldx #0
_ln     lda cf_buf,x
        beq _no
        stx kvg_s
        ldy #0
_cm     lda (ZP_STR),y
        beq _eq
        sta kvg_c
        lda cf_buf,x
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        and #$DF
_u      cmp kvg_c
        bne _next
        inx
        iny
        bne _cm
_eq     lda cf_buf,x
        cmp #'='
        bne _next
        inx
        ldy #0
_v      lda cf_buf,x
        beq _vd
        cmp #13
        beq _vd
        cmp #10
        beq _vd
        cpy kv_m
        bcs _vn
        sta (ZP_PTR),y
        iny
_vn     inx
        bne _v
_vd     lda #0
        sta (ZP_PTR),y
_no     rts
_next   ldx kvg_s
_nl     lda cf_buf,x
        beq _no
        inx
        cmp #10
        bne _nl
        beq _ln

kvg_s   .byte 0
kvg_c   .byte 0
bd_cx   .byte 0
; the boards of F3 (BOARDS.OVL and BEDIT.OVL: their table has to stay while the other one is loaded)
bd_tab  = $BEF4                 ; 4 boards of 67 bytes (268): BBS name, folder, flags (uiutil.inc). In the tail of the command table page range (CMD_END)
bd_n    .byte 0
bd_def  .byte 0
bd_dirty .byte 0
bd_sel  .byte 0
bd_loaded .byte 0
bd_na   .byte 0                 ; how many boards are active (bd_ai), set at start by MAINT.OVL op 4
bd_ai   .fill 4                 ; the bd_tab index of each active board, in order: the relay's board number n is bd_ai[n]
sd_bk   .byte 0                 ; the board (bk_off) of the caller who is paging: its tune plays (REU bank 10 + bk_off)
sd_ptr  .word 0                 ; where the next frame is in the REU (bank 10); ovl_talk starts it from 0
sd_last .byte 0
; pg_clear: X = node: it no longer pages (it hung up, or the sysop is talking to it)
pg_clear:
        lda #0
        sta pg_on,x
        ldx #5
_c      ora pg_on,x
        dex
        bpl _c
        sta pg_any
        ldx #1
        stx stat_dirty
        cmp #0
        bne _r
        sta $D020
        lda #0                  ; the sound stops: every voice register cleared (gate off, no release), then volume 0
        ldy #$17                ; (a note that was left sounding came back, fading, with the next disk click's volume)
_v      sta $D400,y
        dey
        bpl _v
        sta $D418
_r      rts
pg_on       .fill 6, 0
pg_any      .byte 0
sysop_away  .byte 0             ; F6: 1 = away, the sysop is not interested in chatting

; olm_cancel: nothing sent, back to the prompt
olm_cancel:
        lda #SCR_PROMPT
        ldx #B_PROMPT
        jmp start_screen
olm_bad lda #SCR_OLMNO          ; no such user, busy, muffled, or yourself
        ldx #B_MAIN
        jmp start_screen
; the rest of the online messages is in TALK.OVL (ovl_talk.asm: ops 5-8)
olm_pick:
        lda #5                  ; the port typed after "Send to port"
        bne tk_op
olm_send:
        lda #6                  ; the message typed
        bne tk_op
olm_deliver:
        lda #7                  ; a message waits for the caller at the prompt
        bne tk_op
olmr_key:
        lda #8                  ; a key after a message was shown
        bne tk_op

; mu_cmd: QUIET / MUF [ON|OFF]: no argument switches, ON and OFF set. Muffled: no online messages and no mail notices
; reach this caller (they wait and show when MUF is off). Cleared at logon; a PFile may set it (api_muf) and it is put back on exit.
mu_cmd  ldx cur
        lda cmd_alen
        beq _tg
        lda cmd_arg+1
        jsr cmd_upc
        ldx cur
        cmp #'N'
        beq _on
        cmp #'F'
        bne _tg
        lda #0
        beq _set
_on     lda #1
        bne _set
_tg     lda n_muf,x
        eor #1
_set    sta n_muf,x
        beq _off
        lda #SCR_MUFON
        bne _say
_off    lda #SCR_MUFOFF
_say    ldx #B_MAIN
        jmp start_screen
s_mufw  .null " (muf)"
; hi_cmd: HIDE switches: WHO lists this caller as "Waiting for caller" while it is on (cleared at logon)
hi_cmd  ldx cur
        lda n_hide,x
        eor #1
        sta n_hide,x
        beq _off
        lda #SCR_HIDEON
        bne _say
_off    lda #SCR_HIDEOFF
_say    ldx #B_MAIN
        jmp start_screen
n_hide  .fill 6, 0              ; 1: HIDE is on

; ul_key: a key at the end of a user list page: a digit starts a number, Enter shows that user, > < and Q as before
ul_key:
        jsr node_getc           ; the overlay decides (a digit starts a number, Enter shows that user: ovl_users.asm ul_keyop)
        bcs _ukx
        sta cmd_arg
        lda #0
        sta cmd_arg+1
        lda #14
        ldx #OVL_USERS
        jsr ov_x
        bcs _ukx
        ldx ea_res              ; 0 nothing, 1 a message, 2 a page (cmd_arg: > or <), 3 leave, 4 one user's details
        beq _ukx
        dex
        bne _uk2
        jmp ea_show_msg
_uk2    dex
        bne _uk3
        jmp ul_go
_uk3    dex
        beq _ukq
        lda #OP_EAPROF          ; the profile of n_ea: From and Banner (v112, v113, v116)
        ldx #OVL_REG
        jsr ov_x
        ldx cur
        lda #1
        sta n_ulk,x             ; after the screen: the keys of the list again
        lda #SCR_ULDET
        ldx #B_MAIN
        jmp start_screen
_ukq    jsr dc_nl               ; leave the list: a blank line, the prompt (GRID.OVL op 4: the grid again first when EP says Always)
        lda #4
        ldx #OVL_GRID
        jmp ov_run
_ukx    rts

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
resume_f    .byte 0         ; 1: start_screen goes on with a screen that waited for a key (swait_key)
sy_cnt      .byte 0         ; run_sync: the passes made (the keys are looked at every 16th)
sy_t        .byte 0
sy_h        .byte 0
sy_hold     .word 0        ; run_sync: reads while the text is held (Ctrl-S)
SY_HOLD     = 48            ; (high byte: about 12,000 reads)
sw_ok       .fill 6, 0      ; per node: 1 while a module screen runs: G and ? may put it aside
sw_lo       .fill 6, 0      ; per node: where the waiting screen was (offset from its start)
sw_hi       .fill 6, 0
sw_go       .fill 6, 0      ; 1: the PFile a screen started is running; 2: the screen goes on at the next pass
sw_which    .fill 6, 0      ; which screen it was
sw_want     .fill 6, 0      ; the state that follows it
which       .byte 0
tmp_a       .byte 0
lc          .byte 0
tries       .fill 6, 0              ; empty user names entered so far, per node

; --- seconds, idle timeout and account lockout ---
xf_act      .byte 0                 ; 1: a transfer ran in this pass (see _poll)
xf_ph       .byte 0
secs        .word 0                 ; seconds since start (wraps after 18 hours: only differences are used)
sec_last    .byte 0
ts_n        .byte 60
PF_IDLE = 300                   ; seconds a caller may sit in a PFile without a key
idle_warn_s .word 0                 ; 0 = off: no idle warning
IDLE_FULL   = 60                    ; seconds: with all four nodes in use a caller without a key for this long is logged off (never while a file is on its way)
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
; idle_reset: node cur has just been heard from (or has just called)
; idle_reset: node cur has just been heard from (or has just called)
; lk_check: a caller in a private room that has a lurk timeout, idle (ic = the seconds) for that many minutes, is moved to the lobby:
; the line "/R 0" is put in his line buffer and CC.OVL does it (as CCP.OVL's cp_bounce does)
lk_check:
        ldx cur
        lda bstate,x
        cmp #B_CC
        bne _r
        lda cc_room,x
        cmp #4
        bcc _r
        sbc #3
        tay
        lda cc_lk,y
        beq _r
        sta tmp_c
        lda #0
        sta lk_hi
        sta lk_lo
        ldy #60                 ; minutes * 60 seconds
_a      lda lk_lo
        clc
        adc tmp_c
        sta lk_lo
        bcc _n
        inc lk_hi
_n      dey
        bne _a
        lda ic_lo
        cmp lk_lo
        lda ic_hi
        sbc lk_hi
        bcc _r
        jsr idle_reset
        jsr om_base
        tax
        lda #'/'
        sta omsg,x
        lda #'R'
        sta omsg+1,x
        lda #' '
        sta omsg+2,x
        lda #'0'
        sta omsg+3,x
        ldx cur
        lda #4
        sta llen,x
        lda #2
        ldx #OVL_CC
        jsr ov_run
_r      rts
lq_lo   .byte 0
lq_hi   .byte 0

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
        lda view_chat           ; the sysop is chatting with him: not idle
        beq _nvw
        lda cur
        cmp view_node
        bne _nvw
        jmp idle_reset
_nvw    ldx cur
.if TESTCON == 0
        beq _r                  ; the console is exempt (a test build, -D TESTCON=1, is not)
.endif
        lda bstate,x            ; only where a caller is typing or waiting for a key
        cmp #B_KEY
        beq _ok
        cmp #B_LUSER
        bcc _r
        cmp #B_XFER             ; a file is on its way (B_XFER, B_XRCV): the caller may stay silent a long time
        bcs _r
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
        jsr lk_check            ; (the conference's lurk timeout)
        ldx cur
        lda bstate,x
        cmp #B_PF
        bcc _nopf
        cmp #B_PFK+1
        bcs _nopf
        lda ic_lo               ; in a PFile (a door): 5 minutes without a key and it leaves the door
        cmp #<PF_IDLE
        lda ic_hi
        sbc #>PF_IDLE
        bcc _nopf
        jsr idle_reset
        jmp pf_idle_out
_nopf   lda ic_hi
        bne _all
        lda ic_lo
        cmp #IDLE_FULL
        bcc _w
_all    ldy #4                  ; hostwide: only when every caller node 1-4 has a caller
_an     lda bstate,y
        beq _w                  ; a node is free: nobody has to give way
        dey
        bne _an
        lda #5                  ; log off: show the notice, then goodbye
        sta tries,x
        lda #<ev_idle
        ldy #>ev_idle
        jsr log_event
        lda #SCR_IDLEOUT
        ldx #B_RES
        jmp start_screen
_w      lda warned,x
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
fromb       .byte 0                ; the screen about to begin is a section of a MODULE.TXT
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
bund_ok     .fill MOD_COUNT+1, 0   ; the module has a MODULE.TXT (1)   (bund_ok, bund_llo, bund_lhi are one block: a board's own, in ctx_tab)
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
s_bov       .text "  Loading", 0
s_bpk       .text 13, "Enter skips, Space pauses", 13, "Starting in ", 0
s_bpz       .text " Paused", 0
bw_s        .byte 0
rub_n       .byte 0
bw_t        .byte 0

s_bell      .byte 4, 24, 15, 5, $09, 6, 0, 1, $30          ; a bell: volume and sound, then the gate every second (INIT.OVL stores it for the paging sound)
            .byte 1, 4, $11
            .fill 29, 0
            .byte 1, 4, $10
            .fill 29, 0
            .byte $FF
s_bell_end
s_banner    .text "Ultimate64 BBS v", 0
s_bver      .text BBSVER, 0
s_bbuild    .text " build ", 0
s_noreu     .text 13, "No 16 MB REU: enable it.", 13, 0
s_pk        .text "Press a key.", 13, 0
s_nouci     .text "UCI off: enable it.",13,0
s_fail      .text "Mux open failed err $", 0
s_noclk     .text "Clock not available    ", 0
s_busy      .text 13, "Callers online: no setup/reload", 0
s_wait      .text 13, "Callers online: reload waits", 0
        .enc "none"
st_asc      .text "Down    ", "--      ", "Call    "
mod_names   .text "Logon", 0, 0, 0     ; the modules, 8 bytes each (node_where indexes them)
            .text "Main", 0, 0, 0, 0
            .text "Logoff", 0, 0
            .text "Welcome", 0              ; (the WELCOME screen: WHO shows it as Welcome)
mod_short   .text "Logn", "Main", "Bye ", "Welc"      ; the status screen: 4 characters each
node_where  .fill 6, 0                  ; the module each node is in
scr_where   .byte 0, 0, 0, 1, 1, 1, 2, 1, 1, 1, 0, 0, 1, 2, 1, 0, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 1, 1, 1, 1, 1, 1, 1, 0   ; the module of each screen
            .cerror * - scr_where != SCR_COUNT, "scr_where needs one entry per screen"
; logon_t: 30 bytes at $F9E2, see bss.inc  HH:MM, zero terminated, per port
s_nolog     .null "--:--"
s_who0      .null "Local Sysop Port"
s_waiting   .null "Idle"
s_who_on    .null "Logging on"
s_down      .null "Down"
m_online    = s_busy + 1        ; (the same words without the CR)
m_wait      = s_wait + 1
s_area      .text "Main Menu", 0
s_eun       .text "1) ", 0, "2) ", 0
s_guest     .text "Guest", 0
; detection prompts use capitals only: they read the same on ASCII and on
; Commodore terminals. ESC[6n shows as junk on a Commodore terminal, so the
; next line starts with a carriage return.
m_probe     .byte $1B
            .text "[6n", 0
m_bs        .byte 13, 10
            .text "PRESS BACKSPACE: ", 0
m_cols      .byte 13, 10
            .text "40 OR 80 COLUMNS (4/8)? ", 0
m_nofile    .text 13, "(SCREEN FILE MISSING)", 13, 0

; screen names without the extension, each ended by a zero, in the order of the screen numbers
; (the extension comes from the variant: see sfx)
scrname .macro
        .text \1, 0
.endm
mod_tab     .byte 0, 0, 0, 1, 1, 1, 2, 3, 5, 5, 1, 1, 5, 5, 5, 6, 5, 5, 5, 5, 5, 4, 4, 4, 4, 4, 4, 4, 4, 4, 1, 4, 1, 1, 1, 1, 5, 5, 5, 5, 1, 5, 5, 5, 5, 5, 5, 6, 4, 5, 5, 5, 5, 1, 5, 5, 1, 5, 4, 4, 5, 5, 5, 5, 5, 5, 5, 4, 7, 8, 9, 10, 11   ; module of each screen (4: NEWUSER, 5: GLOBAL, 6: LOGON, no bundle) (the last five: the stand-ins SCR_MBD .. SCR_MAE of the modules of the areas, for msg_which)
            .cerror * - mod_tab != SCR_COUNT + 5, "mod_tab needs one entry per screen"
mod_first   .byte 0, 3, 6, 7, 21, 39, SCR_LOGON, SCR_MBD, SCR_MUD, SCR_MGF, SCR_MPF, SCR_MAE   ; the first screen of each module (the last five: the stand-ins of the area modules)
n_bundle    .text "MODULE.TXT"
scr_names
        #scrname "ANSI"
        #scrname "ASCII"
        #scrname "CGFX"
        #scrname "MAIN"      ; shown whenever the caller is at the main menu, before the prompt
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
        #scrname "NEWHANDLE"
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
        #scrname "MAINMENU"
        #scrname "EANAME"
        #scrname "EALVL"
        #scrname "EADEL"
        #scrname "PWOLD"
        #scrname "PWNEW"
        #scrname "PWAGAIN"
        #scrname "WELCOME"
        #scrname "NEWFROM"
        #scrname "EUASK"
        #scrname "EAUSER8"
        #scrname "EUTAB"
        #scrname "EUTAB8"
        #scrname "UNDERCON"
        #scrname "HELPC"
        #scrname "ULDET"
        #scrname "FBHINT"
        #scrname "EAWHO"
        #scrname "NEWUSER"          ; (SCR_NEWBAN: NEWUSER.ASC in the NEWUSER folder)
        #scrname "NEWREAL"
        #scrname "EAOWN"
        #scrname "EAOWN8"
        #scrname "AEQ"
        #scrname "HIDEON"
        #scrname "HIDEOFF"
        #scrname "MUFFLEON"
        #scrname "MUFFLEOFF"
        #scrname "NEWUTAKEN"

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
        #scrdir "NEWUSER"
        #scrdir "GLOBAL"
        #scrdir "LOGON"
        #scrdir "BOARDS"
        #scrdir "UDBOARDS"
        #scrdir "GFILES"
        #scrdir "PFILES"
        #scrdir "AREAED"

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
        .include "view.asm"
        .include "kfree.asm"
CMD_VARS = $9F00            ; the parser's variables (about 240 bytes). NOT $9E00: that page is node 4's output buffer (OBUF_HI + 4)
CMD_MENU_TAB = $B600        ; the compiled menu table, then the global one behind it; both must end below $BE00 (bd_tab is at $BEF4-$BFFF)
CMD_GLOB_TAB = $BC00
CMD_END = $BE
CMD_P = $B900           ; the slot the table of an area is fetched into (ar_get): 1,280 bytes, CMD_PCAP
CMD_PCAP = $0500
CMD_SEND = CMD_S + CMD_PCAP   ; the end of the compile area (a page boundary)
CMD_S = $8800           ; where INIT compiles an area's table before it goes to the REU (the tail of the transient buffer TR_BASE)
        .include "cmd.asm"
        .include "ovl.asm"
        .include "pfile.asm"
        .include "bss.inc"
        .cerror ring_tail + 6 > $C433, "the mux variables ($C400) have grown into the bss pocket at $C433"
        .cerror cmd_deny + 1 > $A000, "the command parser variables ($9F00) have grown into the console code at $A000"
        .cerror rg_pw + 6 * 17 > $B372, "the per node text buffers ($B000) have grown into the bss pocket at $B372"
        .cerror sc_dname + SC_ENTRIES * SC_NAMEMAX * 2 > $FE60, "the screen cache names ($FC60) have grown into the bss pocket at $FE60"
        .enc "none"

program_end:
        .cerror program_end > TR_BASE, "the program has grown into the screen buffers at TR_BASE"

; the start-up code (init section): in the file at TR_BASE, which is the screen buffer: it is only needed until the first screen is read
        * = TR_BASE
        .dsection init
init_end:
        .cerror init_end > KF_ADDR, "the start-up code is too long"

; the console code lives in the file at $A000 (loaded into the RAM under the BASIC ROM); the gap is zeros
        * = KF_ADDR
        .include "kfcode.asm"

dc_run = do_command._end                ; (GRID.OVL op 2 comes back here with the key of a menu number in cmd_line, Y = its length)
ul_go = do_command._ul                  ; a page of the user list again (ul_key)
