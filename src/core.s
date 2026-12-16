; =============================================================================
; Shared NROM kit: reset, NMI with a VRAM update queue, joypads, RNG, sprites,
; screen loading, multiply, and a small music + sound-effect engine.
;
; The game provides:
;   game_init   called once after reset (rendering off, NMI on)
;   game_frame  called once per frame from the main loop
;   HEADER_MIRROR  .define'd before including: 0 = horizontal, 1 = vertical
; and gen/sound.inc (note_lo/note_hi, song_*, sfx_* tables, see tools/nesgfx.py)
; =============================================================================

.segment "HEADER"
    .byte "NES", $1A
    .byte 2                 ; 2 x 16KB PRG
    .byte 1                 ; 1 x 8KB CHR
    .byte HEADER_MIRROR     ; mapper 0
    .byte $00
    .res 8, 0

.segment "ZEROPAGE"
tmp0:       .res 1
tmp1:       .res 1
tmp2:       .res 1
tmp3:       .res 1
tmp4:       .res 1
tmp5:       .res 1
tmp6:       .res 1
tmp7:       .res 1
ptr0:       .res 2
ptr1:       .res 2
frame:      .res 1          ; increments every NMI
nmi_ready:  .res 1
pad:        .res 2          ; buttons held (player 1, 2)
pad_new:    .res 2          ; pressed this frame
pad_old:    .res 2
rng:        .res 2
oam_i:      .res 1          ; next free OAM byte
ppu_ctrl:   .res 1
ppu_mask:   .res 1
scroll_x:   .res 1
scroll_y:   .res 1
scroll_nt:  .res 1          ; nametable select bits for PPUCTRL (0-3)
pal_dirty:  .res 1
vb_len:     .res 1          ; bytes used in vbuf
spr_x:      .res 1
spr_y:      .res 1
spr_t:      .res 1
spr_a:      .res 1
mul_lo:     .res 1
mul_hi:     .res 1
; sound
mus_ptr:    .res 4          ; melody, bass
mus_loop:   .res 4
mus_timer:  .res 2
mus_inst:   .res 2          ; pulse 2 volume byte, triangle linear byte
sfx_ptr:    .res 4          ; pulse 1, noise
sfx_timer:  .res 2
mus_pause:  .res 1

.segment "LOWBSS"
vbuf:       .res 128        ; $0100: [addr hi, addr lo, len|VB_VERT, data...]..., 0
palette:    .res 32

VBUF_MAX = 120

.segment "CODE"

; =============================================================================
reset:
    sei
    cld
    ldx #$40
    stx APUFRAME
    ldx #$FF
    txs
    inx
    stx PPUCTRL
    stx PPUMASK
    stx DMCFREQ
    bit PPUSTATUS
@vb1:
    bit PPUSTATUS
    bpl @vb1
    txa
@clr:
    sta $0000,x
    sta $0100,x
    sta $0300,x
    sta $0400,x
    sta $0500,x
    sta $0600,x
    sta $0700,x
    inx
    bne @clr
    jsr oam_clear
@vb2:
    bit PPUSTATUS
    bpl @vb2

    lda #$0F
    sta APUSTATUS
    lda #$30
    sta SQ1_VOL
    sta SQ2_VOL
    sta NOISE_VOL
    lda #$80
    sta TRI_LIN
    lda #$08
    sta SQ1_SWEEP
    sta SQ2_SWEEP
    lda #$A7
    sta rng
    lda #$1D
    sta rng+1
    lda #CTRL_NMI | CTRL_SPR1000
    sta ppu_ctrl
    sta PPUCTRL
    jsr game_init
main_loop:
    jsr read_joy
    jsr game_frame
    jsr wait_frame
    jmp main_loop

; wait_frame: hand this frame's shadows (OAM, vbuf, palette, scroll) to the NMI
wait_frame:
    ldx vb_len
    lda #0
    sta vbuf,x              ; terminate the queue
    lda #1
    sta nmi_ready
@w: lda nmi_ready
    bne @w
    lda #0
    sta vb_len
    rts

; =============================================================================
nmi:
    pha
    txa
    pha
    tya
    pha
    lda nmi_ready
    bne :+
    jmp nmi_sound
:   lda #0
    sta OAMADDR
    lda #>OAM
    sta OAMDMA
    bit PPUSTATUS
    ; ---- vram queue
    ldx #0
@next:
    lda vbuf,x
    beq @qdone
    sta PPUADDR
    lda vbuf+1,x
    sta PPUADDR
    lda vbuf+2,x
    bpl @h
    and #$7F
    tay
    lda ppu_ctrl
    ora #CTRL_INC32
    sta PPUCTRL
    jmp @copy
@h: tay
    lda ppu_ctrl
    sta PPUCTRL
@copy:
    inx
    inx
    inx
@cl:
    lda vbuf,x
    sta PPUDATA
    inx
    dey
    bne @cl
    jmp @next
@qdone:
    ; ---- palette
    lda pal_dirty
    beq @nopal
    lda #0
    sta pal_dirty
    lda ppu_ctrl
    sta PPUCTRL
    lda #$3F
    sta PPUADDR
    lda #$00
    sta PPUADDR
    ldx #0
@pl:
    lda palette,x
    sta PPUDATA
    inx
    cpx #32
    bne @pl
    lda #$3F                ; move the PPU address off the palette
    sta PPUADDR
    lda #0
    sta PPUADDR
    sta PPUADDR
    sta PPUADDR
@nopal:
    lda ppu_ctrl
    ora scroll_nt
    sta PPUCTRL
    lda scroll_x
    sta PPUSCROLL
    lda scroll_y
    sta PPUSCROLL
    lda ppu_mask
    sta PPUMASK
nmi_ppu_end:
    lda #0
    sta nmi_ready
nmi_sound:
    inc frame
    jsr sound_update
    pla
    tay
    pla
    tax
    pla
irq:
    rti

; =============================================================================
; read_joy: pad / pad_new for both controllers (read twice to dodge DPCM glitch
; is unnecessary: no DPCM here)
read_joy:
    lda pad
    sta pad_old
    lda pad+1
    sta pad_old+1
    lda #1
    sta JOY1
    sta pad+1               ; ring counter: done when the 1 falls out
    lsr a
    sta JOY1
@l: lda JOY1
    and #3
    cmp #1
    rol pad
    lda JOY2
    and #3
    cmp #1
    rol pad+1
    bcc @l
    ldx #1
@n: lda pad_old,x
    eor #$FF
    and pad,x
    sta pad_new,x
    dex
    bpl @n
    rts

; rand: A = next random byte (16-bit Galois LFSR, 8 steps). Keeps X, Y.
rand:
    tya
    pha
    ldy #8
    lda rng
@l: asl a
    rol rng+1
    bcc :+
    eor #$39
:   dey
    bne @l
    sta rng
    pla
    tay
    lda rng
    rts

; mul8: A * Y -> mul_hi:mul_lo (unsigned). Keeps X.
mul8:
    sta tmp7
    sty mul_lo
    lda #0
    ldy #8
    lsr mul_lo
@l: bcc :+
    clc
    adc tmp7
:   ror a
    ror mul_lo
    dey
    bne @l
    sta mul_hi
    rts

; =============================================================================
; sprites
oam_clear:
    lda #$FF
    ldx #0
@l: sta OAM,x
    inx
    inx
    inx
    inx
    bne @l
    stx oam_i
    rts

; oam_finish: hide everything from oam_i on
oam_finish:
    ldx oam_i
    beq @d                  ; (full, or wrapped)
    lda #$FF
@l: sta OAM,x
    inx
    inx
    inx
    inx
    bne @l
@d: rts

; spr: one 8x8 sprite at spr_x, spr_y (screen Y), tile spr_t, attr spr_a.
; Keeps Y. Drops the sprite when OAM is full.
spr:
    ldx oam_i
    cpx #$FC
    beq @full
    lda spr_y
    sec
    sbc #1                  ; sprites appear one line lower than their Y
    sta OAM,x
    lda spr_t
    sta OAM+1,x
    lda spr_a
    sta OAM+2,x
    lda spr_x
    sta OAM+3,x
    txa
    clc
    adc #4
    sta oam_i
@full:
    rts

; meta16: 16x16 sprite from tiles t (TL), t+1 (TR), t+2 (BL), t+3 (BR).
; Honours horizontal ($40) and vertical ($80) flip in spr_a. Keeps Y.
meta16:
    lda spr_t
    sta tmp6
    ; columns: swap with hflip
    lda #0
    sta tmp5                ; tile offset of the left column
    bit spr_a
    bvc :+
    lda #1
    sta tmp5
:   lda #0
    sta tmp4                ; tile offset of the top row
    bit spr_a
    bpl :+
    lda #2
    sta tmp4
:   ; TL
    lda tmp6
    clc
    adc tmp5
    adc tmp4
    sta spr_t
    jsr spr
    ; TR
    lda spr_x
    clc
    adc #8
    sta spr_x
    lda tmp5
    eor #1
    clc
    adc tmp6
    adc tmp4
    sta spr_t
    jsr spr
    ; BR
    lda spr_y
    clc
    adc #8
    sta spr_y
    lda tmp4
    eor #2
    clc
    adc tmp6
    sta spr_t
    lda tmp5
    eor #1
    clc
    adc spr_t
    sta spr_t
    jsr spr
    ; BL
    lda spr_x
    sec
    sbc #8
    sta spr_x
    lda tmp4
    eor #2
    clc
    adc tmp6
    adc tmp5
    sta spr_t
    jsr spr
    lda spr_y
    sec
    sbc #8
    sta spr_y
    lda tmp6
    sta spr_t
    rts

; =============================================================================
; screen loading (call with rendering off)

; ppu_off: wait for the next NMI, then turn rendering off
ppu_off:
    lda #0
    sta ppu_mask
    jsr wait_frame
    lda #0
    sta PPUMASK
    rts

; ppu_on: rendering on from the next frame
ppu_on:
    lda #MASK_ON
    sta ppu_mask
    lda #1
    sta pal_dirty
    jmp wait_frame

; vram_addr: set PPU address to A (hi), X (lo)
vram_addr:
    bit PPUSTATUS
    sta PPUADDR
    stx PPUADDR
    rts

; clear_nt: fill nametable A (hi byte: $20/$24/$28/$2C) with tile X, attributes 0
clear_nt:
    stx tmp0
    sta tmp1
    ldx #0
    jsr vram_addr
    lda tmp0
    ldx #0
    ldy #4
@l: sta PPUDATA
    dex
    bne @l
    dey
    bne @l
    lda tmp1
    ; fall through
; clear_attr: zero the attribute table of nametable A
clear_attr:
    clc
    adc #3
    ldx #$C0
    jsr vram_addr
    lda #0
    ldx #64
@l: sta PPUDATA
    dex
    bne @l
    rts

; unrle: decompress ptr0 to the PPU at the current address.
;   c < $80: c+1 literal bytes follow      $80 <= c < $FF: next byte (c - $7E) times
;   $FF: end
unrle:
    ldy #0
@next:
    lda (ptr0),y
    jsr @inc
    cmp #$FF
    beq @done
    cmp #$80
    bcs @run
    tax
    inx
@lit:
    lda (ptr0),y
    sta PPUDATA
    jsr @inc
    dex
    bne @lit
    beq @next
@run:
    sec
    sbc #$7E
    tax
    lda (ptr0),y
    jsr @inc
@rl:
    sta PPUDATA
    dex
    bne @rl
    beq @next
@done:
    rts
@inc:
    inc ptr0
    bne :+
    inc ptr0+1
:   rts

; print_now: zero-terminated string at ptr0 straight to the PPU (rendering off)
; at address A (hi), X (lo)
print_now:
    jsr vram_addr
    ldy #0
@l: lda (ptr0),y
    beq @d
    sta PPUDATA
    iny
    bne @l
@d: rts

; load_palette: copy 32 bytes from ptr0 to the palette shadow
load_palette:
    ldy #31
@l: lda (ptr0),y
    sta palette,y
    dey
    bpl @l
    lda #1
    sta pal_dirty
    rts

; =============================================================================
; vram queue (during rendering)

; vb_start: begin an entry of A bytes at PPU address tmp1 (hi), tmp0 (lo).
; Returns X = where to write the data, carry set if there was no room.
; Set the length to A|VB_VERT for a vertical run.
vb_start:
    sta tmp2
    and #$7F
    clc
    adc #3
    adc vb_len
    cmp #VBUF_MAX
    bcc :+
    rts                     ; carry set: full
:   ldx vb_len
    sta vb_len
    lda tmp1
    sta vbuf,x
    lda tmp0
    sta vbuf+1,x
    lda tmp2
    sta vbuf+2,x
    inx
    inx
    inx
    clc
    rts

; vb_tile: queue one tile A at tmp1:tmp0. Carry set if full.
vb_tile:
    pha
    lda #1
    jsr vb_start
    pla
    bcs :+
    sta vbuf,x
:   rts

; vb_text: queue zero-terminated string at ptr0 to tmp1:tmp0
vb_text:
    ldy #0
@len:
    lda (ptr0),y
    beq :+
    iny
    bne @len
:   tya
    beq @d
    jsr vb_start
    bcs @d
    ldy #0
@l: lda (ptr0),y
    beq @d
    sta vbuf,x
    inx
    iny
    bne @l
@d: rts

; nt_addr: tmp1:tmp0 = $2000 + row A * 32 + column Y (keeps A? no)
nt_addr:
    sta tmp0
    lda #0
    sta tmp1
    lda tmp0
    asl a
    asl a
    asl a
    rol tmp1
    asl a
    rol tmp1
    asl a
    rol tmp1
    sta tmp0
    tya
    ora tmp0
    sta tmp0
    lda tmp1
    ora #$20
    sta tmp1
    rts

; =============================================================================
; sound
;   pulse 2 + triangle: music        pulse 1, noise: sound effects

; play_song: A = song number (see gen/sound.inc)
play_song:
    tax
    lda #0
    sta mus_ptr+1           ; off while the pointers are half written
    sta mus_ptr+3
    lda song_inst0,x
    sta mus_inst
    lda song_inst1,x
    sta mus_inst+1
    lda song_mel_lo,x
    sta mus_loop
    sta mus_ptr
    lda song_bass_lo,x
    sta mus_loop+2
    sta mus_ptr+2
    lda #1
    sta mus_timer
    sta mus_timer+1
    lda song_bass_hi,x
    sta mus_loop+3
    sta mus_ptr+3
    lda song_mel_hi,x
    sta mus_loop+1
    sta mus_ptr+1
    rts

stop_song:
    lda #0
    sta mus_ptr+1
    sta mus_ptr+3
    lda #$30
    sta SQ2_VOL
    lda #$80
    sta TRI_LIN
    sta TRI_HI
    rts

; play_sfx: A = sound effect number. Keeps X, Y.
play_sfx:
    stx tmp7
    tax
    lda sfx_chan,x
    bne @noise
    lda #0
    sta sfx_ptr+1
    lda sfx_lo,x
    sta sfx_ptr
    lda #1
    sta sfx_timer
    lda sfx_hi,x
    sta sfx_ptr+1
    ldx tmp7
    rts
@noise:
    lda #0
    sta sfx_ptr+3
    lda sfx_lo,x
    sta sfx_ptr+2
    lda #1
    sta sfx_timer+1
    lda sfx_hi,x
    sta sfx_ptr+3
    ldx tmp7
    rts

; sound_update: from the NMI, once per frame
sound_update:
    lda mus_pause
    bne @sfx
    ; ---- melody (pulse 2)
    lda mus_ptr+1
    beq @bass
    dec mus_timer
    bne @bass
    ldx #0
    jsr mus_fetch
    bcs @bass
    tax
    beq @mrest
    lda mus_inst
    sta SQ2_VOL
    lda note_lo,x
    sta SQ2_LO
    lda note_hi,x
    ora #$08
    sta SQ2_HI
    jmp @bass
@mrest:
    lda #$30
    sta SQ2_VOL
@bass:
    lda mus_ptr+3
    beq @sfx
    dec mus_timer+1
    bne @sfx
    ldx #2
    jsr mus_fetch
    bcs @sfx
    tax
    beq @brest
    lda mus_inst+1
    sta TRI_LIN
    lda note_lo,x
    sta TRI_LO
    lda note_hi,x
    ora #$08
    sta TRI_HI
    jmp @sfx
@brest:
    lda #$80
    sta TRI_LIN
    sta TRI_HI
@sfx:
    ldx #0
    jsr sfx_step
    ldx #2
    ; fall through
; sfx_step: X = 0 (pulse 1) or 2 (noise). Steps: [frames, reg0, reg2, reg3]..., 0
sfx_step:
    lda sfx_ptr+1,x
    beq @d
    txa
    lsr a
    tay
    lda sfx_timer,y
    sec
    sbc #1
    sta sfx_timer,y
    bne @d
    lda (sfx_ptr,x)
    beq @end
    sta sfx_timer,y
    jsr @adv
    lda (sfx_ptr,x)
    cpx #0
    bne :+
    sta SQ1_VOL
    beq :++
:   sta NOISE_VOL
:   jsr @adv
    lda (sfx_ptr,x)
    cpx #0
    bne :+
    sta SQ1_LO
    beq :++
:   sta NOISE_LO
:   jsr @adv
    lda (sfx_ptr,x)
    cpx #0
    bne :+
    sta SQ1_HI
    beq :++
:   sta NOISE_HI
:   jmp @adv
@d: rts
@end:
    lda #0
    sta sfx_ptr+1,x
    lda #$30
    cpx #0
    bne :+
    sta SQ1_VOL
    rts
:   sta NOISE_VOL
    rts
@adv:
    inc sfx_ptr,x
    bne :+
    inc sfx_ptr+1,x
:   rts

; mus_fetch: X = 0 melody / 2 bass. A = note (carry clear), timer set.
; Carry set when the channel stopped.
mus_fetch:
    lda (mus_ptr,x)
    cmp #$FF
    bne @nl
    lda mus_loop,x          ; loop back to the start
    sta mus_ptr,x
    lda mus_loop+1,x
    sta mus_ptr+1,x
    lda (mus_ptr,x)
@nl:
    cmp #$FE
    bne @go
    lda #0
    sta mus_ptr+1,x
    lda #$30
    sta SQ2_VOL
    sec
    rts
@go:
    pha
    jsr @adv
    lda (mus_ptr,x)
    pha
    jsr @adv
    txa
    lsr a
    tay
    pla
    sta mus_timer,y
    pla
    clc
    rts
@adv:
    inc mus_ptr,x
    bne :+
    inc mus_ptr+1,x
:   rts

.segment "VECTORS"
    .word nmi, reset, irq
