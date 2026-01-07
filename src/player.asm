SECTION "PlayerCode", ROM0

init_player_sprite:
; Player sprite: skip Y/X, set tile index and attributes
    ld hl, _OAMRAM          ; (Ensure HL is at start)
    inc hl                  ; Skip Y position (OAM byte 0)
    inc hl                  ; Skip X position (OAM byte 1)
    ld a, 16                ; Player tile index (Starts at Tile 16)
    ld [hli], a        
    ld a, 0                 ; Attributes (palette, priority, flip)
    ld [hli], a  

; --- Initialize variables ---
    xor a
    ld [wPlayerFacing], a       ; Start facing Right (0)
    ld [wPlayerDir], a
    ld [wPlayerAnimFrame], a    ; Start at Frame 0
    ld [wPlayerMoveTimer], a    ; Reset Move Timer (Move instantly)
    
    ld a, PLAYER_MOVE_ANIM_SPEED
    ld [wPlayerAnimTimer], a    ; Init Timer
    ret


update_player:
; ======================================================================================================
    ; This function updates the 16-bit WORLD coordinates based on input

    ; --- 1. DIRECTION CALCULATION (Visuals) -----------------------------------------------------------
    ; Determines wPlayerDir (0-7) and wPlayerFacing (Flip) for sprites
    ; We do this EVERY frame for responsive turning, even if movement is delayed.
    ld a, [wCurKeys]
    and PADF_LEFT | PADF_RIGHT | PADF_UP | PADF_DOWN
    jp z, .anim_logic   ; If no movement keys, skip logic

    ld a, [wCurKeys]
    ld b, a             ; Store keys in B

    ; --- UP Check ---
    bit PADB_UP, b
    jr z, .check_down_dir
    
    bit PADB_RIGHT, b
    jr nz, .dir_up_right
    bit PADB_LEFT, b
    jr nz, .dir_up_left
    ld a, DIR_UP
    jr .save_dir

.dir_up_right:
    ld a, DIR_RIGHT_UP
    jr .save_dir
    .dir_up_left:
    ld a, DIR_LEFT_UP
    jr .save_dir

    ; --- DOWN Check ---
.check_down_dir:
    bit PADB_DOWN, b
    jr z, .check_horizontal_dir
    
    bit PADB_RIGHT, b
    jr nz, .dir_down_right
    bit PADB_LEFT, b
    jr nz, .dir_down_left
    ld a, DIR_DOWN
    jr .save_dir

.dir_down_right:
    ld a, DIR_RIGHT_DOWN
    jr .save_dir

.dir_down_left:
    ld a, DIR_LEFT_DOWN
    jr .save_dir

    ; --- HORIZONTAL Check ---
.check_horizontal_dir:
    bit PADB_LEFT, b
    jr nz, .dir_left
    ; Must be Right
    ld a, DIR_RIGHT
    jr .save_dir

.dir_left:
    ld a, DIR_LEFT
    
.save_dir:
    ld [wPlayerDir], a
    
    ; Update wPlayerFacing (Standard Flip)
    ; If Direction is Left, LeftUp, or LeftDown -> Set Flip
    cp DIR_LEFT
    jr z, .set_flip
    cp DIR_LEFT_UP
    jr z, .set_flip
    cp DIR_LEFT_DOWN
    jr z, .set_flip
    
    xor a
    ld [wPlayerFacing], a
    jr .check_move_timer

.set_flip:
    ld a, OAMF_XFLIP
    ld [wPlayerFacing], a


    ; --- 2. SPEED THROTTLE CHECK (New: Frame Skip Logic) ----------------------------------------------
    ; Only move if Timer == 0
