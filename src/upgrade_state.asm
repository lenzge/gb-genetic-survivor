SECTION "Upgrade State", ROM0

; Constants for Font
DEF FONT_START_TILE EQU 80  ; Start Index for ASCII Font in VRAM

init_upgrade_state:
; ======================================================================================================

    ; --- 1. SAFE MODE & CLEANUP -----------------------------------------------------------------------

    ; Turn off LCD first to prevent visual glitches/freezes visible to player
    call stop_lcd_safe

    ; --- RNG INJECTION (Entropy) ---
    ; Mix the current hardware timer (rDIV) into the seed.
    ; This ensures that even with identical gameplay inputs, the upgrades
    ; depend on the exact sub-second timing.
    ld a, [rDIV]        ; Read Hardware Timer (counts up continuously)
    ld b, a
    ld a, [wRandomSeed] ; Load current seed
    xor b               ; Mix them
    ld [wRandomSeed], a ; Store new seed

    ; Clear Hardware OAM
    ld hl, $FE00
    ld b, 160
    xor a
.clear_hw:
    ld [hli], a
    dec b
    jr nz, .clear_hw
    
    ; Clear Shadow OAM
    ld hl, _OAMRAM
    ld b, 160
    xor a
.clear_sw:
    ld [hli], a
    dec b
    jr nz, .clear_sw


    ; --- 2. LOGIC: RANDOMIZE UPGRADES (WITH SAFETY BREAK) ---------------------------------------------

    ; We implement a retry counter. If too many upgrades are maxed out, 
    ; the loop could become infinite. After 100 tries, we force a valid fallback.

    ; --- ROLL LEFT OPTION ---
    ld d, 100               ; Safety Counter: 100 attempts
.reroll_left:
    call Random4            ; Returns 0-15
    cp 6                    ; Check valid range (0-5)
    jr nc, .reroll_left_check

    ; Check if maxed
    ld c, a                 ; Backup ID
    call IsUpgradeMaxed     ; Checks if upgrade is available (clobbers A)
    ld a, c                 ; Restore ID
    jr nc, .left_found      ; If Carry Clear (Not Maxed) -> Valid!

.reroll_left_check:
    dec d                   ; Decrement safety counter
    jr nz, .reroll_left     ; If not 0, try again

    ; FAILSAFE LEFT: If we are here, we looped 100 times.
    ; Force 'Damage' (ID 5) because it has no hard limit.
    ld a, UPGRADE_DAMAGE

.left_found:
    ld [wUpgradeOptionLeft], a
    

    ; --- ROLL RIGHT OPTION ---
    ld d, 100               ; Reset Safety Counter
.reroll_right:
    call Random4
    cp 6
    jr nc, .reroll_right_check
    
    ; Check Duplicate
    ld b, a
    ld a, [wUpgradeOptionLeft]
    cp b
    ld a, b                 ; Restore A
    jr z, .reroll_right_check ; If equal, retry
    
    ; Check Maxed
    ld c, a                 ; Save ID in C
    call IsUpgradeMaxed     ; this destroys A
    ld a, c                 ; Restore Id from C
    jr nc, .right_found     ; If Carry Clear -> Valid!

.reroll_right_check:
    dec d
    jr nz, .reroll_right

    ; FAILSAFE RIGHT:
    ; Force 'Range' or 'Damage', ensuring it's not a duplicate of Left.
    ld a, [wUpgradeOptionLeft]
    cp UPGRADE_DAMAGE
    jr z, .force_range      ; If Left is Damage, force Range
    
    ld a, UPGRADE_DAMAGE    ; Else force Damage
    jr .right_found

.force_range:
    ld a, UPGRADE_RANGE

.right_found:
    ld [wUpgradeOptionRight], a
    
    ; Reset Cursor
    xor a
    ld [wUpgradeCursor], a


    ; --- 3. VISUALS: BACKGROUND -----------------------------------------------------------------------
    ld hl, _SCRN0
    ld bc, 1024
    ld a, 23            ; White Tile (Empty)
    call memfill
    ld hl, _SCRN1
    ld bc, 1024
    call memfill

    ; --- 4. LOAD TILES (UI + FONT) --------------------------------------------------------------------
    ; Note: We load the UI tiles at $8300. The font follows immediately after.
    ld de, upgrade_tiles_start
    ld hl, $8300
    ld bc, upgrade_tiles_end - upgrade_tiles_start
    call memcopy


    ; --- 5. DRAW TITLE TEXT ---------------------------------------------------------------------------
    ; "CHOOSE UPGRADE" using the new Text Engine
    ld hl, _SCRN0 + (32 * 3) + 3
    ld de, Str_TitleChoose
    call PrintString


    ; --- 6. DRAW MENU FRAMES & ICONS ------------------------------------------------------------------
    ; --- LEFT FRAME ---
    ld hl, _SCRN0 + (32 * 7) + 4
    call DrawFrame3x3
    
    ; ** LOAD ICON LEFT **
    ld hl, _SCRN0 + (32 * 8) + 5    ; Center of Frame
    ld a, [wUpgradeOptionLeft]
    call GetUpgradeIcon     
    ld [hl], a             

    ; --- RIGHT FRAME ---
    ld hl, _SCRN0 + (32 * 7) + 13
    call DrawFrame3x3
    
    ; ** LOAD ICON RIGHT **
    ld hl, _SCRN0 + (32 * 8) + 14   ; Center of Frame
    ld a, [wUpgradeOptionRight]
    call GetUpgradeIcon     
    ld [hl], a             


    ; --- 7. DRAW TEXT LABELS --------------------------------------------------------------------------
    call draw_upgrade_labels


    ; --- 8. LCD ON ------------------------------------------------------------------------------------
    call draw_cursor_visuals

    ld a, LCDCF_ON | LCDCF_BG8000 | LCDCF_OBJON | LCDCF_BGON
    ld [rLCDC], a
    xor a
    ld [rSCX], a
    ld [rSCY], a
    ret


; Helper: Draws a 3x3 Frame at HL (Top-Left corner)
DrawFrame3x3:
    push hl
    ld a, 49 ; Top-Left
    ld [hli], a
    ld a, 50 ; Top
    ld [hli], a
    ld a, 51 ; Top-Right
    ld [hli], a
    pop hl
    ld de, 32
    add hl, de
    push hl
    ld a, 52 ; Left
    ld [hli], a
    inc hl   ; Skip Center
    ld a, 53 ; Right
    ld [hli], a
    pop hl
    add hl, de
    ld a, 54 ; Bottom-Left
    ld [hli], a
    ld a, 55 ; Bottom
    ld [hli], a
    ld a, 56 ; Bottom-Right
    ld [hli], a
    ret


; NEW: Draws the static text labels below the frames based on selection
draw_upgrade_labels:
; ======================================================================================================
    
    ; --- LEFT LABEL ---
    ; Row 11, Col 2 (Left aligned)
    ld hl, _SCRN0 + (32 * 11) + 2   
    ld a, [wUpgradeOptionLeft]
    call DrawLabelString

    ; --- RIGHT LABEL ---
    ; Row 11, Col 11 (Left aligned relative to right box)
    ld hl, _SCRN0 + (32 * 11) + 11  
    ld a, [wUpgradeOptionRight]
    call DrawLabelString
    ret


; Helper: Selects String based on ID and prints it at HL
DrawLabelString:
    add a           ; x2 (Table is words)
    ld e, a
    ld d, 0
    
    ; Calculate pointer to String Table Entry
    push hl         ; Save VRAM Dest
    ld hl, LabelTable
    add hl, de
    ld a, [hli]
    ld e, a
    ld a, [hl]
    ld d, a         ; DE = String Address
    pop hl          ; Restore VRAM Dest
    




; -------------------------------------------------------------------------
; TEXT ENGINE CORE (Prototype)
; Input: DE = Pointer to ASCII String (Null terminated)
; Input: HL = VRAM Destination
; -------------------------------------------------------------------------
PrintString:
.loop:
    ld a, [de]      ; Load char
    inc de
    and a           ; Check for 0 terminator
    ret z
    
    ; ASCII Mapping Logic:
    ; Space (32) should map to Tile 80
    ; Calculation: TileID = Char - 32 + FONT_START_TILE (80)
    
    sub 32          ; Convert ASCII to Offset
    add FONT_START_TILE
    
    push af
    .wait:
    ldh a, [rSTAT]
    and 2
    jr nz, .wait
    pop af
    
    ld [hli], a     ; Write to VRAM
    jr .loop


; --- STRINGS ---
Str_TitleChoose: db "CHOOSE UPGRADE", 0

LabelTable:
    dw Str_Heal
    dw Str_Spd
    dw Str_Rng
    dw Str_Wid
    dw Str_Dmg
    dw Str_Mov

Str_Heal: db "+Health ", 0
Str_Spd:  db "+AtkSpd ", 0
Str_Rng:  db "+Range ", 0
Str_Wid:  db "+AtkDir ", 0
Str_Dmg:  db "+Damage ", 0
Str_Mov:  db "+MoveSpd ", 0



update_upgrade_state:
; ======================================================================================================
    .wait:
    ldh a, [rLY]
    cp 144
    jr c, .wait

    call update_keys
    ld a, [wNewKeys]
    ld b, a
    
    bit PADB_LEFT, b
    jr z, .check_right
    xor a
    ld [wUpgradeCursor], a  ; Cursor Left (0)
    call draw_cursor_visuals 
    jr .end_input

    .check_right:
    bit PADB_RIGHT, b
    jr z, .check_confirm
    ld a, 1
    ld [wUpgradeCursor], a  ; Cursor Right (1)
    call draw_cursor_visuals 
    jr .end_input

    .check_confirm:
    bit PADB_A, b
    jr z, .end_input
    call perform_upgrade_selection
    call exit_upgrade_state
    .end_input:
    ret



draw_cursor_visuals:
; ======================================================================================================
    .wait_vblank:
    ldh a, [rSTAT]
    and 2
    jr nz, .wait_vblank

    ; Clear old cursor positions
    ld hl, _SCRN0 + (32 * 10) + 5
    ld a, 23            ; White/Empty
    ld [hl], a
    ld hl, _SCRN0 + (32 * 10) + 14
    ld [hl], a
    
    ; Draw new cursor
    ld a, [wUpgradeCursor]
    and a
    jr z, .cursor_left
    
    ; Right Cursor
    ld hl, _SCRN0 + (32 * 10) + 14
    ld a, 48            ; Arrow UP
    ld [hl], a
    ret
    
    .cursor_left:
    ld hl, _SCRN0 + (32 * 10) + 5
    ld a, 48            ; Arrow UP
    ld [hl], a
    ret



perform_upgrade_selection:
; ======================================================================================================
    ld a, [wUpgradeCursor]
    and a
    jr z, .apply_left
    ld a, [wUpgradeOptionRight]
    call ApplyUpgradeEffect
    ret
    .apply_left:
    ld a, [wUpgradeOptionLeft]
    call ApplyUpgradeEffect
    ret



exit_upgrade_state:
; ======================================================================================================
    call stop_lcd_safe

    ; Restore Gameplay Background
    ld de, background_map_start
    ld hl, _SCRN0
    ld bc, background_map_end - background_map_start
    call memcopy
    
    ; Clear Window
    ld a, 42
    ld hl, _SCRN1
    ld bc, 1024
    call memfill
    
    ; Restore HUD Static Elements
    ld hl, _SCRN1   
    ld a, 40        ; "HP"
    ld [hli], a     
    ld hl, _SCRN1 + 32  
    ld a, 43        ; "Lvl"
    ld [hli], a     
    ld a, 44        ; Cap
    ld [hli], a
    
    ; Enable LCD
    ld a, LCDCF_ON | LCDCF_WIN9C00 | LCDCF_WINON | LCDCF_BG8000 | LCDCF_OBJON | LCDCF_BGON
    ld [rLCDC], a

    ; Switch State
    ld a, STATE_GAMEPLAY
    ld [wGameState], a
    call init_enemies
    ret



; HELPER: Check if Upgrade is Maxed
; Input: A = Upgrade ID
; Output: Carry Flag Set if Maxed (True), Clear if Available (False)
IsUpgradeMaxed:
; ======================================================================================================    
    cp UPGRADE_ATK_SPD
    jr z, .check_spd
    cp UPGRADE_RANGE
    jr z, .check_range
    cp UPGRADE_WIDTH   
    jr z, .check_width
    cp UPGRADE_MOVESPEED
    jr z, .check_move_speed
    
    ; Heal, Range and Damage have no hard limit for now
    and a           ; Clear Carry
    ret


.check_spd:
    ld hl, wPlayerAttackCooldown
    ld a, [hl]
    cp 6            ; Min cooldown is 5. If < 6, it is maxed.
    ret c           ; Return Carry if Maxed
    and a           ; Clear Carry
    ret

.check_width:
    ld a, [wWeaponWidth]
    cp WEAPON_WIDTH_LVL7
    jr z, .is_maxed
    and a
    ret

.check_move_speed:
    ld a, [wPlayerBoostThreshold]
    cp 1            ; If Threshold is 1, we are at Max Speed (2px permanently)
    jr z, .is_maxed
    and a           ; Clear Carry (Available)
    ret

.check_range:
    ld a, [wPlayerAttackRange]
    cp WEAPON_MAX_RANGE     ; Compare current with Max
    jr nc, .is_maxed        ; If Current >= Max, it is maxed
    and a                   ; Clear Z flag (Not maxed)
    ret    

.is_maxed:
    scf             ; Set Carry Flag
    ret



; HELPER: Get Icon for Upgrade
; Input: A = Upgrade ID
; Output: A = Tile ID (Unique IDs)
GetUpgradeIcon:
; ======================================================================================================
    cp UPGRADE_HEAL
    jr z, .icon_hp
    cp UPGRADE_ATK_SPD
    jr z, .icon_spd
    cp UPGRADE_RANGE
    jr z, .icon_range
    cp UPGRADE_WIDTH
    jr z, .icon_width
    cp UPGRADE_DAMAGE
    jr z, .icon_dmg
    cp UPGRADE_MOVESPEED
    jr z, .icon_mvspd
    ret

.icon_hp:
    ld a, 68 ; Unique Heart
    ret
.icon_spd:
    ld a, 69 ; Unique Lightning
    ret
.icon_range:
    ld a, 70 ; Unique Target/Bow
    ret
.icon_width:
    ld a, 71 ; Unique Wide Bar
    ret
.icon_dmg:
    ld a, 72 ; NEW: Sword
    ret
.icon_mvspd:
    ld a, 73 ; NEW: Boot
    ret



; LOGIC: Apply Upgrade Effect
ApplyUpgradeEffect:
; ======================================================================================================
    cp UPGRADE_HEAL
    jr z, .do_heal
    cp UPGRADE_ATK_SPD
    jr z, .do_atk_spd
    cp UPGRADE_RANGE
    jr z, .do_range
    cp UPGRADE_WIDTH
    jr z, .do_width
    cp UPGRADE_DAMAGE
    jr z, .do_dmg
    cp UPGRADE_MOVESPEED
    jr z, .do_mvspd
    ret

.do_heal:
    ld hl, wPlayerMaxHP
    ld a, [hl]
    add 20                  ; Add Upgrade Amount
    ld [hl], a
    ld [wPlayerHP], a
    ret

.do_atk_spd:
    ld hl, wPlayerAttackCooldown
    ld a, [hl]
    sub 5
    jr c, .clamp_min ; Underflow protection
    cp 5
    jr nc, .spd_ok
.clamp_min:
    ld a, 5
.spd_ok:
    ld [hl], a
    ret

.do_range:
    ld a, [wPlayerAttackRange]
    
    ; --- Safety Check ---
    cp WEAPON_MAX_RANGE     ; Check if already at limit
    ret nc                  ; If A >= Max, do nothing
    
    ; --- Apply Increase ---
    add WEAPON_RANGE_INC    ; Add 8 Pixels
    ld [wPlayerAttackRange], a
    ret

.do_width:
    ld a, [wWeaponWidth]
    cp WEAPON_WIDTH_LVL7
    ret z                   
    
    inc a                   ; 0 -> 1 -> 2 -> 3 -> 4
    ld [wWeaponWidth], a
    ret

.do_dmg:
    ld hl, wPlayerDamage
    ld a, [hl]
    add 10          ; Increase Damage by 10
    jr nc, .dmg_ok
    ld a, 255       ; Clamp at 255
.dmg_ok:
    ld [hl], a
    ret

.do_mvspd:
    ld hl, wPlayerBoostThreshold
    ld a, [hl]
    
    and a           ; Check if 0 (Start value)
    jr nz, .decrease_threshold
    
    ; First Upgrade: Set to 6 (Gentle start: boost every 6th frame)
    ld a, 6
    ld [hl], a
    ret

.decrease_threshold:
    dec [hl]        ; Decrease gap (6->5->4->3->2->1)
    ret



; ======================================================================================================
; GRAPHICS DATA
; ======================================================================================================

upgrade_tiles_start:

    ; --- UI FRAME & CURSOR TILES (IDs 48-56) ---
    ; ID 48 - Arrow Cursor
    dw `00000000
    dw `00030000
    dw `00333000
    dw `03333300
    dw `00333000
    dw `00333000
    dw `00000000
    dw `00000000

    ; ID 49 - Top-Left Corner
    dw `00000000
    dw `00000000
    dw `00333333
    dw `00300000
    dw `00300000
    dw `00300000
    dw `00300000
    dw `00300000

    ; ID 50 - Top Edge
    dw `00000000
    dw `00000000
    dw `33333333
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000

    ; ID 51 - Top-Right Corner
    dw `00000000
    dw `00000000
    dw `33333300
    dw `00000300
    dw `00000300
    dw `00000300
    dw `00000300
    dw `00000300

    ; ID 52 - Left Edge
    dw `00300000
    dw `00300000
    dw `00300000
    dw `00300000
    dw `00300000
    dw `00300000
    dw `00300000
    dw `00300000

    ; ID 53 - Right Edge
    dw `00000300
    dw `00000300
    dw `00000300
    dw `00000300
    dw `00000300
    dw `00000300
    dw `00000300
    dw `00000300

    ; ID 54 - Bottom-Left Corner
    dw `00300000
    dw `00300000
    dw `00300000
    dw `00300000
    dw `00300000
    dw `00333333
    dw `00000000
    dw `00000000

    ; ID 55 - Bottom Edge
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `33333333
    dw `00000000
    dw `00000000

    ; ID 56 - Bottom-Right Corner
    dw `00000300
    dw `00000300
    dw `00000300
    dw `00000300
    dw `00000300
    dw `33333300
    dw `00000000
    dw `00000000

    ; --- PADDING for IDs 57-67 (Reserved for alignment if needed, but we just fill with 0) ---
    ; To reach ID 68 (Icons), we need 11 Empty Tiles.
    ; This keeps the icons at their old IDs (68) which I assume you liked.
    REPT 11
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    ENDR


    ; --- UPGRADE ICONS (IDs 68-73) ---
    ; Using Color 3 (Black)
    
    ; ID 68 - HEAL
    dw `00000000
    dw `01100110
    dw `11111111
    dw `11111111
    dw `01111110
    dw `00111100
    dw `00011000
    dw `00000000

    ; ID 69 - SPEED
    dw `00001100
    dw `00011000
    dw `00110000
    dw `01111100
    dw `00001100
    dw `00011000
    dw `00110000
    dw `00100000

    ; ID 70 - RANGE
    dw `00000000
    dw `01111110
    dw `10000001
    dw `00000000
    dw `00111100
    dw `01000010
    dw `00000000
    dw `00011000

    ; ID 71 - WIDTH
    dw `00000000
    dw `00000000
    dw `00100100
    dw `01000010
    dw `11111111
    dw `01000010
    dw `00100100
    dw `00000000

    ; ID 72 - DAMAGE
    dw `01000010
    dw `11100010
    dw `01000110
    dw `00000110
    dw `00000110
    dw `00000110
    dw `00001111
    dw `00000110

    ; ID 73 - MOVESPEED
    dw `01010000
    dw `00101000
    dw `00010100
    dw `00001010
    dw `00010100
    dw `00101000
    dw `01010000
    dw `00000000

    ; --- PADDING for IDs 74-79 ---
    ; To reach ID 80 (Font Start), we need 6 Empty Tiles.
    REPT 6
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    ENDR


; ======================================================================================================
; FULL 8x8 PIXEL FONT (Start Tile 80)
; ======================================================================================================
; This maps ASCII 32-122
; 32 = Space
; 48-57 = 0-9
; 65-90 = A-Z
; 97-122 = a-z
; Includes some symbols

FontStart:
    ; 32 Space
    dw `00000000, `00000000, `00000000, `00000000, `00000000, `00000000, `00000000, `00000000
    ; 33 !
    dw `00010000, `00010000, `00010000, `00010000, `00010000, `00000000, `00010000, `00000000
    ; 34 "
    dw `00101000, `00101000, `00000000, `00000000, `00000000, `00000000, `00000000, `00000000
    ; 35 #
    dw `00000000, `00100100, `01111110, `00100100, `01111110, `00100100, `00000000, `00000000
    ; 36 $
    dw `00010000, `00111100, `01010000, `00111000, `00000100, `01111000, `00010000, `00000000
    ; 37 %
    dw `00000000, `11000100, `11001000, `00010000, `00100000, `00010011, `00100011, `00000000
    ; 38 &
    dw `00100000, `01010000, `01010000, `00100000, `01010000, `10001000, `01110000, `00000000
    ; 39 '
    dw `00010000, `00010000, `00000000, `00000000, `00000000, `00000000, `00000000, `00000000
    ; 40 (
    dw `00001000, `00010000, `00100000, `00100000, `00100000, `00010000, `00001000, `00000000
    ; 41 )
    dw `00100000, `00010000, `00001000, `00001000, `00001000, `00010000, `00100000, `00000000
    ; 42 *
    dw `00000000, `00010000, `10010010, `00111000, `00010000, `00000000, `00000000, `00000000
    ; 43 +
    dw `00000000, `00010000, `00010000, `01111100, `00010000, `00010000, `00000000, `00000000
    ; 44 ,
    dw `00000000, `00000000, `00000000, `00000000, `00000000, `00010000, `00010000, `00100000
    ; 45 -
    dw `00000000, `00000000, `00000000, `01111110, `00000000, `00000000, `00000000, `00000000
    ; 46 .
    dw `00000000, `00000000, `00000000, `00000000, `00000000, `00011000, `00011000, `00000000
    ; 47 /
    dw `00000000, `00000010, `00000100, `00001000, `00010000, `00100000, `01000000, `00000000

    ; 0-9
    ; 48 0
    dw `00111000, `01000100, `01001100, `01010100, `01100100, `01000100, `00111000, `00000000
    ; 49 1
    dw `00010000, `00110000, `00010000, `00010000, `00010000, `00010000, `00111000, `00000000
    ; 50 2
    dw `00111000, `01000100, `00000100, `00001000, `00010000, `00100000, `01111100, `00000000
    ; 51 3
    dw `00111000, `01000100, `00000100, `00011000, `00000100, `01000100, `00111000, `00000000
    ; 52 4
    dw `00001000, `00011000, `00101000, `01001000, `01111100, `00001000, `00001000, `00000000
    ; 53 5
    dw `01111100, `01000000, `01111000, `00000100, `00000100, `01000100, `00111000, `00000000
    ; 54 6
    dw `00011000, `00100000, `01000000, `01111000, `01000100, `01000100, `00111000, `00000000
    ; 55 7
    dw `01111100, `00000100, `00001000, `00010000, `00100000, `00100000, `00100000, `00000000
    ; 56 8
    dw `00111000, `01000100, `01000100, `00111000, `01000100, `01000100, `00111000, `00000000
    ; 57 9
    dw `00111000, `01000100, `01000100, `00111100, `00000100, `00001000, `00110000, `00000000

    ; 58 :
    dw `00000000, `00000000, `00010000, `00000000, `00000000, `00010000, `00000000, `00000000
    ; 59 ;
    dw `00000000, `00000000, `00010000, `00000000, `00000000, `00010000, `00100000, `00000000
    ; 60 <
    dw `00001000, `00010000, `00100000, `00100000, `00010000, `00001000, `00000000, `00000000
    ; 61 =
    dw `00000000, `00000000, `01111100, `00000000, `01111100, `00000000, `00000000, `00000000
    ; 62 >
    dw `00100000, `00010000, `00001000, `00001000, `00010000, `00100000, `00000000, `00000000
    ; 63 ?
    dw `00111000, `01000100, `00000100, `00001000, `00010000, `00000000, `00010000, `00000000
    ; 64 @
    dw `00111000, `01000100, `00011100, `00101010, `00101110, `00100000, `00111110, `00000000

    ; A-Z (65-90)
    ; A
    dw `00111000, `01000100, `01000100, `01111100, `01000100, `01000100, `01000100, `00000000
    ; B
    dw `01111000, `01000100, `01000100, `01111000, `01000100, `01000100, `01111000, `00000000
    ; C
    dw `00111100, `01000000, `01000000, `01000000, `01000000, `01000000, `00111100, `00000000
    ; D
    dw `01111000, `01000100, `01000100, `01000100, `01000100, `01000100, `01111000, `00000000
    ; E
    dw `01111100, `01000000, `01000000, `01111000, `01000000, `01000000, `01111100, `00000000
    ; F
    dw `01111100, `01000000, `01000000, `01111000, `01000000, `01000000, `01000000, `00000000
    ; G
    dw `00111100, `01000000, `01000000, `01011100, `01000100, `01000100, `00111100, `00000000
    ; H
    dw `01000100, `01000100, `01000100, `01111100, `01000100, `01000100, `01000100, `00000000
    ; I
    dw `00111000, `00010000, `00010000, `00010000, `00010000, `00010000, `00111000, `00000000
    ; J
    dw `00000100, `00000100, `00000100, `00000100, `00000100, `01000100, `00111000, `00000000
    ; K
    dw `01000100, `01001000, `01010000, `01100000, `01010000, `01001000, `01000100, `00000000
    ; L
    dw `01000000, `01000000, `01000000, `01000000, `01000000, `01000000, `01111100, `00000000
    ; M
    dw `10000010, `11000011, `10100101, `10011001, `10000001, `10000001, `10000001, `00000000
    ; N
    dw `10000010, `11000010, `10100010, `10010010, `10001010, `10000110, `10000010, `00000000
    ; O
    dw `00111000, `01000100, `01000100, `01000100, `01000100, `01000100, `00111000, `00000000
    ; P
    dw `01111000, `01000100, `01000100, `01111000, `01000000, `01000000, `01000000, `00000000
    ; Q
    dw `00111000, `01000100, `01000100, `01000100, `01010100, `01001000, `00110100, `00000000
    ; R
    dw `01111000, `01000100, `01000100, `01111000, `01010000, `01001000, `01000100, `00000000
    ; S
    dw `00111100, `01000000, `01000000, `00111000, `00000100, `00000100, `01111000, `00000000
    ; T
    dw `01111100, `00010000, `00010000, `00010000, `00010000, `00010000, `00010000, `00000000
    ; U
    dw `01000100, `01000100, `01000100, `01000100, `01000100, `01000100, `00111000, `00000000
    ; V
    dw `01000100, `01000100, `01000100, `01000100, `01000100, `00101000, `00010000, `00000000
    ; W
    dw `10000001, `10000001, `10000001, `10011001, `10100101, `10100101, `01000010, `00000000
    ; X
    dw `10000001, `01000010, `00100100, `00011000, `00100100, `01000010, `10000001, `00000000
    ; Y
    dw `10000001, `01000010, `00100100, `00011000, `00010000, `00010000, `00010000, `00000000
    ; Z
    dw `01111110, `00000100, `00001000, `00010000, `00100000, `01000000, `01111110, `00000000

    ; 91 [
    dw `00011100, `00010000, `00010000, `00010000, `00010000, `00010000, `00011100, `00000000
    ; 92 \
    dw `01000000, `00100000, `00010000, `00001000, `00000100, `00000010, `00000001, `00000000
    ; 93 ]
    dw `00111000, `00001000, `00001000, `00001000, `00001000, `00001000, `00111000, `00000000
    ; 94 ^
    dw `00010000, `00101000, `01000100, `00000000, `00000000, `00000000, `00000000, `00000000
    ; 95 _
    dw `00000000, `00000000, `00000000, `00000000, `00000000, `00000000, `11111111, `00000000
    ; 96 `
    dw `00100000, `00010000, `00000000, `00000000, `00000000, `00000000, `00000000, `00000000

    ; a-z (97-122)
    ; a
    dw `00000000, `00000000, `00111000, `00000100, `00111100, `01000100, `00111100, `00000000
    ; b
    dw `01000000, `01000000, `01011100, `01100010, `01100010, `01100010, `01011100, `00000000
    ; c
    dw `00000000, `00000000, `00111100, `01000000, `01000000, `01000000, `00111100, `00000000
    ; d
    dw `00000100, `00000100, `00111100, `01000100, `01000100, `01000100, `00111100, `00000000
    ; e
    dw `00000000, `00000000, `00111000, `01000100, `01111100, `01000000, `00111100, `00000000
    ; f
    dw `00001100, `00010000, `00111100, `00010000, `00010000, `00010000, `00010000, `00000000
    ; g
    dw `00000000, `00111100, `01000100, `01000100, `00111100, `00000100, `00111000, `00000000
    ; h
    dw `00100000, `00100000, `00111100, `00100010, `00100010, `00100010, `00100010, `00000000
    ; i
    dw `00010000, `00000000, `00010000, `00010000, `00010000, `00010000, `00010000, `00000000
    ; j
    dw `00000100, `00000000, `00000100, `00000100, `00000100, `00000100, `00100100, `00011000
    ; k
    dw `01000000, `01000000, `01001000, `01010000, `01100000, `01010000, `01001000, `00000000
    ; l
    dw `00010000, `00010000, `00010000, `00010000, `00010000, `00010000, `00001100, `00000000
    ; m
    dw `00000000, `00000000, `11101100, `10010010, `10010010, `10010010, `10010010, `00000000
    ; n
    dw `00000000, `00000000, `00111100, `00100010, `00100010, `00100010, `00100010, `00000000
    ; o
    dw `00000000, `00000000, `00111000, `01000100, `01000100, `01000100, `00111000, `00000000
    ; p
    dw `00000000, `00000000, `00111100, `00100010, `00100010, `00111100, `00100000, `00100000
    ; q
    dw `00000000, `00000000, `00111010, `01000110, `01000110, `00111110, `00000010, `00000010
    ; r
    dw `00000000, `00000000, `01011100, `01100000, `01100000, `01100000, `01100000, `00000000
    ; s
    dw `00000000, `00000000, `00111100, `01000000, `00111000, `00000100, `01111000, `00000000
    ; t
    dw `00000000, `00010000, `00111000, `00010000, `00010000, `00010000, `00001100, `00000000
    ; u
    dw `00000000, `00000000, `01000100, `01000100, `01000100, `01000100, `00111000, `00000000
    ; v
    dw `00000000, `00000000, `01000100, `01000100, `01000100, `00101000, `00010000, `00000000
    ; w
    dw `00000000, `00000000, `10010010, `10010010, `10010010, `01010100, `01010100, `00000000
    ; x
    dw `00000000, `00000000, `01000010, `00100100, `00011000, `00100100, `01000010, `00000000
    ; y
    dw `00000000, `00000000, `01000100, `01000100, `01000100, `00111100, `00000100, `00111000
    ; z
    dw `00000000, `00000000, `01111100, `00001000, `00010000, `00100000, `01111100, `00000000

upgrade_tiles_end: