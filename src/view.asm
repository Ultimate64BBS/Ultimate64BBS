; ---------------------------------------------------------------------------
; view.asm - F2 View: the sysop watches a caller on the console (like Alt+Tab: F2 goes to the next caller)
;
;   F2  the next caller on a node (after the last one: back to the status screen)
;   F1  back to the status screen          F3  lock the caller's keyboard (what he types is dropped)
;   F5  chat mode on/off                   F7  log him off (Y asks again)
;
; What the caller gets is shown on the console as it goes out (the tap in mux_frame, view_mirror), translated for a
; console that is PETSCII with 40 columns: a PETSCII caller as it is, an ASCII or ANSI caller with its escape
; sequences taken out (clear screen is kept; colours and cursor moves are not drawn). There is no history: the
; screen starts empty. What the sysop types goes to the caller as if he typed it (ring_putc). In chat mode the
; caller's keys are not given to the node, they are echoed back to him (and so show on the console), and what the
; sysop types goes to the caller's screen. A caller in a PFile (B_PF) is not shown and gets no keys: the status
; line says so and waits until the PFile ends.
;
; The two bottom rows of the console are the view's own (the console code stops the cursor above them while
; kv_last is 22): row 23 is the node, the name and the flags, row 24 the keys.
; The core's side, here, is what must work while a PFile runs (the tap, the caller's keys, the keys' dispatch);
; the rest (keys, drawing, chat) is in viewui.asm, part of SETUP.OVL: it runs from the loop, never inside a PFile's event.
; ---------------------------------------------------------------------------

VK_F1 = $85
VK_F3 = $86
VK_F5 = $87
VK_F7 = $88
VK_F2 = $89

        .virtual $CF8C          ; RAM outside the program (free above the MCI registers), not cleared: only the
vc_buf  .fill 32                ; caller's keys in chat mode, waiting for the loop (head vc_h, tail vc_t)
vd_buf  .fill 80                ; the two bottom rows as screen codes, before they are copied
        .endv

view_node   .byte 0             ; the node on the console (0: the status screen)
view_lock   .byte 0             ; 1: what the caller types is dropped
view_chat   .byte 0             ; 1: chat mode
view_conf   .byte 0             ; 1: waiting for Y to log him off
view_dirty  .byte 0             ; the two rows are drawn again
vw_pf       .byte 0             ; 1: the node was in a PFile when the rows were drawn
va_st       .byte 0             ; escape sequence of an ASCII caller: 0 none, 1 after ESC, 2 inside ESC [
vm_y        .byte 0
vm_t        .byte 0
vk_a        .byte 0
vs_n        .byte 0
vc_h        .byte 0
vc_t        .byte 0
vd_or       .byte 0             ; $80: the text goes in reverse
vm_col      .byte 0             ; chat: a colour code the console gets around what is mirrored (0: none)
view_kickf  .byte 0             ; the overlay asks for the goodbye screen (a screen may load overlays: it starts from here)


; view_next: F2 from the status screen (and the next caller: the overlay does that)
view_next:
        lda #5
        bne view_ov

; view_key: A = the key (0: none). Called by the loop on every pass while a node is shown. Only a key, a change on the
; two rows or a caller's key in chat mode calls the overlay.
view_key:
        sta vk_a
        ldx view_node
        lda node_state,x
        cmp #ND_CALL
        beq _alive
        lda #6                  ; he hung up
        bne view_ov
_alive  lda #0
        ldy bstate,x
        cpy #B_PF
        bne _np0
        lda #1                  ; in a PFile
_np0    cmp vw_pf
        beq _same
        sta vw_pf
        lda #1
        sta view_dirty
_same   lda vk_a
        ora view_dirty
        bne _ov
        lda vc_h
        cmp vc_t
        beq vk_ret
_ov     lda #4
view_ov sta ovl_op
        lda #OVL_STATUS
        jsr ovl_call
        bcs vk_bad
        lda view_kickf
        beq vk_ret
        lda #0
        sta view_kickf
        jmp view_kick
vk_ret  rts
vk_bad  lda #0                  ; no overlay: no view
        sta ovl_op
        sta view_node
        lda #24
        sta kv_last
        lda #240
        sta kv_chunk
        lda #1
        sta stat_dirty
        rts

; view_kick: Y after F7: the goodbye screen, then he is hung up
view_kick:
        ldx view_node
        stx cur
        lda #<ev_kick
        ldy #>ev_kick
        jsr log_event
        lda #SCR_BYE
        ldx #B_BYE
        jsr start_screen
        lda #1
        sta view_dirty
        rts

; view_rx: X = node, A = a byte the caller typed (from rx_byte). C=1: the node does not get it.
view_rx:
        ldy view_node
        beq _no
        cpx view_node
        bne _no
        ldy view_chat
        bne _chat
        ldy view_lock
        bne _drop
_no     clc
        rts
_drop   sec
        rts
_chat   ldy vc_t                ; chat: to the loop, which echoes it (nothing is sent from inside the relay read)
        pha
        tya
        clc
        adc #1
        and #$1F
        cmp vc_h
        beq _full
        sta vc_t
        pla
        sta vc_buf,y
        sec
        rts
_full   pla
        sec
        rts

; view_mirror: the tap in mux_frame: the data about to go to the shown node, mux_plen bytes at (ZP_SRC), also on the console
view_mirror:
        ldx view_node
        lda bstate,x
        cmp #B_PF
        beq _r                  ; a PFile runs: nothing is shown
        lda nterm,x
        sta vm_t
        jsr cursor_erase
        lda vm_col
        beq _nc
        jsr CHROUT
_nc     ldy #0
_l      cpy mux_plen
        beq _d
        sty vm_y
        lda (ZP_SRC),y
        jsr view_char
        ldy vm_y
        iny
        bne _l
_d      lda vm_col
        beq _nd
        lda #$9B                ; the colour of the status screen again
        jsr CHROUT
_nd     lda #1
        sta view_dirty          ; (a clear screen wipes the two rows)
_r      rts

; view_char: A = a byte of the caller's output for the console
view_char:
        ldx vm_t
        cpx #TERM_PET
        bne _asc
        jmp CHROUT              ; PETSCII: as it is
_asc    ldx va_st
        bne _esc
        cmp #27
        bne _n1
        lda #1
        sta va_st
        rts
_n1     cmp #$0D
        beq _out
        cmp #$0C                ; form feed: clear screen
        bne _n2
        lda #$93
        bne _out
_n2     cmp #8
        bne _n3
        lda #$14
        bne _out
_n3     cmp #$20                ; LF and the other controls: nothing (CR is the new line)
        bcc _skip
        cmp #$7F
        bcs _hi
        cmp #$61
        bcc _u
        cmp #$7B
        bcs _out
        sbc #$1F                ; a-z: PETSCII lower case ($41-$5A)
        bne _out
_u      cmp #$41
        bcc _out
        cmp #$5B
        bcs _out
        adc #$80                ; A-Z: $C1-$DA
_out    jmp CHROUT
_hi     lda #$A6                ; CP437 graphics: a block
        bne _out
_skip   rts
_esc    cpx #1
        bne _csi
        ldx #0
        stx va_st
        cmp #$5B                ; [
        bne _skip
        lda #2
        sta va_st
        rts
_csi    cmp #$40
        bcc _skip               ; parameters: still inside the sequence
        ldx #0
        stx va_st
        cmp #$4A                ; J
        bne _skip
        lda #$93                ; ESC [ J: clear screen
        jmp CHROUT

ev_kick .text "SYSOP LOG OFF", 0
