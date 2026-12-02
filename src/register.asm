; register.asm - new users: "New" at the user name prompt, and the logon checks
;
; A caller types New instead of a user name. Until the sysop has registered nobody may
; (the sysop is user #1: F8 on the console starts it); then the board asks for a name,
; a password and the password again. Passwords are never kept: only a salted SHA-256.
; The caller's typing goes through the same line editor as everything else; the
; prompts are screens (menu/MODULE.TXT: NEWUSER, NEWPASS, NEWAGAIN, ...).

; (rg_name and rg_pw, per node, are RAM at $B000 declared in board.asm)
n_uidx      .fill 6, 0          ; the user number the name typed at the logon matched, 0 none

; is_new: C=1 when the typed line is New (any case)
is_new:
        jsr lb_base
        tax
        lda lbuf,x
        and #$DF
        cmp #'N'
        bne _no
        lda lbuf+1,x
        and #$DF
        cmp #'E'
        bne _no
        lda lbuf+2,x
        and #$DF
        cmp #'W'
        bne _no
        lda lbuf+3,x
        bne _no
        sec
        rts
_no     clc
        rts

; all_digits: C=1 when the typed line is one or more digits only (that is an account number, not a handle)
all_digits:
        jsr lb_base
        tax
        lda lbuf,x
        beq _no
_d      lda lbuf,x
        beq _yes
        cmp #'0'
        bcc _no
        cmp #'9' + 1
        bcs _no
        inx
        bne _d
_no     clc
        rts
_yes    sec
        rts

; ur_from_lbuf: the typed line into ur_name
ur_from_lbuf:
        jsr lb_base
        tax
        ldy #0
_c      lda lbuf,x
        sta ur_name,y
        beq _e
        inx
        iny
        cpy #16
        bcc _c
        lda #0
        sta ur_name,y
_e      rts

; pw_from_lbuf: the typed line into ur_pw, as ASCII in capitals: passwords do not tell capitals from small letters (as on C-Net;
; a PETSCII caller types small letters where an ANSI caller types capitals)
; ascii_from_lbuf: the same, letters as typed (EU's text)
pw_from_lbuf:
        lda #1
        .byte $2C
ascii_from_lbuf:
        lda #0
        sta pw_uc
        jsr lb_base
        tax
        lda #0
        sta ur_t
_l      lda lbuf,x
        beq _e
        jsr to_ascii            ; (keeps X)
        ldy pw_uc
        beq _kp
        cmp #'a'
        bcc _kp
        cmp #'z'+1
        bcs _kp
        and #$DF
_kp     ldy ur_t
        sta ur_pw,y
        inc ur_t
        inx
        bne _l
_e      ldy ur_t
        lda #0
        sta ur_pw,y
        rts

pw_uc       .byte 0

; copy_handle: ur_name as the name of node cur's caller
copy_handle:
        jsr lb_base
        tax
        ldy #0
_c      lda ur_name,y
        sta bi_handle,x
        sta bi_real,x
        beq _e
        inx
        iny
        cpy #16
        bcc _c
        lda #0
        sta bi_handle,x
        sta bi_real,x
_e      rts

; The password at the logon: accepted or the failure screen. C=0 accepted
logon_check:
        ldx cur
        lda n_uidx,x
        beq _no
        jsr pw_from_lbuf
        ldx cur
        lda n_uidx,x
        sta ur_idx
        jsr ur_get
        jsr ur_check
        bcs _no
        ldx #0                  ; the name as the user chose it
_n      lda ur_rec+UR_NAME,x
        sta ur_name,x
        beq _h
        inx
        cpx #16
        bcc _n
        lda #0
        sta ur_name,x
_h      jsr copy_handle
        jsr ur_touch
        clc
        rts
_no     sec
        rts
