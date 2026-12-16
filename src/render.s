; =============================================================================
; Background room renderer, live metatile VRAM queue, HUD updates,
; and all Sprite rendering (Platty, Enemies, Sonar, Bosses, FX)
; =============================================================================
.segment "CODE"

; -----------------------------------------------------------------------------
; draw_room_full: draw entire HUD + 16x12 metatile room + bottom bar + attrs
; Call with rendering OFF!
; -----------------------------------------------------------------------------
draw_room_full:
    lda #$20
    ldx #$20
    jsr clear_nt

    ; ---- Top HUD Static Frame (rows 0..3) ----
    ; Row 1: "HP:      ST:     CH "
    lda #<str_hud1
    sta ptr0
    lda #>str_hud1
    sta ptr0+1
    lda #$20
    ldx #$21
    jsr print_now

    ; Stage code at row 1 col 27 ($203B)
    ldx room
    lda room_code_lo,x
    sta ptr0
    lda room_code_hi,x
    sta ptr0+1
    lda #$20
    ldx #$3B
    jsr print_now

    ; Row 2: "O2:      YAB:0  ALRT:00"
    lda #<str_hud2
    sta ptr0
    lda #>str_hud2
    sta ptr0+1
    lda #$20
    ldx #$41
    jsr print_now

    ; Row 3: Steel divider bar ($2060..$207F)
    lda #$20
    ldx #$60
    jsr vram_addr
    lda #$03
    ldx #32
@div:
    sta PPUDATA
    dex
    bne @div

    ; ---- Playfield 16x12 Metatiles (nametable rows 4..27 -> $2080..$237F) ----
    lda #$20
    ldx #$80
    jsr vram_addr

    lda #0
    sta tmp3                    ; metatile row 0..11
@row_lp:
    lda tmp3
    asl a
    asl a
    asl a
    asl a
    sta tmp4                    ; row_base = row * 16

    ; Top 8px half of the 16 metatiles in this row
    ldx #0
@top_lp:
    lda tmp4
    ora @col_tbl,x
    tay
    lda room_map,y
    tay
    lda meta_tile,y
    sta PPUDATA
    clc
    adc #1
    sta PPUDATA
    inx
    cpx #16
    bne @top_lp

    ; Bottom 8px half of the 16 metatiles in this row
    ldx #0
@bot_lp:
    lda tmp4
    ora @col_tbl,x
    tay
    lda room_map,y
    tay
    lda meta_tile,y
    clc
    adc #2
    sta PPUDATA
    clc
    adc #1
    sta PPUDATA
    inx
    cpx #16
    bne @bot_lp

    inc tmp3
    lda tmp3
    cmp #12
    bne @row_lp

    ; ---- Bottom Tactical Bar (row 28 = $2380) ----
    ldx room
    lda room_name_lo,x
    sta ptr0
    lda room_name_hi,x
    sta ptr0+1
    lda #$23
    ldx #$81
    jsr print_now

    lda #<str_sel_codec
    sta ptr0
    lda #>str_sel_codec
    sta ptr0+1
    lda #$23
    ldx #$96
    jsr print_now

    ; ---- Attribute Table ($23C0..$23FF) ----
    ; ay = 0 (rows 0..3): all 0 (HUD uses palette 0)
    lda #$23
    ldx #$C0
    jsr vram_addr
    lda #0
    ldx #8
@a0:
    sta PPUDATA
    dex
    bne @a0

    ; ay = 1..6 (playfield metatile rows 0..11)
    lda #0
    sta tmp3                    ; metatile pair row (0, 2, 4, 6, 8, 10)
@ay_lp:
    lda #0
    sta tmp4                    ; ax = 0..7 (metatile col pair 0, 2..14)
@ax_lp:
    jsr compute_attr_byte       ; uses tmp3 (m_row), tmp4 (ax) -> A
    sta PPUDATA
    inc tmp4
    lda tmp4
    cmp #8
    bne @ax_lp
    inc tmp3
    inc tmp3
    lda tmp3
    cmp #12
    bne @ay_lp

    ; ay = 7 (rows 28..29): all 0 (bottom bar)
    lda #0
    ldx #8
@a7:
    sta PPUDATA
    dex
    bne @a7
    rts

@col_tbl:
    .byte 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15

