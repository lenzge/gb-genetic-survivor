

; === WRAM (Working RAM) - Bank 0 ===

; --- RESERVED FOR SHADOW OAM ---
; We use the constant _OAMRAM ($C000) from hardware.inc to set the start address.
; We reserve 160 bytes here so no other variables are placed in this range.
SECTION "ShadowOAM", WRAM0[_OAMRAM]
    ds 160              ; Skip 160 bytes (reserved for DMA transfer


; === GENERAL VARIABLES ===
; These will automatically be placed AFTER the 160 bytes reserved above (starting at $C0A0)

SECTION "GameVariables", WRAM0
wTemp:          ds 1    ; Temporary byte
wFrameCounter:  ds 1    ; Global frame counter
wRandomSeed:    ds 1    ; RNG Seed


SECTION "Input Variables", WRAM0
wCurKeys: db    ; Keys currently held down        
wNewKeys: db    ; Keys pressed THIS frame (not held)

    

; === Enemy data ===

DEF ENEMY_BASE EQU $C100

SECTION "Enemies", WRAM0[ENEMY_BASE]    ; Reserve memory block for all enemies
EnemyData: ds ENEMY_COUNT * ENEMY_STRUCT_SIZE



; === Player data ===

DEF PLAYER_BASE EQU ENEMY_BASE + (ENEMY_COUNT * ENEMY_STRUCT_SIZE)

SECTION "Player", WRAM0[PLAYER_BASE]
wPlayerY: ds 2      ; 16-bit world position Y (Low Byte, High Byte)
wPlayerX: ds 2      ; 16-bit world position X
wPlayerDir: db      ; 0=Right, 1=RightUp, 2=Up, 3=LeftUp, 4=Left, 5=LeftDown, 6=Down, 7=RightDown


SECTION "Camera", WRAM0[PLAYER_BASE + 20]
wCameraY: ds 2 ; 16-bit camera position (Top-Left corner of screen in World)
wCameraX: ds 2

SECTION "Animation", WRAM0  ; Assembler places this automatically after Camera
wPlayerAnimTimer: db        ; countdown to next frame
wPlayerAnimFrame: db        ; 0=Frame 1,  1=Frame 2
wPlayerFacing: db           ; Saves 0 (right) or $20 (left/X-Flip)    


SECTION "Weapon", WRAM0
wWeaponCooldown:    db      ; Timer until next attack possible
wWeaponActive:      db      ; 0 = Idle, 1 = Attacking
wWeaponRange:       db      ; Reach of sword in 2 pixel steps (Existing variable)

; Swing Logic
wWeaponTimer:       db      ; Timer for the current animation step
wWeaponStep:        db      ; Current step index in the arc (0 to WEAPON_ARC_STEPS)
wWeaponBaseDir:     db      ; Snapshot: Which way was player facing when attack started?
wWeaponRenderDir:   db      ; The CALCULATED direction (0-7) to draw the sword this frame