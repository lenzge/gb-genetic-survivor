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
    
    ; --- Clear OAM RAM ---
    ld a, 0
    ld b, 160 ; OAM RAM size (counter)
    ld hl, _OAMRAM ; startaddress of OAM RAM
ClearOam:
    ld [hli], a ; copy 0 in each OAM byte
    dec b 
    jp nz, ClearOam ; if b not zero, repeat

    ; Draw an objects (player and enemy) in OAM RAM
    ld hl, _OAMRAM

; draw player
    ld a, PLAYER_SCREEN_Y          ; Y position
    ld [hli], a         ; write Y position
    ld a, PLAYER_SCREEN_X          ; X position
    ld [hli], a         ; write X position
    ld a, 1
    ld [hli], a         ; tile index
    ld a, 0
    ld [hli], a         ; attributes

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

    ; --- LCD on ---
    ld a, LCDCF_ON | LCDCF_BGON | LCDCF_OBJON ; constants : turn on LCD (bit 7) and background (bit 0) and object (bit 1) | bitwise OR
    ld [rLCDC], a ; LCD Control Register

    ; --- Set palettes ---
    ld a, %11100100 ; set color palette
    ld [rBGP], a ; Background Palette register
    ld a, %11100100
    ld [rOBP0], a ; Object Palette register     

    ; initialize variables
    xor a
    ld [wCurKeys], a
    ld [wNewKeys], a
    ld [wPlayerX], a
    ld [wPlayerY], a

MainLoop:
    ; Wait for start of VBlank (new frame)
.wait_vblank2:
    ld a, [rLY]
    cp 144
    jr c, .wait_vblank2

    ; Check the current keys every frame and move left or right.
    call UpdateKeys

    ; Player movement in world coordinates
CheckLeft:
    ld a, [wCurKeys] ; wCurKeys holds the current state of the buttons, 0 for pressed, 1 for unpressed
    and a, PADF_LEFT ; Mask out all but the left button
    jp z, CheckRight ; If left button is not pressed (-> 1) and operation results in zero, jump to check right button
Left:
    ; world_x -= PLAYER_SPEED
    ld a,[wPlayerX]
    sub PLAYER_SPEED
    ld [wPlayerX],a
    jp AfterMove
CheckRight:
    ld a, [wCurKeys]
    and a, PADF_RIGHT
    jp z, AfterMove
Right:
    ; world_x += PLAYER_SPEED
    ld a,[wPlayerX]
    add PLAYER_SPEED
    ld [wPlayerX],a
AfterMove:

    ; Update camera position based on player position
    ld a, [wPlayerX]
    sub PLAYER_SCREEN_X
    ld [wCameraX], a   
    ld a, [wPlayerY]
    sub PLAYER_SCREEN_Y
    ld [wCameraY], a   

    ; Write camera to scroll registers
    ld a, [wCameraX]
    ld [rSCX], a
    ld a, [wCameraY]
    ld [rSCY], a

    ; Draw player sprite in middle of the screen
    ld hl, _OAMRAM
    ld a, PLAYER_SCREEN_Y          ; Y position
    ld [hl], a         ; write Y position
    inc hl
    ld a, PLAYER_SCREEN_X          ; X position
    ld [hl], a         ; write X position

    ; update enemy positions
    ; Draw an objects (enemy) in OAM RAM
    ld hl, _OAMRAM + 4  ; Skip player sprite (4 bytes: Y, X, tile, attr)
    ld de, EnemyData
    ld c, ENEMY_COUNT
.draw_enemy:
    ; Read Y position from EnemyData
    ld a, [de]        ; Y position from enemy data
    inc de
    ; subtract camera_y → screen_y
    ld b, a
    ld a, [wCameraY]
    cpl
    inc a
    add b           ; A = world_y - camera_y
    ld [hli], a       ; write Y position to OAM
    
    ; Read X position from EnemyData
    ld a, [de]        ; X position from enemy data
    inc de
    ld b, a
    ld a, [wCameraX]
    cpl
    inc a
    add b           ; A = world_x - camera_x
    ld [hli], a       ; write X position to OAM
    
    ; Skip tile index and attributes in OAM (already set during init)
    inc hl
    inc hl
    
    ; Skip over the parameter bytes (ENEMY_PARAM_COUNT) and status byte in EnemyData
    ld a, ENEMY_PARAM_COUNT + 1  ; parameters + status byte
    add a, e          ; Add to E (low byte of DE)
    ld e, a           ; Store back in E
    jr nc, .no_carry  ; If no carry, skip
    inc d             ; If carry, increment D (high byte)
.no_carry:
    dec c
    jr nz, .draw_enemy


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

; --- Input Handling ---
UpdateKeys:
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