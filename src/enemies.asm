

SECTION "EnemyCode", ROM0

; ======================================================================================================
; Init Enemy Position
; Init Enemy Gene Params
; Init Enemy Status
; -> wEnemyData Block: Y-Pos(2bytes), X-Pos(2bytes), ErrorAccumulator(1byte), Genes(7bytes), Status(1bytes)
init_enemies:

; --- PREPARE REGISTERS --------------------------------------------------------------------------------

    ; Init enemies randomly in around the player
    ld de, wEnemyData   ; Load the pointer to start of enemy data, into DE    
    ld b, ENEMY_COUNT   ; Loop counter       

    .init_loop:
    push bc             ; Save loop counter                 


; --- INIT Y-POSITION-----------------------------------------------------------------------------------

    ; We want: spawnY = top-screen-edge(wPlayerY - VISUAL_CENTER_Y) + Random(0..143)
    
; --- Prepare HL register for 16 bit arithmetic ---
    ; HL is the only register we can use for 16bit arithmetic, so we need to shift stuff around

    ld hl, wPlayerY     ; Address to PlayerY position data in WRAM

                        ; e.g wPlayerY   = $C140 high byte
                        ;     wPlayerY+1 = $C141 low byte

    ld a, [hli]         ; put original hl into a and increment afterwards
    ld h, [hl]          ; PlayerY high (put incremented hl into h)
    ld l, a             ; PlayerY low (put original hl into l)
    
    ; -> Now hl = PlayerY (16-bit)
    ; -> this works because low byte is always stored first "Little Endian Rule"

    
; --- Subtract VISUAL_CENTER_Y(72) from HL(wPlayerY) ---
    ; because want to start at the top-screen-edge
    ld a, l
    sub VISUAL_CENTER_Y
    ld l, a
    ld a, h
    sbc 0                   ; -> SBC is neccessary to adjust highbyte if subtraction in lowbyte caused an underflow
                            ; "Subtract with Carry" sbc = A - 0 - CarryFlag (if we had a carry(L - 72 is negativ) 1 would be subtracted)                            
    ld h, a                 ; put result back in H


; --- Add Random value (0 - 143) ---
    call Random8            ; Stores a random number 0..255 in A
    and %1000_1111          ; Limit to 0..143 
    ld c, a                 ; Save random number in C

    ld a, l
    add c                   ; Add random to low
    ld l, a
    ld a, h
    adc 0                   ; Add carry to high (see explanation above)
    ld h, a

; --- Store final enemy Y-Pos in DE(enemy data block in WRAM)---
    ld a, l
    ld [de], a              ; Store Y Low
    inc de
    ld a, h
    ld [de], a              ; Store Y High
    inc de                  ; Increment pointer of enemy data


; --- INIT X-POSITION (Analog to Y) --------------------------------------------------------------------

    ld hl, wPlayerX
    ld a, [hli]             
    ld h, [hl]              
    ld l, a                 

    ld a, l
    sub VISUAL_CENTER_X
    ld l, a
    ld a, h
    sbc 0
    ld h, a

    call Random8
    and %10011111           ; limit to 0..159
    ld c, a

    ld a, l
    add c
    ld l, a
    ld a, h
    adc 0
    ld h, a

    ld a, l
    ld [de], a              
    inc de
    ld a, h
    ld [de], a              
    inc de
     

; --- INIT ERROR ACCUMULATOR ---------------------------------------------------------------------------

    ; Later: e.g. everytime enemy wants to go diagonal left/down it moves left instead and increments 
    ; this accumulator, as soon as a >=1 --> it moves 1 down and starts over again

    xor a

    ld [de], a  ; Init Error Accumulator    (Offset 4)
    inc de


; --- INIT ENEMY STATUS --------------------------------------------------------------------------------

    ld [de], a  ; Init Status -> 0 = Active (Offset 5) 
    inc de


; --- INIT STATE TIMER ---------------------------------------------------------------------------------    
    ld [de], a  ; Init State Timer          (Offset 6)
    inc de


; --- INIT ENEMY GENES ---------------------------------------------------------------------------------
    ; Gene 0: AI Type                       (Offset 7)
    ; For now, force Type 0 (Chaser)
    ld [de], a
    inc de

    ; Gene 1: Speed                         (Offset 8)
    call Random4 ; Random 0-15
    ld [de], a
    inc de
    
    ; Gene 2: Param A                       (Offset 9)
    call Random8
    ld [de], a
    inc de
    
    ; Gene 3: Param B                       (Offset 10)
    call Random8
    ld [de], a
    inc de
    
    ; Gene 4: Param C                       (Offset 11)
    call Random8
    ld [de], a
    inc de


; --- DECREMENT INIT LOOP ------------------------------------------------------------------------------

    ; till all enemies are initialized    

    pop bc  ; Restore loop counter           
    dec b   ; Decrement enemy counter

    jp nz, .init_loop 
    ret

; Now wEnemyData(DE) block looks like this --> Y-Pos(2bytes), X-Pos(2bytes), ErrorAccumulator(1byte), Genes(7bytes), Status(1bytes)




;
;
;
; =======================================================================================================
update_enemies:
    ld hl, wEnemyData
    ld b, ENEMY_COUNT

.loop:
    push bc ; Save Loop Counter
    push hl ; Save Enemy Pointer

    ; Check Status (Offset 5)
    push hl
    ld bc, OFF_ENEMY_STATUS
    add hl, bc
    ld a, [hl]
    pop hl
    or a
    jr nz, .next_enemy ; If Status != 0, skip

    ; Get AI Type (Offset 7)
    push hl
    ld bc, OFF_ENEMY_GENE_TYPE
    add hl, bc
    ld a, [hl]
    pop hl
    
    ; Dispatcher
    ; For now, we only have Type 0. 
    ; Later: Jump Table based on A
    cp 0
    call z, ai_chaser_update

.next_enemy:
    pop hl ; Restore Enemy Pointer
    ld bc, ENEMY_STRUCT_SIZE
    add hl, bc ; Advance to next enemy
    
    pop bc ; Restore Loop Counter
    dec b
    jp nz, .loop
    ret

; ==========================================================
; AI TYPE 0: CHASER
; Moves straight towards the player using Bresenham
; Input: HL = Pointer to Enemy Struct (Start)
; ==========================================================
ai_chaser_update:
    ; HL points to Start (Y Low)
    
    cp OFF_ENEMY_STATUS ; Check if dead
    ret z       ; If dead, skip ALL movement logic

    ; HL points to Y Low
    ; Calc dy
    ld a, [hl+] ; Y Low
    ld e, a
    ld a, [hl+] ; Y High
    ld d, a
    ; DE = Enemy Y
    
    ld a, [wPlayerY] ; Y Low
    sub e           ; subtract low from low
    ld l, a
    ld a, [wPlayerY+1]
    sbc d
    ld h, a
    ; HL = signed dy
    
    push hl ; Save signed dy on stack
    
    ; Calc abs(dy) -> BC
    bit 7, h
    jr z, .dy_pos
    ld a, l
    cpl
    inc a
    ld l, a
    ld a, h
    cpl
    adc 0
    ld h, a
.dy_pos:
    ld b, h
    ld c, l
    ; BC = abs(dy)
    
    ; Get Enemy Pointer again
    ; Stack: [Signed dy], [Ret Addr], [Enemy Ptr], [Counter]
    ; We need [Enemy Ptr] which is at SP+4
    ld hl, sp+4 
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ; HL = Enemy Pointer
    inc hl
    inc hl ; Point to X
    
    ; Calc dx
    ld a, [hl+] ; X Low
    ld e, a
    ld a, [hl+] ; X High
    ld d, a
    ; DE = Enemy X
    
    ld a, [wPlayerX]
    sub e
    ld l, a
    ld a, [wPlayerX+1]
    sbc d
    ld h, a
    ; HL = signed dx
    
    push hl ; Save signed dx on stack
    
    ; Calc abs(dx) -> DE
    bit 7, h
    jr z, .dx_pos
    ld a, l
    cpl
    inc a
    ld l, a
    ld a, h
    cpl
    adc 0
    ld h, a
    .dx_pos:
    ld d, h
    ld e, l
    ; DE = abs(dx)
    
    ; Stack: [Signed dx], [Signed dy], [Ret Addr], [Enemy Ptr], [Counter]
    ; BC = abs(dy)
    ; DE = abs(dx)
    
    ; Compare abs(dx) vs abs(dy)
    ld a, d
    cp b
    jr c, .dy_dominant
    jr nz, .dx_dominant
    ld a, e
    cp c
    jr c, .dy_dominant
    
    .dx_dominant:
    call apply_move_x
    
    ; Error += abs(dy) (low byte C)
    ; Get Error Ptr
    ; Stack: [Signed dx], [Signed dy], [Ret Addr], [Enemy Ptr]
    ; Enemy Ptr is at SP+6
    ld hl, sp+6 
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ld bc, OFF_ENEMY_ERROR
    add hl, bc
    ; HL = Error Ptr
    
    ld a, [hl]
    add c ; Add abs(dy)
    ld [hl], a
    
    ; if error >= abs(dx) (low byte E)
    cp e
    jr c, .ai_ret
    
    ; error -= abs(dx)
    sub e
    ld [hl], a
    call apply_move_y
    jr .ai_ret

    .dy_dominant:
    call apply_move_y
    
    ; Error += abs(dx) (low byte E)
    ; Get Error Ptr
    ld hl, sp+6
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ld bc, OFF_ENEMY_ERROR
    add hl, bc
    
    ld a, [hl]
    add e
    ld [hl], a
    
    ; if error >= abs(dy) (low byte C)
    cp c
    jr c, .ai_ret
    
    ; error -= abs(dy)
    sub c
    ld [hl], a
    
    ; Move X
    call apply_move_x
    jr .ai_ret ; Fix: Jump added to prevent crash

.ai_ret:
    pop hl ; Signed dx
    pop hl ; Signed dy
    ret

apply_move_x:
    ; Check signed dx (at SP+2)
    ; Stack: [Ret], [Signed dx], [Signed dy], [Ret Addr (AI)], [Enemy Ptr]
    ld hl, sp+2
    ld a, [hl+] ; Low
    ld h, [hl]  ; High
    bit 7, h
    jr nz, .move_left
    
    ; Move Right
    ; Get Enemy Ptr from stack (SP+8)
    ld hl, sp+8
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    inc hl
    inc hl ; Point to X
    
    ld a, [hl]
    add 1
    ld [hl+], a
    ld a, [hl]
    adc 0
    ld [hl], a
    ret

.move_left:
    ; Move Left
    ld hl, sp+8
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    inc hl
    inc hl ; Point to X
    
    ld a, [hl]
    sub 1
    ld [hl+], a
    ld a, [hl]
    sbc 0
    ld [hl], a
    ret

apply_move_y:
    ; Check signed dy (at SP+4)
    ; Stack: [Ret], [Signed dx], [Signed dy], [Ret Addr (AI)], [Enemy Ptr]
    ld hl, sp+4
    ld a, [hl+]
    ld h, [hl]
    bit 7, h
    jr nz, .move_up
    
    ; Move Down
    ld hl, sp+8 ; Enemy Ptr
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ; Point to Y (offset 0)
    
    ld a, [hl]
    add 1
    ld [hl+], a
    ld a, [hl]
    adc 0
    ld [hl], a
    ret

.move_up:
    ; Move Up
    ld hl, sp+8
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    
    ld a, [hl]
    sub 1
    ld [hl+], a
    ld a, [hl]
    sbc 0
    ld [hl], a
    ret


; =======================================================================================================
init_enemy_sprites:
; =======================================================================================================    
    ; Initialize the visual attributes in OAM (Shadow OAM)
    ; We do NOT set X/Y here, because those are calculated every frame in draw_enemies
    ld de, wEnemyData
    ld b, ENEMY_COUNT
    .init_enemy_sprite:
    inc hl              ; Skip OAM Byte 0 (Y)
    inc hl              ; Skip OAM Byte 1 (X)
    ld a, 0             
    ld [hli], a         ; Set Tile Index (Byte 2)
    ld [hli], a         ; Set Attributes (Byte 3)
    
; Calculate pointer to next enemy struct    
    ld a, ENEMY_STRUCT_SIZE
    add a, e            
    ld e, a             
    jr nc, .no_carry    
    inc d               
    .no_carry:
    dec b
    jr nz, .init_enemy_sprite
    ret