; -----------------------------------------------------------------------------
; compute_attr_byte: tmp3 = top metatile row (0,2..10), tmp4 = ax (0..7)
; Returns A = NES attribute byte for the 2x2 metatile block
; -----------------------------------------------------------------------------
compute_attr_byte:
    lda tmp3
    asl a
    asl a
    asl a
    asl a
    sta tmp0
    lda tmp4
    asl a
    ora tmp0
    sta tmp5                    ; base cell index (TL)

    ; TL (bits 0-1)
    ldy tmp5
    lda room_map,y
    tay
    lda meta_pal,y
    sta tmp1

    ; TR (bits 2-3)
    ldy tmp5
    iny
    lda room_map,y
    tay
    lda meta_pal,y
    asl a
    asl a
    ora tmp1
    sta tmp1

    ; BL (bits 4-5)
    lda tmp5
    clc
    adc #16
    tay
    lda room_map,y
    tay
    lda meta_pal,y
    asl a
    asl a
    asl a
    asl a
    ora tmp1
    sta tmp1

    ; BR (bits 6-7)
    lda tmp5
    clc
    adc #17
    tay
    lda room_map,y
    tay
    lda meta_pal,y
    asl a
    asl a
    asl a
    asl a
    asl a
    asl a
    ora tmp1
    rts

; -----------------------------------------------------------------------------
; queue_metatile_y: queue live VRAM update for cell Y (0..191) during ST_PLAY
; -----------------------------------------------------------------------------
queue_metatile_y:
    sty tile_idx
    ; Compute nt row = 4 + (Y >> 4) * 2, nt col = (Y & 15) * 2
    tya
    lsr a
    lsr a
    lsr a
    lsr a
    sta tmp3                    ; m_row (0..11)
    asl a
    clc
    adc #4
    sta tmp5                    ; nt_row

    tya
    and #$0F
    sta tmp4                    ; m_col (0..15)
    asl a
    tay                         ; nt_col

    ; Top 2 tiles
    lda tmp5
    jsr nt_addr                 ; tmp1:tmp0
    lda #2
    jsr vb_start
    bcs @done
    ldy tile_idx
    lda room_map,y
    tay
    lda meta_tile,y
    sta vbuf,x
    clc
    adc #1
    sta vbuf+1,x

    ; Bottom 2 tiles
    lda tmp5
    clc
    adc #1
    ldy tmp4
    pha
    tya
    asl a
    tay
    pla
    jsr nt_addr
    lda #2
    jsr vb_start
    bcs @done
    ldy tile_idx
    lda room_map,y
    tay
    lda meta_tile,y
    clc
    adc #2
    sta vbuf,x
    clc
    adc #1
    sta vbuf+1,x

    ; Attribute byte update: compute attr byte FIRST (compute_attr_byte uses tmp0/tmp1!)
    lda tmp3
    and #$FE                    ; even m_row
    sta tmp3
    lda tmp4
    lsr a
    sta tmp4                    ; ax (0..7)
    jsr compute_attr_byte
    pha                         ; save new attribute byte!

    lda tmp3
    lsr a
    clc
    adc #1
    asl a
    asl a
    asl a
    ora tmp4
    clc
    adc #$C0
    sta tmp0
    lda #$23
    sta tmp1
    pla
    jsr vb_tile
@done:
    rts

; -----------------------------------------------------------------------------
; update_hud_vbuf: lightweight live HUD refresh (only when hud_dirty != 0)
; -----------------------------------------------------------------------------
update_hud_vbuf:
    lda hud_dirty
    bne :+
    rts
:   lda #0
    sta hud_dirty

    ; 1. HP hearts (5 tiles at $2024)
    lda #$20
    sta tmp1
    lda #$24
    sta tmp0
    lda #5
    jsr vb_start
    bcc :+
    rts
:   ldy #0
@hp_lp:
    cpy p_hp
    bcc @hp_f
    lda #$0E                    ; empty heart
    bne @hp_w
@hp_f:
    lda #$0D                    ; full heart
@hp_w:
    sta vbuf,x
    inx
    iny
    cpy #5
    bne @hp_lp

    ; 2. Status label (4 chars at $202D, right after "ST:")
    lda #$20
    sta tmp1
    lda #$2D
    sta tmp0
    lda #4
    jsr vb_start
    bcc :+
    rts
:   ; Priority: ALERT > CAUT > Boss VENT > Stance!
    lda alert_lvl
    cmp #2
    beq @st_alrt
    cmp #1
    beq @st_caut
    lda b_vent
    bne @st_vent
    ldy pstance
    lda st_idx_tbl,y
    tay
    jmp @cp_st
@st_alrt:
    ldy #20                     ; "ALRT"
    bne @cp_st
@st_caut:
    ldy #24                     ; "CAUT"
    bne @cp_st
@st_vent:
    ldy #28                     ; "VENT"
@cp_st:
    lda st_str,y
    sta vbuf,x
    lda st_str+1,y
    sta vbuf+1,x
    lda st_str+2,y
    sta vbuf+2,x
    lda st_str+3,y
    sta vbuf+3,x

    ; 3. O2 bar (5 tiles at $2044): each pip = 12 O2
    lda #$20
    sta tmp1
    lda #$44
    sta tmp0
    lda #5
    jsr vb_start
    bcc :+
    rts
:   lda po2
    ldy #0
@o2_lp:
    cmp #12
    bcc @o2_e
    sec
    sbc #12
    pha
    lda #$01                    ; solid pip
    sta vbuf,x
    pla
    jmp @o2_n
@o2_e:
    pha
    lda #$02                    ; empty pip
    sta vbuf,x
    pla
@o2_n:
    inx
    iny
    cpy #5
    bne @o2_lp

    ; 4. Yabby count (1 char at $204E) + Key/Boss indicator (at $2051..$2054) + Alerts ($205A..$205B)
    lda #$20
    sta tmp1
    lda #$4E
    sta tmp0
    lda #1
    jsr vb_start
    bcc :+
    rts
:   lda pyabby
    clc
    adc #$30
    sta vbuf,x

    ; Keycard / Boss HP / Engines at $2051 (4 chars)
    lda #$20
    sta tmp1
    lda #$51
    sta tmp0
    lda #4
    jsr vb_start
    bcs @done
    lda b_type
    beq @show_key
    lda #'B'
    sta vbuf,x
    lda #':'
    sta vbuf+1,x
    lda b_hp
    clc
    adc #$30
    sta vbuf+2,x
    lda b_conduits
    beq :+
    lda #'S'                    ; Shielded!
    bne @kb_done
:   lda #'!'
@kb_done:
    sta vbuf+3,x
    jmp @show_alrt

@show_key:
    lda pkey
    beq @nokey
    lda #$12                    ; Key icon
    sta vbuf,x
    lda #'O'
    sta vbuf+1,x
    lda #'K'
    sta vbuf+2,x
    lda #' '
    sta vbuf+3,x
    jmp @show_alrt
@nokey:
    lda #' '
    sta vbuf,x
    sta vbuf+1,x
    sta vbuf+2,x
    sta vbuf+3,x

@show_alrt:
    lda #$20
    sta tmp1
    lda #$5B
    sta tmp0
    lda #2
    jsr vb_start
    bcs @done
    lda stat_alerts
    ldy #0
@al_t:
    cmp #10
    bcc @al_w
    sec
    sbc #10
    iny
    bne @al_t
@al_w:
    pha
    tya
    clc
    adc #$30
    sta vbuf,x
    pla
    clc
    adc #$30
    sta vbuf+1,x
@done:
    rts

; =============================================================================
; SPRITE RENDERING (draw_sprites)
; =============================================================================
draw_sprites:
    jsr draw_player_sprite
    jsr draw_sonar_and_fx
    jsr draw_boss_sprite
    jsr draw_enemy_sprites
    jsr draw_projectiles
    rts

; -----------------------------------------------------------------------------
; draw_player_sprite: Platty in all 5 stances + invulnerability blink!
; -----------------------------------------------------------------------------
draw_player_sprite:
    ; Blink when invulnerable
    lda pinvul
    and #$04
    beq :+
    rts
:   lda px
    sta spr_x
    lda py
    sta spr_y
    lda #0                      ; palette 0 (Platty!)
    sta spr_a

    lda pstance
    cmp #P_BOX
    beq @box
    cmp #P_CRAWL
    beq @crawl
    cmp #P_SWIM
    beq @swim
    cmp #P_DIVE
    beq @dive

    ; P_STAND: direction + 2-frame walk cycle
    lda panim
    and #$08
    sta tmp0                    ; 0 or 8

    lda pdir
    cmp #DIR_U
    bne @chk_d
    lda tmp0
    beq :+
    lda #SPR_PLATTY_U1
    bne @go
:   lda #SPR_PLATTY_U0
    jmp @go

@chk_d:
    cmp #DIR_D
    bne @chk_lr
    lda tmp0
    beq :+
    lda #SPR_PLATTY_D1
    bne @go
:   lda #SPR_PLATTY_D0
    jmp @go

@chk_lr:
    cmp #DIR_L
    bne :+
    lda #$40                    ; H-flip for LEFT!
    sta spr_a
:   lda tmp0
    beq :+
    lda #SPR_PLATTY_R1
    bne @go
:   lda #SPR_PLATTY_R0
    jmp @go

@box:
    lda pmoving
    beq :+
    lda frame
    and #$08
    beq :+
    lda #SPR_BOX_MOVE
    bne @go
:   lda #SPR_BOX_STILL
    jmp @go

@crawl:
    lda pdir
    cmp #DIR_U
    beq @cv
    cmp #DIR_D
    beq @cv
    cmp #DIR_L
    bne :+
    lda #$40
    sta spr_a
:   lda #SPR_PLATTY_CRAWL_H
    jmp @go
@cv:
    lda pdir
    cmp #DIR_D
    bne :+
    lda #$80                    ; V-flip crawling down
    sta spr_a
:   lda #SPR_PLATTY_CRAWL_V
    jmp @go

@swim:
    lda #SPR_PLATTY_SWIM
    jmp @go

@dive:
    lda #2                      ; cyan/deep blue palette when submerged!
    sta spr_a
    lda #SPR_PLATTY_DIVE

@go:
    sta spr_t
    jsr meta16
    rts

; -----------------------------------------------------------------------------
; draw_sonar_and_fx: Venom Spur slash, Sonar 8-point ring, Charge Spark, Boom
; -----------------------------------------------------------------------------
draw_sonar_and_fx:
    ; Venom Spur slash
    lda spur_timer
    beq @chk_charge
    lda spur_x
    sta spr_x
    lda spur_y
    sta spr_y
    lda #SPR_SPUR
    sta spr_t
    lda #3
    sta spr_a
    jsr spr

@chk_charge:
    ; Cyan charge sparkle while holding B for Electro-Sonar!
    lda b_hold
    cmp #6
    bcc @chk_sonar
    lda b_consumed
    bne @chk_sonar
    lda px
    clc
    adc #4
    sta spr_x
    lda py
    sec
    sbc #6
    sta spr_y
    lda #SPR_SONAR
    sta spr_t
    lda #2
    sta spr_a
    jsr spr

@chk_sonar:
    ; Expanding 4-direction + diagonal Electro-Sonar ring!
    lda sonar_rad
    beq @chk_boom
    lda #SPR_SONAR
    sta spr_t
    lda #2
    sta spr_a

    ; Right (sonar_x + rad, sonar_y)
    lda sonar_x
    clc
    adc sonar_rad
    bcs @s_l
    sta spr_x
    lda sonar_y
    sta spr_y
    jsr spr
@s_l:
    lda sonar_x
    sec
    sbc sonar_rad
    bcc @s_d
    sta spr_x
    lda sonar_y
    sta spr_y
    jsr spr
@s_d:
    lda sonar_y
    clc
    adc sonar_rad
    cmp #224
    bcs @s_u
    sta spr_y
    lda sonar_x
    sta spr_x
    jsr spr
@s_u:
    lda sonar_y
    sec
    sbc sonar_rad
    cmp #PLAY_TOP
    bcc @chk_boom
    sta spr_y
    lda sonar_x
    sta spr_x
    jsr spr

@chk_boom:
    lda boom_timer
    beq @done
    lda boom_x
    sta spr_x
    lda boom_y
    sta spr_y
    lda boom_timer
    and #$04
    beq :+
    lda #SPR_BOOM0
    bne :++
:   lda #SPR_BOOM1
:   sta spr_t
    lda #3
    sta spr_a
    jsr spr
    lda spr_x
    clc
    adc #8
    sta spr_x
    jsr spr
@done:
    rts

; -----------------------------------------------------------------------------
; draw_enemy_sprites: alternate draw order to gracefully share 8-spr/line limit
; -----------------------------------------------------------------------------
draw_enemy_sprites:
    lda frame
    and #$01
    bne @rev
    ldx #0
@f_lp:
    stx ent_idx
    jsr draw_one_enemy
    ldx ent_idx
    inx
    cpx #MAX_ENT
    bne @f_lp
    rts

@rev:
    ldx #MAX_ENT-1
@r_lp:
    stx ent_idx
    jsr draw_one_enemy
    ldx ent_idx
    dex
    bpl @r_lp
    rts

draw_one_enemy:
    lda e_type,x
    bne :+
    rts
:   lda e_x,x
    sta spr_x
    lda e_y,x
    sta spr_y
    lda #1                      ; default palette 1 (Sentry/Crab)
    sta spr_a

    lda e_type,x
    cmp #ENT_GUARD
    beq @d_guard
    cmp #ENT_DRONE
    beq @d_drone
    cmp #ENT_TAXI
    beq @d_taxi
    cmp #ENT_SHARK
    beq @d_shark
    ; Crab
    lda #SPR_CRAB
    jmp @draw_em

@d_taxi:
    lda #0                      ; yellow/brown palette 0
    sta spr_a
    lda e_dir,x
    cmp #DIR_L
    bne :+
    lda #$40
    sta spr_a
:   lda #SPR_TAXI
    jmp @draw_em

@d_shark:
    lda #2                      ; ocean blue/cyan palette 2
    sta spr_a
    lda e_dir,x
    cmp #DIR_L
    bne :+
    lda #$42
    sta spr_a
:   lda #SPR_SHARK
    jmp @draw_em

@d_drone:
    lda #2
    sta spr_a
    lda frame
    and #$04
    beq :+
    lda #SPR_DRONE1
    bne @draw_em
:   lda #SPR_DRONE0
    jmp @draw_em

@d_guard:
    lda e_dir,x
    cmp #DIR_U
    beq @gu
    cmp #DIR_D
    beq @gd
    cmp #DIR_L
    bne :+
    lda #$41                    ; H-flip + pal 1
    sta spr_a
:   lda frame
    and #$08
    beq :+
    lda #SPR_GUARD_R1
    bne @draw_em
:   lda #SPR_GUARD_R0
    jmp @draw_em
@gu:
    lda #SPR_GUARD_U0
    jmp @draw_em
@gd:
    lda frame
    and #$08
    beq :+
    lda #SPR_GUARD_D1
    bne @draw_em
:   lda #SPR_GUARD_D0

@draw_em:
    sta spr_t
    jsr meta16

    ; Overhead status icon (! Alert, ? Caution, Z Stun) & vision dot!
    ldx ent_idx
    lda e_stun,x
    bne @ic_stun
    lda e_state,x
    cmp #AI_ALERT
    beq @ic_alert
    cmp #AI_CAUT
    beq @ic_caut

    ; Vision cone sweep dot for patrolling Guard / Drone!
    lda e_type,x
    cmp #ENT_GUARD
    beq @vdot
    cmp #ENT_DRONE
    beq @vdot
    rts
@vdot:
    lda e_visx,x
    sta spr_x
    lda e_visy,x
    sta spr_y
    lda #SPR_VISION
    sta spr_t
    lda #1
    sta spr_a
    jsr spr
    rts

@ic_stun:
    lda #SPR_STUN
    ldy #2
    bne @ic_put
@ic_alert:
    lda #SPR_BANG
    ldy #1
    bne @ic_put
@ic_caut:
    lda #SPR_QUEST
    ldy #3
@ic_put:
    sta spr_t
    sty spr_a
    lda e_x,x
    clc
    adc #4
    sta spr_x
    lda e_y,x
    sec
    sbc #8
    sta spr_y
    jsr spr
    rts

; -----------------------------------------------------------------------------
; draw_boss_sprite: multi-sprite boss rendering + Claws / Crosshair / Searchlight
; -----------------------------------------------------------------------------
draw_boss_sprite:
    lda b_type
    bne :+
    rts
:   ; Flash when hit or venting!
    lda b_flash
    and #$02
    beq :+
    rts
:   lda #3                      ; boss palette 3 (yellow/green/red)
    ldy b_vent
    beq :+
    lda frame
    and #$04
    beq :+
    lda #2                      ; cyan venting flash!
