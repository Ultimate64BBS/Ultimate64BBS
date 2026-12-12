; ovl_setup.asm - the console setup menu (F3 and the first run), an overlay (see overlay.md)
;
; Assembled for OVL_BASE and loaded into the overlay window by ovl_call. It uses the core's
; variables and routines by name (build/core.inc, made from the core build by scripts/ovl.py),
; so it is only good for the build it was made with: the header carries that build number.
;
; Entry: setup_entry (ovl_op 0 = cfg_menu: C=0 settings saved, C=1 left without saving; 1 = draw_box, 2 = show, 3 = show_file,
; 4-6 = the F2 View, viewui.asm).

        .enc "none"
OVL_BASE = $E000
CF_FIELDS = 5           ; as in config.asm
        * = OVL_BASE
        .text "OV"
        .word BUILD             ; the core build this was made for
        jmp setup_entry         ; OVL_BASE+4: the entry point

print   .macro
        lda #<\1
        ldy #>\1
        jsr print_str
.endm

; SETUP.OVL: ovl_op 7 the REU check at start-up (ovl_reudet.inc), 8 write the settings files (the first start after an update: the old file is converted).
; The console status screen and the F2 View are STATUS.OVL (they were here).
setup_entry:
        lda ovl_op
        cmp #7
        beq reu_detect          ; 7: the REU check at start-up (ovl_reudet.inc)
        jmp save_op             ; 8: write the settings files

save_op:
        lda #0
        sta ovl_op
        sta cf_ex
        lda cf_read             ; the file was read: this is the first run of a board (no PROFILE yet), the file is kept and added to
        bne _go
        jsr dos_dir_root
        bcs _go
        lda #6                  ; a settings file that is there but could not be read is never written over: wait for it
        sta cf_try
_t      lda #DA_READ
        ldx #<n_cfg
        ldy #>n_cfg
        jsr dos_open
        bcc _ex
        lda JIFFY
        sta cf_a
_w      lda JIFFY
        sec
        sbc cf_a
        cmp #30
        bcc _w
        dec cf_try
        bne _t
_go     jsr cfg_save
        rts
_ex     jsr dos_close
        inc cf_ex
        rts


; ---- save: the machine file /FLASH/CONFIG/U64BBS.CFG (SYSDIR, PROFILE) and the profile's BBS.CFG (NAME, HOST, PORT); C=0 saved and read back ----
        .include "cfgsave.inc"

cfg_save
        jsr dos_dir_root        ; the machine file: SYSDIR, PROFILE, HOST, PORT, RELAY, TELNET, SSH (other lines stay)
        bcs _fail
        lda #<n_cfg
        ldy #>n_cfg
        jsr kv_load
        ldy #0
_m      sty cf_y
        ldx ms_ord,y
        bmi _md
        jsr kv_field
        bcs _fail
        ldy cf_y
        iny
        bne _m
_md     lda #<n_cfg
        ldy #>n_cfg
        jsr cf_wr
        bcs _fail
        jsr cf_roots            ; the folders as they are now saved
        lda cf_prof
        beq _nb                 ; no board yet: no profile folder either
        lda #<n_prof            ; the profile's own file: its folder is made when it is not there
        ldy #>n_prof
        jsr dos_dir
        bcc _in
        lda #<n_prof
        ldy #>n_prof
        jsr dos_mkdir
        lda #<n_prof
        ldy #>n_prof
        jsr dos_dir
        bcs _fail
_in     lda #<n_pcfg            ; NAME (the board's other keys stay)
        ldy #>n_pcfg
        jsr kv_load
        ldx #0
        jsr kv_field
        bcs _fail
        lda #<n_pcfg
        ldy #>n_pcfg
        jsr cf_wr
        bcs _fail
_nb     lda #0
        sta cf_old
        clc
        rts
_fail   sec
        rts

ms_ord  .byte 3, 4, 1, 2, 6, 7, 8, 9, $FF
cf_y    .byte 0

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

        .include "ovl_reudet.inc"
