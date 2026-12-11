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

a3_entry jsr a3_del
        clc
        rts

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
