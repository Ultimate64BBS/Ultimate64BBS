; ovl_lastc.asm - LASTC.OVL, Last Callers (docs/lastcallers-plan.md)
;
; The file PROF/LASTCALL.BIN (the board's own profile folder: one list per board) is a ring: a header (the next slot 0-9, the count 0-10)
; and 10 records of 52 bytes:
;     0-15  the handle (zero padded)       16-35 where from (20 characters, zero padded)   36-46 "MM/DD HH:MM" (the logon)
;     47    spare                          48-49 the minutes online (lo, hi; $FFFF while the call runs)
;     50    the node                       51    flags (bit 0: the sysop, account 1)
;
; op 1  a caller was logged on (the core, after the password or the registration): a record is added; if the sysop was the previous
;       caller and is again now, that record is made new instead of adding another
; op 2  the call ended (the core: log off or hang-up, only when a password was accepted): the newest record of this node that is still
;       running gets its minutes
; op 3  LC at the main menu (GRID.OVL chains here from SHOWLAST): the list, newest first, then the prompt
; A call that is still `running' in the file but whose node has another caller or none (the board went down) shows as "--".

        .enc "none"
        .include "states.asm"
        .include "msgmac.inc"
OVL_BASE = $E000
        .include "edvars.asm"

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp lc_entry
ED_COLOR = 1
        .include "edmin.asm"

LC_REC  = 52
LC_N    = 10
; the working bytes live behind the code, below the state page ($EE00): the code must end below $ED80
lc_rec  = $ED80                 ; the record (52 bytes)
lc_t    = $EDB8                 ; HH:MM (5 bytes) for lc_min
lc_next = $EDC0                 ; the header
lc_cnt  = $EDC1
lc_slot = $EDC2
lc_i    = $EDC3
lc_o    = $EDC4                 ; lc_field: the offset in the record, the width, the characters done, 1 when the text has ended
lc_w    = $EDC5
lc_n    = $EDC6
lc_z    = $EDC7
lc_m    = $EDC8                 ; (2) minutes
lc_m2   = $EDCA                 ; (2)
lc_nw   = $EDCC                 ; 1: the file is new (just made)
lc_dz   = $EDCD                 ; lc_dec: a digit was printed
lc_ty   = $EDCF                 ; lc_art: the ending being tried
lc_hl   = $EDD0                 ; 1: the row is of a caller who is on now
lc_vi   = $EDD1                 ; the index in the variable being made
lc_if   = $EDD2                 ; 1: lc_art shows MAIN/INFO (the INFO command), 0: LOGON/LASTCALL
lc_sy   = $EDCE                 ; the record being made is the sysop's

lc_entry
        lda #0
        sta lc_if
        lda ovl_op
        cmp #3
        bne _o4
        jmp lc_show
_o4     cmp #5
        bne _o5
        jmp lc_info             ; op 5: INFO at the main menu: the screen MAIN/INFO.ANS .P80 .P40 .ASC
_o5     cmp #4
        bne _o
        jmp lc_sub
_o      pha
        jsr lc_open
        pla
        cmp #2
        beq lc_off
        ; ---- op 1 ----
        jsr lc_build
        lda lc_sy
        beq _new
        lda lc_cnt              ; the sysop again: the record before this one is his too?
        beq _new
        lda lc_next
        clc
        adc #LC_N-1
        jsr lc_mod
        sta lc_slot
        jsr lc_seek
        jsr lc_get
        bcs _new
        lda lc_rec+51
        pha                     ; (lc_get overwrote the record: the new one is made again below)
        jsr lc_build
        pla
        and #1
        beq _new
        bne _wr                 ; (lc_slot is the sysop's own record)
_new    lda lc_next
        sta lc_slot
        jsr lc_advance
_wr     lda lc_slot
        jsr lc_seek
        lda #<lc_rec
        ldx #>lc_rec
        ldy #LC_REC
        jsr lc_put
        jsr lc_header
        jmp lc_end

; ---- op 2: the minutes of the call that ends ----
lc_off  lda #0
        sta lc_i
_l      lda lc_i
        cmp lc_cnt
        bcs lc_end
        lda lc_next             ; the slot, newest first: next - 1 - i
        clc
        adc #LC_N*2-1
        sec
        sbc lc_i
        jsr lc_mod
        sta lc_slot
        jsr lc_seek
        jsr lc_get
        bcs lc_end
        inc lc_i
        ldx cur
        lda lc_rec+50
        cmp cur
        bne _l
        lda lc_rec+48
        and lc_rec+49
        cmp #$FF
        bne _l
        jsr lc_calc             ; lc_m = the minutes
        lda lc_m
        sta lc_rec+48
        lda lc_m+1
        sta lc_rec+49
        lda lc_slot             ; only the two bytes
        jsr lc_seek
        clc
        lda dos_pos
        adc #48
        sta dos_pos
        bcc _p
        inc dos_pos+1
_p      jsr dos_seek
        lda #<(lc_rec+48)
        ldx #>(lc_rec+48)
        ldy #2
        jsr lc_wr
lc_end  jsr dos_close
        clc
        rts

; lc_mod: A mod 10
lc_mod  sec
_s      sbc #LC_N
        bcs _s
        adc #LC_N
        rts

; lc_advance: next = next + 1 mod 10, the count up to 10
lc_advance
        lda lc_next
        clc
        adc #1
        jsr lc_mod
        sta lc_next
        lda lc_cnt
        cmp #LC_N
        bcs _r
        inc lc_cnt
_r      rts

; lc_open: the file (made when it is not there), the header read: lc_next, lc_cnt
lc_open lda #0
        sta lc_next
        sta lc_cnt
        sta lc_nw
        lda #<n_dir
        ldy #>n_dir
        jsr dos_dir
        lda #DA_RW
        ldx #<n_file
        ldy #>n_file
        jsr dos_open
        bcc _have
        lda #DA_CREATE
        ldx #<n_file
        ldy #>n_file
        jsr dos_open
        inc lc_nw
        jmp lc_header           ; (the header first: a seek past the end of a new file is not safe)
_have   lda #2
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #2
        bcc _r
        lda uci_resp
        cmp #LC_N
        bcs _r
        sta lc_next
        lda uci_resp+1
        cmp #LC_N+1
        bcs _r
        sta lc_cnt
_r      rts

; lc_header: next and count written at the start of the file
lc_header
        lda #0
        sta dos_pos
        sta dos_pos+1
        sta dos_pos+2
        sta dos_pos+3
        jsr dos_seek
        lda lc_next
        sta lc_rec+LC_REC-2     ; (the two bytes go through the end of the record's buffer)
        lda lc_cnt
        sta lc_rec+LC_REC-1
        lda #<(lc_rec+LC_REC-2)
        ldx #>(lc_rec+LC_REC-2)
        ldy #2
        jmp lc_wr

; lc_seek: A = the slot -> dos_pos = 2 + slot * 52, and the seek is done
lc_seek tax
        lda #2
        sta dos_pos
        lda #0
        sta dos_pos+1
        sta dos_pos+2
        sta dos_pos+3
_a      cpx #0
        beq _d
        lda dos_pos
        clc
        adc #LC_REC
        sta dos_pos
        bcc _n
        inc dos_pos+1
_n      dex
        bne _a
_d      jmp dos_seek

; lc_get: the record at the file position into lc_rec. C=1 when it is not all there
lc_get  lda #LC_REC
        ldx #0
        jsr dos_read
        lda uci_resp_len
        cmp #LC_REC
        bcc _no
        ldx #LC_REC-1
_c      lda uci_resp,x
        sta lc_rec,x
        dex
        bpl _c
        clc
        rts
_no     sec
        rts

; lc_put: AX = the data, Y = the length: written at the file position (the file is open)
lc_put
lc_wr   sta dos_dp
        stx dos_dp+1
        sty dos_dn
        lda #0
        sta dos_dn+1
        jmp dos_write

; lc_build: lc_rec = the record of node cur's caller who has just logged on
lc_build
        ldx #LC_REC-1
        lda #0
_z      sta lc_rec,x
        dex
        bpl _z
        lda cur                 ; the handle: this node's 17 byte slot
        asl a
        asl a
        asl a
        asl a
        clc
        adc cur
        tay
        ldx #0
_h      lda bi_handle,y
        beq _hd
        sta lc_rec,x
        iny
        inx
        cpx #16
        bcc _h
_hd     ldx cur
        lda n_uidx,x
        pha
        sta reu_off+1           ; where from: bytes 100-119 of his 256 byte record
        lda #100
        sta reu_off
        lda #<(lc_rec+16)
        sta reu_c64
        lda #>(lc_rec+16)
        sta reu_c64+1
        lda #RB_USERS
        sta reu_bank
        lda #20
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        pla
        ldx #0
        cmp #1
        bne _s
        inx
_s      stx lc_sy
        stx lc_rec+51
        lda cur
        sta lc_rec+50
        lda #$FF
        sta lc_rec+48
        sta lc_rec+49
        ldx #10                 ; the date and the time of the logon
        lda clk_ok
        bne _t
_nt     lda s_nodate,x
        sta lc_rec+36,x
        dex
        bpl _nt
        rts
_t      lda clk_buf+9
        sta lc_rec+36
        lda clk_buf+10
        sta lc_rec+37
        lda #'/'
        sta lc_rec+38
        lda clk_buf+12
        sta lc_rec+39
        lda clk_buf+13
        sta lc_rec+40
        lda #' '
        sta lc_rec+41
        ldx #4
_m      lda clk_buf+15,x
        sta lc_rec+42,x
        dex
        bpl _m
        rts

; lc_calc: lc_m = the minutes from the logon time in the record to now (0 when a clock is missing)
lc_calc lda #0
        sta lc_m
        sta lc_m+1
        lda clk_ok
        beq _r
        lda lc_rec+36
        cmp #'-'
        beq _r
        ldx #4
_a      lda lc_rec+42,x
        sta lc_t,x
        dex
        bpl _a
        jsr lc_min
        lda lc_m
        sta lc_m2
        lda lc_m+1
        sta lc_m2+1
        ldx #4
_b      lda clk_buf+15,x
        sta lc_t,x
        dex
        bpl _b
        jsr lc_min
        lda lc_m
        sec
        sbc lc_m2
        sta lc_m
        lda lc_m+1
        sbc lc_m2+1
        sta lc_m+1
        bcs _r
        lda lc_m                ; over midnight
        clc
        adc #<1440
        sta lc_m
        lda lc_m+1
        adc #>1440
        sta lc_m+1
_r      rts

; lc_min: lc_m = the minutes since midnight of the "HH:MM" in lc_t
lc_min  lda lc_t                ; hours = tens * 10 + digit
        and #15
        tax
        lda #0
_h      cpx #0
        beq _hd
        clc
        adc #10
        dex
        bne _h
_hd     sta lc_n
        lda lc_t+1
        and #15
        clc
        adc lc_n
        tax                     ; X = the hours
        lda #0
        sta lc_m
        sta lc_m+1
_hm     cpx #0
        beq _mn
        lda lc_m
        clc
        adc #60
        sta lc_m
        bcc _hn
        inc lc_m+1
_hn     dex
        bne _hm
_mn     lda lc_t+3              ; + minutes = tens * 10 + digit
        and #15
        tax
        lda #0
_t      cpx #0
        beq _td
        clc
        adc #10
        dex
        bne _t
_td     sta lc_n
        lda lc_t+4
        and #15
        clc
        adc lc_n
        clc
        adc lc_m
        sta lc_m
        bcc _r
        inc lc_m+1
_r      rts

; ---------------------------------------------------------------- op 3: the list
; op 4: {#1 LC} in a screen: the list is said inside the screen (it is put aside), the state page is left alone, then the screen goes on
lc_sub  ldx #0
        txa
_z      sta ED_ST,x
        inx
        cpx #$40
        bcc _z
        jsr lc_list
        jsr ed_flush
        clc
        rts

; lc_info (op 5): the INFO command (GRID.OVL chains here from SHOWINFO): the screen MAIN/INFO.*, then the prompt
lc_info lda #1
        sta lc_if
        jsr ed_state_in
        ldx #0
        txa
_zi     sta ED_ST,x
        inx
        cpx #$40
        bcc _zi
        ldx cur
        lda #B_ED
        sta bstate,x
        jsr lc_art
        lda #0
        sta lc_if
        sta e_mode
        sta e_ovl
        sta e_len
        jsr ed_flush
        jsr ed_state_out
        jmp to_prompt

lc_show
        jsr ed_state_in
        ldx #0
        txa
_z2     sta ED_ST,x
        inx
        cpx #$40
        bcc _z2
        ldx cur
        lda #B_ED
        sta bstate,x
        jsr lc_list
        lda #0
        sta e_mode
        sta e_ovl
        sta e_len
        jsr ed_flush
        jsr ed_state_out
        jmp to_prompt

; lc_list: the art or the heading, then the rows
lc_list jsr lc_art              ; LOGON/LASTCALL.ANS .P80 .P40 .ASC replace the heading
        bcc _hd
        ldx cur
        lda mc_width,x
        cmp #60
        bcs _w
        lda #<lc_h4
        ldy #>lc_h4
        bne _hh
_w      lda #<lc_h8
        ldy #>lc_h8
_hh     jsr ed_msg
_hd
        jsr lc_open
        lda lc_nw
        bne _none
        lda lc_cnt
        bne _rows
_none   lda #<lc_no
        ldy #>lc_no
        jsr ed_msg
        beq _fin
_rows   lda #0
        sta lc_i
_l      lda lc_i
        cmp lc_cnt
        bcs _fin
        lda lc_next
        clc
        adc #LC_N*2-1
        sec
        sbc lc_i
        jsr lc_mod
        jsr lc_seek
        jsr lc_get
        bcs _fin
        inc lc_i
        jsr lc_row
        jmp _l
_fin    jsr dos_close
        lda #13
        jmp ed_pc

; lc_row: the record in lc_rec as one row (two on a 40 column screen): its four columns go into the variables v100-v103 and a section says them
lc_row  lda #0
        jsr lc_vs
        ldx #0
        ldy #16
        jsr lc_field            ; v100 the handle
        jsr lc_vt
        lda #1
        jsr lc_vs
        ldx #16
        ldy #20
        jsr lc_field            ; v101 where from
        jsr lc_vt
        lda #2
        jsr lc_vs
        ldx #36
        ldy #11
        jsr lc_field            ; v102 the logon
        jsr lc_vt
        lda #3
        jsr lc_vs
        lda #0
        sta lc_hl
        jsr lc_time             ; v103 the time
        jsr lc_vt
        ldx cur
        lda mc_width,x
        cmp #60
        lda lc_hl               ; (1: the caller is on now: the time has its own colour)
        bcc _n4
        beq _w
        lda #<lc_r8o
        ldy #>lc_r8o
        jmp ed_msg
_w      lda #<lc_r8
        ldy #>lc_r8
        jmp ed_msg
_n4     cmp #0
        beq _x
        lda #<lc_r4o
        ldy #>lc_r4o
        jmp ed_msg
_x      lda #<lc_r4
        ldy #>lc_r4
        jmp ed_msg

; lc_vs: A = 0-3: the variable v100 + A is the output (ZP_STR, the index lc_vi); lc_vt ends it with a zero
lc_vs   asl a
        asl a
        asl a
        asl a
        asl a
        clc
        adc #<bi_gstr
        sta ZP_STR
        lda #>bi_gstr
        adc #0
        sta ZP_STR+1
        lda #0
        sta lc_vi
        rts
lc_vt   lda #0
lc_pc   ldy lc_vi
        sta (ZP_STR),y
        inc lc_vi
        rts

; lc_str: AY = a text (zero ended) into the output
lc_str  sta _l+1
        sty _l+2
        ldx #0
_l      lda $FFFF,x
        beq _r
        stx lc_n
        jsr lc_pc
        ldx lc_n
        inx
        bne _l
_r      rts

; lc_field: X = the offset in the record, Y = the width: the text, then blanks up to the width
lc_field
        stx lc_o
        sty lc_w
        lda #0
        sta lc_n
        sta lc_z
_l      ldx lc_o
        lda lc_z
        bne _sp
        lda lc_rec,x
        bne _ch
        inc lc_z
_sp     lda #' '
_ch     jsr lc_pc
        inc lc_o
        inc lc_n
        lda lc_n
        cmp lc_w
        bcc _l
        rts

; lc_time: "online now", "--" (a call that no longer runs), "under 1 min" or "N min"
lc_time lda lc_rec+48
        and lc_rec+49
        cmp #$FF
        bne _d
        ldx lc_rec+50           ; still running: only when this node has the same caller
        cpx #6
        bcs _gone
        lda n_in,x
        beq _gone
        txa
        asl a
        asl a
        asl a
        asl a
        clc
        adc lc_rec+50
        tay
        ldx #0
_c      lda lc_rec,x
        cmp bi_handle,y
        bne _gone
        cmp #0
        beq _on
        iny
        inx
        cpx #16
        bcc _c
_on     inc lc_hl
        lda #<lc_on
        ldy #>lc_on
        jmp lc_str
_gone   lda #<lc_gn
        ldy #>lc_gn
        jmp lc_str
_d      lda lc_rec+48
        ora lc_rec+49
        bne _m
        lda #<lc_u1
        ldy #>lc_u1
        jmp lc_str
_m      lda lc_rec+48
        sta lc_m
        lda lc_rec+49
        sta lc_m+1
        lda #0
        sta lc_dz
        ldx #0
_dg     lda #'0'-1
        sta lc_n
_s      inc lc_n
        lda lc_m
        sec
        sbc lc_tl,x
        tay
        lda lc_m+1
        sbc lc_th,x
        bcc _dd
        sta lc_m+1
        sty lc_m
        bcs _s
_dd     lda lc_n
        cmp #'0'
        bne _pr
        lda lc_dz
        beq _nx
_pr     inc lc_dz
        stx lc_o
        jsr lc_pc
        ldx lc_o
_nx     inx
        cpx #3
        bcc _dg
        lda lc_m                ; the ones
        ora #'0'
        jsr lc_pc
        lda #<lc_mn
        ldy #>lc_mn
        jmp lc_str
lc_tl   .byte <1000, <100, <10
lc_th   .byte >1000, >100, >10

; lc_art: LOGON/LASTCALL.ANS (ANSI), .P80 then .P40 (PETSCII; 40 columns: .P40 only), then .ASC: the board's own folder first, then SYSTEM. C=0: shown
lc_art  ldx #5                  ; the folder: LOGON (5) or, for INFO, MAIN (4)
        ldy #0
        lda lc_if
        beq _d0
        ldx #4
        ldy #5
_d0     stx sc_dlen2
        ldx #0
_d      lda lc_dn,y
        sta sc_dir,x
        iny
        inx
        cpx sc_dlen2
        bcc _d
        ldx cur
        ldy #15
        lda nterm,x
        cmp #TERM_ANSI
        bne _p
        ldy #0
        beq _t
_p      cmp #TERM_PET
        bne _t
        ldy #10
        lda ncols,x
        cmp #60
        bcc _t
        ldy #5
_t      sty lc_ty
_try    ldx #0                  ; the name: LASTCALL, or INFO (zero ended)
        lda lc_if
        beq _e0
        ldx #9
_e0     ldy #0
_e      lda lc_en,x
        beq _e1
        sta sc_name,y
        inx
        iny
        bne _e
_e1     ldx lc_ty
_s      lda lc_sf,x
        sta sc_name,y
        beq _sd
        inx
        iny
        bne _s
_sd     sty sc_nlen
        jsr scr_dyn
        bcc _got
        lda lc_ty
        cmp #15
        beq _none
        cmp #5
        bne _a
        lda #10
        bne _n
_a      lda #15
_n      sta lc_ty
        bne _try
_got    lda lc_ty
        cmp #15
        beq _nr
        lda #1                  ; an override of ANSI or PETSCII goes out untouched
        sta raw
_nr     ldx cur
        lda bstate,x
        sta want
        lda #1
        sta fromb
        jsr begin_screen
        jsr run_sync
        lda #0
        sta raw
        lda #13
        jsr ed_pc
        clc
        rts
_none   sec
        rts
lc_dn   .text "LOGON", "MAIN"
lc_en   .null "LASTCALL"
        .null "INFO"
lc_sf   .null ".ANS"
        .null ".P80"
        .null ".P40"
        .null ".ASC"

n_dir   .null "PROF"
n_file  .null "LASTCALL.BIN"
s_nodate .text "--/-- --:--"
lc_on   .null "online now"
lc_gn   .null "--"
lc_u1   .null "under 1 min"
lc_mn   .null " min"
lc_h8   #named "LCHEAD"
lc_h4   #named "LCHEAD4"
lc_no   #named "LCNONE"
lc_r8   #named "LCROW"
lc_r8o  #named "LCROWO"
lc_r4   #named "LCROW4"
lc_r4o  #named "LCROW4O"
msg_flush = ed_flush
MSG_DEF = SCR_MBD           ; the messages are sections of the BOARDS module (system/boards/MODULE.TXT)
        .include "msg.inc"
        .cerror * > lc_rec, "LASTC.OVL: the code runs into its working bytes"
