


; Enemy data constants
; ======================================================================================================
DEF ENEMY_BASE EQU $C100        ; Reserve memory block for all enemies

DEF ENEMY_COUNT        EQU 8    ; Number of enemies

; --- Enemy Struct Layout ---
; Total Size: 12 Bytes -> using Offsets for readability
DEF OFF_ENEMY_Y        EQU 0 ; Word (2 Bytes)
DEF OFF_ENEMY_X        EQU 2 ; Word (2 Bytes)
DEF OFF_ENEMY_ERROR    EQU 4 ; Byte - Bresenham Error Accumulator
DEF OFF_ENEMY_STATUS   EQU 5 ; Byte - 0=Active, 1=Dead                      --> (TODO: better create dedicated ENEMY_STATE_DEAD=1, ENEMY_STATE_ACTIVE=0)
DEF OFF_ENEMY_STATE    EQU 6 ; Byte - Internal State Timer (not inherited)

DEF ENEMY_STATUS_ACTIVE EQU 0
DEF ENEMY_STATUS_DEAD   EQU 1

; --- Genes (Mutable Parameters) ---
DEF OFF_ENEMY_GENE_TYPE  EQU 7 ; Byte - AI Type (0=Chaser, 1=Orbiter, etc.)
DEF OFF_ENEMY_GENE_SPEED EQU 8 ; Byte - Movement Speed / Frequency
DEF OFF_ENEMY_GENE_A     EQU 9 ; Byte - Context Param A (e.g. Aggro Range)
DEF OFF_ENEMY_GENE_B     EQU 10 ; Byte - Context Param B (e.g. Orbit Radius)
DEF OFF_ENEMY_GENE_C     EQU 11 ; Byte - Context Param C (e.g. ZigZag Width)
; More genes can be added later

DEF ENEMY_STRUCT_SIZE  EQU 12 ; Total bytes per enemy in WRAM



; Player data constants
; ======================================================================================================
DEF PLAYER_STRUCT_SIZE EQU 3    ; Structure: Y, X, Status (can be expanded later)

DEF VISUAL_CENTER_X    EQU 80   ; Logical Center of screen X (160 / 2)
DEF VISUAL_CENTER_Y    EQU 72   ; Logical Center of screen Y (144 / 2)

DEF PLAYER_RENDER_X       EQU 84   ; Hardware Center of screen X --> 80 - 4(Center) + 8 (Hardware Offset)
DEF PLAYER_RENDER_Y       EQU 84   ; Hardware Center of screen Y --> 72 - 4(Center) + 16 (Hardware Offset)

DEF PLAYER_MOVE_SPEED       EQU 2    ; Pixels per frame movement speed
DEF PLAYER_MOVE_ANIM_SPEED  EQU 10   ; Animation speed (higher = slower)

DEF DIR_RIGHT       EQU 0
DEF DIR_RIGHT_UP    EQU 1
DEF DIR_UP          EQU 2
DEF DIR_LEFT_UP     EQU 3
DEF DIR_LEFT        EQU 4
DEF DIR_LEFT_DOWN   EQU 5
DEF DIR_DOWN        EQU 6
DEF DIR_RIGHT_DOWN  EQU 7



; Weapon constants
; ======================================================================================================
; Weapon Tile IDs
DEF WEAPON_TILE_H_BLADE  EQU 7  ; Horizontal blade
DEF WEAPON_TILE_V_BLADE  EQU 8  ; Vertical blade
DEF WEAPON_TILE_D_BLADE  EQU 9  ; Diagonal blade


; Auto Attack Config 
; The swing logic uses the 8 cardinal directions (45 degrees per step)

                                ; 360*  180*  90*
DEF WEAPON_ARC_STEPS    EQU  3  ;   8     5    3
DEF WEAPON_START_OFFSET EQU -1  ;  -4    -2   -1    ; Start 2 directions "back" relative to player facing
                                                    ; e.g. If Player looks Right(0), start Up(2 steps back/CCW)
                                
DEF WEAPON_SWING_SPEED  EQU 5   ; Frames per rotational step (Higher = Slower swing)
DEF WEAPON_REPEAT_DELAY EQU 5   ; Frames to wait before auto-attacking again


DEF WEAPON_WAVE_SPEED    EQU 1   ; Step width in pixel
DEF WEAPON_WAVE_DELAY    EQU 3   ; 0 = fast (each frame), 1 = half (every 2# frame)
DEF WEAPON_WAVE_MAX_DIST EQU 15  ; Reach

; WIP
DEF WEAPON_LVL_90       EQU 0   ;
DEF WEAPON_LVL_180      EQU 1   ; 
DEF WEAPON_LVL_360      EQU 2   ;


; Weapon Width Levels (Number of extra sprite pairs)
DEF WEAPON_WIDTH_1      EQU 0   ; 1 Center
DEF WEAPON_WIDTH_2      EQU 1   ; Center + 1 pair at 4px (Half)
DEF WEAPON_WIDTH_3      EQU 2   ; Center + 1 pair at 4px + 1 pair at 8px (Full)
DEF WEAPON_WIDTH_4      EQU 3   ; ... + 12px
DEF WEAPON_WIDTH_5      EQU 4   ; ... + 16px



; Game States
; ======================================================================================================
DEF STATE_TITLE_SCREEN   EQU 0
DEF STATE_GAMEPLAY       EQU 1

DEF STATE_UPGRADE_SCREEN EQU 2  ; TODO: implement
DEF STATE_CREDITS_SCREEN EQU 3  ; TODO: implement



; Title Screen
; ======================================================================================================
DEF TITLE_BLINK_SPEED EQU 45   ; higher = slower