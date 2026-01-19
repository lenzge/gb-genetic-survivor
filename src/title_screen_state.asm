SECTION "Title Screen State", ROM0


init_title_screen:
; ======================================================================================================
    call stop_lcd_safe  ; Safe VRAM access

    ; --- Reset Scroll & Window Positions ---
    xor a
    ld [rSCX], a        
    ld [rSCY], a        
    ld [rWX], a         
    ld [rWY], a         

    ; --- Clear VRAM ---
    ; Clear tile data area to ensure no artifacts remain
    ld hl, $8000
    ld bc, $1800        
    xor a               
    call memfill


    ; --- LOAD TITLE GRAPHICS ---
    
    ; 1. Load Background Tiles (From PNG conversion)
    ; Load to $8000 (Tile ID 0)
    ld de, TitleTiles
    ld hl, $8000
    ld bc, TitleTilesEnd - TitleTiles
    call memcopy

    ; 2. Load Background Map (Row-by-Row Copy)
    ; We cannot use a simple memcopy because the image is 20 tiles wide,
    ; but the hardware background map is 32 tiles wide.
    ; We must copy 20 bytes, then skip 12 bytes in VRAM, repeat 18 times.

    ld de, TitleMap         ; Source (Your packed tilemap)
    ld hl, _SCRN0           ; Dest (VRAM Start)
    ld b, 18                ; Loop Counter: Height (18 Rows)

.copy_map_loop:
    push bc                 ; Save Row Counter
    ld c, 20                ; Copy Count: Width (20 Tiles)

.copy_row_inner:
    ld a, [de]              ; Load Tile ID from Source
    inc de                  ; Advance Source Pointer
    
    push af                 ; Save Value
    .wait_vram:             ; Wait for VRAM accessibility
    ldh a, [rSTAT]
    and 2
    jr nz, .wait_vram
    pop af                  ; Restore Value
    
    ld [hli], a             ; Write to VRAM and increment Dest
    dec c
    jr nz, .copy_row_inner  ; Continue until 20 tiles are copied

    ; --- End of Row Adjustment ---
    ; HL is now at column 20. We need to jump to column 0 of the next row.
    ; Hardware Map Width is 32. We just wrote 20.
    ; Difference = 12 bytes to skip.
    
    ld a, l
    add 12                  ; Add 12 to Low Byte
    ld l, a
    ld a, h
    adc 0                   ; Add Carry to High Byte if needed
    ld h, a

    pop bc                  ; Restore Row Counter
    dec b
    jr nz, .copy_map_loop   ; Process next row


    ; --- LOAD FONT ---
    ; We load the font AFTER the background image tiles.
    ; Based on constants.inc, this now loads at Tile ID 128 ($8800).
    call LoadFont


    ; --- DRAW TEXT: "PRESS START" ---
    ; We draw this text directly onto the background map, overwriting 
    ; the black bottom part of your logo image.
    
    ; 1. Draw "PRESS"
    ; Position: Row 14 (lower half), Column 8 (Centered)
    ld hl, _SCRN0 + (14 * 32) + 8
    ld de, Str_Press
    call PrintString
    
    ; 2. Draw "START"
    ; Position: Row 16, Column 8
    ld hl, _SCRN0 + (16 * 32) + 8
    ld de, Str_Start
    call PrintString


; --- Reset Variables ---
    xor a
    ld [wGameState], a      
    ld [wTitleTimer], a
    
    ld a, 1                 ; Force a redraw on first frame
    ld [wTemp], a           ; Set wTemp to "Invisible" so it switches to "Visible" immediately  


    ; --- Palette Setup ---
    ld a, %11100100
    ld [rBGP], a

    ; --- Turn LCD ON ---
    ; Enable BG and Display
    ld a, LCDCF_ON | LCDCF_BGON | LCDCF_BG8000
    ld [rLCDC], a
    
    ret


; --- STRINGS ---
Str_Press:       db "PRESS", 0
Str_Press_Clear: db "     ", 0  ; 5 Spaces to overwrite "PRESS"

Str_Start:       db "START", 0
Str_Start_Clear: db "     ", 0  ; 5 Spaces to overwrite "START"



update_title_screen:
; ======================================================================================================    
    ; --- 1. Read Input (Start Button) ---
    ld a, [wNewKeys]
    and PADF_START
    jr nz, .start_pressed           ; Return if start not pressed


    ; --- 2. Blink Logic (Now running at correct 60 FPS) -----------------------------------------------
    
    ld hl, wTitleTimer
    inc [hl]                ; Increment Timer (1 per frame = 60 per second)

    ld a, [hl]
    cp 60                 ; Cycle Limit: 120 Frames = 2 Seconds
    jr c, .check_phase      ; If < 120, proceed
    
    ; --- Timer Limit Reached: Reset ---
    xor a
    ld [hl], a              ; Reset Timer to 0

.check_phase:
    ; A contains current timer (0-119)
    ; 0 to 79   -> Visible (1.33s)
    ; 80 to 119 -> Invisible (0.66s)
    
    cp 30                 ; Split Point
    jr c, .state_visible    ; If < 80 -> Visible
    
    ; --- STATE: INVISIBLE ---
    ld a, 1                 ; Set State ID 1
    jr .check_change

.state_visible:
    ; --- STATE: VISIBLE ---
    xor a                   ; Set State ID 0

.check_change:
    ld b, a                 ; New State -> B
    ld a, [wTemp]           ; Old State -> A
    cp b                    ; Compare
    jr z, .sync_fps         ; If equal, skip drawing but GO TO SYNC

    ; --- Apply Change ---
    ld a, b                 
    ld [wTemp], a           
    
    and a                   
    jr nz, .draw_empty

.draw_text:
    ld hl, _SCRN0 + (14 * 32) + 8
    ld de, Str_Press
    call PrintString
    ld hl, _SCRN0 + (16 * 32) + 8
    ld de, Str_Start
    call PrintString
    jr .sync_fps            ; Done drawing, go to sync

.draw_empty:
    ld hl, _SCRN0 + (14 * 32) + 8
    ld de, Str_Press_Clear
    call PrintString
    ld hl, _SCRN0 + (16 * 32) + 8
    ld de, Str_Start_Clear
    call PrintString
    ; Fall through to sync...


    ; --- 3. SYNC TO 60 FPS (IMPORTANT) ----------------------------------------------------------------
.sync_fps:
    
    ; 1. Audio Update (Must be called ONCE per frame)
    call update_audio

    ; 2. Wait until VBlank is OVER (Scanlines 0-143)
    ; This loop prevents the code from running multiple times in the same VBlank interval.
    ; If we don't do this, the game runs at 1000+ FPS during VBlank!
.wait_active:
    ldh a, [rLY]
    cp 144
    jr nc, .wait_active

    ; 3. Wait for NEW VBlank Start (Line 144)
.wait_vblank:
    ldh a, [rLY]
    cp 144
    jr c, .wait_vblank

    ret


    ; --- Init Game when start is pressed --------------------------------------------------------------
.start_pressed:
    ; --- PLAY SFX ---
    ld a, SFX_UI_SELECT
    call play_sfx

    ; 2. START GAMEPLAY MUSIC
    ; This loads the new song pointer and enables music
    call load_gameplay_music

    ; Seed RNG
    ld a, [rDIV]
    ld b, a
    ld a, [wTitleTimer]
    xor b
    ld [wRandomSeed], a
    
    ; Init Genomes & Game
    call init_genomes
    call init_gameplay_state
    
    ld a, STATE_GAMEPLAY
    ld [wGameState], a
    ret