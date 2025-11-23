

SECTION "CameraCode", ROM0


; --- LOGIC PHASE ---
; Calculate only variables (can happen anytime)
update_camera_variables:
    ; To keep the player centered, the Camera coordinates must be:
    ; CameraX = PlayerWorldX - HalfScreenWidth

; --- X ---
    ld hl, wPlayerX
    ld a, [hl]              ; Low byte of Player World X
    sub PLAYER_SCREEN_X
    ld [wCameraX], a
    
    inc hl
    ld a, [hl]              ; High byte of Player World X
    sbc 0                   ; Subtract borrow
    ld [wCameraX+1], a

; --- Y ---
    ld hl, wPlayerY
    ld a, [hl]
    sub PLAYER_SCREEN_Y
    ld [wCameraY], a
    inc hl
    ld a, [hl]
    sbc 0
    ld [wCameraY+1], a
    ret


; --- RENDERING PHASE ---
; Write in hardware registers (only in VBlank)
update_camera_hardware:
    ; The hardware background is 256x256 pixels wrapping around
    ; We only need the Low Byte of the Camera position
    ; e.g., if Camera is at 300 ($012C), we write $2C
    ; The hardware handles the wrap automatically

    ld a, [wCameraX]    ; only Low Byte for scroll
    ld [rSCX], a
    ld a, [wCameraY]
    ld [rSCY], a
    
    ret