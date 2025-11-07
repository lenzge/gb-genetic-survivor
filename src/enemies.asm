
SECTION "EnemyCode", ROM0

initEnemies:
    ld hl, EnemyData            ; address of EnemyData
    ld b, ENEMY_COUNT           ; number of enemies
.init_loop:
    ; --- X-Position ---
    call Random8                ; a = random value 0–255 (8-bit)
    ld [hl], a                  ; Store X in byte 0 of the enemy
    inc hl                      ; Move to the next byte
    ; --- Y-Position ---
    call Random8
    ld [hl], a                  ; Store Y in byte 1 of the enemy
    inc hl                      ; Move to the next byte
    ; --- Parameters---
    ld c, ENEMY_PARAM_COUNT     ; Counter for parameters
.param_loop:
    call Random4                ; random value 0–15 (4-bit)
    ld [hl], a                  ; first parameter byte (byte 2)
    inc hl                      ; HL points to the next byte
    dec c
    jr nz, .param_loop
    ; --- Statusbyte ---
    xor a
    ld [hl], a                  ; Status = 0 (inactive / alive flag)
    inc hl                      ; Move to the next byte
    ; --- To the next enemy ---
    ;ld de, ENEMY_STRUCT_SIZE    ; de = size of one enemy struct
    ;add hl, de                  ; Move HL to the next enemy struct
    dec b
    jr nz, .init_loop           ; If more enemies, repeat

    ret

UpdateEnemies:
    ret


