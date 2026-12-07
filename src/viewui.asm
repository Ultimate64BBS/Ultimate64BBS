; ---------------------------------------------------------------------------
; viewui.asm - F2 View: the part that runs in SETUP.OVL (ovl_op 4 = a pass of the view, 5 = F2, 6 = leave the view); the
; core's side, which must not use the overlay window, is view.asm. Included by ovl_setup.asm.
; ---------------------------------------------------------------------------

COL_SYSOP  = $9E                ; chat on the console: what the sysop types is yellow,
COL_CALLER = $9F                ; what the caller types is cyan

view_op:
        ldx ovl_op
        lda #0
        sta ovl_op
        cpx #5
        beq _nx
        bcs _ex
        jsr view_run
        clc
        rts
_nx     jsr view_next
        clc
        rts
_ex     jsr view_exit
        clc
        rts

; view_next: F2: the next caller after the one shown (the first when none is)
view_next:
        ldx view_node
_l      inx
        cpx mux_nodes
        beq _chk
        bcs _none
_chk    lda node_state,x
        cmp #ND_CALL
        bne _l
        jmp view_switch
_none   jmp view_exit

; view_switch: X = the node to show
view_switch:
        stx vs_n
        lda view_node
        beq _fresh
        jsr view_release        ; (the one that was shown: chat ends, the keyboard is free again)
_fresh  lda vs_n
        sta view_node
        lda #0
        sta view_lock
        sta view_chat
        sta vc_cur
        sta view_conf
        sta va_st
        sta vc_h
        sta vc_t
        sta vw_pf
        lda #22                 ; two rows of the screen belong to the view
        sta kv_last
        lda #220
        sta kv_chunk
        lda #$92                ; reverse off
        jsr CHROUT
        lda #$93
        jsr CHROUT
        jmp view_draw

; view_release: chat and lock of the node shown end (it may be gone: then there is nobody to tell)
view_release:
        lda view_chat
        beq _nc
        lda #0
        sta view_chat
        ldx view_node
        lda node_state,x
        cmp #ND_CALL
        bne _nc
        lda #0                  ; (his own colour back before the notice)
        jsr vc_color
        lda #<t_chat2
        ldy #>t_chat2
        jsr view_msg
_nc     lda #0
        sta view_lock
        sta view_conf
        sta vc_h
        sta vc_t
        rts

; view_exit: back to the status screen
view_exit:
        lda view_node
        beq _x
        jsr view_release
        lda #0
        sta view_node
        lda #24
        sta kv_last
        lda #240
        sta kv_chunk
        lda stat_on
        beq _blank
        lda #1
        sta stat_dirty          ; (the loop draws it again)
        rts
_blank  lda #$93
        jmp CHROUT
_x      rts

; view_msg: A/Y = a zero ended text, sent to the caller's screen on its own line
view_msg:
        pha
        tya
        pha
        jsr view_nl
        pla
        tay
        pla
        ldx view_node
        jsr node_puts
; view_nl: a new line on the caller's screen (CR, and LF unless he is a PETSCII terminal)
view_nl:
        ldx view_node
        lda #$0D
        jsr node_putc
        ldx view_node
        lda nterm,x
        cmp #TERM_PET
        beq _x
        lda #$0A
        jmp node_putc
_x      rts


view_run:
        jsr view_chatin
        lda vk_a
        beq _redraw
        ldx view_conf
        beq _k1
        ldx #0                  ; the answer to "log him off?"
        stx view_conf
        inx
        stx view_dirty
        cmp #$59
        beq _kick
        cmp #$D9
        beq _kick
        bne _redraw
_k1     cmp #VK_F1
        bne _k2
        jmp view_exit
_k2     cmp #VK_F2
        bne _k3
        jmp view_next
_k3     ldx view_node
        ldy bstate,x
        cpy #B_PF
        beq _redraw             ; in a PFile: only F1 and F2
        cmp #VK_F3
        bne _k4
        lda view_lock
        eor #1
        sta view_lock
        jmp _dirty
_k4     cmp #VK_F5
        bne _k5
        jmp view_chatflip
_k5     cmp #VK_F7
        bne _k6
        lda #1
        sta view_conf
        jmp _dirty
_k6     cmp #$80
        bcc _tr
        cmp #$C1
        bcc _redraw             ; any other function key ($C1-$DA are the shifted letters)
_tr     jsr view_tr
        cmp #0
        beq _redraw
        ldx view_chat
        bne _say
        ldx view_node
        jsr ring_putc           ; as if he typed it
        jmp _redraw
_say    ldx #COL_SYSOP          ; chat: onto his screen
        stx vm_col
        jsr view_cout
        ldx #0
        stx vm_col
        jmp _redraw
_kick   lda #0                  ; (chat ends without a notice: the goodbye follows)
        sta view_chat
        sta view_lock
        lda #1
        sta view_kickf
        rts
_dirty  lda #1
        sta view_dirty
_redraw lda view_dirty
        beq _x
        jmp view_draw
_x      rts


; view_chatflip: F5
view_chatflip:
        lda view_chat
        eor #1
        sta view_chat
        beq _off
        lda #0
        sta vc_h
        sta vc_t
        sta vc_cur
        ldx view_node           ; the sysop talks to him: he no longer pages
        jsr pg_clear
        lda #<t_chat1
        ldy #>t_chat1
        jsr view_msg
        jmp _d
_off    lda #0
        jsr vc_color
        lda #<t_chat2
        ldy #>t_chat2
        jsr view_msg
_d      lda #1
        sta view_dirty
        jmp view_draw

; view_chatin: the caller's keys of chat mode, echoed back to him
view_chatin:
_l      lda vc_h
        cmp vc_t
        beq _x
        tax
        lda vc_buf,x
        pha
        inx
        txa
        and #$1F
        sta vc_h
        pla
        ldx #COL_CALLER         ; (what is echoed to the console, in his colour)
        stx vm_col
        jsr view_cout
        ldx #0
        stx vm_col
        jmp _l
_x      rts

; view_cout: A = a byte for the caller's screen (what the sysop typed, or what the caller typed in chat)
view_cout:
        pha
        lda vm_col
        beq _nc
        jsr vc_color            ; chat: the sysop's text is yellow and the caller's cyan on his terminal too
_nc     pla
        ldx view_node
        ldy nterm,x
        cpy #TERM_PET
        beq _put
        cmp #$7F
        bne _n
        lda #8
_n      cmp #8
        beq _bs
        cmp #$0D
        beq _cr
        cmp #$20
        bcc _x
_put    ldx view_node
        jmp node_putc
_cr     jmp view_nl
_bs     lda #8
        ldx view_node
        jsr node_putc
        lda #32
        ldx view_node
        jsr node_putc
        lda #8
        ldx view_node
        jmp node_putc
_x      rts

; vc_color: A = COL_SYSOP, COL_CALLER or 0 (his own colour): sent to the caller's terminal when it changes (PETSCII, ANSI; plain ASCII has none)
vc_color:
        cmp vc_cur
        beq _r
        sta vc_cur
        ldx view_node
        ldy nterm,x
        cpy #TERM_PET
        beq _pet
        cpy #TERM_ANSI
        bne _r
        ldx view_node
        lda vc_cur
        beq _ar
        cmp #COL_SYSOP
        beq _ay
        lda #<vc_ansc
        ldy #>vc_ansc
        jmp node_puts
_ay     lda #<vc_ansy
        ldy #>vc_ansy
        jmp node_puts
_ar     lda #<vc_ansr
        ldy #>vc_ansr
        jmp node_puts
_pet    lda vc_cur
        bne _pc
        lda #$05                ; white
_pc     ldx view_node
        jmp node_putc
_r      rts
vc_cur      .byte 0
vc_ansr     .byte 27, '[', '0', 'm', 0
vc_ansy     .byte 27, '[', '1', ';', '3', '3', 'm', 0
vc_ansc     .byte 27, '[', '1', ';', '3', '6', 'm', 0

