; pfadm.asm - the area editor: the sysop commands of an area (see docs/areas.md)
;   A add an entry   AL add a directory   AT edit an entry   K kill an entry   ML x y move an entry   X alphabetize
; Started by lines of the area's command file:   A, ADD  3  pfile PFADM A    (the text after the name arrives in front of what was typed)
; It rewrites NAME.LST of the area the caller is in (the entries are lines "ITEM  level  kind NAME description", the kind is pfile, area or file).
        .enc "none"
        .include "../sdk/u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

TB      = $7600                 ; the text of the list (api_menu_read puts it there)
SORT    = $8600                 ; the sorted copy
MAXI    = 24                    ; entries in one list
S_STEP  = PF_STATE + 0
S_CMD   = PF_STATE + 1
S_NUM   = PF_STATE + 2
S_LVL   = PF_STATE + 4
S_KIND  = PF_STATE + 5          ; the kind of the entry: p (pfile), a (area) or f (file)
S_NAME  = PF_STATE + 16         ; 10
S_DESC  = PF_STATE + 28         ; 60
S_ONAME = PF_STATE + 90         ; 10: the folder name before it is edited (AT)
ZP      = $FB
ZQ      = $FD

C_A = 1
C_AL = 2
C_AT = 3
C_K = 4
C_ML = 5
C_X = 6

pf_enter:
        jsr en2
        clc
        rts
pf_input:
        jsr in2
        clc
        rts

; ---- pf_enter: AY = "CMD args"
en2:    sta ZP
        sty ZP+1
        ldy #0
_sk     lda (ZP),y
        cmp #' '
        bne _w
        iny
        bne _sk
_w      ldx #0                  ; the command word
_cw     lda (ZP),y
        beq _cd
        cmp #' '
        beq _cd
        cpx #3
        bcs _cd
        jsr upc
        sta word,x
        inx
        iny
        bne _cw
_cd     lda #0
        sta word,x
        tya                     ; the rest: the numbers
        clc
        adc ZP
        sta ZP
        bcc _n1
        inc ZP+1
_n1     jsr getnum
        sta arg1
        jsr getnum
        sta arg2
        lda #C_A
        ldx #<w_a
        ldy #>w_a
        jsr isw
        beq _go
        lda #C_AL
        ldx #<w_al
        ldy #>w_al
        jsr isw
        beq _go
        lda #C_AT
        ldx #<w_at
        ldy #>w_at
        jsr isw
        beq _go
        lda #C_K
        ldx #<w_k
        ldy #>w_k
        jsr isw
        beq _go
        lda #C_ML
        ldx #<w_ml
        ldy #>w_ml
        jsr isw
        beq _go
        lda #C_X
        ldx #<w_x
        ldy #>w_x
        jsr isw
        beq _go
        lda #<m_unk
        ldy #>m_unk
        jmp say_leave
_go     sta S_CMD
        lda #0
        sta S_STEP
        cmp S_CMD
        lda S_CMD
        cmp #C_A
        bne _c2
        jmp start_add
_c2     cmp #C_AL
        bne _c3
        jmp start_dir
_c3     cmp #C_AT
        bne _c4
        jmp start_at
_c4     cmp #C_K
        bne _c5
        jmp do_kill
_c5     cmp #C_ML
        bne _c6
        jmp do_move
_c6     jmp do_sort

; isw: word = the string at X/Y ? A is kept in 'cand'; Z=1 when equal
isw:    sta cand
        stx ZQ
        sty ZQ+1
        ldy #0
_i      lda (ZQ),y
        cmp word,y
        bne _no
        cmp #0
        beq _yes
        iny
        bne _i
_yes    lda cand
        ldx #0                  ; Z=1
        rts
_no     lda #1                  ; Z=0
        rts

; getnum: the number at (ZP) (spaces first) -> A (0 when there is none), ZP moves on
getnum: ldy #0
_s      lda (ZP),y
        cmp #' '
        bne _d
        jsr zinc
        jmp _s
_d      lda #0
        sta tmp
_l      lda (ZP),y
        sec
        sbc #'0'
        cmp #10
        bcs _r
        sta tmp2
        lda tmp
        asl a
        asl a
        clc
        adc tmp
        asl a
        clc
        adc tmp2
        sta tmp
        jsr zinc
        jmp _l
_r      lda tmp
        rts
zinc:   inc ZP
        bne _z
        inc ZP+1
_z      rts

; upc: A = a letter typed by an ASCII or a PETSCII caller -> a capital
upc:    cmp #'a'
        bcc _p
        cmp #'z'+1
        bcs _p
        and #$DF
        rts
_p      cmp #$C1
        bcc _x
        cmp #$DB
        bcs _x
        and #$7F
_x      rts

; ---- messages and prompts
say:    jsr api_mci
        rts
say_leave:
        jsr api_mci
        lda #PF_LEAVE
        rts

; ---- the list file
setname:                        ; PF_SCRATCH = NAME.LST of the caller's area
        jsr api_area
        stx ZQ
        sty ZQ+1
        ldy #0
_c      lda (ZQ),y
        beq _e
        sta PF_SCRATCH,y
        iny
        bne _c
_e      ldx #0
_x      lda n_lst,x
        sta PF_SCRATCH,y
        beq _d
        inx
        iny
        bne _x
_d      rts

; load: the list into TB, the entries indexed. C=1 when the caller is in no area.
load:   jsr api_area
        cmp #0
        bne _a
        sec
        rts
_a      jsr setname
        jsr api_menu_read
        jmp index

; index: ip[1..cnt] = the start of each ITEM line, endp = the end of the text
index:  lda #0
        sta cnt
        lda #<TB
        sta ZP
        lda #>TB
        sta ZP+1
_ln     ldy #0
        lda (ZP),y
        bne _l1
        jmp _end
_l1     ldy #0
        lda (ZP),y
        jsr upc
        cmp #'I'
        bne _nx
        iny
        lda (ZP),y
        jsr upc
        cmp #'T'
        bne _nx
        iny
        lda (ZP),y
        jsr upc
        cmp #'E'
        bne _nx
        iny
        lda (ZP),y
        jsr upc
        cmp #'M'
        bne _nx
        lda cnt
        cmp #MAXI
        bcs _nx
        inc cnt
        ldx cnt
        lda ZP
        sta ipl,x
        lda ZP+1
        sta iph,x
_nx     jsr nextline
        jmp _ln
_end    lda ZP
        sta endp
        lda ZP+1
        sta endp+1
        clc
        rts

; nextline: ZP -> the start of the next line (or the end mark)
nextline:
        ldy #0
_l      lda (ZP),y
        beq _r
        jsr zinc
        cmp #10
        bne _l
_r      rts

save:   jsr setname
        lda #<TB
        ldy #>TB
        jsr api_menu_write
        rts

; ---- item p (ZP) parse: pl, pn, pd, pe (the level char, the name, the description, the end of the line)
parse:  ldy #4
_a      lda (ZP),y
        cmp #' '
        bne _b
        iny
        bne _a
_b      sty pl
_c      lda (ZP),y              ; the level word
        beq _x
        cmp #' '
        beq _d
        iny
        bne _c
_d      lda (ZP),y
        cmp #' '
        bne _ek
        iny
        bne _d
_ek     sta pk                  ; the kind word: its first letter (p, a or f)
_e      lda (ZP),y              ; the kind word
        beq _x
        cmp #' '
        beq _f
        iny
        bne _e
_f      lda (ZP),y
        cmp #' '
        bne _g
        iny
        bne _f
_g      sty pn
_h      lda (ZP),y              ; the name
        beq _x
        cmp #' '
        beq _i
        cmp #13
        beq _x
        cmp #10
        beq _x
        iny
        bne _h
_i      sty pne
_j      lda (ZP),y
        cmp #' '
        bne _k
        iny
        bne _j
_k      sty pd
_m      lda (ZP),y              ; the end of the description
        beq _z
        cmp #13
        beq _z
        cmp #10
        beq _z
        iny
        bne _m
_z      sty pe
        rts
_x      sty pn                  ; a line without all parts: empty fields
        sty pne
        sty pd
        sty pe
        rts

; itemptr: A = n -> ZP = ip[n]
itemptr:
        tax
        lda ipl,x
        sta ZP
        lda iph,x
        sta ZP+1
        rts

; cutline: delete the line at ZP (to the next line)
cutline:
        lda ZP
        sta ZQ
        lda ZP+1
        sta ZQ+1
        jsr nextline            ; ZP = the next line
_m      ldy #0
        lda (ZP),y
        sta (ZQ),y
        beq _d
        jsr zinc
        inc ZQ
        bne _m
        inc ZQ+1
        bne _m
_d      rts

; putline: insert linebuf (llen bytes) at ZP; endp is the end mark of the text (index set it)
putline:
        lda endp
        sta ZQ
        lda endp+1
        sta ZQ+1
_b      ldy #0                  ; copy the byte at ZQ up by llen, back to ZP
        lda (ZQ),y
        ldy llen
        sta (ZQ),y
        lda ZQ
        cmp ZP
        bne _s
        lda ZQ+1
        cmp ZP+1
        beq _in
_s      lda ZQ
        bne _s2
        dec ZQ+1
_s2     dec ZQ
        jmp _b
_in     ldy #0
_c      cpy llen
        beq _r
        lda linebuf,y
        sta (ZP),y
        iny
        bne _c
_r      rts

; mkline: build linebuf: "ITEM  L  kind NAME desc" CRLF from S_LVL, S_KIND, S_NAME, S_DESC
mkline: ldx #0
        ldy #0
_a      lda t_item,y
        sta linebuf,x
        inx
        iny
        cpy #6
        bcc _a
        lda S_LVL
        clc
        adc #'0'
        sta linebuf,x
        inx
        ldy #0
        lda #' '
        sta linebuf,x
        inx
        sta linebuf,x
        inx
        ldy #0                  ; the kind word and a space
        lda S_KIND
        cmp #'p'
        beq _kc
        ldy #6
        cmp #'a'
        beq _kc
        ldy #11
_kc     lda t_kw,y
        sta linebuf,x
        inx
        iny
        cmp #' '
        bne _kc
        ldy #0
_n      lda S_NAME,y
        beq _nd
        sta linebuf,x
        inx
        iny
        bne _n
_nd     lda #' '
        sta linebuf,x
        inx
        ldy #0
_d      lda S_DESC,y
        beq _dd
        sta linebuf,x
        inx
        iny
        cpy #50
        bcc _d
_dd     lda #13
        sta linebuf,x
        inx
        lda #10
        sta linebuf,x
        inx
        stx llen
        rts

; addend: the line goes to the end of the text (a line break first when the text does not end in one)
addend: lda endp
        sta ZP
        lda endp+1
        sta ZP+1
        lda endp                ; no text: nothing before
        cmp #<TB
        bne _t
        lda endp+1
        cmp #>TB
        beq _go
_t      lda endp
        sta ZQ
        lda endp+1
        sta ZQ+1
        lda ZQ
        bne _t2
        dec ZQ+1
_t2     dec ZQ
        ldy #0
        lda (ZQ),y              ; the byte before the end
        cmp #10
        beq _go
        ldx llen                ; add CR LF in front of the line
_sh     lda linebuf-1,x
        sta linebuf+1,x
        dex
        bne _sh
        lda #13
        sta linebuf
        lda #10
        sta linebuf+1
        inc llen
        inc llen
_go     jmp putline

; ================= A: add an entry
start_add:
        jsr load
        lda cnt
        cmp #MAXI
        bcc _ok
        lda #<m_full
        ldy #>m_full
        jmp say_leave
_ok     lda #1
        sta S_STEP
        lda #<n_pfdir           ; the folders there are, so nobody has to remember them
        ldy #>n_pfdir
        jsr list_dirs
        lda #<p_name
        ldy #>p_name
        jsr say
        lda #PF_STAY
        rts

; puts_a: AY = a zero ended ASCII text, sent a character at a time; a PETSCII caller gets the letters converted
; (A-Z -> $C1-$DA, a-z -> $41-$5A, as the screen interpreter does). Everything it keeps is in the state block.
puts_a:
        sta PP
        sty PP+1
        jsr api_term
        sta PT
_pl     lda PP
        sta $FB
        lda PP+1
        sta $FC
        ldy #0
        lda ($FB),y
        beq _pr
        inc PP
        bne _pk
        inc PP+1
_pk     ldx PT
        cpx #2
        bne _po
        cmp #'A'
        bcc _po
        cmp #'Z'+1
        bcs _plo
        clc
        adc #$80
        bne _po
_plo    cmp #'a'
        bcc _po
        cmp #'z'+1
        bcs _po
        sec
        sbc #$20
_po     jsr api_putc
        jmp _pl
_pr     rts

; list_dirs: AY = a folder below the board's (zero ended): "Folders: A B C" for the folders in it, nothing when there are none
LD_P    = PF_STATE + 100        ; where the next name is
LD_N    = PF_STATE + 102        ; names left
PP      = PF_STATE + 104        ; puts_a: the next character
S_ADOPT = PF_STATE + 112        ; AL: 1 when the list file is there already
LD_C    = PF_STATE + 110        ; names copied
inbuf   = PF_STATE + 116        ; 72: the line typed (the state block has room; the code area has not: it ends at $EFFF)
used    = PF_STATE + 188        ; MAXI+2
LD_S    = PF_STATE + 108        ; list_dirs: the folder asked for
PT      = PF_STATE + 106        ; puts_a: the caller's terminal
list_dirs:
        sta LD_S
        sty LD_S+1
        jsr ld_get
        bcs _none
        cpx #0
        beq _none
        lda #<m_flds            ; (the screen interpreter reuses the board's buffers: the list is fetched again after it)
        ldy #>m_flds
        jsr api_mci
        jsr ld_get
        bcs _none
        cpx #0
        beq _none
        stx LD_N                ; the board reuses the buffer the names are in as soon as something is printed: they are copied
        sta $FB                 ; into PF_SCRATCH (as many whole names as fit)
        sty $FC
        lda #0
        sta LD_C
        tax
        tay
_cn     lda LD_C
        cmp LD_N
        beq _cd
        cpx #230
        bcs _cd
_cy     lda ($FB),y
        pha
        sta PF_SCRATCH,x
        inx
        iny
        bne _cs
        inc $FC
_cs     pla
        bne _cy
        inc LD_C
        bne _cn
_cd     lda #0
        sta PF_SCRATCH,x
        lda LD_C
        beq _none
        sta LD_N
        lda #<PF_SCRATCH
        sta LD_P
        lda #>PF_SCRATCH
        sta LD_P+1
_nm     lda LD_P
        ldy LD_P+1
        jsr puts_a
        lda #' '
        jsr api_putc
        lda LD_P                ; over this name
        sta $FB
        lda LD_P+1
        sta $FC
        ldy #0
_e      lda ($FB),y
        beq _ee
        iny
        bne _e
_ee     iny
        tya
        clc
        adc LD_P
        sta LD_P
        bcc _n
        inc LD_P+1
_n      dec LD_N
        bne _nm
_none   rts
; ld_get: the folders below the folder named at LD_S -> AY = the names, X = how many (C=1: none)
ld_get:
        lda LD_S
        sta $FB
        lda LD_S+1
        sta $FC
        ldy #0
_c      lda ($FB),y
        sta PF_SCRATCH,y
        beq _d
        iny
        bne _c
_d      ldx #1                  ; folders only
        jmp api_files
n_pfdir .null "LOCAL/MODULES/PFILES"
m_flds  .text 25, "n1", 25, "c6", "Folders: ", 25, "c7", 0

; ================= AL: add a directory
start_dir:
        jsr load
        lda cnt
        cmp #MAXI
        bcc _ok
        lda #<m_full
        ldy #>m_full
        jmp say_leave
_ok     lda #1
        sta S_STEP
        lda #<n_pfdir           ; the PFile folders: those names are taken
        ldy #>n_pfdir
        jsr list_dirs
        lda #<p_dir
        ldy #>p_dir
        jsr say
        lda #PF_STAY
        rts

; ================= AT: edit an entry
start_at:
        jsr load
        lda arg1
        beq _bad
        cmp cnt
        beq _ok
        bcs _bad
_ok     sta S_NUM
        jsr itemptr
        jsr parse
        jsr getdesc             ; S_DESC = the old description (shown), S_LVL the old level
        lda #1
        sta S_STEP
        jsr at_show
        lda #PF_STAY
        rts
_bad    lda #<m_num
        ldy #>m_num
        jmp say_leave

; at_show: the table of the entry in S_NUM (the look of EU and EA: the items numbered, "Enter the # of the item to change")
at_show:
        lda #<t_at1
        ldy #>t_at1
        jsr say
        lda S_NUM
        ldy #0
        jsr api_num
        lda #<t_at2f
        ldy #>t_at2f
        jsr say
        lda #<S_NAME
        ldy #>S_NAME
        jsr puts_a
        lda #<t_at2
        ldy #>t_at2
        jsr say
        lda #<S_DESC
        ldy #>S_DESC
        jsr puts_a
        lda #<t_at3
        ldy #>t_at3
        jsr say
        lda S_LVL
        clc
        adc #'0'
        jsr api_putc
        lda #<t_at5
        ldy #>t_at5
        jmp say

; getdesc: the parsed item at ZP -> S_NAME, S_DESC, S_LVL
getdesc:
        ldy pl
        lda (ZP),y
        sec
        sbc #'0'
        sta S_LVL
        ldy pn
        ldx #0
_n      lda (ZP),y
        cmp #' '
        beq _nd
        cmp #13
        beq _nd
        cmp #10
        beq _nd
        cmp #0
        beq _nd
        cpx #9
        bcs _nd
        sta S_NAME,x
        inx
        iny
        bne _n
_nd     lda #0
        sta S_NAME,x
        ldy pd
        ldx #0
_d      cpy pe
        bcs _dd
        lda (ZP),y
        cpx #58
        bcs _dd
        sta S_DESC,x
        inx
        iny
        bne _d
_dd     lda #0
        sta S_DESC,x
        rts

; ================= K: kill an entry
do_kill:
        jsr load
        lda arg1
        beq _bad
        cmp cnt
        beq _ok
        bcs _bad
_ok     pha
        jsr itemptr
        jsr parse
        jsr getdesc
        jsr cutline
        jsr save
        pla
        lda #<m_gone
        ldy #>m_gone
        jsr say
        lda #<S_DESC
        ldy #>S_DESC
        jsr puts_a
        lda #<m_nl
        ldy #>m_nl
        jmp say_leave
_bad    lda #<m_num
        ldy #>m_num
        jmp say_leave

; ================= ML x y: move entry x to position y
do_move:
        jsr load
        lda arg1
        beq _bad
        cmp cnt
        beq _ok
        bcs _bad
_ok     lda arg2
        beq _bad
        cmp cnt
        beq _ok2
        bcs _bad
_ok2    lda arg1
        cmp arg2
        beq _same
        jsr itemptr             ; copy the line out
        lda #0
        sta llen
        ldy #0
_cp     lda (ZP),y
        beq _cd
        sta linebuf,y
        iny
        cmp #10
        bne _cp
_cd     sty llen
        jsr cutline
        jsr index               ; (the numbers moved)
        lda arg2
        cmp cnt
        beq _at                 ; (the numbers are those of the list without the moved entry)
        bcc _at
_last   lda cnt                 ; after the last one: behind it
        beq _end
        jsr itemptr
        jsr nextline
        jmp _put
_end    lda #<TB
        sta ZP
        lda #>TB
        sta ZP+1
        jmp _put
_at     lda arg2
        jsr itemptr
_put    jsr putline
        jsr save
_same   lda #<m_moved
        ldy #>m_moved
        jmp say_leave
_bad    lda #<m_num
        ldy #>m_num
        jmp say_leave

; ================= X: alphabetize the entries (by description)
do_sort:
        jsr load
        lda cnt
        beq _none
        ldx #1                  ; used[] = 0
        lda #0
_z      sta used,x
        inx
        cpx #MAXI+1
        bcc _z
        lda #<SORT              ; out = the lines that are not entries (as they are), then the entries in order
        sta dst
        lda #>SORT
        sta dst+1
        lda #<TB
        sta ZP
        lda #>TB
        sta ZP+1
_ln     ldy #0
        lda (ZP),y
        beq _items
        jsr isitem
        bcc _skipl
        jsr copyline            ; ZP -> dst (and ZP on)
        jmp _ln
_skipl  jsr nextline
        jmp _ln
_items  lda #0
        sta done
_pick   lda done
        cmp cnt
        bcs _fin
        lda #0
        sta best
        ldx #1
_f      lda used,x
        bne _nf
        lda best
        beq _take
        stx cand
        jsr compare             ; C=1: item cand sorts before best
        bcc _nf
        ldx cand
_take   stx best
_nf     inx
        cpx cnt
        beq _f
        bcc _f
        ldx best
        lda #1
        sta used,x
        txa
        jsr itemptr
        jsr copyline
        inc done
        jmp _pick
_fin    lda dst                 ; the end mark, then the sorted text goes back
        sta ZQ
        lda dst+1
        sta ZQ+1
        ldy #0
        tya
        sta (ZQ),y
        lda #<SORT
        sta ZP
        lda #>SORT
        sta ZP+1
        lda #<TB
        sta ZQ
        lda #>TB
        sta ZQ+1
_bk     ldy #0
        lda (ZP),y
        sta (ZQ),y
        beq _wr
        jsr zinc
        inc ZQ
        bne _bk
        inc ZQ+1
        bne _bk
_wr     jsr save
        lda #<m_sorted
        ldy #>m_sorted
        jmp say_leave
_none   lda #<m_none
        ldy #>m_none
        jmp say_leave

; isitem: the line at ZP starts with ITEM -> C=0
isitem: ldy #0
_l      lda (ZP),y
        jsr upc
        cmp t_item,y
        bne _n
        iny
        cpy #4
        bcc _l
        clc
        rts
_n      sec
        rts

; copyline: the line at ZP -> dst (a variable), both move on
copyline:
        lda dst
        sta ZQ
        lda dst+1
        sta ZQ+1
_c      ldy #0
        lda (ZP),y
        beq _r
        sta (ZQ),y
        inc ZQ
        bne _d
        inc ZQ+1
_d      jsr zinc
        cmp #10
        bne _c
_r      lda ZQ
        sta dst
        lda ZQ+1
        sta dst+1
        rts

; cmpkey: item A -> keyb (its description in capitals, 24 characters at most, zero ended)
cmpkey: jsr itemptr
        jsr parse
        ldy pd
        ldx #0
_k      cpy pe
        bcs _e
        cpx #24
        bcs _e
        lda (ZP),y
        jsr upc
        sta keyb,x
        inx
        iny
        bne _k
_e      lda #0
        sta keyb,x
        rts

; compare: does the description of item cand sort before the one of item best? C=1 yes
compare:
        lda best
        jsr cmpkey
        ldx #24
_cp     lda keyb,x
        sta keya,x
        dex
        bpl _cp
        lda cand
        jsr cmpkey
        ldy #0
_l      lda keyb,y
        cmp keya,y
        bne _d                  ; C=1 when keyb > keya, C=0 below
        cmp #0
        beq _eq
        iny
        bne _l
_eq     clc
        rts
_d      bcc _yes                ; below: yes
        clc
        rts
