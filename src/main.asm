INCLUDE "hardware.inc"
INCLUDE "constants.inc"
INCLUDE "memory.asm"
INCLUDE "utils.asm"
INCLUDE "enemies.asm"
INCLUDE "player.asm"
INCLUDE "camera.asm"

SECTION "Header", ROM0[$0100]

    jp entry_point
    ds $150 - @, 0 ; Make room for the header


SECTION "Main", ROM0[$0150]

; === Entry Point ===

entry_point:
; --- Init stack pointer ---
    ; Essential! The Stack Pointer (SP) determines where return addresses are saved
    ; $E000 is the top of WRAM (Working RAM)
    ld sp, $E000

    
; --- Wait for user input to generate random seed ---
    ; We use this randomness to seed our RNG
    call wait_for_start


; --- Wait until current frame ends ---
    ; We don't know where the drawing beam (LY) is when the Game Boy turns on
    ; We must wait for VBlank (LY >= 144) before turning off the LCD
    ; to prevent physical damage to the screen hardware
    .wait_vblank:
    ld a, [rLY]             ; Read current scanline
    cp 144                  ; Compare with 144 (start of VBlank) -> sets carry if LY < 144
    jr c, .wait_vblank      ; If carry is set, we are still in visible frame, so wait


; --- LCD off for safe initialization ---
    ; Now it is safe to turn off the LCD
    ; This gives us unlimited VRAM access to load tiles
    ld a, 0 
    ld [rLCDC], a


; --- Copy DMA Routine in HRAM ---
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

    ; 1: Player Frame 1
    ld de, player_mage_frame1
    ld hl, $8010
    ld bc, player_mage_frame1_end - player_mage_frame1
    call memcopy

    ; 2: Player Frame 2 (Wobble)
    ld de, player_mage_frame2
    ld hl, $8020    
    ld bc, player_mage_frame2_end - player_mage_frame2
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

    ; --- Copy Background Map ---
    ld de, BackgroundMap
    ld hl, $9800
    ld bc, BackgroundMapEnd - BackgroundMap
    call memcopy


; --- Initialize player position ---
    ; Must be set before init_enemies so they spawn relative to player
    ld a, 128               ; Start at reasonable world position
    ld [wPlayerX], a
    ld [wPlayerY], a
    xor a
    ld [wPlayerX+1], a      ; High byte = 0
    ld [wPlayerY+1], a


; --- Initialize enemies ---
    ; Sets random positions in the 16-bit world
    call init_enemies
    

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

    ld a, PLAYER_ANIM_SPEED  ; Animation speed (higher = slower)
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


; --- Enemy Logic ---
    call update_enemies   


; Calculate where the camera is looking (World coordinates) (not yet send to LCD)
    call update_camera_variables 


; --- SPRITE PREPARATION ---
    ; Calculate screen positions and write to SHADOW OAM ($C000 in WRAM)
    ; This includes the anti-ghosting math **Look up Wiki for more Info**
    ld hl, _OAMRAM
    call draw_player
    
    ld hl, _OAMRAM + 4          ; Offset +4 to skip player sprite
    call draw_enemies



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
    call $FF80          ; Address where InitDMA copied code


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
    ld [hli], a         ; Paste to Dest + Auto-inc HL
    inc de              ; Manually inc DE
    dec bc              ; Decrease counter
    ld a, b             ; Check if BC is zero (16-bit check) (but in two steps because 16bit can't be checked directly)
    or a, c             ; OR combines bits: if result is not zero, BC wasn't zero (if one of its non-zero, nz flag is set)
    jp nz, memcopy      ; If not zero, repeat
    ret                 


; --- Wait for START button to be pressed ---
wait_for_start:
    ld a, [rDIV]
    ld [wRandomSeed], a    ; Keep updating seed based on timer while waiting
    

; Check for START button using the Matrix
    ld a, $10              ; Select P14 (Direction keys) - unused here but good reset
    ld [rP1], a
    ld a, [rP1]            ; Read twice for stable value
    ld a, [rP1]
    cpl                    ; Invert bits (0=pressed becomes 1=pressed)
    and $0F                ; Mask lower 4 bits
    ld b, a                ; Save D-pad state
    
    ld a, $20              ; Select P15 (Action buttons: A, B, Select, Start)
    ld [rP1], a
    ld a, [rP1]            ; Read twice for stable value
    ld a, [rP1]
    cpl
    and $0F
    or b                   ; Combine with D-pad
    and $08                ; Check START button (bit 3 of action buttons)
    jr z, wait_for_start   ; If Zero flag set (result 0), Start not pressed (If not pressed, keep waiting)
    
    ld a, $30              ; Reset P1, Deselect buttons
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



; === Object Tiles ===

enemy_tile:
    dw `00033000
    dw `00322300
    dw `03222230
    dw `03222230
    dw `00322300
    dw `00033000
    dw `00000000
    dw `00000000
    enemy_tile_end:

player_mage_frame1:
    dw `00033000 
    dw `00333300 
    dw `03333330 
    dw `00311300 
    dw `03111130 
    dw `03222230 
    dw `03222230 
    dw `03300330 
player_mage_frame1_end:
    
player_mage_frame2:
    dw `00333300 
    dw `03333330 
    dw `00311300 
    dw `03111130 
    dw `03222230 
    dw `03211230 
    dw `03322330 
    dw `00333300 
player_mage_frame2_end:    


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

