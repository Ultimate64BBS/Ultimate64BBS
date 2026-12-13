; ovl_adopt.asm - ADOPT.OVL: A inside a file base (UDBOARDS): the files of the base's FILES folder that no post has (put there by FTP) are listed,
; numbered; "A n" or "A name" makes a post of one of them: the size is read from the disk, then the description is asked as after an upload
; (the editor with e_pur 2, e_ad = 1: leaving it without saving keeps the file). AREAED.OVL hands over (op 1): in a base A is not an entry of a list.
; A file has a post when a live post of the base has its first 12 characters as its name (the list shows 12).

        .enc "none"
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp ad_entry

REC     = PF_SCRATCH            ; the index record (64 bytes)
PTH     = PF_SCRATCH + 64       ; a folder (64 bytes)
NMB     = PF_SCRATCH + 128      ; a file name (32 bytes)
OUT     = PF_SCRATCH
STASH   = PF_SCRATCH + 160
MAXF    = 48                    ; files looked at

ad_entry lda #>(ov_clc-1)       ; (the return goes to the core, not into this overlay: the prompt's overlay replaces it in the window)
        pha
        lda #<(ov_clc-1)
        pha
        jmp ad_main
ad_main lda cmd_opp             ; the operand is "AREAED B" for A: its second word's first letter
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #0
_o1     lda (ZP_STR),y
        beq _ni
        iny
        cmp #' '
        bne _o1
_o2     lda (ZP_STR),y
        cmp #' '
        bne _o3
        iny
        bne _o2
_o3     and #$DF
        cmp #'B'
        beq _go
_ni     lda #<m_inbase
        ldy #>m_inbase
        jmp say
_go     jsr st_load
        jsr inf_get
        bcs _nb
        jsr fdir                ; PTH = the base's content folder (PROF/<area>/<base>)
        lda PTH+6               ; (PROF/UDBOARDS/...: only a file base has files to adopt)
        cmp #'D'
        bne _nfb
        ldx #63                 ; pa_files wants the folder at PF_SCRATCH
_cp     lda PTH,x
        sta PF_SCRATCH,x
        dex
        bpl _cp
        ldx #2                  ; (files only: a base also has _BBS and the folders of its posts)
        jsr pa_files            ; the names at TR_BASE, zero ended, a last zero
        bcs _none
        lda #<TR_BASE           ; a table of where the names are
        sta ZP_STR
        lda #>TR_BASE
        sta ZP_STR+1
        ldx #0
_w      ldy #0
        lda (ZP_STR),y
        beq _wd
        cpx #MAXF
        bcs _wd
        lda ZP_STR
        sta np_lo,x
        lda ZP_STR+1
        sta np_hi,x
        lda #0
        sta fl,x
        inx
_a1     lda (ZP_STR),y
        beq _a2
        iny
        bne _a1
_a2     tya
        sec
        adc ZP_STR
        sta ZP_STR
        bcc _w
        inc ZP_STR+1
        bne _w
_wd     stx nf
        lda #1                  ; the posts: every live one marks the file that has its name
        sta mn
        lda #0
        sta mn+1
_rl     lda mn
        cmp nx
        lda mn+1
        sbc nx+1
        bcs _rd
        jsr rec_get
        bcs _rn
        lda REC
        and #3
        cmp #1
        bne _rn
        ldx #0
_fk     cpx nf
        bcs _rn
        stx fk
        jsr cmpn
        bcs _fx
        ldx fk
        lda #1
        sta fl,x
_fx     ldx fk
        inx
        bne _fk
_rn     inc mn
        bne _rl
        inc mn+1
        bne _rl
_rd     lda cmd_arg
        bne _pick
; ---- no argument: the list of the files without a post
        lda #<s_head
        ldy #>s_head
        jsr p_str
        ldx #0
        stx an
_ls     cpx nf
        bcs _ld
        lda fl,x
        bne _ln
        inc an
        stx fk
        lda an
        ldy #0
        jsr o_dec
        lda #' '
        jsr o_ch
        ldx fk
        jsr nptr
        ldy #0
_pn     lda (ZP_STR),y
        beq _pe
        jsr o_ch
        iny
        bne _pn
_pe     lda #13
        jsr o_ch
        jsr o_flush
        ldx fk
_ln     inx
        bne _ls
_ld     lda an
        beq _none
        jmp to_prompt
_none   lda #<m_none
        ldy #>m_none
        jmp say
_nb     lda #<m_nobase
        ldy #>m_nobase
        jsr msg_named
        jmp to_prompt
_nfb    lda #<m_nofb            ; (a message base has no files to adopt)
        ldy #>m_nofb
        jmp say
; ---- A n, A name
_pick   lda cmd_arg
        cmp #'0'
        bcc _byname
        cmp #'9'+1
        bcs _byname
        jsr argnum              ; an = n
        lda an+1
        bne _no1
        ldx #0
_nn     cpx nf
        bcs _no1
        lda fl,x
        bne _nx
        dec an
        beq _got
_nx     inx
        bne _nn
_no1    lda #<m_nofile
        ldy #>m_nofile
        jmp say
_byname ldx #0
_bn     cpx nf
        bcs _no1
        stx fk
        jsr nptr
        ldy #0
_bc     lda (ZP_STR),y
        jsr up
        sta t0
        lda cmd_arg,y
        jsr up
        cmp t0
        bne _bx
        cmp #0
        beq _bh
        iny
        bne _bc
_bx     ldx fk
        inx
        bne _bn
_bh     ldx fk
_got    stx fk
        jsr nptr
        ldy #0                  ; the name, 31 characters at most
_nm     lda (ZP_STR),y
        sta STASH,y
        beq _nd
        iny
        cpy #31
        bcc _nm
        lda #0
        sta STASH,y
_nd     jsr fdir                ; (reading the index records used PTH for the shard's folder: the base's own folder again)
        lda #<PTH               ; the size: the file is opened for it
        ldy #>PTH
        jsr pf_cd
        bcs _no1
        lda #DA_READ
        ldx #<STASH
        ldy #>STASH
        jsr dos_open
        bcs _no1
        jsr dos_info
        ldx #3
_sz     lda uci_resp,x
        sta ad_s,x
        dex
        bpl _sz
        jsr dos_close
        ldx #0                  ; the state page of the editor, as ZRECV.OVL makes it
        txa
_z      sta ED_ST,x
        inx
        bne _z
        lda #2
        sta e_pur
        lda #1
        sta e_ad
        lda #OVL_MSGS           ; (the save goes to MSGS.OVL first: the date, the poster)
        sta e_ovl
        ldx #0
_en     lda STASH,x
        sta e_sub,x
        beq _ee
        inx
        bne _en
_ee     ldy #0                  ; the size in digits
_dv     lda #0
        sta ad_r
        ldx #32
_b      asl ad_s
        rol ad_s+1
        rol ad_s+2
        rol ad_s+3
        rol ad_r
        lda ad_r
        cmp #10
        bcc _nb2
        sbc #10
        sta ad_r
        inc ad_s
_nb2    dex
        bne _b
        lda ad_r
        ora #'0'
        pha
        iny
        lda ad_s
        ora ad_s+1
        ora ad_s+2
        ora ad_s+3
        bne _dv
        sty e_up
        ldx #0
_pl     pla
        sta e_ud,x
        inx
        dey
        bne _pl
        jsr p_stout             ; the page goes to the REU
        lda #OVL_ED
        sta ov_chain
        lda #1
        sta ov_chain+1
        clc
        rts

; nptr: X = a file: ZP_STR = its name
nptr    lda np_lo,x
        sta ZP_STR
        lda np_hi,x
        sta ZP_STR+1
        rts
; cmpn: file fk against the name of the record (12 characters). C=0: the same
cmpn    ldx fk
        jsr nptr
        ldy #0
_c      lda (ZP_STR),y
        jsr up
        sta t0
        lda REC+41,y
        jsr up
        cmp t0
        bne _no
        cmp #0
        beq _yes
        iny
        cpy #12
        bcc _c
_yes    clc
        rts
_no     sec
        rts
up      cmp #'a'
        bcc _r
        cmp #'z'+1
        bcs _r
        and #$DF
_r      rts

fk      .byte 0
nf      .byte 0
ad_s    .fill 4, 0
ad_r    .byte 0
np_lo   .fill MAXF, 0
np_hi   .fill MAXF, 0
fl      .fill MAXF, 0
; fdir: PTH = the base's content folder (the uploaded files, under their own names)
fdir    jmp bdir                ; (the files are in the folder of the base itself)
say     jsr msg_named           ; AY = a message, then the prompt (this runs outside the list)
        jmp to_prompt
s_head  .null 13, "Files without a post:", 13   ; (the heading of the list stays here: the list of names is in the buffer a message would use)
        .include "msgmac.inc"
m_none  #named "UDANONE"
m_inbase #named "UDNOTIN"
m_nobase #named "UDNOBASE"
m_nofb  #named "UDNOMB"
m_nofile #named "UDNOFILE"

MS3     = 0
MS_BD  = 0
MS_PTR  = 0                     ; the parts of mslib.asm this overlay uses (the pointer, lnk_rep, argnum and argmsg)
MS_LNK  = 0
MS_ARG  = 1
MS5     = 0
MSG_DEF = SCR_MUD            ; the messages of this overlay are sections of the UDBOARDS module (system/udboards/MODULE.TXT)
msg_flush = o_flush
        .include "mslib.asm"
        .include "msg.inc"
