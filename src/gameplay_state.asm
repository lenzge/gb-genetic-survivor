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
    ld a, 8                 ; Tile ID Empty Tile
    ld hl, _SCRN1           ; $9C00 (Window Map Start)
    ld bc, 1024             ; Clear whole map (32x32)
    call memfill


    ; --- Setup Row 1: HP BAR (Dynamic) ---

    ld hl, _SCRN1   ; Position: Start of Window Map (_SCRN1)
    
    ld a, 40        ; Tile ID "HP" Logo
    ld [hli], a     ; Draw HP Logo
    
    ; --- Init Empty Bar segments ---
    ld c, 18        ; max.18 Segments
    ld a, 42        ; Tile ID Empty HP Bar
    .init_hp_loop:
    ld [hli], a
    dec c
    jr nz, .init_hp_loop


    ; --- Setup Row 2: XP BAR ---
    ; TODO: For now XP Bar is only a placeholder till XP system is implemented

    ld hl, _SCRN1 + 32  ; +32 = Next Row
    
    ; 'Lvl'
    ld a, 43        ; ID
    ld [hli], a     

    ; --- XP Bar Left Cap ---
    ld a, 44        ; ID
    ld [hli], a
    
    ; Middle Full Segments
    ld a, 45        ; ID
    ld b, 12        ; Amount of segments to draw (Empty+Full = max.16 Segments)
    .xp_full_loop:
    ld [hli], a
    dec b
    jr nz, .xp_full_loop

    ; Middle Empty Segments
    ld a, 46        ; ID (tile_xp_middle_empty)
    ld b, 4         ; Amount of segments to draw (Empty+Full = max.16 Segments)
    .xp_empty_loop:
    ld [hli], a
    dec b
    jr nz, .xp_empty_loop

    ; --- Draw XP Right Cap ---
    ld a, 47        ; ID (tile_xp_cap_right_empty)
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

    call init_weapon
    

    ; --- Clear OAM RAM ---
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


    ; --- LCD on ---
    ; Enable LCD, BG, Objects (Sprites), Window
    ld a, LCDCF_ON | LCDCF_WIN9C00 | LCDCF_WINON | LCDCF_BG8000 | LCDCF_OBJON | LCDCF_BGON
    ld [rLCDC], a                                             


    ; --- Init Player Animation  ---
    xor a
    ld [wPlayerAnimFrame], a 

    ld a, PLAYER_MOVE_ANIM_SPEED  
    ld [wPlayerAnimTimer], a

ret




update_gameplay_state:
; ======================================================================================================
    ; --- PHASE 1: LOGIC -------------------------------------------------------------------------------
    call update_player
    call check_player_collision
    call update_weapon
    call update_enemies   
    call update_camera_variables 

    ; --- Sprite Preparation ---
    ld hl, _OAMRAM
    call draw_player
    
    ld hl, _OAMRAM + (39 * 4)   
    call draw_enemies
    call draw_weapon
    call check_visual_collision


    ; --- PHASE 2: RENDERING (VBlank) ------------------------------------------------------------------
    .wait_vblank:
    ld a, [rLY]
    cp 144
    jr c, .wait_vblank


    ; --- Copy sprites ---
    call _HRAM          

    call update_camera_hardware 

    ; --- Draw HUD ---
    call draw_hud

ret




; Draws the health bar dynamically based on wPlayerHP and wPlayerMaxHP
draw_hud:
; ======================================================================================================

; Variant A: Each segment is 10 HP (max.180 HP)

    ; --- PHASE 1: Calculate Number of Full Segments ---
    ; Segments = CurrentHP / 10
    ld a, [wPlayerHP]       ; Load current HP
    ld c, 0                 ; Init Counter (C)
    
    .count_loop:
    sub 10                  ; Subtract 10
    jr c, .count_finished   ; If A < 10 (Carry set), we are done
    inc c                   ; Else: We have 1 full segment, increment C
    jr .count_loop          ; Repeat
    
    .count_finished:


    ; --- PHASE 2: Limit Check ---
    ; Ensure we don't draw more segments than the bar has (18)
    ld a, c         ; Load calculated count
    cp 19           ; Check if count < 19
    jr c, .limit_ok ; If valid, jump
    ld c, 18        ; Clamp to max 18 segments
    
    .limit_ok:      ; RESULT: Register C now holds the number of segments to draw


    ; --- PHASE 3: Draw Segments from RIGHT to LEFT ---
    ; We iterate from 18 down to 1
    ; Last segment is at _SCRN1 + 18 (Logo is at 0, Segments at 1-18)
    
    ld hl, _SCRN1 + 18      ; HL points to the RIGHTMOST tile of the HP bar
    ld b, 18                ; Loop counter (Total length of bar)

    .draw_segment_loop:
    ld a, b                 ; Load current loop index (18 down to 1)
    cp c                    ; Compare with filled amount (C)
    jr z, .draw_full        ; If Index == FilledAmount, draw FULL
    jr c, .draw_full        ; If Index < FilledAmount, draw FULL


    ; --- Case A: Draw EMPTY Segment ---
    ld a, 42                ; Load Tile ID for Empty Bar
    jr .write_tile

    ; --- Case B: Draw FULL Segment ---
    .draw_full:
    ld a, 41                ; Load Tile ID for Full Bar

    .write_tile:
    ld d, a                 ; Store ID temporarily
    
    ; --- SAFE VRAM ACCESS ---
    .wait_for_vram:
    ldh a, [rSTAT]          
    and 2                   
    jr nz, .wait_for_vram   
    
    ld a, d                 
    ld [hld], a             ; Write tile and move Left
    
    dec b                   
    jr nz, .draw_segment_loop 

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