INCLUDE "hardware.inc"
INCLUDE "constants.inc"
INCLUDE "memory.asm"
INCLUDE "utils.asm"
INCLUDE "enemies.asm"

SECTION "Header", ROM0[$0100]

    jp EntryPoint
    ds $150 - @, 0 ; Make room for the header


SECTION "Main", ROM0[$0150]

EntryPoint:
    ; --- Wait until current frame ends ---
.wait_vblank:
    ld a, [rLY] ; Read current scanline
    cp 144 ; Compare with 144 (start of VBlank) -> sets carry if LY < 144
    jr c, .wait_vblank ; If carry is set, we are still in visible frame, so wait

    ; --- Wait for user input to generate random seed ---
    ; Keep updating seed with DIV until START is pressed
.wait_for_start:
    ld a, [rDIV]
    ld [wRandomSeed], a    ; Keep updating seed while waiting
    
    ; Check for START button
    ld a, $10              ; Select D-pad buttons
    ld [rP1], a
    ld a, [rP1]            ; Read twice for stable value
    ld a, [rP1]
    cpl                    ; Complement (pressed bits are now 1)
    and $0F                ; Mask lower 4 bits
    ld b, a                ; Save D-pad state
    
    ld a, $20              ; Select button inputs
    ld [rP1], a
    ld a, [rP1]            ; Read twice
    ld a, [rP1]
    cpl
    and $0F
    or b                   ; Combine with D-pad
    and $08                ; Check START button (bit 3)
    jr z, .wait_for_start  ; If not pressed, keep waiting
    
    ld a, $30              ; Deselect buttons
    ld [rP1], a

    ; --- LCD off for safe initialization ---
    ld a, 0 
    ld [rLCDC], a

    ; --- Copy the enemy tile ---
    ld de, Enemy
    ld hl, $8000
    ld bc, EnemyEnd - Enemy
    call Memcopy

    ; --- Copy the player tile ---
    ld de, Player
    ld hl, $8010
    ld bc, PlayerEnd - Player
    call Memcopy

    ; --- Initialize enemies ---
    call initEnemies

    ; --- Initialize player ---
    ld hl, PlayerData
    ld a, 72 + 16
    ld [hl], a         ; Y position
    inc hl
    ld a, 80 + 8
    ld [hl], a         ; X position
    inc hl
    ld a, 0
    ld [hl], a         ; statusbyte
    
    ; --- Clear OAM RAM ---
    ld a, 0
    ld b, 160 ; OAM RAM size (counter)
    ld hl, _OAMRAM ; startaddress of OAM RAM
ClearOam:
    ld [hli], a ; copy 0 in each OAM byte
    dec b 
    jp nz, ClearOam ; if b not zero, repeat

    ; Draw an object (enemy) in OAM RAM
    ld hl, _OAMRAM
    ld de, EnemyData
    ld b, ENEMY_COUNT
.draw_enemy:
    ld a, [de]        ; Y position (byte 0)
    ld [hli], a       ; write Y position
    inc de
    ld a, [de]        ; X position (byte 1)
    ld [hli], a       ; write X position
    inc de
    ld a, 0
    ld [hli], a       ; tile index
    ld [hli], a       ; attributes
    ; Skip over the parameter bytes (ENEMY_PARAM_COUNT) and status byte
    ld a, ENEMY_PARAM_COUNT + 1  ; parameters + status byte
    add a, e          ; Add to E (low byte of DE)
    ld e, a           ; Store back in E
    jr nc, .no_carry  ; If no carry, skip
    inc d             ; If carry, increment D (high byte)
.no_carry:
    dec b
    jr nz, .draw_enemy

    ; draw player
    ld de, PlayerData
    ld a, [de]          ; Y position
    ld [hli], a         ; write Y position
    inc de
    ld a, [de]          ; X position
    ld [hli], a         ; write X position
    ld a, 1
    ld [hli], a         ; tile index
    ld a, 0
    ld [hli], a         ; attributes

    ; --- LCD on ---
    ld a, LCDCF_ON | LCDCF_BGON | LCDCF_OBJON ; constants : turn on LCD (bit 7) and background (bit 0) and object (bit 1) | bitwise OR
    ld [rLCDC], a ; LCD Control Register

    ; --- Set palettes ---
    ld a, %11100100 ; set color palette
    ld [rBGP], a ; Background Palette register
    ld a, %11100100
    ld [rOBP0], a ; Object Palette register     

MainLoop:
    ; Wait for start of VBlank (new frame)
.wait_vblank2:
    ld a, [rLY]
    cp 144
    jr c, .wait_vblank2

    call UpdateEnemies   ; Enemy logic
    jp MainLoop          ; Infinite loop


; === Functions ===

; Copy bytes from one area to another.
; @param de: Source
; @param hl: Destination
; @param bc: Length
Memcopy:
    ld a, [de] ; copy tile from de to hl
    ld [hli], a ; hl is auto-incremented
    inc de
    dec bc
    ld a, b ; check if bc is zero (but in two steps because 16bit can't be checked directly)
    or a, c ; if one of its non-zero, nz flag is set
    jp nz, Memcopy ; if not zero, repeat
    ret ; return to where the function is called from

; === Tiles ===
Enemy:
    dw `00033000
    dw `00322300
    dw `03222230
    dw `03222230
    dw `00322300
    dw `00033000
    dw `00000000
    dw `00000000
EnemyEnd:

Player:
    dw `00033000
    dw `00311300
    dw `03111130
    dw `03131130
    dw `03111130
    dw `03111130
    dw `00311300
    dw `00033000
PlayerEnd: