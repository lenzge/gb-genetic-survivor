; === General WRAM ===
SECTION "WRAM", WRAM0[$C000]
wTemp:          ds 1 ; Temporary byte
wFrameCounter:  ds 1
wRandomSeed:    ds 1

; === Enemy data ===
DEF ENEMY_BASE EQU $C100
SECTION "Enemies", WRAM0[ENEMY_BASE]
EnemyData:      ds ENEMY_COUNT * ENEMY_STRUCT_SIZE