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
    ld [wPlayerAnimFrame], a    ; Start at Frame 0
    ld a, PLAYER_ANIM_SPEED
    ld [wPlayerAnimTimer], a    ; Init Timer
    ret


update_player:
    ; This function updates the 16-bit WORLD coordinates based on input

; --- LEFT ---
    ld a, [wCurKeys]
    and PADF_LEFT
    jr z, .check_right

    .left:
    ld hl, wPlayerX
    ld a, [hl]          ; Load Low Byte
    sub PLAYER_SPEED    ; Subtract speed
    ld [hl], a          ; Save Low Byte
    
    inc hl              ; Move to High Byte
    ld a, [hl]
    sbc 0               ; Subtract 0 + Carry (Borrow) from High Byte
    ld [hl], a          ; Save High Byte
    

    ; --- Save facing direction (Flip on) ---
    ld a, OAMF_XFLIP    ; Set Bit 5 ($20)
    ld [wPlayerFacing], a
    
    jr .check_up


; --- RIGHT ---
    .check_right:
    ld a, [wCurKeys]
    and PADF_RIGHT
    jr z, .check_up

    .right:
    ld hl, wPlayerX
    ld a, [hl]          ; Load Low Byte
    add PLAYER_SPEED    ; Add speed
    ld [hl], a          ; Save Low Byte
    
    inc hl              ; Move to High Byte
    ld a, [hl]
    adc 0               ; Add 0 + Carry to High Byte
    ld [hl], a


    ; --- Save facing direction (Flip off) ---
    xor a               ; Set to 0
    ld [wPlayerFacing], a


; --- UP ---
    .check_up:
    ld a, [wCurKeys]
    and PADF_UP
    jr z, .check_down

    .up:
    ld hl, wPlayerY
    ld a, [hl]
    sub PLAYER_SPEED
    ld [hl], a
    
    inc hl              ; High Byte adjustment
    ld a, [hl]
    sbc 0
    ld [hl], a
    
    jr .anim_logic      ; --- Jump to animation instead of .end_move


; --- DOWN ---
    .check_down:
    ld a, [wCurKeys]
    and PADF_DOWN
    jr z, .anim_logic   ; --- Jump to animation instead of .end_move

    .down:
    ld hl, wPlayerY
    ld a, [hl]
    add PLAYER_SPEED
    ld [hl], a
    
    inc hl              ; High Byte adjustment
    ld a, [hl]
    adc 0
    ld [hl], a


; --- ANIMATION LOGIC ---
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
    ld a, PLAYER_ANIM_SPEED     ; Speed (Frames until switch)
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
    ld a, PLAYER_SCREEN_Y + 16      ; Fixed Y position (72 + 16 hardware offset)
    ld [hli], a                     ; Write Y + Auto-inc HL
    
    ld a, PLAYER_SCREEN_X + 8       ; Fixed X position (80 + 8 hardware offset)
    ld [hli], a                     ; Write X + Auto-inc HL
    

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