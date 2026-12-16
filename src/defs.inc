; =============================================================================
; NES hardware constants (shared kit)
; =============================================================================
PPUCTRL   = $2000
PPUMASK   = $2001
PPUSTATUS = $2002
OAMADDR   = $2003
PPUSCROLL = $2005
PPUADDR   = $2006
PPUDATA   = $2007
OAMDMA    = $4014
JOY1      = $4016
JOY2      = $4017
APUFRAME  = $4017
DMCFREQ   = $4010
APUSTATUS = $4015
SQ1_VOL   = $4000
SQ1_SWEEP = $4001
SQ1_LO    = $4002
SQ1_HI    = $4003
SQ2_VOL   = $4004
SQ2_SWEEP = $4005
SQ2_LO    = $4006
SQ2_HI    = $4007
TRI_LIN   = $4008
TRI_LO    = $400A
TRI_HI    = $400B
NOISE_VOL = $400C
NOISE_LO  = $400E
NOISE_HI  = $400F

BTN_A      = $80
BTN_B      = $40
BTN_SELECT = $20
BTN_START  = $10
BTN_UP     = $08
BTN_DOWN   = $04
BTN_LEFT   = $02
BTN_RIGHT  = $01

; PPUCTRL bits
CTRL_NMI     = $80
CTRL_SPR8x16 = $20
CTRL_BG1000  = $10
CTRL_SPR1000 = $08
CTRL_INC32   = $04
; PPUMASK
MASK_ON      = %00011110     ; bg + sprites, left column shown
MASK_GREY    = %00011111

VB_VERT      = $80           ; vram buffer length flag: +32 increment

OAM = $0200
