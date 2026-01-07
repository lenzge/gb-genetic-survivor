SECTION "WeaponCode", ROM0


init_weapon:
; ======================================================================================================    
    xor a
    ld [wWeaponCooldown], a
    ld [wWeaponActive], a
    ld [wWeaponStep], a      
    ld [wWeaponTimer], a
    
    ld a, WEAPON_SPREAD_90                 
    ld [wWeaponSpread], a    

    ld a, WEAPON_WIDTH_1    
    ld [wWeaponWidth], a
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


    ld a, [wWeaponStep]     ; Move wave forward
    add WEAPON_WAVE_SPEED    
    ld [wWeaponStep], a
    
    cp WEAPON_WAVE_MAX_DIST ; Check if Reached Max Distance
    jr nc, .end_attack       
    
    ret

    .end_attack:
    xor a
    ld [wWeaponActive], a

    
    ld a, WEAPON_COOLDOWN   ; Set the separate Cooldown Timer ("Reload time")
    ld [wWeaponCooldown], a
    ret


; ----------------------------------------------------------------
; Draw Weapon (THE WAVE)
; ----------------------------------------------------------------
draw_weapon:
    ld a, [wWeaponActive]
    and a
    jr z, .hide_weapon       ; Hide weapon if not active

    ld a, [wWeaponBaseDir]
    ld b, a                  
    
    ld a, [wWeaponSpread]     
    ld c, a                  
    
    ; Start OAM writing at Sprite #20
    ld hl, _OAMRAM + (20 * 4) 

    ; --- WAVE 1 (Center) ---
    ld a, b                  
    call draw_single_wave
    
    ; --- WAVE 2 ---
    ld a, c
    cp WEAPON_SPREAD_180        
    jr c, .done
    
    ld a, b
    add 4                    
    and 7                    
    call draw_single_wave

    ; --- WAVE 3 & 4 ---
    ld a, c
    cp WEAPON_SPREAD_360        
    jr c, .done
    
    ld a, b
    add 2                    
    and 7
    call draw_single_wave
    
    ld a, b
    add 6                    
    and 7
    call draw_single_wave

    .done:
    ; --- NEW: Calculate Sprite Count ---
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



; ----------------------------------------------------------------
; Helper: Draw Single Wave Sprite (And its width-extensions)
; Input: A = Direction (0-7), HL = OAM Pointer
; Returns: HL updated to next free OAM slot
; ----------------------------------------------------------------
draw_single_wave:
    ld [wTemp], a       ; Save Direction globally
    push bc             ; Save Context (Caller BC)
    push hl             ; Save OAM Pointer
    
    ; 2. Calculate Center
    ld e, a
    ld d, 0
    ld hl, WaveDirTable
    add hl, de
    add hl, de
    ld a, [hli] ; Y Fac
    ld d, a
    ld a, [hl]  ; X Fac
    ld e, a
    
    ; Scale Dist
    ld a, [wWeaponStep]
    ld c, a
    ld a, [wTemp]
    bit 0, a
    jr z, .math_real
    ; Diagonal Correction (D * 0.75)
    ld a, c
    srl a
    srl a
    ld l, a
    ld a, c
    sub l
    ld c, a
    
    .math_real:
    ; Calc Y
    ld a, d
    call ApplyFactorToDist 
    add PLAYER_RENDER_Y
    ld b, a ; Center Y
    
    ; Calc X
    ld a, e
    call ApplyFactorToDist 
    add PLAYER_RENDER_X
    ld c, a ; Center X
    
    ; Get Tile/Attr
    ld a, [wTemp]
    ld e, a
    ld d, 0
    ld hl, WaveStyleTable
    add hl, de
    add hl, de
    ld a, [hli] ; Tile
    ld d, a
    ld a, [hl]  ; Attr
    ld e, a
    
    ; 3. Draw Center (Always Full Tile)
    pop hl      ; Restore OAM Pointer
    call WriteSpriteToOAM
    ; HL is now updated (Next Sprite)

    ; 4. Draw Wings (Dynamic Tiles & Growth)
    ld a, [wWeaponWidth]
    and a
    jp z, .done_drawing ; If width 0, done
    
    ; --- PREPARE STACK FOR LOOP ---
    push de ; Global Base Tile/Attr
    push bc ; Global Center Y/X
    push hl ; Global OAM Pointer (Updated)
    
    ; Calc Perp Vector
    ld a, [wTemp] 
    ld e, a
    ld d, 0
    ld hl, WavePerpTable
    add hl, de
    add hl, de
    ld a, [hli]
    ld b, a ; B = Perp Y
    ld a, [hl]
    ld c, a ; C = Perp X
    
    push bc ; Global Perp Y/X
    
    ld a, [wWeaponWidth]
    ld d, a ; D = Loop Counter (Max Width Level)
    
    .width_loop:
        ; ---------------------------------------------------------
        ; 1. CALCULATE OFFSET & CLAMPING
        ; ---------------------------------------------------------
        
        ld e, d     ; E = Target Offset (1px spacing)
        
        ; Limit Calculation (Dynamic Growth)
        push bc     ; Save Perp (Stack Depth: +2)
        ld a, [wWeaponStep]
        sub 8
        jr c, .force_clamp_zero
        
        ld b, a     ; B = Limit
        
        ld a, e
        cp b
        jr c, .offset_ok
        
        ld a, b     ; Clamp
        ld e, a
        and a
        jr z, .skip_wing_draw ; Hidden
        
        jr .offset_ok

        .force_clamp_zero:
        xor a
        ld e, a
        jr .skip_wing_draw

        .offset_ok:
        pop bc      ; Restore Perp
        
        ; ---------------------------------------------------------
        ; 2. TILE SELECTION (MORPHING)
        ; ---------------------------------------------------------
        push de     ; Save Loop/Offset
        push bc     ; Save Perp
        
        ; Determine Tile Modifier based on distance E
        ld a, e     ; Get Offset
        cp 3
        jr c, .use_small
        cp 6
        jr c, .use_medium
        
        ; .use_full:
        xor a       ; Modifier 0
        jr .set_tile
        
        .use_medium:
        ld a, 3     ; Modifier 3
        jr .set_tile
        
        .use_small:
        ld a, 6     ; Modifier 6
        
        .set_tile:
        ld b, a     ; B = Tile Modifier
        
        ; Load Base Tile from Stack (Global Tile at SP+10)
        ld hl, sp+10 
        inc hl       ; Point to High Byte (Tile ID)
        ld a, [hl]   ; Load Base Tile
        add b        ; Add Modifier
        ld d, a      ; D = New Tile ID
        
        dec hl       ; Point to Low Byte (Attr)
        ld a, [hl]   
        ld e, a      ; E = Attr
        
        ; ---------------------------------------------------------
        ; 3. DRAW WINGS
        ; ---------------------------------------------------------
        
        ; Restore Offset E from stack (SP+2)
        ld hl, sp+2 
        ld a, [hl]
        push de     ; Save Tile/Attr for Wing 2!
        ld e, a     ; E = Offset
        
        
        ; --- WING 1 (Positive) ---
        ld hl, sp+3 ; Perp Y (Inside saved BC at SP+2)
        ld a, [hl]  
        call ApplyFactorE
        ld b, a     ; Offset Y
        
        ld hl, sp+11 ; Global Center Y
        ld a, [hl]
        add b
        ld b, a     ; Final Y
        
        ld hl, sp+2 ; Perp X (C)
        ld a, [hl]  
        call ApplyFactorE
        ld c, a     ; Offset X
        
        ld hl, sp+10 ; Global Center X
        ld a, [hl]
        add c
        ld c, a     ; Final X
        
        pop de      ; Recover Tile/Attr
        push de     ; Save again
        call WriteWingSprite_Helper

        ; --- WING 2 (Negative) ---
        
        ; Restore Offset E
        ld hl, sp+4 ; Offset DE is at +4 now
        ld a, [hl]
        ld e, a     
        
        ; Restore Perp
        ld hl, sp+3 ; Perp Y (B) is at +3
        ld a, [hl]  
        cpl
        inc a       
        call ApplyFactorE
        ld b, a
        
        ld hl, sp+11 ; Center Y
        ld a, [hl]
        add b
        ld b, a     

        ld hl, sp+2 ; Perp X (C)
        ld a, [hl]  
        cpl
        inc a       
        call ApplyFactorE
        ld c, a
        
        ld hl, sp+10 ; Center X
        ld a, [hl]
        add c
        ld c, a     
        
        pop de ; Restore Tile/Attr into D/E
        call WriteWingSprite_Helper
        
        ; Restore Loop Stack
        pop bc ; Pop Perp
        pop de ; Pop Loop/Offset
        
        jr .next_iter

        .skip_wing_draw:
        pop bc ; Restore Perp
        
        .next_iter:
        dec d
        jp nz, .width_loop

    ; Cleanup Stack (4 Pushes)
    pop bc ; Perp
    pop hl ; OAM
    pop bc ; Center
    pop de ; Tile
    
    .done_drawing:
    pop bc ; Original Context
    ret


; ----------------------------------------------------------------
; HELPER FUNCTIONS (GLOBAL)
; ----------------------------------------------------------------

WriteWingSprite_Helper:
    push hl 
    
    ld hl, sp+10
    ld a, [hli]
    ld h, [hl]
    ld l, a     ; HL = OAM Ptr
    
    ld a, l
    cp 160
    jr nc, .skip_write
    
    ld a, b
    ld [hli], a
    ld a, c
    ld [hli], a
    
    ld a, d
    ld [hli], a
    ld a, e
    ld [hli], a
    
    .skip_write:
    ld d, h
    ld e, l
    ld hl, sp+10
    ld a, e
    ld [hli], a
    ld [hl], d
    
    pop hl 
    ret


ApplyFactorToDist:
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

ApplyFactorE:
    and a
    jr z, .ret_zero
    bit 7, a
    jr nz, .ret_neg_e
    ld a, e
    ret
    .ret_neg_e:
    ld a, e
    cpl
    inc a
    ret
    .ret_zero:
    xor a
    ret


WriteSpriteToOAM:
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

; ----------------------------------------------------------------
; LOOKUP TABLES
; ----------------------------------------------------------------

WaveDirTable:
    db  0,  1   ; 0 Right
    db -1,  1   ; 1 RightUp
    db -1,  0   ; 2 Up
    db -1, -1   ; 3 LeftUp
    db  0, -1   ; 4 Left
    db  1, -1   ; 5 LeftDown
    db  1,  0   ; 6 Down
    db  1,  1   ; 7 RightDown

WavePerpTable:
    db -1,  0   ; 0 Right -> Up
    db -1, -1   ; 1 RightUp -> TopLeft
    db  0, -1   ; 2 Up -> Left
    db  1, -1   ; 3 LeftUp -> BotLeft
    db  1,  0   ; 4 Left -> Down
    db  1,  1   ; 5 LeftDown -> BotRight
    db  0,  1   ; 6 Down -> Right
    db -1,  1   ; 7 RightDown -> TopRight

; -------------------------------------------------------------
; WAVE STYLE TABLE (FIXED ORIENTATION)
; -------------------------------------------------------------
WaveStyleTable:
    ; ID 30 = Horizontal (-), ID 31 = Vertical (|), ID 32 = Diag (\)
    
    db  WEAPON_TILE_V,  0                        ; 0 Right -> Use VERTICAL
    db  WEAPON_TILE_D,  0                        ; 1 RightUp
    db  WEAPON_TILE_H,  0                        ; 2 Up    -> Use HORIZONTAL
    db  WEAPON_TILE_D,  OAMF_XFLIP               ; 3 LeftUp
    db  WEAPON_TILE_V,  0                        ; 4 Left  -> Use VERTICAL
    db  WEAPON_TILE_D,  0                        ; 5 LeftDown
    db  WEAPON_TILE_H,  0                        ; 6 Down  -> Use HORIZONTAL
    db  WEAPON_TILE_D,  OAMF_XFLIP               ; 7 RightDown


; ================================================================
; VISUAL COLLISION CHECK
; ================================================================

DEF HIT_DIST EQU 8   

check_visual_collision:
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

    ; --- NEW: Check Invincibility (iFrame) ---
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

    ; ==========================
    ; TREFFER! (HIT)
    ; ==========================
    
    ; 1. HP verringern (Damage)
    push hl
    ld bc, OFF_ENEMY_CURRENT_HP
    add hl, bc
    
    ld a, [hl]          ; Load Current HP
    sub PLAYER_DAMAGE
    jr nc, .no_underflow
    xor a               ; If Carry (Underflow), set to 0 (Saturation)
    
    .no_underflow:
    ld [hl], a          ; Store new HP
    pop hl

    ; --- NEW: Set Invincibility Timer ---
    ; If enemy is still alive, give him iFrames so the wave doesn't hit him 60x per second
    or a                ; Check if HP == 0
    jr z, .is_dead
    
    push hl
    ld bc, OFF_ENEMY_INV_TIMER
    add hl, bc
    ld a, ENEMY_HIT_FRAMES  ; 10 Frames
    ld [hl], a
    pop hl
    jp .next_enemy      ; Weiter zum nächsten Gegner

.is_dead:

    ; --- 1. ADD XP ---
    ld hl, wPlayerXP
    ld a, [hl]
    add ENEMY_XP_VAL
    ld [hli], a         ; Store Low
    ld a, [hl]
    adc 0
    ld [hl], a          ; Store High (HL is now wPlayerXP+1)

    ; --- 2. CHECK LEVEL UP ---
    ; Compare wPlayerXP vs wPlayerXPGoal (16-bit)
    
    ; Load Goal High
    ld a, [wPlayerXPGoal+1]
    ld b, a
    ; Compare XP High vs Goal High
    ld a, [hl]          ; XP High
    cp b
    jr c, .skip_level_up        ; XP High < Goal High -> No Level Up
    jr nz, .do_level_up         ; XP High > Goal High -> Level Up!

    ; High bytes are equal, check Low
    ld a, [wPlayerXPGoal]
    ld b, a
    ld a, [wPlayerXP]   ; Need to reload XP Low from variable
    cp b
    jr c, .skip_level_up        ; XP Low < Goal Low -> No Level Up

    ; --- 3. LEVEL UP ROUTINE ---
    .do_level_up:
    
    ; A) Reset XP (Overflow method: XP = XP - Goal)
    ; This ensures we keep extra XP gained (carry over)
    ld hl, wPlayerXP
    ld a, [hl]
    ld bc, wPlayerXPGoal
    ld a, [bc]          ; Load Goal Low
    ld e, a
    inc bc
    ld a, [bc]          ; Load Goal High
    ld d, a
    
    ld a, [hl]          ; Load XP Low
    sub e
    ld [hli], a         ; Store New XP Low
    ld a, [hl]          ; Load XP High
    sbc d
    ld [hl], a          ; Store New XP High
    
    ; B) Increase Level
    ld a, [wPlayerLevel]
    inc a
    ld [wPlayerLevel], a
    
    ; C) Increase Goal (Difficulty Curve)
    ; For now: Add constant to Goal
    ld hl, wPlayerXPGoal
    ld a, [hl]
    add LEVEL_XP_INCREASE
    ld [hli], a
    ld a, [hl]
    adc 0
    ld [hl], a

    ; ==================================================================================
    ; FIX: SAVE FITNESS OF LAST ENEMY
    ; Because init_enemies wipes everything, we must save this enemy's fitness manually
    ; before calling evaluate_generation.
    ; ==================================================================================
    ; (Restore HL to Enemy Pointer HP for logic consistency, though we use stack below)
    pop hl 
    push hl

    push bc
    push de

    ; 1. Calculate Enemy Start (HL is currently pointing to HP Offset from logic above .is_dead)
    ld bc, -OFF_ENEMY_CURRENT_HP
    add hl, bc      ; HL = Enemy Start
    ld d, h
    ld e, l         ; DE = Enemy Start

    ; 2. Get Tile ID / Genome Index (Offset 15)
    ld bc, OFF_ENEMY_GENE_TILE
    add hl, bc
    ld a, [hl]      ; A = Genome Index

    ; 3. Calculate Genome Address: GENOME_BASE + (A * 11)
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

    ; 4. Get Enemy Fitness (from DE + 18)
    push hl         ; Save Genome Ptr
    ld hl, OFF_ENEMY_FIT
    add hl, de
    ld a, [hli]     ; Low
    ld b, a
    ld c, [hl]      ; High
    pop hl          ; Restore Genome Ptr

    ; 5. Add to Sum (Ignore Count limit here to be safe/fast)
    ld de, OFF_GENOME_FITNESS_SUM
    add hl, de
    ld a, [hl]
    add b
    ld [hli], a
    ld a, [hl]
    adc c
    ld [hl], a

    pop de
    pop bc
    pop hl
    ; ==================================================================================
    
    ; --- GENERATION COMPLETE (EVOLUTION) ---
    ; This now only happens on Level Up!
    call evaluate_generation
    call mutate_genome
    call init_enemies
    
    pop bc                  ; Restore Loop Counter
    ret                     ; Abort loop and return (Stack Trick from original code)
    
    .skip_level_up:

    ; 3. If HP == 0 -> Hide Sprite + set timer
    xor a
    ld [de], a          ; Hide from OAM

    ; --- Init Respawn Timer ---
    ; HL points to wEnemyData Start here (because of the pop hl above)
    push hl             ; Save HL (Start) needed for loop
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
    inc hl              
    ld a, [hl]
    dec hl
    dec hl              

    cp 30 
    jr c, .next_candidate
    cp 40
    jr nc, .next_candidate
    
    jr .check_dist

    .check_dist:
    ld a, [hli]       
    sub b             
    bit 7, a
    jr z, .pos_y
    cpl
    inc a
    .pos_y:
    cp HIT_DIST
    jr nc, .miss_candidate_x

    ld a, [hl]        
    sub c             
    bit 7, a
    jr z, .pos_x
    cpl
    inc a
    .pos_x:
    cp HIT_DIST
    jr nc, .miss_candidate_x

    ld a, 1
    ret

    .miss_candidate_x:
    dec hl            

    .next_candidate:
    dec hl
    dec hl
    dec hl
    dec hl
    dec e
    jr nz, .search_loop
    
    xor a
    ret


; ==============================================================================
; AUTO-AIM LOGIC (FIXED FOR WRAPPING WORLD)
; ==============================================================================
GetNearestEnemyDir:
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

    ; =========================================================================
    ; 8-BIT WRAPPING MATH FOR DISTANCE
    ; We treat the world as a 256x256 Torus.
    ; Distance = Abs(Enemy - Player) using 8-bit signed interpretation
    ; =========================================================================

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
    
    ; --- FIX: Restore Counter (C) but KEEP updated MinDist (B) ---
    pop de              ; D = Old B, E = Old C
    ld c, e             ; Restore C (Counter) from Stack
    ; We ignore D (Old MinDist) and keep B (Current MinDist)
    
    dec c
    jp nz, .loop

    ld a, [wTemp]
    ret


CalcAngleToEnemy:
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


; ==============================================================================
; TILE DATA (1 PIXEL WIDTH)
; ==============================================================================

weapon_tiles_start:
    ; --- TILE 7: Horizontal FULL (1px wide) ---
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000 ; Center Row
    dw `11111111 ; The Line (1px height)
    dw `00000000
    dw `00000000
    dw `00000000

    ; --- TILE 8: Vertical FULL (1px wide) ---
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000

    ; --- TILE 9: Diagonal FULL (1px wide) ---
    dw `10000000
    dw `01000000
    dw `00100000
    dw `00010000
    dw `00001000
    dw `00000100
    dw `00000010
    dw `00000001
    
    ; --- TILE 10: Horizontal MEDIUM (Base+3) ---
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000 
    dw `00111100 ; Shorter Line (1px height)
    dw `00000000
    dw `00000000
    dw `00000000

    ; --- TILE 11: Vertical MEDIUM (Base+3) ---
    dw `00000000
    dw `00000000
    dw `00010000 ; Shorter height
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00000000
    dw `00000000

    ; --- TILE 12: Diagonal MEDIUM (Base+3) ---
    dw `00000000
    dw `00000000
    dw `00100000
    dw `00010000
    dw `00001000
    dw `00000000
    dw `00000000
    dw `00000000

    ; --- TILE 13: Horizontal SMALL (Base+6) ---
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00011000 ; Tiny Line (1px height)
    dw `00000000
    dw `00000000
    dw `00000000

    ; --- TILE 14: Vertical SMALL (Base+6) ---
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00010000 ; Tiny Line
    dw `00010000
    dw `00000000
    dw `00000000
    dw `00000000

    ; --- TILE 15: Diagonal SMALL (Base+6) ---
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00010000 ; Tiny Dot
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000

weapon_tiles_end: