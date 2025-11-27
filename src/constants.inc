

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
DEF PLAYER_SCREEN_X    EQU 80   ; Center of screen X (160 / 2)
DEF PLAYER_SCREEN_Y    EQU 72   ; Center of screen Y (144 / 2)
DEF PLAYER_SPEED       EQU 2    ; Pixels per frame movement speed
DEF PLAYER_ANIM_SPEED  EQU 10   ; Animation speed (higher = slower)