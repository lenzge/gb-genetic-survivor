; === General WRAM ===
SECTION "WRAM", WRAM0[$C000]
wTemp:          ds 1 ; Temporary byte
wFrameCounter:  ds 1
wRandomSeed:    ds 1

SECTION "Input Variables", WRAM0
wCurKeys: db
wNewKeys: db

; === Enemy data ===
DEF ENEMY_BASE EQU $C100
SECTION "Enemies", WRAM0[ENEMY_BASE]
EnemyData:      ds ENEMY_COUNT * ENEMY_STRUCT_SIZE

; === Player data ===
DEF PLAYER_BASE EQU ENEMY_BASE + (ENEMY_COUNT * ENEMY_STRUCT_SIZE)
SECTION "Player", WRAM0[PLAYER_BASE]
wPlayerY: ds 1 ; world position
wPlayerX: ds 1 ; world position

SECTION "Camera", WRAM0[PLAYER_BASE + 20] ; lets see how much space the player will need
wCameraY: ds 1 ; camera position (world coordinates)
wCameraX: ds 1 ; camera position (world coordinates)