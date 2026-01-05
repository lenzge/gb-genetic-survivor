SECTION "EnemyCode", ROM0

; ======================================================================================================
; MACROS for Movement Optimization
; ======================================================================================================

MACRO APPLY_MOVE_X
    ; Input: Stack has [Signed DX] at SP+0
    ;        Stack has [Enemy Ptr] at SP+6
    
    ; Check Signed DX (SP+0)
    ld hl, sp+0
    ld a, [hli]     ; Low
    ld b, [hl]      ; High
    or b            ; Check if 0
    jr z, .done_move_x\@

    ; Load Enemy Pointer (SP+6)
    ld hl, sp+6
    ld a, [hli]
    ld h, [hl]
    ld l, a         ; HL = Enemy Y
    
    inc hl
    inc hl          ; HL = Enemy X
    
    bit 7, b        ; Check Sign of DX High Byte
    jr nz, .move_left\@
    
    .move_right\@:
        inc [hl]    ; X Low ++
        jr nz, .update_last_move_right\@
        inc hl
        inc [hl]    ; X High ++
        dec hl      ; Back to Low
    .update_last_move_right\@:
        ; Update Last Move (Offset 5)
        ; Current HL is Offset 2 (X Low)
        inc hl
        inc hl
        inc hl      ; HL = Offset 5 (Last Move)
        ld [hl], DIR_RIGHT
        jr .done_move_x\@

    .move_left\@:
        ld a, [hl]
        sub 1
        ld [hli], a
        ld a, [hl]
        sbc 0
        ld [hl], a  ; X High
        
        ; Update Last Move (Offset 5)
        ; Current HL is Offset 3 (X High)
        inc hl
        inc hl      ; HL = Offset 5
        ld [hl], DIR_LEFT

    .done_move_x\@:
ENDM

MACRO APPLY_MOVE_Y
    ; Input: Stack has [Signed DY] at SP+2
    ;        Stack has [Enemy Ptr] at SP+6

    ; Check Signed DY (SP+2)
    ld hl, sp+2
    ld a, [hli]     ; Low
    ld d, [hl]      ; High (Use D instead of B to preserve BC)
    or d
    jr z, .done_move_y\@

    ; Load Enemy Pointer (SP+6)
    ld hl, sp+6
    ld a, [hli]
    ld h, [hl]
    ld l, a         ; HL = Enemy Y
    
    bit 7, d        ; Check Sign of DY High Byte (D)
    jr nz, .move_up\@
    
    .move_down\@:
        inc [hl]    ; Y Low ++
        jr nz, .update_last_move_down\@
        inc hl
        inc [hl]    ; Y High ++
        dec hl      ; Back to Low
    .update_last_move_down\@:
        ; Update Last Move (Offset 5)
        ; Current HL is Offset 0 (Y Low)
        ; Use inc hl instead of add hl, bc to preserve BC
        inc hl
        inc hl
        inc hl
        inc hl
        inc hl      ; HL = Offset 5
        ld [hl], DIR_DOWN
        jr .done_move_y\@

    .move_up\@:
        ld a, [hl]
        sub 1
        ld [hli], a
        ld a, [hl]
        sbc 0
        ld [hl], a
        
        ; Update Last Move (Offset 5)
        ; Current HL is Offset 1 (Y High)
        inc hl
        inc hl
        inc hl
        inc hl      ; HL = Offset 5
        ld [hl], DIR_UP

    .done_move_y\@:
ENDM


; Init Enemy Position
; Init Enemy Gene Params
; Init Enemy Status
; -> wEnemyData Block: Y-Pos(2bytes), X-Pos(2bytes), ErrorAccumulator(1byte), Genes(7bytes), Status(1bytes)
init_enemies:
; ======================================================================================================    

; --- PREPARE REGISTERS --------------------------------------------------------------------------------

    ; Init enemies randomly in around the player
    ld de, wEnemyData   ; Load the pointer to start of enemy data, into DE    
    ld b, ENEMY_COUNT   ; Loop counter       

    .init_loop:
    push bc             ; Save loop counter                 
    
    ; --- Set Spawn Mode: RANDOM (0) ---
    xor a               ; A = 0 (Initial spawn is completely random)
    
    call SpawnSingleEnemy ; Call the reusable spawn function
    pop bc  ; Restore loop counter           
    dec b   ; Decrement enemy counter
    jp nz, .init_loop 
    ret               


; Spawns (or Respawns) a single enemy at the memory location DE
; Input: DE = Pointer to Enemy Struct Start
; Input: A  = Spawn Mode (0 = Random [Start], 1 = Directional [Respawn])
; Returns: DE = Pointer to NEXT Enemy Struct (Start + ENEMY_STRUCT_SIZE)
SpawnSingleEnemy:
; ======================================================================================================
    
    ; --- Check Spawn Mode ---
    and a
    jp nz, .spawn_directional   ; If A != 0, use directional spawn

; .spawn_random: (Implicit fallthrough)
; --- INIT Y-POSITION (RANDOM) -------------------------------------------------------------------------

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
    
    ; --- NEW: Mix in rDIV for extra entropy ---
    ld b, a
    ld a, [rDIV]
    xor b
    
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


; --- INIT X-POSITION (RANDOM) (Analog to Y) -----------------------------------------------------------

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
    
    ; --- NEW: Mix in rDIV for extra entropy ---
    ld b, a
    ld a, [rDIV]
    xor b
    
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
    
    jp .common_init         ; Skip directional logic

; ======================================================================================================
; DIRECTIONAL SPAWN LOGIC (Respawn)
; ======================================================================================================
.spawn_directional:
    ; Spawns enemy in direction of player movement + Scatter
    
    ; --- INIT Y-POSITION (DIRECTIONAL) ----------------------------------------------------------------
    
    ; 1. Load Player Y
    ld hl, wPlayerY
    ld a, [hli]
    ld h, [hl]
    ld l, a         ; HL = Player Y
    
    ; 2. Add Directional Offset Y
    push hl         ; Save Player Y
    
    ld a, [wPlayerDir]
    add a           ; x2 (Table has 2 bytes per entry)
    ld hl, RespawnDirTable
    add a, l
    ld l, a
    jr nc, .nocarry_y
    inc h
    .nocarry_y:
    
    ld a, [hl]      ; Load Y Offset (Signed 8-bit)
    
    ; Sign Extend 8-bit to 16-bit
    ld c, a
    rlca            ; Move sign bit to carry
    sbc a           ; A = 0 if positive, -1 ($FF) if negative
    ld b, a         ; BC = Signed Offset 16-bit
    
    pop hl          ; Restore Player Y
    add hl, bc      ; HL = Player Y + Dir Offset
    
    ; 3. Add Scatter Y (Random -32 to +32)
    push hl         ; Save Base Y
    call Random8
    and 63          ; 0..63
    sub 32          ; -32..31
    
    ld c, a
    rlca
    sbc a
    ld b, a         ; BC = Scatter
    
    pop hl
    add hl, bc      ; HL = Final Y
    
    ; Store Y
    ld a, l
    ld [de], a
    inc de
    ld a, h
    ld [de], a
    inc de
    

    ; --- INIT X-POSITION (DIRECTIONAL) ----------------------------------------------------------------
    
    ; 1. Load Player X
    ld hl, wPlayerX
    ld a, [hli]
    ld h, [hl]
    ld l, a         ; HL = Player X
    
    ; 2. Add Directional Offset X
    push hl         ; Save Player X
    
    ld a, [wPlayerDir]
    add a           ; x2
    ld hl, RespawnDirTable
    add a, l
    ld l, a
    jr nc, .nocarry_x
    inc h
    .nocarry_x:
    
    inc hl          ; Skip Y Offset
    ld a, [hl]      ; Load X Offset (Signed)
    
    ; Sign Extend
    ld c, a
    rlca
    sbc a
    ld b, a
    
    pop hl          ; Restore Player X
    add hl, bc      ; HL = Player X + Dir Offset
    
    ; 3. Add Scatter X (Random -32 to +32)
    push hl
    call Random8
    and 63
    sub 32
    
    ld c, a
    rlca
    sbc a
    ld b, a
    
    pop hl
    add hl, bc      ; HL = Final X
    
    ; Store X
    ld a, l
    ld [de], a
    inc de
    ld a, h
    ld [de], a
    inc de


.common_init:
; --- INIT ERROR ACCUMULATOR ---------------------------------------------------------------------------

    ; Later: e.g. everytime enemy wants to go diagonal left/down it moves left instead and increments 
    ; this accumulator, as soon as a >=1 --> it moves 1 down and starts over again

    xor a

    ld [de], a  ; Init Error Accumulator
    inc de

; --- INIT ENEMY LAST MOVE -----------------------------------------------------------------------

    ; Store last move direction for Orbiter AI
    ; 0=Right, 2=Up, 4=Left, 6=Down
    ; Init to 0 (Right)

    xor a

    ld [de], a  ; Init Last Move Direction
    inc de

; --- INIT ENEMY HP (Current & Max) --------------------------------------------------------------------

    ; We init this to 0 for now, will be set when Gene 2 (Max HP) is generated
    xor a
    ld [de], a          ; Store 0 as Current HP (Offset 6)
    inc de


; --- INIT STATE TIMER ---------------------------------------------------------------------------------    
    call Random8
    ld [de], a  ; Init State Timer with Random Value
    inc de