; view_tr: A = a key of the console -> the byte for this caller's terminal (0: none)
view_tr:
        ldx view_node
        ldy nterm,x
        cpy #TERM_PET
        beq _r                  ; PETSCII: as it is typed
        cmp #$14                ; DEL
        bne _a
        lda #8
        rts
_a      cmp #$0D
        beq _r
        cmp #$20
        bcc _no
        cmp #$41
        bcc _r                  ; space, digits, punctuation
        cmp #$5B
        bcs _b
        adc #$20                ; typed letters are lower case in the console's set
        rts
_b      cmp #$60
        bcc _r
        cmp #$C1
        bcc _no
        cmp #$DB
        bcs _no
        sbc #$7F                ; shifted: upper case
        rts
_no     lda #0
_r      rts

; view_sc: A = a character of a name -> its screen code
view_sc:
        cmp #$61
        bcc _a
        cmp #$7B
        bcs _sp
        sbc #$5F                ; a-z: $01-$1A
        rts
_a      cmp #$20
        bcc _sp
        cmp #$5B
        bcc _ok
_sp     lda #$20
_ok     rts

; vd_str: A/Y = a zero ended text in screen codes -> vd_buf at X (X after it)
vd_str:
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _x
        ora vd_or
        sta vd_buf,x
        inx
        iny
        bne _l
_x      rts

; view_draw: the two rows at the bottom
view_draw:
        lda #0
        sta view_dirty
        sta vd_or
        ldx #79
        lda #$20
_f      sta vd_buf,x
        dex
        bpl _f
        lda #<t_node
        ldy #>t_node
        ldx #0
        jsr vd_str
        lda view_node
        ora #$30
        sta vd_buf,x
        ldx view_node
        lda n_in,x
        beq _nd                 ; no password yet: no name
        lda view_node           ; the user name: bi_handle + node * 17
        asl a
        asl a
        asl a
        asl a
        clc
        adc view_node
        tay
        ldx #8
_nm     lda bi_handle,y
        beq _nd
        jsr view_sc
        sta vd_buf,x
        iny
        inx
        cpx #20
        bcc _nm
_nd     ldx view_node
        lda bstate,x
        cmp #B_PF
        bne _np
        lda #$80
        sta vd_or
        lda #<t_game
        ldy #>t_game
        ldx #21
        jsr vd_str
        jmp _keys
_np     lda view_conf
        beq _nc
        lda #$80
        sta vd_or
        lda #<t_conf
        ldy #>t_conf
        ldx #22
        jsr vd_str
        jmp _keys
_nc     lda view_lock
        beq _nl
        lda #$80
        sta vd_or
        lda #<t_lock
        ldy #>t_lock
        ldx #26
        jsr vd_str
_nl     lda view_chat
        beq _keys
        lda #$80
        sta vd_or
        lda #<t_chat
        ldy #>t_chat
        ldx #33
        jsr vd_str
_keys   lda #0
        sta vd_or
        lda #<t_keys
        ldy #>t_keys
        ldx #40
        jsr vd_str
        ldy #39
_c      lda vd_buf,y
        sta $0798,y
        lda vd_buf+40,y
        sta $07C0,y
        lda #1
        sta $DB98,y
        lda #15
        sta $DBC0,y
        dey
        bpl _c
        rts


        .enc "vw"              ; screen codes of the mixed case set
        .cdef " @", $20
        .cdef "az", $01
        .cdef "AZ", $41
t_node  .text "Node ", 0
t_game  .text "IN A GAME - WAITING", 0
t_conf  .text "LOG HIM OFF? Y/N", 0
t_lock  .text "LOCKED", 0
t_chat  .text "CHAT", 0
t_keys  .text "F1 exit F2 next F3 lock F5 chat F7 off", 0
        .enc "none"
t_chat1 .text "*** SYSOP CHAT ***", 0
t_chat2 .text "*** CHAT ENDED ***", 0