_yes    sec
        rts

; ---- pf_input: a line
in2:    sta ZP
        sty ZP+1
        jsr cutline2            ; the line -> inbuf (capitals kept as typed)
        lda S_CMD
        cmp #C_A
        bne _i2
        jmp in_add
_i2     cmp #C_AL
        bne _i3
        jmp in_dir
_i3     jmp in_at

cutline2:
        ldy #0
_c      lda (ZP),y
        sta inbuf,y
        beq _d
        iny
        cpy #70
        bcc _c
        lda #0
        sta inbuf,y
_d      rts

; upname: inbuf -> capitals into S_NAME (letters and digits, 8 at most). C=1 when empty or wrong
upname: ldy #0
        ldx #0
_l      lda inbuf,y
        beq _e
        cmp #' '
        beq _s
        jsr upc
        cmp #'0'
        bcc _bad
        cmp #'9'+1
        bcc _ok
        cmp #'A'
        bcc _bad
        cmp #'Z'+1
        bcs _bad
_ok     cpx #8
        bcs _bad
        sta S_NAME,x
        inx
_s      iny
        bne _l
_e      lda #0
        sta S_NAME,x
        cpx #0
        beq _bad
        clc
        rts
_bad    sec
        rts

in_add: lda S_STEP
        cmp #1
        bne _s2
        jsr upname
        bcs _no
        lda #<S_NAME
        ldy #>S_NAME
        jsr api_module_ok
        bcs _nomod
        lda #2
        sta S_STEP
        lda #<p_desc
        ldy #>p_desc
        jsr say
        lda #PF_STAY
        rts
_nomod  lda #<m_nomod
        ldy #>m_nomod
        jmp say_leave
_no     lda #<m_cancel
        ldy #>m_cancel
        jmp say_leave
_s2     cmp #2
        bne _s3
        jsr indesc
        lda #3
        sta S_STEP
        lda #<p_lvl
        ldy #>p_lvl
        jsr say
        lda #PF_STAY
        rts
_s3     lda #1
        sta S_LVL
        lda inbuf
        sec
        sbc #'0'
        cmp #4
        bcs _dl
        sta S_LVL
_dl     lda #'p'                ; A adds a PFile
        sta S_KIND
        jsr load
        jsr mkline
        jsr addend
        jsr save
        lda #<m_added
        ldy #>m_added
        jmp say_leave

; indesc: inbuf -> S_DESC (the name when empty)
indesc: jsr api_term           ; a PETSCII caller types $41-$5A for small letters and $C1-$DA for capitals: stored as ASCII
        sta PT
        ldy #0
_c      lda inbuf,y
        beq _e
        cpy #56
        bcs _e
        ldx PT
        cpx #2
        bne _st
        cmp #$C1
        bcc _lc
        cmp #$DB
        bcs _st
        and #$7F
        bne _st
_lc     cmp #$41
        bcc _st
        cmp #$5B
        bcs _st
        ora #$20
_st     sta S_DESC,y
        iny
        bne _c
_e      lda #0
        sta S_DESC,y
        cpy #0
        bne _r
        ldx #0
_n      lda S_NAME,x
        sta S_DESC,x
        beq _r
        inx
        bne _n
_r      rts

in_dir: lda S_STEP
        cmp #1
        bne _s2
        jsr upname
        bcs _no
        lda #<S_NAME            ; a PFile of that name, or a list that is there already: refused
        ldy #>S_NAME
        jsr api_module_ok
        bcc _ex
        ldx #0
_f      lda S_NAME,x
        sta PF_SCRATCH,x
        beq _fd
        inx
        bne _f
_fd     ldy #0
_g      lda n_lst,y
        sta PF_SCRATCH,x
        beq _gd
        inx
        iny
        bne _g
_gd     lda #0                  ; a list of that name that is there already (K left it behind) is taken into this list again
        sta S_ADOPT
        jsr api_menu_read
        bcs _nl
        inc S_ADOPT
_nl     lda #2
        sta S_STEP
        lda #<p_dtitle
        ldy #>p_dtitle
        jsr say
        lda #PF_STAY
        rts
_ex     lda #<m_exists
        ldy #>m_exists
        jmp say_leave
_no     lda #<m_cancel
        ldy #>m_cancel
        jmp say_leave
_s2     jsr indesc              ; the title
        lda S_ADOPT
        bne _ent
        jsr load
        lda cnt                 ; its list: the title with its number in the parent list
        clc
        adc #1
        sta tmp
        ldx #0
_t      lda t_title,x
        sta TB,x
        beq _td
        inx
        bne _t
_td     lda tmp
        jsr put2                ; (n)
        ldy #0
_d      lda S_DESC,y
        beq _dd
        sta TB,x
        inx
        iny
        bne _d
