SECTION "WeaponCode", ROM0


init_weapon:
; ======================================================================================================    
; FUNCTION: Initialize Weapon State
; DESCRIPTION: Resets all weapon variables to their default values at the start of the game.
; ======================================================================================================    
    xor a
    ld [wWeaponCooldown], a     ; Reset Timer
    ld [wWeaponActive], a       ; Set State to Idle
    ld [wWeaponStep], a         ; Reset Animation Step
    ld [wWeaponTimer], a        ; Reset Animation Timer

    ld a, WEAPON_WIDTH_LVL0    
    ld [wWeaponWidth], a        ; Start with Level 0 (Single Shot)

    ld a, WEAPON_BASE_RANGE
    ld [wPlayerAttackRange], a  ; Initialize dynamic range variable

    ld a, WEAPON_COOLDOWN
    ld [wPlayerAttackCooldown], a ; Initialize dynamic cooldown variable

    ret



update_weapon:
; ======================================================================================================    
; FUNCTION: Weapon Logic Loop
; DESCRIPTION: Handles Cooldowns, Activation, and Movement of the projectile.
; ======================================================================================================    
    
    ; --- 1. Check State ---
    ld a, [wWeaponActive]
    and a
    jr nz, .update_wave_logic   ; If Active -> Move the Wave

    ; --- 2. Cooldown Logic (Idle) ---
    ld a, [wWeaponCooldown]
    or a
    jr z, .start_attack         ; If Cooldown is 0 -> Fire!
    
    dec a                       ; Else -> Decrease Timer
    ld [wWeaponCooldown], a
    ret

    ; --- 3. Activation Logic ---
.start_attack:
    ld a, 1
    ld [wWeaponActive], a       ; Set Flag: Weapon is Active
    
    ; --- Auto-Aim Configuration ---
    ; Find the closest enemy to determine attack direction
    call GetNearestEnemyDir     ; Returns best direction in A
    ld [wWeaponBaseDir], a      ; Save as Base Direction
    
    ; Setup Initial Distance
    ld a, 8                     ; Start 8 pixels away from player center
    ld [wWeaponStep], a      
    ret


    ; --- 4. Wave Movement Logic (Active) --------------------------------------------------------------     
.update_wave_logic:

    ; --- Animation Timer (Slow down visual speed) ---
    ld a, [wWeaponTimer]    
    and a
    jr z, .move_step        ; If Timer 0 -> Move Pixel
    dec a                   
    ld [wWeaponTimer], a    ; Else -> Wait
    ret                     

.move_step:
    ; Reset Timer
    ld a, WEAPON_ANIM_DELAY 
    ld [wWeaponTimer], a

    ; Move Wave Forward
    ld a, [wWeaponStep]     
    add WEAPON_WAVE_SPEED       ; Move X pixels outwards
    ld [wWeaponStep], a
    
    ; --- Range Check (Dynamic) ---
    ld hl, wPlayerAttackRange   ; Load Max Range from RAM
    cp [hl]                     ; Compare Current Step vs Max Range
    jr nc, .end_attack          ; If Step >= Max -> Stop Attack
    
    ret

.end_attack:
    ; Deactivate Weapon
    xor a
    ld [wWeaponActive], a

    ; Reset Cooldown using Dynamic Stat
    ld a, [wPlayerAttackCooldown]   ; Load current cooldown stat (affected by upgrades)
    ld [wWeaponCooldown], a         ; Set runtime timer
    ret



draw_weapon:
; ======================================================================================================    
; FUNCTION: Render Weapon Sprites
; DESCRIPTION: Calculates OAM positions for the weapon wave. 
;              Handles Multi-Shot (Width Levels) by drawing additional sprites.
; ======================================================================================================    
    ld a, [wWeaponActive]
    and a
    jp z, .hide_weapon       ; If not active, hide sprites

    ld a, [wWeaponBaseDir]
    ld b, a                  ; B = Base Direction
    
    ; Start writing to Shadow OAM at Sprite Index 20
    ; (Sprites 0-19 are usually Player/Enemies)
    ld hl, _OAMRAM + (20 * 4) 

    ; --- WAVE 1: CENTER (Always drawn) ---
    ld a, b                  
    call draw_single_wave
    
    ; --- MULTI-SHOT LOGIC ---
    ; Based on [wWeaponWidth], we draw extra waves at neighboring angles.
    ; Level 1: +1 Dir
    ; Level 2: -1 Dir
    ; Level 3: +2 Dir
    ; ...etc

    ; --- CHECK LEVEL 1 (+1 Direction) ---
    ld a, [wWeaponWidth]
    and a
    jr z, .done              ; If Level 0, stop here

    ; Calculate Dir + 1 (e.g., Right(0) -> RightUp(1))
    ld a, b
    inc a
    and 7                    ; Wrap 0-7
    call draw_single_wave

    ; --- CHECK LEVEL 2 (-1 Direction) ---
    ld a, [wWeaponWidth]
    cp 2
    jr c, .done

    ; Calculate Dir - 1
    ld a, b
    dec a
    and 7
    call draw_single_wave

    ; --- CHECK LEVEL 3 (+2 Direction) ---
    ld a, [wWeaponWidth]
    cp 3
    jr c, .done

    ld a, b
    add 2
    and 7
    call draw_single_wave

    ; --- CHECK LEVEL 4 (-2 Direction) ---
    ld a, [wWeaponWidth]
    cp 4
    jr c, .done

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

    ; --- CHECK LEVEL 7 (+4 Direction / Rear Shot) ---
    ld a, [wWeaponWidth]
    cp 7
    jr c, .done

    ld a, b
    add 4       ; Opposite side (180 degrees)
    and 7
    call draw_single_wave

.done:
    ; --- Update Sprite Count ---
    ; Calculate how many sprites were actually used.
    ; Math: (EndPtr - StartPtr) / 4 bytes per sprite
    push hl
    ld de, -(_OAMRAM + 80) ; 80 = 20 * 4 (Start Offset)
    add hl, de             ; HL = Total Bytes Used
    srl h
    rr l                   ; / 2
    srl h
    rr l                   ; / 4
    ld a, l
    ld [wWeaponSpriteCount], a ; Save count for Collision Check
    pop hl
    
    ret

    ; --- HIDE LOGIC ---
    ; Clear the OAM slots so old sprites don't get stuck on screen
.hide_weapon:
    xor a
    ld [wWeaponSpriteCount], a  ; 0 Active Sprites
    
    ld hl, _OAMRAM + (20 * 4)   ; Start at sprite 20
    ld b, 20                    ; Clear 20 slots (Safety Buffer)
    xor a

.clear_loop:
    ld [hli], a               ; Set Y=0 (Hidden)
    inc hl                    ; Skip X
    inc hl                    ; Skip Tile
    inc hl                    ; Skip Attr
    dec b
    jr nz, .clear_loop
    ret



; ======================================================================================================
; HELPER: Draw Single Wave Sprite
; ======================================================================================================
; Input: A = Direction (0-7), HL = OAM Pointer
; Returns: HL points to the NEXT free OAM slot
draw_single_wave:
    ld [wTemp], a       ; Save Direction globally
    push bc             ; Save Context
    push hl             ; Save OAM Pointer
    

    ; --- 1. Calculate Offsets -------------------------------------------------------------------------
    ld e, a
    ld d, 0
    ld hl, WaveDirTable
    add hl, de
    add hl, de
    ld a, [hli] ; Y Factor (-1, 0, 1)
    ld d, a
    ld a, [hl]  ; X Factor (-1, 0, 1)
    ld e, a
    
    ; --- 2. Calculate Distance (Diagonal Correction) ---
    ld a, [wWeaponStep]
    ld c, a
    
    ; Check if direction is odd (1, 3, 5, 7 = Diagonals)
    ld a, [wTemp]
    bit 0, a
    jr z, .math_real    ; If Even (Horizontal/Vertical), skip correction
    
    ; --- DIAGONAL CORRECTION (GOLDEN RATIO) ---
    ; Moving diagonally requires X/Y to be smaller to form a perfect circle.
    ; Factor: ~0.707 (1/sqrt(2)).
    ; Approximation: 11/16 (0.6875) is very close and fast to calculate.
    ; Math: Dist = Dist - (Dist/4 + Dist/16)
    
    ld a, c
    srl a
    srl a       ; A = C / 4
    ld b, a     
    
    srl a
    srl a       ; A = C / 16
    
    add b       ; A = 5/16
    ld b, a
    
    ld a, c
    sub b       ; A = C - 5/16 = 11/16
    ld c, a     ; C is corrected distance
    
.math_real:
    ; --- 3. Final Position Calculation ---
    ; Y = PlayerY + (FactorY * Dist)
    ld a, d
    call ApplyFactorToDist 
    add PLAYER_RENDER_Y
    ld b, a ; Result Y
    
    ; X = PlayerX + (FactorX * Dist)
    ld a, e
    call ApplyFactorToDist 
    add PLAYER_RENDER_X
    ld c, a ; Result X
    
    ; --- 4. Tile Selection ---
    ld a, [wTemp]
    ld e, a
    ld d, 0
    ld hl, WaveStyleTable
    add hl, de
    add hl, de
    ld a, [hli] ; Get Base Tile Offset (H/V/D)
    
    add WEAPON_TILE_BASE  ; Add to Global Base ID
    ld d, a     ; Final Tile ID
    
    ld a, [hl]  ; Get Attributes (Flip Flags)
    ld e, a
    

    ; --- 5. Write to OAM ---
    pop hl      ; Restore OAM Pointer
    
    call WriteSpriteToOAM
    ; HL is now incremented by 4
    
    pop bc      ; Restore Context
    ret


ApplyFactorToDist:
; ======================================================================================================    
; Helper to multiply Distance (C) by Factor (A: -1, 0, 1)
    and a
    jr z, .ret_zero     ; If Factor 0 -> Return 0
    bit 7, a
    jr nz, .ret_neg     ; If Factor -1 -> Return -C
    ld a, c             ; If Factor 1 -> Return C
    ret

.ret_neg:
    ld a, c
    cpl
    inc a               ; Negate C (Two's complement)
    ret

.ret_zero:
    xor a
    ret


WriteSpriteToOAM:
; ======================================================================================================    
; Safely writes one sprite to [HL]. Prevents overflow beyond 40 sprites.
    ld a, l
    cp 160
    ret nc      ; Safety: Stop if we exceed 160 bytes (40 sprites)

    ld a, b
    ld [hli], a ; Y
    ld a, c
    ld [hli], a ; X
    ld a, d
    ld [hli], a ; Tile ID
    ld a, e
    ld [hli], a ; Attributes
    ret



; --- LOOKUP TABLES ------------------------------------------------------------------------------------

WaveDirTable:
; Maps Direction ID (0-7) to X/Y Multipliers
; Y, X
    db  0,  1   ; 0 Right
    db -1,  1   ; 1 RightUp
    db -1,  0   ; 2 Up
    db -1, -1   ; 3 LeftUp
    db  0, -1   ; 4 Left
    db  1, -1   ; 5 LeftDown
    db  1,  0   ; 6 Down
    db  1,  1   ; 7 RightDown


WaveStyleTable:
; Maps Direction ID (0-7) to Tile Style and Flip Flags
; Format: db TILE_OFFSET, FLAGS
    db  1,  0                       ; 0: Right      (Vertical)
    db  2,  0                       ; 1: RightUp    (Diagonal)
    db  0,  0                       ; 2: Up         (Horizontal)
    db  2,  OAMF_XFLIP              ; 3: LeftUp     (Diag X-Flip)
    db  1,  OAMF_XFLIP              ; 4: Left       (Vert X-Flip)
    db  2,  OAMF_XFLIP | OAMF_YFLIP ; 5: LeftDown   (Diag XY-Flip)
    db  0,  OAMF_YFLIP              ; 6: Down       (Horiz Y-Flip)
    db  2,  OAMF_YFLIP              ; 7: RightDown  (Diag Y-Flip)



check_visual_collision:
; ======================================================================================================    
; FUNCTION: Collision Detection (Weapon vs Enemies)
; PERFORMANCE OPTIMIZED: Uses "Broad Phase" check first to avoid heavy math.
; ======================================================================================================    
    ld a, [wWeaponActive]
    and a
    ret z               ; Skip if weapon is idle

    ld b, ENEMY_COUNT
    ld hl, wEnemyData
    ld de, _OAMRAM + 4  ; Ptr to Enemy Screen Coordinates (Updated by update_enemies)

.enemy_loop:
    push bc             ; Save Counter

    ; --- 1. STATUS CHECK ---
    ; Is Enemy Dead or Invincible?
    push hl
    ld bc, OFF_ENEMY_CURRENT_HP 
    add hl, bc
    ld a, [hl]
    pop hl
    
    or a                ; HP == 0?
    jp z, .next_enemy   ; Skip dead enemies

    push hl
    ld bc, OFF_ENEMY_INV_TIMER
    add hl, bc
    ld a, [hl]
    pop hl

    or a                ; InvTimer > 0?
    jp nz, .next_enemy  ; Skip invincible enemies


    ; --- 2. BROAD PHASE CHECK (The Optimization) ---
    ; Before checking if a bullet hits the enemy (complex),
    ; we check if the enemy is even *close* to the player.
    ; If enemy is > 45 pixels away, the weapon CANNOT hit it.
    
    ; Check Y Distance
    ld a, [de]          ; Load Enemy Screen Y
    sub PLAYER_RENDER_Y ; Compare to Player Screen Y (84)
    bit 7, a            
    jr z, .y_pos
    cpl                 ; Abs()
    inc a

.y_pos:
    cp 45               ; Threshold: 45 Pixels
    jp nc, .next_enemy  ; If too far, SKIP complex checks
    
    ; Check X Distance
    inc de
    ld a, [de]          ; Load Enemy Screen X
    dec de              ; Restore DE pointer
    
    sub PLAYER_RENDER_X
    bit 7, a
    jr z, .x_pos
    cpl
    inc a

.x_pos:
    cp 45               
    jp nc, .next_enemy  


    ; --- 3. NARROW PHASE CHECK (Detailed) ---
    ; Enemy is close. Now check if any specific weapon sprite overlaps this enemy.
    ld a, [de]          ; Enemy Y
    and a
    jp z, .next_enemy   ; Safety Check (Y=0 means hidden)
    ld b, a             ; B = Enemy Y
    
    inc de
    ld a, [de]          ; Enemy X
    ld c, a             ; C = Enemy X
    dec de              

    push hl             
    push de             

    ; Call helper to scan OAM
    call scan_for_weapon_hit
    ld b, a             ; Result: 1 = Hit, 0 = Miss

    pop de              
    pop hl              

    ld a, b             
    and a
    jp z, .next_enemy   ; No Hit -> Next


    ; --- 4. HIT HANDLING ---
    
    ; A) Apply Damage
    push hl
    ld bc, OFF_ENEMY_CURRENT_HP
    add hl, bc

    push hl                 
    ld hl, wPlayerDamage    ; Load Player Damage Stat
    ld b, [hl]              
    pop hl                  
    
    ld a, [hl]              ; Current HP
    sub b                   ; HP - Damage

    jr nc, .no_underflow
    xor a                   ; Clamp at 0
    
.no_underflow:
    ld [hl], a              ; Save new HP
    pop hl

    ; B) Handle Survival or Death
    or a                
    jr z, .is_dead
    
    ; SURVIVED: Give iFrames
    push hl
    ld bc, OFF_ENEMY_INV_TIMER
    add hl, bc
    ld a, ENEMY_HIT_FRAMES  ; e.g. 10 Frames
    ld [hl], a
    pop hl
    jp .next_enemy          ; Continue loop

.is_dead:
    ; DIED: Play Sound
    push hl
    push bc
    push de             
    ld a, SFX_KILL_ENEMY
    call play_sfx
    pop de
    pop bc
    pop hl 

    push hl

    ; C) Grant XP
    ld hl, wPlayerXP
    ld a, [hl]
    add ENEMY_XP_VAL
    ld [hli], a         ; Store Low
    ld a, [hl]
    adc 0
    ld [hl], a          ; Store High

    ; D) Check Level Up (Pending)
    ld a, [wPlayerXPGoal+1]
    ld b, a
    ld a, [hl]          ; XP High
    cp b
    jr c, .restore_and_skip_trigger
    jr nz, .trigger_timer

    ld a, [wPlayerXPGoal]
    ld b, a
    ld a, [wPlayerXP]   ; XP Low
    cp b
    jr c, .restore_and_skip_trigger

    ; Trigger Visual Timer for Level Up screen
.trigger_timer:
    ld a, [wLevelUpTimer]
    and a
    jr nz, .restore_and_skip_trigger

    ld a, 60            ; Delay 1 second
    ld [wLevelUpTimer], a
    
.restore_and_skip_trigger:
    pop hl              ; Restore Enemy Ptr


    ; E) Fitness Logic (Genetic Algorithm)
    ; Save fitness data for next generation
    
    push hl ; Save HP Ptr
    push bc ; Save Loop Counter
    push de ; Save OAM Ptr

    ld d, h
    ld e, l

    ; Calculate Genome Address
    ld bc, OFF_ENEMY_GENOME_INDEX 
    add hl, bc
    ld a, [hl]      ; Genome Index

    ld l, a
    ld h, 0
    ld b, h
    ld c, l
    add hl, hl      ; x2
    add hl, hl      ; x4
    add hl, bc      ; x5
    add hl, hl      ; x10
    add hl, bc      ; x11 (Struct Size)
    ld bc, GENOME_BASE
    add hl, bc      ; HL = Genome RAM Address

    ; Check Max Fitness Count
    push hl
    ld bc, OFF_GENOME_FITNESS_COUNT
    add hl, bc
    ld a, [hl]
    cp GENOME_FITNESS_MAX_COUNT
    jr nc, .skip_fitness_save
    
    inc [hl]        ; Count++
    pop hl          

    ; Add Fitness Value to Sum
    push hl
    ld hl, OFF_ENEMY_FIT
    add hl, de
    ld a, [hli]     ; Load Enemy Fitness (Low)
    ld b, a
    ld c, [hl]      ; Load Enemy Fitness (High)
    pop hl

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
    pop de  
    pop bc  
    pop hl  
    
    ; F) Despawn Enemy
    xor a
    ld [de], a          ; Hide Sprite from Screen

    ; Start Respawn Timer
    push hl             
    ld bc, OFF_ENEMY_STATE
    add hl, bc          
    ld a, ENEMY_RESPAWN_DELAY
    ld [hl], a          
    pop hl              


.next_enemy:
    ld bc, ENEMY_STRUCT_SIZE
    add hl, bc          ; Move Logic Pointer to next enemy
    
    inc de
    inc de
    inc de
    inc de              ; Move Screen Pointer to next enemy
    
    pop bc              ; Restore Loop Counter
    dec b
    jp nz, .enemy_loop
    ret


scan_for_weapon_hit:
; ======================================================================================================    
; FUNCTION: Scans all active weapon sprites for overlap with target B,C (Y,X)
; ======================================================================================================    
    ld hl, _OAMRAM + (20 * 4)   ; Weapon OAM Start
    
    ld a, [wWeaponSpriteCount]  ; Check how many sprites are active
    and a
    ret z               ; 0 sprites -> Return Miss
    
    ld e, a             ; Loop Counter

.search_loop:
    inc hl
    inc hl              ; Skip to Tile ID
    ld a, [hl]          ; Load ID
    dec hl
    dec hl              ; Back to Y

    ; Filter: Only check valid weapon tiles
    cp 30 
    jr c, .next_candidate
    cp 40
    jr nc, .next_candidate
    
    ; Check Y Collision
    ld a, [hli]       ; Load Y, Inc to X
    sub b             ; SpriteY - EnemyY
    bit 7, a
    jr z, .pos_y
    cpl
    inc a

.pos_y:
    cp HIT_DIST       ; e.g. 8 pixels
    jr nc, .miss_candidate_x 

    ; Check X Collision
    ld a, [hl]        ; Load X
    sub c             ; SpriteX - EnemyX
    bit 7, a
    jr z, .pos_x
    cpl
    inc a

.pos_x:
    cp HIT_DIST
    jr nc, .miss_candidate_x 

    ; HIT!
    ld a, 1
    
    push af             
    push bc
    push de
    push hl
    ld a, SFX_HIT_ENEMY 
    call play_sfx       
    pop hl
    pop de
    pop bc
    pop af

    ret

.miss_candidate_x:
    dec hl  ; Re-align to Y byte
            
.next_candidate:
    ; Jump 4 bytes to next sprite
    inc hl
    inc hl
    inc hl
    inc hl
    
    dec e
    jr nz, .search_loop
    
    xor a ; Return 0 (Miss)
    ret




GetNearestEnemyDir:
; ======================================================================================================    
; FUNCTION: Auto-Aim Logic
; DESCRIPTION: Scans all enemies to find the one with the smallest Manhatten distance to player.
; RETURNS: Direction ID (0-7) in A
; ======================================================================================================    
    ld a, [wPlayerDir]
    ld [wTemp], a       ; Default: Face current direction
    
    ld a, 255           
    ld b, a             ; B = Current Minimum Distance (Init with Max)

    ld hl, wEnemyData
    ld c, ENEMY_COUNT   

.loop:
    push bc             ; Save MinDist & Counter
    push hl             ; Save Ptr

    ld de, OFF_ENEMY_CURRENT_HP  
    add hl, de
    ld a, [hl]                   
    or a                         
    jp z, .next_enemy   ; Skip dead enemies

    pop hl              
    push hl             


    ; --- Distance Calculation (8-Bit Torus Math) ---
    ; Works correctly even across screen wrapping edges.

    ; Y Dist
    ld a, [hli]         ; Load Y Low
    ld e, a
    inc hl              ; Skip Y High
    
    ld a, [wPlayerY]    
    sub e               
    
    bit 7, a            ; Abs()
    jr z, .dy_pos
    cpl
    inc a

.dy_pos:
    ld e, a             ; E = Abs(dy)

    ; X Dist
    ld a, [hli]         ; Load X Low
    ld d, a
    
    ld a, [wPlayerX]
    sub d               
    
    bit 7, a            ; Abs()
    jr z, .dx_pos
    cpl
    inc a

.dx_pos:
    ld d, a             ; D = Abs(dx)


    ; --- Compare ---
    ld a, e             
    add d               ; A = DistY + DistX
    jr c, .next_enemy   ; Overflow > 255 -> Too far

    cp b                
    jr nc, .next_enemy  ; If Dist >= MinDist -> Not closer

    ; Found new closest!
    ld b, a             ; Update MinDist
    
    ; Calc Angle for this specific enemy
    pop hl              
    push hl             
    
    push bc             
    call CalcAngleToEnemy
    ld [wTemp], a       ; Store best direction so far
    pop bc              
    

.next_enemy:
    pop hl              
    ld de, ENEMY_STRUCT_SIZE
    add hl, de          
    
    pop de              ; Retrieve old B/C
    ld c, e             ; Restore Loop Counter
    ; Keep B (MinDist) from current iteration
    
    dec c
    jp nz, .loop

    ld a, [wTemp]       ; Return best direction
    ret


CalcAngleToEnemy:
; ======================================================================================================    
; FUNCTION: Determine cardinal/ordinal direction to target
; INPUT: HL = Pointer to Enemy Y Low
; OUTPUT: A = Direction ID (0-7)
; ======================================================================================================    
    ; Load coordinates and calculate signed differences (dx, dy)
    ld a, [hli]         ; Enemy Y
    ld e, a
    inc hl              
    
    ld a, [wPlayerY]    
    ld c, a             
    ld a, e             
    sub c               ; dy = Enemy - Player
    ld e, a             
    
    ld a, [hli]         ; Enemy X
    ld c, a
    
    ld a, [wPlayerX]    
    ld d, a
    ld a, c
    sub d               ; dx = Enemy - Player
    ld c, a             
    
    ; Calculate Absolute Values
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

    ; --- Determine Angle Sector ---
    ; If Abs(dy) > 2 * Abs(dx) -> Vertical
    ; If Abs(dx) > 2 * Abs(dy) -> Horizontal
    ; Else -> Diagonal

    ld a, h
    add a               ; 2 * dx
    cp d
    jr c, .vertical     

    ld a, d
    add a               ; 2 * dy
    cp h
    jr c, .horizontal   

    jr .diagonal

.vertical:
    bit 7, e            ; Check sign of dy
    jr nz, .up          ; Negative = Up
    ld a, DIR_DOWN
    ret
    .up:
    ld a, DIR_UP
    ret

.horizontal:
    bit 7, c            ; Check sign of dx
    jr nz, .left        ; Negative = Left
    ld a, DIR_RIGHT
    ret
    .left:
    ld a, DIR_LEFT
    ret

.diagonal:
    bit 7, e            ; Check Y Sign
    jr nz, .diag_north
    
    bit 7, c            ; Check X Sign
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