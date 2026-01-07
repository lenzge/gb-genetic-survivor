SECTION "Gameplay State", ROM0


init_gameplay_state:
; ======================================================================================================
    
    call stop_lcd_safe  ; For safe VRAM access

    ; --- Init Variables ---
    xor a
    ld [wKillCount], a      ; Reset Kill Counter
    ld [wLevelUpTimer], a

    ; --- Copy Tiles -----------------------------------------------------------------------------------

    ; --- Enemy (Tile ID 0-15) ---
    ld de, enemy_tile
    ld hl, $8000
    ld bc, enemy_tile_end - enemy_tile
    call memcopy

    ; --- Player (Tile ID 16-19) ---
    ld de, player_tile_start
    ld hl, $8100
    ld bc, player_tile_end - player_tile_start
    call memcopy

    ; --- Background (Tile ID 20-29) ---
    ld de, background_tiles_start
    ld hl, $8140
    ld bc, background_tiles_end - background_tiles_start
    call memcopy

    ; --- Weapon (Tile ID 30-39) ---
    ld de, weapon_tiles_start       
    ld hl, $81E0                    
    ld bc, weapon_tiles_end - weapon_tiles_start
    call memcopy

    ; --- HUD Tiles (Tile ID 40...) ---
    ld de, hud_tiles_start
    ld hl, $8280
    ld bc, hud_tiles_end - hud_tiles_start
    call memcopy

    ; --- Upgrade Screen Tiles ---
    ld de, upgrade_tiles_start
    ld hl, $8300
    ld bc, upgrade_tiles_end - upgrade_tiles_start
    call memcopy

    ; --- Background Map ---
    ld de, background_map_start
    ld hl, _SCRN0   ; $9800
    ld bc, background_map_end - background_map_start
    call memcopy


    ; --- Setup Window Map (HUD) -----------------------------------------------------------------------
    ; We use the Window Layer at _SCRN1 ($9C00).
    
    ; --- Clear Window Map with Empty Tile ---
    ld a, 42                ; Tile ID Empty Bar (Background for HUD)
    ld hl, _SCRN1           ; $9C00 (Window Map Start)
    ld bc, 1024             ; Clear whole map (32x32)
    call memfill


    ; --- Setup Row 1: HP BAR Static Elements ---
    ld hl, _SCRN1   ; Position: Start of Window Map (_SCRN1)
    ld a, 40        ; Tile ID "HP" Logo
    ld [hli], a     ; Draw HP Logo


    ; --- Setup Row 2: XP BAR Static Elements ---
    ld hl, _SCRN1 + 32  ; +32 = Start of 2nd Row in Window Map
    ld a, 43        ; Tile ID 'Lvl' Logo
    ld [hli], a     
    ld a, 44        ; Tile ID XP Bar Left Cap
    ld [hli], a


    ; --- Setup Window Map (HUD) Position ---
    ; Screen Height 144, Window Height 16 (2 Rows)
    ld a, 130               
    ld [rWY], a     ; rWY = 130 puts the window at line 130
    
    ; rWX = 7 is Hardware Zero
    ld a, 8                       
    ld [rWX], a     ; rWX = 8 adds 1 pixel of padding to the left  


    ; --- Init Variables -------------------------------------------------------------------------------

    ; Player position reset
    ld a, 128               
    ld [wPlayerX], a        
    ld [wPlayerY], a        

    xor a                   
    ld [wPlayerX+1], a       
    ld [wPlayerY+1], a      

    call init_enemies

    ; --- Init Player Stats ---
    ld a, PLAYER_START_HP
    ld [wPlayerHP], a
    ld [wPlayerMaxHP], a

    ; --- Init Speed ---
    ld a, PLAYER_MOVE_DELAY
    ld [wPlayerMoveDelay], a
    
    ; Disable Boost initially (0 = Normal Speed, 1 Pixel per frame)
    xor a
    ld [wPlayerBoostThreshold], a
    ld [wPlayerBoostTimer], a
    

    ; --- Init Damage ---
    ld a, PLAYER_DAMAGE
    ld [wPlayerDamage], a
    
    
    xor a
    ld [wPlayerInvTimer], a 

    ; --- Init XP System ---
    xor a
    ld [wPlayerXP], a       ; XP = 0
    ld [wPlayerXP+1], a
    
    ld a, 1
    ld [wPlayerLevel], a    ; Level = 1
    
    ld a, PLAYER_START_XP_GOAL
    ld [wPlayerXPGoal], a   ; Goal Low Byte
    xor a
    ld [wPlayerXPGoal+1], a ; Goal High Byte

    call init_weapon

    ; --- Init Upgradeable Stats ---
    ld a, WEAPON_COOLDOWN
    ld [wPlayerAttackCooldown], a
    
    ld a, WEAPON_WAVE_MAX_DIST
    ld [wPlayerAttackRange], a
    ; Spread & Width are set in init_weapon, so that is fine.


    ; --- Clear OAM RAM ---
    ; Crucial: Sets all Y positions to 0 (Hidden) until drawn
    ld a, 0
    ld b, 160               
    ld hl, _OAMRAM          
    clear_oam:
    ld [hli], a             
    dec b 
    jp nz, clear_oam        


    ; --- Initialize OAM sprite attributes ---
    call init_player_sprite
    call init_enemy_sprites


    ; --- Set palettes ---
    ld a, %11100100         
    ld [rBGP], a            
    ld [rOBP0], a           
    ld [rOBP1], a           ; Safety: Init Palette 1 too


    ; --- LCD on ---
    ; Enable LCD, BG, Objects (Sprites), Window
    ld a, LCDCF_ON | LCDCF_WIN9C00 | LCDCF_WINON | LCDCF_BG8000 | LCDCF_OBJON | LCDCF_BGON
    ld [rLCDC], a                                             


    ; --- Init Player Animation  ---
    xor a
    ld [wPlayerAnimFrame], a 

    ld a, PLAYER_MOVE_ANIM_SPEED  
    ld [wPlayerAnimTimer], a

    ; --- CRITICAL: Init Camera Once ---
    ; So we don't start with Camera at 0,0 which hides sprites
    call update_camera_variables

    ret




update_gameplay_state:
; ======================================================================================================
    
    ; --- PHASE 1: LOGIC -------------------------------------------------------------------------------

    ; --- DEBUG: FORCE LEVEL UP WITH 'B' BUTTON ---
    ;ld a, [wNewKeys]        ; Load newly pressed keys
    ;and PADF_B              ; Check if B is pressed
    ;jr z, .no_debug_levelup ; If not, skip
    ;
    ;call PerformLevelUp     ; Trigger Level Up immediately
    ;ret                     ; End frame early (state switch handled in PerformLevelUp)
    ;
    ;.no_debug_levelup:

    ; --- Calls ---    
    call update_player
    call check_player_collision
    call update_weapon
    call update_enemies   
    call update_camera_variables 

    ; --- Level Up Delay Logic ---
    ld a, [wLevelUpTimer]   ; Load Timer
    and a                   ; Is it 0?
    jr z, .no_pending_levelup
    
    dec a                   ; Timer - 1
    ld [wLevelUpTimer], a   ; Save
    jr nz, .no_pending_levelup ; If not 0, go on
    
    ; TIMER IS 0 -> TRIGGER LEVEL UP
    call PerformLevelUp
    ret


    .no_pending_levelup:

    ; --- Sprite Preparation (Update Shadow OAM) ---
    call draw_player
    call draw_enemies
    call draw_weapon
    call check_visual_collision


    ; --- PHASE 2: RENDERING (VBlank) ------------------------------------------------------------------
    .wait_vblank:
    ld a, [rLY]
    cp 144
    jr c, .wait_vblank


    ; --- Copy sprites (DMA Transfer) ---
    ; This copies Shadow OAM ($C000) to Hardware OAM ($FE00)
    ; Must happen in VBlank!
    call _HRAM          

    call update_camera_hardware 

    ; --- Draw HUD (HP & XP) ---
    call draw_hud

    ret



; PerformLevelUp
; Executed after the delay. Resets XP, bumps Level, triggers Evolution
; THEN switches to Upgrade Screen State
PerformLevelUp:
; ======================================================================================================    
    ; 1) Reset XP (Overflow method: XP = XP - Goal)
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
    
    ; 2) Increase Level
    ld a, [wPlayerLevel]
    inc a
    ld [wPlayerLevel], a
    
    ; 3) Increase Goal (Difficulty Curve)
    ld hl, wPlayerXPGoal
    ld a, [hl]
    add LEVEL_XP_INCREASE
    ld [hli], a
    ld a, [hl]
    adc 0
    ld [hl], a
    
    ; 4) EVOLUTION
    ; Evaluate fitness & create new generation.
    ; But do NOT spawn them yet (init_enemies), so the old sprites stay frozen in background.
    call evaluate_generation
    call mutate_genome
    
    ; 5) CHANGE STATE TO UPGRADE SCREEN
    ld a, STATE_UPGRADE_SCREEN
    ld [wGameState], a
    
    ; Initialize the visual upgrade menu
    call init_upgrade_state
    
    ret



; Draws the health bar AND XP bar dynamically
draw_hud:
; ======================================================================================================

    ; --- PART 1: HP BAR -------------------------------------------------------------------------------
    
    ; --- Calculate Number of Full Segments ---
    ; Segments = CurrentHP / 10
    ld a, [wPlayerHP]       ; Load current HP
    ld c, 0                 ; Init Counter (C)
    
    .count_loop:
    sub 10                  ; Subtract 10
    jr c, .count_finished   ; If A < 10 (Carry set), we are done
    inc c                   ; Else: We have 1 full segment, increment C
    jr .count_loop          ; Repeat
    
    .count_finished:

    ; --- Limit Check ---
    ld a, c         ; Load calculated count
    cp 19           ; Check if count < 19
    jr c, .limit_ok ; If valid, jump
    ld c, 18        ; Clamp to max 18 segments
    
    .limit_ok:      ; C = Segments to draw


    ; --- Draw HP Segments from RIGHT to LEFT ---
    ; Last segment is at _SCRN1 + 18 
    ld hl, _SCRN1 + 18      
    ld b, 18                ; Loop counter (18 Segments)

    .draw_hp_loop:
    ld a, b                 ; Load current loop index 
    cp c                    ; Compare with filled amount 
    jr z, .draw_full_hp     
    jr c, .draw_full_hp     

    ; Empty Segment
    ld a, 42                
    jr .write_tile_hp

    ; Full Segment
    .draw_full_hp:
    ld a, 41                

    .write_tile_hp:
    ld d, a                 ; Store ID
    
    ; VRAM Wait
    ldh a, [rSTAT]          
    and 2                   
    jr nz, .write_tile_hp   
    
    ld a, d                 
    ld [hld], a             ; Write tile and move Left
    
    dec b                   
    jr nz, .draw_hp_loop 


    ; --------------------------------------------------------------------------
    ; PART 2: XP BAR (Moved here to update every frame!)
    ; --------------------------------------------------------------------------
    
    ; 1. CALCULATE SEGMENTS (16 Total)
    ; SegmentSize = wPlayerXPGoal / 16
    ; FilledSegments = wPlayerXP / SegmentSize

    ; A) Calculate Segment Size (Goal >> 4)
    ld a, [wPlayerXPGoal]
    ld c, a
    ld a, [wPlayerXPGoal+1]
    ld b, a
    
    ; Shift Right 4 times (Divide 16-bit BC by 16)
    srl b
    rr c
    srl b
    rr c
    srl b
    rr c
    srl b
    rr c
    ; BC now holds "XP per Segment" (Step Size)
    
    ; Safety: If Step Size is 0, set to 1
    ld a, b
    or c
    jr nz, .step_ok_xp
    inc c
    .step_ok_xp:
    
    ; B) Calculate Filled Count
    ld a, [wPlayerXP]
    ld l, a
    ld a, [wPlayerXP+1]
    ld h, a
    
    ld d, 0         ; D = Filled Segments Count

    .calc_xp_loop:
    ld a, l
    sub c
    ld l, a
    ld a, h
    sbc b
    ld h, a
    
    jr c, .calc_xp_done ; Underflow -> Done
    inc d               
    ld a, d
    cp 16               
    jr c, .calc_xp_loop
    ld d, 16            ; Clamp at 16
    
    .calc_xp_done:
    ; D = Number of FULL segments
    
    ; 2. DRAW XP SEGMENTS (Left to Right)
    ; Start after 'Lvl' logo (32) and Left Cap (33) -> Start at 34
    ld hl, _SCRN1 + 34
    
    ld b, 0         ; Loop Counter

    .draw_xp_loop:
    ld a, b
    cp d            ; Compare Current (B) with Filled (D)
    jr nc, .draw_empty_xp
    
    ; Draw Full (ID 45)
    ld a, 45
    jr .push_tile_xp
    
    .draw_empty_xp:
    ; Draw Empty (ID 46)
    ld a, 46
    
    .push_tile_xp:
    ld e, a         ; Store ID
    
    ; VRAM Wait
    .wait_vram_xp:
    ldh a, [rSTAT]
    and 2
    jr nz, .wait_vram_xp
    
    ld a, e
    ld [hli], a     ; Write tile
    
    inc b
    ld a, b
    cp 16
    jr c, .draw_xp_loop

    ; 3. Draw Right Cap
    ; VRAM Wait
    .wait_cap:
    ldh a, [rSTAT]
    and 2
    jr nz, .wait_cap
    
    ld a, 47        
    ld [hli], a

    ret