_dd     lda #13
        sta TB,x
        inx
        lda #10
        sta TB,x
        inx
        lda #0
        sta TB,x
        jsr mkname              ; PF_SCRATCH = NAME.LST
        lda #<TB
        ldy #>TB
        jsr api_menu_write
        bcs _fail
_ent    lda #1                  ; the entry in the parent's list
        sta S_LVL
        lda #'a'                ; AL adds an area
        sta S_KIND
        jsr load
        jsr mkline
        jsr addend
        jsr save
        lda #<m_added
        ldy #>m_added
        jmp say_leave
_fail   lda #<m_fail
        ldy #>m_fail
        jmp say_leave
mkname: ldx #0
_a      lda S_NAME,x
        sta PF_SCRATCH,x
        beq _b
        inx
        bne _a
_b      ldy #0
_c      lda n_lst,y
        sta PF_SCRATCH,x
        beq _d
        inx
        iny
        bne _c
_d      rts

; put2: A = n (1-99) -> "(n) " at TB,x
put2:   pha
        lda #'('
        sta TB,x
        inx
        pla
        ldy #0
_t      cmp #10
        bcc _u
        sbc #10
        iny
        bne _t
_u      pha
        cpy #0
        beq _nt
        tya
        clc
        adc #'0'
        sta TB,x
        inx
_nt     pla
        clc
        adc #'0'
        sta TB,x
        inx
        lda #')'
        sta TB,x
        inx
        lda #' '
        sta TB,x
        inx
        rts

in_at:  lda S_STEP
        cmp #1
        bne _s23
        lda inbuf               ; the item to change; Enter saves and leaves
        beq at_fin
        cmp #'1'
        beq _i1
        cmp #'2'
        beq _i2
        cmp #'3'
        beq _i3
        lda #<m_pick
        ldy #>m_pick
        jsr say
        jmp at_again
_i1     lda #4
        sta S_STEP
        lda #<p_atf
        ldy #>p_atf
        jsr say
        lda #PF_STAY
        rts
_i2     lda #2
        sta S_STEP
        lda #<p_atd
        ldy #>p_atd
        jsr say
        lda #PF_STAY
        rts
_i3     lda #3
        sta S_STEP
        lda #<p_atl
        ldy #>p_atl
        jsr say
        lda #PF_STAY
        rts
_s23    cmp #4
        beq _fold
        cmp #2
        bne _lv
        lda inbuf               ; a new description, or Enter to keep the old one
        beq at_again
        ldy #0
_c      lda inbuf,y
        beq _e
        cpy #56
        bcs _e
        sta S_DESC,y
        iny
        bne _c
_e      lda #0
        sta S_DESC,y
        jmp at_again
_lv     lda inbuf               ; a new level 0-3, or anything else keeps the old one
        sec
        sbc #'0'
        cmp #4
        bcs at_again
        sta S_LVL
        jmp at_again
_fold   lda inbuf               ; a new folder (an add-on of MODULES), or Enter to keep the old one
        beq at_again
        ldy #0
_fo     lda S_NAME,y
        sta S_ONAME,y
        iny
        cpy #10
        bcc _fo
        jsr upname
        bcs _fbad
        lda #<S_NAME
        ldy #>S_NAME
        jsr api_module_ok
        bcc at_again
_fbad   ldy #0                  ; not usable: the old name stays
_fr     lda S_ONAME,y
        sta S_NAME,y
        iny
        cpy #10
        bcc _fr
        lda #<m_nomod
        ldy #>m_nomod
        jsr say
at_again:
        lda #1
        sta S_STEP
        jsr at_show
        lda #PF_STAY
        rts
at_fin: lda S_LVL
        sta tlvl
_go     lda S_NUM
        pha
        lda S_DESC              ; (load destroys nothing of the state, but the item is read again)
        jsr load
        pla
        sta S_NUM
        jsr itemptr
        jsr parse
        lda pk                  ; (the kind stays as it was)
        sta S_KIND
        lda S_NUM
        pha
        ldx #0                  ; keep the name and the new description: get the name from the old line
        lda S_DESC
        sta S_DESC+59           ; (the description waits in S_DESC; the name comes from the line)
        pla
        lda tlvl
        sta S_LVL
        jsr mkline
        lda S_NUM
        jsr itemptr
        jsr cutline
        jsr index
        lda S_NUM
        cmp cnt
        beq _in
        bcs _end
_in     lda S_NUM
        jsr itemptr
        jmp _put
_end    lda #<TB
        sta ZP
        lda #>TB
        sta ZP+1
        lda cnt
        beq _put
        jsr itemptr
        jsr nextline
_put    jsr putline
        jsr save
        lda #<m_changed
        ldy #>m_changed
        jmp say_leave

; getname: the name of the parsed item at ZP -> S_NAME (S_DESC stays)
getname:
        ldy pn
        ldx #0
_n      lda (ZP),y
        cmp #' '
        beq _nd
        cmp #13
        beq _nd
        cmp #10
        beq _nd
        cmp #0
        beq _nd
        cpx #9
        bcs _nd
        sta S_NAME,x
        inx
        iny
        bne _n
_nd     lda #0
        sta S_NAME,x
        rts

; ---- data
word    .fill 4
w_a     .null "A"
w_al    .null "AL"
w_at    .null "AT"
w_k     .null "K"
w_ml    .null "ML"
w_x     .null "X"
n_lst   .null ".LST"
t_item  .text "ITEM  "
t_kw    .text "pfile area file "     ; the kind words, 6, 5 and 5 bytes (mkline copies up to the space)
t_title .null "TITLE  9  title "
arg1    .byte 0
arg2    .byte 0
cand    .byte 0
tmp     .byte 0
tmp2    .byte 0
tlvl    .byte 0
cnt     .byte 0
best    .byte 0
done    .byte 0
pl      .byte 0
pn      .byte 0
pne     .byte 0
pk      .byte 0
pd      .byte 0
pe      .byte 0
pa      .byte 0
llen    .byte 0
endp    .word 0
dst     .word 0
keya    .fill 26
keyb    .fill 26
ipl     .fill MAXI+2
iph     .fill MAXI+2
linebuf .fill 84

p_name  .text 25, "n1", 25, "c6", "Add-on folder", 25, "c5", ": ", 25, "c7", 0
p_desc  .text 25, "n1", 25, "c6", "Title", 25, "c5", ": ", 25, "c7", 0
p_lvl   .text 25, "n1", 25, "c6", "Level (0-3) [1]", 25, "c5", ": ", 25, "c7", 0
p_dir   .text 25, "n1", 25, "c6", "Directory name", 25, "c5", ": ", 25, "c7", 0
p_dtitle .text 25, "n1", 25, "c6", "Title", 25, "c5", ": ", 25, "c7", 0
t_at1   .text 25, "f1", 25, "c6", "Edit entry ", 25, "c7", 0
t_at2f  .text 25, "n2", 25, "c7", " 1) ", 25, "c6", "Folder", 17, ".16}", 25, "c5", ":", 25, "c7", " ", 0
t_at2   .text 25, "n1", 25, "c7", " 2) ", 25, "c6", "Title", 17, ".16}", 25, "c5", ":", 25, "c7", " ", 0
t_at3   .text 25, "n1", 25, "c7", " 3) ", 25, "c6", "Level (0-3)", 17, ".16}", 25, "c5", ":", 25, "c7", " ", 0
t_at5   .text 25, "n2", 25, "c6", "Enter the # of the item to change, or press ENTER to continue.", 25, "n1", 25, "c5", ": ", 25, "c7", 0
p_atf   .text 25, "n1", 25, "c6", "Folder", 25, "c5", " (Enter keeps it): ", 25, "c7", 0
p_atd   .text 25, "n1", 25, "c6", "Title", 25, "c5", " (Enter keeps it): ", 25, "c7", 0
p_atl   .text 25, "n1", 25, "c6", "Level (0-3)", 25, "c5", " (Enter keeps it): ", 25, "c7", 0
m_pick  .text 25, "n1", 25, "c1", "Choose 1, 2 or 3.", 25, "n1", 0
m_unk   .text 25, "n1", 25, "c1", "Unknown edit command.", 25, "n1", 0
m_full  .text 25, "n1", 25, "c1", "This list is full.", 25, "n1", 0
m_num   .text 25, "n1", 25, "c1", "No such item number.", 25, "n1", 0
m_cancel .text 25, "n1", 25, "c1", "Cancelled.", 25, "n1", 0
m_nomod .text 25, "n1", 25, "c1", "There is no such add-on.", 25, "n1", 0
m_exists .text 25, "n1", 25, "c1", "That name is in use already.", 25, "n1", 0
m_fail  .text 25, "n1", 25, "c1", "The file could not be written.", 25, "n1", 0
m_added .text 25, "n1", 25, "c7", "Added.", 25, "n1", 0
m_changed .text 25, "n1", 25, "c7", "Changed.", 25, "n1", 0
m_moved .text 25, "n1", 25, "c7", "Moved.", 25, "n1", 0
m_sorted .text 25, "n1", 25, "c7", "Alphabetized.", 25, "n1", 0
m_none  .text 25, "n1", 25, "c1", "Nothing in this list.", 25, "n1", 0
m_gone  .text 25, "n1", 25, "c7", "Removed ", 0
m_nl    .text 25, "n1", 0
pf_end
        .cerror pf_end > $F000, "the PFile is over 4096 bytes: it would overwrite the SHA code at $F000"
