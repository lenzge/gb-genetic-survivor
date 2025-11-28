

; === Enemy data constants ===

DEF ENEMY_COUNT        EQU 8                         ; Number of enemies
DEF ENEMY_PARAM_COUNT  EQU 7                         ; Bytes for AI parameters       
DEF ENEMY_STRUCT_SIZE  EQU (2+2+1+ENEMY_PARAM_COUNT+1) ; Total bytes per enemy in WRAM
                                                     ; Structure: Y (2 bytes), X (2 bytes), Error (1 byte), Params (7 bytes), Status (1 byte)

; === Player data constants ===

DEF PLAYER_STRUCT_SIZE EQU 3    ; Structure: Y, X, Status (can be expanded later)

DEF VISUAL_CENTER_X    EQU 80   ; Logical Center of screen X (160 / 2)
DEF VISUAL_CENTER_Y    EQU 72   ; Logical Center of screen Y (144 / 2)

DEF PLAYER_RENDER_X       EQU 84   ; Hardware Center of screen X --> 80 - 4(Center) + 8 (Hardware Offset)
DEF PLAYER_RENDER_Y       EQU 84   ; Hardware Center of screen Y --> 72 - 4(Center) + 16 (Hardware Offset)

DEF PLAYER_MOVE_SPEED       EQU 1    ; Pixels per frame movement speed
DEF PLAYER_MOVE_ANIM_SPEED  EQU 10   ; Animation speed (higher = slower)

; Directions (Clockwise)
DEF DIR_RIGHT       EQU 0
DEF DIR_RIGHT_UP    EQU 1
DEF DIR_UP          EQU 2
DEF DIR_LEFT_UP     EQU 3
DEF DIR_LEFT        EQU 4
DEF DIR_LEFT_DOWN   EQU 5
DEF DIR_DOWN        EQU 6
DEF DIR_RIGHT_DOWN  EQU 7


; === Weapon constants ===

;DEF WEAPON_COOLDOWN     EQU 60  ; Frames between attacks (1 second)

; Weapon Tiles
DEF WEAPON_TILE_H_BLADE  EQU 7  ; Horizontal blade
DEF WEAPON_TILE_V_BLADE  EQU 8  ; Vertical blade
DEF WEAPON_TILE_D_BLADE  EQU 9  ; Diagonal blade


; AUTO ATTACK CONFIGURATION 
; The swing logic uses the 8 cardinal directions (45 degrees per step).

                                ; 360*  180*  90*
DEF WEAPON_ARC_STEPS    EQU  5  ;   8     5    3
DEF WEAPON_START_OFFSET EQU -2  ;  -4    -2   -1    ; Start 2 directions "back" relative to player facing
                                                    ; e.g. If Player looks Right(0), start Up(2 steps back/CCW)
                                
DEF WEAPON_SWING_SPEED  EQU 5   ; Frames per rotational step (Higher = Slower swing)
DEF WEAPON_REPEAT_DELAY EQU 20  ; Frames to wait before auto-attacking again