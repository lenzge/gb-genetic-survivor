SECTION "WeaponCode", ROM0


init_weapon:
; ======================================================================================================    
    xor a
    ld [wWeaponCooldown], a
    ld [wWeaponActive], a
    ld [wWeaponStep], a      
    ld [wWeaponTimer], a

    ld a, WEAPON_WIDTH_LVL0    
    ld [wWeaponWidth], a

    ld a, WEAPON_BASE_RANGE
    ld [wPlayerAttackRange], a    ; Initialize dynamic range

    ld a, WEAPON_COOLDOWN
    ld [wPlayerAttackCooldown], a

    ret



update_weapon:
; ======================================================================================================    
    
    ; --- Check Weapon ---------------------------------------------------------------------------------
    ld a, [wWeaponActive]
    and a
    jr nz, .update_wave_logic

    ; --- Weapon Cooldown Loop ---
    ld a, [wWeaponCooldown]
    or a
    jr z, .start_attack
    dec a
    ld [wWeaponCooldown], a
    ret

    ; --- Activate Weapon ---
.start_attack:
    ld a, 1
    ld [wWeaponActive], a       ; Activate weapon
    
    ; --- Attack Config ---
    call GetNearestEnemyDir    ; Config: Auto-Aim
    ; ld a, [wPlayerDir]          ; Config: Attack in facing direction
    ld [wWeaponBaseDir], a      ; Set attack direction
    
    ld a, 8                     ; Weapon start distance offset
    ld [wWeaponStep], a      
    ret


    ; --- Update Wave ----------------------------------------------------------------------------------     
.update_wave_logic:

    ; --- Animation Speed Logic ---
    ld a, [wWeaponTimer]    ; This dictates how fast the wave moves visually
    and a
    jr z, .move_step        ; If 0, move

    dec a                   ; Else, decrement Timer   
    ld [wWeaponTimer], a
    ret                     

.move_step:
    ld a, WEAPON_ANIM_DELAY ; Reset the Animation Timer
    ld [wWeaponTimer], a


    ld a, [wWeaponStep]     
    add WEAPON_WAVE_SPEED    
    ld [wWeaponStep], a
    
    ; --- Use Variable instead of Constant ---
    ld hl, wPlayerAttackRange   ; Need to load address
    cp [hl]                     ; Compare Step with Range Variable
    jr nc, .end_attack       
    
    ret

.end_attack:
    xor a
    ld [wWeaponActive], a

    ; --- Use Variable instead of Constant ---
    ld a, [wPlayerAttackCooldown]   ; Load dynamic stat
    ld [wWeaponCooldown], a         ; Set runtime timer
    ret



draw_weapon:
; ======================================================================================================    
    ld a, [wWeaponActive]
    and a
    jp z, .hide_weapon       ; Hide weapon if not active

    ld a, [wWeaponBaseDir]
    ld b, a                  ; B = Base Direction
    
    ; Start OAM writing at Sprite #20
    ld hl, _OAMRAM + (20 * 4) 

    ; --- WAVE 1: CENTER (Always drawn) ---
    ld a, b                  
    call draw_single_wave
    
    ; --- CHECK LEVEL 1 (+1 Direction) ---
    ld a, [wWeaponWidth]
    and a
    jr z, .done              ; If Level 0, done

    ; Draw Dir + 1 (e.g. Right -> RightUp)
    ld a, b
    inc a
    and 7
    call draw_single_wave

    ; --- CHECK LEVEL 2 (-1 Direction) ---
    ld a, [wWeaponWidth]
    cp 2
    jr c, .done              ; If Level < 2, done

    ; Draw Dir - 1 (e.g. Right -> RightDown)
    ld a, b
    dec a
    and 7
    call draw_single_wave

    ; --- CHECK LEVEL 3 (+2 Direction) ---
    ld a, [wWeaponWidth]
    cp 3
    jr c, .done              ; If Level < 3, done

    ; Draw Dir + 2 (e.g. Right -> Up)
    ld a, b
    add 2
    and 7
    call draw_single_wave

    ; --- CHECK LEVEL 4 (-2 Direction) ---
    ld a, [wWeaponWidth]
    cp 4
    jr c, .done              ; If Level < 4, done

    ; Draw Dir - 2 (e.g. Right -> Down)
    ld a, b
    sub 2
    and 7
    call draw_single_wave

    ; --- CHECK LEVEL 5 (+3 Direction) ---
    ld a, [wWeaponWidth]
    cp 5
    jr c, .done

    ld a, b
    add 3
    and 7
    call draw_single_wave

    ; --- CHECK LEVEL 6 (-3 Direction) ---
    ld a, [wWeaponWidth]
    cp 6
    jr c, .done

    ld a, b
    sub 3
    and 7
    call draw_single_wave

    ; --- CHECK LEVEL 7 (+4 Direction / Opposite) ---
    ld a, [wWeaponWidth]
    cp 7
    jr c, .done

    ld a, b
    add 4       ; Opposite side (180 degrees)
    and 7
    call draw_single_wave

.done:
    ; --- Calculate Sprite Count ---
    ; HL points to next free slot. Start was _OAMRAM + 80.
    ; Count = (HL - (_OAMRAM + 80)) / 4
    
    push hl
    ld de, -(_OAMRAM + 80)
    add hl, de          ; HL = Byte Offset
    srl h
    rr l                ; / 2
    srl h
    rr l                ; / 4
    ld a, l
    ld [wWeaponSpriteCount], a
    pop hl
    
    ret

    ; --- HIDE LOGIC ---
    ; Delete OAM Slots of weapon
.hide_weapon:
    xor a
    ld [wWeaponSpriteCount], a  ; Reset count
    
    ld hl, _OAMRAM + (20 * 4) ; Start at sprite 20
    ld b, 20                  ; Delete 20 sprites (safety buffer)
    xor a

.clear_loop:
    ld [hli], a               ; Y = 0 (hidden)
    inc hl                    ; Skip X
    inc hl                    ; Skip Tile
    inc hl                    ; Skip Attr
    dec b
    jr nz, .clear_loop
    ret



; Helper: Draw Single Wave Sprite
; Input: A = Direction (0-7), HL = OAM Pointer
; Returns: HL updated to next free OAM slot
; UPDATED: No longer loops for width, just draws one sprite at calculated pos
draw_single_wave:
; ======================================================================================================    
    ld [wTemp], a       ; Save Direction globally
    push bc             ; Save Context (Caller BC - Base Dir)
    
    ; We need to preserve HL (OAM Ptr) because we use HL for math below
    push hl             ; Save OAM Pointer
    

    ; --- 1. Calculate Center Position -----------------------------------------------------------------
    ld e, a
    ld d, 0
    ld hl, WaveDirTable
    add hl, de
    add hl, de
    ld a, [hli] ; Y Fac
    ld d, a
    ld a, [hl]  ; X Fac
    ld e, a
    
; Scale Dist based on wWeaponStep
    ld a, [wWeaponStep]
    ld c, a
    ld a, [wTemp]
    bit 0, a
    jr z, .math_real
    
    ; --- DIAGONAL CORRECTION (v4: THE GOLDEN RATIO) ---
    ; Problem: 0.625 (5/8) was too short, causing visual bunching ("thicker").
    ; Problem: 0.75 (3/4) was too long.
    ; Solution: 11/16 (0.6875).
    ; Math: Result = C - (C/4 + C/16)
    ; Visual: 0.6875 * 1.41 ~= 0.97 (Almost perfect circular movement)
    
    ld a, c
    srl a
    srl a       ; A = C / 4
    ld b, a     ; Save C/4
    
    srl a
    srl a       ; A = C / 16
    
    add b       ; A = (C/16) + (C/4) = 5/16 Total Reduction
    ld b, a
    
    ld a, c
    sub b       ; A = C - 5/16 = 11/16 (0.6875)
    ld c, a     ; C is now corrected
    
.math_real:
    ; Calc Center Y
    ld a, d
    call ApplyFactorToDist 
    add PLAYER_RENDER_Y
    ld b, a ; Center Y
    
    ; Calc Center X
    ld a, e
    call ApplyFactorToDist 
    add PLAYER_RENDER_X
    ld c, a ; Center X
    
; Get Base Tile/Attr
    ld a, [wTemp]
    ld e, a
    ld d, 0
    ld hl, WaveStyleTable
    add hl, de
    add hl, de
    ld a, [hli] ; Tile Offset from Table (0, 1, or 2)
    
    ; --- CHANGE HERE: Add the Global Base Weapon Tile ID ---
    add WEAPON_TILE_BASE  ; <--- Make sure this constant exists!
    ; -----------------------------------------------------

    ld d, a     ; D = Final Tile ID
    ld a, [hl]  ; Attr
    ld e, a
    

    ; --- 2. Draw Sprite to OAM -----------------------------------------------------
    pop hl      ; Restore OAM Pointer (Now we are ready to write)
    
    call WriteSpriteToOAM
    ; HL is now updated (Next Sprite slot)

    ; Removed: Wings Loop (Since we handle width by calling this function multiple times)
    
    pop bc      ; Restore Context
    ret


; Removed: WriteWingSprite_Helper (Not needed anymore)


ApplyFactorToDist:
; ======================================================================================================    
    and a
    jr z, .ret_zero
    bit 7, a
    jr nz, .ret_neg
    ld a, c
    ret

.ret_neg:
    ld a, c
    cpl
    inc a
    ret

.ret_zero:
    xor a
    ret

; Removed: ApplyFactorE (Not needed anymore)


WriteSpriteToOAM:
; ======================================================================================================    
    ld a, l
    cp 160
    ret nc      

    ld a, b
    ld [hli], a ; Y
    ld a, c
    ld [hli], a ; X
    ld a, d
    ld [hli], a ; Tile
    ld a, e
    ld [hli], a ; Attr
    ret




; --- LOOKUP TABLES ------------------------------------------------------------------------------------

WaveDirTable:
; ======================================================================================================    
    db  0,  1   ; 0 Right
    db -1,  1   ; 1 RightUp
    db -1,  0   ; 2 Up
    db -1, -1   ; 3 LeftUp
    db  0, -1   ; 4 Left
    db  1, -1   ; 5 LeftDown
    db  1,  0   ; 6 Down
    db  1,  1   ; 7 RightDown



WaveStyleTable:
; ======================================================================================================
; Format: db TILE_ID_OFFSET, ATTRIBUTE_FLAGS
; Logic: We map the 8 directions to your 3 Tiles (H, V, D) using mirroring.

    ; --- 0: RIGHT (Move >) ---
    ; Use Vertical Tile. 
    ; Original is '('. We want ')'. -> X-Flip.
    db  1,  0
    
    ; --- 1: RIGHT-UP (Move /) ---
    ; Use Diagonal Tile.
    ; Original is '\'. We want '/'. -> Y-Flip (or X-Flip).
    db  2,  0
    
    ; --- 2: UP (Move ^) ---
    ; Use Horizontal Tile.
    ; Original is 'n' (Arch up). Perfect. -> No Flip.
    db  0,  0
    
    ; --- 3: LEFT-UP (Move \) ---
    ; Use Diagonal Tile.
    ; Original is '\'. Perfect. -> No Flip.
    db  2,  OAMF_XFLIP
    
    ; --- 4: LEFT (Move <) ---
    ; Use Vertical Tile.
    ; Original is '('. Perfect. -> No Flip.
    db  1,  OAMF_XFLIP
    
    ; --- 5: LEFT-DOWN (Move /) ---
    ; Use Diagonal Tile.
    ; Original is '\'. We want '/'. -> X-Flip.
    db  2,  OAMF_XFLIP | OAMF_YFLIP
    
    ; --- 6: DOWN (Move v) ---
    ; Use Horizontal Tile.
    ; Original is 'n'. We want 'u'. -> Y-Flip.
    db  0,  OAMF_YFLIP
    
    ; --- 7: RIGHT-DOWN (Move \) ---
    ; Use Diagonal Tile.
    ; Original is '\'. Perfect. -> No Flip (or X+Y for 180 deg, but looks same).
    db  2,  OAMF_YFLIP



check_visual_collision:
; ======================================================================================================    
    ld a, [wWeaponActive]
    and a
    ret z

    ld b, ENEMY_COUNT
    ld hl, wEnemyData
    ld de, _OAMRAM + 4 

.enemy_loop:
    push bc             

    ; --- 1. Check HP (Status) ---
    push hl
    ld bc, OFF_ENEMY_CURRENT_HP 
    add hl, bc
    ld a, [hl]
    pop hl
    
    or a                ; Check if HP == 0 (Dead) (compare a with a -> sets Z if 0 (faster than cp 0))
    jp z, .next_enemy   ; Wenn tot, ignorieren

    ; --- Check Invincibility (iFrame) ---
    push hl
    ld bc, OFF_ENEMY_INV_TIMER
    add hl, bc
    ld a, [hl]
    pop hl

    or a                ; Check if Timer > 0
    jp nz, .next_enemy  ; Enemy is invincible -> ignore hit!


    ; --- 2. BROAD PHASE CHECK (Range Optimization) ---
    ; Only check detailed collision if enemy is close to player
    ; Player is always at PLAYER_RENDER_Y/X (84, 84)
    ; Max Weapon Range is ~30-40 pixels
    
    ld a, [de]          ; Load Enemy Screen Y
    sub PLAYER_RENDER_Y
    bit 7, a            ; Check sign (abs)
    jr z, .y_pos
    cpl
    inc a

.y_pos:
    cp 45               ; Safe Range (MaxDist 25 + Width + Buffer)
    jp nc, .next_enemy  ; Too far Y -> Skip
    
    inc de
    ld a, [de]          ; Load Enemy Screen X
    dec de              ; Restore DE to Y
    
    sub PLAYER_RENDER_X
    bit 7, a
    jr z, .x_pos
    cpl
    inc a

.x_pos:
    cp 45               ; Safe Range
    jp nc, .next_enemy  ; Too far X -> Skip


    ; --- 3. Check OAM Overlap (Detailed) ---
    ld a, [de]          
    and a
    jp z, .next_enemy   
    ld b, a             
    
    inc de
    ld a, [de]          
    ld c, a             
    dec de              

    push hl             
    push de             

    call scan_for_weapon_hit
    ld b, a

    pop de              
    pop hl              

    ld a, b             
    and a
    jp z, .next_enemy   ; Kein Treffer -> Weiter


    ; --- HIT ------------------------------------------------------------------------------------------

    ; 1. Apply Damage
    push hl
    ld bc, OFF_ENEMY_CURRENT_HP
    add hl, bc

    ; --- Use Variable Damage ---
    push hl                 ; Save pointer to HP
    ld hl, wPlayerDamage    ; Load address of Damage var
    ld b, [hl]              ; Load Damage value into B
    pop hl                  ; Restore pointer to HP
    
    ld a, [hl]              ; Load Current Enemy HP
    sub b                   ; Subtract Player Damage

    jr nc, .no_underflow
    xor a               ; If Carry (Underflow), set to 0 (Saturation)
    
.no_underflow:
    ld [hl], a          ; Store new HP
    pop hl

    ; --- Set Invincibility Timer ---
    ; Dynamic Blink Duration: 
    ; Duration = 20 + (PlayerDamage * 4) - (MaxHP / 8)
    ; Clamped to [10, 60]

    or a                ; Check if HP == 0
    jr z, .is_dead
    
    ; CRITICAL: Save DE because it is the loop iterator usually!
    ;push de

    /* ; 1. Calculate Base Time based on Player Damage
    ; Formula: Base = 20 + (Damage * 4)
    ld a, b             ; Load Player Damage (preserved in B)
    add a, a            ; * 2
    add a, a            ; * 4
    add 20              
    ld d, a             ; Save Base in D */

    ; 2. Calculate Reduction based on Enemy MaxHP
    ; Formula: Reduction = MaxHP / 8
    push hl             ; Save Base Ptr
    ld bc, OFF_ENEMY_GENE_MAX_HP
    add hl, bc
    ld a, [hl]          ; Load MaxHP
    srl a               ; / 2
    srl a               ; / 4
    srl a               ; / 8
    ld b, a             ; Save Reduction in B
    ld a, 40
    sub b
    pop hl              ; Restore Base Ptr

    ; 3. Final Calculation
    ; Timer = Base (D) - Reduction (E)
    ;ld a, d
    ;sub e               

    push hl
    ld bc, OFF_ENEMY_INV_TIMER
    add hl, bc
    ld [hl], a          ; Set dynamic timer
    pop hl
    jp .next_enemy      ; Weiter zum nächsten Gegner

.is_dead:
    push hl
    push bc
    push de             
    ld a, SFX_KILL_ENEMY
    call request_sfx
    pop de
    pop bc
    pop hl 

    push hl

    ; --- 1. ADD XP ---
    ld hl, wPlayerXP
    ld a, [hl]
    add ENEMY_XP_VAL
    ld [hli], a         ; Store Low
    ld a, [hl]
    adc 0
    ld [hl], a          ; Store High (HL is now wPlayerXP+1)

    ; --- 2. CHECK LEVEL UP (Visual Only) ---
    ; Compare wPlayerXP vs wPlayerXPGoal (16-bit)
    
    ld a, [wPlayerXPGoal+1]
    ld b, a
    ld a, [hl]          ; XP High
    cp b
    jr c, .restore_and_skip_trigger
    jr nz, .trigger_timer

    ld a, [wPlayerXPGoal]
    ld b, a
    ld a, [wPlayerXP]   ; Reload XP Low
    cp b
    jr c, .restore_and_skip_trigger

    ; --- 3. TRIGGER DELAY TIMER ---
.trigger_timer:
    ; Check if already triggered
    ld a, [wLevelUpTimer]
    and a
    jr nz, .restore_and_skip_trigger

    ; Set Delay (60 Frames = 1 Second)
    ld a, 60
    ld [wLevelUpTimer], a

    ; NOTE: We do NOT reset XP here. We do NOT evolve here.
    
.restore_and_skip_trigger:
    pop hl              ; RESTORE ENEMY POINTER (Important!)


    ; --- SAVE FITNESS OF DYING ENEMY ------------------------------------------------------------------
    ; HL now correctly points to the Enemy Start again
    
    push hl ; Save HP Ptr for later (Respawn Logic)
    push bc ; Save Loop Counter
    push de ; Save OAM Ptr

    ; DE = Enemy Start (Copy HL)
    ld d, h
    ld e, l

    ; 1. Get Genome Index (Offset 8)
    ld bc, OFF_ENEMY_GENOME_INDEX ; Should be 8
    add hl, bc
    ld a, [hl]      ; A = Genome Index

    ; 2. Calculate Genome Address: GENOME_BASE + (A * 11)
    ld l, a
    ld h, 0
    ld b, h
    ld c, l
    add hl, hl      ; x2
    add hl, hl      ; x4
    add hl, bc      ; x5
    add hl, hl      ; x10
    add hl, bc      ; x11
    ld bc, GENOME_BASE
    add hl, bc      ; HL = Genome Pointer

    ; 3. Check Fitness Count Limit
    push hl         ; Save Genome Pointer
    ld bc, OFF_GENOME_FITNESS_COUNT
    add hl, bc
    ld a, [hl]
    cp GENOME_FITNESS_MAX_COUNT
    jr nc, .skip_fitness_save ; If full, skip saving
    
    ; Increment Count
    inc [hl]
    pop hl          ; Restore Genome Pointer (Base)

    ; 4. Get Enemy Fitness (from DE + 18)
    push hl         ; Save Genome Ptr
    ld hl, OFF_ENEMY_FIT
    add hl, de
    ld a, [hli]     ; Low
    ld b, a
    ld c, [hl]      ; High
    pop hl          ; Restore Genome Ptr

    ; 5. Add to Sum
    ld de, OFF_GENOME_FITNESS_SUM
    add hl, de
    ld a, [hl]
    add b
    ld [hli], a
    ld a, [hl]
    adc c
    ld [hl], a

    jr .restore_pointer

.skip_fitness_save:
    pop hl

.restore_pointer:
    pop de  ; Restore OAM Ptr
    pop bc  ; Restore Loop Counter
    pop hl  ; Restore Enemy Start Ptr
    
.skip_level_up:
    ; 3. If HP == 0 -> Hide Sprite + set respawn timer
    xor a
    ld [de], a          ; Hide from OAM

    ; --- Init Respawn Timer ---
    ; HL points to Enemy Start here
    push hl             ; Save HL (Start) needed for next_enemy math
    ld bc, OFF_ENEMY_STATE
    add hl, bc          ; Go to Offset 7
    ld a, ENEMY_RESPAWN_DELAY
    ld [hl], a          ; Set timer
    pop hl              ; Restore HL (Start)


.next_enemy:
    ld bc, ENEMY_STRUCT_SIZE
    add hl, bc          
    
    inc de
    inc de
    inc de
    inc de              
    
    pop bc              
    dec b
    jp nz, .enemy_loop
    ret


scan_for_weapon_hit:
    ld hl, _OAMRAM + (20 * 4) 
    
    ; Optimization: Use calculated sprite count
    ld a, [wWeaponSpriteCount]
    and a
    ret z               ; If 0 sprites, no hit possible
    
    ld e, a             ; Loop Counter

.search_loop:
    inc hl
    inc hl              ; Point to Tile ID
    ld a, [hl]
    dec hl
    dec hl              ; Point back to Y

    ; Check logic seems fine here (filtering by ID)
    cp 30 
    jr c, .next_candidate
    cp 40
    jr nc, .next_candidate
    
    jr .check_dist

.check_dist:
    ld a, [hli]       ; Load Y and Inc HL -> Point to X
    sub b             
    bit 7, a
    jr z, .pos_y
    cpl
    inc a

.pos_y:
    cp HIT_DIST
    jr nc, .miss_candidate_x ; Jump if Y missed

    ld a, [hl]        ; Load X (HL is already at X)
    sub c             
    bit 7, a
    jr z, .pos_x
    cpl
    inc a

.pos_x:
    cp HIT_DIST
    jr nc, .miss_candidate_x ; Jump if X missed

    ; HIT DETECTED
    ld a, 1
    
    push af             
    push bc
    push de
    push hl
    ld a, SFX_HIT_ENEMY 
    call request_sfx     
    pop hl
    pop de
    pop bc
    pop af

    ret

.miss_candidate_x:
    ; We are currently at X (Byte 1) or incremented past Y.
    ; If we came from .pos_y, HL points to X (Byte 1).
    ; If we came from .pos_x, HL points to X (Byte 1).
    ; We need to align HL to the START of the NEXT sprite (Byte 4 of current -> Byte 0 of next)
    
    dec hl  ; Back to Byte 0 (Y) of current Sprite
            

.next_candidate:
    ; Go to next sprite (+4 bytes)
    inc hl
    inc hl
    inc hl
    inc hl
    
    dec e
    jr nz, .search_loop
    
    xor a
    ret




GetNearestEnemyDir:
; ======================================================================================================    
    ld a, [wPlayerDir]
    ld [wTemp], a       
    
    ld a, 255           
    ld b, a             ; B = Min Distance (Start with Max)

    ld hl, wEnemyData
    ld c, ENEMY_COUNT   

.loop:
    push bc             ; Save MinDist (B) and Counter (C)
    push hl             ; Save Enemy Ptr

    ld de, OFF_ENEMY_CURRENT_HP  
    add hl, de
    ld a, [hl]                   
    or a                         
    jp z, .next_enemy

    pop hl              ; Restore Enemy Ptr -> HL
    push hl             ; Save it back


    ; --- 8-BIT WRAPPING MATH FOR DISTANCE -------------------------------------------------------------
    ; We treat the world as a 256x256 Torus.
    ; Distance = Abs(Enemy - Player) using 8-bit signed interpretation

    ; --- Y Calculation ---
    ld a, [hli]         ; Y Low -> HL points to Y High
    ld e, a
    inc hl              ; Skip Y High (High byte is irrelevant for wrapping distance)
    
    ld a, [wPlayerY]    ; PlayerY Low
    sub e               ; Player - Enemy (Signed diff)
    
    ; Abs() on 8-bit signed
    bit 7, a            
    jr z, .dy_pos
    cpl
    inc a

.dy_pos:
    ld e, a             ; E = Abs(dy) 8-bit

    ; --- X Calculation ---
    ; HL currently points to X Low
    ld a, [hli]         ; X Low -> HL points to X High
    ld d, a
    
    ld a, [wPlayerX]
    sub d               ; Player - Enemy
    
    ; Abs() on 8-bit signed
    bit 7, a            
    jr z, .dx_pos
    cpl
    inc a

.dx_pos:
    ld d, a             ; D = Abs(dx) 8-bit


    ; --- Sum Distances (Low Bytes only) ---
    ld a, e             ; Y Abs
    add d               ; X Abs
    jr c, .next_enemy   ; If carry, sum > 255. Skip.

    ; --- Compare with Current Min (B) ---
    cp b                
    jr nc, .next_enemy  ; If A >= B, not closer.

    ; --- New Closest Found! ---
    ld b, a             ; Update MinDist
    
    ; Calc Angle (We must save B/C because CalcAngle destroys registers)
    pop hl              ; Get EnemyPtr
    push hl             ; Put it back
    
    push bc             ; Save Current MinDist & Counter
    call CalcAngleToEnemy
    ld [wTemp], a       ; Save Direction
    pop bc              ; Restore
    
    ; Fall through to .next_enemy

.next_enemy:
    pop hl              ; Restore EnemyPtr
    ld de, ENEMY_STRUCT_SIZE
    add hl, de          
    
    ; --- Restore Counter (C) but KEEP updated MinDist (B) ---
    pop de              ; D = Old B, E = Old C
    ld c, e             ; Restore C (Counter) from Stack
    ; We ignore D (Old MinDist) and keep B (Current MinDist)
    
    dec c
    jp nz, .loop

    ld a, [wTemp]
    ret


CalcAngleToEnemy:
; ======================================================================================================    
    ; HL points to Enemy Struct (Byte 0)
    ld a, [hli]         ; Y Low
    ld e, a
    inc hl              ; Skip Y High
    
    ld a, [wPlayerY]    ; Player Y Low
    ld c, a             
    ld a, e             
    sub c               ; Enemy - Player
    ld e, a             ; E = Signed dy
    
    ld a, [hli]         ; X Low
    ld c, a
    
    ld a, [wPlayerX]    ; Player X Low
    ld d, a
    ld a, c
    sub d               ; Enemy - Player
    ld c, a             ; C = Signed dx
    
    ld a, e
    bit 7, a
    jr z, .abs_y_done
    cpl
    inc a

.abs_y_done:
    ld d, a             ; D = Abs(dy)
    
    ld a, c
    bit 7, a
    jr z, .abs_x_done
    cpl
    inc a

.abs_x_done:
    ld h, a             ; H = Abs(dx)

    ld a, h
    add a               
    cp d
    jr c, .vertical     

    ld a, d
    add a               
    cp h
    jr c, .horizontal   

    jr .diagonal

.vertical:
    bit 7, e            
    jr nz, .up          
    ld a, DIR_DOWN
    ret
    .up:
    ld a, DIR_UP
    ret

.horizontal:
    bit 7, c            
    jr nz, .left        
    ld a, DIR_RIGHT
    ret
    .left:
    ld a, DIR_LEFT
    ret

.diagonal:
    bit 7, e            
    jr nz, .diag_north
    
    bit 7, c            
    jr nz, .dl
    ld a, DIR_RIGHT_DOWN
    ret
    .dl:
    ld a, DIR_LEFT_DOWN
    ret

.diag_north:
    bit 7, c            
    jr nz, .ul
    ld a, DIR_RIGHT_UP
    ret
    .ul:
    ld a, DIR_LEFT_UP
    ret

