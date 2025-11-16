SECTION "EnemyCode", ROM0

init_enemies:
    ld hl, EnemyData            ; address of EnemyData
    ld b, ENEMY_COUNT           ; number of enemies
.init_loop:
    ; The position is very concentrated in the corners, but this is ok for now (maybe interesting for the game anyways?)
    ; --- Y-Position (16-159, fully visible) ---
    call Random8                ; a = random value 0–255
                                ; only mask if over 159?
    and $8F                     ; Mask to 0-143
    add a, 16                   ; Add offset: 16-159
    cp 155                      ; Check if >= 155
    jr c, .y_ok                 ; If < 155, OK
    sub 4                       ; Fix because of sprite size (8 pixels)
.y_ok:
    sub a, PLAYER_SCREEN_Y      ; Recalculate to camera-relative (so that enemies spawn within the visible area around the player)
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
    sub a, PLAYER_SCREEN_X      ; Recalculate to camera-relative (so that enemies spawn within the visible area around the player)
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

update_enemies:
    ret

init_enemy_sprites:
; Enemy sprites: skip Y/X, set tile index and attributes
    ld de, EnemyData
    ld b, ENEMY_COUNT
.init_enemy_sprite:
    inc hl              ; skip Y position
    inc hl              ; skip X position
    ld a, 0             ; enemy tile index
    ld [hli], a         
    ld [hli], a         ; attributes
    ; Skip over the parameter bytes (ENEMY_PARAM_COUNT) and status byte
    ld a, ENEMY_PARAM_COUNT + 1  ; parameters + status byte
    add a, e          ; Add to E (low byte of DE)
    ld e, a           ; Store back in E
    jr nc, .no_carry  ; If no carry, skip
    inc d             ; If carry, increment D (high byte)
.no_carry:
    dec b
    jr nz, .init_enemy_sprite

    ret

draw_enemies:
    ; update enemy positions
    ; Draw an objects (enemy) in OAM RAM
    
    ld de, EnemyData
    ld c, ENEMY_COUNT
.draw_enemy:
    ; Read Y position from EnemyData
    ld a, [de]          ; Y position from enemy data
    inc de
    ; subtract camera_y → screen_y
    ld b, a
    ld a, [wCameraY]
    cpl
    inc a
    add b               ; A = world_y - camera_y
    ld [hli], a         ; write Y position to OAM
    
    ; Read X position from EnemyData
    ld a, [de]          ; X position from enemy data
    inc de
    ld b, a
    ld a, [wCameraX]
    cpl
    inc a
    add b               ; A = world_x - camera_x
    ld [hli], a         ; write X position to OAM
    
    ; Skip tile index and attributes in OAM (already set during init)
    inc hl
    inc hl
    
    ; Skip over the parameter bytes (ENEMY_PARAM_COUNT) and status byte in EnemyData
    ld a, ENEMY_PARAM_COUNT + 1  ; parameters + status byte
    add a, e          ; Add to E (low byte of DE)
    ld e, a           ; Store back in E
    jr nc, .no_carry  ; If no carry, skip
    inc d             ; If carry, increment D (high byte)
.no_carry:
    dec c
    jr nz, .draw_enemy

    ret