; --- INIT ENEMY GENES ---------------------------------------------------------------------------------
    ; NEW: Select a random genome from wGenomeData and copy it
    
    ; 1. Select Random Genome Index (0 to GENOME_COUNT-1)
    call Random4
    and 3                ; Limit to 0-3
    cp GENOME_COUNT      ; Check if < GENOME_COUNT
    jr c, .index_ok
    xor a               ; If >= GENOME_COUNT (e.g. 3), set to 0 -> Genome 0 is more dominant!
    .index_ok:
    
    ; 2. Calculate Source Address (wGenomeData + Index * GENOME_STRUCT_SIZE)
    ; We use a loop to be safe against changing GENOME_STRUCT_SIZE and to preserve DE
    
    push de             ; Save Enemy Pointer (Important! We need this later to write genes)
    
    ld hl, wGenomeData
    
    ; A contains Index (0-3)
    and a
    jr z, .calc_done    ; If Index is 0, we are already at the start
    
    ld b, a             ; Loop counter = Index
    ld de, GENOME_STRUCT_SIZE 
    
.calc_loop:
    add hl, de          ; HL += Struct Size
    dec b
    jr nz, .calc_loop
    
.calc_done:
    pop de              ; Restore Enemy Pointer
    
    ; HL now points to the selected Genome Source
    
    ; 3. Copy 8 Genes to Enemy Struct (DE)
    ; Genes are contiguous: Type, Speed, MaxHP, Damage, A, B, C, TileID
    ld b, 8             ; Copy 8 Bytes
    
    .copy_genes:
    ld a, [hli]         ; Load from Genome
    ld [de], a          ; Store to Enemy
    inc de
    dec b
    jr nz, .copy_genes
    
    ; --- NEW: Convert Raw Points to Game Values ---
    ; DE is now at Offset 16 (Inv Timer).
    ; We need to go back and fix Speed (Offset 9), MaxHP (Offset 10), Damage (Offset 11).
    
    push hl             ; Save Source Ptr
    
    ; --- Fix Speed (Offset 9) ---
    ; DE - 7 = Offset 9
    ld h, d
    ld l, e
    ld bc, -7
    add hl, bc          ; HL = Ptr to Speed
    ld a, [hl]          ; Load Raw Speed (0-3)
    
    ; Lookup Table
    push hl             ; Save Ptr to Speed
    ld hl, EnemySpeedTable
    ld c, a
    ld b, 0
    add hl, bc
    ld a, [hl]          ; Load Wait Frames
    pop hl              ; Restore Ptr to Speed
    ld [hl], a          ; Store Wait Frames
    
    ; --- Fix Max HP (Offset 10) ---
    inc hl              ; HL -> Offset 10 (Max HP)
    ld a, [hl]          ; Load Raw HP (0-3)
    ; Formula: 128 + (Points * 32)
    sla a
    sla a
    sla a
    sla a
    sla a               ; A = Points * 32
    add 128             ; Base HP
    ld [hl], a          ; Store Max HP
    
    ; --- Fix Damage (Offset 11) ---
    inc hl              ; HL -> Offset 11 (Damage)
    ld a, [hl]          ; Load Raw Damage (0-7)
    add 8               ; Base Damage 8
    ld [hl], a          ; Store Damage
    
    ; --- Fix Gene A (Offset 12) - Convert Index to Mask ---
    inc hl              ; HL -> Offset 12 (Gene A)
    ld a, [hl]          ; Load Index (0-3)
    
    push hl             ; Save Ptr
    ld hl, InertiaMaskTable
    ld c, a
    ld b, 0
    add hl, bc
    ld a, [hl]          ; Load Mask
    pop hl              ; Restore Ptr
    
    ld [hl], a          ; Store Mask

    ; --- Fix Gene B (Offset 13) - Convert Index to Mask ---
    inc hl              ; HL -> Offset 13 (Gene B)
    ld a, [hl]          ; Load Index (0-3)

    push hl             ; Save Ptr
    ld hl, AvoidanceMaskTable
    ld c, a
    ld b, 0
    add hl, bc
    ld a, [hl]          ; Load Mask
    pop hl              ; Restore Ptr
    ld [hl], a          ; Store Mask
    
    ; --- Sync Current HP (Offset 6) ---
    ; HL is at Offset 13 (Gene B). Current HP is at Offset 6.
    dec hl              ; HL -> Offset 12
    dec hl              ; HL -> Offset 11
    dec hl              ; HL -> Offset 10 (Max HP)
    ld a, [hl]          ; Load Max HP
    ld bc, -4
    add hl, bc          ; HL -> Offset 6 (Current HP)
    ld [hl], a          ; Store Current HP
    
    pop hl              ; Restore Source Ptr
    
    ; --- Init Invincibility Timer (Offset 16) ---
    ; NEW: Used for visual blinking and ignoring damage
    xor a
    ld [de], a  ; OFF_ENEMY_INV_TIMER set to 0
    inc de

    ; --- Init Move Timer (Offset 17) ---
    ; Used to throttle movement speed
    xor a
    ld [de], a  ; OFF_ENEMY_MOVE_TIMER set to 0
    inc de

    ; --- Init Fitness Metrics ---
    xor a
    ld [de], a  ; Low Byte
    inc de
    ld [de], a  ; High Byte
    inc de

    ; --- Init Target Position (Offset 20 & 22) ---
    ; Initialize with current Player Position
    ld hl, wPlayerY
    ld a, [hli]
    ld [de], a      ; Target Y Low
    inc de
    ld a, [hl]
    ld [de], a      ; Target Y High
    inc de
    
    ld hl, wPlayerX
    ld a, [hli]
    ld [de], a      ; Target X Low
    inc de
    ld a, [hl]
    ld [de], a      ; Target X High
    inc de

    ret


; NEW: Speed = Frames to WAIT between moves
; Table maps Random Index (0-3) to Wait Frames
; 0 -> Slowest (High wait time)
; 3 -> Fastest (Low wait time)
EnemySpeedTable:
; =======================================================================================================    
    db 4    ; Index 0: Slowest (Wait 6 frames)
    db 3    ; Index 1: Slow    (Wait 4 frames)
    db 2    ; Index 2: Fast    (Wait 3 frames)
    db 1    ; Index 3: Fastest (Wait 2 frames)

; Table maps Gene A Index (0-3) to Inertia Mask
; Defines how often Target Position is updated    
InertiaMaskTable:
; ======================================================================================================
    db 3    ; 0: 4 Frames
    db 15   ; 1: 32 Frames
    db 31   ; 2: 64 Frames
    db 63  ; 3: 128 Frames

; Table maps Gene B Index (0-3) to Avoidance Shift Amount
; Defines how strongly enemies avoid each other (Lower Shift = Stronger)
AvoidanceMaskTable:
; ======================================================================================================
    db 4   ; 0: No Avoidance 0
    db 8   ; 1: Low Avoidance 8
    db 16  ; 2: Medium Avoidance 16
    db 32  ; 3: High Avoidance 32




update_enemies:
; ======================================================================================================    
    ld hl, wEnemyData
    ld b, ENEMY_COUNT

    .loop:
    push bc                 ; Save Loop Counter
    push hl                 ; Push 1# Enemy Pointer

    ; --- NEW: Check Distance & Respawn if too far ---
    ; We check this first. If enemy is respawned, it gets new coordinates immediately.
    call check_distance_despawn
    
    ; Note: HL is preserved by the call, pointing to Enemy Start
    
    ; --- NEW: Update Invincibility Timer (Offset 15) ---
    push hl                 
    ld bc, OFF_ENEMY_INV_TIMER
    add hl, bc              ; Point to InvTimer
    ld a, [hl]
    and a                   ; Check if 0
    jr z, .skip_inv_dec
    dec [hl]                ; Decrement Timer
    .skip_inv_dec:
    pop hl

; --- Check HP (Offset 6) ---
    push hl                 ; Push 2# Enemy Pointer
    ld bc, OFF_ENEMY_CURRENT_HP
    add hl, bc
    ld a, [hl]
    
    or a
    jp z, .handle_dead_enemy ; If HP == 0 (Dead), go to respawn logic

    ; Enemy is alive. Restore Base Pointer to work with other fields.
    pop hl                  ; Restore 2# Enemy Pointer (Base Address)

    ; --- UPDATE STATE TIMER (Frame Counter) ---
    push hl                 ; Save Base
    ld bc, OFF_ENEMY_STATE
    add hl, bc
    inc [hl]                ; Increment State
    ld a, [hl]              ; Load new state for check
    pop hl                  ; Restore Base

    ; --- UPDATE FITNESS BY TIME (Seconds Survived) ---
    and 63                  ; Check every ~1 second (64 frames)
    jr nz, .skip_fitness_time
    
    push hl                 ; Save Base
    ld bc, OFF_ENEMY_FIT
    add hl, bc
    inc [hl]                ; Increment Fitness by 1 each Seconds Survived
    pop hl                  ; Restore Base
    
    .skip_fitness_time:
    
    ; --- UPDATE TARGET POSITION (Buffer Player Position) ---
    push hl                 ; Save Base

    ; 1. Point to State (Offset 7)
    ld bc, OFF_ENEMY_STATE
    add hl, bc
    ld a, [hl]              ; A = State Counter

    ; 2. Point to Gene A / Mask (Offset 12)
    ld bc, OFF_ENEMY_GENE_A - OFF_ENEMY_STATE ; 5
    add hl, bc
    
    ; 3. Check Mask
    and [hl]                ; A = State & Mask (Direct memory AND)
    jp nz, .skip_target_update_pop

    ; --- AVOIDANCE (Gene B) ---
    ; HL is at Offset 12 (Gene A)
    
    ; Get Gene B (Offset 13)
    inc hl
    ld a, [hl]
    dec hl
    
    ; Lookup Magnitude
    ld [wTemp], a       ; Save Magnitude to wTemp

    push hl             ; Save Ptr (Offset 12)

    ; 1. Find Next Enemy
    ld bc, -12
    add hl, bc          ; HL = Current Base
    ld bc, ENEMY_STRUCT_SIZE
    add hl, bc          ; HL = Next Enemy Base
    
    ; Wrap-around Check
    ld a, h
    cp HIGH(wEnemyData + ENEMY_COUNT * ENEMY_STRUCT_SIZE)
    jr c, .next_ok
    jr nz, .wrap
    ld a, l
    cp LOW(wEnemyData + ENEMY_COUNT * ENEMY_STRUCT_SIZE)
    jr c, .next_ok
    .wrap:
    ld hl, wEnemyData
    .next_ok:
    
    ld d, h
    ld e, l             ; DE = Next Enemy Base
    
    ; 2. Check Next HP (Offset 6)
    ld bc, OFF_ENEMY_CURRENT_HP
    add hl, bc
    ld a, [hl]
    and a
    jr z, .skip_avoidance_calc ; If Dead, no avoidance
    
    ; 3. Setup Pointers
    ; Stack: [Ptr Offset 12]
    ld hl, sp+0
    ld a, [hli]
    ld h, [hl]
    ld l, a             ; HL = Ptr Offset 12
    ld bc, -12
    add hl, bc          ; HL = Current Base (Offset 0)
    ; DE = Next Enemy Base (Offset 0)
    
    ld b, 0             ; Repulsion X
    ld c, 0             ; Repulsion Y
    
    ; --- Check Y Distance ---
    ld a, [de]          ; Next Y Low
    sub [hl]            ; A = Next - Curr
    
    ; Check High Byte equality
    push af             ; Save Diff
    inc de
    inc hl
    ld a, [de]
    cp [hl]
    inc de
    inc hl
    jr nz, .y_abort      ; High bytes differ -> Skip
    
    pop af              ; Restore Diff
    
    ; Check Range [-32, 32]
    bit 7, a
    jr nz, .y_neg
    
    ; Positive Diff (Next > Curr) -> Move UP
    cp AVOIDANCE_RADIUS
    jr nc, .check_x     ; > 32 -> Skip
    
    ; ld c, -Magnitude
    ld a, [wTemp]       ; Load Magnitude
    cpl
    inc a
    ld c, a
    jr .check_x
    
    .y_neg:
    ; Negative Diff (Next < Curr) -> Move DOWN
    cp -AVOIDANCE_RADIUS          ; 192
    jr c, .check_x      ; < -32 -> Skip
    
    ; ld c, Magnitude
    ld a, [wTemp]
    ld c, a
    jr .check_x
    
    .y_abort:
    pop af              ; Restore stack from push af
    
    .check_x:
    ; HL is at Offset 2 (X Low)
    ; DE is at Offset 2 (X Low)
    
    ld a, [de]          ; Next X Low
    sub [hl]            ; A = Next - Curr
    
    ; Check High Byte equality
    push af             ; Save Diff
    inc de
    inc hl
    ld a, [de]
    cp [hl]
    inc de
    inc hl
    jr nz, .x_abort      ; High bytes differ -> Skip
    
    pop af              ; Restore Diff
    
    ; Check Range [-32, 32]
    bit 7, a
    jr nz, .x_neg
    
    ; Positive Diff (Next > Curr) -> Move LEFT
    cp AVOIDANCE_RADIUS
    jr nc, .apply_repulsion
    
    ; ld b, -Magnitude
    ld a, [wTemp]
    cpl
    inc a
    ld b, a
    jr .apply_repulsion
    
    .x_neg:
    ; Negative Diff (Next < Curr) -> Move RIGHT
    cp -AVOIDANCE_RADIUS          ; 192
    jr c, .apply_repulsion
    
    ; ld b, Magnitude
    ld a, [wTemp]
    ld b, a
    jr .apply_repulsion
    
    .x_abort:
    pop af              ; Restore stack from push af
    
    .apply_repulsion:
    ; B = Repulsion X, C = Repulsion Y
    
    pop hl              ; Restore Ptr (Offset 12)
    jr .update_target_with_repulsion

    .skip_avoidance_calc:
    pop hl              ; Restore Ptr (Offset 12)
    
    ; --- UPDATE TARGET (No Repulsion) ---
    ; HL is currently at Offset 12. Target is at Offset 20.
    ld bc, 8
    add hl, bc          ; HL = Target Y Pointer
    ld d, h
    ld e, l             ; DE = Target Y Pointer

    ; Copy Player Y
    ld hl, wPlayerY
    ld a, [hli]
    ld [de], a
    inc de
    ld a, [hl]
    ld [de], a
    inc de

    ; Copy Player X
    ld hl, wPlayerX
    ld a, [hli]
    ld [de], a
    inc de
    ld a, [hl]
    ld [de], a
    
    jp .skip_target_update_pop


    .update_target_with_repulsion:
    ; --- UPDATE TARGET (With Repulsion) ---
    ; HL is currently at Offset 12. Target is at Offset 20.
    
    ; --- SWARMING LOGIC ---
    ; If abs(Repulsion) > abs(PlayerDist) -> Disable Repulsion
    ; HL is at Offset 12. Enemy Y is at Offset 0.
    
    push hl             ; Save HL (Offset 12)
    push bc             ; Save Repulsion [B, C]
    
    ld de, -12
    add hl, de          ; HL = Enemy Y (Offset 0)
    
    ; --- Check Y ---
    ; Stack: [Repulsion BC] [HL]
    ; We need to check C (Repulsion Y) vs Dist Y
    
    ld a, c
    and a
    jr z, .done_y     ; No repulsion, nothing to check
    
    ; Abs(Repulsion) -> D
    bit 7, a
    jr z, .abs_rep_y_2
    cpl
    inc a
    .abs_rep_y_2:
    ld d, a
    
    ; Abs(Dist) -> E
    ld a, [wPlayerY+1]
    ld b, a             ; B = Player High
    ld a, [hl]          ; Enemy Low
    inc hl
    ld c, [hl]          ; Enemy High
    dec hl
    
    ld a, b
    cp c
    jr nz, .done_y      ; High bytes differ -> Dist huge -> Keep Repulsion
    
    ld a, [wPlayerY]
    sub [hl]
    bit 7, a
    jr z, .abs_dist_y_2
    cpl
    inc a
    .abs_dist_y_2:
    ld e, a
    
    ; If Repulsion (D) > Dist (E) -> Scale
    ld a, d
    cp e
    jr c, .done_y       ; Repulsion < Dist -> Keep
    ;jr z, .done_y       ; Equal -> Keep
    
    ; Scale Y Repulsion: New = Dist / 2 (with original sign)
    pop bc              ; Restore BC to get sign
    
    ld a, e             ; A = Dist
    srl a               ; A = Dist / 2
    
    bit 7, c            ; Check sign of original Repulsion
    jr z, .set_pos_y
    
    ; Negative
    cpl
    inc a
    ld c, a
    jr .repush_y
    
    .set_pos_y:
    ld c, a
    
    .repush_y:
    push bc             ; Save back
    
    .done_y:
    
    ; --- Check X ---
    ; Stack: [Repulsion BC] [HL]
    ; Check B (Repulsion X) vs Dist X
    ; We need to peek B from stack or restore it.
    ; Let's peek. SP+0=C, SP+1=B
    ld hl, sp+1
    ld a, [hl]          ; A = Repulsion X
    
    and a
    jr z, .done_x
    
    ; Abs(Repulsion) -> D
    bit 7, a
    jr z, .abs_rep_x_2
    cpl
    inc a
    .abs_rep_x_2:
    ld d, a
    
    ; Abs(Dist) -> E
    ; Restore HL to Enemy X.
    ; Stack: [BC] (2 bytes) [HL_saved] (2 bytes)
    ; SP+0 = C, SP+1 = B
    ; SP+2 = L_saved, SP+3 = H_saved
    
    ld hl, sp+2
    ld a, [hli]
    ld h, [hl]
    ld l, a
    
    ld de, -10          ; Offset 12 - 10 = Offset 2 (X)
    add hl, de
    
    ld a, [wPlayerX+1]
    ld b, a
    ld a, [hl]
    inc hl
    ld c, [hl]
    dec hl
    
    ld a, b
    cp c
    jr nz, .done_x
    
    ld a, [wPlayerX]
    sub [hl]
    bit 7, a
    jr z, .abs_dist_x_2
    cpl
    inc a
    .abs_dist_x_2:
    ld e, a
    
    ; If Repulsion (D) > Dist (E) -> Scale
    ld a, d
    cp e
    jr c, .done_x
    ;jr z, .done_x
    
    ; Scale X Repulsion: New = Dist / 2 (with original sign)
    pop bc
    
    ld a, e             ; A = Dist
    srl a               ; A = Dist / 2
    
    bit 7, b            ; Check sign of original Repulsion X
    jr z, .set_pos_x
    
    ; Negative
    cpl
    inc a
    ld b, a
    jr .repush_x
    
    .set_pos_x:
    ld b, a
    
    .repush_x:
    push bc
    
    .done_x:
    
    pop bc              ; Restore modified Repulsion
    pop hl              ; Restore HL (Offset 12)

    ld de, 8
    add hl, de          ; HL = Target Y Pointer
    ld d, h
    ld e, l             ; DE = Target Y Pointer

    ; Copy Player Y + Repulsion Y (C)
    ld hl, wPlayerY
    ld a, [hli]
    add c
    ld [de], a
    inc de
    ld a, [hl]
    adc 0
    bit 7, c            ; Check sign of Repulsion
    jr z, .pos_y_add
    dec a               ; Sign extend negative
    .pos_y_add:
    ld [de], a
    inc de

    ; Copy Player X + Repulsion X (B)
    ld hl, wPlayerX
    ld a, [hli]
    add b
    ld [de], a
    inc de
    ld a, [hl]
    adc 0
    bit 7, b            ; Check sign of Repulsion
    jr z, .pos_x_add
    dec a               ; Sign extend negative
    .pos_x_add:
    ld [de], a
    
    jp .skip_target_update_pop

    .skip_target_update_pop:
    pop hl                  ; Restore Base Pointer


; --- Get AI Type (Offset 8) ---
    push hl                 ; Push 3# Enemy Pointer
    ld bc, OFF_ENEMY_GENE_TYPE
    add hl, bc
    ld a, [hl]
    pop hl                  ; Restore 3# Enemy Pointer
    
    ; --- Dispatcher ---
    and 1
    cp 0                    
    call z, ai_chaser_update

    cp 1
    call z, ai_chaser_update ;DEBUGGING ai_zigzag_update

    jr .next_enemy_iteration


    ; --- RESPAWN LOGIC ---
    .handle_dead_enemy:
    ; Stack: [2# Enemy Ptr] [1# Enemy Ptr] [Loop Counter]
    
    ; HL points to HP (Offset 6)
    inc hl                  ; Point to State/Timer (Offset 7)
    
    ld a, [hl]              ; Load Timer
    dec a                   ; Decrement
    ld [hl], a              ; Save Timer
    
    jr nz, .stay_dead       ; If not 0, wait
    
    ; --- TIME TO RESPAWN ---
    ; Stack: [2#] [1#] [BC]
    pop hl                  ; Pop 2# -> HL = Enemy Pointer Start
    
    ; Note: We do NOT push HL back. 
    ; We have a copy [1#] still on the stack, which .next_enemy_iteration will use.
    
    ld d, h
    ld e, l                 ; DE = Enemy Pointer
    
    ; --- FITNESS PROPAGATION ---
    push de                 ; Save Enemy Pointer
    
    ; 1. Get Tile ID (Genome Index)
    ld bc, OFF_ENEMY_GENE_TILE
    add hl, bc
    ld a, [hl]              ; A = Tile ID (0, 1, 2)
    
    ; 2. Calculate Genome Address
    ; HL = GENOME_BASE + (A * GENOME_STRUCT_SIZE)
    ; GENOME_STRUCT_SIZE is 11.
    ld l, a
    ld h, 0                 ; HL = A
    ld b, h
    ld c, l                 ; BC = A
    
    ; Assembler trick for multiplication
    add hl, hl              ; HL = 2*A
    add hl, hl              ; HL = 4*A
    add hl, bc              ; HL = 5*A
    add hl, hl              ; HL = 10*A
    add hl, bc              ; HL = 11*A
    
    ld bc, GENOME_BASE
    add hl, bc              ; HL = Genome Pointer
    
    push hl                 ; Save Genome Pointer
    
    ; 3. Get Enemy Fitness
    ; DE is Enemy Pointer (restored from stack effectively, but we have it in DE)
    ; We need to read OFF_ENEMY_FIT from DE
    ld hl, OFF_ENEMY_FIT
    add hl, de
    ld a, [hli]             ; Low Byte
    ld b, a
    ld c, [hl]              ; High Byte -> BC = Fitness
    
    pop hl                  ; Restore Genome Pointer
    
    ; 4. Check Fitness Count Limit
    push hl                 ; Save Genome Pointer
    ld de, OFF_GENOME_FITNESS_COUNT
    add hl, de
    ld a, [hl]
    cp GENOME_FITNESS_MAX_COUNT
    jr nc, .skip_fitness_add ; If Count >= Max, skip adding
    
    ; 5. Increment Fitness Count
    inc [hl]
    
    pop hl                  ; Restore Genome Pointer
    
    ; 6. Add to Genome Fitness Sum
    push hl                 ; Save Genome Pointer again
    ld de, OFF_GENOME_FITNESS_SUM
    add hl, de              ; HL points to Fitness Sum
    
    ld a, [hl]
    add b
    ld [hli], a             ; Store Low
    
    ld a, [hl]
    adc c
    ld [hl], a              ; Store High
    
    .skip_fitness_add:
    pop hl                  ; Restore Genome Pointer
    
    pop de                  ; Restore Enemy Pointer for SpawnSingleEnemy

    ; --- NEW: Activate Respawn Mode ---
    ld a, 1                 ; A=1 triggers Directional Respawn Logic
    call SpawnSingleEnemy   ; Respawns enemy
    
    jr .next_enemy_iteration
    
    .stay_dead:
    pop hl                  ; Restore 2# (Clean stack)
    
    .next_enemy_iteration:
    
    ; --- Common Loop End ---
    pop hl                  ; Restore 1# Enemy Pointer (Start)
    ld bc, ENEMY_STRUCT_SIZE
    add hl, bc              ; Advance to next enemy
    
    pop bc                  ; Restore Loop Counter
    dec b
    jp nz, .loop
    ret




; ======================================================================================================
; NEW: DISTANCE CHECK & RECYCLE (FIXED & STACK SAFE)
; Checks if the enemy is too far from the player.
; If so, SAVES ITS FITNESS and immediately recycles it into a new enemy.
; ======================================================================================================
check_distance_despawn:
    push hl
    push bc
    push de

    DEF DESPAWN_LIMIT EQU 140 

    ; --- 1. Check Y Distance (16-Bit) ---
    ld a, [hli]         ; Enemy Y Low -> HL is now Y High
    ld e, a
    ld a, [hli]         ; Enemy Y High -> HL is now X Low
    ld d, a
    
    ; Calc: PlayerY - EnemyY
    ld a, [wPlayerY]
    sub e
    ld l, a             ; L = Diff Low
    ld a, [wPlayerY+1]  
    sbc d
    ld h, a             ; H = Diff High
    
    ; Abs(HL)
    bit 7, h
    jr z, .check_limit_y
    ; Negate HL (2's Complement)
    ld a, l
    cpl
    add 1
    ld l, a
    ld a, h
    cpl
    adc 0
    ld h, a
    
    .check_limit_y:
    ; Logic: If High Byte is != 0, Distance is >= 256 -> Definitely Respawn
    ld a, h
    or a
    jr nz, .do_recycle
    
    ; If High Byte is 0, check Low Byte vs Limit
    ld a, l
    cp DESPAWN_LIMIT
    jr nc, .do_recycle


    ; --- 2. Check X Distance (16-Bit) ---
    ; We need to retrieve the Enemy Pointer again to get X.
    ; Our stack has: [Saved DE] [Saved BC] [Saved HL] [RetAddr]
    ; Saved HL points to Enemy Start (Offset 0).
    
    ld hl, sp+4         ; Pointer to Saved HL
    ld a, [hli]
    ld h, [hl]
    ld l, a             ; HL = Enemy Start
    
    inc hl
    inc hl              ; HL = Offset 2 (X Low)
    
    ld a, [hli]         ; Enemy X Low
    ld e, a
    ld a, [hl]          ; Enemy X High
    ld d, a
    
    ; Calc: PlayerX - EnemyX
    ld a, [wPlayerX]
    sub e
    ld l, a
    ld a, [wPlayerX+1]
    sbc d
    ld h, a
    
    ; Abs(HL)
    bit 7, h
    jr z, .check_limit_x
    ld a, l
    cpl
    add 1
    ld l, a
    ld a, h
    cpl
    adc 0
    ld h, a
    
    .check_limit_x:
    ld a, h
    or a
    jr nz, .do_recycle
    
    ld a, l
    cp DESPAWN_LIMIT
    jr nc, .do_recycle

    ; --- Safe: Enemy is close enough ---
    pop de
    pop bc
    pop hl
    ret

.do_recycle:
    ; Enemy is too far. Recycle!
    
    ; 1. Retrieve Enemy Start Pointer from Stack
    ld hl, sp+4
    ld a, [hli]
    ld h, [hl]
    ld l, a         ; HL = Enemy Start
    
    ; Save Enemy Start in DE (we need DE for calculations and finally for SpawnSingleEnemy)
    ld d, h
    ld e, l
    
    push de         ; CRITICAL: Save Enemy Start for the final call to SpawnSingleEnemy
    
    ; --- 2. Calculate Genome Pointer ---
    ; Get Tile ID (Offset 15)
    ld hl, OFF_ENEMY_GENE_TILE
    add hl, de
    ld a, [hl]      ; A = Tile ID
    
    ; Calc Pointer: HL = GENOME_BASE + (A * 11)
    ld l, a
    ld h, 0
    ld b, h
    ld c, l
    add hl, hl      ; x2
    add hl, hl      ; x4
    add hl, bc      ; x5
    add hl, hl      ; x10
    add hl, bc      ; x11
    ld bc, GENOME_BASE
    add hl, bc      ; HL = Genome Pointer
    
    ; --- 3. Check Fitness Count Limit ---
    push hl         ; Save Genome Pointer
    ld bc, OFF_GENOME_FITNESS_COUNT
    add hl, bc
    ld a, [hl]
    cp GENOME_FITNESS_MAX_COUNT
    jr nc, .skip_fitness_save ; If full, skip saving
    
    ; Increment Count
    inc [hl]
    pop hl          ; Restore Genome Pointer (Base)
    
    ; --- 4. Get Enemy Fitness (from Enemy Struct) ---
    ; DE is currently Enemy Start. 
    push hl         ; Save Genome Pointer
    ld hl, OFF_ENEMY_FIT
    add hl, de
    ld a, [hli]     ; Low
    ld b, a
    ld c, [hl]      ; High -> BC = Fitness
    pop hl          ; Restore Genome Pointer
    
    ; --- 5. Add to Genome Sum ---
    push hl         ; Save Genome Pointer
    ld de, OFF_GENOME_FITNESS_SUM
    add hl, de
    
    ld a, [hl]
    add b
    ld [hli], a
    ld a, [hl]
    adc c
    ld [hl], a
    
    pop hl          ; Restore Genome Pointer
    jr .spawn_new

.skip_fitness_save:
    pop hl          ; Balance Stack: Pop the Genome Pointer pushed at "Check Fitness Count Limit"

.spawn_new:
    pop de          ; Balance Stack: Restore Enemy Start (Pushed at Step 1)
    
    ld a, 1         ; Respawn Mode (Directional)
    call SpawnSingleEnemy
    
    ; Final Cleanup
    pop de
    pop bc
    pop hl
    ret


; AI TYPE 0: CHASER
; Moves straight towards the player using Bresenham
; Input: HL = Pointer to Enemy Struct (Start)
ai_chaser_update:
; ======================================================================================================
    ; HL points to Enemydata Start (Y Low)

    ; --- SPEED CHECK (Throttle) ---
    ; We check the Timer (Byte 16, formerly SubX)
    ; If Timer > 0, we decrement and return (Skip Frame)
    ; This improves performance significantly as we skip the math
    
    push hl                     ; Save Start Ptr
    ld bc, OFF_ENEMY_MOVE_TIMER ; Using as Wait Timer
    add hl, bc
    ld a, [hl]          ; Load Timer
    
    and a               ; Check if 0
    jr z, .reset_timer_and_move
    
    dec a               ; Timer > 0, decrement
    ld [hl], a
    pop hl              ; Restore Ptr
    ret                 ; SKIP MOVEMENT THIS FRAME!

    .reset_timer_and_move:
    ; Reset Timer from Gene
    ; Gene Speed is at Offset 9. From Offset 17 (HL) to 9 is -8.
    push hl
    ld bc, OFF_ENEMY_GENE_SPEED - OFF_ENEMY_MOVE_TIMER ; -8
    add hl, bc
    ld a, [hl]          ; Load Gene Speed (Wait Frames)
    pop hl
    ld [hl], a          ; Reset Timer
    
    pop hl              ; Restore Start Ptr for Logic
    ; --- END SPEED CHECK ---

    ; --- INERTIA CHECK REMOVED ---
    ; We now use Inertia only for Target Position Buffering.
    ; The Chaser should always try to move towards the (buffered) target.
    
    
; --- OPTIMIZED DISTANCE CALCULATION ---
    ; HL points to Enemy Y (Offset 0)
    
    ; 1. Read Enemy Y (Offset 0) -> DE
    ld a, [hli]
    ld e, a
    ld a, [hli]
    ld d, a
    ; HL is now at Offset 2 (X)
    
    ; 2. Read Enemy X (Offset 2) -> BC
    ld a, [hli]
    ld c, a
    ld a, [hli]
    ld b, a
    ; HL is now at Offset 4
    
    ; 3. Move HL to Target Y (Offset 20)
    ; Offset 4 to 20 is +16
    push de             ; Save Enemy Y
    ld de, 16
    add hl, de
    pop de              ; Restore Enemy Y
    ; HL is now at Offset 20 (Target Y)
    
    ; 4. Calculate Signed DY (Target Y - Enemy Y)
    ld a, [hli]         ; Target Y Low
    sub e
    ld e, a             ; Store Low Result in E (temp)
    ld a, [hli]         ; Target Y High
    sbc d
    ld d, a             ; Store High Result in D (temp)
    ; DE = Signed DY
    ; HL is now at Offset 22 (Target X)
    
    ; 5. Calculate Signed DX (Target X - Enemy X)
    ld a, [hli]         ; Target X Low
    sub c
    ld c, a             ; Store Low Result in C (temp)
    ld a, [hl]          ; Target X High
    sbc b
    ld b, a             ; Store High Result in B (temp)
    ; BC = Signed DX
    ; HL is now at Offset 23 (Target X High)

    ; --- Prepare Stack for MOVE Macros ---
    push de
    push bc
    
    
    ; --- SPIRAL LOGIC ---
    ; New_DX = DX - (DY / 2)
    ; New_DY = DY + (DX / 2)

    ; Readout Gene C (Spiral Strength)
    ; HL is at Offset 23, we need Offset 14
    ld bc, -9
    add hl, bc
    ld a, [hl]          ; A = Gene C (Spiral Strength)
    ld [wTemp], a       ; Save Strength to wTemp
    
    ; Calculate Direction: (Gene C & 1) XOR (Tile ID & 1)
    and 1               ; Get Bit 0 of Gene C
    ld b, a             ; Store in B
    
    inc hl              ; Move to Tile ID (Offset 15)
    ld a, [hl]          ; A = Tile ID
    and 1               ; Get Bit 0 of Tile ID
    xor b               ; XOR with Gene C Bit 0 
    ld [wTemp2], a      ; Save Direction to wTemp2

    ; if Gene C == 0, skip Spiral Adjustment
    ld a, [wTemp]
    or a
    jr z, .skip_spiral_adjustment

    pop bc      ; Restore Signed DX to BC
    pop de      ; Restore Signed DY to DE
    
    ; 1. Calc Offset X = -DY/2
    ld h, d
    ld l, e
    
    ; Divide based on wTemp
    ld a, [wTemp]
    cp 3
    jr z, .skip_shift_x
    sra h
    rr l
    cp 2
    jr z, .skip_shift_x
    sra h
    rr l
.skip_shift_x:

    ; Check Direction
    ld a, [wTemp2]
    and 1
    jr nz, .skip_negate_x  ; If Odd (1), Don't Negate X

    ; Negate 16 Bit (Standard Spiral)
    ld a, l
    cpl
    add 1
    ld l, a
    ld a, h
    cpl
    adc 0
    ld h, a     
.skip_negate_x:
    ; HL = Offset X
    
    ; 2. Calc New DX = DX + Offset X
    push bc     ; Save Orig DX for later
    ld a, c
    add l
    ld c, a
    ld a, b
    adc h
    ld b, a     
    ; BC = New DX
    
    ; 3. Calc Offset Y = Orig DX / 2
    pop hl      ; Restore Orig DX to HL
    
    ld a, [wTemp]
    cp 3
    jr z, .skip_shift_y
    sra h
    rr l
    cp 2
    jr z, .skip_shift_y
    sra h
    rr l
.skip_shift_y:
    
    ; Check Direction
    ld a, [wTemp2]
    and 1
    jr z, .skip_negate_y   ; If Even (0), Don't Negate Y (Standard)

    ; Negate 16 Bit (Reverse Spiral)
    ld a, l
    cpl
    add 1
    ld l, a
    ld a, h
    cpl
    adc 0
    ld h, a
.skip_negate_y:

    ; HL = Offset Y
    
    ; 4. Calc New DY = DY + Offset Y
    add hl, de  
    ; HL = New DY
    
    ; 5. Push to Stack (Required for APPLY_MOVE Macros)
    push hl     ; Push New DY (SP+2)
    push bc     ; Push New DX (SP+0)

    .skip_spiral_adjustment:
    
    ; --- Calculate Absolute Distances (Optimized) ---
    ; We still have Signed DY in HL and Signed DX in BC!
    ; We need: BC = Abs(DY), DE = Abs(DX)

    ld hl, sp+0
    ld c, [hl]
    inc hl
    ld b, [hl]   ; BC = Signed DX
    inc hl
    ld a, [hli]
    ld h, [hl]
    ld l, a      ; HL = Signed DY
    
    ; 1. Calc Abs(DX) -> DE (Input: BC)
    ld d, b
    ld e, c
    bit 7, d
    jr z, .dx_pos
    ; Negate DE
    ld a, e
    cpl
    add 1
    ld e, a
    ld a, d
    cpl
    adc 0
    ld d, a
    .dx_pos:
    
    ; 2. Calc Abs(DY) -> BC (Input: HL)
    ld b, h
    ld c, l
    bit 7, b
    jr z, .dy_pos
    ; Negate BC
    ld a, c
    cpl
    add 1
    ld c, a
    ld a, b
    cpl
    adc 0
    ld b, a
    .dy_pos:


; -----------------------
; HL Stack: [Signed dx]
;           [Signed dy]
;           [Ret ai_chaser_update]
;           [Enemy Ptr]
;           [Counter]

; BC = abs(dy)
; DE = abs(dx)
; -----------------------    


    ; --- Compare abs(dx) vs abs(dy) -----------------------------------------------------------------------
    ld a, d             
    cp b
    jp c, .dy_dominant  ; Which distance is longer dx or dy
    jr nz, .dx_dominant

    ld a, e             ; When High is same compare Low
    cp c
    jp c, .dy_dominant
; --- Calc X Move --------------------------------------------------------------------------------------    
    .dx_dominant:        

    APPLY_MOVE_X   ; Move 1 step in X direction (Simple Pixel)
    
    ; --- FIX: Check High Byte of dx ---
    ld a, d
    or a
    jp nz, .ai_ret      ; If dx > 255, skip error accum

; --- Add Error Accumulator to Distance ---    
    ; Error += abs(dy) (low byte C)
    ; Get Error Accumulator byte from Enemy Ptr

    ; HL Stack: [Signed dx]
    ;           [Signed dy]
    ;           [Ret ai_chaser_update]
    ;           [Enemy Ptr]             <-- Enemy Ptr is at SP+6
    ;           [Counter]
    ; BC = abs(dy)
    ; DE = abs(dx)

    ld hl, sp+6 
    ld a, [hli]
    ld h, [hl]
    ld l, a
    
    push bc             ; Save BC (abs(dy))
    ld bc, OFF_ENEMY_ERROR
    add hl, bc
    pop bc              ; Restore BC
    ; --> HL = Error Ptr
    
    ld a, [hl]          ; Load current Error Accumulator
    add c               ; Add distance Low abs(dy) to it
    ld [hl], a          ; Save it
    
    ; If (Low abs(dy))+Error >= Low abs(dx) 
    cp e
    jp c, .ai_ret       ; Done! clean up stack (we made only 1 step in X Direction at the beginning of .dx_dominant)
    
    ; If (Low abs(dy))+Error < Low abs(dx)
    sub e
    ld [hl], a
    APPLY_MOVE_Y   ; Do 1 additional step in Y Direction

    ; --- NEW: Diagonale Strafe ---
    ; We moved in X (always in dx_dominant) and now also in Y
    ; Thats a diagonal step, we have to slow enemies
    push hl
    ld hl, sp+8             ; Repeat Enemy Ptr (SP+6 + 2 because of push in Macro?)
                            ; Stack: [Signed dx][Signed dy][Ret][Ptr][Counter]
                            ; SP point to Error Ptr
                            ; Take Pointer of of Stack:
    ld hl, sp+6             ; Enemy Pointer
    ld a, [hli]
    ld h, [hl]
    ld l, a                 ; HL = Enemy Start Address
    ld bc, OFF_ENEMY_MOVE_TIMER
    add hl, bc              ; HL = Move Timer Address
    inc [hl]                ; Timer + 1 (Gegner muss 1 Frame länger warten)
    pop hl

    jp .ai_ret          ; Done! clean up stack


; --- Calc Y Move (Analog to X) ------------------------------------------------------------------------
    .dy_dominant:
    APPLY_MOVE_Y
    
    ; --- FIX: Check High Byte of dy ---
    ld a, b
    or a
    jp nz, .ai_ret      ; If dy > 255, skip error accum

    ld hl, sp+6
    ld a, [hli]
    ld h, [hl]
    ld l, a
    
    push bc             ; Save BC (abs(dy))
    ld bc, OFF_ENEMY_ERROR
    add hl, bc
    pop bc              ; Restore BC
    
    ld a, [hl]
    add e
    ld [hl], a
    
    cp c
    jp c, .ai_ret
    
    sub c
    ld [hl], a
    APPLY_MOVE_X

    ; --- NEw: Diagonale Strafe (see above)---
    push hl
    ld hl, sp+6             
    ld a, [hli]
    ld h, [hl]
    ld l, a                 
    ld bc, OFF_ENEMY_MOVE_TIMER
    add hl, bc
    inc [hl]                ; Timer + 1 (Strafe for diagonalen Step)
    pop hl

    jp .ai_ret


; --- Cleanup Stack ------------------------------------------------------------------------------------    
.ai_ret:
    pop hl ; Signed dx
    pop hl ; Signed dy
    ret

.continue_last_move:
    ; HL = Enemy Pointer
    push hl             ; Save Enemy Pointer
    ld bc, OFF_ENEMY_LAST_MOVE
    add hl, bc
    ld a, [hl]
    pop hl              ; Restore Enemy Pointer

    cp DIR_RIGHT
    jr z, .force_right
    cp DIR_LEFT
    jr z, .force_left
    cp DIR_UP
    jr z, .force_up
    cp DIR_DOWN
    jr z, .force_down
    ret

    .force_right:
    inc hl
    inc hl          ; Point to X
    ld a, [hl]
    add 1
    ld [hli], a
    ld a, [hl]
    adc 0
    ld [hl], a
    ret

    .force_left:
    inc hl
    inc hl          ; Point to X
    ld a, [hl]
    sub 1
    ld [hli], a
    ld a, [hl]
    sbc 0
    ld [hl], a
    ret

    .force_down:
    ; Y is at HL
    ld a, [hl]
    add 1
    ld [hli], a
    ld a, [hl]
    adc 0
    ld [hl], a
    ret

    .force_up:
    ld a, [hl]
    sub 1
    ld [hli], a
    ld a, [hl]
    sbc 0
    ld [hl], a
    ret


; AI TYPE 1: ZIGZAG
; Moves towards the player in a zigzag pattern
; Input: HL = Pointer to Enemy Struct (Start)
; =======================================================================================================
ai_zigzag_update:

    ; HL points to Enemydata Start (Y Low)

    push hl                     ; Save Start Ptr
    ld bc, OFF_ENEMY_MOVE_TIMER ; Using as Wait Timer
    add hl, bc
    ld a, [hl]          ; Load Timer
    
    and a               ; Check if 0
    jr z, .reset_timer_and_move
    
    dec a               ; Timer > 0, decrement
    ld [hl], a
    pop hl              ; Restore Ptr
    ret                 ; SKIP MOVEMENT THIS FRAME!

    .reset_timer_and_move:
    ; Reset Timer from Gene
    ; Gene Speed is at Offset 9. From Offset 17 (HL) to 9 is -8.
    push hl
    ld bc, OFF_ENEMY_GENE_SPEED - OFF_ENEMY_MOVE_TIMER ; -8
    add hl, bc
    ld a, [hl]          ; Load Gene Speed (Wait Frames)
    pop hl
    ld [hl], a          ; Reset Timer
    
    pop hl              ; Restore Start Ptr for Logic

; --- New Calculation only every X Frames (Gene A) ------------------------------------------------

    push hl             ; Save Enemy Pointer
    
    ; 1. Get Gene A (Now holds Mask directly)
    ld bc, OFF_ENEMY_GENE_A
    add hl, bc
    ld a, [hl]          ; A = Mask
    ld b, a             ; B = Mask
    
    ; 2. Check State & Mask
    pop hl              ; Restore Enemy Pointer (Start)
    push hl             ; Save again
    
    ld de, OFF_ENEMY_STATE
    add hl, de
    ld a, [hl]
    
    pop hl              ; Restore Enemy Pointer (Start)

    and b               ; Check State & Mask
    jp z, .calculate    ; If 0, calculate new path

; --- Move based on the last direction ------------------------------------------------
    .only_move:
    ; HL = Enemy Pointer
    push hl             ; Save Enemy Pointer
    ld bc, OFF_ENEMY_LAST_MOVE
    add hl, bc
    ld a, [hl]
    pop hl              ; Restore Enemy Pointer

    cp DIR_RIGHT
    jr z, .simple_right
    cp DIR_LEFT
    jr z, .simple_left
    cp DIR_UP
    jr z, .simple_up
    cp DIR_DOWN
    jr z, .simple_down
    ret


    ; --- UPDATED SIMPLE MOVES FOR ZIGZAG (Pixel logic) ---
    ; NEW: Move 2 Pixels to compensate for non-diagonal movement efficiency
    .simple_right:
    ; HL = Enemy Y Low, we need X
    inc hl
    inc hl          ; Point to X
    ld a, [hl]
    add 2           ; Speed Boost: 2 Pixels
    ld [hli], a
    ld a, [hl]
    adc 0
    ld [hl], a
    
    ; Update Last Move
    inc hl
    inc hl
    ld [hl], DIR_RIGHT
    ret

    .simple_left:
    inc hl
    inc hl
    ld a, [hl]
    sub 2           ; Speed Boost: 2 Pixels
    ld [hli], a
    ld a, [hl]
    sbc 0
    ld [hl], a
    
    ; Update Last Move
    inc hl
    inc hl
    ld [hl], DIR_LEFT
    ret

    .simple_down:
    ; Y is at HL
    ld a, [hl]
    add 2           ; Speed Boost: 2 Pixels
    ld [hli], a
    ld a, [hl]
    adc 0
    ld [hl], a
    
    ; Update Last Move
    ld bc, 5
    add hl, bc
    ld [hl], DIR_DOWN
    ret

    .simple_up:
    ld a, [hl]
    sub 2           ; Speed Boost: 2 Pixels
    ld [hli], a
    ld a, [hl]
    sbc 0
    ld [hl], a
    
    ; Update Last Move
    inc hl
    inc hl
    inc hl
    inc hl
    ld [hl], DIR_UP
    ret
    

; --- Calculation of new path ------------------------------------------------
    .calculate:
; --- Calc Signed Y Distance dy ---
    ld a, [hli]
    ld e, a             ; Enemy Y Low
    ld a, [hli] 
    ld d, a             ; Enemy Y High 
    ; --> ; DE = EnemyY
    
    ; --- NEW: Use Buffered Target Y ---
    push hl             ; Save current HL (Offset 2)
    
    ld bc, OFF_ENEMY_TARGET_Y - 2
    add hl, bc          ; HL -> Target Y
    
    ld a, [hli]         ; Target Y Low
    sub e
    ld c, a             ; Store result Low in C (temp)
    
    ld a, [hl]          ; Target Y High
    sbc d
    ld b, a             ; Store result High in B (temp)
    
    pop hl              ; Restore HL (Offset 2)
    
    ld h, b
    ld l, c             ; HL = signed dy
    

    push hl ; Save [Signed dy] on stack (mit Vorzeichen)
    

; --- Calc Absolute Y Distance abs(dy) ---
    bit 7, h        ; Check if sign in HighByte is negativ(1) or positiv(0) (Bit 7 is the sign )
    jr z, .dy_pos   ; if positiv then jump
    
    ld a, l         ; 2-Complement -> turn sign
    cpl
    add 1
    ld l, a
    ld a, h
    cpl
    ld h, a
    inc hl

    .dy_pos:
    ld b, h
    ld c, l
    ; --> BC = abs(dy)
    

; --- Get Enemy Pointer again ---
    ; HL Stack: [Signed dy]             Last push in ai_chaser_update
    ;           [Ret ai_chaser_update]  Is pushed automatic when call ai_chaser_update
    ;           [Enemy Ptr]             1# Enemy Ptr push in .loop (see above)
    ;           [Counter]               1# Counter push in .loop

    ; We need [Enemy Ptr] which is at SP+4
    ld hl, sp+4 
    ld a, [hli]
    ld h, [hl]
    ld l, a
    ; --> HL = Enemy Pointer

    inc hl
    inc hl ; Point to EnemyX
    

; --- Calc Signed X-Distance dx (analog to Y)---
    ld a, [hli] 
    ld e, a
    ld a, [hli]
    ld d, a
    
    push bc             ; Save abs(dy)
    
    ; --- NEW: Use Buffered Target X ---
    push hl             ; Save Offset 4
    ld bc, OFF_ENEMY_TARGET_X - 4
    add hl, bc          ; HL -> Target X
    ld a, [hli]         ; Target X Low
    sub e
    ld c, a             ; Temp Low
    ld a, [hl]          ; Target X High
    sbc d
    ld b, a             ; Temp High
    pop hl              ; Restore Offset 4
    ld h, b
    ld l, c             ; HL = signed dx
    
    pop bc              ; Restore abs(dy)
    
    push hl
    
    bit 7, h
    jr z, .dx_pos
    ld a, l
    cpl
    add 1
    ld l, a
    ld a, h
    cpl
    ld h, a
    inc hl
    .dx_pos:
    ld d, h
    ld e, l
    ; --> DE = abs(dx)


; -----------------------
; HL Stack: [Signed dx]
;           [Signed dy]
;           [Ret ai_chaser_update]
;           [Enemy Ptr]
;           [Counter]

; BC = abs(dy)
; DE = abs(dx)
; -----------------------    


; --- Compare abs(dx) vs abs(dy) -----------------------------------------------------------------------
    
    ; --- Check ZigZag (Change walking direction every x frames) ---
    push bc             ; Save abs(dy)
    ld hl, sp+8         ; Get Enemy Ptr (SP+6 + 2 for push bc)
    ld a, [hli]
    ld h, [hl]
    ld l, a
    ld bc, OFF_ENEMY_STATE
    add hl, bc
    ld a, [hl]
    pop bc              ; Restore abs(dy)

    and 32              ; Check Bit 5 (Change preference every ~32 frames / 0.5s)
    jr nz, .zigzag_compare

    ; --- Normal Compare ---
    ld a, d             
    cp b
    jp c, .dy_dominant  ; Which distance is longer dx or dy
    jr nz, .dx_dominant

    ld a, e             ; When High is same compare Low
    cp c
    jp c, .dy_dominant
    jr .dx_dominant

    ; --- ZigZag Compare (Inverted Preference) ---
    .zigzag_compare:
    ld a, d
    cp b
    jr c, .dx_dominant  ; If dx < dy, normally Y, but ZigZag -> X
    jr nz, .dy_dominant ; If dx > dy, normally X, but ZigZag -> Y
    
    ld a, e
    cp c
    jr c, .dx_dominant
    jr .dy_dominant
    

; --- Calc X Move --------------------------------------------------------------------------------------    
    .dx_dominant:
    APPLY_MOVE_X   ; Move 1 step in X direction

    ; --- Check for Overflow (High Byte of dx) ---
    ld a, d             ; Check High Byte of dx
    or a
    jp nz, .ai_ret      ; If dx > 255, skip error accum (slope is too shallow for 8-bit accum)
    
; --- Add Error Accumulator to Distance ---    
    ; Error += abs(dy) (low byte C)
    ; Get Error Accumulator byte from Enemy Ptr

    ; HL Stack: [Signed dx]
    ;           [Signed dy]
    ;           [Ret ai_chaser_update]
    ;           [Enemy Ptr]             <-- Enemy Ptr is at SP+6
    ;           [Counter]
    ; BC = abs(dy)
    ; DE = abs(dx)
    
    .calc_error_x:
    ld hl, sp+6 
    ld a, [hli]
    ld h, [hl]
    ld l, a
    ld bc, OFF_ENEMY_ERROR
    add hl, bc
    ; --> HL = Error Ptr
    
    ld a, [hl]          ; Load current Error Accumulator
    add c               ; Add distance Low abs(dy) to it
    ld [hl], a          ; Save it
    
    ; If (Low abs(dy))+Error >= Low abs(dx) 
    cp e
    jp c, .ai_ret       ; Done! clean up stack (we made only 1 step in X Direction at the beginning of .dx_dominant)
    
    ; If (Low abs(dy))+Error < Low abs(dx)
    sub e
    ld [hl], a
    APPLY_MOVE_Y   ; Do 1 additional step in Y Direction
    jp .ai_ret          ; Done! clean up stack


; --- Calc Y Move (Analog to X) ------------------------------------------------------------------------
    .dy_dominant:
    APPLY_MOVE_Y
    
    .calc_error_y:
    ; --- Check for Overflow (High Byte of dy) ---
    ld a, b             ; Check High Byte of dy
    or a
    jp nz, .ai_ret      ; If dy > 255, skip error accum

    ld hl, sp+6
    ld a, [hli]
    ld h, [hl]
    ld l, a
    ld bc, OFF_ENEMY_ERROR
    add hl, bc
    
    ld a, [hl]
    add e
    ld [hl], a
    
    cp c
    jp c, .ai_ret
    
    sub c
    ld [hl], a
    APPLY_MOVE_X
    jp .ai_ret


; --- Cleanup Stack ------------------------------------------------------------------------------------    
.ai_ret:
    pop hl ; Signed dx
    pop hl ; Signed dy
    ret


; --- Apply X Movement (SIMPLE PIXEL - FAST) ------------------------------------------------------    
; apply_move_x: REMOVED (Replaced by MACRO)

; --- Apply Y Movement (SIMPLE PIXEL - FAST) ------------------------------------------------------    
; apply_move_y: REMOVED (Replaced by MACRO)


init_enemy_sprites:
; ======================================================================================================    
    ; Initialize the visual attributes in OAM (Shadow OAM)

    ;Sprite Hardware Structure:
    ; Byte	Function	            Size	
    ; 0	    Y-Position (Screen)	    1 Byte	
    ; 1	    X-Position (Screen)	    1 Byte	
    ; 2	    Tile ID             	1 Byte	
    ; 3	    Attributes (Flags)	    1 Byte


    ; We do NOT set X/Y here, because those are calculated every frame in draw_enemies
    ld hl, _OAMRAM
    ld de, wEnemyData
    ld b, ENEMY_COUNT

    .init_enemy_sprite:
    inc hl              ; Skip Byte 0 (Y) --> IMPORTANT: Enemy position uses only 2 bytes in gameboy hardware (even if logical 16bit is used)
    inc hl              ; Skip Byte 1 (X)   --> because OAM only cares about the position on screen, not in world
    
    xor a            
    ld [hli], a         ; Set  Byte 2 (Tile Index)
    ld [hli], a         ; Set  Byte 3 (Attributes)
    

; --- Boilerplate: (Future) Enemy Sprite Alternatives ---    
    ; Calculate pointer to next enemy in enemy struct    
    ; --> Goal: DE = DE + 12
    ld a, ENEMY_STRUCT_SIZE ; A = 12 bytes = Size of 1 Enemy
    add a, e                ; E = Low byte of wEnemyData pointer(an address, more specific: the END of this address --> where the data starts)
    ld e, a                 ; So we add 12 bytes to EnemyData block (the size of 1 enemy)
    jr nc, .no_carry        ; If no carry flag set, jump
    inc d                   ; If carry flag set, increase High byte
    .no_carry:


; --- Loop till all Enemys initialized ---        
    dec b
    jr nz, .init_enemy_sprite
    ret



; Converts World Coordinates (16-bit) to Screen Coordinates (8-bit)
; Also handles "Culling" (Hiding sprites that are off-screen) **Look up Wiki for more Info**
draw_enemies:
; =======================================================================================================    
    ld de, wEnemyData   ; Source: Logic Data
    ld hl, _OAMRAM + 4  ; Dest: Shadow OAM (Start at sprite #1, #0 is player)
    ld c, ENEMY_COUNT   

    .draw_loop:
    push bc             ; Save Loop Counter
    push hl             ; Save OAM Pointer


; --- Check Enemy HP -------------------------------------------------------------------------------
    ld hl, OFF_ENEMY_CURRENT_HP
    add hl, de              ; Point to byte 6 = HP
    ld a, [hl]              ; Load HP

    or a                    ; Check if 0
    jp z, .hide_dead_enemy  ; If HP=0 --> dead, hide enemy !
                         
                            ; If alive, go on

; --- NEW: BLINK LOGIC (Hit Flash) -----------------------------------------------------------------
    ; Check if Invincibility Timer is active and blink
    ; Optimization: Removed useless push/pop hl. HL is not used after this until next load.
    ld hl, OFF_ENEMY_INV_TIMER
    add hl, de              ; DE = Current Enemy Struct
    ld a, [hl]

    and %00000100           ; Check Bit 2 (Toggles every 4 frames)
    jp nz, .hide_dead_enemy ; If bit set, temporarily hide sprite (Flicker effect)


;--- Enemy Y-Draw Location -----------------------------------------------------------------------------

; Formula: ScreenY = (EnemyWorldY - CameraY) + HardwareOffsetScreenY(16)
    ld a, [de]          
    ld b, a             ; Load EnemyY Low in B
    inc de
    ld a, [de]          
    ld h, a             ; Load EnemyY High in H

    inc de              ; DE points now on EnemyX Low (Byte 2)

    ; Subtraction: EnemyY - CameraY
    ld a, [wCameraY]    
    ld l, a             ; Load CamY Low in L
    ld a, b             ; 
    sub l               ; B(EnemyY Low) - L(CamY Low)
    ld b, a             ; B = Diff Low Byte

    ld a, [wCameraY+1]  ; Cam Y High
    ld l, a
    ld a, h
    sbc l               ; A = Diff High Byte (says how many screens the enemy is away)


; --- GHOSTING CHECK Y --- **Look up Wiki for more Info**
    ; If the enemy is truly on screen, the distance to the camera must be small < 255
    ; Therefore, the High Byte of the difference (A) MUST be 0.
    ; If A != 0, the enemy is screens away (or negative direction).
    or a                ; checks if A == 0
    jr nz, .hide_bad_Y_enemy      ; If A != 0, enemy is too far -> Hide

; --- Add Offset +16 (Only if High Byte == 0)
    ld a, b
    add 16              ; Add Offset to low byte (Gameboy has a hardware offset we need to add 16 for sprites to appear in screen)
    ld b, a             ; B is now enemy on Screen Y low
    

; --- BOTTOM BOUNDARY CHECK ---
    ; Ghosting checks only if enemy is in or ouside of 256
    ; But Screen height is 144 + 16 Offset = 160 
    ; So we need to check if enemy < 256 is also < 176 (160 + another 16 buffer for sprite itself)
    ld a, b             
    cp 176              ; everything over 176 is outside off bottom
    jr nc, .hide_bad_Y_enemy      ; If B >= 176 -> hide
                        ; If B < 176 -> check x

    ld c, b             ; Save calculated Enemy Screen Y low (B) in C (Optimization: avoid stack)


;--- Enemy X-Draw Location -----------------------------------------------------------------------------
    ; Formula: ScreenX = (EnemyWorldX - CameraX) + HardwareOffsetScreenX(8)

    ld a, [de]          ; Enemy X Low
    ld h, a
    inc de              ; DE points now on X High (byte 3)
    ld a, [de]          ; Enemy X High
    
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


; --- GHOSTING CHECK X ---
    ; Same logic: High Byte of difference MUST be 0

    or a                ; Checks if A == 0
    jr nz, .hide_bad_X_enemy      ; If not 0 -> hide
    
; Add Offset +8 (only if High Byte == 0)
    ld a, h
    add 8               ; Add Offset to low byte (Gameboy has a hardware offset we need to add 16 for sprites to appear in screen)
    ld h, a             ; H is now enemy on Screen X low

    
; --- RIGHT BOUNDARY CHECK ---
    ; Screen width 160 + 8 Offset = 168 + Buffer = 176
    ld a, h
    cp 176              ; Screen Width 160 + 8 Offset + 8 Buffer 
    jr nc, .hide_bad_X_enemy

    ld b, h             ; Save Screen X (H) in B (Optimization: H will be overwritten by pop hl)

; --- Write Enemy in OAM --------------------------------------------------------------------------------
    
    ;Sprite Hardware Structure in Shadow OAM:
    ; Byte	Function	            Size	
    ; 0	    Y-Position (Screen)	    1 Byte	
    ; 1	    X-Position (Screen)	    1 Byte	
    ; 2	    Tile ID             	1 Byte	
    ; 3	    Attributes (Flags)	    1 Byte


    ; Optimization: Y is in C, X is in B. No stack pop needed.
    
    pop hl              ; Restore OAM Pointer
    
    ld a, c             ; Y
    ld [hli], a         ; Write Enemy ScreenY low to OAM
    ld a, b             ; X
    ld [hli], a         ; Write Enemy ScreenX low to OAM

    ; --- Load Tile ID from Enemy Struct ---
    ; DE is at Offset 3 (X High). Tile ID is at Offset 15.
    ; Diff = 12.
    
    ; Optimization: Move DE to Tile ID (Offset 15)
    ld a, e
    add 12
    ld e, a
    jr nc, .tile_nc
    inc d
.tile_nc:

    ld a, [de]          ; Load Tile ID
    
    ; SAFETY: Ensure Tile ID is within valid range (0-2)
    cp 3
    jr c, .tile_ok
    xor a               ; Default to Tile 0 if invalid
    .tile_ok:
    ld [wTemp], a             ; Save Base Tile ID in B for animation
    
    ; --- ANIMATION LOGIC ---
    push hl             ; Save OAM Pointer
    
    ld h, d
    ld l, e
    ld bc, OFF_ENEMY_STATE - OFF_ENEMY_GENE_TILE ; -8
    add hl, bc          ; HL = Address of State
    ld a, [hl]          ; Load State Timer
    
    pop hl              ; Restore OAM Pointer

    and %00010000       ; Check Bit 4 (Toggle every 16 frames)
    jr z, .frame_1
    
    ; Frame 2
    ld a, [wTemp]
    add a, GENOME_COUNT
    jr .write_tile
    
.frame_1:
    ld a, [wTemp]             ; Base
    
.write_tile:
    ld [hli], a         ; Write Tile ID
    
    xor a               ; Clear Attributes
    ld [hli], a         ; Write Attribute to OAM and increment hl to be ready for next enemy
    
    ; --- Advance DE to next enemy ---
    ; DE is at Offset 15. Next is at Offset 24 (relative to start).
    ; So we need to add 9 (24 - 15).
    ld a, e
    add 9
    ld e, a
    jr nc, .next_nc
    inc d
.next_nc:
    
    pop bc      ; Restore Loop Counter
    dec c       ; Next enemy

    jp nz, .draw_loop
    ret


; --- Pointer Adjustment to Hide Enemies ----------------------------------------------------------------

; --- We came here from "Enemy is dead status" ---
    .hide_dead_enemy:
    ; DE points to Byte 0 (Y Low).
    ; but .hide expects DE to X High (Byte 3)
    inc de              
    inc de              
    inc de              
    jr .hide

; --- We came here from "EnemyWorldY is outside of screen" ---
    ; DE points to Byte 2
    ; but .hide expects DE to X High (Byte 3)
    .hide_bad_Y_enemy:
    inc de              ; jump X Low -> point on X High
    jr .hide


; --- We came here from "EnemyWordX is outside of screen" ---
    ; DE points to Byte 3 (X High), do nothing  
    .hide_bad_X_enemy:
    ; pop bc removed (Optimization: Y was saved in C, not stack)
    

; --- HIDE Enemy ---------------------------------------------------------------------------------------
    ; To hide a sprite, set Y=0    
    .hide:
    pop hl              ; Restore OAM Pointer
    xor a
    ld [hli], a         ; Y=0 (Hide)
    ld [hli], a         ; X=0
    ld [hli], a         ; Tile=0
    ld [hli], a         ; Attr=0

    ; --- Advance DE to next enemy (From Offset 3) ---
    ; DE is at Offset 3. Next is at Offset 24.
    ; Add 21.
    ld a, e
    add 21
    ld e, a
    jr nc, .hide_nc
    inc d
.hide_nc:

    pop bc      ; Restore Loop Counter
    dec c       ; Next enemy

    jp nz, .draw_loop
    ret




enemy_tile:
; =======================================================================================================
    
enemy_tile_1:
    ; === Blob Frame 1 ===
    dw `00000000
    dw `00033300
    dw `00311130
    dw `03101030
    dw `31131313
    dw `31111113
    dw `31111113
    dw `03333330

enemy_tile_2:
    ; === Bat Frame 1 ===
    dw `00000000
    dw `30000030 
    dw `33000033
    dw `03322330
    dw `00322300  
    dw `00322300
    dw `00033000
    dw `00000000

enemy_tile_3:
    ; === Insect Frame 1 ===
    dw `00333300 
    dw `33000033 
    dw `33000033 
    dw `33333333 
    dw `03111130 
    dw `33111133 
    dw `30333303 
    dw `30000003

enemy_tile_1_b:
    ; === Blob Frame 2 ===
    dw `00000000
    dw `00000000
    dw `00033300
    dw `00311130
    dw `03101030
    dw `31131313
    dw `31111113
    dw `03333330

enemy_tile_2_b:
    ; === Bat Frame 2 ===
    dw `00000000
    dw `03300003 
    dw `33000033
    dw `03322330
    dw `00322300  
    dw `00322300
    dw `00033000
    dw `00000000

enemy_tile_3_b:
    ; === Insect Frame 2 ===
    dw `00333300 
    dw `33000033 
    dw `33000033 
    dw `33333333 
    dw `03111130 
    dw `33111133 
    dw `03333330
    dw `03000030

enemy_tile_end:

enemy_tile_4:
    ; === Robot ===
    dw `00033000  
    dw `03333330
    dw `32111123  
    dw `32111123
    dw `32222223
    dw `03222230
    dw `03000030  
    dw `00000000


; ======================================================================================================
; LOOKUP TABLES
; ======================================================================================================

RespawnDirTable:
    ; Signed offsets for 8 directions (Distance approx 110px)
    ; Order: Y Offset, X Offset
    
    db   0,  110   ; 0 Right
    db -78,   78   ; 1 RightUp
    db -110,   0   ; 2 Up
    db -78,  -78   ; 3 LeftUp
    db   0, -110   ; 4 Left
    db  78,  -78   ; 5 LeftDown
    db  110,   0   ; 6 Down
    db  78,   78   ; 7 RightDown