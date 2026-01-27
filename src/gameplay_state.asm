SECTION "Gameplay State", ROM0

; ======================================================================================================
; INITIALIZATION & RELOAD LOGIC
; ======================================================================================================

init_gameplay_state:
; ======================================================================================================
; FUNCTION: Hard Reset
; DESCRIPTION: Call this ONLY when starting a brand new game (Title Screen -> Game).
;              It wipes all player stats, level, XP, and resets the timer.
; ======================================================================================================
    
    ; 1. Turn off LCD to prevent visual glitches while loading data
    call stop_lcd_safe

    ; --- GAMEPLAY RESET (STATS) ---
    ; Clear global counters
    xor a
    ld [wKillCount], a
    ld [wLevelUpTimer], a
    ld [wGameTimeSeconds], a
    ld [wGameTimeSeconds+1], a

    ; Reset Player World Position to center of map (128, 128)
    ld a, 128               
    ld [wPlayerX], a        
    ld [wPlayerY], a        
    xor a                   
    ld [wPlayerX+1], a       
    ld [wPlayerY+1], a      

    ; Reset Player Health & Max Health
    ld a, PLAYER_START_HP
    ld [wPlayerHP], a
    ld [wPlayerMaxHP], a

    ; Reset Movement Stats
    ld a, PLAYER_MOVE_DELAY
    ld [wPlayerMoveDelay], a
    
    xor a
    ld [wPlayerBoostThreshold], a
    ld [wPlayerBoostTimer], a
    ld [wPlayerInvTimer], a 

    ; Reset Combat Stats
    ld a, PLAYER_DAMAGE
    ld [wPlayerDamage], a

    ; Reset XP & Level
    xor a
    ld [wPlayerXP], a
    ld [wPlayerXP+1], a
    
    ld a, 1
    ld [wPlayerLevel], a
    
    ; Set initial XP Goal
    ld a, PLAYER_START_XP_GOAL
    ld [wPlayerXPGoal], a
    xor a
    ld [wPlayerXPGoal+1], a

    ; Reset Weapon (Cooldowns, Active State)
    call init_weapon

    ; Continue directly to Visual Reload...
    jr reload_gameplay_data


reload_gameplay_state:
; ======================================================================================================
; FUNCTION: Soft Reset (Visuals Only)
; DESCRIPTION: Call this when returning from the Upgrade Screen.
;              It keeps Player HP, XP, and Level intact, but reloads the
;              VRAM tiles and maps because the Upgrade Screen overwrote them.
; ======================================================================================================
    call stop_lcd_safe

reload_gameplay_data:
    ; --- 2. VISUAL RELOAD (GRAPHICS & MAPS) ---
    
    ; --- Restore VRAM Tiles ---
    ; Since the Upgrade Screen used VRAM for its own UI, we must reload everything.
    
    ; Load Enemy Tiles ($8000)
    ld de, enemy_tile
    ld hl, $8000
    ld bc, enemy_tile_end - enemy_tile
    call memcopy

    ; Load Player Tiles ($8100)
    ld de, player_tile_start
    ld hl, $8100
    ld bc, player_tile_end - player_tile_start
    call memcopy

    ; Load Background Tiles ($8140)
    ld de, background_tiles_start
    ld hl, $8140
    ld bc, background_tiles_end - background_tiles_start
    call memcopy

    ; Load Weapon Tiles ($81E0)
    ld de, weapon_tiles_start       
    ld hl, $81E0                    
    ld bc, weapon_tiles_end - weapon_tiles_start
    call memcopy

    ; Load HUD Tiles ($8280)
    ld de, hud_tiles_start
    ld hl, $8280
    ld bc, hud_tiles_end - hud_tiles_start
    call memcopy

    ; Load Common UI/Upgrade Tiles ($8300)
    ld de, upgrade_tiles_start
    ld hl, $8300
    ld bc, upgrade_tiles_end - upgrade_tiles_start
    call memcopy

    ; --- Restore Background Map ---
    ld de, background_map_start
    ld hl, _SCRN0   ; Map Base Address ($9800)
    ld bc, background_map_end - background_map_start
    call memcopy


    ; --- Setup Window Map (HUD) ---
    ; 1. Clear Window Area with Empty Tile (ID 42)
    ld a, 42        
    ld hl, _SCRN1   ; Window Base Address ($9C00)
    ld bc, 1024     
    call memfill

    ; 2. Draw Static HUD Labels
    ld hl, _SCRN1   
    ld a, 40        ; Tile "HP"
    ld [hli], a     

    ld hl, _SCRN1 + 32
    ld a, 43        ; Tile "Lvl"
    ld [hli], a     
    ld a, 44        ; Tile "Cap"
    ld [hli], a


    ; --- Configure Window Position ---
    ld a, 130               
    ld [rWY], a             ; Y Position (Bottom of screen)
    ld a, 8                       
    ld [rWX], a             ; X Position (Left aligned + offset 7)


    ; --- Reset Entities (Visuals Only) ---
    ; We respawn enemies to avoid logic glitches (like an enemy existing outside the new camera view),
    ; but Player Stats (HP, DMG) remain untouched.
    call init_enemies

    ; Clear OAM (Sprite Memory) to remove leftover sprites from Upgrade Screen
    ld a, 0
    ld b, 160               
    ld hl, _OAMRAM          
