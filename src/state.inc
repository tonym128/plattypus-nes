; =============================================================================
; Game state constants, zero-page variables, and BSS arrays
; =============================================================================

; Game states
ST_TITLE   = 0
ST_INTRO   = 1
ST_PLAY    = 2
ST_CODEC   = 3
ST_PAUSE   = 4
ST_DEAD    = 5
ST_VICTORY = 6

; Player stances
P_STAND = 0
P_CRAWL = 1
P_BOX   = 2
P_SWIM  = 3
P_DIVE  = 4

; Directions
DIR_U = 0
DIR_R = 1
DIR_D = 2
DIR_L = 3

; Metatile IDs (match make_assets.py METATILES order)
T_FLOOR   = 0
T_WALL    = 1
T_CRATE   = 2
T_CONT    = 3
T_WATER   = 4
T_DUCT    = 5
T_GRASS   = 6
T_LASER   = 7
T_GRATE   = 8
T_EXIT    = 9
T_DOOR    = 10
T_CONDUIT = 11
T_RUBBLE  = 12
T_ROAD    = 13
T_PAD     = 14
T_EGG     = 15
T_KEY     = 16
T_YABBY   = 17
T_LETTER  = 18
T_HIDDEN  = 19

; Entity types
ENT_NONE  = 0
ENT_GUARD = 1
ENT_DRONE = 2
ENT_TAXI  = 3
ENT_SHARK = 4
ENT_CRAB  = 5

; Entity AI states
AI_PATROL = 0
AI_CAUT   = 1
AI_ALERT  = 2
AI_STUN   = 3

; Boss types
BOSS_NONE      = 0
BOSS_MECH      = 1
BOSS_JETSKI    = 2
BOSS_SNIPER    = 3
BOSS_EXCAVATOR = 4

MAX_ENT   = 6
MAX_PROJ  = 4
PLAY_TOP  = 32                  ; playfield starts at Y = 32 (row 4)
MAX_HP    = 5
MAX_O2    = 60                  ; 60 ticks (~4 seconds submerged)

.segment "ZEROPAGE"
state:       .res 1             ; ST_*
state_timer: .res 1
room:        .res 1             ; 0..11
chap:        .res 1             ; 0..3
room_is_dark:.res 1
cur_song:    .res 1             ; $FF = none

; Player
px:          .res 1             ; pixel X (0..240)
py:          .res 1             ; pixel Y (32..208)
pdir:        .res 1             ; 0=U, 1=R, 2=D, 3=L
pstance:     .res 1             ; P_*
pmoving:     .res 1
panim:       .res 1
p_hp:        .res 1             ; 1..5
po2:         .res 1             ; 0..60
po2_sub:     .res 1
pinvul:      .res 1             ; invulnerability frames
pkey:        .res 1             ; 1 if keycard collected in current room
pyabby:      .res 1             ; yabby rations inventory (0..9)
pletter:     .res 1             ; intel letters collected (0..4)

; Input hold & combat timers
a_hold:      .res 1
a_consumed:  .res 1
b_hold:      .res 1
b_consumed:  .res 1
spur_timer:  .res 1             ; >0 while Venom Spur slash active
spur_x:      .res 1
spur_y:      .res 1

; Sonar & Stealth status
sonar_rad:   .res 1             ; >0 while expanding sonar ring active
sonar_x:     .res 1
sonar_y:     .res 1
sonar_cd:    .res 1             ; cooldown frames
dark_lit:    .res 1             ; >0 = dark mangrove illuminated!
laser_jam:   .res 1             ; >0 = lasers temporarily jammed!

alert_lvl:   .res 1             ; 0=SAFE, 1=CAUT, 2=ALERT
alert_timer: .res 1
hud_dirty:   .res 1             ; bitmask for HUD vbuf refresh

; CODEC & Pause UI
codec_freq:  .res 1             ; 0..2 (140.85 / 141.12 / 141.80)
codec_ring:  .res 1             ; >0 = incoming call indicator in bottom bar
pause_sel:   .res 1             ; 0..4 cursor in pause menu

; Scratch / helper temps
col_x:       .res 1
col_y:       .res 1
tile_idx:    .res 1
ent_idx:     .res 1
dx_tmp:      .res 1
dy_tmp:      .res 1

; Run statistics (for Ending Codename Ranking)
stat_alerts: .res 1
stat_ko:     .res 1
stat_dmg:    .res 1
stat_sec_lo: .res 1
stat_sec_hi: .res 1
stat_sub:    .res 1

; Boss core ZP
b_type:      .res 1
b_x:         .res 1
b_y:         .res 1
b_dir:       .res 1
b_hp:        .res 1
b_shield:    .res 1             ; 1 = shielded (conduits left)
b_vent:      .res 1             ; >0 = venting / vulnerable / reload window
b_timer:     .res 1
b_phase:     .res 1
b_flash:     .res 1
b_cx:        .res 1             ; claw / laser crosshair / searchlight X
b_cy:        .res 1             ; claw / laser crosshair / searchlight Y
b_conduits:  .res 1             ; remaining intact conduits in room
boom_timer:  .res 1
boom_x:      .res 1
boom_y:      .res 1

.segment "BSS"
room_map:    .res 192           ; 16x12 live metatile grid
conduit_hp:  .res 192           ; per-cell conduit HP (only used for T_CONDUIT cells!)

; Entities (up to MAX_ENT = 6)
e_type:      .res MAX_ENT
e_x:         .res MAX_ENT
e_y:         .res MAX_ENT
e_dir:       .res MAX_ENT
e_min:       .res MAX_ENT
e_max:       .res MAX_ENT
e_state:     .res MAX_ENT
e_timer:     .res MAX_ENT
e_stun:      .res MAX_ENT
e_visx:      .res MAX_ENT       ; last vision marker X/Y
e_visy:      .res MAX_ENT

; Projectiles (up to MAX_PROJ = 4)
pr_on:       .res MAX_PROJ
pr_type:     .res MAX_PROJ      ; 1=bullet, 2=mine, 3=mortar, 4=shockwave
pr_x:        .res MAX_PROJ
pr_y:        .res MAX_PROJ
pr_vx:       .res MAX_PROJ      ; signed pixel velocity
pr_vy:       .res MAX_PROJ
pr_life:     .res MAX_PROJ
