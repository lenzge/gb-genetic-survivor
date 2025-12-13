

SECTION "Title Screen State", ROM0


init_title_screen:
; ======================================================================================================
    call stop_lcd_safe  ; For safe VRAM access

    ; --- NEW: Reset Camera Position ---
    ; Fixes the issue where the "Press Start" text is off-screen because
    ; the camera values from gameplay were still active.
    xor a
    ld [rSCX], a        ; Reset Scroll X
    ld [rSCY], a        ; Reset Scroll Y
    ld [rWX], a         ; Reset Window X position
    ld [rWY], a         ; Reset Window Y position

    ; --- NEW: Clear VRAM (Tiles) ---
    ; Clear the VRAM tile data ($8000 - $97FF) to ensure no gameplay artifacts 
    ; (like player sprites or map tiles) remain in video memory.
    ld hl, $8000
    ld bc, $1800        ; Size of tile data area
    xor a               ; Fill with 0
    call memfill


    ; --- Load tiles ---
    ld de, TitleTiles
    ld hl, $9000            ; Wir nutzen Block 1 ($9000) für Text/UI, damit es sich nicht mit Sprites beißt
    ld bc, TitleTilesEnd - TitleTiles
    call memcopy

    ; --- Load Background Map ---
    ; For now we make everything white
    xor a                   ; ID 0 = white
    ld hl, _SCRN0           ; $9800
    ld bc, 1024             ; 32x32 Map
    call memfill            ; Fills a memory area with a specific byte value

    ; --- Draw Press Start ---
    ; For now just hardcoded
    ld hl, _SCRN0 + (7 * 32) + 6  ; row 7, column 6
    
    ; We draw the tiles one after the other (indices relative to the start at $9000 -> Tile $80 start)
    ; TitleTiles starts at index $00 in the $9000 block, which corresponds to Tile ID $100 (or $00 with signed access).
    ; Since we are using standard mode ($8000-$97FF), and $9000 is block 2...
    ; For simplicity, we use block 0 ($8000) and temporarily overwrite the game tiles.
    
    ld de, TitleTiles
    ld hl, $8000
    ld bc, TitleTilesEnd - TitleTiles
    call memcopy
    
    ; Draw "PRESS" (Zeile 8)
    ld hl, _SCRN0 + (8 * 32) + 5
    ld a, 1  ; Tile 'P'
    ld [hli], a
    ld a, 2  ; Tile 'R'
    ld [hli], a
    ld a, 3  ; Tile 'E'
    ld [hli], a
    ld a, 4  ; Tile 'S'
    ld [hli], a
    ld a, 4  ; Tile 'S'
    ld [hli], a
    
    ; Draw "START" one row deeper
    ld hl, _SCRN0 + (10 * 32) + 5
    ld a, 4  ; Tile 'S'
    ld [hli], a
    ld a, 5  ; Tile 'T'
    ld [hli], a
    ld a, 6  ; Tile 'A'
    ld [hli], a
    ld a, 2  ; Tile 'R'
    ld [hli], a
    ld a, 5  ; Tile 'T'
    ld [hli], a

    ; --- Reset Variables ---
    xor a
    ld [wGameState], a      ; Make sure we are in state 0
    ld [wTitleTimer], a     ; Set prompt animation timer 0


    ; --- Set palet ---
    ld a, %11100100
    ld [rBGP], a

    ; --- Turn LCD on ---
    ld a, LCDCF_ON | LCDCF_BGON | LCDCF_BG8000
    ld [rLCDC], a
    
ret



update_title_screen:
; ======================================================================================================    
    ; Read Input
    ld a, [wNewKeys]
    and PADF_START
    jr nz, .start_pressed           ; Return if start not pressed (stay in Title Screen)


    ; --- Blink Logic Calculation ----------------------------------------------------------------------
    ; Calculate palet BEFORE VBlank, but write it AFTERWARDS
    ld hl, wTitleTimer
    inc [hl]                ; Timer + 1

    ; Check Bit 4 (16 Frames on, 16 Frames off ->  2x per second)
    ; fastest 0 <--> 7 slowest
    bit 7, [hl]             
    jr nz, .set_invisible
    
    .set_visible:
    ld b, %11100100         ; Standart palet
    jr .wait_vblank
    
    .set_invisible:
    ld b, %00000000         ; All white

    ; --- Wait for start of VBlank (New Frame) ---
    ; Important to keep 60fps constant
    .wait_vblank:
    ld a, [rLY]
    cp 144
    jr c, .wait_vblank

    ld a, b                 ; Load B in A
    ld [rBGP], a            ; Refresh palet (now it blinks!)

    ret     ; Back to main loop

    
    ; --- Init Game when start is pressed --------------------------------------------------------------
    .start_pressed:
    
    ; --- Seed RNG ---
    ld a, [rDIV]            ; Read hardware timer (increments 16384 times/sec)
    ld b, a
    ld a, [wTitleTimer]     ; Read our frame timer
    xor b                   ; Mix them
    ld [wRandomSeed], a     ; Seed the RNG
    
    ; --- Init Genomes ---
    call init_genomes        ; Generate new random genomes for this run
    
    call init_gameplay_state    ; Init Game
    
    ld a, STATE_GAMEPLAY        ; Change state
    ld [wGameState], a

ret




; Press Start Tiles
; ======================================================================================================
TitleTiles:

    ; Tile 0: Leer
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000

    ; Tile 1: P
    dw `11111000
    dw `10001000
    dw `10001000
    dw `11111000
    dw `10000000
    dw `10000000
    dw `10000000
    dw `00000000

    ; Tile 2: R
    dw `11111000
    dw `10001000
    dw `10001000
    dw `11111000
    dw `10100000
    dw `10010000
    dw `10001000
    dw `00000000

    ; Tile 3: E
    dw `11111000
    dw `10000000
    dw `10000000
    dw `11110000
    dw `10000000
    dw `10000000
    dw `11111000
    dw `00000000

    ; Tile 4: S
    dw `01111000
    dw `10000000
    dw `10000000
    dw `01110000
    dw `00001000
    dw `00001000
    dw `11110000
    dw `00000000

    ; Tile 5: T
    dw `11111000
    dw `00100000
    dw `00100000
    dw `00100000
    dw `00100000
    dw `00100000
    dw `00100000
    dw `00000000

    ; Tile 6: A
    dw `00100000
    dw `01010000
    dw `10001000
    dw `10001000
    dw `11111000
    dw `10001000
    dw `10001000
    dw `00000000

TitleTilesEnd:

    