.clear_oam:
    ld [hli], a             
    dec b 
    jp nz, .clear_oam        

    ; Re-initialize Sprite OAM slots for Player and Enemies
    call init_player_sprite
    call init_enemy_sprites


    ; --- Display Setup ---
    ; Configure Palettes (Standard)
    ld a, %11100100         
    ld [rBGP], a            
    ld [rOBP0], a           
    ld [rOBP1], a           

    ; Enable LCD with specific flags:
    ; LCD ON, Window Use $9C00, Window ON, BG Tiles $8000, Sprites ON, BG ON
    ld a, LCDCF_ON | LCDCF_WIN9C00 | LCDCF_WINON | LCDCF_BG8000 | LCDCF_OBJON | LCDCF_BGON
    ld [rLCDC], a                                             

    ; Reset Animation Timers
    xor a
    ld [wPlayerAnimFrame], a 
    ld a, PLAYER_MOVE_ANIM_SPEED  
    ld [wPlayerAnimTimer], a

    ; Ensure Camera is centered on player immediately
    call update_camera_variables

    ret


; ======================================================================================================
; MAIN GAME LOOP
; ======================================================================================================

update_gameplay_state:
; ======================================================================================================
    
    ; --- PHASE 1: GAME LOGIC --------------------------------------------------------------------------
    
    ; 1. Death Check
    ld a, [wPlayerHP]
    and a               ; Check if HP == 0
    jp z, Gameplay_HandleDeath
    
    ; 1b. Overflow Protection (Safety)
    ; If HP suddenly jumps > 200 (underflow from 0 -> 255), force death.
    cp 200
    jr nc, .force_death
    jr .check_death_done
.force_death:
    xor a
    ld [wPlayerHP], a
    jp Gameplay_HandleDeath
.check_death_done:

    ; 2. Time Update (Seconds Counter)
    ld a, [wFrameCounter]
    inc a
    ld [wFrameCounter], a
    cp 60                   ; 60 Frames = 1 Second
    jr nz, .time_ok
    
    ; Second has passed
    xor a
    ld [wFrameCounter], a
    ld hl, wGameTimeSeconds
    inc [hl]                ; Low Byte
    jr nz, .time_ok
    inc hl
    inc [hl]                ; High Byte (if Low overflowed)
.time_ok:

    ; 3. Entity Updates
    call update_player
    call check_player_collision
    call update_weapon
    call update_enemies   
    call update_camera_variables 

    ; 4. Level Up Check
    ; We use a timer so the Level Up screen doesn't appear instantly.
    ; This allows the player to see the XP bar fill up or the enemy die.
    ld a, [wLevelUpTimer]
    and a
    jr z, .no_pending_levelup
    
    dec a
    ld [wLevelUpTimer], a
    jr nz, .no_pending_levelup
    
    ; Timer reached 0 -> Trigger Level Up!
    call PerformLevelUp
    ret
    
.no_pending_levelup:

    ; 5. Prepare Visuals (Shadow OAM)
    call draw_player
    call draw_enemies
    call draw_weapon
    call check_visual_collision


    ; --- PHASE 2: RENDERING ---------------------------------------------------------------------------

    ; 1. Draw HUD
    ; (Writes directly to VRAM or Buffer, usually safe if timed correctly)
    call draw_hud

    ; 2. Wait for VBlank
    ; This synchronizes the game to 60 FPS and ensures we don't write to VRAM
    ; while the screen is drawing (preventing tearing).
    ; Note: The Audio Interrupt runs during this halt state.
    halt
    nop

    ; 3. Hardware Update (DMA)
    ; Transfers the Shadow OAM (calculated in Phase 1) to the actual GPU OAM.
    call hOAMDMA          
    call update_camera_hardware 
    ret


; ======================================================================================================
; HELPER FUNCTIONS
; ======================================================================================================

Gameplay_HandleDeath:
    call stop_music         ; Silence audio
    ld a, SFX_GAME_OVER
    call request_sfx
    
    ; Check if score is high enough for leaderboard
    call check_new_highscore
    jr c, Gameplay_HandleHighscore
    
    ; If not highscore, go to Leaderboard display
    ld a, STATE_LEADERBOARD
    ld [wGameState], a
    call init_leaderboard
    ret

Gameplay_HandleHighscore:
    ; If Highscore, go to Name Entry screen
    ld a, STATE_NAME_ENTRY
    ld [wGameState], a
    call init_name_entry
    ret

PerformLevelUp:
    ; --- 1. Calculate XP Overflow ---
    ; New XP = Current XP - XP Goal
    ld hl, wPlayerXP
    ld a, [hl]          ; Load Current XP Low
    ld bc, wPlayerXPGoal
    ld a, [bc]          ; Load Goal Low
    ld e, a
    inc bc
    ld a, [bc]          ; Load Goal High
    ld d, a
    
    ld a, [hl]          
    sub e               ; Current - Goal
    ld [hli], a         ; Store new XP Low
    ld a, [hl]          
    sbc d               ; Current High - Goal High - Carry
    ld [hl], a          ; Store new XP High
    
    ; --- 2. Increase Level ---
    ld a, [wPlayerLevel]
    inc a
    ld [wPlayerLevel], a
    
    ; --- 3. Increase XP Goal ---
    ld hl, wPlayerXPGoal
    ld a, [hl]
    add LEVEL_XP_INCREASE
    ld [hli], a
    ld a, [hl]
    adc 0
    ld [hl], a
    
    ; --- 4. Evolution Logic (Optional) ---
    ; Example: Evolve enemies every odd level
    ld a, [wPlayerLevel]
    bit 0, a
    jr z, .skip_evolution
    call evaluate_generation
    call mutate_genome
.skip_evolution:
    
    ; --- 5. Switch to Upgrade Screen ---
    ld a, STATE_UPGRADE_SCREEN
    ld [wGameState], a
    call init_upgrade_state
    ret


draw_hud:
; ======================================================================================================
; Draws the HP Bar and XP Bar into the Window Layer
; NOTE: This writes directly to VRAM ($9C00+). To prevent graphical glitches ("Snow"),
; we check the STAT register to ensure we only write when the GPU is NOT accessing VRAM.
; ======================================================================================================

    ; --- HP BAR ---
    ; Calculate how many "Full Heart" tiles (10 HP = 1 Tile)
    ld a, [wPlayerHP]
    ld c, 0
.count_loop:
    sub 10
    jr c, .count_finished
    inc c
    jr .count_loop
.count_finished:
    
    ; Limit visual bar length to 18 tiles
    ld a, c
    cp 19
    jr c, .limit_ok
    ld c, 18
.limit_ok:

    ld hl, _SCRN1 + 18      ; Start Position (Right side of HP row)
    ld b, 18                ; Total Bar Width
    
.draw_hp_loop:
    ld a, b
    cp c
    jr z, .draw_full_hp     ; If Index == Calculated Count -> Draw Full
    jr c, .draw_full_hp     ; If Index < Calculated Count -> Draw Full
    ld a, 42                ; Else -> Draw Empty Tile
    jr .write_tile_hp
.draw_full_hp:
    ld a, 41                ; Full HP Tile ID
    
.write_tile_hp:
    ld d, a                 ; Store tile ID in D
    
    ; WAIT FOR VRAM ACCESS (Safety)
    .wait_hp:
    ldh a, [rSTAT]          
    and 2                   ; Check Mode Flag
    jr nz, .wait_hp         ; Wait if VRAM is busy
    
    ld a, d                 
    ld [hld], a             ; Write tile and move LEFT
    dec b                   
    jr nz, .draw_hp_loop 


    ; --- XP BAR ---
    ; Math: Calculate fill ratio based on [wPlayerXP] / [wPlayerXPGoal]
    ; Step Size Calculation
    ld a, [wPlayerXPGoal]
    ld c, a
    ld a, [wPlayerXPGoal+1]
    ld b, a
    
    ; Divide Goal by 16 (approx) to get size of one "chunk"
    srl b
    rr c
    srl b
    rr c
    srl b
    rr c
    srl b
    rr c
    
    ld a, b
    or c
    jr nz, .step_ok_xp
    inc c               ; Ensure step size is at least 1
.step_ok_xp:

    ; Calculate how many chunks are filled
    ld a, [wPlayerXP]
    ld l, a
    ld a, [wPlayerXP+1]
    ld h, a
    ld d, 0             ; D = Filled Chunks Count
    
.calc_xp_loop:
    ld a, l
    sub c
    ld l, a
    ld a, h
    sbc b
    ld h, a
    jr c, .calc_xp_done ; If CurrentXP < StepSize, stop
    
    inc d               ; Increment filled chunks
    ld a, d
    cp 16               ; Max width 16 tiles
    jr c, .calc_xp_loop
    ld d, 16            ; Cap at 16
    
.calc_xp_done:

    ; Draw the Bar
    ld hl, _SCRN1 + 34  ; Start Position for XP Bar
    ld b, 0             ; Loop Counter
    
.draw_xp_loop:
    ld a, b
    cp d
    jr nc, .draw_empty_xp
    ld a, 45            ; Full XP Tile
    jr .push_tile_xp
.draw_empty_xp:
    ld a, 46            ; Empty XP Tile

.push_tile_xp:
    ld e, a
    
    ; WAIT FOR VRAM ACCESS
    .wait_xp:
    ldh a, [rSTAT]
    and 2
    jr nz, .wait_xp
    
    ld a, e
    ld [hli], a         ; Write tile and move RIGHT
    inc b
    ld a, b
    cp 16
    jr c, .draw_xp_loop
    
    ; Draw End Cap
    .wait_cap:
    ldh a, [rSTAT]
    and 2
    jr nz, .wait_cap
    ld a, 47            ; XP Cap Tile
    ld [hli], a
    ret


; --- INPUT HANDLER (RESTORED!) ---
update_keys:
; ======================================================================================================    
; Reads the Joypad register ($FF00 / rP1) to get button states.
; The Game Boy reads directional keys and button keys separately by switching lines.
; ======================================================================================================

; 1. Poll Action Buttons (A, B, Select, Start)
    ld a, P1F_GET_BTN
    call .onenibble
    ld b, a               ; Store in B (Upper nibble = 1111, Lower = Buttons)

; 2. Poll Directions (Right, Left, Up, Down)
    ld a, P1F_GET_DPAD
    call .onenibble
    swap a                ; Move D-Pad bits to Upper Nibble
    
; 3. Combine
    xor a, b              ; Combine both readings
    ld b, a               ; B = Currently pressed buttons (1=Pressed)

; 4. Reset Controller Line
    ld a, P1F_GET_NONE
    ldh [rP1], a

; 5. Update Global Variables
    ld a, [wCurKeys]      ; Load previous frame's keys
    xor a, b              ; Find keys that CHANGED state
    and a, b              ; Filter for keys that changed to PRESSED (Rising Edge)
    ld [wNewKeys], a      ; Store "Just Pressed" keys
    
    ld a, b
    ld [wCurKeys], a      ; Store "Currently Held" keys
    ret

    ; Helper routine to stabilize voltage reading
    .onenibble
    ldh [rP1], a          ; Switch the key matrix line
    call .knownret        ; Burn cycles to let voltage settle
    ldh a, [rP1]          ; Read (ignore, possibly unstable)
    ldh a, [rP1]          ; Read again
    ldh a, [rP1]          ; Read final value
    or a, $F0             ; Mask upper bits
    .knownret
ret