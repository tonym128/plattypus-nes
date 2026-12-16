; =============================================================================
; PLATTYPUS: TACTICAL ESPIONAGE ACTION (NES - NROM-256)
; Entry point and module assembly
; =============================================================================
.include "defs.inc"
HEADER_MIRROR = 1               ; vertical mirroring (standard NROM)

.include "core.s"
.include "gen/data.inc"
.include "gen/sound.inc"
.include "state.inc"
.include "game.s"
.include "player.s"
.include "enemies.s"
.include "boss.s"
.include "render.s"
.include "codec.s"

.segment "CHARS"
    .incbin "gen/chr.bin"
