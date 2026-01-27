
SECTION "Leaderboard Logic", ROM0


init_highscore_memory:
; ======================================================================================================
    ; Checks if the Save RAM (SRAM) contains valid data
    ; If the "Magic Byte" is missing, we assume the save is empty/corrupt and format it
    ld a, $0A
    ld [rRAMG], a               ; Enable SRAM access (Write $0A to RAM Gate)

    ld a, [sHighscoreMagic]     ; Read the magic byte from SRAM
    cp HIGHSCORE_MAGIC_BYTE     ; Compare with expected value
    jr z, .close_sram           ; If Zero Flag is set (Match), SRAM is valid. Skip formatting

    call format_sram            ; If no match, SRAM is invalid. Initialize with default values
    
    ld a, HIGHSCORE_MAGIC_BYTE
    ld [sHighscoreMagic], a     ; Write the magic byte so it's valid next time

.close_sram:
    xor a
    ld [rRAMG], a               ; Disable SRAM access (Write $00) to protect data
    ret



format_sram:
; ======================================================================================================
    ; Wipes the Highscore table with default placeholder entries.
    ld hl, sHighscoreData   ; Point HL to start of Highscore area in SRAM
    ld b, HIGHSCORE_COUNT   ; Load loop counter (number of entries)

.loop_entries:
    ; --- Init Name "..."
    ld a, "."
    ld [hli], a             ; Write char 1
    ld [hli], a             ; Write char 2
    ld [hli], a             ; Write char 3
    
    ; --- Level 0 ---
    xor a
    ld [hli], a             ; Write Level 0
    
    ; --- Time 0 ---
    ld [hli], a             ; Write Time High Byte (0)
    ld [hli], a             ; Write Time Low Byte (0)
    
    dec b                   ; Decrement loop counter
    jr nz, .loop_entries    ; Loop if not zero
    ret



check_new_highscore:
; ======================================================================================================
    ; Checks if the player's current stats qualify for the highscore list.
    ; Output: Carry Flag SET = Yes (Rank in wNewHighscorePos), Carry CLEAR = No.
    
    ld a, $0A
    ld [rRAMG], a           ; Enable SRAM

    ld hl, sHighscoreData   ; Start at the top of the list (Rank 1)
    ld b, 0                 ; Rank Counter (0 = 1st place, 4 = 5th place)
    
.check_loop:
    push bc                 ; Save registers
    push hl
    
    ; --- 1. CHECK LEVEL (Higher = Better) ---
    ; Skip Name (3 bytes) to reach the Level byte
    inc hl
    inc hl
    inc hl
    
    ld a, [hl]              ; Load saved Level
    ld c, a
    ld a, [wPlayerLevel]    ; Load player's Level
    
    cp c                    ; Compare Player(A) with Saved(C)
    jr z, .level_equal      ; If equal, we must check the time
    jr nc, .is_better       ; If No Carry (Player > Saved), player is better!
    
                            ; If Carry Set (Player < Saved), player is worse.
    jr .next_entry


.level_equal:
    ; --- 2. CHECK TIME (Higher/Longer = Better) ---
    inc hl                     ; Point to Time High Byte
    
    ld a, [wGameTimeSeconds+1] ; Player High Byte
    ld c, a
    ld a, [hl]                 ; Saved High Byte
    cp c
    jr c, .is_better           ; If Saved < Player (Carry Set), Player survived longer -> Better
    jr nz, .next_entry         ; If Saved > Player, Player is worse -> Next
    
    inc hl                     ; Point to Time Low Byte
    ld a, [wGameTimeSeconds]   ; Player Low Byte
    ld c, a
    ld a, [hl]                 ; Saved Low Byte
    cp c
    jr c, .is_better           ; Saved < Player -> Better
    
    ; Equal or Worse -> Next

.next_entry:
    pop hl                  ; Restore HL to start of current entry
    ld de, HS_ENTRY_SIZE
    add hl, de              ; Move HL to the next entry
    
    pop bc                  ; Restore Rank Counter
    inc b
    ld a, b
    cp HIGHSCORE_COUNT      ; Check if we checked all 5 ranks
    jr nz, .check_loop
    
    ; --- NO HIGHSCORE ---
    xor a
    ld [rRAMG], a           ; Disable SRAM
    and a                   ; Clear Carry Flag
    ret

.is_better:
    pop hl
    pop bc
    ld a, b
    ld [wNewHighscorePos], a ; Save the rank where we insert
    
    xor a
    ld [rRAMG], a           ; Disable SRAM
    scf                     ; Set Carry Flag (Success)
    ret



insert_highscore:
; ======================================================================================================
    ; Inserts the new highscore at the position determined by check_new_highscore
    ; Shifts lower ranks down to make space
    ld a, $0A
    ld [rRAMG], a             ; Enable SRAM

    ; 1. Shift entries down
    ld a, HIGHSCORE_COUNT - 1
    ld b, a                   ; Start at the last entry (Rank 4)
    
.shift_loop:
    ld a, [wNewHighscorePos]
    cp b                      ; Are we at the insertion point?
    jr z, .shift_done         ; Yes, stop shifting
    
    call copy_sram_entry_down ; Copy entry B-1 to B
    dec b
    jr .shift_loop
    
.shift_done:

    ; 2. Write New Entry
    ld a, [wNewHighscorePos]
    call get_sram_ptr       ; Get address for the new rank
    
    ; Name
    ld a, [wNameEntryChars]
    ld [hli], a
    ld a, [wNameEntryChars+1]
    ld [hli], a
    ld a, [wNameEntryChars+2]
    ld [hli], a
    
    ; Level
    ld a, [wPlayerLevel]
    ld [hli], a
    
    ; Time
    ld a, [wGameTimeSeconds+1]
    ld [hli], a
    ld a, [wGameTimeSeconds]
    ld [hli], a
    
    xor a
    ld [rRAMG], a           ; Disable SRAM
    ret



copy_sram_entry_down:
    ; Helper: Copies entry at index B-1 to index B
    push bc
    
    ld a, b
    call get_sram_ptr       ; Get Dest Address (Index B)
    ld d, h
    ld e, l                 ; DE = Dest
    
    pop bc
    push bc
    ld a, b
    dec a
    call get_sram_ptr       ; Get Source Address (Index B-1)
    
    ld c, HS_ENTRY_SIZE     ; Bytes to copy
    call memcopy_sram       ; Perform copy
    
    pop bc
    ret

get_sram_ptr:
    ; Input: A = Index. Output: HL = Address
    push de
    ld hl, sHighscoreData
    ld d, 0
    ld e, HS_ENTRY_SIZE
    and a
    jr z, .done
.add_loop:
    add hl, de
    dec a
    jr nz, .add_loop
.done:
    pop de
    ret
    
memcopy_sram:
    ld a, [hli]
    ld [de], a
    inc de
    dec c
    jr nz, memcopy_sram
    ret



init_name_entry:
; ======================================================================================================
    ; Initializes the screen where the player enters their name
    call stop_lcd_safe

    ; --- 1. RESET CAMERA & WINDOW ---
    xor a
    ld [rSCX], a
    ld [rSCY], a
    ld [rWX], a
    ld a, 144
    ld [rWY], a         ; Move Window Offscreen

    ; --- 2. CLEAR OAM ---
    ld hl, $FE00
    ld b, 160
    xor a
.clear_hw_oam:
    ld [hli], a
    dec b
    jr nz, .clear_hw_oam
    
    ld hl, _OAMRAM
    ld b, 160
    xor a
.clear_sw_oam:
    ld [hli], a
    dec b
    jr nz, .clear_sw_oam


    ; --- 3. CLEAN VRAM ---
    ld hl, $8000
    ld bc, $1800
    xor a
    call memfill_fast


    ; --- 4. LOAD ASSETS ---
    
    ; A) Load Font (to $8800)
    call LoadFont

    ; B) Load Upgrade Tiles (to $8300) - Same as Upgrade Screen!
    ; This puts the Arrow at Tile ID 48.
    ld de, upgrade_tiles_start
    ld hl, $8300
    ld bc, upgrade_tiles_end - upgrade_tiles_start
    call memcopy


    ; --- 5. SETUP BG MAP ---
    ; Clear BG with SPACE (Tile 128)
    ld hl, $9800
    ld bc, 1024
    ld a, TILE_SPACE 
    call memfill_fast 
    
    xor a
    ld [wNameEntryCursor], a
    
    ; Default Name "AAA"
    ld a, "A"
    ld [wNameEntryChars], a
    ld [wNameEntryChars+1], a
    ld [wNameEntryChars+2], a

    ; Draw Static Text
    ld hl, $9800 + (32 * 3) + 4
    ld de, Str_NewRecord
    call PrintString_Fast

    ld hl, $9800 + (32 * 6) + 4
    ld de, Str_EnterName
    call PrintString_Fast
    
    ld hl, $9800 + (32 * 14) + 2
    ld de, Str_Controls
    call PrintString_Fast

    ; Setup Display
    ld a, %11100100
    ld [rBGP], a
    
    ; IMPORTANT: Force LCD Mode $91
    ; Bit 7 (LCD ON) | Bit 4 (Tile Data $8000) | Bit 0 (BG ON)
    ; We need Bit 4 set so Tile 48 (Arrow) is read from $8300, not $9300.
    ld a, $91  
    ld [rLCDC], a
    
    call draw_name_entry_visuals
    ret



update_name_entry:
; ======================================================================================================
    ; Main loop for the name entry screen.
    ; Input read in main_loop
    
    ld a, [wNewKeys]
    ld b, a
    
    bit PADB_START, b
    jr nz, .confirm
    
    bit PADB_LEFT, b
    jr nz, .cursor_left
    bit PADB_RIGHT, b
    jr nz, .cursor_right
    
    bit PADB_UP, b
    jr nz, .char_next
    bit PADB_DOWN, b
    jr nz, .char_prev
    
    call draw_name_entry_visuals
    jr .sync

.cursor_left:
    ld a, [wNameEntryCursor]
    and a
    jr z, .sync
    dec a
    ld [wNameEntryCursor], a
    jr .sfx_move

.cursor_right:
    ld a, [wNameEntryCursor]
    cp 2
    jr z, .sync
    inc a
    ld [wNameEntryCursor], a
    jr .sfx_move

.char_next:
    call get_char_ptr
    ld a, [hl]
    inc a
    cp "Z" + 1
    jr c, .save_char
    ld a, "A"           ; Wrap around Z -> A
    jr .save_char

.char_prev:
    call get_char_ptr
    ld a, [hl]
    dec a
    cp "A" - 1
    jr nz, .save_char
    ld a, "Z"           ; Wrap around A -> Z
    
.save_char:
    ld [hl], a
    ld a, SFX_UI_SWITCH
    call play_sfx
    jr .sync

.sfx_move:
    ld a, SFX_UI_SWITCH
    call play_sfx
    ; fallthrough

.sync:
    call update_audio
    ; VBlank Sync
    .w1:
    ldh a, [rLY]
    cp 144
    jr nc, .w1
    .w2:
    ldh a, [rLY]
    cp 144
    jr c, .w2
    ret

.confirm:
    ld a, SFX_UPGRADE_PICK
    call play_sfx
    
    call insert_highscore
    
    ld a, STATE_LEADERBOARD
    ld [wGameState], a
    call init_leaderboard
    ret

get_char_ptr:
    ld hl, wNameEntryChars
    ld a, [wNameEntryCursor]
    ld e, a
    ld d, 0
    add hl, de
    ret



draw_name_entry_visuals:
; ======================================================================================================
    ; Draws the "AAA" name and the cursor arrow.
    ; Includes fixes to protect Register A during VRAM waits.

    ; 1. Draw the 3 characters
    ld hl, $9800 + (32 * 9) + 8
    
    ld a, [wNameEntryChars]
    call draw_char_safe
    inc hl
    ld a, [wNameEntryChars+1]
    call draw_char_safe
    inc hl
    ld a, [wNameEntryChars+2]
    call draw_char_safe
    
    ; 2. Draw Cursor Row (Position 0, 1, 2)
    ld hl, $9800 + (32 * 10) + 8
    
    ; --- Pos 0 ---
    ld a, [wNameEntryCursor]
    cp 0
    jr nz, .draw_space_0
    
    ld a, TILE_ARROW    ; Load Arrow ID
    jr .draw_0

.draw_space_0:
    ld a, TILE_SPACE    ; Load Space ID

.draw_0:
    push af             ; FIX: Save A (Tile ID)
    call wait_vram      ; Destroys A
    pop af              ; FIX: Restore A
    ld [hli], a         ; Write & Move Right


    ; --- Pos 1 ---
    ld a, [wNameEntryCursor]
    cp 1
    jr nz, .draw_space_1
    
    ld a, TILE_ARROW
    jr .draw_1

.draw_space_1:
    ld a, TILE_SPACE

.draw_1:
    push af             ; FIX: Save A
    call wait_vram
    pop af              ; FIX: Restore A
    ld [hli], a


    ; --- Pos 2 ---
    ld a, [wNameEntryCursor]
    cp 2
    jr nz, .draw_space_2
    
    ld a, TILE_ARROW
    jr .draw_2

.draw_space_2:
    ld a, TILE_SPACE

.draw_2:
    push af             ; FIX: Save A
    call wait_vram
    pop af              ; FIX: Restore A
    ld [hl], a

    ret



draw_char_safe:
; ======================================================================================================    
    push hl
    sub 32
    add FONT_START_TILE
    push af
    call wait_vram
    pop af
    pop hl
    ld [hl], a
    ret



init_leaderboard:
; ======================================================================================================
    ; Initializes the Leaderboard display state.

    call stop_lcd_safe
    
    ; --- RESET ---
    xor a
    ld [rSCX], a
    ld [rSCY], a
    ld [rWX], a
    ld a, 144
    ld [rWY], a

    ; Clear OAM
    ld hl, $FE00
    ld b, 160
    xor a
.clear_hw_oam_lb:
    ld [hli], a
    dec b
    jr nz, .clear_hw_oam_lb

    ; Clean VRAM
    ld hl, $8000
    ld bc, $1800
    xor a
    call memfill_fast

    ; Load Font
    call LoadFont

    ; Clear BG with SPACE
    ld hl, $9800
    ld bc, 1024
    ld a, TILE_SPACE
    call memfill_fast
    
    ld hl, $9800 + (32 * 2) + 5
    ld de, Str_Leaderboard
    call PrintString_Fast
    
    ld hl, $9800 + (32 * 4) + 3
    ld de, Str_Header
    call PrintString_Fast
    
    call draw_sram_list 
    
    ld hl, $9800 + (32 * 15) + 4
    ld de, Str_PressStart
    call PrintString_Fast

    ld a, %11100100
    ld [rBGP], a
    
    ld a, LCDCF_ON | LCDCF_BG8000 | LCDCF_BGON
    ld [rLCDC], a
    ret



update_leaderboard:
; ======================================================================================================
    ; Waits for input on the Leaderboard screen.
    ; Input read in main_loop
    
    ld a, [wNewKeys]
    and PADF_START
    jr z, .wait
    
    ld a, SFX_UI_SELECT
    call play_sfx
    
    call load_title_music
    
    ld a, STATE_TITLE_SCREEN
    ld [wGameState], a
    call init_title_screen
    
.wait:
    call update_audio
    .w1:
    ldh a, [rLY]
    cp 144
    jr nc, .w1
    .w2:
    ldh a, [rLY]
    cp 144
    jr c, .w2
    ret



draw_sram_list:
; ======================================================================================================
    ; Reads Highscores from SRAM and draws them to the background map.

    ld a, $0A
    ld [rRAMG], a           ; Enable SRAM
    
    ld hl, sHighscoreData
    ld b, 0                 ; Counter (Rank)
    
    ld de, $9800 + (32 * 6) + 3 ; Destination address in VRAM
    
.list_loop:
    push bc
    push hl
    push de
    
    ; Rank (1-5)
    ld a, b
    inc a
    add 144         ; '0' mapped
    ld [de], a
    inc de
    
    ld a, "."
    sub 32
    add 128
    ld [de], a

    inc de              ; To Change Padding between Rank and Name -> add "inc de"
    inc de
    
    ; Name (3 Chars)
    ld a, [hli]
    call draw_char_fast
    ld a, [hli]
    call draw_char_fast
    ld a, [hli]
    call draw_char_fast
    
    inc de              ; Padding between Name and LvL        
    inc de
    
    ; Level
    ld a, [hli]
    call draw_number_2d
    
    inc de              ; Padding between LvL and Time
    inc de
    
    ; CODE for 4 Digits:
    ld a, [hli]       ; Load High Byte into A and increment SRAM ptr
    ld b, a           ; Move High Byte to H
    ld a, [hl]        ; Load Low Byte into A
    ld l, a           ; Move Low Byte to L
    ld h, b
    
    call draw_number_4d ; Call the new 4-digit drawer
    
    pop de
    ld hl, 32               ; Offset to next line (32 = 1 Line)
    add hl, de
    ld d, h
    ld e, l
    
    pop hl
    ld bc, HS_ENTRY_SIZE
    add hl, bc
    
    pop bc
    inc b
    ld a, b
    cp HIGHSCORE_COUNT
    jp nz, .list_loop
    
    xor a
    ld [rRAMG], a           ; Disable SRAM
    ret



; --- Helpers that assume LCD is OFF (No Wait) ---

draw_char_fast:
; ======================================================================================================    
    push hl
    sub 32
    add FONT_START_TILE
    ld [de], a
    inc de
    pop hl
    ret



draw_number_2d:
; ======================================================================================================    
    ld c, 0
.div10:
    sub 10
    jr c, .rem
    inc c
    jr .div10
.rem:
    add 10
    ld b, a
    ld a, c
    add 144         ; '0' mapped to font
    call draw_char_raw_fast
    ld a, b
    add 144
    call draw_char_raw_fast
    ret



draw_number_3d:
; ======================================================================================================    
    ld c, 0
.div100:
    sub 100
    jr c, .rem100
    inc c
    jr .div100
.rem100:
    add 100
    ld b, a 
    ld a, c
    add 144
    call draw_char_raw_fast
    ld a, b
    ld c, 0
.div10_2:
    sub 10
    jr c, .rem10_2
    inc c
    jr .div10_2
.rem10_2:
    add 10
    ld b, a
    ld a, c
    add 144
    call draw_char_raw_fast
    ld a, b
    add 144
    call draw_char_raw_fast
    ret



draw_char_raw_fast:
; ======================================================================================================    
    push hl
    ld [de], a
    inc de
    pop hl
    ret



PrintString_Fast:
; ======================================================================================================    
.loop:
    ld a, [de]
    inc de
    and a
    ret z
    sub 32
    add FONT_START_TILE
    ld [hli], a
    jr .loop



memfill_fast:
; ======================================================================================================    
    ld [hli], a
    dec bc
    ld d, a
    ld a, b
    or c
    jr z, .done
    ld a, d
    jr memfill_fast
.done:
    ret



wait_vram:
; ======================================================================================================    
    ldh a, [rSTAT]
    and 2
    jr nz, wait_vram
    ret



draw_number_4d:
; ======================================================================================================
    ; Input: HL = 16-bit Number (0-9999)
    ; Input: DE = VRAM Destination Address
    ; Output: Draws 4 digits to [DE] and advances DE

    ; --- Digit 1: Thousands (1000s) ---
    ld bc, -1000        ; Load -1000 (Two's complement)
    ld a, 255           ; Start counter at -1
.loop1000:
    inc a               ; Count up
    add hl, bc          ; HL = HL - 1000
    jr c, .loop1000     ; If Carry set, result is positive -> Continue
    
    ; Restore Remainder
    ld bc, 1000
    add hl, bc
    
    ; Draw Digit
    add 144             ; Map to Font '0'
    call draw_char_raw_fast


    ; --- Digit 2: Hundreds (100s) ---
    ld bc, -100
    ld a, 255
.loop100:
    inc a
    add hl, bc
    jr c, .loop100
    
    ld bc, 100
    add hl, bc
    
    add 144
    call draw_char_raw_fast


    ; --- Digit 3: Tens (10s) ---
    ld bc, -10
    ld a, 255
.loop10:
    inc a
    add hl, bc
    jr c, .loop10
    
    ld bc, 10
    add hl, bc
    
    add 144
    call draw_char_raw_fast


    ; --- Digit 4: Ones (Remainder) ---
    ld a, l             ; The remainder is in L (always < 10)
    add 144
    call draw_char_raw_fast
    
    ret



Str_NewRecord:   db "NEW RECORD!", 0
Str_EnterName:   db "ENTER NAME:", 0
Str_Controls:    db "UP/DOWN & START", 0
Str_Leaderboard: db "LEADERBOARD", 0
Str_Header:      db "RK NAME LVL TIME", 0
Str_PressStart:  db "PRESS START", 0