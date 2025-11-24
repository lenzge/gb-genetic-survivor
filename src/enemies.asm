

SECTION "EnemyCode", ROM0

init_enemies:
; Init enemies randomly in around the player
    ld de, EnemyData    ; Pointer to start of enemy memory    
    ld b, ENEMY_COUNT   ; Loop counter       

    .init_loop:
    push bc             ; Save loop counter                 

; --- Y-Position ---
    ; Spawn inside visible screen vertically:
    ; spawnY = (PlayerWorldY - PLAYER_SCREEN_Y) + Random(0..143)
    ; This equals CameraY + Random, but camera isn't initialized yet
    ld hl, wPlayerY
    ld a, [hl+]             ; Player Y low
    ld h, [hl]              ; Player Y high
    ld l, a                 ; HL = PlayerY (16-bit)
    
    ; Subtract PLAYER_SCREEN_Y (72) from HL
    ld a, l
    sub PLAYER_SCREEN_Y
    ld l, a
    ld a, h
    sbc 0
    ld h, a

    call Random8
    and $8F                 ; limit to 0..143 (acceptable quick bound)
    ld c, a                 ; c = random

    ld a, l
    add c                   ; add random to low
    ld l, a
    ld a, h
    adc 0                   ; add carry to high
    ld h, a

    ld a, l
    ld [de], a              ; Store Y Low
    inc de
    ld a, h
    ld [de], a              ; Store Y High
    inc de

; --- X-Position ---
    ; spawnX = (PlayerWorldX - PLAYER_SCREEN_X) + Random(0..159)
    ; This equals CameraX + Random, but camera isn't initialized yet
    ld hl, wPlayerX
    ld a, [hl+]             ; Player X low
    ld h, [hl]              ; Player X high
    ld l, a                 ; HL = PlayerX (16-bit)
    
    ; Subtract PLAYER_SCREEN_X (80) from HL
    ld a, l
    sub PLAYER_SCREEN_X
    ld l, a
    ld a, h
    sbc 0
    ld h, a

    call Random8
    and $9F                 ; limit to 0..159
    ld c, a

    ld a, l
    add c
    ld l, a
    ld a, h
    adc 0
    ld h, a

    ld a, l
    ld [de], a              ; Store X Low
    inc de
    ld a, h
    ld [de], a              ; Store X High
    inc de

; --- Parameter ---
    ; Initialize random AI parameters
    ld c, ENEMY_PARAM_COUNT 
    .param_loop:
    call Random4
    ld [de], a
    inc de
    dec c
    jr nz, .param_loop
    
    xor a                   
    ld [de], a              ; Status = 0 (Alive/Active)
    inc de

    pop bc              ; Restore loop counter           
    dec b
    jr nz, .init_loop       
    ret



update_enemies:
; [Logic temporarily disabled]
    ; This section normally handles moving the enemy within the 16-bit world.
    ; It would use 16-bit math (ADD/ADC, SUB/SBC) on the World Coordinates.

    /* ld de, EnemyData
    ld c, ENEMY_COUNT

.loop:
    push bc             ; Save counter


    ; --- Y axis ---

    ;; 1. Compare High-Bytes
    inc de              ; Point on Y High
    ld a, [de]          ; Load Y High
    dec de              ; Back to Y Low

    ld b, a             ; Enemy Y High in B
    ld a, [wPlayerY+1]  ; Player Y High
    cp b
    jr c, .move_up
    jr nz, .move_down

    ;; 2. Compare Low-Bytes
    ld a, [de]          ; Enemy Y Low
    ld b, a
    ld a, [wPlayerY]    ; Player Y Low
    cp b
    jr c, .move_up
    jr z, .check_x

.move_down:
    ld a, [de]          ; Load Y Low
    add 1
    ld [de], a
    inc de
    ld a, [de]          ; Load Y High
    adc 0
    ld [de], a
    dec de
    jr .check_x

.move_up:
    ld a, [de]
    sub 1
    ld [de], a
    inc de
    ld a, [de]
    sbc 0
    ld [de], a
    dec de
    jr .check_x

.check_x:
    ;; Move pointer to X Low (byte 2)
    inc de
    inc de


    ; --- X axis ---

    ;; 1. Compare High-Bytes
    inc de
    ld a, [de]
    dec de

    ld b, a
    ld a, [wPlayerX+1]
    cp b
    jr c, .move_left
    jr nz, .move_right

    ;; 2. Compare Low-Bytes
    ld a, [de]
    ld b, a
    ld a, [wPlayerX]
    cp b
    jr c, .move_left
    jr z, .next_enemy

.move_right:
    ld a, [de]
    add 1
    ld [de], a
    inc de
    ld a, [de]
    adc 0
    ld [de], a
    dec de
    jr .next_enemy

.move_left:
    ld a, [de]
    sub 1
    ld [de], a
    inc de
    ld a, [de]
    sbc 0
    ld [de], a
    dec de
    jr .next_enemy

.next_enemy:
    ;; DE points to X Low jump the rest
    inc de              ; X High
    inc de              ; Start Params

    push hl
    ld h, d
    ld l, e
    ld bc, ENEMY_PARAM_COUNT + 1
    add hl, bc
    ld d, h
    ld e, l
    pop hl

    pop bc
    dec c
    jp nz, .loop */

    ret


init_enemy_sprites:
    ; Initialize the visual attributes in OAM (Shadow OAM)
    ; We do NOT set X/Y here, because those are calculated every frame in draw_enemies
    ld de, EnemyData
    ld b, ENEMY_COUNT
    .init_enemy_sprite:
    inc hl              ; Skip OAM Byte 0 (Y)
    inc hl              ; Skip OAM Byte 1 (X)
    ld a, 0             
    ld [hli], a         ; Set Tile Index (Byte 2)
    ld [hli], a         ; Set Attributes (Byte 3)
    
; Calculate pointer to next enemy struct    
    ld a, ENEMY_PARAM_COUNT + 1 
    add a, e            
    ld e, a             
    jr nc, .no_carry    
    inc d               
    .no_carry:
    dec b
    jr nz, .init_enemy_sprite
    ret


; -----------------------------------------------------------------
; Draw_enemies
; Converts World Coordinates (16-bit) to Screen Coordinates (8-bit)
; Also handles "Culling" (Hiding sprites that are off-screen) **Look up Wiki for more Info**
; -----------------------------------------------------------------
draw_enemies:
    ld de, EnemyData    ; Source: Logic Data
    ld hl, _OAMRAM + 4  ; Dest: Shadow OAM (Start at sprite #1, #0 is player)
    ld c, ENEMY_COUNT   

    .draw_loop:
    push bc             ; Save Loop Counter
    push hl             ; Save OAM Pointer


;--- Y Calculation ---

; Formula: ScreenY = (EnemyWorldY - CameraY) + HardwareOffsetScreenY = (EnemyWorldY - CameraY) + 16   
    ld a, [de]          ; Load Enemy Y Low
    ld b, a
    inc de
    ld a, [de]          ; Load Enemy Y High
    ld h, a
    inc de              ; DE points now on X Low (Byte 2)

; Subtraction: EnemyY - CameraY
    ld a, [wCameraY]    ; Cam Y Low
    ld l, a
    ld a, b
    sub l
    ld b, a             ; B = Diff Low Byte

    ld a, [wCameraY+1]  ; Cam Y High
    ld l, a
    ld a, h
    sbc l               ; A = Diff High Byte


; --- GHOSTING CHECK (Y) --- **Look up Wiki for more Info**
    ; If the enemy is truly on screen, the distance to the camera must be small (< 255).
    ; Therefore, the High Byte of the difference (A) MUST be 0.
    ; If A != 0, the enemy is screens away (or negative direction).
    or a                ; checks if A == 0
    jr nz, .hide_y      ; If A != 0, enemy is too far -> Hide

    ; Add Offset +16 (Only if High Byte == 0)
    ld a, b
    add 16              ; Add Offset
    ld b, a             ; B is now the candidate Screen Y
    

; --- BOTTOM BOUNDARY CHECK ---
    ; Screen height is 144. +16 Offset = 160. 
    ; We allow a small buffer, but if > 176, it's off the bottom.
    ld a, b
    cp 176              ; everything over 176 is outside off bottom
    jr nc, .hide_y      ; if B >= 176 -> hide


; --- X CALCULATION ---
    ; Formula: ScreenX = (EnemyWorldX - CameraX) + HardwareOffset (8)

    ld a, [de]          ; Enemy X Low
    ld h, a
    inc de              ; DE points now on X High (byte 3)
    ld a, [de]          ; Enemy X High
    
    push bc             ; Save calculated Y (in B) to stack
    
    ld b, a             ; B = Enemy X High
    ld a, [wCameraX]
    ld l, a
    ld a, h
    sub l
    ld h, a             ; H = Diff Low
    
    ld a, [wCameraX+1]
    ld l, a
    ld a, b
    sbc l               ; A = Diff High


; --- GHOSTING CHECK (Y) ---
    ; Same logic: High Byte of difference MUST be 0

    or a                ; Checks if A == 0
    jr nz, .hide_x_pop  ; If not 0 -> hide
    

; Add Offset +8 (only if High Byte == 0)
    ld a, h
    add 8               ; Offset
    ld h, a             ; H is now Screen X

    
; --- RIGHT BOUNDARY CHECK ---
    ; Screen width 160 + 8 Offset = 168 + Buffer = 176
    ld a, h
    cp 176              ; Screen Width 160 + Buffer
    jr nc, .hide_x_pop


; --- DRAW ---
    pop bc              ; Restore Y (B) from Stack
    ld c, h             ; Copy X (H) to C
    pop hl              ; Restore OAM Pointer
    
    ld a, b             ; Write Y to OAM
    ld [hli], a
    ld a, c             ; Write X to OAM
    
    ld [hli], a
    ld a, 0             ; Tile
    ld [hli], a
    ld a, 0             ; Attr
    ld [hli], a
    
    jr .advance_ptr


; --- Pointer correction ---
    ; Pointer Correction: We jumped out early, so DE is at "X Low"
    ; We need to align DE to "X High" to continue correctly
    .hide_y:
    inc de              ; jump X Low -> point on X High
    jr .hide


; Stack Clean: We pushed Y (B) but jumped out. Pop it    
    .hide_x_pop:
    pop bc              ; clean up stack (Y)
    ; DE points already to X High, do nothing


; To hide a sprite, set Y=0.    
    .hide:
    pop hl              ; Restore OAM Pointer
    xor a
    ld [hli], a         ; Y=0 (Hide)
    ld [hli], a         ; X
    ld [hli], a         ; Tile
    ld [hli], a         ; Attr


; Prepare DE for next enemy
    ; DE currently points to X High (Byte 3)
    .advance_ptr:
    inc de              ; points to Start Params (Byte 4)


; Skip Parameters and Status    
    push hl
    ld h, d
    ld l, e
    ld bc, ENEMY_PARAM_COUNT + 1 ; Params + Status
    add hl, bc
    ld d, h
    ld e, l
    pop hl
    
    pop bc              ; Restore Loop Counter
    dec c
    jp nz, .draw_loop
    ret