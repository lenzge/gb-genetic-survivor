SECTION "CameraCode", ROM0

update_camera:
    ld a, [wPlayerX]
    sub PLAYER_SCREEN_X
    ld [wCameraX], a   
    ld a, [wPlayerY]
    sub PLAYER_SCREEN_Y
    ld [wCameraY], a   

    ; Write camera to scroll registers
    ld a, [wCameraX]
    ld [rSCX], a
    ld a, [wCameraY]
    ld [rSCY], a

    ret