:   sta tmp7                    ; saved boss palette

    lda b_type
    cmp #BOSS_MECH
    beq @b_mech
    cmp #BOSS_JETSKI
    beq @b_jet
    cmp #BOSS_SNIPER
    beq @b_sniper
    jmp @b_excavator

@b_mech:
    ; Top chassis + lower legs (32x32 feel: 16x16 top + 16x16 legs centered)
    lda b_x
    clc
    adc #8
    sta spr_x
    lda b_y
    sta spr_y
    lda #SPR_MECH_TOP
    sta spr_t
    lda tmp7
    sta spr_a
    jsr meta16
    lda b_y
    clc
    adc #16
    sta spr_y
    lda #SPR_MECH_LEG
    sta spr_t
    jsr meta16
    ; Searchlight sweep marker
    lda b_cx
    sta spr_x
    lda b_cy
    sta spr_y
    lda #SPR_SONAR
    sta spr_t
    lda #3
    sta spr_a
    jsr spr
    rts

@b_jet:
    lda b_x
    clc
    adc #8
    sta spr_x
    lda b_y
    sta spr_y
    lda #SPR_JETSKI
    sta spr_t
    lda tmp7
    sta spr_a
    jsr meta16
    rts

@b_sniper:
    lda b_x
    clc
    adc #8
    sta spr_x
    lda b_y
    sta spr_y
    lda #SPR_KOOKY
    sta spr_t
    lda tmp7
    sta spr_a
    jsr meta16
    ; Red Laser Crosshair when aiming!
    lda b_vent
    bne @s_done
    lda b_cx
    clc
    adc #4
    sta spr_x
    lda b_cy
    clc
    adc #4
    sta spr_y
    lda #SPR_CROSSHAIR
    sta spr_t
    lda #1
    sta spr_a
    jsr spr
@s_done:
    rts

@b_excavator:
    ; Massive Dr. Cane Toad Excavator: Cockpit + Left & Right Treads + Hydraulic Claw!
    lda b_x
    clc
    adc #8
    sta spr_x
    lda b_y
    sta spr_y
    lda #SPR_TOAD_CAB
    sta spr_t
    lda tmp7
    sta spr_a
    jsr meta16

    ; Left tread
    lda b_x
    sta spr_x
    lda b_y
    clc
    adc #14
    sta spr_y
    lda #SPR_TOAD_TREAD
    sta spr_t
    jsr meta16

    ; Right tread
    lda b_x
    clc
    adc #16
    sta spr_x
    lda #SPR_TOAD_TREAD
    sta spr_t
    jsr meta16

    ; Sweeping Hydraulic Claw!
    lda b_cx
    sta spr_x
    lda b_cy
    sta spr_y
    lda #SPR_CLAW
    sta spr_t
    lda #1
    sta spr_a
    jsr meta16
    rts

; -----------------------------------------------------------------------------
; draw_projectiles (preserve loop index in Y because spr clobbers X!)
; -----------------------------------------------------------------------------
draw_projectiles:
    ldy #0
@lp:
    lda pr_on,y
    beq @nxt
    lda pr_x,y
    sta spr_x
    lda pr_y,y
    sta spr_y
    lda pr_type,y
    cmp #2
    beq @mine
    cmp #3
    beq @mortar
    lda #SPR_VISION
    ldx #1
    bne @put
@mine:
    lda #SPR_MINE
    ldx #1
    bne @put
@mortar:
    lda #SPR_MORTAR
    ldx #3
@put:
    sta spr_t
    stx spr_a
    jsr spr                     ; spr preserves Y, clobbers X
@nxt:
    iny
    cpy #MAX_PROJ
    bne @lp
    rts

.segment "RODATA"
str_hud1:      .asciiz "HP:      ST:          STG:"
str_hud2:      .asciiz "O2:      YAB:0       ALRT:00"
str_sel_codec: .asciiz "SEL:CODEC"

st_idx_tbl: .byte 0, 4, 8, 12, 16
st_str:
    .byte "SAFE"                ; 0
    .byte "CRWL"                ; 4
    .byte "BOX "                ; 8
    .byte "SWIM"                ; 12
    .byte "DIVE"                ; 16
    .byte "ALRT"                ; 20
    .byte "CAUT"                ; 24
    .byte "VENT"                ; 28
