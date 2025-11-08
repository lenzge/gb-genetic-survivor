; === General WRAM ===
SECTION "WRAM", WRAM0[$C000]
wTemp:          ds 1 ; Temporary byte
wFrameCounter:  ds 1
wRandomSeed:    ds 1

; === Enemy data ===
DEF ENEMY_BASE EQU $C100
SECTION "Enemies", WRAM0[ENEMY_BASE]
EnemyData:      ds ENEMY_COUNT * ENEMY_STRUCT_SIZE

; === Player data ===
DEF PLAYER_BASE EQU ENEMY_BASE + (ENEMY_COUNT * ENEMY_STRUCT_SIZE)
SECTION "Player", WRAM0[PLAYER_BASE]
PlayerData:     ds PLAYER_STRUCT_SIZE