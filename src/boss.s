; =============================================================================
; All 4 Chapter Bosses:
;   1. Perimeter Walker Mk-I (Healesville Sanctuary)
;   2. Park Ranger Jet Ski   (Yarra River Wilds)
;   3. Sniper Kooky          (Melbourne Antenna Tower)
;   4. Dr. Cane Toad's Excavator (Coastal Burrow Climax!)
; =============================================================================
.segment "CODE"

spawn_room_boss:
    ldx room
    lda room_boss,x
    sta b_type
    beq @none

    lda #112
    sta b_x
    lda #64
    sta b_y
    lda #1
    sta b_dir                   ; 1 = right, 0 = left
    lda #4
    sta b_hp                    ; 4 Venom Spur hull strikes to defeat
    lda #0
    sta b_vent
    sta b_phase
    sta b_flash
    lda #60
    sta b_timer
    lda #112
    sta b_cx
    lda #120
    sta b_cy

    ; Mech & Excavator start shielded until conduits/engines are hit!
    lda b_type
    cmp #BOSS_MECH
    beq @sh_on
    cmp #BOSS_EXCAVATOR
    beq @sh_on
    lda #0
    sta b_shield
    rts
@sh_on:
    lda #1
    sta b_shield
    lda #56
    sta b_y
@none:
    rts

; -----------------------------------------------------------------------------
; on_conduit_destroyed: called by player.s when a T_CONDUIT hits 0 HP
; -----------------------------------------------------------------------------
on_conduit_destroyed:
    lda b_conduits
    beq @done
    dec b_conduits
    lda #$FF
    sta hud_dirty

    lda b_type
    cmp #BOSS_EXCAVATOR
    bne @chk_mech
    ; Excavator: every destroyed engine triggers a 2.5s (150f) VENTING window!
    lda #150
    sta b_vent
    lda b_conduits
    bne @done
    ; All 3 engines down -> shields stay permanently down!
    lda #0
    sta b_shield
    rts

@chk_mech:
    ; Mech: when all 3 conduits are down, shield drops permanently!
    lda b_conduits
    bne @done
    lda #0
    sta b_shield
    lda #120
    sta b_vent
@done:
    rts

; -----------------------------------------------------------------------------
; update_boss: dispatch active boss AI
; -----------------------------------------------------------------------------
update_boss:
    lda b_type
    bne :+
    rts
:   lda b_flash
    beq :+
    dec b_flash
:   lda b_vent
    beq :+
    dec b_vent
    bne :+
    lda #$FF
    sta hud_dirty
:
    lda b_type
    cmp #BOSS_MECH
    bne :+
    jmp tick_boss_mech
:   cmp #BOSS_JETSKI
    bne :+
    jmp tick_boss_jetski
:   cmp #BOSS_SNIPER
    bne :+
    jmp tick_boss_sniper
:   jmp tick_boss_excavator

; -----------------------------------------------------------------------------
; BOSS 1: PERIMETER WALKER MK-I (Searchlight Mech)
; -----------------------------------------------------------------------------
tick_boss_mech:
    ; Patrol horizontally between X=32..192 every 2nd frame
    lda frame
    and #$01
    bne @sweep
    jsr boss_patrol_x
@sweep:
    ; Searchlight sweeps below the mech
    lda b_x
    clc
    adc #8
    sta b_cx
    lda b_y
    clc
    adc #48
    sta b_cy

    ; Check if searchlight spots Platty (unless hidden or crawling on T_PAD trench!)
    jsr player_is_hidden
    bcs @chk_fire
    jsr get_player_center_tile
    cmp #T_PAD
    bne @chk_light
    lda pstance
    cmp #P_CRAWL
    beq @chk_fire
@chk_light:
    lda px
    sec
    sbc b_cx
    jsr abs_a
    cmp #18
    bcs @chk_fire
    lda py
    sec
    sbc b_cy
    jsr abs_a
    cmp #18
    bcs @chk_fire
    jsr trigger_alert

@chk_fire:
    dec b_timer
    bne @touch
    lda #75
    sta b_timer
    ; Fire shockwave mortar toward Platty!
    jsr boss_fire_mortar
@touch:
    jmp boss_check_touch

; -----------------------------------------------------------------------------
; BOSS 2: PARK RANGER JET SKI
; -----------------------------------------------------------------------------
tick_boss_jetski:
    ; If venting (engine overheated), pause movement so Platty can strike!
    lda b_vent
    bne @touch

    ; Fast patrol across river
    jsr boss_patrol_x

    dec b_timer
    bne @touch
    inc b_phase
    lda b_phase
    and #$03
    cmp #3
    bne @drop_mine
    ; Every 4th cycle -> engine overheats for 100 frames!
    lda #100
    sta b_vent
    lda #70
    sta b_timer
    lda #$FF
    sta hud_dirty
    jmp @touch
@drop_mine:
    lda #55
    sta b_timer
    ; Drop floating river mine drifting downward
    jsr alloc_proj
    bcs @touch
    lda #1
    sta pr_on,y
    lda #2                      ; type 2 = river mine (dive under!)
    sta pr_type,y
    lda b_x
    clc
    adc #12
    sta pr_x,y
    lda b_y
    clc
    adc #20
    sta pr_y,y
    lda #0
    sta pr_vx,y
    lda #1
    sta pr_vy,y
    lda #160
    sta pr_life,y
@touch:
    jmp boss_check_touch

; -----------------------------------------------------------------------------
; BOSS 3: SNIPER KOOKY (Antenna Tower Rooftop)
; -----------------------------------------------------------------------------
tick_boss_sniper:
    ; If reloading (b_vent > 0), Kooky stays still and vulnerable!
    lda b_vent
    bne @touch

    ; Slowly shift perch
    lda frame
    and #$03
    bne @aim
    jsr boss_patrol_x

@aim:
    ; Smoothly steer red laser crosshair (b_cx, b_cy) toward Platty!
    lda frame
    and #$01
    bne @cnt
    lda b_cx
    cmp px
    beq @aim_y
    bcc @cx_inc
    dec b_cx
    jmp @aim_y
@cx_inc:
    inc b_cx
@aim_y:
    lda b_cy
    cmp py
    beq @cnt
    bcc @cy_inc
    dec b_cy
    jmp @cnt
@cy_inc:
    inc b_cy

@cnt:
    dec b_timer
    bne @touch
    ; FIRE SNIPER SHOT at crosshair!
    lda #SFX_CONDUIT
    jsr play_sfx
    lda b_cx
    sta boom_x
    lda b_cy
    sta boom_y
    lda #14
    sta boom_timer

    ; Check if Platty is exposed at crosshair (not hidden in Box & near crosshair)
    jsr player_is_hidden
    bcs @reload
    lda px
    sec
    sbc b_cx
    jsr abs_a
    cmp #16
    bcs @reload
    lda py
    sec
    sbc b_cy
    jsr abs_a
    cmp #16
    bcs @reload
    jsr damage_player

@reload:
    ; Rifle jams/reloads for 100 frames! Rush in and Venom Spur!
    lda #100
    sta b_vent
    lda #95
    sta b_timer
    lda #$FF
    sta hud_dirty
@touch:
    jmp boss_check_touch

; -----------------------------------------------------------------------------
; BOSS 4: DR. CANE TOAD'S EXCAVATOR (Final Climax!)
; -----------------------------------------------------------------------------
tick_boss_excavator:
    ; During VENTING window (after engine blown), claw retracts & mortar pauses!
    lda b_vent
    beq @active
    ; Retract claw beside chassis
    lda b_x
    clc
    adc #8
    sta b_cx
    lda b_y
    clc
    adc #24
    sta b_cy
    jmp @touch

@active:
    ; Heavy treaded patrol between X=48..176 every 3rd frame
    lda frame
    and #$03
    bne @claw
    jsr boss_patrol_x

@claw:
    ; Sweeping Hydraulic Claw orbits below Excavator!
    lda frame
    and #$01
    bne @chk_claw_hit
    lda b_phase
    clc
    adc #2
    sta b_phase
    ; Triangular sweep X relative to boss: b_x - 16 .. b_x + 32
    lda b_phase
    and #$3F
    cmp #$20
    bcc :+
    eor #$3F
:   asl a
    sec
    sbc #16
    clc
    adc b_x
    sta b_cx
    ; Dip Y downward on middle of sweep!
    lda b_phase
    and #$7F
    cmp #$40
    bcc :+
    eor #$7F
:   lsr a
    clc
    adc b_y
    clc
    adc #26
    sta b_cy

@chk_claw_hit:
    ; Claw contact hurts Platty!
    lda px
    sec
    sbc b_cx
    jsr abs_a
    cmp #13
    bcs @mortar
    lda py
    sec
    sbc b_cy
    jsr abs_a
    cmp #13
    bcs @mortar
    jsr damage_player

@mortar:
    dec b_timer
    bne @touch
    lda #70
    sta b_timer
    jsr boss_fire_mortar

@touch:
    jmp boss_check_touch

; -----------------------------------------------------------------------------
; Shared Boss Helpers
; -----------------------------------------------------------------------------
boss_patrol_x:
    lda b_dir
    beq @bl
    inc b_x
    lda b_x
    cmp #192
    bcc @d
    lda #0
    sta b_dir
    rts
@bl:
    dec b_x
    lda b_x
    cmp #32
    bcs @d
    lda #1
    sta b_dir
@d: rts

boss_fire_mortar:
    jsr alloc_proj
    bcs @full
    lda #1
    sta pr_on,y
    lda #3                      ; type 3 = toxic mortar / shockwave
    sta pr_type,y
    lda b_x
    clc
    adc #12
    sta pr_x,y
    lda b_y
    clc
    adc #24
    sta pr_y,y
    lda #110
    sta pr_life,y
    lda #2
    sta pr_vy,y
    lda #0
    sta pr_vx,y
    lda px
    cmp b_x
    bcc @ml
    sec
    sbc b_x
    cmp #20
    bcc @full
    lda #1
    sta pr_vx,y
    rts
@ml:
    lda b_x
    sec
    sbc px
    cmp #20
    bcc @full
    lda #$FF                    ; -1
    sta pr_vx,y
@full:
    rts

boss_check_touch:
    ; Contact with boss body (32x28 hitbox) hurts Platty unless boss is venting/stalled!
    lda b_vent
    bne @safe
    lda px
    clc
    adc #8
    sec
    sbc b_x
    cmp #32
    bcs @safe
    lda py
    clc
    adc #8
    sec
    sbc b_y
    cmp #28
    bcs @safe
    jsr damage_player
@safe:
    rts

; -----------------------------------------------------------------------------
; sonar_hit_boss: Electro-Sonar forces Ranger Jet Ski into overheat stall!
; -----------------------------------------------------------------------------
sonar_hit_boss:
    lda b_type
    cmp #BOSS_JETSKI
    bne @done
    lda #100
    sta b_vent
    lda #16
    sta b_flash
    lda #$FF
    sta hud_dirty
@done:
    rts

; -----------------------------------------------------------------------------
; spur_hit_boss: Venom Spur CQC check against active Boss!
; -----------------------------------------------------------------------------
spur_hit_boss:
    lda b_type
    bne :+
    rts
:   ; Hitbox: boss (b_x..b_x+32, b_y..b_y+32) expanded slightly for responsive melee
    lda spur_x
    clc
    adc #8
    sec
    sbc b_x
    cmp #40
    bcs @miss
    lda spur_y
    clc
    adc #8
    sec
    sbc b_y
    cmp #40
    bcs @miss

    ; Is the boss currently shielded?
    ; Shield blocks hits UNLESS b_vent > 0 (Excavator venting window!)
    lda b_shield
    beq @can_hit
    lda b_vent
    bne @can_hit
    ; Shielded! Clink sound
    lda #SFX_CAUT
    jsr play_sfx
    rts

@can_hit:
    lda b_flash
    bne @miss                   ; brief hit cooldown
    lda #18
    sta b_flash
    lda #SFX_BOSS_HIT
    jsr play_sfx
    lda #$FF
    sta hud_dirty
    dec b_hp
    bne @miss

    ; BOSS DEFEATED!!
    lda b_x
    clc
    adc #8
    sta boom_x
    lda b_y
    clc
    adc #8
    sta boom_y
    lda #36
    sta boom_timer
    lda #SFX_EXPLODE
    jsr play_sfx

    lda b_type
    cmp #BOSS_EXCAVATOR
    bne @open_exit
    ; Final Boss defeated -> VICTORY!!
    lda #0
    sta b_type
    jmp enter_victory

@open_exit:
    lda #0
    sta b_type
    lda #SONG_STEALTH
    jsr set_song
    jsr unlock_all_doors
@miss:
    rts
