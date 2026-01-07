SECTION "Gameplay State", ROM0


init_gameplay_state:
; ======================================================================================================
    
    call stop_lcd_safe  ; For safe VRAM access

    ; --- Init Variables ---
    xor a
    ld [wKillCount], a      ; Reset Kill Counter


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
    call update_player
    call check_player_collision
    call update_weapon
    call update_enemies   
    call update_camera_variables 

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




; Draws the health bar AND XP bar dynamically
draw_hud:
; ======================================================================================================

    ; --------------------------------------------------------------------------
    ; PART 1: HP BAR
    ; --------------------------------------------------------------------------
    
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


/*  ; Variant B: with dynamic HP-fillup (0-255) 
    ; Logic: It calculates how much HP one "block" is worth, then fills the bar

    ; --- PHASE 1: Calculate Step Size (Value per Segment) ---
    ; We want to know: How much HP represents 1 visual block?
    ; Formula: Step = MaxHP / 10
    
    ld a, [wPlayerMaxHP]    ; Load maximum HP into Register A
    ld b, 0                 ; Initialize B as our counter (result of division)

    .calc_step_loop:
    sub 10                  ; Subtract 10 from MaxHP
    jr c, .calc_step_done   ; If A became negative (Carry flag set), division is done
    inc b                   ; Else: Increment result (Step Size)
    jr .calc_step_loop      ; Repeat subtraction

    .calc_step_done:
    ld a, b                 ; Move the calculated Step Size into A
    and a                   ; Check if A is 0 (Logic: A AND A updates Zero Flag)
    jr nz, .step_valid      ; If A is not 0, jump to valid
    ld a, 1                 ; SAFETY: If Step is 0 (e.g. MaxHP < 10), force it to 1 to avoid bugs

    .step_valid:
    ld e, a                 ; Store the calculated "HP per Segment" in Register E


    ; --- PHASE 2: Calculate Number of Full Segments ---
    ; We want to know: How many blocks should be filled?
    ; Formula: FullSegments = CurrentHP / StepSize (stored in E)

    ld a, [wPlayerHP]       ; Load current HP into Register A
    ld c, 0                 ; Initialize C as counter for full segments

    .count_loop:
    cp e                    ; Compare CurrentHP (A) with StepSize (E)
    jr c, .count_finished   ; If A < E (Carry set), we can't fill another block -> Done
    sub e                   ; Subtract StepSize from CurrentHP
    inc c                   ; We filled one block, increment C
    jr .count_loop          ; Repeat

    .count_finished:
    ; SAFETY CHECK: Ensure we don't draw more than 10 blocks (visual limit)
    ld a, c                 ; Load calculated segments into A
    cp 11                   ; Compare with 11
    jr c, .limit_ok         ; If C < 11, it's fine
    ld c, 10                ; If C >= 11, clamp it to 10 (Max Bar Length)

    .limit_ok:
    ; RESULT: Register C now holds the number of segments to draw as FULL (0-10)


    ; --- PHASE 3: Draw Segments from RIGHT to LEFT ---
    ; We iterate from 10 down to 1.
    ; This allows us to use [hld] (decrement) to write backwards in VRAM.
    
    ; Setup memory address: Start of Row + Offset to the END of the bar
    ld hl, _SCRN1 + 10      ; HL points to the RIGHTMOST tile of the HP bar
    ld b, 10                ; B is our loop counter (10 segments total)

    .draw_segment_loop:
    
    ; Logic: Check if the current segment 'b' should be full or empty.
    ; If 'b' (current pos) <= 'c' (filled amount), it is full.
    ; Example: filled=3. Loop 10(empty), ... 4(empty), 3(full), 2(full)...
    
    ld a, b                 ; Load current loop index (10 down to 1)
    cp c                    ; Compare with filled amount (C)
    jr z, .draw_full        ; If Index == FilledAmount, draw FULL
    jr c, .draw_full        ; If Index < FilledAmount, draw FULL
    
    ; --- Case A: Draw EMPTY Segment ---
    ld a, 42                ; Load Tile ID for Empty Bar
    jr .write_tile          ; Jump to writing

    ; --- Case B: Draw FULL Segment ---
    .draw_full:
    ld a, 41                ; Load Tile ID for Full Bar

    .write_tile:
    ld d, a                 ; Store the tile ID in D temporarily
    
    ; --- SAFE VRAM ACCESS (Wait for Mode 0 or 1) ---
    ; The Game Boy can only write to VRAM during HBlank or VBlank.
    ; Writing at the wrong time causes graphical glitches.
    
    .wait_for_vram:
    ldh a, [rSTAT]          ; Read LCD Status Register
    and 2                   ; Mask bit 1 (Mode Flag)
    jr nz, .wait_for_vram   ; If bit 1 is set (Mode 2/3 - Busy), wait. 
    
    ; --- Write to VRAM ---
    ld a, d                 ; Retrieve Tile ID
    ld [hld], a             ; Write tile to [HL], then Decrement HL (Move Left)
    
    dec b                   ; Decrement loop counter
    jr nz, .draw_segment_loop ; If B is not 0, continue loop

    ret                     ; Return from function
*/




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