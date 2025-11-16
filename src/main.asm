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

entry_point:
    ; --- Wait until current frame ends ---
.wait_vblank:
    ld a, [rLY] ; Read current scanline
    cp 144 ; Compare with 144 (start of VBlank) -> sets carry if LY < 144
    jr c, .wait_vblank ; If carry is set, we are still in visible frame, so wait

    ; --- Wait for user input to generate random seed ---
    ; Keep updating seed with DIV until START is pressed
    call wait_for_start

    ; --- LCD off for safe initialization ---
    ld a, 0 
    ld [rLCDC], a

    ; --- Copy the enemy tile ---
    ld de, enemy_tile
    ld hl, $8000
    ld bc, enemy_tile_end - enemy_tile
    call memcopy

    ; --- Copy the player tile ---
    ld de, player_tile
    ld hl, $8010
    ld bc, player_tile_end - player_tile
    call memcopy

    ; --- Initialize enemies ---
    call init_enemies
    
    ; --- Clear OAM RAM ---
    ld a, 0
    ld b, 160 ; OAM RAM size (counter)
    ld hl, _OAMRAM ; startaddress of OAM RAM
clear_oam:
    ld [hli], a ; copy 0 in each OAM byte
    dec b 
    jp nz, clear_oam ; if b not zero, repeat

    ; --- Initialize OAM sprite attributes ---
    ld hl, _OAMRAM
    call init_player_sprite
    call init_enemy_sprites

    ; --- LCD on ---
    ld a, LCDCF_ON | LCDCF_BGON | LCDCF_OBJON ; constants : turn on LCD (bit 7) and background (bit 0) and object (bit 1) | bitwise OR
    ld [rLCDC], a ; LCD Control Register

    ; --- Set palettes ---
    ld a, %11100100 ; set color palette
    ld [rBGP], a ; Background Palette register
    ld a, %11100100
    ld [rOBP0], a ; Object Palette register     

    ; --- Initialize variables ---
    xor a
    ld [wCurKeys], a
    ld [wNewKeys], a
    ld [wPlayerX], a
    ld [wPlayerY], a


; === Main Loop ===
main_loop:
    ; Update game logic (doesn't touch LCD registers)
    call update_keys
    call update_player
    
    ; Wait for start of VBlank (new frame)
.wait_vblank:
    ld a, [rLY]
    cp 144
    jr c, .wait_vblank

    ; Now we're in VBlank - safe to update LCD registers and OAM
    call update_camera      ; Updates rSCX/rSCY
    
    ; Draw the player in OAM RAM
    ld hl, _OAMRAM
    call draw_player
    
    ; Draw enemies
    ld hl, _OAMRAM + 4  ; Skip player sprite (4 bytes: Y, X, tile, attr)
    call draw_enemies

    jp main_loop          ; Infinite loop


; === Functions ===

; Copy bytes from one area to another.
; @param de: Source
; @param hl: Destination
; @param bc: Length
memcopy:
    ld a, [de] ; copy tile from de to hl
    ld [hli], a ; hl is auto-incremented
    inc de
    dec bc
    ld a, b ; check if bc is zero (but in two steps because 16bit can't be checked directly)
    or a, c ; if one of its non-zero, nz flag is set
    jp nz, memcopy ; if not zero, repeat
    ret ; return to where the function is called from

; --- Wait for START button to be pressed ---
wait_for_start:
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
    jr z, wait_for_start     ; If not pressed, keep waiting
    
    ld a, $30              ; Deselect buttons
    ld [rP1], a

    ret

; --- Input Handling ---
update_keys:
  ; Poll half the controller
  ld a, P1F_GET_BTN
  call .onenibble
  ld b, a ; B7-4 = 1; B3-0 = unpressed buttons

  ; Poll the other half
  ld a, P1F_GET_DPAD
  call .onenibble
  swap a ; A7-4 = unpressed directions; A3-0 = 1
  xor a, b ; A = pressed buttons + directions
  ld b, a ; B = pressed buttons + directions

  ; And release the controller
  ld a, P1F_GET_NONE
  ldh [rP1], a

  ; Combine with previous wCurKeys to make wNewKeys
  ld a, [wCurKeys]
  xor a, b ; A = keys that changed state
  and a, b ; A = keys that changed to pressed
  ld [wNewKeys], a
  ld a, b
  ld [wCurKeys], a
  ret

.onenibble
  ldh [rP1], a ; switch the key matrix
  call .knownret ; burn 10 cycles calling a known ret
  ldh a, [rP1] ; ignore value while waiting for the key matrix to settle
  ldh a, [rP1]
  ldh a, [rP1] ; this read counts
  or a, $F0 ; A7-4 = 1; A3-0 = unpressed keys
.knownret
  ret

; === Tiles ===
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

player_tile:
    dw `00033000
    dw `00311300
    dw `03111130
    dw `03131130
    dw `03111130
    dw `03111130
    dw `00311300
    dw `00033000
player_tile_end: