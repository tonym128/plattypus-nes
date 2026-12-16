; =============================================================================
; Main game state machine, room loader, tile updates, title/intro/dead/victory
; =============================================================================
.segment "CODE"

; -----------------------------------------------------------------------------
; game_init: called once after reset (rendering off, NMI enabled)
; -----------------------------------------------------------------------------
game_init:
    lda #$FF
    sta cur_song
    lda #0
    sta scroll_x
    sta scroll_y
    sta scroll_nt
    jsr enter_title
    rts

; -----------------------------------------------------------------------------
; set_song: play song A only if not already playing (preserves X)
; -----------------------------------------------------------------------------
set_song:
    cmp cur_song
    beq @same
    sta cur_song
    txa
    pha
    lda cur_song
    jsr play_song
    pla
    tax
@same:
    rts

; -----------------------------------------------------------------------------
; game_frame: called once per frame from core.s main_loop
; -----------------------------------------------------------------------------
game_frame:
    lda #0
    sta oam_i

    lda state
    cmp #ST_TITLE
    bne :+
    jmp frame_title
:   cmp #ST_INTRO
    bne :+
    jmp frame_intro
:   cmp #ST_PLAY
    bne :+
    jmp frame_play
:   cmp #ST_CODEC
    bne :+
    jmp frame_codec
:   cmp #ST_PAUSE
    bne :+
    jmp frame_pause
:   cmp #ST_DEAD
    bne :+
    jmp frame_dead
:   jmp frame_victory

; =============================================================================
; TITLE SCREEN
; =============================================================================
enter_title:
    jsr ppu_off
    jsr oam_clear
    lda #ST_TITLE
    sta state
    lda #0
    sta state_timer
    lda #$20
    ldx #$20
    jsr clear_nt
    lda #$20
    ldx #0
    jsr vram_addr
    lda #<title_nt
    sta ptr0
    lda #>title_nt
    sta ptr0+1
    jsr unrle
    lda #<pal_title
    sta ptr0
    lda #>pal_title
    sta ptr0+1
    jsr load_palette
    lda #SONG_TITLE
    jsr set_song
    jsr ppu_on
    rts

frame_title:
    ; Animated Agent Platty patrolling along row 27!
    lda frame
    sta spr_x
    lda #184
    sta spr_y
    lda frame
    and #$08
    beq :+
    lda #SPR_PLATTY_R1
    bne :++
:   lda #SPR_PLATTY_R0
:   sta spr_t
    lda #0
    sta spr_a
    jsr meta16

    ; Chasing sentry behind Platty for fun visual flair
    lda frame
    sec
    sbc #40
    sta spr_x
    lda #184
    sta spr_y
    lda frame
    and #$08
    beq :+
    lda #SPR_GUARD_R1
    bne :++
:   lda #SPR_GUARD_R0
:   sta spr_t
    lda #1
    sta spr_a
    jsr meta16

    jsr oam_finish

    ; Start new campaign on START or A
    lda pad_new
    and #(BTN_START | BTN_A)
    beq @stay
    lda #SFX_CODEC
    jsr play_sfx
    jsr start_new_game
@stay:
    rts

; -----------------------------------------------------------------------------
; start_new_game: initialize fresh campaign at Room 0
; -----------------------------------------------------------------------------
start_new_game:
    lda #0
    sta room
    sta pletter
    sta stat_alerts
    sta stat_ko
    sta stat_dmg
    sta stat_sec_lo
    sta stat_sec_hi
    sta stat_sub
    lda #2
    sta pyabby                  ; start with 2 Yabby Rations!
    lda #MAX_HP
    sta p_hp
    lda #1
    sta codec_ring              ; incoming intro CODEC call indicator!
    jsr enter_intro
    rts

; =============================================================================
; SECTOR INTRO BANNER (ST_INTRO)
; =============================================================================
enter_intro:
    jsr ppu_off
    jsr oam_clear
    lda #ST_INTRO
    sta state
    lda #75                     ; ~1.25 sec (or skip immediately with A/START)
    sta state_timer

    ldx room
    lda room_chap,x
    sta chap

    lda #$20
    ldx #$20
    jsr clear_nt

    ; Draw crisp tactical briefing box
    lda #<str_intro_top
    sta ptr0
    lda #>str_intro_top
    sta ptr0+1
    lda #$21
    ldx #$46
    jsr print_now

    ; Chapter title
    ldx chap
    lda chap_title_lo,x
    sta ptr0
    lda chap_title_hi,x
    sta ptr0+1
    lda #$21
    ldx #$84
    jsr print_now

    ; Stage code + name
    lda #<str_stage_pfx
    sta ptr0
    lda #>str_stage_pfx
    sta ptr0+1
    lda #$21
    ldx #$E7
    jsr print_now

    ldx room
    lda room_code_lo,x
    sta ptr0
    lda room_code_hi,x
    sta ptr0+1
    lda #$21
    ldx #$ED
    jsr print_now

    ldx room
    lda room_name_lo,x
    sta ptr0
    lda room_name_hi,x
    sta ptr0+1
    lda #$22
    ldx #$25
    jsr print_now

    ; Boss warning if boss room
    ldx room
    lda room_boss,x
    beq @noboss
    lda #<str_boss_warn
    sta ptr0
    lda #>str_boss_warn
    sta ptr0+1
    lda #$22
    ldx #$86
    jsr print_now
@noboss:
    lda #<pal_title
    sta ptr0
    lda #>pal_title
    sta ptr0+1
    jsr load_palette
    jsr ppu_on
    rts

frame_intro:
    jsr oam_finish
    lda pad_new
    and #(BTN_START | BTN_A | BTN_B)
    bne @go
    dec state_timer
    bne @wait
@go:
    jsr load_room
@wait:
    rts

; =============================================================================
; ROOM LOADER -> enters ST_PLAY
; =============================================================================
load_room:
    jsr ppu_off
    jsr oam_clear

    ldx room
    lda room_chap,x
    sta chap
    lda room_dark,x
    sta room_is_dark
    lda room_sx,x
    sta px
    lda room_sy,x
    sta py

    ; Copy 192-byte room grid from ROM into room_map
    lda room_map_lo,x
    sta ptr0
    lda room_map_hi,x
    sta ptr0+1
    lda #0
    sta b_conduits
    ldy #0
@cp:
    lda (ptr0),y
    sta room_map,y
    cmp #T_CONDUIT
    bne @nocond
    inc b_conduits
    ; Excavator engines take 2 hits; Mech conduits take 1 hit
    ldx room
    lda room_boss,x
    cmp #BOSS_EXCAVATOR
    beq @hp2
    lda #1
    bne @sthp
@hp2:
    lda #2
@sthp:
    sta conduit_hp,y
    jmp @nxtc
@nocond:
    lda #0
    sta conduit_hp,y
@nxtc:
    iny
    cpy #192
    bne @cp

    ; Reset per-room player & stealth states
    lda #DIR_U
    sta pdir
    lda #P_STAND
    sta pstance
    lda #0
    sta pmoving
    sta pinvul
    sta pkey
    sta a_hold
    sta a_consumed
    sta b_hold
    sta b_consumed
    sta spur_timer
    sta sonar_rad
    sta sonar_cd
    sta dark_lit
    sta laser_jam
    sta alert_lvl
    sta alert_timer
    sta boom_timer
    lda #MAX_O2
    sta po2
    lda #0
    sta po2_sub

    ; Check if spawning on water -> start in P_SWIM
    jsr get_player_center_tile
    cmp #T_WATER
    bne :+
    lda #P_SWIM
    sta pstance
:
    ; Spawn room entities & boss
    jsr spawn_room_entities
    jsr spawn_room_boss

    ; Incoming CODEC indicator on first room of each chapter
    lda room
    cmp #0
    beq @ring
    cmp #3
    beq @ring
    cmp #6
    beq @ring
    cmp #9
    beq @ring
    lda #0
    beq @sring
@ring:
    lda #1
@sring:
    sta codec_ring

    ; Choose room palette (dark mangrove starts dimmed!)
    jsr apply_room_palette

    ; Draw full nametable (HUD + 16x12 room + bottom bar)
    jsr draw_room_full

    ; Music: boss rooms use SONG_ALERT, infiltration rooms use SONG_STEALTH
    lda b_type
    bne @boss_mus
    lda #SONG_STEALTH
    jsr set_song
    jmp @go_play
@boss_mus:
    lda #SONG_ALERT
    jsr set_song
@go_play:
    lda #ST_PLAY
    sta state
    lda #$FF
    sta hud_dirty
    jsr ppu_on
    rts

; -----------------------------------------------------------------------------
; apply_room_palette: loads chapter palette (or pal_dark if dark room & unlit)
; -----------------------------------------------------------------------------
apply_room_palette:
    lda room_is_dark
    beq @bright
    lda dark_lit
    bne @bright
    lda #<pal_dark
    sta ptr0
    lda #>pal_dark
    sta ptr0+1
    jmp load_palette
@bright:
    ldx chap
    lda ch_pal_lo,x
    sta ptr0
    lda ch_pal_hi,x
    sta ptr0+1
    jmp load_palette

; =============================================================================
; LIVE PLAY FRAME (ST_PLAY)
; =============================================================================
frame_play:
    ; 1. Check SELECT -> CODEC, START -> PAUSE
    lda pad_new
    and #BTN_SELECT
    beq :+
    jmp enter_codec
:   lda pad_new
    and #BTN_START
    beq :+
    jmp enter_pause
:
    ; 2. Run timer (seconds)
    inc stat_sub
    lda stat_sub
    cmp #60
    bcc :+
    lda #0
    sta stat_sub
    inc stat_sec_lo
    bne :+
    inc stat_sec_hi
:
    ; 3. Timers: dark_lit, laser_jam, alert_timer, boom_timer
    lda dark_lit
    beq @nodark
    dec dark_lit
    bne @nodark
    ; Dark mangrove returns to murky dark!
    jsr apply_room_palette
@nodark:
    lda laser_jam
    beq :+
    dec laser_jam
:
    lda boom_timer
    beq :+
    dec boom_timer
:
    lda alert_timer
    beq @noalert_dec
    dec alert_timer
    bne @noalert_dec
    ; Alert cooled down -> return to SAFE (unless boss room)
    lda #0
    sta alert_lvl
    lda #$FF
    sta hud_dirty
    lda b_type
    bne @noalert_dec
    lda #SONG_STEALTH
    jsr set_song
@noalert_dec:

    ; 4. Update Player, Sonar, Enemies, Projectiles, Boss
    jsr update_player
    lda state
    cmp #ST_PLAY
    beq :+
    rts                         ; room exited or died!
:
    jsr update_sonar
    jsr update_enemies
    jsr update_boss
    jsr update_projectiles

    ; 5. Check death
    lda p_hp
    bne @alive
    jmp enter_dead
@alive:

    ; 6. Update incremental HUD via vbuf & draw all sprites
    jsr update_hud_vbuf
    jsr draw_sprites
    jsr oam_finish
    rts

; =============================================================================
; ROOM TRANSITION / UNLOCK / TILE CHANGE HELPERS
; =============================================================================

; trigger_alert: escalate to ALERT (2), play classic ! sting & alert music
trigger_alert:
    lda alert_lvl
    cmp #2
    beq @refresh
    lda #2
    sta alert_lvl
    inc stat_alerts
    lda #SFX_ALERT
    jsr play_sfx
    lda #SONG_ALERT
    jsr set_song
    lda #$FF
    sta hud_dirty
@refresh:
    lda #240                    ; 4 seconds alert duration
    sta alert_timer
    rts

; trigger_caution: escalate from SAFE to CAUTION (1)
trigger_caution:
    lda alert_lvl
    bne @done
    lda #1
    sta alert_lvl
    lda #120
    sta alert_timer
    lda #SFX_CAUT
    jsr play_sfx
    lda #$FF
    sta hud_dirty
@done:
    rts

; damage_player: hurt Platty by 1 HP (respecting invuln & yabby auto-save)
damage_player:
    lda pinvul
    bne @inv
    lda #60
    sta pinvul
    inc stat_dmg
    lda #SFX_HURT
    jsr play_sfx
    lda #$FF
    sta hud_dirty
    lda p_hp
    beq @inv
    dec p_hp
    bne @inv
    ; Auto-eat a Yabby Ration if carrying one (classic MGS ration save!)
    lda pyabby
    beq @inv
    dec pyabby
    lda #2
    sta p_hp
    lda #SFX_PICKUP
    jsr play_sfx
@inv:
    rts

; unlock_all_doors: convert all T_DOOR cells in room_map to T_FLOOR + queue redraw
unlock_all_doors:
    lda #SFX_DOOR
    jsr play_sfx
    ldy #0
@lp:
    lda room_map,y
    cmp #T_DOOR
    bne @next
    lda #T_FLOOR
    sta room_map,y
    tya
    pha
    jsr queue_metatile_y
    pla
    tay
@next:
    iny
    cpy #192
    bne @lp
    rts

; advance_room: proceed to next room or victory!
advance_room:
    lda #SFX_DOOR
    jsr play_sfx
    inc room
    lda room
    cmp #NUM_ROOMS
    bcc :+
    jmp enter_victory
:   jmp enter_intro

; get_tile_at: pixel (col_x, col_y) -> A = metatile ID, Y = cell index (0..191)
; Returns T_WALL if out of bounds.
get_tile_at:
    lda col_y
    cmp #PLAY_TOP
    bcc @oob
    sec
    sbc #PLAY_TOP
    cmp #192
    bcs @oob
    and #$F0                    ; row * 16
    sta tmp0
    lda col_x
    lsr a
    lsr a
    lsr a
    lsr a                       ; col (0..15)
    ora tmp0
    tay
    lda room_map,y
    rts
@oob:
    lda #T_WALL
    ldy #0
    rts

; get_player_center_tile: center of Platty (px+8, py+8) -> A = tile, Y = index
get_player_center_tile:
    lda px
    clc
    adc #8
    sta col_x
    lda py
    clc
    adc #8
    sta col_y
    jmp get_tile_at

; =============================================================================
; PAUSE / GEAR MENU (ST_PAUSE)
; =============================================================================
enter_pause:
    jsr ppu_off
    jsr oam_clear
    lda #ST_PAUSE
    sta state
    lda #0
    sta pause_sel
    lda #1
    sta mus_pause

    lda #$20
    ldx #$20
    jsr clear_nt

    lda #<str_pause_hdr
    sta ptr0
    lda #>str_pause_hdr
    sta ptr0+1
    lda #$20
    ldx #$C6
    jsr print_now

    lda #<str_p_opt0
    sta ptr0
    lda #>str_p_opt0
    sta ptr0+1
    lda #$21
    ldx #$48
    jsr print_now

    lda #<str_p_opt1
    sta ptr0
    lda #>str_p_opt1
    sta ptr0+1
    lda #$21
    ldx #$88
    jsr print_now

    lda #<str_p_opt2
    sta ptr0
    lda #>str_p_opt2
    sta ptr0+1
    lda #$21
    ldx #$C8
    jsr print_now

    lda #<str_p_opt3
    sta ptr0
    lda #>str_p_opt3
    sta ptr0+1
    lda #$22
    ldx #$08
    jsr print_now

    lda #<str_p_opt4
    sta ptr0
    lda #>str_p_opt4
    sta ptr0+1
    lda #$22
    ldx #$48
    jsr print_now

    ; Show current Yabby & Intel counts
    lda #<str_p_stat
    sta ptr0
    lda #>str_p_stat
    sta ptr0+1
    lda #$22
    ldx #$C6
    jsr print_now
    lda #$22
    ldx #$CF
    jsr vram_addr
    lda pyabby
    clc
    adc #$30
    sta PPUDATA
    lda #$22
    ldx #$D9
    jsr vram_addr
    lda pletter
    clc
    adc #$30
    sta PPUDATA

    lda #<pal_title
    sta ptr0
    lda #>pal_title
    sta ptr0+1
    jsr load_palette
    jsr ppu_on
    rts

resume_from_overlay:
    lda #0
    sta mus_pause
    sta a_hold
    sta b_hold
    lda #1
    sta a_consumed
    sta b_consumed
    jsr ppu_off
    jsr oam_clear
    jsr apply_room_palette
    jsr draw_room_full
    lda #ST_PLAY
    sta state
    lda #$FF
    sta hud_dirty
    jsr ppu_on
    rts

frame_pause:
    ; Draw cursor sprite
    lda #48
    sta spr_x
    lda pause_sel
    asl a
    asl a
    asl a
    asl a
    clc
    adc #80
    sta spr_y
    lda #SPR_SPUR
    sta spr_t
    lda #0
    sta spr_a
    jsr spr
    jsr oam_finish

    ; Move cursor
    lda pad_new
    and #BTN_UP
    beq :+
    lda pause_sel
    beq :+
    dec pause_sel
    lda #SFX_CAUT
    jsr play_sfx
:   lda pad_new
    and #BTN_DOWN
    beq :+
    lda pause_sel
    cmp #4
    bcs :+
    inc pause_sel
    lda #SFX_CAUT
    jsr play_sfx
:
    ; Quick cancel on B or SELECT
    lda pad_new
    and #BTN_B
    beq :+
    jmp resume_from_overlay
:
    lda pad_new
    and #(BTN_A | BTN_START)
    beq @wait

    lda pause_sel
    beq @opt_resume
    cmp #1
    beq @opt_box
    cmp #2
    beq @opt_yabby
    cmp #3
    beq @opt_codec
    ; 4: Retry room
    lda #0
    sta mus_pause
    lda #MAX_HP
    sta p_hp
    jmp load_room

@opt_resume:
    jmp resume_from_overlay

@opt_box:
    ; Toggle Bill Box if on land
    lda pstance
    cmp #P_SWIM
    bcs @opt_resume
    cmp #P_BOX
    beq @unbox
    lda #P_BOX
    sta pstance
    lda #SFX_BOX
    jsr play_sfx
    jmp resume_from_overlay
@unbox:
    lda #P_STAND
    sta pstance
    lda #SFX_BOX
    jsr play_sfx
    jmp resume_from_overlay

@opt_yabby:
    lda pyabby
    beq @opt_resume
    lda p_hp
    cmp #MAX_HP
    bcs @opt_resume
    dec pyabby
    clc
    adc #2
    cmp #MAX_HP
    bcc :+
    lda #MAX_HP
:   sta p_hp
    lda #SFX_PICKUP
    jsr play_sfx
    jmp resume_from_overlay

@opt_codec:
    lda #0
    sta mus_pause
    jmp enter_codec

@wait:
    rts

; =============================================================================
; MISSION FAILED (ST_DEAD)
; =============================================================================
enter_dead:
    jsr ppu_off
    jsr oam_clear
    lda #ST_DEAD
    sta state
    jsr stop_song
    lda #$FF
    sta cur_song
    lda #SFX_EXPLODE
    jsr play_sfx

    lda #$20
    ldx #$20
    jsr clear_nt

    lda #<str_dead_1
    sta ptr0
    lda #>str_dead_1
    sta ptr0+1
    lda #$21
    ldx #$69
    jsr print_now

    lda #<str_dead_2
    sta ptr0
    lda #>str_dead_2
    sta ptr0+1
    lda #$21
    ldx #$C6
    jsr print_now

    lda #<str_dead_3
    sta ptr0
    lda #>str_dead_3
    sta ptr0+1
    lda #$22
    ldx #$46
    jsr print_now

    lda #<pal_title
    sta ptr0
    lda #>pal_title
    sta ptr0+1
    jsr load_palette
    jsr ppu_on
    rts

frame_dead:
    jsr oam_finish
    lda pad_new
    and #(BTN_START | BTN_A)
    beq @wait
    lda #MAX_HP
    sta p_hp
    jsr load_room
@wait:
    rts

; =============================================================================
; VICTORY / MISSION DEBRIEFING & CODENAME RANK (ST_VICTORY)
; =============================================================================
enter_victory:
    jsr ppu_off
    jsr oam_clear
    lda #ST_VICTORY
    sta state

    lda #$20
    ldx #$20
    jsr clear_nt

    lda #<str_vic_1
    sta ptr0
    lda #>str_vic_1
    sta ptr0+1
    lda #$20
    ldx #$A6
    jsr print_now

    lda #<str_vic_2
    sta ptr0
    lda #>str_vic_2
    sta ptr0+1
    lda #$20
    ldx #$E5
    jsr print_now

    ; Draw Golden Egg metatile in center (col 15, row 9: $212F / $214F)
    lda #$21
    ldx #$2F
    jsr vram_addr
    lda #BG_EGG
    sta PPUDATA
    lda #BG_EGG+1
    sta PPUDATA
    lda #$21
    ldx #$4F
    jsr vram_addr
    lda #BG_EGG+2
    sta PPUDATA
    lda #BG_EGG+3
    sta PPUDATA

    ; Mission Debriefing Stats (values aligned at col 23 = offset +$17)
    lda #<str_vic_alrt
    sta ptr0
    lda #>str_vic_alrt
    sta ptr0+1
    lda #$21
    ldx #$A6
    jsr print_now
    lda #$21
    ldx #$B7
    jsr vram_addr
    lda stat_alerts
    jsr print_dec2_ppu

    lda #<str_vic_ko
    sta ptr0
    lda #>str_vic_ko
    sta ptr0+1
    lda #$21
    ldx #$E6
    jsr print_now
    lda #$21
    ldx #$F7
    jsr vram_addr
    lda stat_ko
    jsr print_dec2_ppu

    lda #<str_vic_dmg
    sta ptr0
    lda #>str_vic_dmg
    sta ptr0+1
    lda #$22
    ldx #$26
    jsr print_now
    lda #$22
    ldx #$37
    jsr vram_addr
    lda stat_dmg
    jsr print_dec2_ppu

    lda #<str_vic_let
    sta ptr0
    lda #>str_vic_let
    sta ptr0+1
    lda #$22
    ldx #$66
    jsr print_now
    lda #$22
    ldx #$77
    jsr vram_addr
    lda pletter
    clc
    adc #$30
    sta PPUDATA
    lda #'/'
    sta PPUDATA
    lda #'4'
    sta PPUDATA

    ; Compute Codename Rank!
    lda #<str_vic_rank
    sta ptr0
    lda #>str_vic_rank
    sta ptr0+1
    lda #$22
    ldx #$A6
    jsr print_now

    jsr eval_codename           ; returns X = rank index (0..5)
    lda rank_lo,x
    sta ptr0
    lda rank_hi,x
    sta ptr0+1
    lda #$22
    ldx #$E6
    jsr print_now

    lda #<str_vic_end
    sta ptr0
    lda #>str_vic_end
    sta ptr0+1
    lda #$23
    ldx #$46
    jsr print_now

    lda #<pal_end
    sta ptr0
    lda #>pal_end
    sta ptr0+1
    jsr load_palette
    lda #SONG_VICTORY
    jsr set_song
    jsr ppu_on
    rts

; eval_codename: returns X = 0..5
eval_codename:
    ; 0: BIG PLATYPUS (Rank S: 0 alerts, 0 damage)
    lda stat_alerts
    ora stat_dmg
    bne :+
    ldx #0
    rts
:   ; 1: GHOST PLATYPUS (Rank A: 0 alerts)
    lda stat_alerts
    bne :+
    ldx #1
    rts
:   ; 2: TASMANIAN DEVIL (Rank A: >= 6 CQC takedowns)
    lda stat_ko
    cmp #6
    bcc :+
    ldx #2
    rts
:   ; 3: SLY POSSUM (Rank B: <= 3 alerts)
    lda stat_alerts
    cmp #4
    bcs :+
    ldx #3
    rts
:   ; 4: IRON BILL (Rank B: >= 6 damage taken)
    lda stat_dmg
    cmp #6
    bcc :+
    ldx #4
    rts
:   ; 5: DUCKBILL ROOKIE (Rank C)
    ldx #5
    rts

; print_dec2_ppu: prints 0..99 in A as 2 ASCII digits to PPUDATA (rendering off)
print_dec2_ppu:
    ldx #0
@tens:
    cmp #10
    bcc @out
    sec
    sbc #10
    inx
    bne @tens
@out:
    pha
    txa
    clc
    adc #$30
    sta PPUDATA
    pla
    clc
    adc #$30
    sta PPUDATA
    rts

frame_victory:
    ; Animate Platty + Baby Sister Pip celebrating beside the Golden Egg!
    lda #96
    sta spr_x
    lda #72
    sta spr_y
    lda frame
    and #$10
    beq :+
    lda #SPR_PLATTY_D1
    bne :++
:   lda #SPR_PLATTY_D0
:   sta spr_t
    lda #0
    sta spr_a
    jsr meta16

    lda #144
    sta spr_x
    lda frame
    and #$10
    beq :+
    lda #70
    bne :++
:   lda #72
:   sta spr_y
    lda #SPR_PIP
    sta spr_t
    lda #0
    sta spr_a
    jsr meta16

    jsr oam_finish

    lda pad_new
    and #BTN_START
    beq @wait
    jsr enter_title
@wait:
    rts

; =============================================================================
; RODATA STRINGS
; =============================================================================
.segment "RODATA"
str_intro_top: .asciiz "=== MISSION BRIEFING ==="
str_stage_pfx: .asciiz "STAGE "
str_boss_warn: .asciiz "!! BOSS THREAT AHEAD !!"

chap_title_lo: .byte <ch_t0,<ch_t1,<ch_t2,<ch_t3
chap_title_hi: .byte >ch_t0,>ch_t1,>ch_t2,>ch_t3
ch_t0: .asciiz "CH 1: HEALESVILLE SANCTUARY"
ch_t1: .asciiz "CH 2: THE YARRA RIVER WILDS"
ch_t2: .asciiz "CH 3: MELBOURNE DOWNTOWN   "
ch_t3: .asciiz "CH 4: COASTAL BEACHHEAD    "

str_pause_hdr: .asciiz "= TACTICAL GEAR MENU ="
str_p_opt0:    .asciiz "RESUME INFILTRATION"
str_p_opt1:    .asciiz "TOGGLE BILL BOX"
str_p_opt2:    .asciiz "EAT YABBY RATION (+2)"
str_p_opt3:    .asciiz "OPEN CODEC RADIO"
str_p_opt4:    .asciiz "RETRY SECTOR"
str_p_stat:    .asciiz "YABBIES:   INTEL: /4"

str_dead_1:    .asciiz "MISSION FAILED"
str_dead_2:    .asciiz "PLATTY?! PLATTYYYY!!"
str_dead_3:    .asciiz "PRESS START TO RETRY"

str_vic_1:     .asciiz "MISSION ACCOMPLISHED!"
str_vic_2:     .asciiz "BABY SISTER PIP IS SAFE!"
str_vic_alrt:  .asciiz "ALERTS RAISED:   "
str_vic_ko:    .asciiz "CQC TAKEDOWNS:   "
str_vic_dmg:   .asciiz "DAMAGE TAKEN:    "
str_vic_let:   .asciiz "INTEL PAGES:     "
str_vic_rank:  .asciiz "CODENAME EVALUATION:"
str_vic_end:   .asciiz "PRESS START FOR TITLE"

rank_lo: .byte <rk0,<rk1,<rk2,<rk3,<rk4,<rk5
rank_hi: .byte >rk0,>rk1,>rk2,>rk3,>rk4,>rk5
rk0: .asciiz "S: BIG PLATYPUS!"
rk1: .asciiz "A: GHOST PLATYPUS"
rk2: .asciiz "A: TASMANIAN DEVIL"
rk3: .asciiz "B: SLY POSSUM"
rk4: .asciiz "B: IRON BILL"
rk5: .asciiz "C: DUCKBILL ROOKIE"