; -----------------------------------------------------------------
; Draw_enemies
; Converts World Coordinates (16-bit) to Screen Coordinates (8-bit)
; Also handles "Culling" (Hiding sprites that are off-screen) **Look up Wiki for more Info**
; -----------------------------------------------------------------
; =======================================================================================================
draw_enemies:
; =======================================================================================================    
    ld de, wEnemyData    ; Source: Logic Data
    ld hl, _OAMRAM + 4  ; Dest: Shadow OAM (Start at sprite #1, #0 is player)
    ld c, ENEMY_COUNT   

    .draw_loop:
    push bc             ; Save Loop Counter
    push hl             ; Save OAM Pointer

; --- Check Status in draw loop ---
    push de
    ld hl, OFF_ENEMY_STATUS
    add hl, de          ; HL = Pointer to Status
    ld a, [hl]
    pop de              ; Restore DE (Enemy Pointer)

    cp OFF_ENEMY_STATUS
    jp z, .hide_force   ; If dead, force hide immediately!

;--- Y Calculation ---

; Formula: ScreenY = (EnemyWorldY - CameraY) + HardwareOffsetScreenY = (EnemyWorldY - CameraY) + 16   
    ld a, [de]          ; Load Enemy Y Low
    ld b, a
    inc de
    ld a, [de]          ; Load Enemy Y High
    ld h, a
    inc de              ; DE points now on X Low (Byte 2)

; Subtraction: EnemyY - CameraY
    ld a, [wCameraY]    ; Cam Y Low
    ld l, a
    ld a, b
    sub l
    ld b, a             ; B = Diff Low Byte

    ld a, [wCameraY+1]  ; Cam Y High
    ld l, a
    ld a, h
    sbc l               ; A = Diff High Byte


; --- GHOSTING CHECK (Y) --- **Look up Wiki for more Info**
    ; If the enemy is truly on screen, the distance to the camera must be small (< 255).
    ; Therefore, the High Byte of the difference (A) MUST be 0.
    ; If A != 0, the enemy is screens away (or negative direction).
    or a                ; checks if A == 0
    jr nz, .hide_y      ; If A != 0, enemy is too far -> Hide

    ; Add Offset +16 (Only if High Byte == 0)
    ld a, b
    add 16              ; Add Offset
    ld b, a             ; B is now the candidate Screen Y
    

; --- BOTTOM BOUNDARY CHECK ---
    ; Screen height is 144. +16 Offset = 160. 
    ; We allow a small buffer, but if > 176, it's off the bottom.
    ld a, b
    cp 176              ; everything over 176 is outside off bottom
    jr nc, .hide_y      ; if B >= 176 -> hide


; --- X CALCULATION ---
    ; Formula: ScreenX = (EnemyWorldX - CameraX) + HardwareOffset (8)

    ld a, [de]          ; Enemy X Low
    ld h, a
    inc de              ; DE points now on X High (byte 3)
    ld a, [de]          ; Enemy X High
    
    push bc             ; Save calculated Y (in B) to stack
    
    ld b, a             ; B = Enemy X High
    ld a, [wCameraX]
    ld l, a
    ld a, h
    sub l
    ld h, a             ; H = Diff Low
    
    ld a, [wCameraX+1]
    ld l, a
    ld a, b
    sbc l               ; A = Diff High


; --- GHOSTING CHECK (Y) ---
    ; Same logic: High Byte of difference MUST be 0

    or a                ; Checks if A == 0
    jr nz, .hide_x_pop  ; If not 0 -> hide
    

; Add Offset +8 (only if High Byte == 0)
    ld a, h
    add 8               ; Offset
    ld h, a             ; H is now Screen X

    
; --- RIGHT BOUNDARY CHECK ---
    ; Screen width 160 + 8 Offset = 168 + Buffer = 176
    ld a, h
    cp 176              ; Screen Width 160 + Buffer
    jr nc, .hide_x_pop


; --- DRAW ---
    pop bc              ; Restore Y (B) from Stack
    ld c, h             ; Copy X (H) to C
    pop hl              ; Restore OAM Pointer
    
    ld a, b             ; Write Y to OAM
    ld [hli], a
    ld a, c             ; Write X to OAM
    
    ld [hli], a
    ld a, 0             ; Tile
    ld [hli], a
    ld a, 0             ; Attr
    ld [hli], a
    
    jr .advance_ptr


; --- Pointer Alignment for dead enemies
    .hide_force:
    ; DE points to Byte 0 (Y Low).
    ; but .hide expects DE to X High (Byte 3)
    inc de              
    inc de              
    inc de              
    jr .hide


    .hide_y:
    inc de              ; jump X Low -> point on X High
    jr .hide


; Stack Clean: We pushed Y (B) but jumped out. Pop it    
    .hide_x_pop:
    pop bc              ; clean up stack (Y)
    ; DE points already to X High, do nothing


; To hide a sprite, set Y=0.    
    .hide:
    pop hl              ; Restore OAM Pointer
    xor a
    ld [hli], a         ; Y=0 (Hide)
    ld [hli], a         ; X
    ld [hli], a         ; Tile
    ld [hli], a         ; Attr


; Prepare DE for next enemy
    ; DE currently points to X High (Byte 3)
    .advance_ptr:
    inc de              ; points to Error Byte (Byte 4)
    inc de              ; points to Start Params (Byte 5)


; Skip Parameters and Status    
    push hl
    ld h, d
    ld l, e
    ld bc, ENEMY_STRUCT_SIZE - 5 ; Skip remaining bytes
    add hl, bc
    ld d, h
    ld e, l
    pop hl
    
    pop bc              ; Restore Loop Counter
    dec c
    jp nz, .draw_loop
    ret



; =======================================================================================================
enemy_tile:
; =======================================================================================================    
    dw `00033000
    dw `00322300
    dw `03222230
    dw `03222230
    dw `00322300
    dw `00033000
    dw `00000000
    dw `00000000
enemy_tile_end: