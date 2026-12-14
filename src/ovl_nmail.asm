; ovl_nmail.asm - NMAIL.OVL: send netmail (the command NM in a base; docs/message-ranges.md, "Netmail")
;
; The sysop asks for the address (zone:net/node[.point]), the name and the subject, writes the text in the line editor; the text becomes a type 2+ packet with one
; private message in <board>/FTN/OUT (the mailer or tosser picks it up), and a copy is posted in the base the sysop is in (the NETMAIL base: a line at the end
; of the text says where it went). The network is the first one that is on in FTN1.CFG .. FTN8.CFG with the zone of the address, else the first one that is on;
; its ADR= is the sender. The text is in the editor's state in the REU (as MSGS2.OVL's posts).
; ovl_op 1: NM typed. 2: the address is typed. 3: the name. 4: the subject (then the editor starts). 9: the editor saved (the editor goes to e_ovl, this overlay).

        .enc "none"
OVL_BASE = $E000
        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp nm_entry

REC     = PF_SCRATCH            ; (mslib's)
PTH     = PF_SCRATCH + 64
NMB     = PF_SCRATCH + 128
OUT     = PF_SCRATCH
wp      = $F7                   ; where the packet goes on
V       = PF_SCRATCH + 160      ; the sender (zone, net, node, point: 4 words) and the destination (4 words)
pv      = V + 16                ; an address that was read
tadr    = V + 24                ; the address of the network looked at (24 bytes)
sadr    = V + 48                ; the one chosen (24 bytes)
nm_ad   = ED_ST + $D6           ; the address typed (17 characters, zero ended): the visual editor keeps its cursor in ED_ST+$D0..$D5, ED2.OVL the search texts in e_s1/e_s2
cbuf    = $EF00                 ; a configuration file (63 bytes of it: ADR= and ON= come early)

nm_entry
        lda ovl_op
        cmp #9
        bne _a
        jmp nm_save
_a      cmp #4
        bne _b
        jmp nm_sub
_b      cmp #3
        bne _c
        jmp nm_nam
_c      cmp #2
        bne _d
        jmp nm_adr
_d      cmp #5
        bne nm_start
        jsr p_stin              ; 5: MS got an address (MAIL.OVL): the copy of the netmail will go to the sender's own mail (e_to)
        lda #4
        sta e_pur
        lda #OVL_NMAIL
        sta e_ovl
        ldx cur
        lda n_uidx,x
        sta e_to
        jsr p_stout
        jmp nm_adr

nm_start
        ldx cur
        lda n_fold,x
        cmp #2
        bcs _in
        lda #<m_notin
        ldy #>m_notin
        jsr msg_ob
        jsr p_flush
        jmp to_prompt
_in     ldx #0
        txa
_z      sta ED_ST,x
        inx
        bne _z
        lda #4                  ; (a post to a base for MAIL.OVL's deliver, 4: the visual editor clears e_ovl on a save, so MSGS.OVL op 9 sends the save here)
        sta e_pur
        lda #OVL_NMAIL
        sta e_ovl
        ldx #2
        lda #<m_adr
        ldy #>m_adr
; nm_ask: X = the step that gets the line, A/Y = the question
nm_ask  sta mp
        sty mp+1
        stx e_step
        lda #2
        sta e_mode
        lda #0
        sta e_len
        lda #40
        sta e_cols
        ldx cur
        lda #B_ED
        sta bstate,x
        jsr p_stout
        lda mp
        ldy mp+1
        jsr msg_ob
        jmp p_flush

; cp_l: the line typed -> (A,Y) at most X characters, zero ended; Y = its length
nm_adr  jsr p_stin
        ldx #23
        lda #<e_s1
        ldy #>e_s1
        jsr cp_l
        lda #0
        sta e_s2                ; a name before an @ ("Gary @ 64:500/1") goes to e_s2, the address moves to the front of e_s1
        ldy #0
_f      lda e_s1,y
        beq _na
        cmp #'@'
        beq _at
        iny
        bne _f
_at     sty cl
        ldx #0
_nn     cpx cl
        bcs _tr
        lda e_s1,x
        sta e_s2,x
        inx
        bne _nn
_tr     cpx #0                  ; no spaces at the end of the name
        beq _tz
        lda e_s2-1,x
        cmp #' '
        bne _tz
        dex
        bne _tr
_tz     lda #0
        sta e_s2,x
        ldy cl
_sk     iny
        lda e_s1,y
        cmp #' '
        beq _sk
        ldx #0
_mv     lda e_s1,y
        sta e_s1,x
        beq _na
        inx
        iny
        bne _mv
_na     lda #<e_s1
        sta ZP_STR
        lda #>e_s1
        sta ZP_STR+1
        jsr pa_addr
        bcc _ok
        ldx #2
        lda #<m_bad
        ldy #>m_bad
        jmp nm_ask
_ok     ldx #0                  ; keep the address where the editors do not write (nm_ad is 6 bytes above e_s1: copied from the end)
_kl     lda e_s1,x
        beq _kz
        inx
        cpx #17
        bcc _kl
_kz     lda #0
        sta nm_ad,x             ; (past the end of the source)
_ky     dex
        bmi _kd
        lda e_s1,x
        sta nm_ad,x
        bne _ky
_kd     lda e_s2                ; the name came with the address: on to the subject
        beq _nq
        jsr nm_show
        ldx #4
        lda #<m_subjp
        ldy #>m_subjp
        jmp nm_ask
_nq     ldx #3
        lda #<m_nam
        ldy #>m_nam
        jmp nm_ask
cp_l    sta ZP_STR
        sty ZP_STR+1
        stx cl
        ldy #0
_c      cpy e_len
        bcs _d
        cpy cl
        bcs _d
        lda e_line,y
        sta (ZP_STR),y
        iny
        bne _c
_d      lda #0
        sta (ZP_STR),y
        rts

nm_nam  jsr p_stin
        ldx #23
        lda #<e_s2
        ldy #>e_s2
        jsr cp_l
        cpy #0
        bne _k
        ldx #0                  ; nothing typed: Sysop
_s      lda s_sysop,x
        sta e_s2,x
        beq _k
        inx
        bne _s
_k      jsr nm_show
        ldx #4
        lda #<m_subjp
        ldy #>m_subjp
        jmp nm_ask

; nm_show: before the subject: "Sending as NAME at ADDRESS" (the name the packet will carry and the address of the network it goes out on)
nm_show lda #<nm_ad
        sta ZP_STR
        lda #>nm_ad
        sta ZP_STR+1
        jsr pa_addr
        bcs _r
        ldx #7
_d      lda pv,x
        sta V+8,x
        dex
        bpl _d
        jsr find_org
        bcs _r                  ; (no network is on: nm_save says so)
        ldx cur
        lda n_uidx,x
        jsr ur_get
        jsr rn_name
        sta ZP_STR
        sty ZP_STR+1
        ldy #0
_n      lda (ZP_STR),y
        beq _nz
        sta bi_gstr + 8 * 32,y
        iny
        cpy #31
        bcc _n
_nz     lda #0
        sta bi_gstr + 8 * 32,y
        ldy #0
_a      lda sadr,y
        beq _az
        sta bi_gstr + 9 * 32,y
        iny
        cpy #23
        bcc _a
_az     lda #0
        sta bi_gstr + 9 * 32,y
        lda #<m_send
        ldy #>m_send
        jmp msg_ob
_r      rts

nm_sub  jsr p_stin
        ldx #47
        lda #<e_sub
        ldy #>e_sub
        jsr cp_l
        cpy #0
        bne _go
        lda #<m_canc
        ldy #>m_canc
        jsr msg_ob
        jsr p_flush
        jmp to_prompt
_go     jsr p_stout
        lda #OVL_ED
        sta ov_chain
        lda #1
        sta ov_chain+1
        clc
        rts

; ---- the editor saved: the packet
nm_save jsr p_stin
        lda #<nm_ad
        sta ZP_STR
        lda #>nm_ad
        sta ZP_STR+1
        jsr pa_addr
        bcc _gd
        lda #<m_bad             ; (never: nm_adr checked it; but a packet with no destination must not go out)
        ldy #>m_bad
        bne _sy
_gd     ldx #7
_d      lda pv,x
        sta V+8,x
        dex
        bpl _d
        jsr find_org
        bcs _nn
        lda #<sadr
        sta ZP_STR
        lda #>sadr
        sta ZP_STR+1
        jsr pa_addr
        ldx #7
_o      lda pv,x
        sta V,x
        dex
        bpl _o
        jsr mk_pkt
        bcc _ok
        lda #<m_fail
        ldy #>m_fail
        bne _sy
_nn     lda #<m_nonet
        ldy #>m_nonet
_sy     jsr msg_ob
        jsr p_flush
        jmp to_prompt
_ok     jsr mk_note             ; the copy gets a line that says where the packet went
        lda #<m_ok
        ldy #>m_ok
        jsr msg_ob
        lda #OVL_MSGS           ; (the copy is an ordinary post)
        ldy #2
        ldx e_to
        beq _cp
        lda #OVL_MAIL           ; (from MS: the copy is mail to the sender)
        ldy #1
_cp     sta ov_chain
        sty e_pur
        jsr p_stout
        lda #0                  ; (no To: account: the copy has none)
        sta e_ta
        lda #9
        sta ov_chain+1
        clc
        rts

; mk_note: "Netmail to NAME at ZONE:NET/NODE" at the end of the text in the REU (e_tl grows)
mk_note lda #<TR_BASE
        sta wp
        lda #>TR_BASE
        sta wp+1
        lda #<s_to
        ldy #>s_to
        jsr ws
        lda #<e_s2
        ldy #>e_s2
        jsr ws
        lda #<s_at
        ldy #>s_at
        jsr ws
        lda #<nm_ad
        ldy #>nm_ad
        jsr ws
        lda #13
        jsr wb
        lda wp
        sec
        sbc #<TR_BASE
        sta wl
        lda #0
        sta wl+1
        jsr p_reu
        inc reu_off+1
        lda reu_off
        clc
        adc e_tl
        sta reu_off
        lda reu_off+1
        adc e_tl+1
        sta reu_off+1
        lda #<TR_BASE
        sta reu_c64
        lda #>TR_BASE
        sta reu_c64+1
        lda wl
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_STASH
        jsr reu_do
        lda e_tl
        clc
        adc wl
        sta e_tl
        bcc _x
        inc e_tl+1
_x      rts

; mk_pkt: the packet at TR_BASE, then the file FTN/OUT/DDHHMMSS.PKT. C=1: it could not be written
mk_pkt  ldx #7                  ; the file name and the MSGID number: day, hour, minute, second
_s      ldy st_o,x
        lda clk_buf,y
        sta pname,x
        dex
        bpl _s
        ldy #71
        lda #0
_z      sta TR_BASE,y
        dey
        bpl _z
        lda #13                 ; the addresses: packet header and message header
        sta hi
_p      ldx hi
        ldy hp_d,x
        lda hp_s,x
        tax
        lda V,x
        sta TR_BASE,y
        lda V+1,x
        sta TR_BASE+1,y
        dec hi
        bpl _p
        lda #2
        sta TR_BASE+18          ; packet type 2
        sta TR_BASE+58          ; message type 2
        lda #$FE
        sta TR_BASE+24          ; product code: none
        lda #1
        sta TR_BASE+25
        sta TR_BASE+41          ; capability word 1 and its copy
        sta TR_BASE+44
        sta TR_BASE+68          ; private
        ldx #6                  ; the date: year, month - 1, day, hour, minute, second
        jsr d2
        clc
        adc #$D0
        sta TR_BASE+4
        lda #7
        adc #0
        sta TR_BASE+5
        ldx #9
        jsr d2
        sec
        sbc #1
        sta TR_BASE+6
        ldx #12
        jsr d2
        sta TR_BASE+8
        ldx #15
        jsr d2
        sta TR_BASE+10
        ldx #18
        jsr d2
        sta TR_BASE+12
        ldx #21
        jsr d2
        sta TR_BASE+14
        lda #<(TR_BASE+72)
        sta wp
        lda #>(TR_BASE+72)
        sta wp+1
        lda clk_buf+12          ; "12 Dec 26  18:40:00"
        jsr wb
        lda clk_buf+13
        jsr wb
        lda #' '
        jsr wb
        ldx #9
        jsr d2
        sec
        sbc #1
        sta q0
        asl a
        adc q0
        tax
        ldy #3
_m      stx q0
        sty q1
        lda s_mon,x
        jsr wb
        ldx q0
        ldy q1
        inx
        dey
        bne _m
        lda #' '
        jsr wb
        lda clk_buf+6
        jsr wb
        lda clk_buf+7
        jsr wb
        lda #' '
        jsr wb
        jsr wb
        ldx #0
_t      stx q0
        lda clk_buf+15,x
        jsr wb
        ldx q0
        inx
        cpx #8
        bcc _t
        lda #0
        jsr wb
        lda #<e_s2              ; To, From, Subject
        ldy #>e_s2
        jsr ws
        lda #0
        jsr wb
        ldx cur
        lda n_uidx,x
        jsr ur_get
        jsr rn_name             ; the username (a space for each dot) when the network says RN=Y, else the handle
        jsr ws
        lda #0
        jsr wb
        lda #<e_sub
        ldy #>e_sub
        jsr ws
        lda #0
        jsr wb
        lda #<s_intl            ; the kludges: INTL, FMPT, TOPT, MSGID, PID
        ldy #>s_intl
        jsr ws
        ldx #8
        jsr wadr
        lda #' '
        jsr wb
        ldx #0
        jsr wadr
        lda #13
        jsr wb
        lda V+6
        ora V+7
        beq _nf
        lda #<s_fmpt
        ldy #>s_fmpt
        jsr ws
        ldx #6
        jsr wnum
        lda #13
        jsr wb
_nf     lda V+14
        ora V+15
        beq _nt
        lda #<s_topt
        ldy #>s_topt
        jsr ws
        ldx #14
        jsr wnum
        lda #13
        jsr wb
_nt     lda #<s_msgid
        ldy #>s_msgid
        jsr ws
        ldx #0
        jsr wadr
        lda #' '
        jsr wb
        ldx #0
_i      stx q0
        lda pname,x
        jsr wb
        ldx q0
        inx
        cpx #8
        bcc _i
        lda #13
        jsr wb
        lda #<s_pid
        ldy #>s_pid
        jsr ws
        lda e_tl                ; the text from the REU
        ora e_tl+1
        beq _e
        jsr p_reu
        inc reu_off+1
        lda wp
        sta reu_c64
        lda wp+1
        sta reu_c64+1
        lda e_tl
        sta reu_len
        lda e_tl+1
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        lda wp
        clc
        adc e_tl
        sta wp
        lda wp+1
        adc e_tl+1
        sta wp+1
_e      lda #0                  ; the end of the message, the end of the packet
        jsr wb
        jsr wb
        jsr wb
        lda wp
        sec
        sbc #<TR_BASE
        sta wl
        lda wp+1
        sbc #>TR_BASE
        sta wl+1
        lda #<n_ftn
        ldy #>n_ftn
        jsr dos_mkdir
        lda #<n_out
        ldy #>n_out
        jsr dos_mkdir
        lda #<n_out
        ldy #>n_out
        jsr dos_dir
        bcs _bad
        lda #DA_CREATE
        ldx #<pname
        ldy #>pname
        jsr dos_open
        bcs _bad
        lda #<TR_BASE
        sta wq
        lda #>TR_BASE
        sta wq+1
_wr     lda wl
        ora wl+1
        beq _wd
        lda wl+1                ; at most 512 at a time
        cmp #2
        bcs _big
        lda wl
        sta wc
        lda wl+1
        sta wc+1
        jmp _w
_big    lda #0
        sta wc
        lda #2
        sta wc+1
_w      lda wq
        sta dos_dp
        lda wq+1
        sta dos_dp+1
        lda wc
        sta dos_dn
        lda wc+1
        sta dos_dn+1
        jsr dos_write
        bcs _bc
        lda wq
        clc
        adc wc
        sta wq
        lda wq+1
        adc wc+1
        sta wq+1
        lda wl
        sec
        sbc wc
        sta wl
        lda wl+1
        sbc wc+1
        sta wl+1
        jmp _wr
_wd     jsr dos_close
        clc
        rts
_bc     jsr dos_close
_bad    sec
        rts

; find_org: the network whose ADR= is the sender: the first one that is on with the zone of the address (V+8), else the first one that is on. C=1: none is on
find_org
        lda #0
        sta fo
        lda #'1'
        sta n_cfg+3
_n      lda #<n_prof
        ldy #>n_prof
        jsr dos_dir
        bcs _nx
        lda #DA_READ
        ldx #<n_cfg
        ldy #>n_cfg
        jsr dos_open
        bcs _nx
        lda #63
        ldx #0
        jsr dos_read
        ldx #0
_cp     cpx uci_resp_len
        bcs _cz
        lda uci_resp,x
        sta cbuf,x
        inx
        cpx #63
        bcc _cp
_cz     lda #0
        sta cbuf,x
        jsr dos_close
        lda #<k_on
        ldy #>k_on
        jsr fk
        bcs _nx
        lda cbuf,x
        and #$DF
        cmp #'Y'
        bne _nx
        lda #<k_adr
        ldy #>k_adr
        jsr fk
        bcs _nx
        ldy #0
_ca     lda cbuf,x
        cmp #$21
        bcc _ce
        sta tadr,y
        inx
        iny
        cpy #23
        bcc _ca
_ce     lda #0
        sta tadr,y
        lda #<tadr
        sta ZP_STR
        lda #>tadr
        sta ZP_STR+1
        jsr pa_addr
        bcs _nx
        lda fo
        bne _ck
        jsr cp_s
        lda #1
        sta fo
_ck     lda fo
        cmp #2
        beq _nx
        lda pv
        cmp V+8
        bne _nx
        lda pv+1
        cmp V+9
        bne _nx
        jsr cp_s
        lda #2
        sta fo
_nx     inc n_cfg+3
        lda n_cfg+3
        cmp #'9'
        bcc _n
        lda fo
        beq _no
        clc
        rts
_no     sec
        rts
cp_s    lda n_cfg+3             ; (the network chosen: its file is read again for RN=)
        sta sel_n
        ldy #23
_c      lda tadr,y
        sta sadr,y
        dey
        bpl _c
        rts

; fk: A/Y = a key ("ADR=") -> X = where its value starts in cbuf; C=1: not there
fk      sta ZP_STR
        sty ZP_STR+1
        lda #0
        sta px
_p      ldy #0
_c      lda (ZP_STR),y
        beq _f
        sta q0
        tya
        clc
        adc px
        tax
        lda cbuf,x
        cmp q0
        bne _n
        iny
        bne _c
_f      tya
        clc
        adc px
        tax
        clc
        rts
_n      inc px
        lda px
        cmp #60
        bcc _p
        sec
        rts

; pa_addr: the address at (ZP_STR) -> pv (zone, net, node, point, words). C=1: it is not one
pa_addr ldy #0
        jsr rdn
        bcs _x
        lda nv
        sta pv
        lda nv+1
        sta pv+1
        lda (ZP_STR),y
        cmp #':'
        bne _x
        iny
        jsr rdn
        bcs _x
        lda nv
        sta pv+2
        lda nv+1
        sta pv+3
        lda (ZP_STR),y
        cmp #'/'
        bne _x
        iny
        jsr rdn
        bcs _x
        lda nv
        sta pv+4
        lda nv+1
        sta pv+5
        lda #0
        sta pv+6
        sta pv+7
        lda (ZP_STR),y
        cmp #'.'
        bne _e
        iny
        jsr rdn
        bcs _x
        lda nv
        sta pv+6
        lda nv+1
        sta pv+7
        lda (ZP_STR),y
_e      cmp #$21
        bcs _x
        clc
        rts
_x      sec
        rts
; rdn: a decimal number at (ZP_STR),y -> nv. C=1: no digit
rdn      lda #0
        sta nv
        sta nv+1
        sta nd
_l      lda (ZP_STR),y
        sec
        sbc #'0'
        cmp #10
        bcs _e
        pha
        lda nv
        asl a
        sta q0
        lda nv+1
        rol a
        sta q1
        asl q0
        rol q1
        lda nv
        clc
        adc q0
        sta q0
        lda nv+1
        adc q1
        sta q1
        asl q0
        rol q1
        pla
        clc
        adc q0
        sta nv
        lda q1
        adc #0
        sta nv+1
        inc nd
        iny
        bne _l
_e      lda nd
        beq _n
        clc
        rts
_n      sec
        rts

; the output into the packet at wp
wb      ldy #0
        sta (wp),y
        inc wp
        bne _r
        inc wp+1
_r      rts
ws      sta ZP_STR
        sty ZP_STR+1
        ldy #0
_l      lda (ZP_STR),y
        beq _r
        sty wy
        jsr wb
        ldy wy
        iny
        bne _l
_r      rts
; wadr: X = the place of an address in V: zone:net/node. wnum: the word at V+X in decimal
wadr    stx ax
        jsr wnum
        lda #':'
        jsr wb
        inc ax
        inc ax
        ldx ax
        jsr wnum
        lda #'/'
        jsr wb
        inc ax
        inc ax
        ldx ax
wnum    lda V,x
        ldy V+1,x
pnum    sta nv
        sty nv+1
        lda #0
        sta nz
        tax
_d      ldy #'0'
_s      lda nv
        sec
        sbc ptl,x
        pha
        lda nv+1
        sbc pth,x
        bcc _e
        sta nv+1
        pla
        sta nv
        iny
        bne _s
_e      pla
        cpx #4
        beq _p
        cpy #'0'
        bne _p
        lda nz
        beq _n
_p      lda #1
        sta nz
        stx px
        tya
        jsr wb
        ldx px
_n      inx
        cpx #5
        bcc _d
        rts
; d2: X = the place of two digits in clk_buf -> A = their value
d2      lda clk_buf,x
        and #15
        asl a
        sta q0
        asl a
        asl a
        clc
        adc q0
        sta q0
        lda clk_buf+1,x
        and #15
        clc
        adc q0
        rts

; ---------------------------------------------------------------- data
hp_d    .byte 0, 2, 20, 22, 34, 36, 46, 48, 50, 52, 60, 62, 64, 66
hp_s    .byte 4, 12, 2, 10, 0, 8, 0, 8, 6, 14, 4, 12, 2, 10
ptl     .byte <10000, <1000, <100, <10, <1
pth     .byte >10000, >1000, >100, >10, >1
st_o    .byte 12, 13, 15, 16, 18, 19, 21, 22
s_mon   .text "JanFebMarAprMayJunJulAugSepOctNovDec"
s_sysop .null "Sysop"
s_to    .null "Netmail to "
s_at    .null " at "
s_intl  .byte 1
        .null "INTL "
s_fmpt  .byte 1
        .null "FMPT "
s_topt  .byte 1
        .null "TOPT "
s_msgid .byte 1
        .null "MSGID: "
s_pid   .byte 1
        .text "PID: U64BBS"
        .byte 13, 0
k_on    .null "ON="
k_adr   .null "ADR="
n_prof  .null "PROF"
n_ftn   .null "PROF/FTN"
n_out   .null "PROF/FTN/OUT"
n_cfg   .null "FTN1.CFG"
pname   .text "00000000.PKT", 0

mp      .word 0
cl      .byte 0
hi      .byte 0
fo      .byte 0
sel_n   .byte 0
rn_y    .byte 0
k_rn    .null "RN="

; rn_name: -> A/Y = the name the netmail goes out under (the caller is in ur_rec): the username with spaces when RN=Y is in the file
; of the network chosen and he has one, else his handle
rn_name lda sel_n
        sta n_cfg+3
        lda #<n_prof
        ldy #>n_prof
        jsr dos_dir
        bcs _h
        lda #DA_READ
        ldx #<n_cfg
        ldy #>n_cfg
        jsr dos_open
        bcs _h
        lda #250
        ldx #0
        jsr dos_read
        lda #0
        sta rn_y
        ldx #0
_s      lda uci_resp,x          ; "RN=" and a Y
        cmp #'R'
        bne _n
        lda uci_resp+1,x
        cmp #'N'
        bne _n
        lda uci_resp+2,x
        cmp #'='
        bne _n
        lda uci_resp+3,x
        and #$DF
        cmp #'Y'
        bne _n
        inc rn_y
        bne _e
_n      inx
        cpx uci_resp_len
        bcc _s
_e      jsr dos_close
        lda rn_y
        bne _y
_h      lda #<(ur_rec+UR_NAME)
        ldy #>(ur_rec+UR_NAME)
        rts
_y      ldx cur
        lda n_uidx,x
        sta reu_off+1
        lda #64
        sta reu_off
        lda #<cbuf
        sta reu_c64
        lda #>cbuf
        sta reu_c64+1
        lda #RB_USERS
        sta reu_bank
        lda #36
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        lda cbuf
        beq _h
        ldx #0
_d      lda cbuf,x
        cmp #'.'
        bne _k
        lda #' '
        sta cbuf,x
_k      inx
        cpx #35
        bcc _d
        lda #0
        sta cbuf+35
        lda #<cbuf
        ldy #>cbuf
        rts
px      .byte 0
nd      .byte 0
nz      .byte 0
ax      .byte 0
wy      .byte 0
q0      .byte 0
q1      .byte 0
nv      .word 0
wl      .word 0
wq      .word 0
wc      .word 0

MS3     = 0
MS_BD   = 0
MS_PTR  = 0
MS_LNK  = 0
MS_ARG  = 0
MS5     = 0
MSG_DEF = SCR_MBD
msg_flush = o_flush
        .include "edvars.asm"
o_flush lda oi
        beq _r
        pha
        lda #<OUT
        sta ZP_SRC
        lda #>OUT
        sta ZP_SRC+1
        ldx cur
        pla
        jsr node_write
        lda #0
        sta oi
_r      rts


oi      .byte 0
; the state page of the editor in the REU (as MAIL.OVL does)
p_reu   lda cur
        asl a
        asl a
        asl a
        asl a
        asl a
        sta reu_off+1
        lda #0
        sta reu_off
        lda #ED_BANK
        sta reu_bank
        lda #<ED_ST
        sta reu_c64
        lda #>ED_ST
        sta reu_c64+1
        lda #0
        sta reu_len
        lda #1
        sta reu_len+1
        rts
p_stin  jsr p_reu
        lda #RC_FETCH
        jmp reu_do
p_stout jsr p_reu
        lda #RC_STASH
        jmp reu_do
p_flush jsr o_flush
        clc
        rts
        .include "msg.inc"
        .include "msgmac.inc"
m_notin #named "BDNOTIN"
m_subjp #named "BDSUBJ"
m_canc  #named "BDCANC"
m_adr   #named "NMADR"
m_bad   #named "NMBAD"
m_nam   #named "NMNAM"
m_send  #named "NMSEND"
m_nonet #named "NMNON"
m_fail  #named "NMFAIL"
m_ok    #named "NMOK"
