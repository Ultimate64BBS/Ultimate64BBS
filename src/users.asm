; users.asm - the user table
;
; The users live in REU bank 1 (RB_USERS): record 0 is a header, user n is record n, so
; user #1 (the sysop) is at offset 64. Every record is UR_SIZE bytes. The board keeps
; the table on the SD card too (the file USERS in the folder SYSDATA next to SYSTEXT): it is read once
; at start-up and written again after every change, so a REU that lost its contents
; (power off) costs nothing. The file is: 8 header bytes, then the used records.
;
; Header (record 0, and the first 8 bytes of the file):
;   'U','6','4','U', format version, record size, user count, spare
; A later version can grow the records (UR_SIZE) or the table: the version and the
; record size say how to read an older file.
;
; A record (64 bytes):
;   0       flags       bit 0 in use, bit 1 sysop
;   1       level       access level, 0-3 (UL_NEW waiting for validation, UL_USER, UL_ASSIST, UL_SYSOP)
;   2-17    name        ASCII, padded with zeros (16 characters at most)
;   18-25   salt        random bytes, different for every user
;   26-57   hash        SHA-256 of salt + password
;   58-59   calls       number of logons
;   60-63   spare       (last logon, later)
;
; Names are compared without regard to case; passwords are case sensitive. Text is ASCII
; whatever terminal the caller has (a PETSCII caller's letters are converted when typed).
;
; ur_name / ur_pw: ASCII, zero at the end (ur_name up to 16 characters, ur_pw up to 16).
;   ur_find   look for ur_name: C=0 found (ur_idx = its number, ur_rec = its record)
;   ur_get    A = number -> ur_rec          ur_put   ur_rec -> A = number
;   ur_check  ur_rec's password is ur_pw? C=0 yes
;   ur_add    new user from ur_name and ur_pw, saved: C=1 when the table is full
;   ur_touch  ur_rec's logon count + 1, saved
;   ur_load   read the USERS file into the REU (C=0 read, C=1 none: the table is empty)

UR_SIZE    = 64
UR_MAX     = 255
UR_VERSION = 1
UR_FLAGS   = 0
UR_LEVEL   = 1
UL_NEW     = 0          ; registered, not validated yet
UL_USER    = 1          ; validated by the sysop
UL_ASSIST  = 2          ; assistant sysop
UL_SYSOP   = 3
UR_NAME    = 2
UR_SALT    = 18
UR_HASH    = 26
UR_CALLS   = 58
UF_ACTIVE  = 1
UF_SYSOP   = 2
UF_DELETED = 4          ; deleted by the sysop (EA): the record stays so account numbers never move; it can not log on

ur_rec     .fill UR_SIZE
ur_hdr     .fill UR_SIZE
ur_name    .fill 17
ur_pw      .fill 17
ur_n       .byte 0              ; users in the table
ur_idx     .byte 0
ur_i       .byte 0
ur_t       .byte 0
ur_st      .byte 0
ur_x       .byte 0
n_usr      .text "USERS.SEQ", 0
n_sysdata  .text "LOCAL/DATA", 0
n_syslocal .text "LOCAL", 0
ur_s       .byte 0

; ur_seek: A = record number -> the transfer registers for ur_rec
ur_seek:
        pha
        lsr a
        lsr a
        sta reu_off+1
        pla
        and #3
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        sta reu_off
        lda #RB_USERS
        sta reu_bank
        lda #<ur_rec
        sta reu_c64
        lda #>ur_rec
        sta reu_c64+1
        lda #UR_SIZE
        sta reu_len
        lda #0
        sta reu_len+1
        rts

ur_get  jsr ur_seek
        lda #RC_FETCH
        jmp reu_do

ur_put  jsr ur_seek
        lda #RC_STASH
        jmp reu_do

; ur_hput: the header record into the REU
ur_hput:
        ldx #3
_m      lda _magic,x
        sta ur_hdr,x
        dex
        bpl _m
        lda #UR_VERSION
        sta ur_hdr+4
        lda #UR_SIZE
        sta ur_hdr+5
        lda ur_n
        sta ur_hdr+6
        lda #0
        sta ur_hdr+7
        lda #0
        sta reu_off
        sta reu_off+1
        lda #RB_USERS
        sta reu_bank
        lda #<ur_hdr
        sta reu_c64
        lda #>ur_hdr
        sta reu_c64+1
        lda #UR_SIZE
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_STASH
        jmp reu_do
_magic  .text "U64U"

; ur_find: ur_name -> C=0 found
ur_find:
        lda #1
        sta ur_i
_lp     lda ur_n
        cmp ur_i
        bcc _no                 ; ran past the last user
        lda ur_i
        jsr ur_get
        ldy #0
_c      cpy #16
        beq _hit
        lda ur_name,y
        and #$DF                ; no difference between upper and lower case
        sta ur_t
        lda ur_rec+UR_NAME,y
        and #$DF
        cmp ur_t
        bne _nx
        lda ur_name,y
        beq _hit
        iny
        bne _c
_nx     inc ur_i
        bne _lp
_no     sec
        rts
_hit    lda ur_rec+UR_FLAGS     ; a deleted account is not found (its name is free again)
        and #UF_DELETED
        bne _nx
        lda ur_i
        sta ur_idx
        clc
        rts

; ur_hash: SHA-256 of the salt in ur_rec and ur_pw -> sh_out
ur_hash:
        ldx #7
_s      lda ur_rec+UR_SALT,x
        sta sh_in,x
        dex
        bpl _s
        ldy #0
_p      lda ur_pw,y
        beq _d
        sta sh_in+8,y
        iny
        cpy #16
        bcc _p
_d      tya
        clc
        adc #8
        sta sh_n
        jmp SHA_ENTRY           ; SHA.OVL stays in memory at SHA_BASE

; ur_check: C=0 when ur_pw is the password of the user in ur_rec
ur_check:
        jsr ur_hash
        ldx #31
_c      lda sh_out,x
        cmp ur_rec+UR_HASH,x
        bne _no
        dex
        bpl _c
        clc
        rts
_no     sec
        rts

; ur_add: a new user from ur_name and ur_pw; the first one is the sysop
ur_add:
        lda ur_n
        cmp #UR_MAX
        bcc _ok
        sec
        rts
_ok     lda #0
        ldy #UR_SIZE - 1
_z      sta ur_rec,y
        dey
        bpl _z
        lda #UF_ACTIVE
        ldx #UL_NEW             ; a new user waits for the sysop to validate him
        ldy ur_n
        bne _lv
        lda #UF_ACTIVE | UF_SYSOP
        ldx #UL_SYSOP
_lv     sta ur_rec+UR_FLAGS
        stx ur_rec+UR_LEVEL
        ldy #0
_nm     lda ur_name,y
        beq _nd
        sta ur_rec+UR_NAME,y
        iny
        cpy #16
        bcc _nm
_nd     jsr ur_newsalt
        jsr ur_hash
        ldx #31
_h      lda sh_out,x
        sta ur_rec+UR_HASH,x
        dex
        bpl _h
        inc ur_n
        lda ur_n
        jsr ur_put
        jsr ur_hput
        lda ur_n
        jsr ur_save_rec
        clc
        rts

; ur_newsalt: a new salt in ur_rec: timers, the clock, and what the last hash left
ur_newsalt:
        ldx #7
_sl     lda $DC04
        eor $DD04
        eor $A2
        eor $D012
        eor sh_out,x
        eor ur_rec+UR_SALT,x
        sta ur_rec+UR_SALT,x
        txa
        asl a
        asl a
        eor $DC05
        eor ur_rec+UR_SALT,x
        sta ur_rec+UR_SALT,x
        dex
        bpl _sl
        rts

; ur_setpw: the password of account ur_idx becomes ur_pw (a new salt). C=1: no such account or it is deleted
ur_setpw:
        lda ur_idx
        jsr ur_get
        lda ur_rec+UR_FLAGS
        and #UF_DELETED
        bne _no
        jsr ur_newsalt
        jsr ur_hash
        ldx #31
_sh     lda sh_out,x
        sta ur_rec+UR_HASH,x
        dex
        bpl _sh
        lda ur_idx
        jsr ur_put
        lda ur_idx
        jsr ur_save_rec
        clc
        rts
_no     sec
        rts

; ur_touch: one more logon for the user in ur_rec (number ur_idx)
ur_touch:
        inc ur_rec+UR_CALLS
        bne _s
        inc ur_rec+UR_CALLS+1
_s      lda ur_idx
        jsr ur_put
        lda ur_idx
        jmp ur_save_rec

; ur_enter: into the folder LOCAL/DATA, made when it is not there yet
ur_enter:
        lda #<n_syslocal
        ldy #>n_syslocal
        jsr dos_mkdir
        lda #<n_sysdata
        ldy #>n_sysdata
        jsr dos_mkdir           ; (fails when it exists: nothing to do about that)
        lda #<n_sysdata
        ldy #>n_sysdata
        jmp dos_dir

; ur_save_rec: user A (0 = just the header) is written into the file, where it is:
; the header at 0, record n at 8 + (n - 1) * 64. ur_rec holds the record.
ur_save_rec:
        sta ur_s
        jsr ur_hput             ; fills ur_hdr too
        jsr ur_enter
        lda #DA_RW
        ldx #<n_usr
        ldy #>n_usr
        jsr dos_open
        bcc _ok
        lda #DA_CREATE          ; no file yet
        ldx #<n_usr
        ldy #>n_usr
        jsr dos_open
        bcs _fail
_ok     lda #0
        sta dos_pos
        sta dos_pos+1
        jsr dos_seek
        lda #<ur_hdr
        sta dos_dp
        lda #>ur_hdr
        sta dos_dp+1
        lda #8
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        lda ur_s
        beq _done
        sec
        sbc #1
        pha
        lsr a
        lsr a
        sta dos_pos+1
        pla
        and #3
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #8
        sta dos_pos
        bcc _p
        inc dos_pos+1
_p      jsr dos_seek
        lda #<ur_rec
        sta dos_dp
        lda #>ur_rec
        sta dos_dp+1
        lda #UR_SIZE
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
_done   jsr dos_close
        clc
        rts
_fail   clc                     ; (nothing more to do: the REU has the table)
        rts

; ur_load: read SYSDATA/USERS (start-up). The table is empty when there is no good file.
ur_load:
        lda #0
        sta ur_n
        jsr ur_enter
        lda #DA_READ
        ldx #<n_usr
        ldy #>n_usr
        jsr dos_open
        bcs _none
        lda #8
        ldx #0
        jsr dos_read            ; (the length tells if it worked)
        lda uci_resp_len
        cmp #8
        bne _bad
        ldx #7
_h      lda uci_resp,x
        sta ur_hdr,x
        dex
        bpl _h
        ldx #3
_m      lda ur_hdr,x
        cmp _fm,x
        bne _bad
        dex
        bpl _m
        lda ur_hdr+4
        cmp #UR_VERSION
        bne _bad
        lda ur_hdr+5
        cmp #UR_SIZE
        bne _bad
        lda ur_hdr+6
        sta ur_t                ; the number of users in the file
        lda #1
        sta ur_i
_u      lda ur_t
        cmp ur_i
        bcc _all
        lda #UR_SIZE
        ldx #0
        jsr dos_read            ; (the length tells if it worked)
        lda uci_resp_len
        cmp #UR_SIZE
        bne _bad
        ldx #UR_SIZE - 1
_r      lda uci_resp,x
        sta ur_rec,x
        dex
        bpl _r
        lda ur_i
        jsr ur_put
        inc ur_i
        bne _u
_all    lda ur_t
        sta ur_n
        jsr dos_close
        jsr ur_hput
        clc
        rts
_bad    lda #0
        sta ur_n
_none   jsr dos_close
        jsr ur_hput             ; an empty table in the REU
        sec
        rts
_fm     .text "U64U"
