; =============================================================================
; Enemy spawning, patrol AI, vision cones, CQC takedowns, Sonar stun,
; and projectiles
; =============================================================================
.segment "CODE"

; -----------------------------------------------------------------------------
; spawn_room_entities: read room_ent_N table into e_* arrays
; -----------------------------------------------------------------------------
spawn_room_entities:
    ldx #0
    lda #0
@clr_e:
    sta e_type,x
    sta e_state,x
    sta e_timer,x
    sta e_stun,x
    inx
    cpx #MAX_ENT
    bne @clr_e

    ldx #0
@clr_p:
    sta pr_on,x
    inx
    cpx #MAX_PROJ
    bne @clr_p

    ldx room
    lda room_ent_lo,x
    sta ptr0
    lda room_ent_hi,x
    sta ptr0+1

    ldy #0
    ldx #0
@lp:
    lda (ptr0),y
    beq @done
    sta e_type,x
    iny
    lda (ptr0),y
    sta e_x,x
    iny
    lda (ptr0),y
    sta e_y,x
    iny
    lda (ptr0),y
    sta e_dir,x
    iny
    lda (ptr0),y
    sta e_min,x
    iny
    lda (ptr0),y
    sta e_max,x
    iny
    inx
    cpx #MAX_ENT
    bne @lp
@done:
    rts

; -----------------------------------------------------------------------------
; update_enemies: tick all active entities
; -----------------------------------------------------------------------------
update_enemies:
    ldx #0
@loop:
    stx ent_idx
    lda e_type,x
    beq @next

    ; Handle stunned enemies
    lda e_stun,x
    beq @not_stun
    dec e_stun,x
    bne @next
    lda #AI_PATROL
    sta e_state,x
    jmp @next

@not_stun:
    lda e_type,x
    cmp #ENT_GUARD
    bne :+
    jsr tick_guard
    jmp @chk_touch
:   cmp #ENT_DRONE
    bne :+
    jsr tick_drone
    jmp @chk_touch
:   cmp #ENT_TAXI
    bne :+
    jsr tick_taxi
    jmp @chk_touch
:   cmp #ENT_SHARK
    bne :+
    jsr tick_shark
    jmp @chk_touch
:   jsr tick_crab

@chk_touch:
    ldx ent_idx
    lda e_type,x
    beq @next
    lda e_stun,x
    bne @next
    jsr check_enemy_touch_player

@next:
    ldx ent_idx
    inx
    cpx #MAX_ENT
    bne @loop
    rts

; -----------------------------------------------------------------------------
; tick_guard: patrols between e_min..e_max, checks vision cone, fires in ALERT
; -----------------------------------------------------------------------------
tick_guard:
    ; If alert_lvl == 0 and guard was alerted, calm down to patrol
    lda alert_lvl
    bne :+
    lda e_state,x
    cmp #AI_ALERT
    bne :+
    lda #AI_PATROL
    sta e_state,x
:
    ; Caution pause timer
    lda e_state,x
    cmp #AI_CAUT
    bne @move_g
    lda e_timer,x
    beq @end_caut
    dec e_timer,x
    jmp @chk_vis
@end_caut:
    lda #AI_PATROL
    sta e_state,x

@move_g:
    ; Patrol speed: 1px every 2 frames (or every frame in ALERT!)
    lda e_state,x
    cmp #AI_ALERT
    beq @step_g
    lda frame
    and #$01
    bne @chk_vis

@step_g:
    jsr patrol_step_x

    ; In ALERT, periodically shoot a bullet toward Platty!
    lda e_state,x
    cmp #AI_ALERT
    bne @chk_vis
    lda e_timer,x
    beq @fire_g
    dec e_timer,x
    jmp @chk_vis
@fire_g:
    lda #75
    sta e_timer,x
    jsr guard_shoot_player

@chk_vis:
    ldx ent_idx
    jsr check_vision_cone
    rts

; -----------------------------------------------------------------------------
; tick_drone: smooth patrolling aerial scanner with vision cone
; -----------------------------------------------------------------------------
tick_drone:
    lda frame
    and #$01
    bne :+
    jsr patrol_step_x
:   ldx ent_idx
    jsr check_vision_cone
    rts

; -----------------------------------------------------------------------------
; tick_taxi: Melbourne Neon Highway fast wrapping traffic!
; -----------------------------------------------------------------------------
tick_taxi:
    lda e_min,x                 ; speed (1..3)
    sta tmp0
    lda e_dir,x
    cmp #DIR_R
    beq @tr
    ; Move left
    lda e_x,x
    sec
    sbc tmp0
    cmp #16
    bcs @stx
    lda #224
    jmp @stx
@tr:
    lda e_x,x
    clc
    adc tmp0
    cmp #226
    bcc @stx
    lda #16
@stx:
    sta e_x,x
    rts

; -----------------------------------------------------------------------------
; tick_shark: fast swimmer in Shark Trench (Platty can Dive safely under!)
; -----------------------------------------------------------------------------
tick_shark:
    jsr patrol_step_x
    rts

; -----------------------------------------------------------------------------
; tick_crab: scuttles along sandstone beach
; -----------------------------------------------------------------------------
tick_crab:
    lda frame
    and #$01
    bne :+
    jsr patrol_step_x
:   rts

; -----------------------------------------------------------------------------
; patrol_step_x: move entity X along e_dir between e_min and e_max
; -----------------------------------------------------------------------------
patrol_step_x:
    lda e_dir,x
    cmp #DIR_R
    beq @pr
    cmp #DIR_L
    beq @pl
    cmp #DIR_D
    beq @pd
    ; DIR_U
    lda e_y,x
    sec
    sbc #1
    sta e_y,x
    cmp e_min,x
    bcs @done
    lda #DIR_D
    sta e_dir,x
    rts
@pd:
    lda e_y,x
    clc
    adc #1
    sta e_y,x
    cmp e_max,x
    bcc @done
    lda #DIR_U
    sta e_dir,x
    rts
@pl:
    lda e_x,x
    sec
    sbc #1
    sta e_x,x
    cmp e_min,x
    bcs @done
    lda #DIR_R
    sta e_dir,x
    rts
@pr:
    lda e_x,x
    clc
    adc #1
    sta e_x,x
    cmp e_max,x
    bcc @done
    lda #DIR_L
    sta e_dir,x
@done:
    rts

; -----------------------------------------------------------------------------
; check_vision_cone: checks if entity X sees Platty (48px ahead, +/- 14px wide)
; -----------------------------------------------------------------------------
check_vision_cone:
    ; Compute visual marker position (20px ahead) for radar dot sprite
    lda e_x,x
    clc
    adc #4
    sta e_visx,x
    lda e_y,x
    clc
    adc #4
    sta e_visy,x
    lda e_dir,x
    cmp #DIR_R
    bne :+
    lda e_visx,x
    clc
    adc #20
    sta e_visx,x
    jmp @vis_chk
:   cmp #DIR_L
    bne :+
    lda e_visx,x
    sec
    sbc #20
    sta e_visx,x
    jmp @vis_chk
:   cmp #DIR_D
    bne :+
    lda e_visy,x
    clc
    adc #20
    sta e_visy,x
    jmp @vis_chk
:   lda e_visy,x
    sec
    sbc #20
    sta e_visy,x

@vis_chk:
    ; Cannot spot Platty if hidden (Dive / stationary Box / Grass Crawl)
    jsr player_is_hidden
    bcc :+
    rts
:   ldx ent_idx

    ; Check directional cone (range = 52px, lateral tolerance = 14px)
    lda e_dir,x
    cmp #DIR_R
    beq @look_r
    cmp #DIR_L
    beq @look_l
    cmp #DIR_D
    beq @look_d

    ; DIR_U: py < e_y and e_y - py < 52 and |px - e_x| < 14
    lda e_y,x
    sec
    sbc py
    bcs :+
    rts
:   cmp #52
    bcc :+
    rts
:   lda px
    sec
    sbc e_x,x
    jsr abs_a
    cmp #14
    bcc :+
    rts
:   jmp @check_los

@look_d:
    lda py
    sec
    sbc e_y,x
    bcc @no_see
    cmp #52
    bcs @no_see
    lda px
    sec
    sbc e_x,x
    jsr abs_a
    cmp #14
    bcs @no_see
    jmp @check_los

@look_r:
    lda px
    sec
    sbc e_x,x
    bcc @no_see
    cmp #52
    bcs @no_see
    lda py
    sec
    sbc e_y,x
    jsr abs_a
    cmp #14
    bcs @no_see
    jmp @check_los

@look_l:
    lda e_x,x
    sec
    sbc px
    bcc @no_see
    cmp #52
    bcs @no_see
    lda py
    sec
    sbc e_y,x
    jsr abs_a
    cmp #14
    bcs @no_see

@check_los:
    ; Midpoint line-of-sight check: Walls, Crates, Containers block vision!
    lda px
    clc
    adc e_x,x
    ror a                       ; (px + e_x)/2
    clc
    adc #8
    sta col_x
    lda py
    clc
    adc e_y,x
    ror a                       ; (py + e_y)/2
    clc
    adc #8
    sta col_y
    jsr get_tile_at
    cmp #T_WALL
    beq @no_see
    cmp #T_CRATE
    beq @no_see
    cmp #T_CONT
    beq @no_see

    ; SPOTTED!!
    ldx ent_idx
    lda #AI_ALERT
    sta e_state,x
    lda #30
    sta e_timer,x
    jsr trigger_alert
@no_see:
    rts

; -----------------------------------------------------------------------------
; check_enemy_touch_player: contact damage / bump detection
; -----------------------------------------------------------------------------
check_enemy_touch_player:
    ; Submerged Platty swims safely beneath Drones & Surface Sharks!
    lda pstance
    cmp #P_DIVE
    bne @box_chk
    lda e_type,x
    cmp #ENT_DRONE
    beq @safe
    cmp #ENT_SHARK
    beq @safe
@box_chk:
    lda px
    sec
    sbc e_x,x
    jsr abs_a
    cmp #12
    bcs @safe
    lda py
    sec
    sbc e_y,x
    jsr abs_a
    cmp #12
    bcs @safe

    ; Touched!
    lda e_type,x
    cmp #ENT_GUARD
    beq @bump_guard
    jsr damage_player
    rts
@bump_guard:
    lda #AI_ALERT
    sta e_state,x
    jsr trigger_alert
    jsr damage_player
@safe:
    rts

; -----------------------------------------------------------------------------
; notify_noise_nearby: acoustic Metal Grate alerts guards within 72px!
; -----------------------------------------------------------------------------
notify_noise_nearby:
    ldx #0
@lp:
    lda e_type,x
    cmp #ENT_GUARD
    bne @nxt
    lda e_stun,x
    bne @nxt
    lda e_state,x
    cmp #AI_ALERT
    beq @nxt
    lda px
    sec
    sbc e_x,x
    jsr abs_a
    cmp #72
    bcs @nxt
    lda py
    sec
    sbc e_y,x
    jsr abs_a
    cmp #72
    bcs @nxt
    ; Guard hears footsteps -> turns & enters CAUTION!
    lda #AI_CAUT
    sta e_state,x
    lda #90
    sta e_timer,x
    txa
    pha
    jsr trigger_caution
    pla
    tax
@nxt:
    inx
    cpx #MAX_ENT
    bne @lp
    rts

; -----------------------------------------------------------------------------
; spur_hit_enemies: CQC Venom Spur check against all entities!
; -----------------------------------------------------------------------------
spur_hit_enemies:
    ldx #0
@lp:
    lda e_type,x
    beq @nxt
    cmp #ENT_TAXI               ; can't CQC a speeding Melbourne taxi!
    beq @nxt
    lda spur_x
    sec
    sbc e_x,x
    jsr abs_a
    cmp #16
    bcs @nxt
    lda spur_y
    sec
    sbc e_y,x
    jsr abs_a
    cmp #16
    bcs @nxt

    ; HIT! Check if Silent Rear Takedown on unaware Guard or Crab!
    lda e_type,x
    cmp #ENT_CRAB
    beq @ko_now
    cmp #ENT_GUARD
    bne @stun_only

    lda e_state,x
    cmp #AI_ALERT
    beq @stun_only
    lda e_dir,x
    cmp pdir                    ; same facing = Platty is behind the guard!
    bne @stun_only

@ko_now:
    ; Silent Rear Takedown KO!
    lda #ENT_NONE
    sta e_type,x
    inc stat_ko
    lda e_x,x
    sta boom_x
    lda e_y,x
    sta boom_y
    lda #12
    sta boom_timer
    lda #SFX_BOSS_HIT
    jsr play_sfx
    jmp @nxt

@stun_only:
    lda e_stun,x
    bne :+
    inc stat_ko
:   lda #180                    ; 3 seconds stun
    sta e_stun,x
    lda #AI_STUN
    sta e_state,x
    lda #SFX_BOSS_HIT
    jsr play_sfx
@nxt:
    inx
    cpx #MAX_ENT
    bne @lp
    rts

; -----------------------------------------------------------------------------
; sonar_stun_enemies: Electro-Sonar stuns nearby drones & guards!
; -----------------------------------------------------------------------------
sonar_stun_enemies:
    ldx #0
@lp:
    lda e_type,x
    beq @nxt
    cmp #ENT_TAXI
    beq @nxt
    lda px
    sec
    sbc e_x,x
    jsr abs_a
    cmp #84
    bcs @nxt
    lda py
    sec
    sbc e_y,x
    jsr abs_a
    cmp #84
    bcs @nxt
    lda #150                    ; 2.5 sec electro-stun!
    sta e_stun,x
    lda #AI_STUN
    sta e_state,x
@nxt:
    inx
    cpx #MAX_ENT
    bne @lp
    rts

; -----------------------------------------------------------------------------
; guard_shoot_player: spawn a bullet from entity X toward Platty
; -----------------------------------------------------------------------------
guard_shoot_player:
    jsr alloc_proj
    bcc :+
    rts
:   ; Y = free projectile slot, X = entity
    lda #1
    sta pr_on,y
    lda #1                      ; type 1 = bullet
    sta pr_type,y
    lda e_x,x
    clc
    adc #4
    sta pr_x,y
    lda e_y,x
    clc
    adc #4
    sta pr_y,y
    lda #90
    sta pr_life,y

    ; Aim roughly along cardinal/diagonal toward Platty (+/- 2 px/f)
    lda #0
    sta pr_vx,y
    sta pr_vy,y
    lda px
    cmp e_x,x
    bcc @bl
    sec
    sbc e_x,x
    cmp #12
    bcc @by
    lda #2
    sta pr_vx,y
    jmp @by
@bl:
    lda e_x,x
    sec
    sbc px
    cmp #12
    bcc @by
    lda #$FE                    ; -2
    sta pr_vx,y
@by:
    lda py
    cmp e_y,x
    bcc @bu
    sec
    sbc e_y,x
    cmp #12
    bcc @done
    lda #2
    sta pr_vy,y
    rts
@bu:
    lda e_y,x
    sec
    sbc py
    cmp #12
    bcc @done
    lda #$FE
    sta pr_vy,y
@done:
    rts

; alloc_proj: returns Y = free slot, carry CLEAR; or carry SET if full. Keeps X.
alloc_proj:
    ldy #0
@lp:
    lda pr_on,y
    beq @found
    iny
    cpy #MAX_PROJ
    bne @lp
    sec
    rts
@found:
    clc
    rts

; -----------------------------------------------------------------------------
; update_projectiles: move bullets / river mines / mortar slimeballs
; -----------------------------------------------------------------------------
update_projectiles:
    ldx #0
@lp:
    lda pr_on,x
    bne :+
    jmp @nxt
:   dec pr_life,x
    beq @kill

    ; Move X & Y
    lda pr_x,x
    clc
    adc pr_vx,x
    sta pr_x,x
    cmp #8
    bcc @kill
    cmp #244
    bcs @kill

    lda pr_y,x
    clc
    adc pr_vy,x
    sta pr_y,x
    cmp #PLAY_TOP
    bcc @kill
    cmp #220
    bcs @kill

    ; Wall/Crate check for bullets (type 1)
    lda pr_type,x
    cmp #1
    bne @hit_p
    lda pr_x,x
    clc
    adc #4
    sta col_x
    lda pr_y,x
    clc
    adc #4
    sta col_y
    jsr get_tile_at
    cmp #T_WALL
    beq @kill
    cmp #T_CRATE
    beq @kill
    cmp #T_CONT
    beq @kill

@hit_p:
    ; Submerged Platty dodges surface water mines (type 2)!
    lda pr_type,x
    cmp #2
    bne @chk_box
    lda pstance
    cmp #P_DIVE
    beq @nxt
@chk_box:
    lda pr_x,x
    sec
    sbc px
    sec
    sbc #4
    jsr abs_a
    cmp #10
    bcs @nxt
    lda pr_y,x
    sec
    sbc py
    sec
    sbc #4
    jsr abs_a
    cmp #10
    bcs @nxt
    ; Hit Platty!
    jsr damage_player
@kill:
    lda #0
    sta pr_on,x
@nxt:
    inx
    cpx #MAX_PROJ
    beq :+
    jmp @lp
:   rts

; abs_a: signed 8-bit |A| -> A
abs_a:
    bpl :+
    eor #$FF
    clc
    adc #1
:   rts
