; =============================================================================
; Authentic Metal Gear Solid CODEC Wireless Radio Screen (ST_CODEC)
; =============================================================================
.segment "CODE"

enter_codec:
    lda #0
    sta codec_ring
    sta codec_freq
    lda #1
    sta mus_pause
    lda #SFX_CODEC
    jsr play_sfx
    jsr draw_codec_screen
    lda #ST_CODEC
    sta state
    rts

; draw_codec_screen: full redraw of CODEC screen for (chap, codec_freq)
draw_codec_screen:
    jsr ppu_off
    jsr oam_clear

    lda #$20
    ldx #$20
    jsr clear_nt

    ; Top banner
    lda #<str_cd_top
    sta ptr0
    lda #>str_cd_top
    sta ptr0+1
    lda #$20
    ldx #$64
    jsr print_now

    ; Left Portrait Frame (Caller: cols 3..8, rows 6..11)
    lda #6
    ldy #3
    jsr draw_portrait_frame
    lda #7
    ldy #4
    ldx #PORTRAIT_CALLER
    jsr draw_portrait_4x4

    ; Right Portrait Frame (Platty: cols 23..28, rows 6..11)
    lda #6
    ldy #23
    jsr draw_portrait_frame
    lda #7
    ldy #24
    ldx #PORTRAIT_PLATTY
    jsr draw_portrait_4x4

    ; Center PTT & Frequency readout
    lda #<str_cd_ptt
    sta ptr0
    lda #>str_cd_ptt
    sta ptr0+1
    lda #$20
    ldx #$EE
    jsr print_now

    ; Compute message index = chap * 3 + codec_freq
    lda chap
    asl a
    clc
    adc chap
    clc
    adc codec_freq
    sta tmp6                    ; msg_idx (0..11)

    ; Speaker & frequency line (row 13, col 7)
    ldx tmp6
    lda codec_hdr_lo,x
    sta ptr0
    lda codec_hdr_hi,x
    sta ptr0+1
    lda #$21
    ldx #$A7
    jsr print_now

    ; Dialogue Box Border (rows 15..22, cols 2..29)
    lda #$21
    ldx #$E2
    jsr vram_addr
    lda #$04
    sta PPUDATA
    lda #$05
    ldx #26
@bt:
    sta PPUDATA
    dex
    bne @bt
    lda #$06
    sta PPUDATA

    lda #$22
    ldx #$C2
    jsr vram_addr
    lda #$09
    sta PPUDATA
    lda #$0B
    ldx #26
@bb:
    sta PPUDATA
    dex
    bne @bb
    lda #$0A
    sta PPUDATA

    ; 3 Dialogue Lines (rows 17, 19, 21, col 3)
    ldx tmp6
    lda codec_l1_lo,x
    sta ptr0
    lda codec_l1_hi,x
    sta ptr0+1
    lda #$22
    ldx #$23
    jsr print_now

    ldx tmp6
    lda codec_l2_lo,x
    sta ptr0
    lda codec_l2_hi,x
    sta ptr0+1
    lda #$22
    ldx #$63
    jsr print_now

    ldx tmp6
    lda codec_l3_lo,x
    sta ptr0
    lda codec_l3_hi,x
    sta ptr0+1
    lda #$22
    ldx #$A3
    jsr print_now

    ; Footer controls
    lda #<str_cd_foot
    sta ptr0
    lda #>str_cd_foot
    sta ptr0+1
    lda #$23
    ldx #$22
    jsr print_now

    lda #<pal_codec
    sta ptr0
    lda #>pal_codec
    sta ptr0+1
    jsr load_palette
    jsr ppu_on
    rts

; draw_portrait_frame: A = top row, Y = left col (6x6 tile border)
draw_portrait_frame:
    sta tmp3
    sty tmp4
    jsr nt_addr
    lda tmp1
    ldx tmp0
    jsr vram_addr
    lda #$04
    sta PPUDATA
    lda #$05
    sta PPUDATA
    sta PPUDATA
    sta PPUDATA
    sta PPUDATA
    lda #$06
    sta PPUDATA

    ; 4 middle rows
    ldx #0
@mid:
    txa
    pha
    inc tmp3
    lda tmp3
    ldy tmp4
    jsr nt_addr
    lda tmp1
    ldx tmp0
    jsr vram_addr
    lda #$07
    sta PPUDATA
    lda tmp4
    clc
    adc #5
    tay
    lda tmp3
    jsr nt_addr
    lda tmp1
    ldx tmp0
    jsr vram_addr
    lda #$08
    sta PPUDATA
    pla
    tax
    inx
    cpx #4
    bne @mid

    ; Bottom row
    inc tmp3
    lda tmp3
    ldy tmp4
    jsr nt_addr
    lda tmp1
    ldx tmp0
    jsr vram_addr
    lda #$09
    sta PPUDATA
    lda #$0B
    sta PPUDATA
    sta PPUDATA
    sta PPUDATA
    sta PPUDATA
    lda #$0A
    sta PPUDATA
    rts

; draw_portrait_4x4: A = top row, Y = left col, X = starting BG tile ID
draw_portrait_4x4:
    sta tmp3
    sty tmp4
    stx tmp5
    ldx #0
@r:
    txa
    pha
    lda tmp3
    ldy tmp4
    jsr nt_addr
    lda tmp1
    ldx tmp0
    jsr vram_addr
    ldy #4
@c:
    lda tmp5
    sta PPUDATA
    inc tmp5
    dey
    bne @c
    inc tmp3
    pla
    tax
    inx
    cpx #4
    bne @r
    rts

frame_codec:
    ; Animate center signal level sprites! (spr preserves Y, clobbers X)
    ldy #0
@sig:
    tya
    asl a
    asl a
    asl a
    clc
    adc #96
    sta spr_x
    ; Wavy bar height using frame + y
    tya
    asl a
    asl a
    clc
    adc frame
    lsr a
    lsr a
    and #$07
    clc
    adc #72
    sta spr_y
    lda #SPR_VISION
    sta spr_t
    lda #2
    sta spr_a
    jsr spr
    iny
    cpy #8
    bne @sig
    jsr oam_finish

    ; Tune frequency LEFT / RIGHT
    lda pad_new
    and #BTN_RIGHT
    beq @chk_l
    inc codec_freq
    lda codec_freq
    cmp #3
    bcc :+
    lda #0
    sta codec_freq
:   lda #SFX_CODEC
    jsr play_sfx
    jsr draw_codec_screen
    rts

@chk_l:
    lda pad_new
    and #BTN_LEFT
    beq @chk_exit
    lda codec_freq
    bne :+
    lda #2
    bne @stf
:   sec
    sbc #1
@stf:
    sta codec_freq
    lda #SFX_CODEC
    jsr play_sfx
    jsr draw_codec_screen
    rts

@chk_exit:
    lda pad_new
    and #(BTN_SELECT | BTN_B | BTN_START | BTN_A)
    beq @wait
    jmp resume_from_overlay
@wait:
    rts

.segment "RODATA"
str_cd_top:  .asciiz "=== CODEC TRANSCEIVER ==="
str_cd_ptt:  .asciiz "PTT"
str_cd_foot: .asciiz "< > TUNE FREQ   B/SEL:EXIT"
