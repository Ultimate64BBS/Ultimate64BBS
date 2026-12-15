; bss.inc - zero-filled buffers that were in the program image (sizes from the original .fill lines).
; They live in free pockets of RAM (each checked against the label file) and are cleared at start by bss_clear.
; A new buffer goes in here by hand: take bytes from the end of a pocket and extend its line in bss_tab.
cf_dir       = $B372       ;  41 bytes (config.asm)
cf_host      = $B39B       ;  41 bytes (config.asm)
ov_ev        = $B3C4       ;  28 bytes (ovl.asm)
ur_rec       = $C433       ;  64 bytes (users.asm)
dos_path     = $C473       ;  60 bytes (dos.asm)
dos_root     = $C4AF       ;  48 bytes (dos.asm)
ea_note      = $C4DF       ;  32 bytes (board.asm)
lg_line      = $F91A       ;  72 bytes (log.asm)
dos_hdr      = $F962       ;  64 bytes (dos.asm)
ur_hdr       = $F9A2       ;  64 bytes (users.asm)
logon_t      = $F9E2       ;  30 bytes (board.asm)
dos_prof     = $FBC0       ;  48 bytes (dos.asm; set by dos_init, not in the cleared pockets)
cf_buf       = $FE60       ; 256 bytes (config.asm)
ar_name      = $FF60       ;  72 bytes (board.asm)
cmd_line     = $FFA8       ;  20 bytes (board.asm)
ovl_inreu    = $BE00       ;  64 bytes (ovl.asm: OVL_SLOTS)
ovl_llo      = $BE40       ;  64 bytes
rl_st        = $BEC0       ; SYSUI.OVL op 13 (the F5 reload): its state, the request for the core, the board, callers online (any board, this board)
rl_rq        = $BEC1
rl_bi        = $BEC2
rl_any       = $BEC3
rl_ref       = $BEC4
ur_name      = $BEC5       ;  36 bytes (users.asm: the typed name; the handle or the username)
n_vote       = $BEE9       ;   6 bytes (VOTE.OVL: 1 once the caller was offered a new vote; cleared in node_wipe)
ovl_lhi      = $BE80       ;  64 bytes ($BEC0-$BEC4: the F5 reload's state; $BEC5-$BEF3 free; bd_tab is at $BEF4)

        .section init
; the pockets that are cleared: start, length
bss_tab
        .word $BE00, 192
        .word $FE60, 396
        .word $F91A, 230
        .word $C433, 204
        .word $B372, 110
        .word 0
bss_clear
        ldx #0
_bc1     lda bss_tab,x
        sta ZP_STR
        lda bss_tab+1,x
        sta ZP_STR+1
        ora ZP_STR
        beq _bcx                ; the end of the table
        lda bss_tab+2,x
        sta ZP_CT
        lda bss_tab+3,x
        sta ZP_CT+1
        ldy #0
        tya
_bc2     sta (ZP_STR),y
        inc ZP_STR
        bne _bc3
        inc ZP_STR+1
_bc3     lda ZP_CT
        bne _bc4
        dec ZP_CT+1
_bc4     dec ZP_CT
        lda ZP_CT
        ora ZP_CT+1
        bne _bc5
        inx
        inx
        inx
        inx
        bne _bc1
_bc5     lda #0
        beq _bc2
_bcx     rts
        .send

; the pockets lie behind the blocks that own the RAM in front of them: the build fails if one of them grows into its pocket
; $F91A-$F9FF follows SHA.OVL (2330 bytes at $F000): ovl_sha.asm must stay below $F91A
