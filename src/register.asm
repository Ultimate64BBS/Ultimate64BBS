; register.asm - new users: "New" at the user name prompt, and the logon checks
;
; A caller types New instead of a user name. Until the sysop has registered nobody may
; (the sysop is user #1: F8 on the console starts it); then the board asks for a name,
; a password and the password again. Passwords are never kept: only a salted SHA-256.
; The caller's typing goes through the same line editor as everything else; the
; prompts are screens (menu/CACHED.ASC: NEWUSER, NEWPASS, NEWAGAIN, ...).

rg_name     .fill 6 * 17, 0     ; the name chosen so far, per node (like lbuf)
rg_pw       .fill 6 * 17, 0     ; the first password typed, per node, ASCII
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

; pw_from_lbuf: the typed line into ur_pw, as ASCII
pw_from_lbuf:
        jsr lb_base
        tax
        lda #0
        sta ur_t
_l      lda lbuf,x
        beq _e
        jsr to_ascii            ; (keeps X)
        ldy ur_t
        sta ur_pw,y
        inc ur_t
        inx
        bne _l
_e      ldy ur_t
        lda #0
        sta ur_pw,y
        rts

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

; The name typed after New
reg_name:
        ldx cur
        lda llen,x
        cmp #3
        bcc _bad                ; at least three characters
        jsr norm_name
        jsr is_new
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
        ldx #B_RES
        jmp start_screen
_taken  lda #SCR_NEWTAKEN
        ldx #B_RES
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
        ldx #B_RES
        jmp start_screen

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
        ldx #B_RES
        jmp start_screen
_full   lda #SCR_NEWFULL
        ldx #B_RES
        jmp start_screen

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
