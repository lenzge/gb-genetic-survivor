

; === Enemy data constants ===

DEF ENEMY_COUNT        EQU 8                         ; Number of enemies

; --- Enemy Struct Layout ---
; Total Size: 12 Bytes -> using Offsets for readability
DEF OFF_ENEMY_Y        EQU 0 ; Word (2 Bytes)
DEF OFF_ENEMY_X        EQU 2 ; Word (2 Bytes)
DEF OFF_ENEMY_ERROR    EQU 4 ; Byte - Bresenham Error Accumulator
DEF OFF_ENEMY_STATUS   EQU 5 ; Byte - 0=Active, 1=Dead
DEF OFF_ENEMY_STATE    EQU 6 ; Byte - Internal State Timer (not inherited)

; --- Genes (Mutable Parameters) ---
DEF OFF_ENEMY_GENE_TYPE  EQU 7 ; Byte - AI Type (0=Chaser, 1=Orbiter, etc.)
DEF OFF_ENEMY_GENE_SPEED EQU 8 ; Byte - Movement Speed / Frequency
DEF OFF_ENEMY_GENE_A     EQU 9 ; Byte - Context Param A (e.g. Aggro Range)
DEF OFF_ENEMY_GENE_B     EQU 10 ; Byte - Context Param B (e.g. Orbit Radius)
DEF OFF_ENEMY_GENE_C     EQU 11 ; Byte - Context Param C (e.g. ZigZag Width)
; More genes can be added later

DEF ENEMY_STRUCT_SIZE  EQU 12 ; Total bytes per enemy in WRAM

; === Player data constants ===

DEF PLAYER_STRUCT_SIZE EQU 3    ; Structure: Y, X, Status (can be expanded later)

DEF VISUAL_CENTER_X    EQU 80   ; Logical Center of screen X (160 / 2)
DEF VISUAL_CENTER_Y    EQU 72   ; Logical Center of screen Y (144 / 2)

DEF PLAYER_RENDER_X       EQU 84   ; Hardware Center of screen X --> 80 - 4(Center) + 8 (Hardware Offset)
DEF PLAYER_RENDER_Y       EQU 84   ; Hardware Center of screen Y --> 72 - 4(Center) + 16 (Hardware Offset)

DEF PLAYER_MOVE_SPEED       EQU 2    ; Pixels per frame movement speed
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

DEF WEAPON_COOLDOWN     EQU 60  ; Frames between attacks (1 second)
DEF WEAPON_SWING_SPEED  EQU 4   ; Frames per animation step

; Weapon Tiles
DEF WEAPON_TILE_H_BLADE  EQU 7  ; Horizontal blade
DEF WEAPON_TILE_V_BLADE  EQU 8  ; Vertical blade
DEF WEAPON_TILE_D_BLADE  EQU 9  ; Diagonal blade
