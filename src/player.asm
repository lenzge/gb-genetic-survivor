SECTION "PlayerCode", ROM0

init_player_sprite:
    ; Player sprite: skip Y/X, set tile index and attributes
    inc hl              ; skip Y position
    inc hl              ; skip X position
    ld a, 1             ; player tile index
    ld [hli], a         
    ld a, 0             ; attributes
    ld [hli], a  

    ret

update_player:
    ; Player movement in world coordinates
.check_left:
    ld a, [wCurKeys] ; wCurKeys holds the current state of the buttons, 0 for pressed, 1 for unpressed
    and a, PADF_LEFT ; Mask out all but the left button
    jp z, .check_right ; If left button is not pressed (-> 1) and operation results in zero, jump to check right button
.left:
    ; world_x -= PLAYER_SPEED
    ld a,[wPlayerX]
    sub PLAYER_SPEED
    ld [wPlayerX],a
    jp .after_move
.check_right:
    ld a, [wCurKeys]
    and a, PADF_RIGHT
    jp z, .check_up
.right:
    ; world_x += PLAYER_SPEED
    ld a,[wPlayerX]
    add PLAYER_SPEED
    ld [wPlayerX],a
.check_up:
    ld a, [wCurKeys]
    and a, PADF_UP
    jp z, .check_down
.up:
    ; world_y -= PLAYER_SPEED
    ld a,[wPlayerY]
    sub PLAYER_SPEED
    ld [wPlayerY],a
    jp .after_move
.check_down:
    ld a, [wCurKeys]
    and a, PADF_DOWN
    jp z, .after_move
.down:
    ; world_y += PLAYER_SPEED
    ld a,[wPlayerY]
    add PLAYER_SPEED
    ld [wPlayerY],a     
.after_move:
    ret


draw_player:
    ; Draw player sprite in middle of the screen
    ld a, PLAYER_SCREEN_Y           ; Y position
    ld [hl], a                      ; write Y position
    inc hl
    ld a, PLAYER_SCREEN_X           ; X position
    ld [hl], a                      ; write X position

    ret