.check_move_timer:
    ld hl, wPlayerMoveTimer
    ld a, [hl]
    and a               ; Check if 0
    jr nz, .wait_frame  ; If Timer > 0: Wait

    
    ; --- DIAGONAL CORRECTION ---
    ; Ceck if moving diagonal (Values 1, 3, 5, 7 are odd)
    ld a, [wPlayerDir]
    and 1                ; Check Bit 0 (0=even/orthogonal, 1=odd/diagonal)
    jr z, .do_move_logic ; If 0 (even), normale movement

    ; Diagonal -> check counter
    ld a, [wPlayerDiagCounter]
    inc a
    ld [wPlayerDiagCounter], a
    
    cp 3                 ; Skip every 3rd Frame
    jr c, .do_move_logic ; If < 3, move

    ; Skip
    xor a
    ld [wPlayerDiagCounter], a  ; Reset Counter
    jr .anim_logic              ; Jump Physics, but let Animation move on

.wait_frame:
    dec [hl]            ; Decrement timer
    jr .anim_logic      

.do_move_logic:
    ; Reset Timer for next wait cycle
    ; OLD: ld a, PLAYER_MOVE_DELAY
    
    ; Use Variable
    ld a, [wPlayerMoveDelay] 
    ld [hl], a


    ; --- 3. MOVEMENT LOGIC (Coordinates) --------------------------------------------------------------
    ; Updates wPlayerY and wPlayerX using Dynamic Step Size (Boost)
    ld a, [wCurKeys]
    ld b, a
    
    ; --- STEP SIZE CALCULATION ---
    ld c, 1                 ; Default: 1 Pixel (Base Speed)

    ld a, [wPlayerBoostThreshold]
    and a                   ; Is Boost activated (> 0)?
    jr z, .apply_move       ; If 0, stay at Step 1

    ; Increment Timer
    ld hl, wPlayerBoostTimer
    inc [hl]
    
    ; Check if Timer >= Threshold
    ld a, [hl]
    push hl                 ; Save pointer (wPlayerBoostTimer)
    ld hl, wPlayerBoostThreshold
    cp [hl]                 ; Compare Timer with Threshold
    pop hl                  ; Restore pointer
    jr c, .apply_move       ; If Timer < Threshold, move normally

    ; TRIGGER BOOST!
    ld c, 2                 ; Set step size to 2 for this frame
    xor a
    ld [hl], a              ; Reset Timer

.apply_move:
    ; From here on, C is either 1 or 2.

    ; --- UP ---
    bit PADB_UP, b
    jr z, .move_down
    
    ld hl, wPlayerY
    ld a, [hl]
    sub c           ; Low Byte - C
    ld [hli], a
    ld a, [hl]
    sbc 0
    ld [hl], a

    ; --- DOWN ---
.move_down:
    bit PADB_DOWN, b
    jr z, .move_left
    
    ld hl, wPlayerY
    ld a, [hl]
    add c           ; Low Byte + C
    ld [hli], a
    ld a, [hl]
    adc 0
    ld [hl], a

    ; --- LEFT ---
.move_left:
    bit PADB_LEFT, b
    jr z, .move_right

    ld hl, wPlayerX
    ld a, [hl]
    sub c           ; Low Byte - C
    ld [hli], a
    ld a, [hl]
    sbc 0
    ld [hl], a

    ; --- RIGHT ---
.move_right:
    bit PADB_RIGHT, b
    jr z, .anim_logic

    ld hl, wPlayerX
    ld a, [hl]
    add c           ; Low Byte + C
    ld [hli], a
    ld a, [hl]
    adc 0
    ld [hl], a



    ; --- 3. ANIMATION LOGIC ---------------------------------------------------------------------------
    ; Toggles walking frames
.anim_logic:
    ; Check if any movement key is pressed
    ld a, [wCurKeys]
    and PADF_LEFT | PADF_RIGHT | PADF_UP | PADF_DOWN
    jr z, .reset_anim           ; If no key pressed: Reset animation

    ; Timer Logic
    ld a, [wPlayerAnimTimer]
    dec a
    ld [wPlayerAnimTimer], a
    jr nz, .end_update          ; If timer not 0, done

    ; Reset Timer & Frame Switch
    ld a, PLAYER_MOVE_ANIM_SPEED     ; Speed (Frames until switch)
    ld [wPlayerAnimTimer], a
    
    ld a, [wPlayerAnimFrame]
    xor 1                       ; Toggle 0 <-> 1
    ld [wPlayerAnimFrame], a
    jr .end_update

.reset_anim:
    xor a
    ld [wPlayerAnimFrame], a    ; Always Frame 0 when standing
    ld a, 1
    ld [wPlayerAnimTimer], a    ; Set timer close to 0

    .end_update:

    ret


draw_player:
; ======================================================================================================
    ; --- Blink Check (Invincibility) ---
    ld a, [wPlayerInvTimer]
    and %00000100           ; Check Bit 2 for blink frequency
    jr z, .draw_normally    ; If 0, draw normally
    
    ; --- FIX: We must actively hide the sprite ---
    ld hl, _OAMRAM          ; Start OAM
    xor a                   ; A = 0
    ld [hli], a             ; Y = 0 (Hides Sprite)
    ld [hli], a             ; X = 0
    ret                     ; Done for this frame

.draw_normally:
    ld hl, _OAMRAM          ; Start OAM

    ; Update Y/X with corrected values
    ld a, PLAYER_RENDER_Y
    ld [hli], a             ; Write Y
    
    ld a, PLAYER_RENDER_X
    ld [hli], a             ; Write X
    
    ; Tile & Attribute
    ld a, 16                ; Base Tile (Starts at 16)
    ld b, a
    ld a, [wPlayerAnimFrame]
    add b
    ld [hli], a             ; Write Tile Index
    
    ld a, [wPlayerFacing]
    ld [hl], a              ; Write Attributes

    ret




; Checks collision between Player and ALL enemies
check_player_collision:
; ======================================================================================================
    ; 1. Check Invincibility
    ld a, [wPlayerInvTimer]
    and a
    jr z, .check_enemies    ; If 0, check for collisions
    
    dec a                   ; Else decrement timer
    ld [wPlayerInvTimer], a
    ret                     ; And exit (no damage possible)

.check_enemies:
    ld hl, wEnemyData       ; Start of enemy data
    ld b, ENEMY_COUNT       ; Loop Counter

.loop:
    push bc                 ; Save Counter
    push hl                 ; Save pointer to current enemy (Start)

    ; --- Is Enemy Alive? (Offset 6) ---
    ld bc, OFF_ENEMY_CURRENT_HP
    add hl, bc
    ld a, [hl]
    or a
    jr z, .next_enemy       ; If HP 0, enemy is dead -> continue

    ; --- Restore Enemy Pointer (Set to Start) ---
    pop hl
    push hl


    ; --- BOX COLLISION CHECK --------------------------------------------------------------------------
    ; We use simple 8-Bit distance (sufficient for hitbox)

    ; --- Y Check ---
    ; HL points to Y Low
    ld a, [hli]             ; Load Enemy Y, HL moves to Enemy Y High
    ld c, a                 ; C = Enemy Y
    inc hl                  ; Skip Y High

    ld a, [wPlayerY]        ; Player Y
    sub c                   ; Player - Enemy
    
    ; Calculate Absolute Value
    bit 7, a
    jr z, .y_pos
    cpl                     ; Invert
    inc a                   ; +1 (Two's complement)

.y_pos:
    cp PLAYER_HITBOX_SIZE   ; Is distance < Hitbox?
    jr nc, .next_enemy      ; If >= Hitbox, no hit -> continue

    ; --- X Check ---
    ; HL points to X Low now
    ld a, [hli]             ; Load Enemy X
    ld c, a
    
    ld a, [wPlayerX]
    sub c                   
    
    bit 7, a
    jr z, .x_pos
    cpl
    inc a

.x_pos:
    cp PLAYER_HITBOX_SIZE
    jr nc, .next_enemy


    ; --- HIT! -----------------------------------------------------------------------------------------
    ; We collided. Pointer HL is somewhere at X High.
    ; We need the pointer to the "Damage Gene" of this enemy.
    ; Retrieve pointer from stack (Enemy Start)
    pop hl 
    push hl 

    ; Go to Damage Gene (Offset 11)
    ld bc, OFF_ENEMY_GENE_DAMAGE
    add hl, bc
    ld a, [hl]              ; Load enemy damage
    ld e, a                 ; Store damage in E

    ; --- UPDATE FITNESS: DAMAGE DEALT ---
    ; Retrieve Enemy Pointer Start from Stack
    pop hl
    push hl                 ; Save Ptr
    ld bc, OFF_ENEMY_FIT
    add hl, bc              ; HL = Ptr + 17 -> Fitness Low Byte
    
    ld a, [hl]              ; Load Low
    add e                   ; Add Damage
    ld [hli], a             ; Store Low, Inc HL
    
    ld a, [hl]              ; Load High
    adc 0                   ; Add Carry
    ld [hl], a              ; Store High
    
    ; --- Apply Damage ---
    ld a, [wPlayerHP]
    sub e                   ; HP - Damage
    jr nc, .hp_ok           ; No Underflow?
    xor a                   ; If HP < 0, set to 0

.hp_ok:
    ld [wPlayerHP], a
    
    ; --- Check Death ---
    and a                   ; Is HP == 0?
    jp z, .game_over        ; YES -> GAME OVER

    ; --- Set Invincibility ---
    ld a, PLAYER_INV_TIME
    ld [wPlayerInvTimer], a

    ; We were hit, break loop (to avoid getting hit 2x in same frame)
    pop hl
    pop bc
    ret


.next_enemy:
    pop hl                  ; Restore Enemy Pointer Start
    ld bc, ENEMY_STRUCT_SIZE
    add hl, bc              ; Jump to next enemy
    
    pop bc                  ; Restore Counter
    dec b
    jp nz, .loop
    ret

    ; --- GAME OVER LOGIC ---
.game_over:
    ; 1. Clean up Stack (Since we come from loops)
    ; We are deeply nested: loop -> check_player_collision -> .game_over
    pop hl
    pop bc
    
    ; 2. CLEAR OAM COMPLETELY (Important!)
    ; We overwrite all 40 sprites with 0 so no "ghosts" remain in the title screen
    ld hl, _OAMRAM
    ld b, 160           ; 40 Sprites * 4 Bytes = 160 Bytes
    xor a               ; A = 0

.clear_oam_loop:
    ld [hli], a         ; Write 0 and increment HL
    dec b
    jr nz, .clear_oam_loop

    ; 3. Change State
    ld a, STATE_TITLE_SCREEN
    ld [wGameState], a

    ; 4. FIX: Initialize Title Screen!
    ; This loads the "PRESS START" tiles and clears the map
    call init_title_screen 

    ; 5. ABORT THE FRAME (Stack Trick)
    ; If we just 'ret' now, we would land back in 'update_gameplay_state'.
    ; It would try to continue (draw enemies etc.), but we just cleared VRAM.
    ; This would cause glitches.
    ;
    ; The Stack currently looks like this:
    ; [Return Address to update_gameplay_state]
    ; [Return Address to main_loop]
    ;
    ; We pop the top address so the next 'ret' takes us
    ; directly to 'main_loop'.
    pop hl  ; Discard return address to update_gameplay_state

    ret     ; Now jumps directly back to main.asm -> main_loop



player_tile_start:
; ======================================================================================================
    player_mage_frame1:
    dw `00033000 
    dw `00333300 
    dw `03333330 
    dw `00311300 
    dw `03111130 
    dw `03222230 
    dw `03222230 
    dw `03300330 
    
    
    player_mage_frame2:
    dw `00333300 
    dw `03333330 
    dw `00311300 
    dw `03111130 
    dw `03222230 
    dw `03211230 
    dw `03322330 
    dw `00333300 
    
player_tile_end: