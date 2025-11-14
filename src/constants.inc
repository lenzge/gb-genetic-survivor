; === Enemy data constants ===
DEF ENEMY_COUNT        EQU 8
DEF ENEMY_PARAM_COUNT  EQU 7
DEF ENEMY_STRUCT_SIZE  EQU (2 + ENEMY_PARAM_COUNT + 1) ; y,x + params + statusbyte

; === Player data constants ===
DEF PLAYER_STRUCT_SIZE EQU 3 ; y, x, statusbyte (can be expanded later)
DEF PLAYER_SCREEN_X    EQU 80 ; center of screen x
DEF PLAYER_SCREEN_Y    EQU 72 ; center of screen y
DEF PLAYER_SPEED       EQU 1 ; pixels per frame