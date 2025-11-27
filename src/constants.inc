

; === Enemy data constants ===

DEF ENEMY_COUNT        EQU 8                         ; Number of enemies
DEF ENEMY_PARAM_COUNT  EQU 7                         ; Bytes for AI parameters       
DEF ENEMY_STRUCT_SIZE  EQU (2+2+1+ENEMY_PARAM_COUNT+1) ; Total bytes per enemy in WRAM
                                                     ; Structure: Y (2 bytes), X (2 bytes), Error (1 byte), Params (7 bytes), Status (1 byte)

; === Player data constants ===

DEF PLAYER_STRUCT_SIZE EQU 3    ; Structure: Y, X, Status (can be expanded later)
DEF PLAYER_SCREEN_X    EQU 80   ; Center of screen X (160 / 2)
DEF PLAYER_SCREEN_Y    EQU 72   ; Center of screen Y (144 / 2)
DEF PLAYER_SPEED       EQU 2    ; Pixels per frame movement speed
DEF PLAYER_ANIM_SPEED  EQU 10   ; Animation speed (higher = slower)