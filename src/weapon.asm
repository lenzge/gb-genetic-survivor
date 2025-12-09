SECTION "WeaponCode", ROM0

; ----------------------------------------------------------------
; Initialize Weapon
; ----------------------------------------------------------------
init_weapon:
    xor a
    ld [wWeaponCooldown], a
    ld [wWeaponActive], a
    ld [wWeaponStep], a
    ld [wWeaponTimer], a
    
    ; Start range of weapon (changeable via gameplay logic)
    ld a, 0                 
    ld [wWeaponRange], a    
    ret


; ----------------------------------------------------------------
; Update Weapon
; ----------------------------------------------------------------
update_weapon:
    ld a, [wWeaponActive]
    and a
    jr nz, .update_swing_logic

    ; --- Cooldown Check ---
    ld a, [wWeaponCooldown]
    or a
    jr z, .start_attack
    dec a
    ld [wWeaponCooldown], a
    ret

    .start_attack:
    ; --- Init Attack ---
    ld a, 1
    ld [wWeaponActive], a
    
    ; Snapshot the player's current direction.
    ; This ensures the swing is relative to where they looked when they started,
    ; even if they turn around during the swing.
    ld a, [wPlayerDir]
    ld [wWeaponBaseDir], a
    
    xor a
    ld [wWeaponStep], a      ; Start at step 0 of the arc
    ld a, WEAPON_SWING_SPEED
    ld [wWeaponTimer], a
    
    call calc_render_dir     ; Calculate initial visual direction immediately
    ret


    .update_swing_logic:
    ; --- Handle Timer ---
    ld a, [wWeaponTimer]
    dec a
    ld [wWeaponTimer], a
    jr nz, .done_update      ; If timer not done, keep drawing same direction

    ; --- Next Step ---
    ld a, WEAPON_SWING_SPEED
    ld [wWeaponTimer], a     ; Reset timer

    ld a, [wWeaponStep]
    inc a
    ld [wWeaponStep], a
    
    ; Check if we finished the arc
    cp WEAPON_ARC_STEPS
    jr nc, .end_attack       ; If Step >= MaxSteps, stop

    ; Calculate new direction for this step
    call calc_render_dir
    jr .done_update

    .end_attack:
    xor a
    ld [wWeaponActive], a
    ld a, WEAPON_REPEAT_DELAY ; Delay before next auto-attack
    ld [wWeaponCooldown], a
    ret

    .done_update:
    ret


; --- Helper to calculate current sword angle ---
calc_render_dir:
    ; Formula: RenderDir = (BaseDir + StartOffset + CurrentStep) & 7
    
    ld a, [wWeaponBaseDir]
    ld b, a
    
    ; Add Offset (e.g. -2 to start 90 degrees CCW)
    ld a, WEAPON_START_OFFSET
    add b
    ld b, a
    
    ; Add Current Step within the arc
    ld a, [wWeaponStep]
    add b
    
    ; Wrap around 0-7 (Bitmask for 8 directions)
    and $07 
    
    ld [wWeaponRenderDir], a ; Store result for draw_weapon
    ret


; ----------------------------------------------------------------
; Draw Weapon
; ----------------------------------------------------------------
draw_weapon:
    ld a, [wWeaponActive]
    and a
    ret z

    ; ------------------------------------------------------------
    ; MODULAR SWORD DRAWING (Preserved Logic)
    ; ------------------------------------------------------------
    
    ; 1. Calculate Read Address (Table lookup)
    ; CHANGE: Use wWeaponRenderDir (Calculated Angle) instead of wPlayerDir (Input)
    ld a, [wWeaponRenderDir] 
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
    ; CHANGE: Check wWeaponRenderDir instead of wPlayerDir
    ld a, [wWeaponRenderDir]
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
; MODULAR WEAPON TABLE (Unchanged)
; ================================================================
WeaponModularTable:
    
    ; ------------------------------------------------------------------
    ; 0: RIGHT (Facing East)
    ; ------------------------------------------------------------------
    db 1, 8, WEAPON_TILE_H_BLADE 
    db 0, 2, WEAPON_TILE_H_BLADE 
    
    ; ------------------------------------------------------------------
    ; 1: RIGHT-UP (Diagonal North-East)
    ; ------------------------------------------------------------------
    db -6, 8, WEAPON_TILE_D_BLADE 
    db -1, 1, WEAPON_TILE_D_BLADE 
    
    ; ------------------------------------------------------------------
    ; 2: UP (Facing North)
    ; ------------------------------------------------------------------
    db -10, 0, WEAPON_TILE_V_BLADE 
    db -2, 0, WEAPON_TILE_V_BLADE 
    
    ; ------------------------------------------------------------------
    ; 3: LEFT-UP (North-West) -> Uses X-Flip in code!
    ; ------------------------------------------------------------------
    db -6, -8, WEAPON_TILE_D_BLADE 
    db -1, -1, WEAPON_TILE_D_BLADE 
    
    ; ------------------------------------------------------------------
    ; 4: LEFT (West) -> Uses X-Flip in code!
    ; ------------------------------------------------------------------
    db 1, -8, WEAPON_TILE_H_BLADE 
    db 0, -2, WEAPON_TILE_H_BLADE
    
    ; ------------------------------------------------------------------
    ; 5: LEFT-DOWN (South-West) -> Uses XY-Flip in code!
    ; ------------------------------------------------------------------
    db 6, -8, WEAPON_TILE_D_BLADE 
    db 1, -1, WEAPON_TILE_D_BLADE
    
    ; ------------------------------------------------------------------
    ; 6: DOWN (South) -> Uses Y-Flip in code!
    ; ------------------------------------------------------------------
    db 10, 0, WEAPON_TILE_V_BLADE 
    db 2, 0, WEAPON_TILE_V_BLADE
    
    ; ------------------------------------------------------------------
    ; 7: RIGHT-DOWN (South-East) -> Uses Y-Flip in code!
    ; ------------------------------------------------------------------
    db 6, 8, WEAPON_TILE_D_BLADE 
    db 1, 1, WEAPON_TILE_D_BLADE


; ----------------------------------------------------------------
; Weapon Graphics (Unchanged)
; ----------------------------------------------------------------
weapon_tiles_start:
    ; Tile 7: Horizontal Blade (Line)
    dw `00000000
    dw `00000000
    dw `11111111    
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000

    ; Tile 8: Vertical Blade
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000

    ; Tile 9: Diagonal Blade
    dw `00000001
    dw `00000010
    dw `00000100
    dw `00001000
    dw `00010000
    dw `00100000
    dw `01000000
    dw `10000000
weapon_tiles_end:



; ================================================================
; VISUAL COLLISION CHECK (Final Version)
; ================================================================

DEF HIT_DIST EQU 8   ; Normale Hitbox (8 Pixel)

check_visual_collision:
    ld a, [wWeaponActive]
    and a
    ret z

    ld b, ENEMY_COUNT
    ld hl, wEnemyData
    ld de, _OAMRAM + 4

    .enemy_loop:
    push bc             ; Save Loop Counter

    ; --- 1. Check HP (Status) ---
    push hl
    ld bc, OFF_ENEMY_CURRENT_HP 
    add hl, bc
    ld a, [hl]
    pop hl
    
    or a                ; Check if HP == 0 (Dead) (compare a with a -> sets Z if 0 (faster than cp 0))
    jp z, .next_enemy   ; Wenn tot, ignorieren

    ; --- 2. Koordinaten laden ---
    ld a, [de]          ; Y aus OAM
    and a
    jp z, .next_enemy   ; Wenn Y=0 (unsichtbar), ignorieren
    ld b, a             ; B = Enemy Y
    
    inc de
    ld a, [de]          ; X aus OAM
    ld c, a             ; C = Enemy X
    dec de              ; DE zurück auf Y

    push hl             ; Save EnemyData Ptr
    push de             ; Save OAM Ptr

    ; Suche nach Treffer
    call scan_for_weapon_hit
    
    ; Ergebnis (A) in B sichern (Stack-Protection!)
    ld b, a

    pop de              ; Restore OAM Ptr
    pop hl              ; Restore EnemyData Ptr

    ld a, b             ; Ergebnis zurückholen
    and a
    jr z, .next_enemy   ; Kein Treffer -> Weiter

    ; ==========================
    ; TREFFER! (HIT)
    ; ==========================
    
    ; 1. HP verringern (Damage)
    push hl
    ld bc, OFF_ENEMY_CURRENT_HP
    add hl, bc
    
    ld a, [hl]          ; Load Current HP
    sub 1               ; TODO: Use PLAYER_DAMAGE constant here
    jr nc, .no_underflow
    xor a               ; If Carry (Underflow), set to 0 (Saturation)
    
    .no_underflow:
    ld [hl], a          ; Store new HP
    
    pop hl

    ; 2. Check Death
    or a                ; Check if 0
    jr nz, .next_enemy  ; Wenn HP > 0, weiterleben

    ; 3. Wenn HP == 0 -> Sprite sofort verstecken (im OAM)
    xor a
    ld [de], a          ; Y=0 setzen

    .next_enemy:
    ld bc, ENEMY_STRUCT_SIZE
    add hl, bc          ; Next Enemy Data
    
    inc de
    inc de
    inc de
    inc de              ; Next OAM Slot
    
    pop bc              ; Restore Counter
    dec b
    jp nz, .enemy_loop
    ret


; ----------------------------------------------------------------
; Subroutine: Scannt OAM nach Schwert-Tiles
; ----------------------------------------------------------------
scan_for_weapon_hit:
    ld hl, _OAMRAM + (39 * 4) ; Start bei Sprite 39
    ld e, 15                  ; Max 15 Sprites prüfen

    .search_loop:
    inc hl
    inc hl              ; Point to Tile ID
    ld a, [hl]
    dec hl
    dec hl              ; Back to Y

    ; Ist es ein Schwert Tile?
    cp WEAPON_TILE_H_BLADE
    jr z, .check_dist
    cp WEAPON_TILE_V_BLADE
    jr z, .check_dist
    cp WEAPON_TILE_D_BLADE
    jr z, .check_dist
    
    jr .next_candidate

    .check_dist:
    ; Y Check
    ld a, [hli]       ; Lade Sword Y
    sub b             ; SwordY - EnemyY
    bit 7, a
    jr z, .pos_y
    cpl
    inc a
    .pos_y:
    cp HIT_DIST
    jr nc, .miss_candidate_x

    ; X Check
    ld a, [hl]        ; Lade Sword X
    sub c             ; SwordX - EnemyX
    bit 7, a
    jr z, .pos_x
    cpl
    inc a
    .pos_x:
    cp HIT_DIST
    jr nc, .miss_candidate_x

    ; TREFFER!
    ld a, 1
    ret

    .miss_candidate_x:
    dec hl            ; Korrektur HL zurück auf Y

    .next_candidate:
    dec hl
    dec hl
    dec hl
    dec hl
    dec e
    jr nz, .search_loop
    
    xor a
    ret