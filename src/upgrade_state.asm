SECTION "Upgrade State", ROM0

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
    ; A) Load UI Tiles (Frames, Icons)
    ld de, upgrade_tiles_start
    ld hl, $8300
    ld bc, upgrade_tiles_end - upgrade_tiles_start
    call memcopy

    ; B) Load Font Tiles (Using Text Engine)
    call LoadFont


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

    ; --- PALETTE SETZEN ---
    ld a, %11100100  
    ld [rBGP], a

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
    
    ; Call Text Engine
    call PrintString
    ret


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
; UPDATE: IDs shifted down because padding was removed.
; Frame ends at 56. Icons start at 57.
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
    ld a, 57 ; Was 68
    ret
.icon_spd:
    ld a, 58 ; Was 69
    ret
.icon_range:
    ld a, 59 ; Was 70
    ret
.icon_width:
    ld a, 60 ; Was 71
    ret
.icon_dmg:
    ld a, 61 ; Was 72
    ret
.icon_mvspd:
    ld a, 62 ; Was 73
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




upgrade_tiles_start:
; ======================================================================================================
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


    ; --- UPGRADE ICONS (IDs 57-62) ---
    ; Using Color 3 (Black)
    
    ; ID 57 - HEAL
    dw `00000000
    dw `01100110
    dw `11111111
    dw `11111111
    dw `01111110
    dw `00111100
    dw `00011000
    dw `00000000

    ; ID 58 - SPEED
    dw `00001100
    dw `00011000
    dw `00110000
    dw `01111100
    dw `00001100
    dw `00011000
    dw `00110000
    dw `00100000

    ; ID 59 - RANGE
    dw `00000000
    dw `01111110
    dw `10000001
    dw `00000000
    dw `00111100
    dw `01000010
    dw `00000000
    dw `00011000

    ; ID 60 - WIDTH
    dw `00000000
    dw `00000000
    dw `00100100
    dw `01000010
    dw `11111111
    dw `01000010
    dw `00100100
    dw `00000000

    ; ID 61 - DAMAGE
    dw `01000010
    dw `11100010
    dw `01000110
    dw `00000110
    dw `00000110
    dw `00000110
    dw `00001111
    dw `00000110

    ; ID 62 - MOVESPEED
    dw `01010000
    dw `00101000
    dw `00010100
    dw `00001010
    dw `00010100
    dw `00101000
    dw `01010000
    dw `00000000
upgrade_tiles_end: