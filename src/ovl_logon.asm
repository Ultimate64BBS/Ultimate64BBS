; ovl_logon.asm - LOGON.OVL: the user name and the password of a logon (moved out of the core on 2026-12-15 to free about 200 bytes)
;
; line_key (board.asm) calls this when the line typed in B_LUSER (ovl_op 1: the handle, New, an account number) or B_LPASS (ovl_op 2: the password) is complete.
; A good password goes on in the core (logon_accept). The registration (REG.OVL) and the screens are started from here with a jump or a call, as they were.

        .enc "none"
        .include "states.asm"
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp lo_entry

lo_acc  jmp logon_accept        ; (the password was right, or nobody is registered yet)

lo_entry
        ldx cur
        lda ovl_op
        cmp #2
        beq _pw
_user   lda llen,x
        bne _name
        inc tries,x             ; a user name is required: three empty tries and they are logged off
        lda tries,x
        cmp #3
        bcc _again
        inc tries,x             ; 4: the feedback offer follows the reminder
        jsr dc_nl
        lda #SCR_FBHINT
        ldx #B_RES
        jmp start_screen
_again  jsr dc_nl               ; a blank line between the tries
        jmp begin_login
_name   jsr norm_name           ; first letter capital
        jsr is_new
        bcc _known
        lda ur_n                ; New: only once the sysop has registered (at the console: he registers first)
        bne _newok
        lda cur
        bne _closed
_newok  ldx cur
        lda #4                  ; the banner of New (NEWUSER.ASC in NEWUSER) first, then the handle is asked (welcome_next)
        sta n_wel,x
        jsr dc_nl               ; the typed New ends its line (B_LUSER is not echoed), the screen starts with ^Yn1
        lda #OP_REGBAN          ; (REG.OVL puts the BBS name in v110, then shows NEWUSER.ASC)
        sta ovl_op
        lda #OVL_REG
        jmp ovl_call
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
        lda #5                  ; locked: say so, then hang up
        sta tries,x
        lda #SCR_LOCKED
        ldx #B_RES
        jmp start_screen
_askpw  lda #SCR_PASS
        ldx #B_PWS
        jmp start_screen
_pw     ldx cur                 ; the Enter is echoed first: the password check takes a moment and the cursor must not seem stuck
        lda #<s_crlf
        ldy #>s_crlf
        jsr node_puts
        lda ur_n                ; nobody registered yet: any password will do
        beq lo_acc
        jsr logon_check
        bcc lo_acc
        jsr lock_fail
        lda #<ev_badpw
        ldy #>ev_badpw
        jsr log_event
        ldx cur
        inc tries,x             ; wrong: three tries per call
        lda #OP_BADPW           ; the message, and (REG.OVL) the security question when the account has one
        jmp reg_ovl