update_keys:
; ======================================================================================================    
; Poll half the controller (Action buttons)
    ld a, P1F_GET_BTN
    call .onenibble
    ld b, a               ; B7-4 = 1; B3-0 = unpressed buttons


; Poll the other half (Directions)
    ld a, P1F_GET_DPAD
    call .onenibble
    swap a                ; Move lower nibble to upper nibble (A7-4 = unpressed directions; A3-0 = 1)
    xor a, b              ; Combine and detect changes (A = pressed buttons + directions)
    ld b, a               ; B = currently pressed buttons + directions


; And release the controller
    ld a, P1F_GET_NONE
    ldh [rP1], a


; Combine with previous wCurKeys to make wNewKeys
    ld a, [wCurKeys]
    xor a, b              ; A = keys that changed state since the last frame
    and a, b              ; A = keys that changed AND are now pressed (Rising Edge)
    ld [wNewKeys], a
    ld a, b
    ld [wCurKeys], a
    ret

    .onenibble
    ldh [rP1], a          ; Switch the key matrix
    call .knownret        ; Burn 10 cycles calling a known ret to let voltage settle
    ldh a, [rP1]          ; Ignore value while waiting for the key matrix to settle
    ldh a, [rP1]
    ldh a, [rP1]          ; This read counts
    or a, $F0             ; Mask upper bits (A7-4 = 1; A3-0 = unpressed keys)
    .knownret
ret




background_tiles_start:
; ======================================================================================================    
    ; ID 03
    tile_grass_small:
    dw `00000000
    dw `00000000
    dw `00010000
    dw `00010000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    ; ID 04
    tile_pebble:
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00001000
    ; ID 05
    tile_grass_med:
    dw `00000000
    dw `00000000
    dw `00100100
    dw `00111100
    dw `00011000
    dw `00000000
    dw `00000000
    dw `00000000
    ; ID 06
    tile_empty:
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
background_tiles_end:



hud_tiles_start:
; ======================================================================================================   
    ; ID 10
    tile_hp_logo:
    dw `00000000
    dw `00000000
    dw `20202200
    dw `22202200
    dw `20202000
    dw `20202000
    dw `00000000
    dw `00000000
    ; ID 11
    tile_hp_bar_full:
    dw `00000000
    dw `01111110
    dw `21222210
    dw `21222210
    dw `21222210
    dw `21222210
    dw `21111110
    dw `22222200
    ; ID 12
    tile_hp_bar_empty:
    dw `00000000
    dw `01111110
    dw `21111110
    dw `21111110
    dw `21111110
    dw `21111110
    dw `21111110
    dw `22222200
    ; ID 13
    tile_LvL_logo:
    dw `00000000
    dw `20000020
    dw `20202020
    dw `20202020
    dw `22020020
    dw `00000000
    dw `00000000
    dw `00000000  
    ; ID 14
    tile_xp_cap_left_full:
    dw `00000000
    dw `03333333
    dw `03222222
    dw `03222222
    dw `03333333
    dw `00000000
    dw `00000000
    dw `00000000  
    ; ID 15
    tile_xp_middle_full:
    dw `00000000
    dw `33333333
    dw `22222222
    dw `22222222
    dw `33333333
    dw `00000000
    dw `00000000
    dw `00000000
    ; ID 16
    tile_xp_middle_empty:
    dw `00000000
    dw `33333333
    dw `11111111
    dw `11111111
    dw `33333333
    dw `00000000
    dw `00000000
    dw `00000000    
    ; ID 17
    tile_xp_cap_right_empty:
    dw `00000000
    dw `33333330
    dw `11111130
    dw `11111130
    dw `33333330
    dw `00000000
    dw `00000000
    dw `00000000   
hud_tiles_end:



; $17 = empty, $14 = small grass, $15 = pebble, $16 = med grass
background_map_start:
; ======================================================================================================    
    db $17,$17,$17,$17,$17,$17,$17,$17,$14,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$15,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$15,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$14,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$16,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$15,$17,$17,$17,$17
    db $17,$14,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$15,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$16,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$14,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$16,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$15,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$14,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$14,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$15,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$15,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$16,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$14,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$15,$17,$17,$17,$17
    db $17,$17,$17,$16,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$14,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$14,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$15,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$16,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$14,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$15,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$14,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$16,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$15,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
    db $17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$14,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17,$17
background_map_end: