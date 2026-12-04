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
OP_REGFROM  = 16
OP_EUASK    = 17
OP_EUSAVE   = 18
OP_EAPROF   = 19
OP_REAL     = 20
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
reg_tab .word reg_name-1, reg_pass-1, reg_again-1, pw_old-1, pw_new-1, pw_again-1, reg_from-1, eu_ask-1, eu_save-1, ea_prof-1, ea_real-1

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


; ---- the profile of a user: LOCAL/DATA/PROFILE/NNN.TXT (NNN = the account number, three digits) ----
; Plain text, four lines in this order: where he is from (city, state: the "From" column of WHO), his banner (one line
; shown under his name in WHO), his real name, his email. Written when the user registers (only "from" is asked for) and
; when he changes it with EU; read only when something shows it, so none of it stays in RAM. Disk space is not a
; concern, RAM is. pr_l holds the four lines while the overlay works (48 bytes each, zero ended); it lives in the overlay
; window, which every other overlay shares.
n_pdir      .text "LOCAL/DATA/PROFILE", 0
rr_name     .text "000.TXT", 0
pr_off      .byte 0, 48, 96, 144
pr_ls       .byte 0
pr_c        .byte 0
pr_n        .byte 0
pr_ln       .byte 0
pr_acc      .byte 0
pr_sp       .word 0
s_lfrom     .null "From"
s_lbanner   .null "Banner"
s_lname     .null "Real name"
s_lemail    .null "Email"
lab_lo      .byte <s_lfrom, <s_lbanner, <s_lname, <s_lemail
lab_hi      .byte >s_lfrom, >s_lbanner, >s_lname, >s_lemail

; pr_fname: A = the account number -> rr_name "NNN.TXT"
pr_fname:
        ldx #0
_d      sec
        sbc #100
        bcc _d1
        inx
        bcs _d
_d1     adc #100
        pha
        txa
        clc
        adc #'0'
        sta rr_name
        pla
        ldx #0
_d2     sec
        sbc #10
        bcc _d3
        inx
        bcs _d2
_d3     adc #10
        pha
        txa
        clc
        adc #'0'
        sta rr_name+1
        pla
        clc
        adc #'0'
        sta rr_name+2
        rts

; pr_dir: into LOCAL/DATA/PROFILE (made when it is not there). C=1: no folder
pr_dir:
        jsr ur_enter            ; LOCAL/DATA is there (made when it was not)
        lda #<n_pdir
        ldy #>n_pdir
        jsr dos_mkdir           ; (fails when it exists: nothing to do about that)
        lda #<n_pdir
        ldy #>n_pdir
        jmp dos_dir

; pr_load: A = the account number -> pr_l, the four lines (empty when there is no file)
pr_load:
        pha
        ldx #191
        lda #0
_z      sta pr_l,x
        dex
        cpx #255
        bne _z
        pla
        jsr pr_fname
        jsr pr_dir
        bcs _r
        lda #DA_READ
        ldx #<rr_name
        ldy #>rr_name
        jsr dos_open
        bcs _r
        lda #200
        ldx #0
        jsr dos_read            ; (the bytes are in uci_resp)
        lda #0
        sta pr_ls
        sta pr_c
        ldy #0
_p      cpy uci_resp_len
        bcs _end
        lda uci_resp,y
        iny
        cmp #10
        beq _nl
        cmp #13
        beq _p
        ldx pr_c
        cpx #47
        bcs _p                  ; (a longer line is cut)
        pha
        txa
        clc
        adc pr_ls
        tax
        pla
        sta pr_l,x
        inc pr_c
        bne _p
_nl     lda pr_ls
        clc
        adc #48
        sta pr_ls
        cmp #192
        bcs _end
        lda #0
        sta pr_c
        beq _p
_end    jmp dos_close
_r      rts

; pr_save: A = the account number: pr_l is written as the file (the four lines, each ended by CR LF)
pr_save:
        pha
        lda #0
        sta pr_ls
        tay
_line   ldx pr_ls
_ch     lda pr_l,x
        beq _eol
        sta pr_out,y
        iny
        inx
        bne _ch
_eol    lda #13
        sta pr_out,y
        iny
        lda #10
        sta pr_out,y
        iny
        lda pr_ls
        clc
        adc #48
        sta pr_ls
        cmp #192
        bcc _line
        sty pr_n
        pla
        jsr pr_fname
        jsr pr_dir
        bcs _r
        lda #DA_CREATE
        ldx #<rr_name
        ldy #>rr_name
        jsr dos_open
        bcs _r
        lda #<pr_out
        sta dos_dp
        lda #>pr_out
        sta dos_dp+1
        lda pr_n
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        jmp dos_close
_r      rts

; pr_set: A = the account number, X = the line (0-3), ZP_STR = the new text (zero ended, 47 characters at most)
pr_set:
        stx pr_ln
        sta pr_acc
        lda ZP_STR              ; (the file calls below use ZP_STR too)
        sta pr_sp
        lda ZP_STR+1
        sta pr_sp+1
        lda pr_acc
        jsr pr_load
        lda pr_sp
        sta ZP_STR
        lda pr_sp+1
        sta ZP_STR+1
        ldx pr_ln
        lda pr_off,x
        tax
        ldy #0
_c      lda (ZP_STR),y
        sta pr_l,x
        beq _d
        inx
        iny
        cpy #47
        bcc _c
        lda #0
        sta pr_l,x
_d      lda pr_acc
        jmp pr_save

; reg_from: the line typed (where he is from, may be empty) -> line 1 of the profile file of account n_uidx
reg_from:
        ldx cur
        lda n_uidx,x
        beq _r                  ; no account number: nothing to attach it to
        jsr norm_name           ; ASCII, first letter a capital
        jsr ur_from_lbuf        ; -> ur_name (16 characters at most)
        lda ur_name
        beq _r                  ; an empty line: no file
        lda #<ur_name
        sta ZP_STR
        lda #>ur_name
        sta ZP_STR+1
        ldx cur
        lda n_uidx,x
        ldx #0
        jmp pr_set
_r      rts

; eu_ask: EU (or EA), field n_ea (1 from, 2 banner, 3 real name, 4 email) of account n_eup: v108 = its name, v109 = what it is now
eu_ask:
        ldx cur
        lda n_eup,x
        jsr pr_load
        ldx cur
        ldy n_ea,x
        dey
        lda lab_lo,y
        sta ZP_STR
        lda lab_hi,y
        sta ZP_STR+1
        ldy #0
_v8     lda (ZP_STR),y
        sta bi_gstr + 8 * 32,y
        beq _v9
        iny
        bne _v8
_v9     ldx cur
        lda n_ea,x
        sec
        sbc #1
        ldy #9
        lda #31
        sta pr_cap
        lda n_ea,x              ; (A is the line: the same as before)
        sec
        sbc #1
        jmp pr_cpv

; pr_cpv: A = the profile line (0-3), Y = the MCI string variable: its text (31 characters at most) into the variable
pr_cpv:
        tax
        lda pr_off,x
        pha
        lda #0
        sta ZP_RG
        sty pr_c
        tya                     ; the variable's address: bi_gstr + y * 32
        lsr a
        lsr a
        lsr a
        clc
        adc #>bi_gstr
        sta ZP_RG+1
        lda pr_c
        asl a
        asl a
        asl a
        asl a
        asl a
        sta ZP_RG
        pla
        tax
        ldy #0
_v      lda pr_l,x
        sta (ZP_RG),y
        beq _d
        inx
        iny
        cpy pr_cap
        bcc _v
        lda #0
        sta (ZP_RG),y
_d      rts
pr_cap  .byte 31

; ea_prof (OP_EAPROF): the EA table of account n_ea: v112 from, v113 banner, v114 real name, v115 email
ea_prof:
        ldx cur
        lda n_ea,x
        jsr pr_load
        lda #0
        sta pr_n
_a      lda #25                 ; (a value that fits half a line of 80 columns, and a line of 40 after its label)
        ldx pr_n
        cpx #1
        bne _c
        lda #31                 ; the banner: v113 and the rest in v116
_c      sta pr_cap
        lda pr_n
        clc
        adc #12
        tay
        lda pr_n
        jsr pr_cpv
        inc pr_n
        lda pr_n
        cmp #4
        bcc _a
        ldy #0                  ; the banner's characters 31 to 46 go to v116
_b      lda pr_l + 48 + 31,y
        sta bi_gstr + 16 * 32,y
        beq _e
        iny
        cpy #16
        bcc _b
        lda #0
        sta bi_gstr + 16 * 32,y
_e      rts

; ea_real (OP_REAL): v2 (bi_real) of node cur's caller = the first 16 characters of his real name in his profile, his handle without one
ea_real:
        ldx cur
        lda n_uidx,x
        beq _r
        jsr pr_load
        jsr lb_base
        tax
        ldy #0
        lda pr_l + 96
        beq _h
_n      lda pr_l + 96,y
        sta bi_real,x
        beq _r
        inx
        iny
        cpy #16
        bcc _n
        lda #0
        sta bi_real,x
_r      rts
_h      ldy #17
_hc     lda bi_handle,x
        sta bi_real,x
        inx
        dey
        bne _hc
        rts

; eu_save: EU: the value typed for field n_ea. Empty keeps the line, a minus clears it.
eu_save:
        ldx cur
        lda n_ea,x
        cmp #2
        bcs _bn
        jsr ascii_from_lbuf     ; where he is from: lbuf as ASCII in ur_pw (letters as typed)
        lda #<ur_pw
        sta ZP_STR
        lda #>ur_pw
        sta ZP_STR+1
        jmp _go
_bn     jsr om_base             ; the banner: omsg, ASCII and zero ended
        clc
        adc #<omsg
        sta ZP_STR
        lda #>omsg
        adc #0
        sta ZP_STR+1
_go     ldy #0
        lda (ZP_STR),y
        beq _keep               ; Enter: nothing changes
        cmp #'-'
        bne _set
        iny
        lda (ZP_STR),y
        bne _set0               ; "-" alone clears, "-x" is a text
        lda #<s_empty
        sta ZP_STR
        lda #>s_empty
        sta ZP_STR+1
        bne _set
_set0   dey
_set    ldx cur
        lda n_ea,x
        sec
        sbc #1
        tax
        ldx cur
        ldy n_ea,x
        dey
        tya
        tax
        ldy cur
        lda n_eup,y
        jsr pr_set
        ldx cur
        lda n_ea,x
        cmp #3
        bne _keep               ; (his own real name is v2: shown at once)
        lda n_eup,x
        cmp n_uidx,x
        bne _keep
        jmp ea_real
_keep   rts
s_empty     .byte 0
pr_l        .fill 192, 0
pr_out      .fill 200, 0

; (these words were in the core)
s_pwbad     .text "That is not your password.", 0
s_pwshort   .text "At least 4 characters.", 0
s_pwdiff    .text "The two do not match.", 0
s_pwdone    .text "Password changed.", 0
s_pwnone    .text "That account is deleted.", 0
