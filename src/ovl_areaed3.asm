; ovl_areaed3.asm - AREAED3.OVL: KL of a folder or a base answered Y (AREAED2.OVL ae_delf hands over, op 3): the whole folder tree of the entry goes
; (SV+2 = its name): from the deepest folder up, the files of a folder are deleted, then the folder; at most 255 steps, a folder that will not go ends
; it ("Some files stay.")

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp a3_entry

PB      = $9880                 ; (the scratch path of AREAED.OVL: the operand text for cmd_opp stays there while the window changes)
SV      = $98D0                 ; the state of the questions of this node (17 bytes, saved in rg_pw), as in ovl_areaed.inc
LIN     = $98E4                 ; the key typed (AREAED.OVL op 9 put it there)

a3_entry lda ovl_op
        cmp #4
        bcs a3_new
        jsr a3_del
        clc
        rts

; ---- the confirmation of an add (A, AL, AD, AB in a list of AREAED.OVL): nothing is made before the key Y.
; op 4: the title was the last answer (A, AL, AT): it waits in the REU (the page of this node's folders, byte 200 on), the level is asked (SV+15 = the command + 1)
; op 5: a level was answered (LIN: 0-3, nothing keeps the one shown; SV+15 = 1, 2 the level to read, 3, 4 the level to write: a base asks both): it goes after the name in SV ("NAME 1/2"), then the question "Create it?" (one key)
; op 6: the key: Y makes the arguments NAME level title and has AREAED.OVL run the command (op 5), anything else is not confirmed (op 6)
a3_new  cmp #5
        beq a3_5
        cmp #6
        beq a3_6
        lda #0
        sta LIN+40
        lda #RC_STASH
        jsr a3_tp
        ldx SV
        cpx #2
        bne _ad
        lda #0                  ; AT: the entry is read first with nothing to change (AREAED op 7), for its levels and kind
        sta LIN
        lda #OVL_AREAED
        ldx #7
        bne a3_ch
_ad     inx
        stx SV+15
        lda #1
        sta SV+14
        lda #7
        sta SV
        lda #0
        sta SV+1
a3_pr   lda #OVL_AREAED         ; (AREAED.OVL op 4: the question)
        ldx #4
a3_ch   sta ov_chain
        stx ov_chain+1
        clc
        rts
a3_5    lda LIN
        bne _w
        lda SV+14
        clc
        adc #'0'
        sta LIN
        lda #0
        sta LIN+1
        lda LIN
_w      cmp #'0'
        bcc _bad
        cmp #'4'
        bcs _bad
        ldx LIN+1
        bne _bad
        pha
        ldy #2
_pf     lda SV,y
        beq _pg
        iny
        bne _pf
_pg     lda SV+15               ; bits 0-1: 1 A, 2 AL, 3 AT; bit 2: the level to write is being asked; bit 3: AT of a base
        and #4
        beq _sp
        lda #'/'
        bne _wr
_sp     lda #' '
_wr     sta SV,y
        iny
        pla
        sta SV,y
        iny
        pha
        lda #0
        sta SV,y
        pla
        sec
        sbc #'0'                ; the level (to read, when that is what was asked)
        tay
        ldx SV+15
        txa
        and #4
        bne _cs                 ; (the level to write was answered)
        txa
        and #3
        cmp #3
        beq _at
        lda SV+16               ; an add: only a base asks the level to write (it keeps the level to read, at least 1)
        cmp #3
        bne _cs
        tya
        bne _kp
        lda #1
        bne _kp
_at     txa                     ; AT: only a base; its own level to write is kept, if it has one
        and #8
        beq _cs
        lda SV+13
        bpl _kp
        tya
_kp     sta SV+14
        lda SV+15
        ora #4
        sta SV+15
        jmp a3_pr
_cs     lda #9
        sta SV
        lda #0
        sta SV+1
        ldx cur
        lda #4
        sta n_ask,x
        jmp a3_pr
_bad    lda #<m_badlv
        ldy #>m_badlv
        ldx cur
        jsr node_puts
        ldx cur
        lda #<m_crlf
        ldy #>m_crlf
        jsr node_puts
        jmp a3_pr
a3_6    lda SV                  ; (also the key of "Delete the files too?": AREAED2.OVL op 2)
        cmp #9
        beq _k9
        lda #OVL_AREAED2
        ldx #2
        bne a3_ch
_k9     lda LIN
        and #$DF
        cmp #'Y'
        beq _ey
        lda #'N'
_ey     pha
        ldx cur
        jsr node_putc
        pla
        cmp #'Y'
        beq _go
        sta LIN                 ; (N: AREAED.OVL op 5 says Cancel.)
        bne a3_sd
_go     lda #RC_FETCH
        jsr a3_tp
        ldy #0
_c1     lda SV+2,y
        beq _c2
        sta cmd_arg,y
        iny
        bne _c1
_c2     lda #' '
        sta cmd_arg,y
        iny
        ldx #0
_c3     lda LIN,x
        beq _c4
        cpy #CMD_ARGMAX
        bcs _c4
        sta cmd_arg,y
        iny
        inx
        bne _c3
_c4     lda #0
        sta cmd_arg,y
        sta LIN                 ; (0: AREAED.OVL op 5 runs the command)
a3_sd   lda #OVL_AREAED
        ldx #5
        bne a3_ch
; a3_tp: A = RC_STASH / RC_FETCH: the title (LIN, 41 bytes) <-> the page of the REU where this node's folders are kept (byte 200 on)
a3_tp   pha
        lda #<LIN
        sta reu_c64
        lda #>LIN
        sta reu_c64+1
        lda #200
        sta reu_off
        lda #41
        sta reu_len
        lda #0
        sta reu_len+1
        lda bk_off
        asl a
        asl a
        clc
        adc #48
        adc cur
        sta reu_off+1
        lda #LST_BANK + 1
        sta reu_bank
        pla
        jmp reu_do
m_badlv .null "Level 0-3."
m_crlf  .byte 13, 10, 0

; ---- op 3: the tree of the entry: PROF/<area folder>/<NAME>, kept in PF_SCRATCH (the place pa_files looks at)
a3_del  ldx cur
        lda n_area,x
        jsr ar_dir              ; sc_dir = the area's folder (with the folders on the way)
        ldy #0
_p0     lda s_prof,y
        sta PF_SCRATCH,y
        iny
        cpy #5
        bcc _p0
        ldx #0
_p1     lda sc_dir,x
        beq _p2
        sta PF_SCRATCH,y
        inx
        iny
        bne _p1
_p2     lda #'/'
        sta PF_SCRATCH,y
        iny
        ldx #0
_p3     lda SV+2,x
        beq _p4
        sta PF_SCRATCH,y
        iny
        inx
        bne _p3
_p4     lda #0
        sta PF_SCRATCH,y
        sty a3root              ; (the length of the path of the entry itself: the end when it has been taken out)
        lda #255
        sta a3cnt
a3_lp   dec a3cnt
        beq a3_bad
        ldx #0                  ; everything in the folder (pa_files with "folders only" never ends in a folder that has none)
        jsr pa_files
        bcs _rd                 ; (an empty folder is "not there" to pa_files)
        cpx #0
        beq _rd
        lda #0
        sta a3p
        sta a3fl
_f      jsr a3_cd
        lda #<TR_BASE
        clc
        adc a3p
        sta ZP_STR
        lda #>TR_BASE
        adc #0
        sta ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        beq _fe                 ; (the last zero)
_nm     lda (ZP_STR),y
        sta PB,y
        beq _nz
        iny
        bne _nm
_nz     iny
        sty a3l
        jsr a3_rm               ; a file goes; so does an empty folder; a folder with something in it says no: that is where it goes on
        bcc _nx
        lda a3fl
        bne _nx
        inc a3fl
        lda a3p
        sta a3fo
_nx     lda a3p
        clc
        adc a3l
        sta a3p
        bcc _f                  ; (a listing is shorter than a page)
_fe     lda a3fl
        beq a3_lp               ; all of them went: list again (a long folder is longer than the room), then the folder itself
        jsr a3_end              ; down into the folder that would not go
        cpy #34
        bcs a3_bad              ; (no room for another level)
        lda #'/'
        sta PF_SCRATCH,y
        iny
        ldx a3fo
_dn     lda TR_BASE,x
        sta PF_SCRATCH,y
        beq a3_lp
        iny
        inx
        bne _dn
        beq a3_bad
_rd     jsr a3_end              ; the folder is empty: from the parent
        dey
_sl     lda PF_SCRATCH,y        ; the last / : what follows is the name, the rest is the parent
        cmp #'/'
        beq _sf
        dey
        bne _sl
_sf     sty a3l
        lda #0
        sta PF_SCRATCH,y
        jsr a3_cd
        ldy a3l
        iny
        ldx #0
_ln     lda PF_SCRATCH,y
        sta PB,x
        beq _lz
        iny
        inx
        bne _ln
_lz     jsr a3_rm
        bcs a3_bad              ; (a folder that will not go)
        lda a3l
        cmp a3root
        bcs a3_lp               ; (not the entry itself yet)
a3_done lda #<m_gonef
        ldy #>m_gonef
        bne a3_say
a3_bad  lda #<m_stay
        ldy #>m_stay
a3_say  jsr put_v108
        lda #0
        sta bi_gstr + 19 * 32
        clc
        rts
; a3_end: Y = the length of PF_SCRATCH's path
a3_end  ldy #0
_e      lda PF_SCRATCH,y
        beq _d
        iny
        bne _e
_d      rts
; a3_cd: the DOS folder is PF_SCRATCH
a3_cd   lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jmp dos_dir
; a3_rm: DOS delete of PB (in the folder a3_cd made the current one)
a3_rm   lda #<PB
        sta ZP_STR
        lda #>PB
        sta ZP_STR+1
        lda #1
        sta dos_hdr
        lda #9
        sta dos_hdr+1
        ldx #2
        jsr dos_str
        jmp dos_send

s_prof  .text "PROF/"
a3root  .byte 0
a3cnt   .byte 0
a3p     .byte 0
a3l     .byte 0
a3fl    .byte 0
a3fo    .byte 0
m_gonef .null "Deleted."
m_stay  .null "Some files stay."
