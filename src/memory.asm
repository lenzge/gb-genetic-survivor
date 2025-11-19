

; === WRAM (Working RAM) - Bank 0 ===

SECTION "WRAM", WRAM0[$C000]

wTemp:          ds 1    ; Temporary byte for calculations
wFrameCounter:  ds 1    ; Global frame counter
wRandomSeed:    ds 1    ; Seed for the Random Number Generator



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
wPlayerY: ds 2  ; 16-bit world position Y (Low Byte, High Byte)
wPlayerX: ds 2  ; 16-bit world position X


SECTION "Camera", WRAM0[PLAYER_BASE + 20]
wCameraY: ds 2 ; 16-bit camera position (Top-Left corner of screen in World)
wCameraX: ds 2