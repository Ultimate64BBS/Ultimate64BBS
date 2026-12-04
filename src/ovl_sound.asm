; ovl_sound.asm - the paging sound: one frame of the tune for every call (pg_tick in board.asm calls it once a jiffy)
;
; The tune is LOCAL/DATA/STORE/PAGE.SEQ (made from a .SID by scripts/sid2seq.py), read into REU bank 10 at start-up by
; INIT.OVL (sd_load; without the file a short bell is made there). A frame: N, then N pairs (SID register, value);
; $FF ends the tune, it starts again. sd_ptr (core) is where the next frame is.

        .enc "none"
OVL_BASE = $E000
SD_BANK  = 10

        * = OVL_BASE
        .text "OV"
        .word BUILD
        jmp sd_entry

sd_entry
        lda sd_ptr              ; the frame (51 bytes at most) from the REU
        sta reu_off
        lda sd_ptr+1
        cmp #$FF
        beq _done               ; (played twice: silent until the next page)
        and #$7F                ; (bit 7 = the second time through)
        sta reu_off+1
        lda #SD_BANK
        sta reu_bank
        lda #<sd_buf
        sta reu_c64
        lda #>sd_buf
        sta reu_c64+1
        lda #51
        sta reu_len
        lda #0
        sta reu_len+1
        lda #RC_FETCH
        jsr reu_do
        lda sd_buf
        cmp #$FF
        beq _end
        cmp #26
        bcs _end                ; (not a frame: from the start again)
        sta sd_n
        ldy #1
_w      lda sd_n
        beq _adv
        dec sd_n
        ldx sd_buf,y            ; the register
        lda sd_buf+1,y          ; and its value
        sta $D400,x
        iny
        iny
        bne _w
_adv    tya                     ; the next frame follows this one
        clc
        adc sd_ptr
        sta sd_ptr
        bcc _d
        inc sd_ptr+1
_d      clc
        rts
_end    lda #0
        sta sd_ptr
        lda sd_ptr+1
        bmi _stop
        lda #$80                ; the tune starts again, once
        sta sd_ptr+1
        clc
        rts
_stop   lda #0                  ; the second time ends it: about 12 seconds in all
        sta $D418
        lda #$FF
        sta sd_ptr+1
_done   clc
        rts
sd_n    .byte 0
sd_buf  .fill 52, 0
