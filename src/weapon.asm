

SECTION "WeaponCode", ROM0

; ----------------------------------------------------------------
; Initialize Weapon
; ----------------------------------------------------------------
init_weapon:
    xor a
    ld [wWeaponCooldown], a
    ld [wWeaponActive], a
    ld [wWeaponFrame], a
    
    ; Start range of weapon (0 - 20)
    ld a, 0                 
    ld [wWeaponRange], a    ; Change this variable via player reach_param
    ret

; ----------------------------------------------------------------
; Update Weapon
; ----------------------------------------------------------------
update_weapon:
    ld a, [wWeaponActive]
    and a
    jr nz, .handle_attack_anim
    ld a, [wWeaponCooldown]
    or a
    jr z, .start_attack
    dec a
    ld [wWeaponCooldown], a
    ret

    .start_attack:
    ld a, 1
    ld [wWeaponActive], a
    xor a
    ld [wWeaponFrame], a
    ld a, WEAPON_SWING_SPEED
    ld [wWeaponCooldown], a 
    ret

    .handle_attack_anim:
    ld a, [wWeaponCooldown]
    dec a
    ld [wWeaponCooldown], a
    jr nz, .done
    ld a, WEAPON_SWING_SPEED
    ld [wWeaponCooldown], a
    ld a, [wWeaponFrame]
    inc a
    ld [wWeaponFrame], a
    cp 3
    jr nz, .done
    xor a
    ld [wWeaponActive], a
    ld [wWeaponFrame], a
    ld a, WEAPON_COOLDOWN
    ld [wWeaponCooldown], a
    .done:
    ret


; ----------------------------------------------------------------
; Draw Weapon
; ----------------------------------------------------------------
draw_weapon:
    ; 1. Calculate Read Address (Table lookup)
    ld a, [wPlayerDir]
    ld c, a
    add a, a        ; x2
    add a, a        ; x4
    ld b, a         ; B = Dir * 4
    ld a, c
    add a, a        ; x2
    add a, b        ; A = Dir*6
    
    ld c, a
    ld b, 0
    ld hl, WeaponModularTable
    add hl, bc
    
    ld d, h
    ld e, l         ; DE = Pointer to Data (Table)

    ; --- SETUP SPRITE SLOT ---
    ; Start at Sprite 39 (Last one)
    ld hl, _OAMRAM + (39 * 4)   


    ; ==========================
    ; DRAW ROOT SEGMENT (First piece of blade)
    ; ==========================
    
    ; 1. Root Y
    ld a, [de]
    inc de
    ld b, a             ; B = Current Y Offset
    ld a, PLAYER_RENDER_Y
    add b
    ld [hli], a
    
    ; 2. Root X
    ld a, [de]
    inc de
    ld c, a             ; C = Current X Offset
    ld a, PLAYER_RENDER_X
    add c
    ld [hli], a
    
    ; 3. Tile ID (Now a Blade Tile!)
    ld a, [de]
    inc de
    ld [hli], a
    
    ; 4. Attributes
    push bc
    call GetWeaponFlip
    pop bc
    ld [hli], a
    
    ; Move pointer back for next sprite
    dec hl
    dec hl
    dec hl
    dec hl
    dec hl
    dec hl
    dec hl
    dec hl


    ; ==========================
    ; PREPARE EXTENSION LOGIC
    ; ==========================
    
    ; SAFETY: Use stack to protect HL (OAM Pointer)
    
    ; 1. Read Step Y and push to Stack
    ld a, [de]
    inc de
    push af       ; Stack: [StepY]
    
    ; 2. Read Step X and push to Stack
    ld a, [de]
    inc de
    push af       ; Stack: [StepX, StepY]
    
    ; 3. Read Tile ID (Blade)
    ld a, [de]
    ld [wTemp], a
    
    ; Table reading done. Retrieve steps into D and E.
    
    pop af
    ld e, a       ; E = Step X
    pop af
    ld d, a       ; D = Step Y
    
    
    ; --- SAVE MICRO STEPS ---
    push de             ; Save Micro Steps on Stack for Remainder loop!
    
    ; --- CALCULATE FULL STEPS ---
    ; Multiply D and E by 4
    sla d
    sla d
    sla e
    sla e
    
    ; Now: D/E = Full Steps. Stack has Micro Steps.
    
    ld a, [wWeaponRange] ; Remaining Units
    
    
    ; ==========================
    ; LOOP: FULL SEGMENTS
    ; ==========================
    .full_segment_loop:
    cp 4                ; Do we have at least 4 units?
    jr c, .restore_micro_steps ; If A < 4, stop full loop
    
    ; --- Draw Full Segment ---
    
    ; 1. Update Offsets (Add Full Step stored in D/E)
    push af             ; Save Range Counter
    
    ld a, b
    add d               ; Y + FullStepY
    ld b, a
    
    ld a, c
    add e               ; X + FullStepX
    ld c, a
    
    ; 2. Write to OAM
    ld a, PLAYER_RENDER_Y
    add b
    ld [hli], a         ; Write Y
    
    ld a, PLAYER_RENDER_X
    add c
    ld [hli], a         ; Write X
    
    ld a, [wTemp]
    ld [hli], a         ; Write Tile
    
    push bc             ; Save offsets
    push de             ; Save Full Steps
    push hl             ; Save OAM Pointer
    call GetWeaponFlip
    ld b, a             ; Store Flags
    pop hl              ; Restore OAM
    pop de              ; Restore Steps
    ld a, b             ; Get Flags back
    pop bc              ; Restore offsets
    ld [hli], a         ; Write Attr
    
    ; Decrement Pointer (-8)
    dec hl
    dec hl
    dec hl
    dec hl
    dec hl
    dec hl
    dec hl
    dec hl
    
    pop af              ; Restore Range Counter
    sub 4               ; Decrement by 4 units
    jr .full_segment_loop


    .restore_micro_steps:
    ; Restore Micro Steps from Stack into D/E
    pop de

    ; ==========================
    ; REMAINDER (The Tip)
    ; ==========================
    .remainder:
    or a                ; Is remainder 0?
    ret z               ; If 0, done
    
    push af             ; Save remainder count
    
    ; Loop to add micro steps
    .micro_add_loop:
    ld a, b
    add d               ; Y + MicroStepY
    ld b, a
    
    ld a, c
    add e               ; X + MicroStepX
    ld c, a
    
    pop af
    dec a
    push af
    jr nz, .micro_add_loop
    
    pop af
    
    ; --- Draw Tip Sprite ---
    
    ; Write Y
    ld a, PLAYER_RENDER_Y
    add b
    ld [hli], a
    
    ; Write X
    ld a, PLAYER_RENDER_X
    add c
    ld [hli], a
    
    ; Write Tile
    ld a, [wTemp]
    ld [hli], a
    
    ; Write Attr
    call GetWeaponFlip
    ld [hli], a
    
    ret


; ----------------------------------------------------------------
; Helper & Table
; ----------------------------------------------------------------
GetWeaponFlip:
    ld a, [wPlayerDir]
    cp 3
    jr z, .flip_x
    cp 4
    jr z, .flip_x
    cp 5
    jr z, .xy_flip
    cp 6
    jr z, .flip_y
    cp 7
    jr z, .flip_y
    xor a
    ret
    .flip_x:
    ld a, OAMF_XFLIP
    ret
    .flip_y:
    ld a, OAMF_YFLIP
    ret
    .xy_flip:
    ld a, OAMF_XFLIP | OAMF_YFLIP
    ret


; ================================================================
; MODULAR WEAPON TABLE
; ================================================================
WeaponModularTable:
    
    ; ------------------------------------------------------------------
    ; 0: RIGHT (Facing East)
    ; ------------------------------------------------------------------
    ; Line 1: The First Piece (Root)
    ;   1 (Y):  Offset Y. Positive means DOWN. Moves blade 1px lower than player center.
    ;   8 (X):  Offset X. Positive means RIGHT. 8px puts it exactly at the right edge of player (4px center + 4px blade).
    ;   ID:     Which tile to draw first.
    db 1, 8, WEAPON_TILE_H_BLADE 
    
    ; Line 2: The Extension Logic (Micro Steps)
    ;   0 (Y):  Step Y. Going right means Y does not change.
    ;   2 (X):  Step X. Every "Range Point" adds 2 pixels to the Right.
    ;           (Range=4 adds 8 pixels = 1 full sprite width).
    ;   ID:     Which tile to use for extensions.
    db 0, 2, WEAPON_TILE_H_BLADE 
    

    ; ------------------------------------------------------------------
    ; 1: RIGHT-UP (Diagonal North-East)
    ; ------------------------------------------------------------------
    ;   -6 (Y): Negative means UP. Moves blade 6px above center.
    ;    8 (X): Positive means RIGHT. Moves blade 8px right of center.
    db -6, 8, WEAPON_TILE_D_BLADE 
    
    ;   -2 (Y): Step Y. Every range point moves the blade 2px UP.
    ;    2 (X): Step X. Every range point moves the blade 2px RIGHT.
    db -1, 1, WEAPON_TILE_D_BLADE 
    

    ; ------------------------------------------------------------------
    ; 2: UP (Facing North)
    ; ------------------------------------------------------------------
    ;  -10 (Y): Negative UP. 10px above center (clears the player head).
    ;    0 (X): 0 means exactly centered horizontally on the player.
    db -10, 0, WEAPON_TILE_V_BLADE 
    
    ;   -2 (Y): Step Y. Moves 2px UP per range point.
    ;    0 (X): Step X. No horizontal movement.
    db -2, 0, WEAPON_TILE_V_BLADE 
    

    ; ------------------------------------------------------------------
    ; 3: LEFT-UP (North-West) -> Uses X-Flip in code!
    ; ------------------------------------------------------------------
    ;   -6 (Y): Move UP.
    ;   -8 (X): Negative means LEFT. Moves 8px to the left.
    db -6, -8, WEAPON_TILE_D_BLADE 
    
    ;   -2 (Y): Step UP.
    ;   -2 (X): Step LEFT (Negative).
    db -1, -1, WEAPON_TILE_D_BLADE 
    

    ; ------------------------------------------------------------------
    ; 4: LEFT (West) -> Uses X-Flip in code!
    ; ------------------------------------------------------------------
    ;    1 (Y): Move 1px down (same as Right).
    ;   -8 (X): Move 8px LEFT.
    db 1, -8, WEAPON_TILE_H_BLADE 
    
    ;    0 (Y): No Y change.
    ;   -2 (X): Step LEFT (Negative).
    db 0, -2, WEAPON_TILE_H_BLADE
    

    ; ------------------------------------------------------------------
    ; 5: LEFT-DOWN (South-West) -> Uses XY-Flip in code!
    ; ------------------------------------------------------------------
    ;    6 (Y): Positive means DOWN.
    ;   -8 (X): Negative means LEFT.
    db 6, -8, WEAPON_TILE_D_BLADE 
    
    ;    2 (Y): Step DOWN.
    ;   -2 (X): Step LEFT.
    db 1, -1, WEAPON_TILE_D_BLADE
    

    ; ------------------------------------------------------------------
    ; 6: DOWN (South) -> Uses Y-Flip in code!
    ; ------------------------------------------------------------------
    ;   10 (Y): Move 10px DOWN (below player feet).
    ;    0 (X): Centered X.
    db 10, 0, WEAPON_TILE_V_BLADE 
    
    ;    2 (Y): Step DOWN.
    ;    0 (X): No X change.
    db 2, 0, WEAPON_TILE_V_BLADE
    

    ; ------------------------------------------------------------------
    ; 7: RIGHT-DOWN (South-East) -> Uses Y-Flip in code!
    ; ------------------------------------------------------------------
    ;    6 (Y): Move DOWN.
    ;    8 (X): Move RIGHT.
    db 6, 8, WEAPON_TILE_D_BLADE 
    
    ;    2 (Y): Step DOWN.
    ;    2 (X): Step RIGHT.
    db 1, 1, WEAPON_TILE_D_BLADE



; ----------------------------------------------------------------
; Weapon Graphics (Only Blades now)
; ----------------------------------------------------------------
weapon_tiles_start:

    ; Tile 8: Horizontal Blade (Line)
    weapon_tile_h_blade:
    dw `00000000
    dw `00000000
    dw `11111111    
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000

    ; Tile 10: Vertical Blade
    weapon_tile_v_blade:
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000

    ; Tile 12: Diagonal Blade
    weapon_tile_d_blade:
    dw `00000001
    dw `00000010
    dw `00000100
    dw `00001000
    dw `00010000
    dw `00100000
    dw `01000000
    dw `10000000

weapon_tiles_end: