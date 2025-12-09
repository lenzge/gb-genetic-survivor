

SECTION "Gameplay State", ROM0


init_gameplay_state:
; ======================================================================================================
    call stop_lcd_safe  ; For safe VRAM access

    ; --- Copy Tiles -----------------------------------------------------------------------------------

    ; --- Enemy ---
    ld de, enemy_tile
    ld hl, $8000
    ld bc, enemy_tile_end - enemy_tile
    call memcopy

    ; --- Player ---
    ld de, player_tile_start
    ld hl, $8010
    ld bc, player_tile_end - player_tile_start
    call memcopy

    ; --- Background ---
    ld de, background_tiles_start
    ld hl, $8030
    ld bc, background_tiles_end - background_tiles_start
    call memcopy

    ; --- Weapon ---
    ld de, weapon_tiles_start       
    ld hl, $8070                    
    ld bc, weapon_tiles_end - weapon_tiles_start
    call memcopy

    ; --- Background Map ---
    ld de, background_map_start
    ld hl, _SCRN0   ; $9800
    ld bc, background_map_end - background_map_start
    call memcopy

    
    ; --- Init Variables -------------------------------------------------------------------------------

    ; Player position reset
    ; Must be set before init_enemies so they spawn relative to player
    ld a, 128               ; Start at reasonable world position
    ld [wPlayerX], a        ; Low bytes = 128 (position in single steps 0-255, exact position)
    ld [wPlayerY], a        ; Low bytes = 128

    xor a                   ; Same as ld a, 0 (2bytes, 2 cycles) --> xor a (1byte, 1 cycle) (128 xor 128 = 0 -> always sets register to 0)
    ld [wPlayerX+1], a      ; High byte = 0 (position orientation in 256 steps)
    ld [wPlayerY+1], a      ; High byte = 0


    ; --- Init Game logic ---
    ; Sets random positions in the 16-bit world
    call init_enemies

    ; --- Init Player Stats ---
    ld a, PLAYER_START_HP
    ld [wPlayerHP], a
    ld [wPlayerMaxHP], a
    
    xor a
    ld [wPlayerInvTimer], a ; Set Timer 0 

    call init_weapon
    

    ; --- Clear OAM RAM ---
    ; Good practice: Clean the sprite table before starting to avoid garbage pixels
    ld a, 0
    ld b, 160               ; OAM RAM size (40 sprites * 4 bytes)
    ld hl, _OAMRAM          ; Start address of OAM RAM ($C000)
    clear_oam:
    ld [hli], a             ; Copy 0 in each OAM byte and increment HL
    dec b 
    jp nz, clear_oam        ; If b not zero, repeat


    ; --- Initialize OAM sprite attributes ---
    ; Sets tile IDs and flags, but NOT X/Y positions (those are dynamic)
    call init_player_sprite
    call init_enemy_sprites


    ; --- Init Random Seed ---
    ld a, [rDIV]        ; Hardware counter in the Game Boy that continuously counts up (0 - 255)
    ld [wRandomSeed], a ; Permanently overwriting wRandsomSeed thousends of times per second
                        ; We use this randomness to seed our RNG


    ; --- Set palettes ---
    ; Standard black/white palette mapping
    ld a, %11100100         ; Set color palette (11=Black, 10=DarkGrey, 01=Grey, 00=White)
    ld [rBGP], a            ; Background Palette register
    ld [rOBP0], a           ; Object Palette register 


    ; --- LCD on ---
    ; Turn screen back on with specific layers enabled.
    ld a, LCDCF_ON | LCDCF_BGON | LCDCF_OBJON | LCDCF_BG8000  ; Turn on LCD + BG layer + OBJ (Sprite) layer + BG8000
    ld [rLCDC], a                                             ; LCD Control Register 


    ; --- Initialize variables ---
    xor a
    ld [wPlayerAnimFrame], a ; Start at Frame 0

    ld a, PLAYER_MOVE_ANIM_SPEED  ; Animation speed (higher = slower)
    ld [wPlayerAnimTimer], a

ret




update_gameplay_state:
; ======================================================================================================
    ; --- PHASE 1: LOGIC (happens while picture is being drawn) ----------------------------------------
    ; We have about 70,000 CPU cycles here
    ; We calculate everything for the NEXT frame
    ; DO NOT access VRAM (Video RAM) or OAM hardware registers here
    call update_player
    call check_player_collision
    call update_weapon
    call update_enemies   
    call update_camera_variables ; Calculate where the camera is looking (World coordinates) (not yet send to LCD)

    ; --- Sprite Preparation ---
    ; Calculate screen positions and write to SHADOW OAM ($C000 in WRAM)
    ; This includes the anti-ghosting math **Look up Wiki for more Info**
    ld hl, _OAMRAM
    call draw_player
    
    ld hl, _OAMRAM + (39 * 4)   ; Use the last possible sprite slot
    call draw_enemies
    call draw_weapon
    call check_visual_collision


    ; --- PHASE 2: RENDERING (happens in VBlank) -------------------------------------------------------
    ; The screen has finished drawing line 143
    ; We have a very short window (~4,500 cycles) to update hardware registers

    ; --- Wait for start of VBlank (New Frame) ---
    ; Important to keep 60fps constant
    .wait_vblank:
    ld a, [rLY]
    cp 144
    jr c, .wait_vblank


    ; --- Copy sprites to hardware (calls routine in HRAM) ---
    ; Takes ~160 microseconds
    call _HRAM          ; Address where InitDMA copied code


    call update_camera_hardware ; Set camera hardware registers (SCX/SCY)

ret




; HELPER: Input Handling
; ======================================================================================================
update_keys:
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
    ; Index 02
    tile_grass_small:
    dw `00000000
    dw `00000000
    dw `00010000
    dw `00010000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000


    ; Index 03
    tile_pebble:
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00001000


    ; Index 04
    tile_grass_med:
    dw `00000000
    dw `00000000
    dw `00100100
    dw `00111100
    dw `00011000
    dw `00000000
    dw `00000000
    dw `00000000


    ; Index 05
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



; $06 = empty, $03 = small grass, $04 = pebble, $05 = med grass
background_map_start:
; ======================================================================================================    
    db $06,$06,$06,$06,$06,$06,$06,$06,$03,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$04,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$04,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$03,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$05,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$04,$06,$06,$06,$06
    db $06,$03,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$04,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$05,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$03,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$05,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$04,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$03,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$03,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$04,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$04,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$05,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$03,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$04,$06,$06,$06,$06
    db $06,$06,$06,$05,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$03,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$03,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$04,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$05,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$03,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$04,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$03,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$05,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$04,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
    db $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$03,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06
background_map_end:       
