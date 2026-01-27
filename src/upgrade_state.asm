SECTION "Upgrade State", ROM0

init_upgrade_state:
; ======================================================================================================

    ; --- 1. SAFE MODE & CLEANUP -----------------------------------------------------------------------

    ; Turn off LCD first to prevent visual glitches/freezes visible to player
    call stop_lcd_safe

    ; --- AUDIO STOP ---
    ; This stops the driver from ticking but keeps the song position in RAM.
    call stop_music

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
    call Random8            ; Returns Random Byte
    and 7                   ; Keep 0-7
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
    call Random8
    and 7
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
    ld a, TILE_SPACE      ; Fill with Empty/White tile
    call memfill
    ld hl, _SCRN1
    ld bc, 1024
    call memfill


    ; --- 4. LOAD TILES (UI + FONT) --------------------------------------------------------------------
    ; B) Load Font Tiles (Using Text Engine)
    call LoadFont

    ; A) Load UI Tiles (Frames, Icons)
    ld de, upgrade_tiles_start
    ld hl, $8300
    ld bc, upgrade_tiles_end - upgrade_tiles_start
    call memcopy

    ; --- PLAY OPEN SOUND ---
    ld a, SFX_UPGRADE_OPEN
    call request_sfx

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
    call draw_cursor_visuals


    ; --- 8. LCD ON ------------------------------------------------------------------------------------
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
    ; Left Label
    ld hl, _SCRN0 + (32 * 11) + 3   
    ld a, [wUpgradeOptionLeft]
    call DrawLabelString

    ; Right Label
    ld hl, _SCRN0 + (32 * 11) + 12  
    ld a, [wUpgradeOptionRight]
    call DrawLabelString
    ret


; Helper: Selects String based on ID and prints it at HL
DrawLabelString:
    add a           ; x2 (Table is words)
    ld e, a
    ld d, 0
    push hl         ; Save VRAM Dest
    ld hl, LabelTable
    add hl, de
    ld a, [hli]
    ld e, a
    ld a, [hl]
    ld d, a         ; DE = String Address
    pop hl          ; Restore VRAM Dest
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
Str_Heal: db "Health ", 0
Str_Spd:  db "AtkSpd ", 0
Str_Rng:  db "Range ", 0
Str_Wid:  db "AtkDir ", 0
Str_Dmg:  db "Damage ", 0
Str_Mov:  db "MoveSpd ", 0


update_upgrade_state:
; ======================================================================================================
    
    ; --- WAIT FOR ACTIVE DISPLAY (Scanlines 0-143) ---
    ; We wait until the previous VBlank is OVER.
    ; Without this, the CPU is so fast it runs this loop multiple times 
    ; inside a single VBlank, causing "Turbo Music".
.wait_active:
    ldh a, [rLY]
    cp 144
    jr nc, .wait_active

    ; --- WAIT FOR VBLANK START (Line 144) ---
    ; Now we wait for the new frame to complete rendering.
.wait_vblank:
    ldh a, [rLY]
    cp 144
    jr c, .wait_vblank

    
    ; --- INPUT HANDLING ---
    call update_keys
    ld a, [wNewKeys]
    ld b, a
    
    bit PADB_LEFT, b
    jr z, .check_right
    xor a
    ld [wUpgradeCursor], a
    call draw_cursor_visuals 
    ld a, SFX_UI_SWITCH
    call request_sfx
    jr .end_input

    .check_right:
    bit PADB_RIGHT, b
    jr z, .check_confirm
    ld a, 1
    ld [wUpgradeCursor], a
    call draw_cursor_visuals 
    ld a, SFX_UI_SWITCH
    call request_sfx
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
    .wait_vram:
    ldh a, [rSTAT]
    and 2
    jr nz, .wait_vram

    ; Clear old cursor positions
    ld hl, _SCRN0 + (32 * 10) + 5
    ld a, 23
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

    ld a, STATE_GAMEPLAY
    ld [wGameState], a
    
    call reload_gameplay_state

    ; --- SOUND & MUSIC RESTART ---
    ld a, SFX_UPGRADE_PICK
    call request_sfx

    ; IMPORTANT: Resume Music!
    ; This sets the wMusicActive Flag back to 1,
    ; so the Interrupt in Gameplay State continues playing.
    call resume_music

    ret


; HELPER: Check if Upgrade is Maxed
; Input: A = Upgrade ID
; Output: Carry Flag Set if Maxed (True), Clear if Available (False)
IsUpgradeMaxed:
    cp UPGRADE_ATK_SPD
    jr z, .check_spd
    cp UPGRADE_RANGE
    jr z, .check_range
    cp UPGRADE_WIDTH   
    jr z, .check_width
    cp UPGRADE_MOVESPEED
    jr z, .check_move_speed
    
    ; Heal and Damage have no hard limit
    and a           ; Clear Carry
    ret
.check_spd:
    ld hl, wWeaponCooldown
    ld a, [hl]
    cp 6            ; Limit is 5. If < 6, it is maxed.
    ret c
    and a           
    ret
.check_width:
    ld a, [wWeaponWidth]
    cp WEAPON_WIDTH_LVL7
    jr z, .is_maxed
    and a
    ret
.check_move_speed:
    ld a, [wPlayerBoostThreshold]
    cp 1            ; If 1, we are at Max Speed
    jr z, .is_maxed
    and a           
    ret
.check_range:
    ld a, [wPlayerAttackRange]
    cp WEAPON_MAX_RANGE     
    jr nc, .is_maxed        
    and a                   
    ret    
.is_maxed:
    scf             ; Set Carry Flag
    ret

; HELPER: Get Icon for Upgrade
GetUpgradeIcon:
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
    ld a, 57 
    ret
.icon_spd:
    ld a, 58 
    ret
.icon_range:
    ld a, 59 
    ret
.icon_width:
    ld a, 60 
    ret
.icon_dmg:
    ld a, 61 
    ret
.icon_mvspd:
    ld a, 62 
    ret

; LOGIC: Apply Upgrade Effect
ApplyUpgradeEffect:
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
    add 20          ; +20 HP
    ld [hl], a
    ld [wPlayerHP], a
    ret
.do_atk_spd:
    ; Changes the max cooldown statistic. 
    ; Weapon.asm reloads this into wWeaponCooldown after every shot.
    ld hl, wPlayerAttackCooldown
    ld a, [hl]
    sub 5           ; -5 Frames Cooldown
    jr c, .clamp_min 
    cp 5
    jr nc, .spd_ok
.clamp_min:
    ld a, 5
.spd_ok:
    ld [hl], a
    ret
.do_range:
    ld a, [wPlayerAttackRange]
    cp WEAPON_MAX_RANGE     
    ret nc                  
    add WEAPON_RANGE_INC    
    ld [wPlayerAttackRange], a
    ret
.do_width:
    ld a, [wWeaponWidth]
    cp WEAPON_WIDTH_LVL7
    ret z
    inc a
    ld [wWeaponWidth], a
    ret
.do_dmg:
    ld hl, wPlayerDamage
    ld a, [hl]
    add 10          ; +10 Damage
    jr nc, .dmg_ok
    ld a, 255       
.dmg_ok:
    ld [hl], a
    ret
.do_mvspd:
    ld hl, wPlayerBoostThreshold
    ld a, [hl]
    and a
    jr nz, .decrease_threshold
    ld a, 6
    ld [hl], a
    ret
.decrease_threshold:
    dec [hl]
    ret