SECTION "WeaponCode", ROM0

; ----------------------------------------------------------------
; Initialize Weapon
; ----------------------------------------------------------------
init_weapon:
    xor a
    ld [wWeaponCooldown], a
    ld [wWeaponActive], a
    ld [wWeaponStep], a      
    ld [wWeaponTimer], a
    
    ld a, WEAPON_LVL_90                 
    ld [wWeaponRange], a    

    ; Weapon Width (Thickness)
    ; 0 = Level 1 (1 Center)
    ; 1 = Level 2 (1 Center + 1 Left + 1 Right)
    ; 2 = Level 3 (1 Center + 2 Left + 2 Right)
    ld a, WEAPON_WIDTH_1    ; Width of weapon bar
    ld [wWeaponWidth], a
    ret


; ----------------------------------------------------------------
; Update Weapon
; ----------------------------------------------------------------
update_weapon:
    ld a, [wWeaponActive]
    and a
    jr nz, .update_wave_logic

    ld a, [wWeaponCooldown]
    or a
    jr z, .start_attack
    dec a
    ld [wWeaponCooldown], a
    ret

    .start_attack:
    ld a, 1
    ld [wWeaponActive], a
    
    call GetNearestEnemyDir  
    ld [wWeaponBaseDir], a   
    
    ld a, 8
    ld [wWeaponStep], a      
    ret


.update_wave_logic:
    ld a, [wWeaponTimer]
    and a
    jr z, .move_step        

    dec a                   
    ld [wWeaponTimer], a
    ret                     

    .move_step:
    ld a, WEAPON_WAVE_DELAY
    ld [wWeaponTimer], a

    ld a, [wWeaponStep]
    add WEAPON_WAVE_SPEED    
    ld [wWeaponStep], a
    
    cp WEAPON_WAVE_MAX_DIST 
    jr nc, .end_attack       
    
    ret

    .end_attack:
    xor a
    ld [wWeaponActive], a
    ld a, WEAPON_REPEAT_DELAY 
    ld [wWeaponCooldown], a
    ret


; ----------------------------------------------------------------
; Draw Weapon (THE WAVE)
; ----------------------------------------------------------------
draw_weapon:
    ld a, [wWeaponActive]
    and a
    ret z

    ld a, [wWeaponBaseDir]
    ld b, a                  
    
    ld a, [wWeaponRange]     
    ld c, a                  
    
    ; Start OAM writing at Sprite #20
    ld hl, _OAMRAM + (20 * 4) 

    ; --- WAVE 1 ---
    ld a, b                  
    call draw_single_wave
    
    ; --- WAVE 2 ---
    ld a, c
    cp WEAPON_LVL_180        
    jr c, .done
    
    ld a, b
    add 4                    
    and 7                    
    call draw_single_wave

    ; --- WAVE 3 & 4 ---
    ld a, c
    cp WEAPON_LVL_360        
    jr c, .done
    
    ld a, b
    add 2                    
    and 7
    call draw_single_wave
    
    ld a, b
    add 6                    
    and 7
    call draw_single_wave

    .done:
    ret


; ----------------------------------------------------------------
; Helper: Draw Single Wave Sprite (And its width-extensions)
; Input: A = Direction (0-7), HL = OAM Pointer
; Returns: HL updated to next free OAM slot
; ----------------------------------------------------------------
draw_single_wave:
    ld [wTemp], a       ; Save Direction globally
    push bc             ; Save Context (Caller BC)
    push hl             ; Save OAM Pointer
    
    ; 2. Calculate Center
    ld e, a
    ld d, 0
    ld hl, WaveDirTable
    add hl, de
    add hl, de
    ld a, [hli] ; Y Fac
    ld d, a
    ld a, [hl]  ; X Fac
    ld e, a
    
    ; Scale Dist
    ld a, [wWeaponStep]
    ld c, a
    ld a, [wTemp]
    bit 0, a
    jr z, .math_real
    ; Diagonal Correction (D * 0.75)
    ld a, c
    srl a
    srl a
    ld l, a
    ld a, c
    sub l
    ld c, a
    
    .math_real:
    ; Calc Y
    ld a, d
    call ApplyFactorToDist 
    add PLAYER_RENDER_Y
    ld b, a ; Center Y
    
    ; Calc X
    ld a, e
    call ApplyFactorToDist 
    add PLAYER_RENDER_X
    ld c, a ; Center X
    
    ; Get Tile/Attr
    ld a, [wTemp]
    ld e, a
    ld d, 0
    ld hl, WaveStyleTable
    add hl, de
    add hl, de
    ld a, [hli] ; Tile
    ld d, a
    ld a, [hl]  ; Attr
    ld e, a
    
    ; 3. Draw Center
    pop hl      ; Restore OAM Pointer
    call WriteSpriteToOAM
    ; HL is now updated (Next Sprite)

    ; 4. Draw Wings (Width)
    ld a, [wWeaponWidth]
    and a
    jp z, .done_drawing ; If width 0, done
    
    ; --- PREPARE STACK FOR LOOP ---
    push de ; [SP+6] Global Tile/Attr
    push bc ; [SP+4] Global Center Y/X
    push hl ; [SP+2] Global OAM Pointer (Updated)
    
    ; Calc Perp Vector
    ld a, [wTemp] 
    ld e, a
    ld d, 0
    ld hl, WavePerpTable
    add hl, de
    add hl, de
    ld a, [hli]
    ld b, a ; B = Perp Y
    ld a, [hl]
    ld c, a ; C = Perp X
    
    push bc ; [SP+0] Global Perp Y/X
    
    ld a, [wWeaponWidth]
    ld d, a ; D = Loop Counter
    
    .width_loop:
        ; Offset = D * 4
        ld a, d
        add a
        add a
        ld e, a ; E = Offset
        
        ; Save Loop state and Perp
        push de 
        push bc
        
        ; --- WING 1 (Positive) ---
        ; Y = CenterY + (PerpY * Offset)
        ld hl, sp+1 ; Iteration Perp Y
        ld a, [hl]  
        call ApplyFactorE
        ld b, a     ; Offset Y part
        
        ld hl, sp+9 ; Global Center Y
        ld a, [hl]
        add b
        ld b, a     ; Final Y
        
        ; X = CenterX + (PerpX * Offset)
        ld hl, sp+0 ; Iteration Perp X
        ld a, [hl]  
        call ApplyFactorE
        ld c, a     ; Offset X part
        
        ld hl, sp+8 ; Global Center X
        ld a, [hl]
        add c
        ld c, a     ; Final X
        
        ; Write OAM
        call WriteWingSprite_Helper

        ; --- WING 2 (Negative) ---
        
        ; FIX: Restore E (Offset) from Stack before calculating Wing 2!
        ; Stack layout here: [BC (Perp)] [DE (Offset/Loop)]
        ; SP points to C. SP+1=B. SP+2=E. SP+3=D.
        ld hl, sp+2
        ld a, [hl]
        ld e, a      ; E ist jetzt wieder korrekt (z.B. 4, 8, ...)

        ; Y = CenterY - (PerpY * Offset)
        ld hl, sp+1
        ld a, [hl]  ; Perp Y
        cpl
        inc a       ; Negate
        call ApplyFactorE
        ld b, a
        
        ld hl, sp+9 ; Center Y
        ld a, [hl]
        add b
        ld b, a     ; Final Y

        ; X = CenterX - (PerpX * Offset)
        ld hl, sp+0 ; Perp X
        ld a, [hl]  ; <--- FIX: Correctly load X-Perp from stack
        cpl
        inc a       ; Negate
        call ApplyFactorE
        ld c, a
        
        ld hl, sp+8 ; Center X
        ld a, [hl]
        add c
        ld c, a     ; Final X
        
        ; Write OAM
        call WriteWingSprite_Helper
        
        ; Restore Loop Vars
        pop bc
        pop de
        
        dec d
        jp nz, .width_loop

    ; Cleanup Stack (4 Pushes)
    pop bc ; Perp
    pop hl ; OAM
    pop bc ; Center
    pop de ; Tile
    
    .done_drawing:
    pop bc ; Original Context
    ret


; ----------------------------------------------------------------
; HELPER FUNCTIONS (GLOBAL)
; ----------------------------------------------------------------

; NOTE: Changed to global label (no leading dot) to avoid linker errors
WriteWingSprite_Helper:
    ; Input: B=Y, C=X
    ; Helper uses Stack to find Global OAM and Global Tile
    
    push hl ; Save HL temp (2 bytes)
    
    ; 1. Get OAM Ptr (from Global OAM at SP+10)
    ld hl, sp+10
    ld a, [hli]
    ld h, [hl]
    ld l, a     ; HL = OAM Ptr
    
    ; Check Overflow
    ld a, l
    cp 160
    jr nc, .skip_write
    
    ; Write Y, X
    ld a, b
    ld [hli], a
    ld a, c
    ld [hli], a
    
    ; 2. Get Tile/Attr (from Global Tile at SP+14)
    push hl     ; Save updated OAM for a second
    ld hl, sp+16 ; 14 + 2(pushed OAM inside here) = 16
    ld a, [hli] ; Attr (E) - Stack is Little Endian [SP]=E, [SP+1]=D
    ld e, a     
    ld a, [hl]  ; Tile (D)
    ld d, a
    pop hl      ; Restore OAM
    
    ld a, d
    ld [hli], a
    ld a, e
    ld [hli], a
    
    .skip_write:
    ; Save updated OAM ptr back to stack (at SP+10)
    ld d, h
    ld e, l
    ld hl, sp+10
    ld a, e
    ld [hli], a
    ld [hl], d
    
    pop hl ; Restore temp
    ret


ApplyFactorToDist:
    and a
    jr z, .ret_zero
    bit 7, a
    jr nz, .ret_neg
    ld a, c
    ret
    .ret_neg:
    ld a, c
    cpl
    inc a
    ret
    .ret_zero:
    xor a
    ret

ApplyFactorE:
    and a
    jr z, .ret_zero
    bit 7, a
    jr nz, .ret_neg_e
    ld a, e
    ret
    .ret_neg_e:
    ld a, e
    cpl
    inc a
    ret
    .ret_zero:
    xor a
    ret


WriteSpriteToOAM:
    ld a, l
    cp 160
    ret nc      

    ld a, b
    ld [hli], a ; Y
    ld a, c
    ld [hli], a ; X
    ld a, d
    ld [hli], a ; Tile
    ld a, e
    ld [hli], a ; Attr
    ret

; ----------------------------------------------------------------
; LOOKUP TABLES
; ----------------------------------------------------------------

WaveDirTable:
    db  0,  1   ; 0 Right
    db -1,  1   ; 1 RightUp
    db -1,  0   ; 2 Up
    db -1, -1   ; 3 LeftUp
    db  0, -1   ; 4 Left
    db  1, -1   ; 5 LeftDown
    db  1,  0   ; 6 Down
    db  1,  1   ; 7 RightDown

WavePerpTable:
    db -1,  0   ; 0 Right -> Up
    db -1, -1   ; 1 RightUp -> TopLeft
    db  0, -1   ; 2 Up -> Left
    db  1, -1   ; 3 LeftUp -> BotLeft
    db  1,  0   ; 4 Left -> Down
    db  1,  1   ; 5 LeftDown -> BotRight
    db  0,  1   ; 6 Down -> Right
    db -1,  1   ; 7 RightDown -> TopRight

WaveStyleTable:
    db  7,              0                        ; 0
    db  9,              0                        ; 1
    db  8,              0                        ; 2
    db  9,              OAMF_XFLIP               ; 3
    db  7,              0                        ; 4
    db  9,              0                        ; 5
    db  8,              0                        ; 6
    db  9,              OAMF_XFLIP               ; 7


; ================================================================
; VISUAL COLLISION CHECK
; ================================================================

DEF HIT_DIST EQU 8   

check_visual_collision:
    ld a, [wWeaponActive]
    and a
    ret z

    ld b, ENEMY_COUNT
    ld hl, wEnemyData
    ld de, _OAMRAM + 4 

    .enemy_loop:
    push bc             

    push hl
    ld bc, OFF_ENEMY_STATUS
    add hl, bc
    ld a, [hl]
    pop hl
    
    cp ENEMY_STATUS_DEAD
    jp z, .next_enemy   

    ld a, [de]          
    and a
    jp z, .next_enemy   
    ld b, a             
    
    inc de
    ld a, [de]          
    ld c, a             
    dec de              

    push hl             
    push de             

    call scan_for_weapon_hit
    ld b, a

    pop de              
    pop hl              

    ld a, b             
    and a
    jr z, .next_enemy   

    push hl
    ld bc, OFF_ENEMY_STATUS
    add hl, bc
    ld a, ENEMY_STATUS_DEAD
    ld [hl], a
    pop hl

    xor a
    ld [de], a          

    .next_enemy:
    ld bc, ENEMY_STRUCT_SIZE
    add hl, bc          
    
    inc de
    inc de
    inc de
    inc de              
    
    pop bc              
    dec b
    jp nz, .enemy_loop
    ret


scan_for_weapon_hit:
    ld hl, _OAMRAM + (20 * 4) 
    ld e, 20                  

    .search_loop:
    inc hl
    inc hl              
    ld a, [hl]
    dec hl
    dec hl              

    cp 7 
    jr z, .check_dist
    cp 8 
    jr z, .check_dist
    cp 9 
    jr z, .check_dist
    
    jr .next_candidate

    .check_dist:
    ld a, [hli]       
    sub b             
    bit 7, a
    jr z, .pos_y
    cpl
    inc a
    .pos_y:
    cp HIT_DIST
    jr nc, .miss_candidate_x

    ld a, [hl]        
    sub c             
    bit 7, a
    jr z, .pos_x
    cpl
    inc a
    .pos_x:
    cp HIT_DIST
    jr nc, .miss_candidate_x

    ld a, 1
    ret

    .miss_candidate_x:
    dec hl            

    .next_candidate:
    dec hl
    dec hl
    dec hl
    dec hl
    dec e
    jr nz, .search_loop
    
    xor a
    ret


; ==============================================================================
; AUTO-AIM LOGIC
; ==============================================================================
GetNearestEnemyDir:
    ld a, [wPlayerDir]
    ld [wTemp], a       
    
    ld a, 255           
    ld b, a             

    ld hl, wEnemyData
    ld c, ENEMY_COUNT   

.loop:
    push bc             
    push hl             

    ld de, OFF_ENEMY_STATUS
    add hl, de
    ld a, [hl]
    cp ENEMY_STATUS_DEAD
    jp z, .next_enemy   

    pop hl              
    push hl             

    ld a, [hli]         
    ld e, a
    ld a, [hli]         
    ld d, a
    
    ld a, [wPlayerY]
    sub e
    ld e, a             
    ld a, [wPlayerY+1]  
    sbc d               

    ld d, a             
    
    bit 7, d            
    jr z, .dy_pos
    ld a, e
    cpl
    inc a
    ld e, a             
    .dy_pos:

    ld a, [hli]
    ld l, [hl]          
    ld h, a             
    
    ld a, [wPlayerX]
    sub h
    ld l, a             
    ld a, [wPlayerX+1]  
    sbc 0               
    
    bit 7, a            
    jr z, .dx_pos
    ld a, l
    cpl
    inc a
    ld l, a             
    .dx_pos:

    ld a, e             
    add l               
    jr c, .next_enemy   

    cp b                
    jr nc, .next_enemy  

    ld b, a             
    
    pop hl 
    push hl
    call CalcAngleToEnemy
    ld [wTemp], a       

    .next_enemy:
    pop hl              
    ld de, ENEMY_STRUCT_SIZE
    add hl, de          
    
    pop bc              
    dec c
    jp nz, .loop

    ld a, [wTemp]
    ret


CalcAngleToEnemy:
    ld a, [hli]         
    ld e, a
    inc hl              
    ld a, [wPlayerY]    
    ld c, a             
    ld a, e             
    sub c               
    ld e, a             
    
    ld a, [hli]         
    ld c, a
    ld a, [wPlayerX]
    ld d, a
    ld a, c
    sub d               
    ld c, a             
    
    ld a, e
    bit 7, a
    jr z, .abs_y_done
    cpl
    inc a
    .abs_y_done:
    ld d, a             
    
    ld a, c
    bit 7, a
    jr z, .abs_x_done
    cpl
    inc a
    .abs_x_done:
    ld h, a             

    ld a, h
    add a               
    cp d
    jr c, .vertical     

    ld a, d
    add a               
    cp h
    jr c, .horizontal   

    jr .diagonal

.vertical:
    bit 7, e            
    jr nz, .up          
    ld a, DIR_DOWN
    ret
    .up:
    ld a, DIR_UP
    ret

.horizontal:
    bit 7, c            
    jr nz, .left        
    ld a, DIR_RIGHT
    ret
    .left:
    ld a, DIR_LEFT
    ret

.diagonal:
    bit 7, e            
    jr nz, .diag_north
    
    bit 7, c            
    jr nz, .dl
    ld a, DIR_RIGHT_DOWN
    ret
    .dl:
    ld a, DIR_LEFT_DOWN
    ret

    .diag_north:
    bit 7, c            
    jr nz, .ul
    ld a, DIR_RIGHT_UP
    ret
    .ul:
    ld a, DIR_LEFT_UP
    ret


weapon_tiles_start:
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000
    dw `00010000

    dw `00000000
    dw `00000000
    dw `00000000
    dw `11111111 
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000

    dw `00000000
    dw `01000000
    dw `00100000
    dw `00010000
    dw `00001000
    dw `00000100
    dw `00000010
    dw `00000000
    
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
    dw `00000000
weapon_tiles_end: