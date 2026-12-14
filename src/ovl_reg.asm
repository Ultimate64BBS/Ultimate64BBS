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
OP_BADPW    = 21            ; a wrong password at logon: the message, and the security question when the account has one
OP_SQ       = 22            ; SECQ: the caller sets or removes his security question
OP_QSET     = 23            ; the question was typed (B_RQ)
OP_ASET     = 24            ; its answer was typed (B_RA)
OP_FANS     = 25
OP_KEY      = 26            ; a key while a Y/N question is open (the editor hands it over: mode 3)
OP_REGUN    = 27            ; the username typed at registration
OP_REGBAN   = 28            ; the banner of New: v110 = the BBS name, then NEWUSER.ASC
ED_ST       = $EE00
ED_BANK     = 12
e_mode      = ED_ST+0
e_step      = ED_ST+$92
e_ovl       = ED_ST+$95
PG_SQ       = $40           ; the pending sign-up in the state page: the question record (64 bytes),
PG_NAME     = $A0           ; the handle (17),
PG_PW       = $B1           ; the password (17),
PG_UN       = $D3           ; his username (36)
PG_FROM     = $C2           ; where he is from (17)            ; the answer to the question at a failed logon (B_FQ)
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
reg_tab .word reg_name-1, reg_pass-1, reg_again-1, pw_old-1, pw_new-1, pw_again-1, reg_from-1, eu_ask-1, eu_save-1, ea_prof-1, ea_real-1, rg_badpw-1, rg_sqstart-1, rg_qset-1, rg_aset-1, rg_fans-1, rg_key-1, reg_un-1, reg_ban-1

; The name typed after New
reg_name:
        ldx cur
        lda llen,x
        beq reg_end             ; Enter alone: he does not want to sign up after all (goodbye)
        cmp #3
        bcc _bad                ; at least three characters
        jsr norm_name
        jsr is_new
        bcs _bad
        jsr all_digits          ; a number is an account number at logon, not a name
        bcs _bad
        jsr ur_from_lbuf
        jsr un_taken            ; a handle or username of an account (a deleted one too) can not be taken again
        bcc _taken
        lda #<s_sysop           ; and Sysop is nobody's handle
        ldx #>s_sysop
        ldy #6
        jsr ur_cmp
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
        jsr ky_zero             ; the pending page starts here: the handle, then the username, then the password
        jsr lb_base
        tax
        ldy #0
_c2     lda rg_name,x
        sta ED_ST + PG_NAME,y
        inx
        iny
        cpy #17
        bcc _c2
        jsr pg_put
        ldx cur
        lda #5
        sta n_wel,x
        lda #SCR_NEWREAL        ; the username next (before the password)
        ldx #B_RDS
        jmp start_screen
_bad    lda #SCR_NEWNAME
        jmp reg_nfail
_taken  lda #SCR_NEWTAKEN
reg_nfail:
        pha                     ; a handle that will not do counts as a try: the handle is asked again (the caller stays in New)
        ldx cur                 ; and the fifth failed try of a call (the logon's too) ends it
        inc tries,x
        lda tries,x
        cmp #5
        pla
        bcs reg_end
        ldx #B_RNS
        jmp start_screen
reg_end lda #SCR_BYE
        ldx #B_BYE
        jmp start_screen

; reg_retry: A = the message screen (it ends with "Choose a password"): a password that will not do counts as a
; try, the handle stays; the fifth ends the call
reg_retry:
        pha
        ldx cur
        inc tries,x
        lda tries,x
        cmp #5
        pla
        bcs reg_end
        ldx #B_RPS
        jmp start_screen

; The first password
reg_pass:
        ldx cur
        lda llen,x
        beq reg_end             ; Enter alone: goodbye
        cmp #8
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
        ldx cur
        lda llen,x
        bne _go
        jsr pw_wipe             ; Enter alone: goodbye (the first password is gone from memory)
        jmp reg_end
_go     jsr pw_from_lbuf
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
        jsr pg_get              ; the pending page (handle, username): the password joins it (REU), the account is made
        jsr lb_base             ; when he has answered "Is this correct?" with Y (rv_commit)
        tax
        ldy #0
_n      lda rg_name,x
        sta ED_ST + PG_NAME,y
        lda ur_pw,y
        sta ED_ST + PG_PW,y
        inx
        iny
        cpy #17
        bcc _n
        jsr pg_put
        jsr pw_wipe             ; the password is gone from the core
        ldx cur
        lda #0
        sta n_uidx,x            ; (no account yet)
        sta n_wel,x             ; (the banner of New is over)
        jmp sq_signup           ; the security question (it ends with "Where are you from?", then the review)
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
        jmp rg_say

pw_new:
        ldx cur
        lda llen,x
        cmp #8
        bcs _ok
        lda #<s_pwshort
        ldy #>s_pwshort
        jmp rg_say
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
        bcs _gone
        ldx cur
        lda n_in,x
        bne _done
        ldx #0                  ; (what logon_check does when the password is right: the handle as he chose it, one more call)
_nm     lda ur_rec+UR_NAME,x
        sta ur_name,x
        beq _hn
        inx
        cpx #16
        bcc _nm
        lda #0
        sta ur_name,x
_hn     jsr copy_handle
        jsr ur_touch
        jmp logon_accept        ; a password set after the security question at logon: he is logged on now
_done   lda #<s_pwdone
        ldy #>s_pwdone
        jmp rg_say
_gone   lda #<s_pwnone
        ldy #>s_pwnone
        jmp rg_say
_diff   jsr pw_wipe
        lda #<s_pwdiff
        ldy #>s_pwdiff
        jmp rg_say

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


; ---- the profile of a user: the last 192 bytes of his 256 byte record in the REU (bank RB_USERS, record n at n * 256) ----
; pr_l is those bytes (record offsets 64-255): 0-35 username (35 characters and a zero), 36-62 from, 63-89 banner (26 characters and a
; zero each), the rest spare. Written when the user registers (only "from" is asked for) and when he changes it with EU; the
; file of the account (USERLIST.BIN) is written too. LOCAL/USERS/NNN only keeps the mail and the security question now.
n_usr       .null "PROF/USERS"
n_udir      .null "PROF/USERS/000"
n_sfile     .null "SECQ.SEQ"
pr_off      .byte 36, 63, 0, 150            ; the lines: from, banner, username, (email: gone, an empty line)
pr_lim      .byte 26, 26, 35, 0
pr_ln       .byte 0
pr_acc      .byte 0
pr_sp       .word 0
pr_c        .byte 0
pr_n        .byte 0
s_lfrom     .null "From"
s_lbanner   .null "Banner"
s_lname     .null "Username"
s_lemail    .null ""
lab_lo      .byte <s_lfrom, <s_lbanner, <s_lname, <s_lemail
lab_hi      .byte >s_lfrom, >s_lbanner, >s_lname, >s_lemail

; pr_fname: A = the account number -> its three digits in n_udir
pr_fname:
        ldx #'0'
_d      cmp #100
        bcc _d1
        sbc #100
        inx
        bne _d
_d1     stx n_udir+11
        ldx #'0'
_d2     cmp #10
        bcc _d3
        sbc #10
        inx
        bne _d2
_d3     stx n_udir+12
        adc #'0'                ; (carry is clear here)
        sta n_udir+13
        rts

; ud_enter: A = the account number -> into LOCAL/USERS/NNN, the folder of the account (made when it is not there). C=1: no folder
ud_enter:
        pha
        jsr ur_enter            ; LOCAL is there (made when it was not)
        lda #<n_usr
        ldy #>n_usr
        jsr dos_mkdir           ; (fails when it exists: nothing to do about that)
        pla
        jsr pr_fname
        lda #<n_udir
        ldy #>n_udir
        jsr dos_mkdir
        lda #<n_udir
        ldy #>n_udir
        jmp dos_dir

; pr_rest: A = the account number, X = RC_FETCH or RC_STASH: pr_l and the record's bytes 64-255
pr_rest:
        sta reu_off+1
        lda #64
        sta reu_off
        lda #RB_USERS
        sta reu_bank
        lda #<pr_l
        sta reu_c64
        lda #>pr_l
        sta reu_c64+1
        lda #192
        sta reu_len
        lda #0
        sta reu_len+1
        txa
        jmp reu_do
pr_load ldx #RC_FETCH
        bne pr_rest
; pr_save: A = the account number: pr_l into the record, and the file of the account
pr_save sta pr_acc
        ldx #RC_STASH
        jsr pr_rest
        lda pr_acc
        jsr ur_get              ; (the file is written from ur_rec and the REU)
        lda pr_acc
        jmp ur_save_rec

; pr_set: A = the account number, X = the line (0 from, 1 banner, 2 username), ZP_STR = the new text (zero ended)
pr_set:
        stx pr_ln
        sta pr_acc
        lda ZP_STR              ; (the calls below use ZP_STR too)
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
        lda pr_lim,x
        sta pr_n
        tay
        lda pr_off,x
        tax
        lda #0
_z      sta pr_l,x              ; the whole field is cleared first (a shorter text must not leave the end of the old one)
        inx
        dey
        bpl _z
        ldx pr_ln
        lda pr_off,x
        tax
        ldy #0
_c      lda (ZP_STR),y
        sta pr_l,x
        beq _d
        inx
        iny
        cpy pr_n
        bcc _c
        lda #0
        sta pr_l,x
_d      lda pr_acc
        jmp pr_save

; om_ptr: ZP_STR = the line typed in omsg of node cur, zero ended (the states that type into omsg: llen characters)
om_ptr:
        ldx cur
        jsr om_base
        clc
        adc #<omsg
        sta ZP_STR
        lda #>omsg
        adc #0
        sta ZP_STR+1
        ldy llen,x
        lda #0
        sta (ZP_STR),y
        rts

; un_norm: the line at ZP_STR (ASCII) is a username: letters and dots only, a typed space is a dot, runs of dots are one, none at
; either end, one dot at least, 35 characters at most. -> ur_name (zero ended, as typed: capitals stay capitals). C=1: it will not do.
un_norm:
        lda #0
        sta un_o
        tay
        lda #1
        sta un_d                ; (1: the last one is a dot, or nothing yet)
_l      lda (ZP_STR),y
        beq _end
        iny
        cmp #' '
        beq _dot
        cmp #'.'
        beq _dot
        pha
        and #$DF
        sec
        sbc #'A'
        cmp #26
        pla
        bcs _bad
        ldx un_o
        cpx #35
        bcs _bad
        sta ur_name,x
        inc un_o
        lda #0
        sta un_d
        beq _l
_dot    lda un_d
        bne _l
        inc un_d
        ldx un_o
        lda #'.'
        sta ur_name,x
        inc un_o
        bne _l
_end    ldx un_o
        beq _bad
        dex
        lda ur_name,x           ; a dot at the end goes
        cmp #'.'
        beq _t
        inx
_t      lda #0
        sta ur_name,x
        ldy #0                  ; one dot at least
_s      lda ur_name,y
        beq _bad
        iny
        cmp #'.'
        bne _s
        clc
        rts
_bad    sec
        rts
s_sysop .null "Sysop"
un_o    .byte 0
un_d    .byte 0

; un_taken: ur_name is a handle or username of an account, a deleted one too? C=0: yes (ur_idx is it)
un_taken:
        lda #0
        sta ur_dmask
        jsr ur_find
        lda #UF_DELETED
        sta ur_dmask
        rts

; reg_ban (OP_REGBAN): v110 = the BBS name of this board (cf_name), then the banner of New
reg_ban:
        ldx #0
_n      lda cf_name,x
        beq _ne
        sta bi_gstr + 10 * 32,x
        inx
        cpx #24
        bcc _n
_ne     lda #0
        sta bi_gstr + 10 * 32,x
        lda #SCR_NEWBAN
        ldx #B_RDS
        jmp start_screen

; reg_un (OP_REGUN): the username typed at registration (omsg): checked, kept in the pending page; the password is next
reg_un:
        ldx cur
        lda llen,x
        beq _again              ; Enter alone: asks again
        jsr om_ptr
        jsr un_norm
        bcs _again
        jsr un_taken
        bcc _utaken             ; taken
        jsr pg_get
        ldx #35
_c      lda ur_name,x
        sta ED_ST + PG_UN,x
        sta bi_gstr + 11 * 32,x ; (and v111, shown by "Your FidoNet username will be": a variable stops after 32 characters)
        dex
        bpl _c
        jsr pg_put
        lda #SCR_NEWPASS        ; the password is next
        ldx #B_RPS
        jmp start_screen
_utaken lda #SCR_NEWUTAKEN        ; ("already taken: add to it", then the prompt again)
        bne _go2
_again  lda #SCR_NEWREAL
_go2
        ldx #B_RDS
        jmp start_screen

; reg_from: the line typed (where he is from, may be empty) waits in the pending page, then the review
reg_from:
        ldx cur
        jsr norm_name           ; ASCII, first letter a capital
        jsr ur_from_lbuf        ; -> ur_name (16 characters at most)
        jsr pg_get
        ldx #16
_c      lda ur_name,x
        sta ED_ST + PG_FROM,x
        dex
        bpl _c
        lda #0
        sta ED_ST + PG_FROM + 16
        jsr pg_put
        ; (rv_show follows)

; rv_show: the registration review: the screen is cleared and a table shows the handle, where he is from and the
; security question (v108-v110), then "Is this correct?" (typed in B_RQ, n_ask = 4)
rv_show:
        jsr pg_get
        ldx #16
_h      lda ED_ST + PG_NAME,x
        sta bi_gstr + 8 * 32,x
        lda ED_ST + PG_FROM,x
        sta bi_gstr + 9 * 32,x
        dex
        bpl _h
        ldx #30                 ; his username (v111; 31 characters of it)
_u      lda ED_ST + PG_UN,x
        sta bi_gstr + 11 * 32,x
        dex
        bpl _u
        lda #0
        sta bi_gstr + 11 * 32 + 31
        lda #0
        jsr sq_load             ; (the pending question)
        jsr sq_q
        ldx #31
_q      lda sq_rec,x
        sta bi_gstr + 10 * 32,x
        dex
        bpl _q
        lda #0
        sta bi_gstr + 10 * 32 + 31
        lda sq_rec              ; no question: "(none)" is shown
        bne _hq
        ldx #6
_nn     lda s_none,x
        sta bi_gstr + 10 * 32,x
        dex
        bpl _nn
_hq     lda #<n_review
        ldy #>n_review
        jsr sq_say
        ldx cur
        lda #4
        sta n_ask,x
        jmp ky_set

; rg_key (OP_KEY): one key (lc) while a Y/N question is open (ky_set). n_ask 4: the review (Y or Enter, N or Q, other keys are
; ignored); 5: the offer of the security question at logon (Y asks it, any other key is No)
rg_key:
        lda lc                  ; the LF that follows a CR from a telnet client is not an answer
        cmp #10
        beq _ign
        ldx cur
        lda n_ask,x
        cmp #4
        beq _rv
        jsr ky_clr
        lda lc
        and #$5f
        cmp #'Y'
        bne _fno
        jsr ky_say_yes
        ldx cur
        lda #10
        sta n_ask,x
        jmp fy_ask
_fno    jsr ky_say_no
        jmp fy_no
_rv     lda lc
        cmp #$0D                ; Enter: the capital Y of "(Y/n/q)"
        beq rv_commit
        and #$5f
        cmp #'Y'
        beq rv_commit
        cmp #'Q'
        beq _q
        cmp #'N'
        bne _ign
        jsr ky_say_no
        jsr pg_get              ; N: where he is from is cleared (he types it again)
        ldx #16
        lda #0
_z      sta ED_ST + PG_FROM,x
        dex
        bpl _z
        jsr pg_put
        ldx cur
        lda #0
        sta n_ask,x
        lda #<n_redo
        ldy #>n_redo
        jsr sq_say
        lda #<n_newq
        ldy #>n_newq
        jsr sq_say
        jmp sq_type
_ign    rts
_q      jsr ky_clr              ; Q: he leaves, and nothing was made
        lda #<n_fyquit
        ldy #>n_fyquit
        jsr sq_say
        ldx cur
        lda #0
        sta n_ask,x
        jmp reg_end

; rv_commit: Y: the account is made now from what waits in the pending page, with its question and where he is from
rv_commit:
        jsr ky_say_yes
        jsr pg_get
        ldx #16
_c      lda ED_ST + PG_NAME,x
        sta ur_name,x
        lda ED_ST + PG_PW,x
        sta ur_pw,x
        dex
        bpl _c
        jsr ur_add
        php                     ; C=1: no room (the log call must not change that)
        lda #<ev_new
        ldy #>ev_new
        jsr log_event
        plp
        bcs _full
        ldx cur
        lda ur_n
        sta n_uidx,x
        jsr copy_handle
        lda #0
        jsr sq_load
        jsr sq_has
        bcs _nq
        ldx cur
        lda n_uidx,x
        jsr sq_save
_nq     ldx cur                 ; the rest of his record: username and where he is from (the other bytes are zero)
        lda n_uidx,x
        pha
        ldx #191
        lda #0
_z      sta pr_l,x
        dex
        cpx #255
        bne _z
        ldx #35
_un     lda ED_ST + PG_UN,x
        sta pr_l,x
        dex
        bpl _un
        ldx #0
_fr     lda ED_ST + PG_FROM,x
        sta pr_l + 36,x
        beq _fd
        inx
        cpx #16
        bcc _fr
_fd
        pla
        jsr pr_save
        jsr ky_clr
        ldx cur
        lda #0
        sta n_ask,x
        sta n_wel,x
        lda #<n_newdone
        ldy #>n_newdone
        jsr sq_say              ; "You are registered."
        jmp from_done
_full   jsr ky_clr
        lda #SCR_NEWFULL
        ldx #B_RES
        jmp start_screen

; ky_say_yes / ky_say_no: "Yes" or "No" is shown for the key
ky_say_yes:
        lda #<n_fyyes
        ldy #>n_fyyes
        jmp sq_say
ky_say_no:
        lda #<n_fyno
        ldy #>n_fyno
        jmp sq_say

; ky_set: the next key goes to OP_KEY: the editor's state page (in the REU, as MAIL.OVL leaves it for a key) says mode 3,
; this overlay, this op. At the review the page also holds what the new user typed (it is kept); otherwise it is clean.
ky_set:
        ldx cur
        lda n_ask,x
        cmp #4
        bne _z
        jsr pg_get
        jmp _s
_z      jsr ky_zero
_s      lda #3
        sta e_mode
        lda #OP_KEY
        sta e_step
        lda #OVL_REG
        sta e_ovl
        jsr pg_put
        ldx cur
        lda #B_ED
        sta bstate,x
        rts
ky_clr  jsr ky_zero
        jmp pg_put
; pg_get / pg_put: the state page of node cur (ED_ST) from / to the REU
pg_get  lda #RC_FETCH
        bne pg_io
pg_put  lda #RC_STASH
pg_io   pha
        lda cur
        asl a
        asl a
        asl a
        asl a
        asl a
        sta reu_off+1
        lda #0
        sta reu_off
        lda #ED_BANK
        sta reu_bank
        lda #<ED_ST
        sta reu_c64
        lda #>ED_ST
        sta reu_c64+1
        lda #0
        sta reu_len
        lda #1
        sta reu_len+1
        pla
        jmp reu_do
ky_zero ldx #0
        txa
_z      sta ED_ST,x
        inx
        bne _z
        rts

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
_b      lda pr_l + 63 + 31,y
        sta bi_gstr + 16 * 32,y
        beq _e
        iny
        cpy #16
        bcc _b
        lda #0
        sta bi_gstr + 16 * 32,y
_e      ldx cur                 ; v117: the security question (the EU table)
        lda n_ea,x
        jmp sq_v117

; sq_v117: A = the account number: its question (with a question mark) is v117
sq_v117 jsr sq_load
        jsr sq_q
        jsr om_base
        clc
        adc #31
        tay
        ldx #31
_sq     lda sq_rec,x
        sta bi_gstr + 17 * 32,x
        sta omsg,y
        dey
        dex
        bpl _sq
        lda #0
        sta bi_gstr + 17 * 32 + 31
        lda sq_rec              ; v118: the answer (stars) is there when the question is (deleting the question deletes the answer)
        beq _as
        lda #'*'
_as     tay
        ldx #7
_al     tya
        sta bi_gstr + 18 * 32,x
        dex
        bpl _al
        lda #0
        sta bi_gstr + 18 * 32 + 8
        rts

; ea_real (OP_REAL): v2 (bi_real) of node cur's caller = the first 16 characters of his real name in his profile, his handle without one
ea_real:
        ldx cur
        lda n_uidx,x
        beq _r
        jsr pr_load
        jsr lb_base
        tax
        ldy #0
        lda pr_l
        beq _h
_n      lda pr_l,y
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

; eu_save: EU: the value typed for field n_ea (in omsg, ASCII). Empty clears the banner; the other lines are required (kept).
eu_save:
        jsr om_ptr              ; the line: ZP_STR
        ldx cur
        lda n_ea,x
        cmp #3
        bne _nr
        jsr un_norm             ; the username (EA only): letters and dots, one dot at least, and nobody else has it
        bcs _keep
        jsr un_taken
        bcs _free
        ldx cur
        lda ur_idx
        cmp n_eup,x
        bne _keep
_free   lda #<ur_name
        sta ZP_STR
        lda #>ur_name
        sta ZP_STR+1
        ldx cur
        lda n_eup,x
        ldx #2
        jsr pr_set
        ldx cur
        lda n_eup,x
        cmp n_uidx,x
        bne _keep
        jmp ea_real             ; (his own: v2 is shown at once)
_nr     ldy #0
        lda (ZP_STR),y
        bne _set
        ldx cur                 ; an empty line: the banner is cleared, the other lines are required (kept)
        lda n_ea,x
        cmp #2
        bne _keep
        lda #<s_empty
        sta ZP_STR
        lda #>s_empty
        sta ZP_STR+1
_set    ldx cur
        ldy n_ea,x
        dey
        tya
        tax
        ldy cur
        lda n_eup,y
        jsr pr_set
_keep   rts
s_empty     .byte 0
pr_l        .fill 192, 0

; ---- the security question: LOCAL/USERS/NNN/SECQ.SEQ (NNN = the account number), 64 bytes ----
; 0-39 the question (zero ended, 31 characters at most), 40-47 its own salt, 48-63 the first 16 bytes of
; SHA-256(salt + "?" + the answer in capitals). Nothing in the file can be turned back into the answer: the board only
; checks one that is typed. (The question is shown to whoever fails a password for the account: it is not a secret.)
sq_rec      .fill 64, 0
sq_acc      .byte 0
sq_n        .byte 0

; sq_load: A = the account number -> sq_rec (zeros when there is no file). C=1: no file
sq_load:
        pha
        jsr sq_zero
        pla
        bne _fl
        jsr pg_get              ; 0: no account yet, the question waits in the pending page
        ldx #63
_p      lda ED_ST + PG_SQ,x
        sta sq_rec,x
        dex
        bpl _p
        clc
        rts
_fl     jsr ud_enter
        bcs _no
        lda #DA_READ
        ldx #<n_sfile
        ldy #>n_sfile
        jsr dos_open
        bcs _no
        lda #64
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #64
        bne _bad
        ldx #63
_c      lda uci_resp,x
        sta sq_rec,x
        dex
        bpl _c
        jsr dos_close
        clc
        rts
_bad    jsr dos_close
_no     sec
        rts

; sq_save: A = the account number: sq_rec is written as its file
sq_save:
        cmp #0
        bne _fl
        jsr pg_get              ; 0: no account yet, the question waits in the pending page
        ldx #63
_p      lda sq_rec,x
        sta ED_ST + PG_SQ,x
        dex
        bpl _p
        jmp pg_put
_fl     jsr ud_enter
        bcs _r
        lda #DA_CREATE
        ldx #<n_sfile
        ldy #>n_sfile
        jsr dos_open
        bcs _r
        lda #<sq_rec
        sta dos_dp
        lda #>sq_rec
        sta dos_dp+1
        lda #64
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        jmp dos_close
_r      rts

; sq_q: the question in sq_rec gets its question mark (up to 31 characters) unless it has one
sq_q:
        ldx #0
_l      lda sq_rec,x
        beq _e
        inx
        cpx #31
        bcc _l
        rts
_e      txa
        beq _r
        lda sq_rec - 1,x
        cmp #'?'
        beq _r
        lda #'?'
        sta sq_rec,x
        lda #0
        sta sq_rec + 1,x
_r      rts

; sq_zero: sq_rec is cleared
sq_zero:
        ldx #63
        lda #0
_z      sta sq_rec,x
        dex
        bpl _z
        rts

; sq_has: C=0 when sq_rec has a question and an answer
sq_has:
        lda sq_rec
        beq _no
        ldx #15
_h      lda sq_rec+48,x
        bne _yes
        dex
        bpl _h
_no     sec
        rts
_yes    clc
        rts

; sq_hash: the answer typed (lbuf) -> sh_out, with the salt in sq_rec (it is lent to ur_rec: ur_get again afterwards)
sq_hash:
        ldx #7
_s      lda sq_rec+40,x
        sta ur_rec+UR_SALT,x
        dex
        bpl _s
        jsr pw_from_lbuf        ; ur_pw = the answer in capitals
        ldy #15
_sh     lda ur_pw,y             ; "?" in front: an answer equal to the password is not the same hash
        sta ur_pw+1,y
        dey
        bpl _sh
        lda #'?'
        sta ur_pw
        jmp ur_hash

; sq_setans: A = the account number, sq_rec holds its question, lbuf the answer: its salt and hash are kept
sq_setans:
        sta sq_acc
        jsr ur_get
        jsr ur_newsalt          ; (a fresh salt: the account's own is the start, the clock and timers are mixed in)
        ldx #7
_c      lda ur_rec+UR_SALT,x
        sta sq_rec+40,x
        dex
        bpl _c
        jsr sq_hash
        ldx #15
_h      lda sh_out,x
        sta sq_rec+48,x
        dex
        bpl _h
        lda sq_acc
        jsr sq_save
        lda sq_acc
        jmp ur_get              ; ur_rec is the account's own again

; sq_verify: A = the account number, lbuf = the answer typed. C=0: right
sq_verify:
        sta sq_acc
        jsr sq_load
        bcs _no
        jsr sq_has
        bcs _no
        lda sq_acc
        jsr ur_get
        jsr sq_hash
        ldx #15
_c      lda sh_out,x
        cmp sq_rec+48,x
        bne _bad
        dex
        bpl _c
        lda sq_acc
        jsr ur_get
        clc
        rts
_bad    lda sq_acc
        jsr ur_get
_no     sec
        rts

; sq_ask: A/Y = the name of a section of the NEWUSER module: said, then the node types the line that follows
sq_say:
        pha
        lda #SCR_NEWUSER
        sta msg_which
        pla
        jmp msg_say

; sq_signup: the password is confirmed (the account is not made yet): the security question
sq_signup:
        ldx cur
        lda #0
        sta n_ask,x
        lda #<n_newq
        ldy #>n_newq
        jsr sq_say
        jmp sq_type

; sq_type: the question is asked: the caller types it (B_RQ)
sq_type:
        lda #B_RQ
sq_st:
        ldx cur                 ; A = the typing state (the line starts empty)
        sta bstate,x
        lda #0
        sta llen,x
        rts

; OP_SQ (SECQ): the caller sets or removes his security question
rg_sqstart:
        ldx cur
        lda #7                  ; (7: SECQ is the command, not the registration)
        sta n_ask,x
        lda n_uidx,x            ; the question he has now is shown after the colon (v117) and waits in the line to be edited
        jsr sq_v117
        lda #<n_sqask
        ldy #>n_sqask
        jsr sq_say
        ldx #$FF
_ln     inx
        lda sq_rec,x
        bne _ln
        txa
        ldx cur
        sta llen,x
        lda #B_RQ
        sta bstate,x
        rts

; sq_end: the question and answer are done: after a registration "Where are you from?", after SECQ A/Y = what to say (and the prompt)
sq_end:
        ldx cur
        pha
        lda n_ask,x
        cmp #14
        beq _eu
        cmp #7
        bne _reg
        lda #0
        sta n_ask,x
        lda #B_MAIN             ; (the section ends with the prompt)
        sta bstate,x
        pla
        jmp sq_say
_eu     pla                     ; EU: the table again (it shows the new question)
        lda #0
        sta n_ask,x
        jmp ea_back
_reg    pla
sq_next:
        ldx cur
        lda #3
        sta n_wel,x
        lda #SCR_NEWFROM
        ldx #B_RDS
        jmp start_screen

; OP_QSET: the question typed (omsg, llen characters)
rg_qset:
        ldx cur
        lda n_uidx,x
        sta sq_acc
        lda llen,x
        sta sq_n
        beq _empty              ; nothing left in the line: the question is removed
        lda sq_acc
        jsr sq_load             ; (the question he had, with its mark: the line still holds it when he did not change it)
        jsr sq_q
        jsr om_base
        tax
        ldy #0
_k      cpy sq_n
        bcs _ke
        lda omsg,x
        cmp sq_rec,y
        bne _txt
        inx
        iny
        bne _k
_ke     lda sq_rec,y
        beq _same
_txt    jsr sq_zero
        jsr om_base
        tax
        ldy #0
_c      cpy sq_n
        bcs _d
        cpy #31
        bcs _d
        lda omsg,x
        sta sq_rec,y
        inx
        iny
        bne _c
_d      lda sq_rec              ; the first letter is a capital
        cmp #'a'
        bcc _cp
        cmp #'z'+1
        bcs _cp
        and #$df
        sta sq_rec
_cp     ldx #0                  ; a question mark at its end is not kept (it is shown with one)
_l      lda sq_rec,x
        beq _e
        inx
        cpx #32
        bcc _l
_e      dex
        bmi _sv
        lda sq_rec,x
        cmp #'?'
        bne _sv
        lda #0
        sta sq_rec,x
        beq _e
_sv     lda sq_acc
        jsr sq_save
_ask    lda #<n_newa
        ldy #>n_newa
        jsr sq_say
        lda #B_RA
        bne sq_st
_empty                          ; an empty line removes the question (a registration, account 0, drops what the pending page held)
_rm     jsr sq_zero
        lda sq_acc
        jsr sq_save
        lda #<n_sqgone
        ldy #>n_sqgone
        jmp sq_end
_same   ldx cur
        lda n_ask,x
        beq _txt                ; (a registration takes what is typed, whatever waits in the pending page)
        cmp #14                 ; EU: the question stays, the answer is asked
        beq _ask
_none   lda #<n_sqnone          ; nothing typed: a registration goes on, SECQ changes nothing
        ldy #>n_sqnone
        jmp sq_end

; OP_ASET: the answer typed (lbuf)
rg_aset:
        ldx cur
        lda n_uidx,x
        sta sq_acc
        lda n_ask,x
        cmp #1                  ; (1 registration, 8 SECQ: the answer is typed again)
        beq _conf
        cmp #8
        beq _conf
        cmp #15
        beq _conf
        lda llen,x
        beq _no
        lda sq_acc
        jsr sq_load
        lda sq_acc
        jsr sq_setans
        ldx cur
        inc n_ask,x
        lda #<n_newaa
        ldy #>n_newaa
        jsr sq_say
_again  ldx cur
        lda #0
        sta llen,x
        rts
_conf   dec n_ask,x
        lda llen,x
        beq _diff
        lda sq_acc
        jsr sq_verify
        bcs _diff
        lda #<n_sqdone
        ldy #>n_sqdone
        jmp sq_end
_diff   lda #<n_adiff
        ldy #>n_adiff
        jsr sq_say
        jmp _again
_no     jsr sq_zero             ; no answer: no question either
        lda sq_acc
        jsr sq_save
        lda #<n_sqnone
        ldy #>n_sqnone
        jmp sq_end

; OP_BADPW: a wrong password at logon (tries is counted): "Invalid password." and the logon again. After the third wrong
; try, when the account has a security question: "Invalid password." and "Answer your security question? (Y/N)" (typed
; in B_RQ, n_ask = 5). Y: the question, up to three answers (B_FQ, n_ask 10-12); the right one sets a new password
rg_badpw:
        ldx cur
        lda tries,x
        cmp #3
        bcc _plain              ; (the first two tries: no word about a security question)
        lda n_uidx,x
        jsr sq_load
        bcs _plain
        jsr sq_has
        bcs _plain
        lda #SCR_PROMPT
        sta msg_which
        lda #<n_badlogin
        ldy #>n_badlogin
        jsr msg_say
        lda #<n_forgot
        ldy #>n_forgot
        jsr sq_say
        bcs _plain
        ldx cur
        lda #5
        sta n_ask,x
        jmp ky_set
_plain  lda #SCR_BADLOGIN
        ldx #B_RES
        jmp start_screen

; fy_ask: the question of the account is asked, the answer is typed (B_FQ)
fy_ask:
        ldx cur
        lda n_uidx,x
        jsr sq_load
        jsr sq_q                ; the question, shown as one
        lda #<sq_rec
        ldy #>sq_rec
        jsr put_v108            ; v108 = the question
        lda #<n_fques
        ldy #>n_fques
        jsr sq_say
        lda #B_FQ
        bne sq_st
; fy_no: no answer (or none wanted): the logon is over, as after the third wrong password (the feedback offer follows)
fy_no   ldx cur
        lda #0
        sta n_ask,x
        inc tries,x
        lda #SCR_FBHINT
        ldx #B_RES
        jmp start_screen

; OP_FANS: the answer typed after a wrong password (lbuf). Enter gives up; a wrong answer asks again, three times
rg_fans:
        ldx cur
        lda llen,x
        beq fy_no
        lda n_uidx,x
        jsr sq_verify
        bcc _ok
        jsr lock_fail           ; (a wrong answer counts like a wrong password)
        lda #<n_badans
        ldy #>n_badans
        jsr sq_say              ; "Invalid answer."
        ldx cur
        inc n_ask,x
        lda n_ask,x
        cmp #13
        bcc fy_ask
        jmp fy_no
_ok     ldx cur                 ; the new password (B_PWN, B_PWA: pw_new and pw_again, which log him on when he is not yet)
        lda #0
        sta n_ask,x
        lda #B_PWN
        sta n_ean,x
        lda #SCR_PWNEW
        ldx #B_EAS
        jmp start_screen

n_badlogin  .null "BADLOGIN"
n_fques     .null "FORGOTQ"
n_badans    .null "BADANS"
n_fyno      .null "FYNO"
n_fyyes     .null "FYYES"
n_fyquit    .null "FYQUIT"
n_forgot    .null "FORGOT"
n_newdone   .null "NEWDONE"
n_newq      .null "NEWQ"
n_newaa     .null "NEWAA"
n_adiff     .null "NEWADIFF"
n_review    .null "NEWREVIEW"
s_none      .null "(none)"
n_redo      .null "NEWREDO"
n_newa      .null "NEWA"
n_sqask     .null "SQASK"
n_sqdone    .null "SQDONE"
n_sqgone    .null "SQGONE"
n_sqnone    .null "SQNONE"

; rg_say: A/Y = a message: its section name (zero ended) in MAIN's MODULE.TXT. The words and colours are the section's.
rg_say  ldx cur
        pha
        lda #B_MAIN             ; (the message ends with the prompt, as EAMSG does)
        sta bstate,x
        pla
        jmp msg_say

s_pwbad     .null "PWBAD"
s_pwshort   .null "PWSHORT"
s_pwdiff    .null "PWDIFF"
s_pwdone    .null "PWDONE"
s_pwnone    .null "PWNONE"
msg_flush   rts
MSG_DEF = SCR_DENIED        ; (PW* are in GLOBAL; BADLOGIN is MAIN's and set below, the NEWUSER ones by sq_say)
        .include "msg.inc"
