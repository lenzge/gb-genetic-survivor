SECTION "Title Screen State", ROM0


init_title_screen:
; ======================================================================================================
    call stop_lcd_safe  ; For safe VRAM access

    ; --- Reset Camera Position ---
    ; Fixes the issue where the "Press Start" text is off-screen because
    ; the camera values from gameplay were still active.
    xor a
    ld [rSCX], a        ; Reset Scroll X
    ld [rSCY], a        ; Reset Scroll Y
    ld [rWX], a         ; Reset Window X position
    ld [rWY], a         ; Reset Window Y position

    ; --- Clear VRAM (Tiles) ---
    ; Clear the VRAM tile data ($8000 - $97FF) to ensure no gameplay artifacts 
    ; (like player sprites or map tiles) remain in video memory.
    ld hl, $8000
    ld bc, $1800        ; Size of tile data area
    xor a               ; Fill with 0
    call memfill


    ; --- LOAD FONT (New Text Engine) ---
    ; Instead of loading custom tiles manually, we load the full ASCII font
    call LoadFont


    ; --- Load Background Map ---
    ; Fill screen with empty space (Space is mapped to ID 0 in our engine logic if Font starts later, 
    ; but physically Font Tile 0 is Space. Let's make sure background is clean).
    ; We use the Tile ID for "Space" which is FONT_START_TILE (because ASCII 32 - 32 + Base = Base).
    
    ld a, FONT_START_TILE   ; Load the Tile ID for 'Space'
    ld hl, _SCRN0           ; $9800
    ld bc, 1024             ; 32x32 Map
    call memfill            ; Fills a memory area with a specific byte value


    ; --- DRAW TEXT: "PRESS START" ---
    
    ; 1. Draw "PRESS"
    ; Position: Row 8, Column 8 (Centered-ish)
    ld hl, _SCRN0 + (8 * 32) + 8
    ld de, Str_Press
    call PrintString
    
    ; 2. Draw "START"
    ; Position: Row 10, Column 8
    ld hl, _SCRN0 + (10 * 32) + 8
    ld de, Str_Start
    call PrintString


    ; --- Reset Variables ---
    xor a
    ld [wGameState], a      ; Make sure we are in state 0
    ld [wTitleTimer], a     ; Set prompt animation timer 0


    ; --- Set palet ---
    ld a, %11100100
    ld [rBGP], a

    ; --- Turn LCD on ---
    ; Enable BG and Display
    ld a, LCDCF_ON | LCDCF_BGON | LCDCF_BG8000
    ld [rLCDC], a
    
    ret


; --- STRINGS ---
Str_Press: db "PRESS", 0
Str_Start: db "START", 0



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

    ; BLINK SPEED SETTING
    ; bit 4 = Fast (approx 4x per sec)
    ; bit 5 = Normal (approx 2x per sec)
    ; bit 6 = Slow (approx 1x per sec)
    
    bit 7, [hl]             ; Check Bit 5 (32 Frames ON, 32 Frames OFF)
    jr nz, .set_invisible
    
    .set_visible:
    ld b, %11100100         ; Standard palette (Text visible)
    jr .wait_vblank
    
    .set_invisible:
    ld b, %00000000         ; White palette (Text invisible)

    ; --- Wait for start of VBlank (New Frame) ---
    ; Important to keep 60fps constant
    .wait_vblank:
    ld a, [rLY]
    cp 144
    jr c, .wait_vblank

    ld a, b                 ; Load B in A
    ld [rBGP], a            ; Refresh palette (now it blinks!)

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
    call init_genomes       ; Generate new random genomes for this run
    
    call init_gameplay_state    ; Init Game
    
    ld a, STATE_GAMEPLAY        ; Change state
    ld [wGameState], a

    ret