SECTION "GenomeCode", ROM0

; ======================================================================================================
; init_genomes
; Initializes ALL genomes in the wGenomeData block with random values.
;
; Input: None
; Output: None
; ======================================================================================================
init_genomes:
    ld de, wGenomeData       ; Start of Genome Data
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

    ; --- Gene 1: Speed (RAW POINTS) ---
    ld a, b                 ; Load Speed Points (0-3)
    ld [de], a              ; Store Speed Points
    inc de                  ; DE -> Offset 2 (Max HP)

    ; --- Gene 2: Max HP (RAW POINTS) ---
    ld a, c                 ; Load HP Points (0-3)
    ld [de], a              ; Store HP Points
    inc de                  ; DE -> Offset 3 (Damage)
    
    ; --- Gene 3: Damage (RAW POINTS) ---   
    pop af                  ; A = Damage Points (0-7)
    ld [de], a              ; Store Damage Points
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
    inc de                  ; DE -> Offset 8 (Fitness Count)

    ; --- Init Fitness Data (Count & Sum) ---
    xor a
    ld [de], a              ; Count
    inc de
    ld [de], a              ; Sum Low
    inc de
    ld [de], a              ; Sum High
    inc de                  ; DE -> Next Genome Start

    dec b
    jp nz, .genome_loop
    
    ret
