
SECTION "EnemyCode", ROM0

initEnemies:
    ld hl, EnemyData            ; address of EnemyData
    ld b, ENEMY_COUNT           ; number of enemies
.init_loop:
    ; The position is very concentrated in the corners, but this is ok for now (maybe interesting for the game anyways?)
    ; --- Y-Position (16-159, fully visible) ---
    call Random8                ; a = random value 0–255
    and $8F                     ; Mask to 0-143
    add a, 16                   ; Add offset: 16-159
    cp 155                      ; Check if >= 155
    jr c, .y_ok                 ; If < 155, OK
    sub 4                       ; Fix because of sprite size (8 pixels)
.y_ok:
    ld [hl], a                  ; Store Y in byte 0 of the enemy
    inc hl                      ; Move to the next byte

    ; --- X-Position (8-167, fully visible) ---
    call Random8                ; a = random value 0–255
    and $9F                     ; Mask to 0-159
    add a, 8                    ; Add offset: 8-167
    cp 164                      ; Check if >= 164
    jr c, .x_ok                 ; If < 164, OK
    sub 4                       ; Fix because of sprite size (8 pixels)
.x_ok:
    ld [hl], a                  ; Store X in byte 1 of the enemy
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

    dec b
    jr nz, .init_loop           ; If more enemies, repeat

    ret

UpdateEnemies:
    ret


