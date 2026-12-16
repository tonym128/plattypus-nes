; =============================================================================
; Player controls, stance system (Stand/Crawl/Box/Swim/Dive), CQC Spur,
; Electro-Sonar, tile pickups, acoustic grates, laser tripwires
; =============================================================================
.segment "CODE"

update_player:
    ; Decrement invulnerability & combat timers
    lda pinvul
    beq :+
    dec pinvul
:   lda spur_timer
    beq :+
    dec spur_timer
:   lda sonar_cd
    beq :+
    dec sonar_cd
:

    ; ---- Check water transition (is Platty's center currently on T_WATER?) ----
    jsr get_player_center_tile
    cmp #T_WATER
    bne :+
    jmp @in_water
:

    ; On land: if previously swimming/diving, emerge to standing!
    lda pstance
    cmp #P_SWIM
    bcc @on_land
    lda #P_STAND
    sta pstance
    lda #$FF
    sta hud_dirty
@on_land:
    ; Refill O2 quickly on land
    lda po2
    cmp #MAX_O2
    bcs @handle_a_land
    clc
    adc #2
    cmp #MAX_O2
    bcc :+
    lda #MAX_O2
:   sta po2
    lda #$FF
    sta hud_dirty

@handle_a_land:
    ; A button on land:
    ;   Hold >= 18 frames -> toggle THE BILL BOX!
    ;   Release before 18 frames -> toggle Belly Crawl (or exit Box -> Stand)
    lda pad
    and #BTN_A
    beq @a_up_land
    lda a_consumed
    beq :+
    jmp @handle_b
:   inc a_hold
    lda a_hold
    cmp #18
    bcs :+
    jmp @handle_b
:
    ; Toggle Bill Box!
    lda #1
    sta a_consumed
    lda #0
    sta a_hold
    lda pstance
    cmp #P_BOX
    beq @exit_box
    lda #P_BOX
    sta pstance
    lda #SFX_BOX
    jsr play_sfx
    lda #$FF
    sta hud_dirty
    jmp @handle_b
@exit_box:
    lda #P_STAND
    sta pstance
    lda #SFX_BOX
    jsr play_sfx
    lda #$FF
    sta hud_dirty
    jmp @handle_b

@a_up_land:
    lda a_hold
    beq @a_clr_land
    lda a_consumed
    bne @a_clr_land
    ; Short tap of A -> toggle Belly Crawl (unless standing inside an Air Duct!)
    lda pstance
    cmp #P_CRAWL
    beq @try_stand
    cmp #P_BOX
    beq @try_stand
    ; Enter Crawl
    lda #P_CRAWL
    sta pstance
    lda #SFX_BOX
    jsr play_sfx
    lda #$FF
    sta hud_dirty
    jmp @a_clr_land
@try_stand:
    ; Do not stand up inside a low Air Duct!
    jsr get_player_center_tile
    cmp #T_DUCT
    beq @a_clr_land
    lda #P_STAND
    sta pstance
    lda #SFX_BOX
    jsr play_sfx
    lda #$FF
    sta hud_dirty
@a_clr_land:
    lda #0
    sta a_hold
    sta a_consumed
    jmp @handle_b

    ; ---- In Water: Swim & Hold A to Submerge / Dive ----
@in_water:
    lda pad
    and #BTN_A
    beq @surface
    ; Submerge if O2 > 0
    lda po2
    beq @surface
    lda pstance
    cmp #P_DIVE
    beq @drain_o2
    lda #P_DIVE
    sta pstance
    lda #SFX_BOX
    jsr play_sfx
    lda #$FF
    sta hud_dirty
@drain_o2:
    inc po2_sub
    lda po2_sub
    and #$03                    ; drain 1 O2 every 4 frames (~4 sec total)
    bne @handle_b
    dec po2
    lda #$FF
    sta hud_dirty
    lda po2
    bne @handle_b
    ; Out of O2 -> force surface & take 1 breath damage!
    jsr damage_player
    jmp @surface_now
@surface:
    lda pstance
    cmp #P_SWIM
    beq @refill_o2
@surface_now:
    lda #P_SWIM
    sta pstance
    lda #$FF
    sta hud_dirty
@refill_o2:
    lda po2
    cmp #MAX_O2
    bcs @handle_b
    inc po2_sub
    lda po2_sub
    and #$01
    bne @handle_b
    inc po2
    lda #$FF
    sta hud_dirty

    ; ---- B Button: Tap = Venom Spur CQC, Hold >= 20f = Electro-Sonar! ----
@handle_b:
    ; Instant CQC Venom Spur on B press (if not in Box or Dive)
    lda pad_new
    and #BTN_B
    beq @check_b_hold
    lda pstance
    cmp #P_BOX
    beq @check_b_hold
    cmp #P_DIVE
    beq @check_b_hold
    jsr do_venom_spur

@check_b_hold:
    lda pad
    and #BTN_B
    beq @b_up
    lda b_consumed
    bne @do_move
    inc b_hold
    lda b_hold
    cmp #20
    bcc @do_move
    ; Trigger Electro-Sonar Pulse!
    lda #1
    sta b_consumed
    lda sonar_cd
    bne @do_move
    jsr fire_sonar
    jmp @do_move
@b_up:
    lda #0
    sta b_hold
    sta b_consumed

    ; ---- 4-Way Movement with speed per stance ----
@do_move:
    lda #0
    sta pmoving

    ; Speed gating: Stand/Swim = 1 px/frame (fast & crisp);
    ; Crawl/Box/Dive = move every 2nd frame (0.5 px/frame stealth pace)
    lda pstance
    cmp #P_CRAWL
    beq @half_spd
    cmp #P_BOX
    beq @half_spd
    cmp #P_DIVE
    beq @half_spd
    jmp @move_axes
@half_spd:
    lda frame
    and #$01
    beq @move_axes
    ; Still record pmoving if D-pad pressed (so guards spot a moving Box!)
    lda pad
    and #(BTN_UP | BTN_DOWN | BTN_LEFT | BTN_RIGHT)
    bne :+
    jmp @after_move
:   lda #1
    sta pmoving
    jmp @after_move

@move_axes:
    ; Horizontal movement
    lda pad
    and #BTN_LEFT
    beq @chk_right
    lda #DIR_L
    sta pdir
    lda #1
    sta pmoving
    lda px
    beq @chk_vert
    sec
    sbc #1
    sta tmp2
    lda py
    sta tmp3
    jsr player_can_stand
    bcs @chk_vert
    lda tmp2
    sta px
    jmp @chk_vert

@chk_right:
    lda pad
    and #BTN_RIGHT
    beq @chk_vert
    lda #DIR_R
    sta pdir
    lda #1
    sta pmoving
    lda px
    cmp #240
    bcs @chk_vert
    clc
    adc #1
    sta tmp2
    lda py
    sta tmp3
    jsr player_can_stand
    bcs @chk_vert
    lda tmp2
    sta px

@chk_vert:
    lda pad
    and #BTN_UP
    beq @chk_down
    lda #DIR_U
    sta pdir
    lda #1
    sta pmoving
    lda py
    cmp #PLAY_TOP
    bcc @after_move
    beq @after_move
    sec
    sbc #1
    sta tmp3
    lda px
    sta tmp2
    jsr player_can_stand
    bcs @after_move
    lda tmp3
    sta py
    jmp @after_move

@chk_down:
    lda pad
    and #BTN_DOWN
    beq @after_move
    lda #DIR_D
    sta pdir
    lda #1
    sta pmoving
    lda py
    cmp #208
    bcs @after_move
    clc
    adc #1
    sta tmp3
    lda px
    sta tmp2
    jsr player_can_stand
    bcs @after_move
    lda tmp3
    sta py

@after_move:
    lda pmoving
    beq :+
    inc panim
:
    ; ---- Check tile interactions at player center ----
    jsr get_player_center_tile
    ; A = tile ID, Y = cell index
    cmp #T_EXIT
    bne @not_exit
    jmp advance_room

@not_exit:
    cmp #T_KEY
    bne @not_key
    lda #1
    sta pkey
    lda #T_FLOOR
    sta room_map,y
    jsr queue_metatile_y
    jsr unlock_all_doors
    lda #$FF
    sta hud_dirty
    rts

@not_key:
    cmp #T_YABBY
    bne @not_yabby
    lda #T_FLOOR
    sta room_map,y
    jsr queue_metatile_y
    lda #SFX_PICKUP
    jsr play_sfx
    ; Heal immediately if below max HP, else store in Yabby Rations!
    lda p_hp
    cmp #MAX_HP
    bcs @store_yab
    inc p_hp
    lda #$FF
    sta hud_dirty
    rts
@store_yab:
    lda pyabby
    cmp #9
    bcs :+
    inc pyabby
:   lda #$FF
    sta hud_dirty
    rts

@not_yabby:
    cmp #T_LETTER
    bne @not_letter
    lda #T_FLOOR
    sta room_map,y
    jsr queue_metatile_y
    lda #SFX_PICKUP
    jsr play_sfx
    inc pletter
    lda #$FF
    sta hud_dirty
    rts

@not_letter:
    cmp #T_LASER
    bne @not_laser
    ; Safe if crawling OR if lasers jammed by Sonar!
    lda laser_jam
    bne @done_tile
    lda pstance
    cmp #P_CRAWL
    beq @done_tile
    jsr trigger_alert
    jsr damage_player
    rts

@not_laser:
    cmp #T_GRATE
    bne @done_tile
    ; Acoustic Metal Grate! Walking upright while moving makes loud footsteps!
    lda pmoving
    beq @done_tile
    lda pstance
    cmp #P_CRAWL
    beq @done_tile
    lda frame
    and #$1F
    bne @done_tile
    ; Alert/Caution nearby guards!
    jsr notify_noise_nearby
@done_tile:
    rts

; -----------------------------------------------------------------------------
; player_can_stand: check 4 corners of inner 10x10 hitbox at (tmp2, tmp3).
; Returns carry CLEAR if passable, SET if blocked.
; -----------------------------------------------------------------------------
player_can_stand:
    ; Corner 1: (tmp2+3, tmp3+4)
    lda tmp2
    clc
    adc #3
    sta col_x
    lda tmp3
    clc
    adc #4
    sta col_y
    jsr is_solid_for_player
    bcs @blocked

    ; Corner 2: (tmp2+12, tmp3+4)
    lda tmp2
    clc
    adc #12
    sta col_x
    jsr is_solid_for_player
    bcs @blocked

    ; Corner 3: (tmp2+12, tmp3+13)
    lda tmp3
    clc
    adc #13
    sta col_y
    jsr is_solid_for_player
    bcs @blocked

    ; Corner 4: (tmp2+3, tmp3+13)
    lda tmp2
    clc
    adc #3
    sta col_x
    jsr is_solid_for_player
    bcs @blocked

    clc
    rts
@blocked:
    sec
    rts

; is_solid_for_player: checks (col_x, col_y). Carry SET = solid.
is_solid_for_player:
    jsr get_tile_at
    cmp #T_WALL
    beq @sol
    cmp #T_CRATE
    beq @sol
    cmp #T_CONT
    beq @sol
    cmp #T_DOOR
    beq @sol
    cmp #T_CONDUIT
    beq @sol
    cmp #T_EGG
    beq @sol
    cmp #T_DUCT
    bne @pass
    ; Air Duct is passable ONLY when Belly Crawling!
    lda pstance
    cmp #P_CRAWL
    beq @pass
@sol:
    sec
    rts
@pass:
    clc
    rts

; -----------------------------------------------------------------------------
; do_venom_spur: CQC Venom Spur Strike in front of Platty!
; -----------------------------------------------------------------------------
do_venom_spur:
    lda spur_timer
    bne @busy
    lda #10
    sta spur_timer
    lda #SFX_SPUR
    jsr play_sfx

    ; Compute strike hitbox center (spur_x, spur_y) 14px ahead of Platty
    lda px
    clc
    adc #4
    sta spur_x
    lda py
    clc
    adc #4
    sta spur_y

    lda pdir
    cmp #DIR_U
    bne :+
    lda spur_y
    sec
    sbc #14
    sta spur_y
    jmp @hit_chk
:   cmp #DIR_D
    bne :+
    lda spur_y
    clc
    adc #14
    sta spur_y
    jmp @hit_chk
:   cmp #DIR_L
    bne :+
    lda spur_x
    sec
    sbc #14
    sta spur_x
    jmp @hit_chk
:   lda spur_x
    clc
    adc #14
    sta spur_x

@hit_chk:
    ; 1. Check hitting a Power Conduit / Boss Engine tile!
    lda spur_x
    clc
    adc #4
    sta col_x
    lda spur_y
    clc
    adc #4
    sta col_y
    jsr get_tile_at
    cmp #T_CONDUIT
    bne @chk_ent
    jsr hit_conduit_y
@chk_ent:
    ; 2. Check hitting Enemies (CQC takedown / stun!)
    jsr spur_hit_enemies
    ; 3. Check hitting Boss!
    jsr spur_hit_boss
@busy:
    rts

; hit_conduit_y: strike T_CONDUIT at cell Y
hit_conduit_y:
    lda conduit_hp,y
    beq @done
    sec
    sbc #1
    sta conduit_hp,y
    bne @spark
    ; Conduit destroyed!
    lda #T_RUBBLE
    sta room_map,y
    tya
    pha
    jsr queue_metatile_y
    pla
    tay
    lda #SFX_CONDUIT
    jsr play_sfx
    lda spur_x
    sta boom_x
    lda spur_y
    sta boom_y
    lda #18
    sta boom_timer
    ; Notify boss!
    jsr on_conduit_destroyed
    rts
@spark:
    lda #SFX_BOSS_HIT
    jsr play_sfx
@done:
    rts

; -----------------------------------------------------------------------------
; fire_sonar: launch expanding Electro-Sonar Pulse!
; -----------------------------------------------------------------------------
fire_sonar:
    lda #8
    sta sonar_rad
    lda px
    clc
    adc #4
    sta sonar_x
    lda py
    clc
    adc #4
    sta sonar_y
    lda #50                     ; cooldown
    sta sonar_cd
    lda #SFX_SONAR
    jsr play_sfx

    ; Illuminate dark rooms for 3 seconds!
    lda room_is_dark
    beq @jam
    lda #180
    sta dark_lit
    jsr apply_room_palette
@jam:
    ; Jam all security laser tripwires for 3 seconds!
    lda #180
    sta laser_jam

    ; Reveal any buried Golden Yabbies (T_HIDDEN -> T_YABBY) in the room!
    ldy #0
@rev:
    lda room_map,y
    cmp #T_HIDDEN
    bne @next_r
    lda #T_YABBY
    sta room_map,y
    tya
    pha
    jsr queue_metatile_y
    pla
    tay
    lda #SFX_PICKUP
    jsr play_sfx
@next_r:
    iny
    cpy #192
    bne @rev

    ; Stun nearby enemies & Jet Ski boss!
    jsr sonar_stun_enemies
    jsr sonar_hit_boss
    rts

update_sonar:
    lda sonar_rad
    beq @done
    clc
    adc #4
    cmp #84
    bcc @keep
    lda #0
@keep:
    sta sonar_rad
@done:
    rts

; -----------------------------------------------------------------------------
; player_is_hidden: Carry SET if Platty is invisible to enemy vision cones!
;   Hidden when:
;   - Submerged underwater (P_DIVE)
;   - Motionless inside The Bill Box (P_BOX & pmoving == 0)
;   - Crawling inside Tall Grass (P_CRAWL & tile == T_GRASS)
; -----------------------------------------------------------------------------
player_is_hidden:
    lda pstance
    cmp #P_DIVE
    beq @yes
    cmp #P_BOX
    bne @chk_grass
    lda pmoving
    beq @yes                    ; motionless box = 100% stealth!
    clc
    rts
@chk_grass:
    cmp #P_CRAWL
    bne @no
    jsr get_player_center_tile
    cmp #T_GRASS
    beq @yes
@no:
    clc
    rts
@yes:
    sec
    rts
