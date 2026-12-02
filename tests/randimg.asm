; RANDIMG.ASM - shows a random ANSI picture, never the same one twice until all have been seen (C-Net's RandomImage).
;   64tass -b -C -B -o RANDIMG.PF src/RANDIMG.ASM   (tools/build.py does this and the rest)
; PICS.LST is one picture per line (the name without .ANS, up to 12 characters; tools/mkindex.py makes it): to add a
; picture, copy NAME.ANS into the folder and run mkindex.py again, there is nothing to rebuild.
; ANSI callers get PICS.LST and IMAGES/ (.ANS); PETSCII callers get PETS.LST and PETSCII/ (the board shows NAME.P80 or
; NAME.P40 by the caller's width). A caller on ASCII, or one whose list is not there, is not shown anything.
; Y or Return: another one, N leaves.
        .enc "none"
        .include "../sdk/u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

MAXPICS = 144                   ; the size of the 'seen' bitmap in PF_STATE (18 bytes)
seen    = PF_STATE+18           ; how many pictures were shown since the bitmap was cleared
p_ptr   = PF_SCRATCH+200        ; the text of PICS.LST (it stays in the transient buffer while this event runs)
p_cnt   = PF_SCRATCH+202
p_idx   = PF_SCRATCH+203
p_msk   = PF_SCRATCH+204
kind    = PF_STATE+19           ; 0 ANSI, 9 PETSCII: the offset of the list name, and of the folder name (x 8 / 9)

pf_enter:
        jsr api_term
        ldy #0
        cmp #1                  ; ANSI
        beq _ok
        ldy #1
        cmp #2                  ; PETSCII
        beq _ok
        lda #PF_LEAVE
        rts
_ok     sty kind
        lda #1
        jsr api_mode            ; single keys
        jmp show_one

pf_input:
        cmp #13
        beq show_one
        and #$DF
        cmp #'Y'
        beq show_one
        cmp #'N'
        beq _bye
        lda #PF_STAY
        rts
_bye    lda kind
        beq _nb
        lda #<s_low             ; a PETSCII caller: back to lower case now that he is done
        ldy #>s_low
        jsr api_print
_nb     lda #<s_nl
        ldy #>s_nl
        jsr api_mci
        lda #PF_LEAVE
        rts

show_one:
        ldx kind                ; PF_SCRATCH = "PICS.LST" or "PETS.LST"
        beq _l0
        ldx #9
_l0     ldy #0
_n      lda n_list,x
        sta PF_SCRATCH,y
        inx
        iny
        cpy #9
        bcc _n
        jsr api_read_own
        bcs _gone
        sta p_ptr
        sty p_ptr+1
        sta $FB
        sty $FC
        ldy #0                  ; count the names: runs of characters above the space
        sty p_cnt
        ldx #0                  ; X = 1 inside a name
_c      lda ($FB),y
        beq _cd
        cmp #' '+1
        bcc _sep
        cpx #0
        bne _nx
        inc p_cnt
        ldx #1
        bne _nx
_sep    ldx #0
_nx     iny
        bne _c
        inc $FC
        bne _c
_cd     lda p_cnt
        beq _gone
        cmp #MAXPICS+1
        bcc _cnt
        lda #MAXPICS
        sta p_cnt
_cnt    lda seen
        cmp p_cnt
        bcc _pick
        lda #0                  ; all of them were shown: start again
        ldx #17
_z      sta PF_STATE,x
        dex
        bpl _z
        sta seen
_pick   jsr api_rand
        cmp p_cnt
        bcs _pick
        sta p_idx
        and #7
        tay
        lda bits,y
        sta p_msk
        lda p_idx
        lsr a
        lsr a
        lsr a
        tax
        lda PF_STATE,x
        and p_msk
        bne _pick               ; seen already
        lda PF_STATE,x
        ora p_msk
        sta PF_STATE,x
        inc seen
        lda p_ptr               ; find the p_idx'th name
        sta $FB
        lda p_ptr+1
        sta $FC
        ldy #0
_sk     lda ($FB),y             ; skip the characters at or below the space
        beq _gone
        cmp #' '+1
        bcs _nm
        jsr step
        jmp _sk
_nm     lda p_idx
        beq _cp
        dec p_idx
_ov     lda ($FB),y             ; over this name
        beq _gone
        cmp #' '+1
        bcc _sk
        jsr step
        jmp _ov
_cp     sty p_idx               ; (Y = the place in the list)
        ldx #0                  ; the name goes after IMAGES/ or PETSCII/ (api_show takes SUB/NAME: a folder of the PFile)
        lda kind
        beq _f0
        ldx #8
_f0     ldy #0
_pf     lda n_img,x
        beq _pe
        sta PF_SCRATCH,y
        inx
        iny
        bne _pf
_pe     tya
        tax                     ; X = where the name goes
        ldy p_idx
_cl     lda ($FB),y
        cmp #' '+1
        bcc _ce
        cpx #8+12
        bcs _ce
        sta PF_SCRATCH,x
        inx
        jsr step
        jmp _cl
_ce     lda #0
        sta PF_SCRATCH,x
        lda #<s_cls             ; clear, then the picture (a PETSCII caller: his own clear screen, not ESC [ 2 J)
        ldy #>s_cls
        ldx kind
        beq _c1
        lda #<s_clp
        ldy #>s_clp
_c1     jsr api_print
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_show
        bcc _shown
        lda #<s_miss            ; PICS.LST names a picture that is not in the folder
        ldy #>s_miss
        jsr api_mci
_shown  lda #<s_more            ; (a PETSCII picture may leave the caller in upper case/graphics: the PETSCII prompt is all
        ldy #>s_more            ; lower case, which reads in either character set, so the set is left alone until he says no)
        ldx kind
        beq _al
        lda #<s_morep
        ldy #>s_morep
_al     jsr api_mci
        jsr api_flush           ; the keys that piled up while the picture was drawn (a held Y) are dropped: only a new answer counts
        lda #PF_STAY
        rts
_gone   lda #PF_LEAVE
        rts

step    iny
        bne _s
        inc $FC
_s      rts

bits    .byte 1, 2, 4, 8, 16, 32, 64, 128
n_img   .null "IMAGES/"                 ; 8 bytes each
        .null "PETSCII/"
n_list  .null "PICS.LST"
        .null "PETS.LST"
s_low   .byte 14, 0
s_cls   .text 27, "[2J", 27, "[H", 0
s_clp   .byte 147, 0
s_miss  .text 25, "n1", "(that picture is not in the folder)", 0
s_nl    .text 25, "n1", 0
s_more  .text 25, "n1", 25, "c6Would you like to see another (", 25, "ca", "Y", 25, "c6", "/", 25, "cb", "n", 25, "c6", ")? ", 25, "cf", 0
s_morep .text 25, "n1", 25, "c6would you like to see another (", 25, "ca", "y", 25, "c6", "/", 25, "cb", "n", 25, "c6", ")? ", 25, "cf", 0
