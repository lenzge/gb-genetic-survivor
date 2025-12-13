SECTION "GenomeCode", ROM0

; ======================================================================================================
; init_genomes
; Initializes ALL genomes in the wGenomeData block with random values.
;
; Input: None
; Output: None
; ======================================================================================================
init_genomes:
    ld de, wGenomeData      ; Start of Genome Data
    ld b, GENOME_COUNT       ; Loop Counter

.genome_loop:
    push bc                 ; Save Loop Counter

    ; --- Gene 0: AI Type ---
    call Random4            ; Random 0-15
    ld [de], a
    inc de                  ; DE -> Offset 1 (Speed)

    ; --- POINT DISTRIBUTION SYSTEM (Total 8 Points) ---
    ; Speed (0-3), HP (0-3), Damage (0-7)
    
    ; 1. Speed Points (0-3)
    call Random4
    and 3
    ld b, a                 ; B = Speed Points
    
    ; 2. HP Points (0-3)
    call Random4
    and 3
    ld c, a                 ; C = HP Points
    
    ; 3. Damage Points (Rest)
    ld a, 8
    sub b
    sub c
    ; Check for Overflow
    cp 8
    jr nz, .dist_ok
    
    ; Fix: Damage=7, Speed=1
    ld a, 7
    inc b
    
    .dist_ok:
    push af                 ; Save Damage Points

    ; --- Gene 1: Speed (TABLE LOOKUP) ---
    push bc                 ; Save Speed(B) and HP(C)
    
    ld hl, EnemySpeedTable
    ld a, b                 ; Load Index
    ld c, a
    ld b, 0
    add hl, bc              ; HL = Table + Index
    ld a, [hl]              ; Load Wait Frames
    
    pop bc                  ; Restore Speed(B) and HP(C)
    
    ld [de], a              ; Store Speed
    inc de                  ; DE -> Offset 2 (Max HP)

    ; --- Gene 2: Max HP ---
    ; Formula: 128 + (Points * 32)
    ld a, c
    sla a
    sla a
    sla a
    sla a
    sla a                   ; A = Points * 32
    add 128                 ; Base HP
    
    ld [de], a              ; Store Max HP
    inc de                  ; DE -> Offset 3 (Damage)
    
    ; --- Gene 3: Damage ---   
    pop af                  ; A = Damage Points
    add 8                   ; Base Damage 8
    
    ld [de], a
    inc de                  ; DE -> Offset 4 (Param A)
    
    ; --- Gene 4, 5, 6: Params ---
    call Random8
    ld [de], a
    inc de
    
    call Random8
    ld [de], a
    inc de
    
    call Random8
    ld [de], a
    inc de                  ; DE -> Offset 7 (Tile ID)

    ; --- Gene 7: Tile ID ---
    ; We assign a unique Tile ID to each Genome based on its index.
    ; Loop counter B goes 3 -> 2 -> 1.
    ; We want IDs 0, 1, 2.
    
    pop bc                  ; Restore Loop Counter
    
    ld a, GENOME_COUNT
    sub b                   ; A = 3 - B (0, 1, 2)
    ; No shift needed for contiguous 8x8 tiles
    ld [de], a
    inc de                  ; DE -> Offset 8 (Fitness Sum)

    ; --- Init Fitness Data (Sum & Count) ---
    xor a
    ld [de], a              ; Sum Low
    inc de
    ld [de], a              ; Sum High
    inc de
    ld [de], a              ; Count
    inc de                  ; DE -> Next Genome Start

    dec b
    jp nz, .genome_loop
    
    ret


; NEW: Speed = Frames to WAIT between moves
; Table maps Random Index (0-3) to Wait Frames
; 0 -> Slowest (High wait time)
; 3 -> Fastest (Low wait time)
EnemySpeedTable:
; =======================================================================================================    
    db 6    ; Index 0: Slowest (Wait 6 frames)
    db 4    ; Index 1: Slow    (Wait 4 frames)
    db 3    ; Index 2: Fast    (Wait 3 frames)
    db 2    ; Index 3: Fastest (Wait 2 frames)
