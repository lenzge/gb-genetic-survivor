

SECTION "PlayerCode", ROM0

init_player_sprite:
    ; Player sprite: skip Y/X, set tile index and attributes
    inc hl              ; Skip Y position (OAM byte 0)
    inc hl              ; Skip X position (OAM byte 1)
    ld a, 1             ; Player tile index
    ld [hli], a         
    ld a, 0             ; Attributes (palette, priority, flip)
    ld [hli], a  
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
    ld [hl], a          ; Save High Byte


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
    
    jr .end_move


; --- DOWN ---
    .check_down:
    ld a, [wCurKeys]
    and PADF_DOWN
    jr z, .end_move

    .down:
    ld hl, wPlayerY
    ld a, [hl]
    add PLAYER_SPEED
    ld [hl], a
    
    inc hl              ; High Byte adjustment
    ld a, [hl]
    adc 0
    ld [hl], a

    .end_move:

    ret


draw_player:
    ; The player is always in the center of the screen.
    ; We just write the fixed constants to OAM.
    ; The illusion of movement comes from moving the Camera (Background)

    ; Update only Y/X (first 2 Bytes from sprite #0)
    ; Tile/Attr-Bytes (3. und 4.) stay untouched
    ; Use PUSH/POP, to not increment HL
    
    ld a, PLAYER_SCREEN_Y           ; Fixed Y position (e.g. 72 + 16)
    ld [hl], a                      ; Write Y
    
    inc hl                          ; HL points now to Byte 1 (X)
    
    ld a, PLAYER_SCREEN_X           ; Fixed X position (e.g. 80 + 8)
    ld [hl], a                      ; Write X
    
    dec hl                          ; Return HL to start of sprite struct
    
    ret