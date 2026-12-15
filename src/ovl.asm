; ---------------------------------------------------------------------------
; ovl.asm - the overlay loader (the core's side; see docs/overlay.md)
;
; A module that is not needed all the time is an overlay: a file in SYSTEM (or LOCAL, which wins when it is for this build) that is
; assembled for the window OVL_BASE ($E000-$EFFF, RAM under the KERNAL ROM) and starts with a header:
;
;     "OV", the core build number (word), jmp entry
;
; ovl_call brings the overlay of a slot into the window and calls its entry. The first time the file is read
; from disk (and, once the REU is known, stashed in REU bank 15: slot n at offset n*$1000); after that a
; fetch from the REU takes a few milliseconds. F5 (reload) forgets what was read.
; An overlay can only be loaded while nothing else uses the file system's one open file, so a caller
; command must not load one in the middle of another disk read: nobody does yet (setup runs with the
; link closed).
; ---------------------------------------------------------------------------

OVL_BASE   = $E000
OVL_ENTRY  = OVL_BASE + 4
OVL_LIMIT  = $F0            ; the window ends below this page
OVL_BANK   = 15             ; the REU bank that holds the overlays of the slots 0-15
OVL_SLOTS  = 64             ; 0-15 the board's overlays (bank 15), 16-31 PFile parts (bank 14, pfile.asm), 32-47 more overlays (bank 64), 48-63 (bank 65)
PF_BANK    = 14
OVL_BANK3  = 64             ; the bank of the slots 32-47 (and 65 for 48-63, and so on: ovl_bk). No board shifts it; the REU is always 16 MB (REU_REQ_K)
SHA_BASE   = $F000          ; SHA-256 stays in memory all the time, in the free RAM above the overlay window (ovl_sha.asm)
SHA_ENTRY  = SHA_BASE + 4

OVL_SETUP  = 0              ; the settings files written (op 8) and the REU check at start (op 7)
OVL_USERS  = 2              ; the sysop tools: ul_list fills the user list page (cmd_arg = the page)
OVL_TALK   = 5              ; paging the sysop and chat between callers (ovl_talk.asm)
OVL_MAIL   = 7              ; mail and feedback (ovl_mail.asm)
OVL_ED     = 6              ; the line editor (ovl_ed.asm)
OVL_ED2    = 8              ; the editor's help and further dot commands (ovl_ed2.asm)
OVL_CC     = 11             ; the conference: user to user chat (ovl_cc.asm)
OVL_BOARDS = 15             ; F3: the host and its boards (ovl_boards.asm)
OVL_BEDIT  = 14             ; F3: the editor of one board and the relay screens (ovl_bedit.asm). (The paging sound is MAINT.OVL op 3.)
OVL_MENU   = 13             ; the command lists of the main menu and the help (ovl_menu.asm)
OVL_MAINT  = 12             ; the nightly maintenance: old logs are deleted (ovl_maint.asm)
OVL_EP     = 10             ; EP, the caller's preferences (ovl_ep.asm); ED4.OVL (.Q) went into ED3.OVL on 2026-12-07, which freed this slot
OVL_VISEDP = 32             ; the visual editor for PETSCII callers (ovl_visedp.asm), bank OVL_BANK3
OVL_VISED  = 33             ; the visual ANSI editor (ovl_vised.asm), bank OVL_BANK3 (ovl_inreu+33 tells if it was read)
OVL_MSGS   = 38             ; the message bases: the list, R, N, T (ovl_msgs.asm), bank OVL_BANK3
OVL_NMAIL  = 56             ; sends netmail (ovl_nmail.asm), bank 65
OVL_BBSL   = 57             ; the BBS list: L at the main menu, BBSLIST (ovl_bbsl.asm), bank 65
OVL_NEWS   = 61             ; the news: the notice after the logon, N (ovl_news.asm), bank 65
OVL_VOTEV  = 60             ; a voting topic on the screen (ovl_votev.asm), bank 65
OVL_VOTE   = 59             ; the voting booth: VOTE, and a new vote is offered after the logon (ovl_vote.asm), bank 65
OVL_BBSM   = 58             ; the BBS list: add, edit and delete an entry (ovl_bbsm.asm), bank 65
OVL_FTNW   = 55             ; writes a message of a packet (ovl_ftnw.asm), bank 65
OVL_FTNIN  = 54             ; the FidoNet importer (ovl_ftnin.asm), bank 65
OVL_NETS   = 53             ; F3: the networks of a board (ovl_nets.asm), bank 65
OVL_STATUS = 52             ; the console status screen and the F2 View (ovl_status.asm), bank 65
OVL_XFER   = 51             ; DL and U in a file base (ovl_xfer.asm), bank 65
OVL_BOARDRT = 49            ; the boards at start, the relay hello (ovl_boardrt.asm), bank 65
OVL_SYSUI  = 50             ; the paging sound, the F1 peek, the area prompt (ovl_sysui.asm), bank 65
OVL_AREADEL = 48            ; K and KL of the area editor (ovl_areadel.asm), bank OVL_BANK3+1
OVL_AREAED3 = 47            ; the questions after the name of an add or AT: levels, Are you sure? (ovl_areaed3.asm), bank OVL_BANK3
OVL_GRID   = 46             ; the command grid of the main menu (ovl_grid.asm; main_top's end hands over), bank OVL_BANK3
OVL_ADOPT  = 45             ; A inside a file base: adopt a file that was put in its FILES folder (ovl_adopt.asm), bank OVL_BANK3
OVL_ZRECV  = 44             ; ZMODEM receive: a file from the caller (ovl_zrecv.asm; B_XRCV runs it every pass), bank OVL_BANK3
OVL_ZSEND  = 43             ; ZMODEM send: a file to the caller (ovl_zsend.asm; B_XFER runs it every pass), bank OVL_BANK3
OVL_HELP   = 42             ; the help prompt: a topic or its number after a help topic (ovl_help.asm), bank OVL_BANK3
OVL_MSGS5  = 41             ; reading an item with the Respond or Pass prompt (ovl_msgs5.asm), bank OVL_BANK3
OVL_MSGS4  = 40             ; RB, a base's index made again from its files (ovl_msgs4.asm), bank OVL_BANK3
OVL_MSGS3  = 39             ; E n (the sysop edits a message, ovl_msgs3.asm), bank OVL_BANK3
OVL_AREALST = 37           ; the entries of an area from the text of its list (ovl_arealst.asm), bank OVL_BANK3
XS_BANK    = 103            ; ZMODEM send: the state page of each node (page = board position * 64 + node), see ovl_zsend.asm
XW_BANK    = 104            ; ZMODEM send: the 4 KB window of the file, bank 104 + board position, page = node * 16
TAB_BANK   = 102            ; the compiled command table of each area (page = board position * 64 + area * 8; ar_tab holds the length), see ar_get
LST_BANK   = 100            ; the lists of the areas (NAME.LST text, 2 KB each: page = board position * 64 + area * 8), INIT stores them; no board shift in reu_do
OVL_MSGS2  = 36             ; posting to a message base (ovl_msgs2.asm), bank OVL_BANK3 (the slot GFILE.OVL had: it is part of AREALST.OVL now)
OVL_AREAED2 = 35            ; the area editor's second part: AO and X (ovl_areaed2.asm), bank OVL_BANK3
OVL_AREAED = 34             ; the area editor: A, AL, AT, K, ML, X (ovl_areaed.asm), bank OVL_BANK3
OVL_ED3    = 9              ; the editor's help and .Q (ovl_ed3.asm)
OVL_REG    = 4              ; new users and PW: reg_ovl does ovl_call with ovl_op = OP_*
OP_REGNAME  = 10
OP_REGPASS  = 11
OP_REGAGAIN = 12
OP_PWOLD    = 13
OP_PWNEW    = 14
OP_PWAGAIN  = 15
OP_REGFROM  = 16
OP_EUASK    = 17
OP_EUSAVE   = 18
OP_EAPROF   = 19
OP_REAL     = 20
OP_BADPW    = 21            ; a wrong password at logon: the message, and the security question when the account has one
OP_SQ       = 22            ; SECQ: the caller sets or removes his security question
OP_QSET     = 23            ; the question was typed (B_RQ)
OP_ASET     = 24            ; its answer was typed (B_RA)
OP_FANS     = 25            ; the answer to the question at a failed logon (B_FQ)
OP_REGUN    = 27            ; the username typed at registration (B_RREAL)
OP_REGBAN   = 28            ; the banner of New: v110 = the BBS name, then NEWUSER.ASC
OP_KEY      = 26            ; a key while a Y/N question of REG is open (the editor hands it over)
OP_EACHOOSE = 8             ; USERS ops of the EA glue (2..7 are the account ops themselves)
OP_EAAPPLY  = 9
OP_EARENAME = 10
OP_EADELYES = 11
OP_EASETPW  = 12
OVL_INIT   = 3              ; start-up work: the screens into the REU, the command files compiled. Needed
OVL_SHA    = 1              ; SHA-256 of sh_in[0..sh_n-1] into sh_out (users.asm): not in the window, at SHA_BASE. Needed: the board does not start without it

; ovl_call: A = slot. C=1: the overlay is missing or made for another build (a message is shown).
; Otherwise the overlay's entry runs and its carry comes back.
ovl_call:
        jsr ovl_ensure
        bcs _r
        jmp OVL_ENTRY
_r      rts

; ovl_preload: read every overlay into the REU now, so that no caller's command ever has to read a file.
; C=1: an overlay the board cannot run without (SHA) is missing: the board does not start
ovl_preload:
        lda #0
        sta ovl_nodisk          ; reading files is allowed now (nobody is in a command)
        ldx #pl_n-1             ; (a missing one is only told: setup, users, registering and PW, paging, editor, mail, the
_pl     txa                     ;  conference, the maintenance, the lists of the menu and help, the paging sound)
        pha
        lda pl_tab,x
        jsr ovl_try2
        pla
        tax
        dex
        bpl _pl
        lda #OVL_INIT
        jsr ovl_try2
        bcs _bad                ; (the board cannot run without it)
        jsr sha_load
_bad    php
        lda #1
        sta ovl_nodisk          ; from here on a caller's command never reads an overlay file (see ovl_ensure)
        plp
        rts

pl_tab  .byte OVL_SETUP, OVL_USERS, OVL_REG, OVL_TALK, OVL_ED, OVL_MAIL, OVL_ED2, OVL_ED3, OVL_EP, OVL_CC, OVL_MAINT, OVL_MENU, OVL_BOARDS, OVL_BEDIT, OVL_VISED, OVL_VISEDP, OVL_AREAED, OVL_AREAED2, OVL_MSGS2, OVL_AREALST, OVL_MSGS, OVL_MSGS3, OVL_MSGS4, OVL_MSGS5, OVL_HELP, OVL_ZSEND, OVL_ZRECV, OVL_ADOPT, OVL_GRID, OVL_AREAED3, OVL_AREADEL, OVL_BOARDRT, OVL_SYSUI, OVL_XFER, OVL_STATUS, OVL_NETS, OVL_FTNIN, OVL_FTNW, OVL_NMAIL, OVL_BBSL, OVL_BBSM, OVL_VOTE, OVL_VOTEV, OVL_NEWS
pl_n = * - pl_tab

; sha_load: SHA.OVL from SYSTEM to SHA_BASE (it stays there). C=1: missing, or made for another build
sha_load:
        lda #OVL_SHA
        sta ovl_want
        jsr ovl_read
        bcs _fm
        jsr ovl_hdrok           ; (it looks at SHA_BASE for this slot)
        bcs _fb
        rts
_fm     lda #0                  ; not found
        beq _f
_fb     lda #1                  ; not for this build
_f      pha
        lda #$FF
        sta ovl_cur
        pla
        jsr ovl_say
        sec
        rts

; ovl_try2: ovl_ensure for the slot in A, once more if the first read failed (the file may have been
; mid-copy, or the drive busy for a moment). C=1 if it failed twice.
ovl_try2:
        pha
        lda #1
        sta ovl_mute            ; the first failure is not told: only the second one is (once, not twice)
        pla
        pha
        jsr ovl_ensure
        php
        lda #0
        sta ovl_mute
        plp
        bcc _t2
        pla
        jmp ovl_ensure
_t2     pla
        rts
ovl_mute .byte 0

; ovl_reset: forget everything that was read (start-up, reload)
ovl_reset:
        lda #$FF
        sta ovl_cur
        lda #0
        ldx #OVL_SLOTS-1
_c      sta ovl_inreu,x
        dex
        bpl _c
        rts

; ovl_ensure: A = slot -> the overlay is in the window. C=1 failed.
ovl_ensure:
        sta ovl_want
        cmp ovl_cur
        beq _ok
        tax
        lda ovl_inreu,x
        beq _disk
        jsr ovl_reuset
        lda ovl_llo,x
        sta reu_len
        lda ovl_lhi,x
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        jmp _check
_disk   cpx #OVL_USERS          ; the sysop tools and REG run inside a caller's command: no file may be read now.
        beq _nd
        cpx #OVL_REG
        bne _rd                 ; (They were not read at start-up; F5 tries again.)
_nd     lda ovl_nodisk
        bne _quiet
_rd     jsr ovl_read
        bcs _fmiss
        ldx ovl_want
        lda ms_len_lo
        sta ovl_llo,x
        sta reu_len
        lda ms_len_hi
        sta ovl_lhi,x
        sta reu_len+1
        lda reu_ready
        beq _check              ; the REU is not known yet (first run): read the file again next time
        jsr ovl_reuset
        lda ms_len_lo
        sta reu_len
        lda ms_len_hi
        sta reu_len+1
        lda #RC_STASH
        jsr reu_do
        ldx ovl_want
        lda #1
        sta ovl_inreu,x
_check  jsr ovl_hdrok           ; the header: "OV" and this build
        bcs _fbad
        lda ovl_want
        sta ovl_cur
_ok     clc
        rts
_fbad   lda #1                  ; not for this build
        bne _fail
_fmiss  lda #0                  ; not found
_fail   pha
        ldx ovl_want
        lda #0
        sta ovl_inreu,x
        lda #$FF
        sta ovl_cur
        pla
        ldx ovl_mute
        bne _mu
        jsr ovl_say
_mu     sec
        rts
_quiet  lda #$FF                ; not loaded and not allowed to load: say nothing on the console
        sta ovl_cur             ; (the caller is told, see ovl_unavail)
        sec
        rts

; ovl_unavail: the sysop tools overlay could not run: the text goes to v108 and ea_res says so
ovl_unavail:
        ldy #0
_u      lda s_unavail,y
        sta bi_gstr + 8 * 32,y
        beq _ud
        iny
        bne _u
_ud     lda #1
        sta ea_res
        rts

; ovl_say: A = 0 not found, 1 not for this build, 2 the one in LOCAL is not for this build (SYSTEM is used).
; Tells the console which overlay (ovl_want) and where it looked, and writes the same to the log.
ovl_say:
        sta ov_ty
        lda #13
        jsr CHROUT
        lda ov_ty
        cmp #2
        bne _nl
        #print s_ovlloc
_nl     lda ovl_want            ; the name, upper case as the mixed case console shows it
        asl a
        asl a
        asl a
        tax
_pn     jsr ovl_nc
        beq _pd
        jsr ov_pc
        inx
        bne _pn
_pd     ldx #0                  ; (the names in the table have no .OVL)
_p2     lda s_dovl,x
        beq _pe
        jsr ov_pc
        inx
        bne _p2
_pe     ldx ov_ty
        lda ov_sl,x
        ldy ov_sh,x
        jsr print_str
        lda #13
        jsr CHROUT
        ldy #0                  ; the log: "OVL <name> MISSING"
_la     lda ov_lg,y
        beq _lb
        sta ov_ev,y
        iny
        bne _la
_lb     lda ovl_want
        asl a
        asl a
        asl a
        asl a
        tax
_lc     jsr ovl_nc
        beq _ld
        sta ov_ev,y
        inx
        iny
        bne _lc
_ld     lda ov_ty
        asl a
        asl a
        asl a
        asl a
        tax
_le     lda ov_lt,x
        sta ov_ev,y
        beq _lf
        inx
        iny
        bne _le
_lf     lda #<ov_ev
        ldy #>ov_ev
        jsr log_sys
        lda #0
        rts

ov_ty   .byte 0
; ov_ev: 28 bytes at $B3C4, see bss.inc
ov_lg   .text "OVL ", 0
ov_lt   .text " MISSING", 0
        .fill 16-9, 0
        .text " BAD BUILD", 0
        .fill 16-11, 0
        .text " LOCAL OLD", 0
        .fill 16-11, 0
ov_sl   .byte <s_ovl0, <s_ovl1, <s_ovl2
ov_sh   .byte >s_ovl0, >s_ovl1, >s_ovl2

; ovl_ld: read the file of ovl_want fresh (the places by sc_mods)
ovl_ld: lda #0
        sta sc_loaded
        jmp scr_loadnow

; ovl_hdrok: C=0 when what was just read has the header "OV" and this build
ovl_hdrok:
        ldx #3
        lda ovl_want
        cmp #OVL_SHA
        beq _sh
_w      lda OVL_BASE,x
        cmp ovl_hd,x
        bne _bad
        dex
        bpl _w
        clc
        rts
_sh     lda SHA_BASE,x
        cmp ovl_hd,x
        bne _bad
        dex
        bpl _sh
        clc
        rts
_bad    sec
        rts
ovl_hd  .text "OV"
        .word BUILD

; ov_pc: A = a letter of a file name -> the console (upper case as the mixed case console shows it)
ov_pc   cmp #'A'
        bcc _po
        cmp #'['
        bcs _po
        ora #$80
_po     jmp CHROUT
s_dovl  .text ".OVL", 0

; ovl_reuset: the REU transfer for the slot in ovl_want: window <-> bank OVL_BANK
ovl_reuset:
        lda #<OVL_BASE
        sta reu_c64
        lda #>OVL_BASE
        sta reu_c64+1
        lda ovl_want
        pha
        asl a
        asl a
        asl a
        asl a
        sta reu_off+1           ; (16 slots to a bank, 4 KB each)
        lda #0
        sta reu_off
        pla
        lsr a
        lsr a
        lsr a
        lsr a
        tax
        lda ovl_bk,x
        sta reu_bank
        ldx ovl_want            ; (the callers index their tables with X = the slot)
        rts
ovl_bk  .byte OVL_BANK, PF_BANK, OVL_BANK3, OVL_BANK3 + 1      ; the bank of the slots 0-15, 16-31 (PFile parts), 32-47, 48-63
; ovl_nc: the name byte X of the slot in ovl_want (X = slot * 8 + n, 8 bits: slots 32 and up wrap, so they have a table of their own, ovl_names2).
; The names are 8 bytes each, without ".OVL" (ovl_read and ovl_say add it): 7 letters at most
ovl_nc  lda ovl_want
        cmp #32
        bcs _v
        lda ovl_names,x
        rts
_v      lda ovl_names2,x
        rts

; ovl_read: the file of slot ovl_want from LOCAL or SYSTEM into the window. C=1 failed.
ovl_read:
        lda ovl_want
        asl a
        asl a
        asl a
        tax
        ldy #0
_n      jsr ovl_nc
        beq _d
        sta sc_name,y
        inx
        iny
        bne _n
_d      ldx #0                  ; + ".OVL"
_x      lda s_dovl,x
        sta sc_name,y
        beq _dx
        inx
        iny
        bne _x
_dx     sty sc_nlen
        lda #0
        sta sc_dlen2            ; the folder itself
        sta sc_loaded
        lda #8
        sta sc_mods             ; LOCAL first, then SYSTEM (see ovl_ld)
        lda sc_toplo            ; (the screen cache keeps its place)
        sta sc_slo
        lda sc_tophi
        sta sc_shi
        lda #<OVL_BASE
        sta sc_toplo
        lda #>OVL_BASE
        sta sc_tophi
        lda #OVL_LIMIT
        sta sc_limit
        lda ovl_want
        cmp #OVL_SHA
        bne _win
        lda #>SHA_BASE          ; SHA goes above the window, below the vectors
        sta sc_tophi
        lda #$FF
        sta sc_limit
_win    lda #1
        sta sc_dyn
        jsr ovl_ld
        bcs _ldone
        jsr ovl_hdrok           ; a file of LOCAL for another build is not used: the shipped one in SYSTEM is
        bcc _ldone
        lda sc_pre
        cmp #5
        beq _lold
        clc                     ; (it came from SYSTEM: the check in the caller tells about it)
        bcc _ldone
_lold   lda #2
        jsr ovl_say             ; LOCAL/<name> is not for this build: the one in SYSTEM is used
        lda #6
        sta sc_mods
        jsr ovl_ld
_ldone  php
        lda sc_slo
        sta sc_toplo
        lda sc_shi
        sta sc_tophi
        lda #SC_LIMIT_HI
        sta sc_limit
        lda #0
        sta sc_dyn
        sta sc_mods
        plp
        rts

ovl_op      .byte 0         ; what the USERS overlay is asked: 0 user list, 2 EA show, 3 EA apply
ea_num      .byte 0         ; the account EA works on
ea_res      .byte 0         ; 0 ok, 1 the overlay left a message in v108
ovl_cur     .byte $FF       ; the slot that is in the window ($FF: none)
ovl_want    .byte 0
ovl_nodisk  .byte 0         ; 1 while a caller can be in a command: no overlay file may be read then
reu_ready   .byte 0         ; 1 once the REU is known to be there
; ovl_inreu, ovl_llo, ovl_lhi (OVL_SLOTS bytes each: is the image in the REU, its length) are in RAM outside the program, $BE00-$BEBF (bss.inc), cleared at start
        .cerror OVL_SLOTS > 64, "the three slot tables are 64 bytes each at $BE00 (bss.inc); bd_tab is at $BEF4"
ovl_names   .text "SETUP"
            .fill 8-5, 0
            .text "SHA"
            .fill 8-3, 0
            .text "USERS"
            .fill 8-5, 0
            .text "INIT"
            .fill 8-4, 0
            .text "REG"
            .fill 8-3, 0
            .text "TALK"
            .fill 8-4, 0
            .text "ED"
            .fill 8-2, 0
            .text "MAIL"
            .fill 8-4, 0
            .text "ED2"
            .fill 8-3, 0
            .text "ED3"
            .fill 8-3, 0
            .text "EP"
            .fill 8-2, 0
            .text "CC"
            .fill 8-2, 0
            .text "MAINT"
            .fill 8-5, 0
            .text "MENU"
            .fill 8-4, 0
            .text "BEDIT"
            .fill 8-5, 0
            .text "BOARDS"
            .fill 8-6, 0
ovl_names2  .text "VISEDP"
            .fill 8-6, 0
            .text "VISED"
            .fill 8-5, 0
            .text "AREAED"
            .fill 8-6, 0
            .text "AREAED2"
            .fill 8-7, 0
            .text "MSGS2"
            .fill 8-5, 0
            .text "AREALST"
            .fill 8-7, 0
            .text "MSGS"
            .fill 8-4, 0
            .text "MSGS3"
            .fill 8-5, 0
            .text "MSGS4"
            .fill 8-5, 0
            .text "MSGS5"
            .fill 8-5, 0
            .text "HELP"
            .fill 8-4, 0
            .text "ZSEND"
            .fill 8-5, 0
            .text "ZRECV"
            .fill 8-5, 0
            .text "ADOPT"
            .fill 8-5, 0
            .text "GRID"
            .fill 8-4, 0
            .text "AREAED3"
            .fill 8-7, 0
            .text "AREADEL"
            .fill 8-7, 0
            .text "BOARDRT"
            .fill 8-7, 0
            .text "SYSUI"
            .fill 8-5, 0
            .text "XFER"
            .fill 8-4, 0
            .text "STATUS"
            .fill 8-6, 0
            .text "NETS"
            .fill 8-4, 0
            .text "FTNIN"
            .fill 8-5, 0
            .text "FTNW"
            .fill 8-4, 0
            .text "NMAIL"
            .fill 8-5, 0
            .text "BBSL"
            .fill 8-4, 0
            .text "BBSM"
            .fill 8-4, 0
            .text "VOTE"
            .fill 8-4, 0
            .text "VOTEV"
            .fill 8-5, 0
            .text "NEWS"
            .fill 8-4, 0
s_unavail   .text "Not available right now.", 0     ; (must fit a 32 byte string slot)
        .enc "pet"              ; console text: the mixed case character set
s_ovl0      .text " not found (LOCAL, SYSTEM)", 0
s_ovl1      .text " is not for this build", 0
s_ovl2      .text " is old, using SYSTEM", 0
s_ovlloc    .text "LOCAL/", 0
        .enc "none"
