SECTION "PlayerCode", ROM0

init_player_sprite:
; Player sprite: skip Y/X, set tile index and attributes
    ld hl, _OAMRAM          ; (Ensure HL is at start)
    inc hl                  ; Skip Y position (OAM byte 0)
    inc hl                  ; Skip X position (OAM byte 1)
    ld a, 1                 ; Player tile index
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
    ; This function updates the 16-bit WORLD coordinates based on input

    ; ==============================================================================
    ; 1. DIRECTION CALCULATION (Visuals)
    ; Determines wPlayerDir (0-7) and wPlayerFacing (Flip) for sprites
    ; We do this EVERY frame for responsive turning, even if movement is delayed.
    ; ==============================================================================
    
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


    ; ==============================================================================
    ; 2. SPEED THROTTLE CHECK (New: Frame Skip Logic)
    ; Only move if Timer == 0
    ; ==============================================================================
    .check_move_timer:
    ld hl, wPlayerMoveTimer
    ld a, [hl]
    and a               ; Check if 0
    jr z, .do_move_logic
    
    ; If Timer > 0: Wait this frame
    dec [hl]            ; Decrement timer
    jr .anim_logic      ; Skip physics, but still do animation logic

    .do_move_logic:
    ; Reset Timer for next wait cycle
    ld a, PLAYER_MOVE_DELAY
    ld [hl], a


    ; ==============================================================================
    ; 3. MOVEMENT LOGIC (Coordinates)
    ; Updates wPlayerY and wPlayerX using simple Integer Math (Fast)
    ; ==============================================================================
    ld a, [wCurKeys]
    ld b, a

    ; --- UP ---
    bit PADB_UP, b
    jr z, .move_down
    
    ; Subtraction 16-bit: PlayerY - 1
    ld hl, wPlayerY
    ld a, [hl]
    sub 1           ; Low Byte - 1
    ld [hli], a     ; Save & Inc HL to High Byte
    ld a, [hl]
    sbc 0           ; High Byte - Carry
    ld [hl], a


    ; --- DOWN ---
    .move_down:
    bit PADB_DOWN, b
    jr z, .move_left
    
    ; Addition 16-bit: PlayerY + 1
    ld hl, wPlayerY
    ld a, [hl]
    add 1
    ld [hli], a
    ld a, [hl]
    adc 0
    ld [hl], a


    ; --- LEFT ---
    .move_left:
    bit PADB_LEFT, b
    jr z, .move_right

    ; Subtraction 16-bit: PlayerX - 1
    ld hl, wPlayerX
    ld a, [hl]
    sub 1
    ld [hli], a
    ld a, [hl]
    sbc 0
    ld [hl], a


    ; --- RIGHT ---
    .move_right:
    bit PADB_RIGHT, b
    jr z, .anim_logic

    ; Addition 16-bit: PlayerX + 1
    ld hl, wPlayerX
    ld a, [hl]
    add 1
    ld [hli], a
    ld a, [hl]
    adc 0
    ld [hl], a


    ; ==============================================================================
    ; 3. ANIMATION LOGIC
    ; Toggles walking frames
    ; ==============================================================================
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
    ; The player is always in the center of the screen.
    ; We just write the fixed constants to OAM.
    ; The illusion of movement comes from moving the Camera (Background)

    ld hl, _OAMRAM                  ; Start OAM

    ; Update only Y/X (first 2 Bytes from sprite #0)
    ; with CORRECTED OAM Coordinates
    ld a, PLAYER_RENDER_Y           ; Use the calculated OAM Y (84)
    ld [hli], a                     ; Write Y
    
    ld a, PLAYER_RENDER_X           ; Use the calculated OAM X (84)
    ld [hli], a                     ; Write X
    

; --- Tile and Attributes must be updated now ---

    ; Calculate Tile ID (Base 1 + Frame Offset)
    ld a, 1                     ; Base Tile
    ld b, a
    ld a, [wPlayerAnimFrame]
    add b                       ; 1 + 0 or 1 + 1
    ld [hli], a                 ; Write Tile Index + Auto-inc HL

    ; Write Attributes (with facing direction)
    ld a, [wPlayerFacing]       ; Load $00 (Right) or $20 (Left Flip)
    ld [hl], a                  ; Write Attributes

    ret



player_tile_start:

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