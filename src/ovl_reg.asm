; ovl_reg.asm - registering a new user and changing a password, an overlay (see docs/overlay.md)
;
; Entered by reg_ovl in board.asm with ovl_op = OP_REGNAME, OP_REGPASS, OP_REGAGAIN (a caller who typed New) or
; OP_PWOLD, OP_PWNEW, OP_PWAGAIN (PW). The data (rg_name, rg_pw, the lines being typed) stays in the core.

        .enc "none"
OP_REGNAME  = 10
OP_REGPASS  = 11
OP_REGAGAIN = 12
OP_PWOLD    = 13
OP_PWNEW    = 14
OP_PWAGAIN  = 15
        .include "states.asm"
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD             ; the core build this was made for
        jmp reg_entry           ; OVL_BASE+4: the entry point

reg_entry:
        jsr _go
        clc                     ; carry set means "overlay missing" to reg_ovl: the routines leave any carry
        rts
_go     lda ovl_op
        sec
        sbc #OP_REGNAME
        asl a
        tax
        lda reg_tab+1,x
        pha
        lda reg_tab,x
        pha
        rts                     ; (jumps to the routine: the table holds address - 1)
reg_tab .word reg_name-1, reg_pass-1, reg_again-1, pw_old-1, pw_new-1, pw_again-1

; The name typed after New
reg_name:
        ldx cur
        lda llen,x
        cmp #3
        bcc _bad                ; at least three characters
        jsr norm_name
        jsr is_new
        bcs _bad
        jsr all_digits          ; a number is an account number at logon, not a name
        bcs _bad
        jsr ur_from_lbuf
        jsr ur_find
        bcc _taken
        jsr lb_base
        tax
        ldy #0
_c      lda lbuf,x
        sta rg_name,x
        inx
        iny
        cpy #17
        bcc _c
        lda #SCR_NEWPASS
        ldx #B_RPS
        jmp start_screen
_bad    lda #SCR_NEWNAME
        jmp reg_nfail
_taken  lda #SCR_NEWTAKEN
reg_nfail:
        pha                     ; a handle that will not do counts as a try; the third ends the call (B_RES)
        ldx cur
        inc tries,x
        pla
        ldx #B_RES
        jmp start_screen

; reg_retry: A = the message screen (it ends with "Choose a password"): a password that will not do counts as a
; try, the handle stays; the third ends the call
reg_retry:
        pha
        ldx cur
        inc tries,x
        lda tries,x
        cmp #3
        pla
        bcc _again
        lda #SCR_BYE
        ldx #B_BYE
        jmp start_screen
_again  ldx #B_RPS
        jmp start_screen

; The first password
reg_pass:
        ldx cur
        lda llen,x
        cmp #4
        bcc _short
        jsr pw_from_lbuf
        jsr lb_base
        tax
        ldy #0
_c      lda ur_pw,y
        sta rg_pw,x
        inx
        iny
        cpy #17
        bcc _c
        lda #SCR_NEWAGAIN
        ldx #B_RCS
        jmp start_screen
_short  lda #SCR_NEWSHORT
        jmp reg_retry

; The password again: the same, then the user is made
reg_again:
        jsr pw_from_lbuf
        jsr lb_base
        tax
        ldy #0
_c      lda ur_pw,y
        cmp rg_pw,x
        bne _miss
        inx
        iny
        cpy #17
        bcc _c
        jsr lb_base             ; the name chosen
        tax
        ldy #0
_n      lda rg_name,x
        sta ur_name,y
        inx
        iny
        cpy #17
        bcc _n
        jsr ur_add
        php                     ; C=1: no room (the log call must not change that)
        lda #<ev_new
        ldy #>ev_new
        jsr log_event
        plp
        bcs _full
        jsr lb_base             ; the password is gone from memory
        tax
        ldy #17
        lda #0
_w      sta rg_pw,x
        inx
        dey
        bne _w
        ldx cur
        lda ur_n
        sta n_uidx,x
        jsr copy_handle
        lda #SCR_NEWDONE
        ldx #B_RDS
        jmp start_screen
_miss   jsr lb_base
        tax
        ldy #17
        lda #0
_w2     sta rg_pw,x
        inx
        dey
        bne _w2
        lda #SCR_NEWMISS
        jmp reg_retry
_full   lda #SCR_NEWFULL
        ldx #B_RES
        jmp start_screen


pw_old:
        ldx cur
        lda llen,x
        bne _t
        jmp olm_cancel
_t      jsr pw_from_lbuf
        ldx cur
        lda n_uidx,x
        sta ur_idx
        jsr ur_get
        jsr ur_check
        bcs _bad
        ldx cur
        lda #B_PWN
        sta n_ean,x
        lda #SCR_PWNEW
        ldx #B_EAS
        jmp start_screen
_bad    lda #<s_pwbad
        ldy #>s_pwbad
        jsr put_v108
        jmp ea_show_msg

pw_new:
        ldx cur
        lda llen,x
        cmp #4
        bcs _ok
        lda #<s_pwshort
        ldy #>s_pwshort
        jsr put_v108
        jmp ea_show_msg
_ok     jsr pw_from_lbuf
        jsr lb_base
        tax
        ldy #0
_c      lda ur_pw,y
        sta rg_pw,x
        inx
        iny
        cpy #17
        bcc _c
        ldx cur
        lda #B_PWA
        sta n_ean,x
        lda #SCR_PWAGAIN
        ldx #B_EAS
        jmp start_screen

pw_again:
        jsr pw_from_lbuf
        jsr lb_base
        tax
        ldy #0
_c      lda ur_pw,y
        cmp rg_pw,x
        bne _diff
        inx
        iny
        cpy #17
        bcc _c
        jsr pw_wipe
        ldx cur
        lda n_uidx,x
        sta ur_idx
        jsr ur_setpw
        lda #<s_pwdone
        ldy #>s_pwdone
        bcc _m
        lda #<s_pwnone
        ldy #>s_pwnone
_m      jsr put_v108
        jmp ea_show_msg
_diff   jsr pw_wipe
        lda #<s_pwdiff
        ldy #>s_pwdiff
        jsr put_v108
        jmp ea_show_msg

; pw_wipe: the first password typed is gone from memory
pw_wipe:
        jsr lb_base
        tax
        ldy #17
        lda #0
_w      sta rg_pw,x
        inx
        dey
        bne _w
        rts

