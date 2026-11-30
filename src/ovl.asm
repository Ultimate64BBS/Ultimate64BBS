; ---------------------------------------------------------------------------
; ovl.asm - the overlay loader (the core's side; see docs/overlay.md)
;
; A module that is not needed all the time is an overlay: a file in MODULES (next to SYSTEXT) that is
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
OVL_BANK   = 15             ; the REU bank that holds the overlays (any REU of 1 MB or more has it)
OVL_SLOTS  = 5
SHA_BASE   = $F000          ; SHA-256 stays in memory all the time, in the free RAM above the overlay window (ovl_sha.asm)
SHA_ENTRY  = SHA_BASE + 4

OVL_SETUP  = 0              ; the setup menu: C=0 saved, C=1 left without saving
OVL_USERS  = 2              ; the sysop tools: ul_list fills the user list page (cmd_arg = the page)
OVL_REG    = 4              ; new users and PW: reg_ovl does ovl_call with ovl_op = OP_*
OP_REGNAME  = 10
OP_REGPASS  = 11
OP_REGAGAIN = 12
OP_PWOLD    = 13
OP_PWNEW    = 14
OP_PWAGAIN  = 15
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
        lda #OVL_SETUP
        jsr ovl_try2            ; (a missing setup overlay is only told; the first run needs it, nothing else)
        lda #OVL_USERS
        jsr ovl_try2            ; (also only told when missing)
        lda #OVL_REG
        jsr ovl_try2            ; (the same: registering and PW say they are not available)
        lda #OVL_INIT
        jsr ovl_try2
        bcs _bad                ; (the board cannot run without it)
        jsr sha_load
_bad    php
        lda #1
        sta ovl_nodisk          ; from here on a caller's command never reads an overlay file (see ovl_ensure)
        plp
        rts

; sha_load: SHA.OVL from MODULES to SHA_BASE (it stays there). C=1: missing, or made for another build
sha_load:
        lda #OVL_SHA
        sta ovl_want
        jsr ovl_read
        bcs _f
        lda SHA_BASE
        cmp #'O'
        bne _f
        lda SHA_BASE+1
        cmp #'V'
        bne _f
        lda SHA_BASE+2
        cmp #<BUILD
        bne _f
        lda SHA_BASE+3
        cmp #>BUILD
        bne _f
        clc
        rts
_f      lda #$FF
        sta ovl_cur
        #print s_ovlbad
        sec
        rts

; ovl_try2: ovl_ensure for the slot in A, once more if the first read failed (the file may have been
; mid-copy, or the drive busy for a moment). C=1 if it failed twice.
ovl_try2:
        pha
        jsr ovl_ensure
        bcc _t2
        pla
        jmp ovl_ensure
_t2     pla
        rts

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
        bcs _fail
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
_check  lda OVL_BASE            ; the header: "OV" and this build
        cmp #'O'
        bne _fail
        lda OVL_BASE+1
        cmp #'V'
        bne _fail
        lda OVL_BASE+2
        cmp #<BUILD
        bne _fail
        lda OVL_BASE+3
        cmp #>BUILD
        bne _fail
        lda ovl_want
        sta ovl_cur
_ok     clc
        rts
_fail   ldx ovl_want
        lda #0
        sta ovl_inreu,x
        lda #$FF
        sta ovl_cur
        #print s_ovlbad
        sec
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

; ovl_reuset: the REU transfer for the slot in ovl_want: window <-> bank OVL_BANK
ovl_reuset:
        lda #<OVL_BASE
        sta reu_c64
        lda #>OVL_BASE
        sta reu_c64+1
        lda ovl_want
        asl a
        asl a
        asl a
        asl a
        sta reu_off+1
        lda #0
        sta reu_off
        lda #OVL_BANK
        sta reu_bank
        ldx ovl_want
        rts

; ovl_read: the file of slot ovl_want from MODULES into the window. C=1 failed.
ovl_read:
        lda ovl_want
        asl a
        asl a
        asl a
        asl a
        tax
        ldy #0
_n      lda ovl_names,x
        sta sc_name,y
        beq _d
        inx
        iny
        bne _n
_d      sty sc_nlen
        lda #0
        sta sc_dlen2            ; the folder itself
        sta sc_cwdok
        sta sc_loaded
        lda #1
        sta sc_mods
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
        jsr scr_loadnow
        php
        lda sc_slo
        sta sc_toplo
        lda sc_shi
        sta sc_tophi
        lda #SC_LIMIT_HI
        sta sc_limit
        lda #0
        sta sc_dyn
        sta sc_mods
        sta sc_cwdok            ; the screen loader no longer knows its folder
        plp
        rts

ovl_op      .byte 0         ; what the USERS overlay is asked: 0 user list, 2 EA show, 3 EA apply
ea_num      .byte 0         ; the account EA works on
ea_res      .byte 0         ; 0 ok, 1 the overlay left a message in v108
ovl_cur     .byte $FF       ; the slot that is in the window ($FF: none)
ovl_want    .byte 0
ovl_nodisk  .byte 0         ; 1 while a caller can be in a command: no overlay file may be read then
reu_ready   .byte 0         ; 1 once the REU is known to be there
ovl_inreu   .fill OVL_SLOTS, 0
ovl_llo     .fill OVL_SLOTS, 0
ovl_lhi     .fill OVL_SLOTS, 0
ovl_names   .text "SETUP.OVL"
            .fill 16-9, 0
            .text "SHA.OVL"
            .fill 16-7, 0
            .text "USERS.OVL"
            .fill 16-9, 0
            .text "INIT.OVL"
            .fill 16-8, 0
            .text "REG.OVL"
            .fill 16-7, 0
s_unavail   .text "Not available right now.", 0     ; (must fit a 32 byte string slot)
s_ovlbad    .text 13, "Module missing or not for this build (MODULES)", 13, 0
