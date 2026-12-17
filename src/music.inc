; mu_refresh: work out the music bit of node cur (bit 6 of dstate; bit 7 is the CTerm bit the term detection set, HELP.OVL):
; bit 6 = the caller is on ANSI now, his terminal is a CTerm and his EP Music (user record byte 62, bit 3) is Enabled.
; A PFile reads it through api_caps ($FC54, written by INIT: ldx cur, lda dstate,x, and #$40). Run from the main menu (GRID.OVL) and
; from EP (Music toggled, TERM). Clobbers A, X, Y.
mu_refresh:
        ldx cur
        lda dstate,x
        and #$BF
        sta dstate,x
        bpl _mr                 ; bit 7 clear: not a CTerm
        lda nterm,x
        cmp #TERM_ANSI
        bne _mr
        lda n_uidx,x
        beq _mr                 ; no account
        jsr ur_get
        lda ur_rec+62
        and #8
        beq _mr
        ldx cur
        lda dstate,x
        ora #$40
        sta dstate,x
_mr     rts
