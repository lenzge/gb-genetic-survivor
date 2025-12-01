INCLUDE "hardware.inc"
INCLUDE "constants.inc"
INCLUDE "memory.asm"
INCLUDE "utils.asm"
INCLUDE "enemies.asm"
INCLUDE "player.asm"
INCLUDE "camera.asm"
INCLUDE "weapon.asm"

SECTION "Header", ROM0[$0100]

    jp entry_point
    ds $150 - @, 0 ; Make room for the header


SECTION "Main", ROM0[$0150]

; === Entry Point ===

entry_point:
; --- Init stack pointer ---
    ; Essential! The Stack Pointer (SP) determines where functions return to after call
    ; Stack grows downwards
    ; default = random location in WRAM (not good)
    ; $E000 is the top of WRAM (biggest WRAM address)
    ; So e.g. when call wait_for_start returns it is not on a random position in the stack
    ld sp, $E000

    
; --- Wait for user input to start the game AND generate random seed ---
    ; We use this randomness to seed our RNG
    call wait_for_start


; --- Wait until current frame ends ---
    ; We don't know where the drawing beam rLY is when the Game Boy turns on
    ; We must wait for VBlank (LY >= 144) before turning off the LCD
    ; to prevent physical damage to the screen hardware
    .wait_vblank:
    ld a, [rLY]             ; Read current scanline
    cp 144                  ; Compare with 144 (start of VBlank) -> sets carry if LY < 144
    jr c, .wait_vblank      ; If carry is set, we are still in visible frame, so wait


; --- LCD off for safe initialization ---
    ; Now it is safe to turn off the LCD
    ; This gives us unlimited VRAM access to load tiles
    xor a 
    ld [rLCDC], a


; --- Copy RunDMA Routine in HRAM ---
    ; The DMA transfer (OAM copy) blocks WRAM/ROM.
    ; The CPU can only read from HRAM (High RAM) during DMA
    ; **Look up Wiki for more Info**
    call InitDMA


; --- Copy Tiles (Indices 0 to 5) ---

    ; 0: Enemy
    ld de, enemy_tile
    ld hl, $8000
    ld bc, enemy_tile_end - enemy_tile
    call memcopy

    ; 1, 0: Player tiles
    ld de, player_tile_start
    ld hl, $8010
    ld bc, player_tile_end - player_tile_start
    call memcopy

    ; 3: Grass Small
    ld de, tile_grass_small
    ld hl, $8030
    ld bc, tile_grass_small_end - tile_grass_small
    call memcopy

    ; 4: Pebble
    ld de, tile_pebble
    ld hl, $8040
    ld bc, tile_pebble_end - tile_pebble
    call memcopy

    ; 5: Grass Medium
    ld de, tile_grass_med
    ld hl, $8050
    ld bc, tile_grass_med_end - tile_grass_med
    call memcopy

    ; 6: Empty
    ld de, tile_empty
    ld hl, $8060
    ld bc, tile_empty_end - tile_empty
    call memcopy

    ; 7, 8, 9: Weapon Tiles (H, V, D)
    ld de, weapon_tiles_start       ; Changed label name
    ld hl, $8070                    ; Start at Tile 7
    ld bc, weapon_tiles_end - weapon_tiles_start
    call memcopy

    ; --- Copy Background Map ---
    ld de, BackgroundMap
    ld hl, $9800
    ld bc, BackgroundMapEnd - BackgroundMap
    call memcopy


; --- Initialize player position ---
    ; Must be set before init_enemies so they spawn relative to player
    ld a, 128               ; Start at reasonable world position
    ld [wPlayerX], a        ; Low bytes = 128 (position in single steps 0-255, exact position)
    ld [wPlayerY], a        ; Low bytes = 128

    xor a                   ; Same as ld a, 0 (2bytes, 2 cycles) --> xor a (1byte, 1 cycle) (128 xor 128 = 0 -> always sets register to 0)
    ld [wPlayerX+1], a      ; High byte = 0 (position orientation in 256 steps)
    ld [wPlayerY+1], a      ; High byte = 0


; --- Initialize enemies ---
    ; Sets random positions in the 16-bit world
    call init_enemies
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
    ld hl, _OAMRAM
    call init_player_sprite
    call init_enemy_sprites


; --- LCD on ---
    ; Turn screen back on with specific layers enabled.
    ld a, LCDCF_ON | LCDCF_BGON | LCDCF_OBJON | LCDCF_BG8000  ; Turn on LCD + BG layer + OBJ (Sprite) layer + BG8000
    ld [rLCDC], a                                             ; LCD Control Register


; --- Set palettes ---
    ; Standard black/white palette mapping
    ld a, %11100100         ; Set color palette (11=Black, 10=DarkGrey, 01=Grey, 00=White)
    ld [rBGP], a            ; Background Palette register
    ld a, %11100100
    ld [rOBP0], a           ; Object Palette register     


; --- Initialize variables ---
    xor a                    ; Quick way to set A = 0
    ld [wCurKeys], a
    ld [wNewKeys], a
    ld [wPlayerAnimFrame], a ; Start at Frame 0

    ld a, PLAYER_MOVE_ANIM_SPEED  ; Animation speed (higher = slower)
    ld [wPlayerAnimTimer], a




;=== Main Loop ===

main_loop:
; ------------------------------------------------------------------
    ; PHASE 1: LOGIC (happens while picture is being drawn)
    ; We have about 70,000 CPU cycles here
    ; We calculate everything for the NEXT frame
    ; DO NOT access VRAM (Video RAM) or OAM hardware registers here
; ------------------------------------------------------------------

; Update game logic (doesn't touch LCD registers)
    call update_keys
    call update_player
    call update_weapon

; --- Enemy Logic ---
    call update_enemies   


; Calculate where the camera is looking (World coordinates) (not yet send to LCD)
    call update_camera_variables 


; --- SPRITE PREPARATION ---
    ; Calculate screen positions and write to SHADOW OAM ($C000 in WRAM)
    ; This includes the anti-ghosting math **Look up Wiki for more Info**
    ld hl, _OAMRAM
    call draw_player
    
    ld hl, _OAMRAM + (39 * 4)   ; Use the last possible sprite slot
    call draw_enemies
    call draw_weapon
    call check_visual_collision



; ------------------------------------------------------------------
    ; PHASE 2: RENDERING (happens in VBlank)
    ; The screen has finished drawing line 143
    ; We have a very short window (~4,500 cycles) to update hardware registers
; ------------------------------------------------------------------

; Wait for start of VBlank (New Frame)
    .wait_vblank:
    ld a, [rLY]
    cp 144
    jr c, .wait_vblank


; Copy sprites to hardware (calls routine in HRAM)
    ; Takes ~160 microseconds
    call _HRAM          ; Address where InitDMA copied code


; Set camera hardware registers (SCX/SCY)
    call update_camera_hardware


jp main_loop        ; Infinite loop



; === Functions ===

; Copy bytes from one area to another
; @param de: Source
; @param hl: Destination
; @param bc: Length
memcopy:
    ld a, [de]          ; Copy byte from Source
    ld [hli], a         ; Paste to Dest and then Auto-inc HL
    inc de              ; Manually inc DE
    dec bc              ; Decrease counter
    ld a, b             ; Check if BC is zero (16-bit check) (but in two steps because 16bit can't be checked directly)
    or a, c             ; "OR" combines bits: if result is not zero, BC wasn't zero (if one of its non-zero, nz flag is set)
    jr nz, memcopy      ; If not zero, repeat
    
    ret                 


    
; --- Wait for START button to be pressed ---

wait_for_start:
    ld a, [rDIV]        ; Hardware counter in the Game Boy that continuously counts up (0 - 255)
    ld [wRandomSeed], a ; Permanently overwriting wRandsomSeed thousends of times per second
                        ; The moment the player presses START it stops --> "random" seed between 0-255
    
; Check for START button using the Matrix
    ; The gameboy has 8 buttons but only 4 channels to read them,
    ; So it groups them in a matrix: Group1 P14 --> direction buttons
    ;                                Group2 P15 --> action buttons

    ld a, P1F_GET_BTN      ; Select P15 (Action buttons: A, B, Select, Start)
    ld [rP1], a            ; Load P15 in rP1
    ld a, [rP1]            ; Read twice for stable value
    ld a, [rP1]

    cpl                    ; Invert value of rP1 (all 0=1, all 1=0)
    and %0000_1000         ; and compares inverted rP1 with %0000_1000 (3rd bit is the START button) --> START pressed => rP1 -> 3rd bit = 0 -> cpl 0=1
                           ;                                                                             START pressed => rP1 -> %0000_1000                               
    jr z, wait_for_start   ; If Zero flag is set(rP1 != %0000_1000) keep waiting (Start not pressed)
    
    ld a, P1F_GET_NONE     ; Reset rP1, Deselect buttons
    ld [rP1], a

    ret


; --- Input Handling ---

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



; === Background Tiles ===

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
    tile_grass_small_end:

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
    tile_pebble_end:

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
    tile_grass_med_end:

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
    tile_empty_end:


; === Background Map Data ===
; $06 = empty, $03 = small grass, $04 = pebble, $05 = med grass

BackgroundMap:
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
    BackgroundMapEnd:       

