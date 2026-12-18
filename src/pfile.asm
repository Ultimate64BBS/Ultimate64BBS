; ---------------------------------------------------------------------------
; pfile.asm - PFiles: program areas written by sysops (see docs/pfile-sdk.md)
;
; A PFile is a native overlay (assembled for the window $E000, header "PF") that the board runs as an event
; handler: pf_enter when a caller types its command, pf_input for every line he sends after that. The command is
; a line of MAIN.MEN:  G, GAME  1  pfile HELLO   and the code is LOCAL/PFILES/HELLO/HELLO.PF. The INIT overlay
; reads the file at start-up into the REU (image n: see the layout below; one is also loaded when a caller picks it, INIT.OVL op 5) and installs the
; service table at PF_API; here is what runs while a caller is in a PFile.
; ---------------------------------------------------------------------------

PF_API      = $FC00             ; the service table (3 byte jmp entries, never moved)
PF_ABI      = 1
PF_ENTER    = 8                 ; the offset of the pf_enter jmp in the header
PF_INPUT    = 11                ; the offset of the pf_input jmp
PF_MAX      = 250               ; images (the PFiles and their parts) a board holds: the directory records and the image slots in the REU (see below)
PF_NAMELEN  = 9                 ; 8 characters and the zero
PF_STATE    = $CB00             ; this node's state block while an event runs (256 bytes, copied in and out of the REU)
PF_SCRATCH  = $B500             ; 256 bytes of scratch, only valid during one event
STATE_BANK  = 12                ; REU bank of the state blocks: node n at n * 256
; The REU layout of the PFiles (2026-12-15; before it the images were the overlay slots 16-31 and the tables were in the core, 16 PFiles at most). Index n is
; the number of an image: a PFile, then its parts (part k is n + k). Banks of 128 and up have no board shift in reu_do: every board counts bk_off in itself
; (bk_off = 16 * the board's position).
;   images   bank PF_IBANK + bk_off + n / 16, offset (n mod 16) * 4096: the length (2 bytes), then the image (4094 bytes at most)
;   records  bank PF_DBANK, offset bk_off * 512 + n * 32 (bk_off * 512 = the board's 8 KB): the directory, 32 bytes (R_ below), read into pf_rec
;   stores   bank PF_SBANK + bk_off / 2 + n / 32, offset (n mod 32) * 2048: 64 records of 32 bytes
PF_IBANK    = 128
PF_DBANK    = 192
PF_SBANK    = 200
R_NAME      = 0                 ; the name, zero ended (9 bytes); a part has none (its first byte is 0)
R_AREA      = 9                 ; the index of the area whose list names the PFile
R_NPART     = 10                ; how many parts it has (part k is the image n + k)
R_FOLD      = 16                ; the folder of the area that holds it, zero ended (9 bytes; none: 0)
TR_BUF      = TR_BASE           ; the transient buffer, free between screens (chunks of a store file)

pf_path     = PF_SCRATCH + 192  ; 40 bytes: the argument of a PFile, and the path pa_modok checks (in the scratch page: only valid during one event)
        .virtual $B400
pf_nslot    .fill 6             ; the PFile each node is in
pf_rec      .fill 32            ; a directory record (pf_rr, pf_rw)
pf_il       .word ?             ; the length of an image (the first two bytes of it in the REU)
pf_count    .byte ?
pf_bad      .byte ?             ; PFiles that the lists name but that did not load (INIT counts them; the F5 report shows it)
pf_slot     .byte ?
pf_ent      .byte ?
pf_kb       .byte ?             ; the key of a key event
pf_vec      .word ?
pf_rnd      .word ?
ps_key      .byte ?
ps_buf      .word ?
pf_tmpnm    .fill PF_NAMELEN    ; the name of the PFile while the tables are rebuilt
pf_rl       .byte ?             ; 1: the area lists were changed, rebuild them after this event
pf_argp     .word ?             ; where pf_enter finds its argument
pf_cur      .byte ?             ; the image index in the window while a PFile (or a part) runs
pp_a        .byte ?             ; api_part: what the part returned
pp_c        .byte ?
pp_f        .byte ?             ; the function
pp_y        .byte ?
pp_i        .byte ?             ; the slot index of the part
        .endv

; pf_find: AY = a name (zero ended, or ended by a space) -> C=0, A = the index of the PFile of that name (its record is in pf_rec); C=1 none
pf_find:
        sta ZP_STR
        sty ZP_STR+1
        lda #0
        sta pf_slot
_s      lda pf_slot
        cmp pf_count
        bcs _nf
        jsr pf_rr
        ldy #0
_c      lda (ZP_STR),y
        cmp #' '                ; (an operand: the name, then more text)
        bne _c2
        lda #0
_c2     cmp pf_rec,y
        bne _nx
        cmp #0
        beq _hit
        iny
        cpy #PF_NAMELEN
        bcc _c
_nx     inc pf_slot
        bne _s
_hit    lda pf_slot
        clc
        rts
_nf     sec
        rts

; pf_dsel: A = an index -> the REU address of its directory record (reu_bank, reu_off)
pf_dsel pha
        asl a                   ; (n * 32) mod 256
        asl a
        asl a
        asl a
        asl a
        sta reu_off
        pla
        lsr a                   ; n / 8 pages, and the board's 8 KB: bk_off * 2 pages
        lsr a
        lsr a
        clc
        adc bk_off
        adc bk_off
        sta reu_off+1
        lda #PF_DBANK
        sta reu_bank
        rts
; pf_rr / pf_rw: the record of index A -> pf_rec / pf_rec -> the record
pf_rw   ldy #RC_STASH
        .byte $2C
pf_rr   ldy #RC_FETCH
        jsr pf_dsel
        lda #<pf_rec
        sta reu_c64
        lda #>pf_rec
        sta reu_c64+1
        lda #32
        sta reu_len
        lda #0
        sta reu_len+1
        tya
        jmp reu_do
; pf_isel: A = an index -> the REU address of its image (reu_bank, reu_off = 0 or 2: the length comes first)
pf_isel pha
        lsr a
        lsr a
        lsr a
        lsr a
        clc
        adc bk_off
        adc #PF_IBANK
        sta reu_bank
        pla
        asl a                   ; (n mod 16) * 4096
        asl a
        asl a
        asl a
        sta reu_off+1
        lda #0
        sta reu_off
        rts
; pf_ssel: A = an index -> the REU address of its store (reu_bank, reu_off)
pf_ssel pha
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        sta pf_t
        lda bk_off
        lsr a
        clc
        adc pf_t
        adc #PF_SBANK
        sta reu_bank
        pla
        asl a                   ; (n mod 32) * 2048
        asl a
        asl a
        sta reu_off+1
        lda #0
        sta reu_off
        rts

; the node's state block in and out of PF_STATE (REU bank STATE_BANK, node * 256)
pf_in:
        lda #RC_FETCH
        bne pf_blk
pf_out:
        lda #RC_STASH
pf_blk: pha
        lda #<PF_STATE
        sta reu_c64
        lda #>PF_STATE
        sta reu_c64+1
        lda cur
        sta reu_off+1
        lda #0
        sta reu_off
        sta reu_len
        lda #1
        sta reu_len+1
        lda #STATE_BANK
        sta reu_bank
        pla
        jmp reu_do

; pf_start: the caller typed the command of a PFile (the operand names it): pf_enter
pf_start:
        lda #0
        sta pf_rl               ; (set by the area editor's services during this PFile)
        lda cmd_opp
        ldy cmd_opp+1
        jsr pf_find
        bcc _go
        jsr pf_demand           ; not loaded: a PFile the lists name since the start, or one that was put on the card (INIT.OVL op 5 reads it)
        lda cmd_opp
        ldy cmd_opp+1
        jsr pf_find
        bcc _go
        lda #SCR_UNK            ; (named in MAIN.MEN but not loaded)
        ldx #B_UNK
        jmp start_screen
_go     sta pf_ns
        sta pf_cur
        jsr pf_fetch            ; the image comes into the window (a PFile that allows one player at a time asks api_door itself)
_go2    ldx cur
        lda pf_ns
        sta pf_nslot,x
        lda #<cmd_arg           ; the argument: what was typed, with the text after the name in the command line in front of it
        sta pf_argp
        lda #>cmd_arg
        sta pf_argp+1
        lda cmd_opp
        sta ZP_STR
        lda cmd_opp+1
        sta ZP_STR+1
        ldy #0
_sk     lda (ZP_STR),y          ; over the name
        beq _noex
        cmp #' '
        beq _sp
        iny
        bne _sk
_sp     iny                     ; over the spaces
        lda (ZP_STR),y
        cmp #' '
        beq _sp
        cmp #0
        beq _noex
        ldx #0
_cx     lda (ZP_STR),y          ; the text
        beq _cd
        cpx #12
        bcs _cd
        sta pf_path,x
        inx
        iny
        bne _cx
_cd     ldy #0
        lda cmd_arg
        beq _ce
        lda #' '
        sta pf_path,x
        inx
_ca     lda cmd_arg,y
        beq _ce
        cpx #22
        bcs _ce
        sta pf_path,x
        inx
        iny
        bne _ca
_ce     lda #0
        sta pf_path,x
        lda #<pf_path
        sta pf_argp
        lda #>pf_path
        sta pf_argp+1
_noex   ldx cur
        lda #0                  ; a clean state block
        tay
_z      sta PF_STATE,y
        iny
        bne _z
        ldx cur
        lda #B_PF
        sta bstate,x
        lda n_muf,x
        sta n_mufs,x            ; (api_muf: put back when the PFile ends)
        lda #0
        sta pf_tm,x             ; (no timer of an earlier caller)
        sta pf_fast,x
        sta pf_game,x           ; (not in a game yet)
        sta llen,x
        lda #PF_ENTER
        jmp pf_run

pf_ns    .byte 0
pf_game  .fill 6, 0              ; 1: this node's PFile is in a game (api_door); an exclusive PFile only refuses others then

; pf_key: a byte arrived for a PFile that asked for single keys (api_mode)
pf_key:
        sta pf_kb
        lda #PF_INPUT
        jmp pf_event

; pf_event: A = PF_ENTER or PF_INPUT for the PFile of this node (its state block comes in first)
pf_event:
        pha
        jsr pf_in
        pla
; pf_run: as pf_event, the state block is in PF_STATE already
pf_run:
        sta pf_ent
        ldx cur
        lda pf_nslot,x
        sta pf_cur
        jsr pf_fetch
        lda pf_ent
        sta pf_vec
        lda #>OVL_BASE
        sta pf_vec+1
        lda pf_ent
        cmp #PF_ENTER
        bne _in
        lda pf_argp             ; pf_enter: the argument
        ldy pf_argp+1
        bne _call
_in     lda pf_tmev             ; a timer event: A = 0, Y = $FF
        beq _in2
        lda #0
        sta pf_tmev
        ldy #$FF
        bne _call
_in2    ldx cur
        lda bstate,x
        cmp #B_PFK
        bne _ln
        lda pf_kb               ; single keys: A = the byte
        ldy #0
        beq _call
_ln     jsr lb_base             ; lines: AY = the line
        clc
        adc #<lbuf
        pha
        lda #>lbuf
        adc #0
        tay
        pla
_call   jsr _jmp
        php
        pha
        jsr pf_out              ; the state block goes back
        lda pf_rl
        beq _nr
        jsr pf_rebuild          ; the sysop changed an area list: read the lists again
_nr     pla
        plp
        bcs _leave
        tax                     ; (the result of the event: 0 = stay)
        bne _leave
        ldx cur                 ; stay: the next line starts empty
        lda #0
        sta llen,x
        jmp lk_more             ; and the key that is waiting, if any, now: an arrow is three bytes, and a byte a pass of the main loop was a delay (2026-12-17)
_leave  ldx cur
        lda #0
        sta pf_game,x           ; the door is open again
        lda n_mufs,x
        sta n_muf,x             ; muffle as it was before the PFile
        lda sw_go,x
        beq _lv0
        lda #2                  ; a screen started it ({#0 NAME}): the screen goes on
        sta sw_go,x
        lda #B_SWAIT
        sta bstate,x
        rts
_lv0    lda n_area,x
        beq _lv
        lda #SCR_PROMPT         ; back in the area it was started from: its prompt only, no entry art and no list (owner, 2026-12-16)
        ldx #B_PROMPT
        jmp start_screen
_lv     jmp main_top            ; back at the main menu: the MAIN screen, then the prompt
_jmp    jmp (pf_vec)

; pf_fetch: the image pf_cur from the REU into the window (the window holds a PFile now, not an overlay): its length first, then the image
pf_fetch:
        lda pf_cur
        jsr pf_isel
        lda #<pf_il
        sta reu_c64
        lda #>pf_il
        sta reu_c64+1
        lda #2
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        lda #2                  ; (reu_off is 0 here)
        sta reu_off
        lda #<OVL_BASE
        sta reu_c64
        lda #>OVL_BASE
        sta reu_c64+1
        lda pf_il
        sta reu_len
        lda pf_il+1
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        lda #$FF
        sta ovl_cur
        rts

; pr_cmd (REL n in the P-Files area, entry PFREL, level 3): the PFile n of the list is read from the card again. One that is loaded is dropped first (its record loses its
; name); when it was the last image of the board its images are free again, else they stay as dead space until a reload (F5). A PFile whose file is gone stays unloaded.
; Refused while a caller is in it.
pr_cmd  jsr as_get
        bcs _unk
        lda al_h
        cmp #CA_ITEM | CA_PFILE
        bne _unk
        jsr as_opp
        lda cmd_opp
        ldy cmd_opp+1
        jsr pf_find
        bcs _ld                 ; not loaded: it is loaded now
        sta pf_slot
        ldy #0
_n      lda bstate,y
        cmp #B_PF
        bcc _nx
        cmp #B_PFK+1
        bcs _nx
        lda pf_nslot,y
        cmp pf_slot
        beq _use
_nx     iny
        cpy #6
        bne _n
        lda #0                  ; the record loses its name
        sta pf_rec
        lda pf_slot
        jsr pf_rw
        sec                     ; the last images of the board: free again
        lda pf_slot
        adc pf_rec+R_NPART
        cmp pf_count
        bne _ld
        lda pf_slot
        sta pf_count
_ld     jsr pf_demand
        lda cmd_opp
        ldy cmd_opp+1
        jsr pf_find
        lda #<s_pfrl
        ldy #>s_pfrl
        bcc _say
        lda #<s_pful
        ldy #>s_pful
        bne _say
_use    lda #<s_pfiu
        ldy #>s_pfiu
_say    jsr put_ae              ; (sections of the AREAED module)
        jmp ea_show_msg
_unk    jmp area_unk
s_pfrl  .null "PFRL"
s_pful  .null "PFUL"
s_pfiu  .null "PFIU"

; pf_demand: the PFile of cmd_opp is not loaded: INIT.OVL op 5 looks for it in the area of this node (its folders too) and loads it with its parts
pf_demand:
        lda #5
        sta ovl_op
        lda #OVL_INIT
        jsr ovl_call
        lda #0
        sta ovl_op
        rts

; pa_part: A = part 1..7 of this PFile (WOF1.PF ...), X = the function, Y = a byte for the part. The window gets the part,
; its pf_enter is called with A = X, Y = Y; then the caller's image comes back from the REU and A / carry are what the part
; returned. C=1 with A=0 when there is no such part. Parts nest (3 deep: the 6502 stack is shared by all nodes).
pa_part:
        sta pp_i
        stx pp_f
        sty pp_y
        cmp #8
        bcs _pnone
        cmp #1
        bcc _pnone
        ldx cur
        lda pf_nslot,x
        pha
        jsr pf_rr               ; how many parts it has
        pla
        ldx pp_i
        cpx pf_rec+R_NPART
        beq _pok
        bcs _pnone              ; (that part is not there)
_pok    clc
        adc pp_i                ; the part k is the image n + k
        tax
        lda pf_cur              ; the caller's image: back after the call
        pha
        stx pf_cur
        jsr pf_fetch
        lda pp_f
        ldy pp_y
        jsr pp_call
        sta pp_a
        php
        pla
        sta pp_c
        pla
        sta pf_cur
        jsr pf_fetch
        lda pp_c
        pha
        lda pp_a
        plp
        rts
_pnone  lda #0
        sec
        rts
pp_call jmp OVL_BASE+PF_ENTER

; --- the service table (copied to PF_API by the INIT overlay; entries are only ever added at the end) ---
pf_api_img:
        jmp pa_putc             ; 0 api_putc    A = character
        jmp pa_print            ; 1 api_print   AY = string (sent as is)
        jmp pa_mci              ; 2 api_mci     AY = string, run as a screen (C-Net codes, as in MODULE.TXT)
        jmp pa_none             ; 3 api_setvar
        jmp pa_num              ; 4 api_num     AY = number
        jmp pa_user             ; 5 api_user    AY = handle, X = level
        jmp pa_sget             ; 6 api_store_get  A = key, X/Y = buffer; C=1 empty
        jmp pa_sput             ; 7 api_store_put  A = key, X/Y = buffer
        jmp pa_rand             ; 8 api_rand    A = 0..255
        jmp pa_clock            ; 9 api_clock   out: AY = "2026/12/02 00:30:12" (19 characters, not zero ended), C=1 no clock
        jmp pa_none             ; 10 api_nodes
        jmp pa_none             ; 11 api_msg
        jmp pa_mode             ; 12 api_mode   A = 0 lines, 1 single keys, 2 single keys that do not wait for a timer
        jmp pa_none             ; 13 api_cls
        jmp pa_part             ; 14 api_part   A = part 1..7, X = function, Y = a byte -> A / carry from the part; C=1 no such part
        jmp pa_term             ; 15 api_term   A = 0 ASCII, 1 ANSI, 2 PETSCII; X = columns
        jmp pa_flush            ; 16 api_flush  drop the keys that are waiting
        jmp pa_area             ; 17 api_area   out: A = the caller's area, X/Y = its name
        jmp pa_mrd              ; 18 api_menu_read   PF_SCRATCH = NAME.LST/.MEN -> AY = its text (at the transient buffer); C=1 not there
        jmp pa_mwr              ; 19 api_menu_write  PF_SCRATCH = NAME.LST/.MEN, AY = the text; C=1 failed or a .MEN that is there already
        jmp pa_modok            ; 20 api_module_ok   AY = a name: C=0 when LOCAL/PFILES/NAME/NAME.PF is there
        jmp pa_files            ; 21 api_files       PF_SCRATCH = a folder below the board's (LOCAL), X = 1 folders only -> AY = names (zero ended each, an extra zero at the end), X = count; C=1 not there
        jmp pa_oread            ; 22 api_read_own    PF_SCRATCH = a file name in the PFile's own folder -> AY = its text (zero ended); C=1 not there
        jmp pa_show             ; 23 api_show        AY = a name: NAME.ANS (ANSI), NAME.P80/.P40 (PETSCII) from the PFile's own folder, shown as it is; C=1 not there
        jmp pa_after            ; 24 api_after       A = jiffies: pf_input gets A = 0, Y = $FF after that long (this node only)
        jmp pa_muf              ; 25 api_muf         A = 0 off, 1 on -> A = what it was; put back by the board when the PFile ends
        jmp pa_door             ; 26 api_door        A = 1 a game is running (an exclusive PFile refuses others), 0 none
        jmp pa_origin           ; 27 api_origin      out: A = 1 a screen started the PFile ({#0 NAME}), 0 the caller asked for it
pf_api_end:
PF_API_LEN = pf_api_end - pf_api_img

; pa_origin: A = 1 when a screen started this PFile (sw_go is set), else 0
pa_origin:
        ldx cur
        lda sw_go,x
        beq _o
        lda #1
_o      clc
        rts

; pa_door: A = 1/0: this caller's PFile is in a game; returns the old setting in A
pa_door:
        cmp #2
        beq _try
        ldx cur
        ldy pf_game,x
        and #1
        sta pf_game,x
        tya
        clc
        rts
_try    ldy #0                  ; A = 2: claim the door for a game unless another caller of this PFile has one (A = 1 then)
_tl     cpy cur
        beq _tn
        lda pf_game,y
        beq _tn
        lda node_state,y        ; (a caller who dropped in a game leaves the flag behind)
        cmp #2
        bne _tn
        lda bstate,y
        cmp #B_PF
        bcc _tn
        cmp #B_PFK+1
        bcs _tn
        ldx cur
        lda pf_nslot,y
        cmp pf_nslot,x
        bne _tn
        lda #1
        sec
        rts
_tn     iny
        cpy #6
        bne _tl
        ldx cur
        lda #1
        sta pf_game,x
        lda #0
        clc
        rts

; pa_muf: A = 0/1: muffle online messages and mail notices for this caller; returns the old setting in A
pa_muf:
        ldx cur
        ldy n_muf,x
        and #1
        sta n_muf,x
        tya
        clc
        rts

; pa_after: A = jiffies (1..255): this node's PFile gets a timer event (pf_input, A = 0, Y = $FF) after that long
pa_after:
        sta pt_n
        jsr RDTIM               ; A = low, X = middle byte of the jiffy clock
        clc
        adc pt_n
        sta pt_n
        txa
        adc #0
        ldx cur
        sta pf_tmh,x
        lda pt_n
        sta pf_tml,x
        lda #1
        sta pf_tm,x
        clc
        rts

; pf_idle_out: node cur sat in a PFile for PF_IDLE seconds without a key: it is sent back to the main menu
pf_idle_out:
        ldx cur
        lda #0
        sta pf_tm,x             ; no timer is left
        lda #<s_pfidle
        ldy #>s_pfidle
        jsr node_puts
        ldx cur
        lda #<ev_pfidle
        ldy #>ev_pfidle
        jsr log_event
        ldx cur
        jmp pf_run._leave
s_pfidle  .null 13,10,"No activity for 5 minutes: leaving the door.",13,10
ev_pfidle .null "PFILE IDLE LEAVE"

; pf_tick: called for the node cur before it reads a key. C=1: a timer is pending (the keys wait) or it just ran the event
pf_tick:
        ldx cur
        lda pf_tm,x
        beq _no
        jsr RDTIM
        sta pt_n
        stx pt_m
        ldx cur
        lda pt_m
        cmp pf_tmh,x
        bcc _nd
        bne _due
        lda pt_n
        cmp pf_tml,x
        bcc _nd
_due    lda #0
        sta pf_tm,x
        lda bstate,x
        cmp #B_PF
        bcc _wait               ; (the caller left the PFile meanwhile)
        lda #1
        sta pf_tmev
        lda #PF_INPUT
        jsr pf_event
_wait   sec
        rts
_nd     lda pf_fast,x           ; not due yet: a mode 2 PFile still gets its keys
        cmp #2
        bne _wait
_no     clc
        rts
pf_fast .fill 6
pf_tm   .fill 6
pf_tml  .fill 6
pf_tmh  .fill 6
pf_tmev .byte 0
pt_n    .byte 0
pt_m    .byte 0

pa_clock lda clk_ok
        beq _no
        lda #<(clk_buf+4)
        ldy #>(clk_buf+4)
        clc
        rts
_no     sec
        rts
pa_term ldx cur
        ldy ncols,x
        lda nterm,x
        pha
        tya
        tax
        pla
        clc
        rts
pa_flush ldx cur
        lda ring_tail,x
        sta ring_head,x
        clc
        rts
pa_none sec                     ; a service that does not exist yet says so
        rts
pa_mode ldx cur
        sta pf_fast,x           ; 2: keys are read while a timer is pending (a real time game)
        cmp #0
        beq _l
        lda #B_PFK
        bne _s
_l      lda #B_PF
_s      sta bstate,x
        lda #0
        sta llen,x
        clc
        rts
pa_putc        ldx cur
        jmp node_putc
pa_print:
        ldx cur
        jmp node_puts


; pa_mci: AY = a zero ended text, run through the screen interpreter for this node
pa_mci  sta ms_lo
        sty ms_hi
        sta ZP_STR
        sty ZP_STR+1
        lda #0
        sta ms_len_hi
        ldy #0
_l      lda (ZP_STR),y
        beq _d
        iny
        bne _l
        inc ZP_STR+1
        inc ms_len_hi
        bne _l
_d      sty ms_len_lo
        ldx cur
        lda bstate,x
        sta want                ; (begin_screen sets the state it ends in: the one it is in)
        lda #0
        sta raw
        jsr begin_screen
        jsr run_sync
        clc
        rts

pa_num  sta pn_v                ; AY = the number, printed in decimal
        sty pn_v+1
        lda #0
        sta pn_started
        ldx #4
_d      lda #0
        sta pn_digit
_s      lda pn_v
        sec
        sbc pn_tab_lo,x
        tay
        lda pn_v+1
        sbc pn_tab_hi,x
        bcc _out
        sta pn_v+1
        sty pn_v
        inc pn_digit
        bne _s
_out    lda pn_digit
        ora pn_started
        bne _p
        cpx #0                  ; leading zeros are dropped, but a single 0 is shown
        bne _n
_p      lda #1
        sta pn_started
        lda pn_digit
        clc
        adc #'0'
        stx pn_x
        ldx cur
        jsr node_putc
        ldx pn_x
_n      dex
        bpl _d
        clc
        rts
pn_tab_lo .byte <1, <10, <100, <1000, <10000
pn_tab_hi .byte >1, >10, >100, >1000, >10000
pn_v        .word 0
pn_started  .byte 0
pn_digit    .byte 0
pn_x        .byte 0

pa_user lda cur                 ; AY = the handle of the caller on this node, X = his level
        asl a
        asl a
        asl a
        asl a
        clc
        adc cur
        clc
        adc #<bi_handle
        pha
        lda #>bi_handle
        adc #0
        tay
        ldx cur
        lda n_level,x
        tax
        pla
        clc
        rts

; pa_rand: A = a random byte (a 16 bit LFSR mixed with the clock)
pa_rand lda pf_rnd
        ora pf_rnd+1
        bne _g
        lda #$E1
        sta pf_rnd
        lda #$AC
        sta pf_rnd+1
_g      lsr pf_rnd+1
        ror pf_rnd
        bcc _n
        lda pf_rnd+1
        eor #$B4
        sta pf_rnd+1
_n      lda pf_rnd
        eor JIFFY
        clc
        rts

; --- the store: 64 records of 32 bytes for each PFile, in the REU and saved to DATA/STORE/<NAME>.BIN ---
; ps_setup: A = key -> the REU registers for that record of this node's PFile; X/Y (the buffer) are in ps_buf
ps_setup:
        sta ps_key
        stx ps_buf
        sty ps_buf+1
        lda ps_buf
        sta reu_c64
        lda ps_buf+1
        sta reu_c64+1
        ldx cur
        lda pf_nslot,x
        jsr pf_ssel
        lda ps_key
        lsr a                   ; key * 32: 8 records to a page
        lsr a
        lsr a
        clc
        adc reu_off+1
        sta reu_off+1
        lda ps_key
        and #7
        asl a
        asl a
        asl a
        asl a
        asl a
        sta reu_off
        lda #32
        sta reu_len
        lda #0
        sta reu_len+1
        rts

pa_sget jsr ps_setup
        lda #RC_FETCH
        jsr reu_do
        lda ps_buf
        sta ZP_STR
        lda ps_buf+1
        sta ZP_STR+1
        ldy #0
        lda (ZP_STR),y
        beq _empty              ; (a record is in use when its first byte is not zero)
        clc
        rts
_empty  sec
        rts

pa_sput pha
        stx ps_buf
        sty ps_buf+1
        pla
        ldx ps_buf
        ldy ps_buf+1
        jsr ps_setup
        lda #RC_STASH
        jsr reu_do
        jsr ps_save             ; and to the disk, now: a handler may open, write and close
        clc
        rts

; ps_clear: A = an index: its store in the REU becomes 2048 zero bytes (INIT.OVL does it for a PFile that has no .BIN file)
ps_clear:
        pha
        ldy #0
        tya
_z      sta TR_BUF,y
        sta TR_BUF+$100,y
        sta TR_BUF+$200,y
        sta TR_BUF+$300,y
        sta TR_BUF+$400,y
        sta TR_BUF+$500,y
        sta TR_BUF+$600,y
        sta TR_BUF+$700,y
        iny
        bne _z
        lda #<TR_BUF
        sta reu_c64
        lda #>TR_BUF
        sta reu_c64+1
        pla
        jsr pf_ssel
        lda #0
        sta reu_len
        lda #8
        sta reu_len+1
        lda #RC_STASH
        jmp reu_do

; ps_save: the store of this node's PFile to DATA/PFILES/<NAME>/<NAME>.BIN (4 chunks of 512 bytes). A failure is dropped:
; the records are still in the REU.
ps_save:
        ldx cur
        lda pf_nslot,x
        sta pf_slot
        jsr pf_rr
        ldx #0                  ; the name
        ldy #0
_n      lda pf_rec,x            ; <name>.BIN
        beq _nd
        sta sc_name,y
        inx
        iny
        bne _n
_nd     lda #0
        sta sc_name,y
        sty ps_ny
        jsr pf_pr2              ; the folder of the store is the folder of the program: <area>/[<folder>/]<name>
        ldx #0
_dn     lda sc_name,x
        sta sc_dir,y
        beq _dd
        inx
        iny
        bne _dn
_dd     ldy ps_ny
        ldx #0
_e      lda n_binext,x
        sta sc_name,y
        beq _ed
        inx
        iny
        bne _e
_ed     lda #<n_lomod           ; DATA/<area>/<name> (made when it is not there yet)
        ldy #>n_lomod
        jsr pm_cd
        bcs _out
        lda #DA_RW              ; the file is there: only the record that was put is written (32 bytes at key * 32), not all 2048
        ldx #<sc_name
        ldy #>sc_name
        jsr dos_open
        bcs _mk
        lda ps_key
        lsr a
        lsr a
        lsr a
        sta dos_pos+1
        lda ps_key
        and #7
        asl a
        asl a
        asl a
        asl a
        asl a
        sta dos_pos
        jsr dos_seek
        lda ps_buf
        sta dos_dp
        lda ps_buf+1
        sta dos_dp+1
        lda #32
        sta dos_dn
        lda #0
        sta dos_dn+1
        jsr dos_write
        jmp dos_close
_mk     lda #0                  ; not there yet: the whole store is written
        sta dos_pos
        sta dos_pos+1
        lda #DA_CREATE
        ldx #<sc_name
        ldy #>sc_name
        jsr dos_open
        bcs _out
        lda #0
        sta ps_chunk
_ch     lda #<TR_BUF
        sta reu_c64
        lda #>TR_BUF
        sta reu_c64+1
        lda pf_slot
        jsr pf_ssel
        lda ps_chunk
        asl a
        clc
        adc reu_off+1
        sta reu_off+1
        lda #0
        sta reu_len
        lda #2
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        lda #<TR_BUF
        sta dos_dp
        lda #>TR_BUF
        sta dos_dp+1
        lda #0
        sta dos_dn
        lda #2
        sta dos_dn+1
        jsr dos_write
        bcs _clo
        inc ps_chunk
        lda ps_chunk
        cmp #4
        bcc _ch
_clo    jsr dos_close
_out    rts
ps_chunk .byte 0
; pf_cd: dos_dir, and the screen loader is told that the folder it was in is not the current one any more
pf_cd   jmp dos_dir

; pm_cd: into <the folder A/Y>/<sc_dir> (below the board's folder). When it is not there, LOCAL, the folder A/Y and it are made
; (each is a command to the Ultimate; LOCAL is made at start-up). C=1: no folder
pm_cd:
        sta pm_px
        sty pm_px+1
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
_p1     lda (ZP_STR),y
        beq _p2
        sta pm_dir,y
        iny
        bne _p1
_p2     lda #'/'
        sta pm_dir,y
        iny
        ldx #0
_p3     lda sc_dir,x
        sta pm_dir,y
        beq _p4
        inx
        iny
        bne _p3
_p4     lda #<pm_dir
        ldy #>pm_dir
        jsr pf_cd
        bcc _ok
        ldx #3                  ; the folder is not there: made with every folder on the way (PROF, PROF, PROF, ...)
_m1     inx
        lda pm_dir,x
        beq _m2
        cmp #'/'
        bne _m1
_m2     sta pm_q
        stx pm_n
        lda #0
        sta pm_dir,x
        lda #<pm_dir
        ldy #>pm_dir
        jsr dos_mkdir
        ldx pm_n
        lda pm_q
        sta pm_dir,x
        bne _m1
        lda #<pm_dir
        ldy #>pm_dir
        jmp pf_cd
_ok     rts
pm_q    .byte 0
pm_n    .byte 0
pm_px   .word 0
pm_ck    .word 0
n_mods   .text "PROF/"
pm_nx   .byte 0
n_binext .null ".BIN"
ps_ny    .byte 0
n_menu   .null "MAIN"
pm_dir   .fill 40
n_lomod  .null "PROF"

; --- the services of the area editor (17-20) ---
pa_area ldx cur
        lda n_area,x
        jsr ar_nptr             ; ZP_STR = the name
        ldx ZP_STR
        ldy ZP_STR+1
        ldx cur
        lda n_area,x
        ldx ZP_STR
        clc
        rts

; pm_chk: PF_SCRATCH holds a file name: capital letters, digits and one dot, 5 to 12 characters, ending .LST or .MEN.
; C=0: ok, Y = its length, pm_men = 1 for a .MEN
pm_chk  ldy #0
_l      lda PF_SCRATCH,y
        beq _e
        cmp #'.'
        beq _ok
        cmp #'0'
        bcc _bad
        cmp #'9'+1
        bcc _ok
        cmp #'A'
        bcc _bad
        cmp #'Z'+1
        bcs _bad
_ok     iny
        cpy #13
        bcc _l
_bad    sec
        rts
_e      cpy #5
        bcc _bad
        lda PF_SCRATCH-4,y
        cmp #'.'
        bne _bad
        lda #0
        sta pm_men
        lda PF_SCRATCH-3,y
        cmp #'M'
        bne _lst
        inc pm_men
        lda PF_SCRATCH-2,y
        cmp #'E'
        bne _bad
        lda PF_SCRATCH-1,y
        cmp #'N'
        bne _bad
        clc
        rts
_lst    cmp #'L'
        bne _bad
        lda PF_SCRATCH-2,y
        cmp #'S'
        bne _bad
        lda PF_SCRATCH-1,y
        cmp #'T'
        bne _bad
        clc
        rts
pm_men  .byte 0
pm_nl   .byte 0
pm_len  .word 0
pm_tp   .word 0

pa_mrd  jsr pm_chk
        bcs pm_no
        sty pm_nl
        lda #1
        jsr set_bundle          ; (it sets the name MODULE.TXT: the name of the file is put back)
        lda pm_nl
        sta sc_nlen
        ldx cur
        lda n_area,x
        beq _nm
        jsr ar_dir              ; the module folder of the area the PFile was started from
        jsr ar_meta             ; its list and commands are in _BBS
_nm     ldy #0
_n      lda PF_SCRATCH,y
        sta sc_name,y
        iny
        cpy sc_nlen
        bcc _n
        jsr scr_dyn
        bcs pm_no
pm_end  lda ms_lo
        clc
        adc ms_len_lo
        sta ZP_STR
        lda ms_hi
        adc ms_len_hi
        sta ZP_STR+1
        ldy #0
        tya
        sta (ZP_STR),y          ; the end mark
        lda ms_lo
        ldy ms_hi
        clc
        rts
pm_no   lda #0                  ; nothing there: an empty text
        sta TR_BASE
        lda #<TR_BASE
        ldy #>TR_BASE
        sec
        rts

; ---- the services that look at the disk for a PFile ----
pf_fonly .byte 0
pf_fcnt .byte 0
pf_sn   .byte 0                ; the entries seen, folders and files: the listing wraps round, so a folder with nothing to add never ends by itself
pf_sp   .word 0                ; api_files: where the entry being read starts
pf_yy   .byte 0
pf_rx   .byte 0                ; api_files: the next byte of the block read
pf_at   .byte 0                ; the entry's attribute
pf_len  .byte 0                ; the bytes of the block
pf_ei   .byte 0
pf_ee   .byte 0
pf_sl   .byte 0
pf_ext  .text ".ANS", ".P80", ".P40"

; pa_files: PF_SCRATCH = a folder below the board's folder (capitals, digits, / _ -, at most 40), X = 1: folders only, X = 2: files only (no folders: the _BBS and the shards of a base)
pa_files stx pf_fonly
        ldy #0
_v      lda PF_SCRATCH,y
        beq _vd
        cmp #'/'
        beq _vn
        cmp #'_'
        beq _vn
        cmp #'-'
        beq _vn
        cmp #'0'
        bcc _fail
        cmp #'9'+1
        bcc _vn
        cmp #'A'
        bcc _fail
        cmp #'Z'+1
        bcs _fail
_vn     iny
        cpy #40
        bcc _v
        bcs _fail
_vd     lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr dos_dir
        bcs _fail
        lda #$13                ; open the folder, then one entry at a time
        jsr _cmd
        bcs _fail
        lda #<TR_BASE
        sta ZP_STR
        lda #>TR_BASE
        sta ZP_STR+1
        lda #0
        sta pf_fcnt
        sta pf_sn
_nx     lda #$14                ; one read can bring several entries: each is an attribute byte and its name, one after the other
        jsr _cmd
        bcs _end
        lda uci_resp_len
        ora uci_resp_len+1
        beq _end
        lda uci_resp_len        ; (the whole block: more than a page is read with a page counter; pf_nxb and pf_used are in kfcode.asm)
        sta pf_len
        lda uci_resp_len+1
        sta pf_lh
        lda #0
        sta pf_rx
        sta pf_rp
        lda #>uci_resp
        sta _g1+2
        sta _g2+2
_en     lda ZP_STR
        sta pf_sp
        lda ZP_STR+1
        sta pf_sp+1
        ldx pf_rx
        jsr pf_used
        bcs _nx                 ; this block is used up: read again
_g1     lda uci_resp,x
        sta pf_at
        jsr pf_nxb
        ldy #0
_cp     jsr pf_used
        bcs _z
_g2     lda uci_resp,x
        cmp #$21                ; the next attribute byte (or a separator) ends the name
        bcc _z
        cpy #17                 ; (12 letters and a 4 character ending)
        bcs _cs
        sta (ZP_STR),y
        iny
_cs     jsr pf_nxb
        jmp _cp
_z      stx pf_rx
        lda #0
        sta (ZP_STR),y
        sty pf_yy
        tya
        beq _en                 ; no name
        inc pf_sn
        bmi _end                ; (128 entries: the listing has wrapped round)
        ldy #0
        lda (ZP_STR),y
        cmp #'.'
        beq _en
        ldx pf_fonly
        beq _tk
        cmp #'_'                ; (_BBS: neither a folder to adopt nor a file)
        beq _en
        lda pf_at
        and #$10
        cpx #2
        bne _fo
        eor #$10                ; files only: the other way round
_fo     beq _en                 ; folders only
_tk     lda pf_fcnt             ; the listing wraps round to its first entry instead of ending: that entry is not added again
        beq _nd
        lda #<TR_BASE
        sta $FB
        lda #>TR_BASE
        sta $FC
        lda pf_sp
        sta $FD
        lda pf_sp+1
        sta $FE
        ldy #0
_dc     lda ($FB),y
        cmp ($FD),y
        bne _nd
        ora #0
        beq _wrap
        iny
        bne _dc
        beq _nd
_wrap   lda pf_sp
        sta ZP_STR
        lda pf_sp+1
        sta ZP_STR+1
        jmp _end
_nd     ldy pf_yy
        iny
        tya
        clc
        adc ZP_STR
        sta ZP_STR
        bcc _c
        inc ZP_STR+1
_c      inc pf_fcnt
        lda pf_fcnt
        cmp #99
        bcs _end
        jmp _en
_end    jsr dos_close           ; (the folder is closed: a file opened next, the list of the editor, fails while it is open)
        ldy #0
        tya
        sta (ZP_STR),y
        ldx pf_fcnt
        lda #<TR_BASE
        ldy #>TR_BASE
        clc
        rts
_fail   jmp pm_no
pf_g1   = _g1
pf_g2   = _g2
_cmd    sta dos_hdr+1
        lda #$01
        sta dos_hdr
        lda #2
        sta dos_hl
        lda #0
        sta dos_dn
        sta dos_dn+1
        jmp dos_send

; pf_own: sc_dir = the name of the PFile this node is in
pf_own  ldx cur
        lda pf_nslot,x
        jsr pf_pre              ; sc_dir = <area>/[<folder>/]FILES/ (its record is in pf_rec)
        sty pf_t
        ldx #0
        ldy pf_t
_o      lda pf_rec,x
        beq _od
        sta sc_dir,y
        inx
        iny
        bne _o                  ; (the names end with a zero)
_od     lda pf_sub              ; a prefix (api_show "SUB/NAME"): a folder of the PFile's
        beq _ox
        lda #'/'
        sta sc_dir,y
        iny
        ldx #0
_ix     lda pf_pfx,x
        sta sc_dir,y
        iny
        inx
        cpx pf_sub
        bcc _ix
_ox     sty sc_dlen2
        rts
; pf_pre: A = a PFile index -> sc_dir = <area>/[<folder>/] and Y = its length (area 0, MAIN: nothing, the PFile is directly in the board's folder).
; pf_pr2: the same for the record that is in pf_rec already (INIT.OVL builds it there). The area and the folder are in the record.
pf_pre  jsr pf_rr
pf_pr2  lda #<sc_dir
        sta pf_ast+1
        lda #>sc_dir
        sta pf_ast+2
        lda pf_rec+R_AREA
        jsr pf_adir             ; Y = the length of "AREA/"
        tya
        beq _r
        lda pf_rec+R_FOLD       ; the folder's name, if the PFile is in one
        beq _r
        ldx #0
_n      lda pf_rec+R_FOLD,x
        beq _sl
        sta sc_dir,y
        inx
        iny
        bne _n
_sl     lda #'/'
        sta sc_dir,y
        iny
_r      rts
pf_sub  .byte 0                 ; the length of the prefix (0: none)
pf_t    .byte 0
pf_pfx  .fill 8

; pf_oget: scr_dyn for sc_name/sc_nlen from the folder of the PFile: LOCAL/PFILES/<it>, then SYSTEM/PFILES/<it>
pf_oget lda #2
        sta sc_mods
        lda #0
        jsr scr_dyn
        bcc _ok
        lda #4
        sta sc_mods
        lda #0
        jsr scr_dyn
_ok     php
        lda #0
        sta sc_mods
        plp
        rts

pa_oread lda #0
        sta pf_sub
        jsr pf_own
        ldy #0
_n      lda PF_SCRATCH,y
        beq _e
        sta sc_name,y
        iny
        cpy #SC_NAMEMAX
        bcc _n
_e      sty sc_nlen
        jsr pf_oget
        bcs pm_no
        jmp pm_end

; pa_show: AY = a name (up to 12 characters, or SUB/NAME: SUB a folder of the PFile's own, 7 characters at most), the file is NAME.ANS for an ANSI caller, NAME.P80 then NAME.P40 (80 columns) or NAME.P40 for a PETSCII one
pa_show sta ZP_STR
        sty ZP_STR+1
        ldy #0
        ldx #0
        sty pf_sub
_c      lda (ZP_STR),y
        beq _cd2
        iny
        cmp #'/'
        beq _sl
        cmp #'.'
        beq _no
        sta sc_name,x
        inx
        cpx #13
        bcc _c
        bcs _no
_sl     cpx #8                  ; "SUB/NAME": SUB is a folder of the PFile (7 characters at most)
        bcs _no
        stx pf_sub
        ldx #0
_pl     cpx pf_sub
        beq _pd
        lda sc_name,x
        sta pf_pfx,x
        inx
        bne _pl
_pd     ldx #0
        beq _c
_cd2    stx pf_sl
        jsr pf_own
        ldx cur
        lda nterm,x
        ldy #0                  ; ANSI: .ANS only
        cmp #TERM_ANSI
        beq _go
        cmp #TERM_PET
        bne _no
        ldy #2                  ; 40 columns: .P40 only
        lda ncols,x
        cmp #60
        bcc _go
        ldy #1                  ; 80: .P80, then .P40
_go     sty pf_ei
        lda #3
        cpy #0
        bne _en
        lda #1
_en     sta pf_ee
_t      lda pf_ei
        asl a
        asl a
        tax
        ldy pf_sl
        lda #4
        sta tmp_b
_e      lda pf_ext,x
        sta sc_name,y
        inx
        iny
        dec tmp_b
        bne _e
        sty sc_nlen
        jsr pf_oget
        bcc _got
        inc pf_ei
        lda pf_ei
        cmp pf_ee
        bcc _t
_no     sec
        rts
_got    ldx cur
        lda bstate,x
        sta want
        lda #1
        sta raw
        jsr begin_screen
        jsr run_sync
        lda #0
        sta raw
        clc
        rts

pa_mwr  sta pm_tp
        sty pm_tp+1
        jsr pm_chk
        bcs _fail
        ldx cur                 ; LOCAL/<the module of the area>: the files of an area are in its module's folder
        lda n_area,x
        bne _am
        ldy #4
_dm     lda n_menu,y
        sta sc_dir,y
        dey
        bpl _dm
        bmi _bd
_am     jsr ar_dir
        jsr ar_meta             ; the list and the commands of a place are in its _BBS folder (made here when it is not there yet)
_bd     lda #<n_lomod
        ldy #>n_lomod
        jsr pm_cd
        bcs _fail
        lda pm_men              ; a .MEN is only ever made, never overwritten
        beq _go
        lda #DA_READ
        ldx #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr dos_open
        bcs _go
        jsr dos_close
        jmp _fail
_go     lda #0
        sta pm_len
        sta pm_len+1
        lda pm_tp
        sta ZP_STR
        lda pm_tp+1
        sta ZP_STR+1
_sl     ldy #0                  ; its length
        lda (ZP_STR),y
        beq _ld
        inc ZP_STR
        bne _s2
        inc ZP_STR+1
_s2     inc pm_len
        bne _sl
        inc pm_len+1
        bne _sl
_ld
        lda #DA_CREATE
        ldx #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr dos_open
        bcs _fail
_wr     lda pm_len
        ora pm_len+1
        beq _clo
        lda pm_len+1            ; at most 512 at a time
        cmp #2
        bcs _big
        lda pm_len
        sta pm_ck
        lda pm_len+1
        sta pm_ck+1
        jmp _w
_big    lda #0
        sta pm_ck
        lda #2
        sta pm_ck+1
_w      lda pm_tp
        sta dos_dp
        lda pm_tp+1
        sta dos_dp+1
        lda pm_ck               ; (dos_write counts dos_dn down to 0: the chunk is kept here)
        sta dos_dn
        lda pm_ck+1
        sta dos_dn+1
        jsr dos_write
        bcs _bad2
        lda pm_tp
        clc
        adc pm_ck
        sta pm_tp
        lda pm_tp+1
        adc pm_ck+1
        sta pm_tp+1
        lda pm_len
        sec
        sbc pm_ck
        sta pm_len
        lda pm_len+1
        sbc pm_ck+1
        sta pm_len+1
        jmp _wr
_clo    jsr dos_close
        lda #1
        sta pf_rl
        clc
        rts
_bad2   jsr dos_close
_fail   sec
        rts

pa_modok sta ZP_STR
        sty ZP_STR+1
        ldy #0                  ; the name (8 characters at most) is kept: ar_dir uses ZP_STR
_k      lda (ZP_STR),y
        sta pf_tmpnm,y
        beq _kd
        iny
        cpy #9
        bcc _k
        bcs _no
_kd     cpy #0                  ; (an empty name)
        beq _no
        ldx #0
_m      lda n_mods,x            ; PROF/<the area>[/<the folder>]/NAME: the folder the caller is in
        sta pf_path,x
        inx
        cpx #5
        bcc _m
        ldy cur
        lda n_area,y
        beq _nm                 ; (the main menu: the PFile is directly in the board's folder)
        jsr ar_dir
        ldx #5
        ldy #0
_d      cpy sc_dlen2
        bcs _dd
        lda sc_dir,y
        sta pf_path,x
        inx
        iny
        bne _d
_dd     lda #'/'
        sta pf_path,x
        inx
_nm     stx pm_nx
        ldy #0
_a      lda pf_tmpnm,y
        sta pf_path,x
        beq _d2
        inx
        iny
        bne _a
_d2
        lda #<pf_path
        ldy #>pf_path
        jsr pf_cd
        bcs _no
        ldy #0                  ; NAME.PF (the name is in pf_path after the area's folder)
        ldx pm_nx
_f      lda pf_path,x
        beq _fe
        sta sc_name,y
        inx
        iny
        bne _f
_fe     ldx #0
_g      lda n_pfext,x
        sta sc_name,y
        beq _fd
        inx
        iny
        bne _g
_fd     lda #DA_READ
        ldx #<sc_name
        ldy #>sc_name
        jsr dos_open
        bcs _no
        jsr dos_close
        clc
        rts
_no     sec
        rts

; pf_rebuild: read MAIN.MEN, GLOBAL.MEN, the areas and the PFiles again (not the screens): the lists changed
pf_rebuild:
        lda #0
        sta pf_rl
        ldx cur                 ; this node's PFile, by its name
        lda pf_nslot,x
        jsr pf_rr
        ldy #0
_k      lda pf_rec,y
        sta pf_tmpnm,y
        iny
        cpy #PF_NAMELEN
        bcc _k
        lda #1
        sta ovl_op              ; (INIT: lists only)
        lda #OVL_INIT
        jsr ovl_call
        lda #0
        sta ovl_op
        sta pf_from
        lda #<pf_tmpnm
        ldy #>pf_tmpnm
        jsr pf_find
        bcs _x
        ldx cur
        sta pf_nslot,x
_x      ldx #5                  ; an area that is gone: back to the main prompt
_c      lda n_area,x
        cmp ar_cnt
        bcc _ok
        lda #0
        sta n_area,x
_ok     dex
        bpl _c
        rts
pf_from   .byte 0              ; the area whose list the area editor changed (INIT op 1 reads the lists from that area on; 0: all of them; set to 0 in the file: the variables above are not cleared at start)
n_pfext   .null ".PF"
