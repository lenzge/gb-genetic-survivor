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
    ld a, 23            ; White Tile
    call memfill
    ld hl, _SCRN1
    ld bc, 1024
    call memfill


    ; --- 4. DRAW TITLE TEXT ---------------------------------------------------------------------------
    ; "CHOOSE"
    ld hl, _SCRN0 + (32 * 2) + 7
    ld a, 58 ; C
    ld [hli], a
    ld a, 62 ; H
    ld [hli], a
    ld a, 63 ; O
    ld [hli], a
    ld a, 63 ; O
    ld [hli], a
    ld a, 66 ; S
    ld [hli], a
    ld a, 60 ; E
    ld [hli], a

    ; "UPGRADE"
    ld hl, _SCRN0 + (32 * 4) + 7
    ld a, 67 ; U
    ld [hli], a
    ld a, 64 ; P
    ld [hli], a
    ld a, 61 ; G
    ld [hli], a
    ld a, 65 ; R
    ld [hli], a
    ld a, 57 ; A
    ld [hli], a
    ld a, 59 ; D
    ld [hli], a
    ld a, 60 ; E
    ld [hli], a


    ; --- 5. DRAW MENU FRAMES & ICONS ------------------------------------------------------------------
    ; --- LEFT FRAME ---
    ld hl, _SCRN0 + (32 * 7) + 4
    ld a, 49 ; Top-Left
    ld [hli], a
    ld a, 50 ; Top
    ld [hli], a
    ld a, 51 ; Top-Right
    ld [hli], a
    
    ld hl, _SCRN0 + (32 * 8) + 4
    ld a, 52 ; Left
    ld [hli], a
    
    ; ** LOAD ICON LEFT **
    push hl
    ld a, [wUpgradeOptionLeft]
    call GetUpgradeIcon     ; Returns Tile ID in A
    ld b, a
    pop hl
    ld a, b
    ld [hli], a             ; Draw Icon
    
    ld a, 53 ; Right
    ld [hli], a
    
    ld hl, _SCRN0 + (32 * 9) + 4
    ld a, 54 ; Bottom-Left
    ld [hli], a
    ld a, 55 ; Bottom
    ld [hli], a
    ld a, 56 ; Bottom-Right
    ld [hli], a

    ; --- RIGHT FRAME ---
    ld hl, _SCRN0 + (32 * 7) + 13
    ld a, 49 ; Top-Left
    ld [hli], a
    ld a, 50 ; Top
    ld [hli], a
    ld a, 51 ; Top-Right
    ld [hli], a
    
    ld hl, _SCRN0 + (32 * 8) + 13
    ld a, 52 ; Left
    ld [hli], a
    
    ; ** LOAD ICON RIGHT **
    push hl
    ld a, [wUpgradeOptionRight]
    call GetUpgradeIcon     ; Returns Tile ID in A
    ld b, a
    pop hl
    ld a, b
    ld [hli], a             ; Draw Icon
    
    ld a, 53 ; Right
    ld [hli], a
    
    ld hl, _SCRN0 + (32 * 9) + 13
    ld a, 54 ; Bottom-Left
    ld [hli], a
    ld a, 55 ; Bottom
    ld [hli], a
    ld a, 56 ; Bottom-Right
    ld [hli], a


    ; --- 6. LCD ON ------------------------------------------------------------------------------------
    call draw_cursor_visuals

    ld a, LCDCF_ON | LCDCF_BG8000 | LCDCF_OBJON | LCDCF_BGON
    ld [rLCDC], a
    xor a
    ld [rSCX], a
    ld [rSCY], a
    ret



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
    ;cp UPGRADE_SPREAD
    ;jr z, .check_spread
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

;.check_spread:
;    ld a, [wWeaponSpread]
;    cp WEAPON_SPREAD_180
;    jr z, .is_maxed
;    and a
;    ret

.check_width:
    ld a, [wWeaponWidth]
    cp WEAPON_WIDTH_LVL3    ; Check against new Max (3)
    jr z, .is_maxed         ; If 3, it is maxed
    and a                   ; Clear Carry (Not Maxed)
    ret

.check_move_speed:
    ld a, [wPlayerBoostThreshold]
    cp 1            ; If Threshold is 1, we are at Max Speed (2px permanently)
    jr z, .is_maxed
    and a           ; Clear Carry (Available)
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
    ;cp UPGRADE_SPREAD
    ;jr z, .icon_spread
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
;.icon_spread:
;    ld a, 71 ; Unique 3-Way Arrow
;    ret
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
    ;cp UPGRADE_SPREAD
    ;jr z, .do_spread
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
    ld hl, wPlayerAttackRange
    ld a, [hl]
    add 10
    cp 100
    jr c, .range_ok
    ld a, 100
.range_ok:
    ld [hl], a
    ret

;.do_spread:
;    ld a, [wWeaponSpread]
;    cp WEAPON_SPREAD_180
;    ret z
;    inc a
;    ld [wWeaponSpread], a
;    ret

.do_width:
    ld a, [wWeaponWidth]
    cp WEAPON_WIDTH_LVL3
    ret z                   ; Safety: If already 3, do nothing
    
    inc a                   ; Simply increment the level (0 -> 1 -> 2 -> 3)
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



; DATA: Upgrade Tiles (Arrow, Frames, Font, NEW UNIQUE ICONS)
; All Using Color 3 (Black) for high visibility
upgrade_tiles_start:
; ======================================================================================================
    ; ID 48 - Arrow Cursor (Points UP)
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

    ; --- TEXT TILES (Menu Font) ---

    ; ID 57 - A
    dw `00333300
    dw `03300330
    dw `03300330
    dw `03333330
    dw `03300330
    dw `03300330
    dw `00000000
    dw `00000000

    ; ID 58 - C
    dw `00333300
    dw `03300000
    dw `03300000
    dw `03300000
    dw `03300000
    dw `00333300
    dw `00000000
    dw `00000000

    ; ID 59 - D
    dw `03333000
    dw `03300300
    dw `03300300
    dw `03300300
    dw `03300300
    dw `03333000
    dw `00000000
    dw `00000000

    ; ID 60 - E
    dw `03333330
    dw `03300000
    dw `03333000
    dw `03300000
    dw `03300000
    dw `03333330
    dw `00000000
    dw `00000000

    ; ID 61 - G
    dw `00333300
    dw `03300000
    dw `03300000
    dw `03303330
    dw `03300330
    dw `00333300
    dw `00000000
    dw `00000000

    ; ID 62 - H
    dw `03300330
    dw `03300330
    dw `03333330
    dw `03300330
    dw `03300330
    dw `03300330
    dw `00000000
    dw `00000000

    ; ID 63 - O
    dw `00333300
    dw `03300330
    dw `03300330
    dw `03300330
    dw `03300330
    dw `00333300
    dw `00000000
    dw `00000000

    ; ID 64 - P
    dw `03333000
    dw `03300300
    dw `03300300
    dw `03333000
    dw `03300000
    dw `03300000
    dw `00000000
    dw `00000000

    ; ID 65 - R
    dw `03333000
    dw `03300300
    dw `03300300
    dw `03333000
    dw `03303000
    dw `03300300
    dw `00000000
    dw `00000000

    ; ID 66 - S
    dw `00333330
    dw `03300000
    dw `00333300
    dw `00000330
    dw `00000330
    dw `03333300
    dw `00000000
    dw `00000000

    ; ID 67 - U
    dw `03300330
    dw `03300330
    dw `03300330
    dw `03300330
    dw `03300330
    dw `00333300
    dw `00000000
    dw `00000000

    ; --- Upgrade Icons (IDs 68-74) ---
    ; Using Color 3 (Black)

    ; ID 68 - HEAL (Heart)
    dw `00000000
    dw `01100110
    dw `11111111
    dw `11111111
    dw `01111110
    dw `00111100
    dw `00011000
    dw `00000000

    ; ID 69 - SPEED (Lightning)
    dw `00001100
    dw `00011000
    dw `00110000
    dw `01111100
    dw `00001100
    dw `00011000
    dw `00110000
    dw `00100000

    ; ID 70 - RANGE (Bow/Target)
    dw `00000000
    dw `01111110
    dw `10000001
    dw `00000000
    dw `00111100
    dw `01000010
    dw `00000000
    dw `00011000

    ; ID 71 - SPREAD (3-Way)
    ;dw `00001000
    ;dw `00101010
    ;dw `01001001
    ;dw `00001000
    ;dw `00001000
    ;dw `01001001
    ;dw `00101010
    ;dw `00001000

    ; ID 72 - WIDTH (Wide Bar)
    dw `00000000
    dw `00000000
    dw `00100100
    dw `01000010
    dw `11111111
    dw `01000010
    dw `00100100
    dw `00000000

    ; ID 73 - DAMAGE (Sword)
    dw `01000010
    dw `11100010
    dw `01000110
    dw `00000110
    dw `00000110
    dw `00000110
    dw `00001111
    dw `00000110

    ; ID 74 - MOVESPEED (Boot)
    dw `01010000
    dw `00101000
    dw `00010100
    dw `00001010
    dw `00010100
    dw `00101000
    dw `01010000
    dw `00000000

upgrade_tiles_end: