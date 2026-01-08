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
    call Random4
    and 3
    ld [de], a
    inc de
    
    call Random4
    and 3
    ld [de], a
    inc de
    
    call Random4
    and 3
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

; ======================================================================================================
; evaluate_generation
; Finds the genome with the highest fitness and moves it to the first slot.
; The rest of the genomes are effectively discarded (ignored).
; ======================================================================================================
evaluate_generation:
    ; Initialize
    ld de, wGenomeData       ; DE = Current Genome Pointer
    ld hl, wGenomeData       ; HL = Best Genome Pointer
    ld bc, 0                 ; BC = Best Fitness (B=High, C=Low)
    
    ld a, GENOME_COUNT
    ld [wTemp], a            ; Loop Counter

.loop:
    ; --- Read Fitness of Current Genome (DE) ---
    push hl                  ; Save Best Genome Pointer
    push bc                  ; Save Best Fitness
    
    push de                  ; Save Current Genome Pointer
    ld hl, OFF_GENOME_FITNESS_SUM
    add hl, de
    ld a, [hli]              ; A = Low Byte
    ld b, [hl]               ; B = High Byte
    ld c, a                  ; C = Low Byte
    pop de                   ; Restore Current Genome Pointer
    
    ; Now BC = Current Fitness
    
    ; --- Compare with Best Fitness ---
    ; Stack Top: Best Fitness (Old)
    ; Stack+2: Best Genome Pointer (Old)
    
    pop hl                   ; HL = Best Fitness (Old)
    
    ; Compare BC (Current) with HL (Best)
    ; Compare High Bytes
    ld a, b
    cp h
    jr c, .not_better        ; Current < Best
    jr nz, .is_better        ; Current > Best
    
    ; Compare Low Bytes
    ld a, c
    cp l
    jr c, .not_better        ; Current < Best
    jr z, .not_better        ; Equal
    
.is_better:
    ; Current (BC) is the new Best Fitness
    ; DE is the new Best Genome Pointer
    
    pop hl                   ; Remove Old Best Genome Pointer from stack
    
    ; Update Best Genome Pointer to DE
    ld h, d
    ld l, e
    
    ; BC is already updated to new fitness
    jr .next_genome

.not_better:
    ; Restore Best Fitness from HL to BC
    ld b, h
    ld c, l
    
    ; Restore Best Genome Pointer from stack
    pop hl
    
.next_genome:
    ; Advance DE to next genome
    push hl                  ; Save Best Genome Pointer (HL)
    ld hl, GENOME_STRUCT_SIZE
    add hl, de
    ld d, h
    ld e, l
    pop hl                   ; Restore Best Genome Pointer
    
    ; Decrement Loop Counter
    ld a, [wTemp]
    dec a
    ld [wTemp], a
    jr nz, .loop
    
    ; --- End of Loop ---
    ; HL = Pointer to the Best Genome
    ; wGenomeData = Pointer to the First Genome
    
    ; Check if Best Genome is already at the start
    ld de, wGenomeData
    ld a, h
    cp d
    jr nz, .copy_best
    ld a, l
    cp e
    jr z, .reset_fitness     ; If HL == wGenomeData, skip copy but reset fitness
    
.copy_best:
    ; Copy GENOME_STRUCT_SIZE bytes from HL (Best) to DE (Start)
    ld b, GENOME_STRUCT_SIZE
.copy_loop:
    ld a, [hli]
    ld [de], a
    inc de
    dec b
    jr nz, .copy_loop

.reset_fitness:
    ; Reset Fitness of the Best Genome (now at wGenomeData)
    ld hl, wGenomeData + OFF_GENOME_FITNESS_COUNT
    xor a
    ld [hli], a             ; Count = 0
    ld [hli], a             ; Sum Low = 0
    ld [hl], a              ; Sum High = 0
    
    ret

; ======================================================================================================
; mutate_genome
; Takes the best genome (at wGenomeData) and creates mutated copies
; in the remaining slots.
; ======================================================================================================
mutate_genome:
    ld a, GENOME_COUNT
    dec a
    ret z                   ; If only 1 genome, nothing to do
    
    ld b, a                 ; Loop Counter (GENOME_COUNT - 1)
    ld de, wGenomeData + GENOME_STRUCT_SIZE ; Destination (2nd Genome)

    ; --- Setup Tile ID Logic ---
    ; Store Winner's Tile ID in wTemp
    ld a, [wGenomeData + OFF_GENOME_GENE_TILE]
    ld [wTemp], a
    
    ; Initialize Candidate Tile ID in C
    ld c, 0

.mutate_loop:
    push bc                 ; Save Loop Counter (B) and Candidate ID (C)
    push de                 ; Save Destination Pointer

    ; --- 1. Copy Best Genome to Current Slot ---
    ld hl, wGenomeData      ; Source (Best Genome)
    ld b, GENOME_STRUCT_SIZE
    
.copy_loop:
    ld a, [hli]
    ld [de], a
    inc de
    dec b
    jr nz, .copy_loop
    
    pop de                  ; Restore Start of Current Genome
    push de                 ; Save it again for next iteration logic
    
    ; --- 2. Mutate ---
    call Random8
    
    ; 1/8 Chance for AI Type Mutation
    push af
    and 7
    jr z, .mutate_ai_type
    pop af

    bit 7, a
    jr nz, .mutate_params
    
.mutate_stats:
    ; Pick Stat to INC (0=Speed, 1=HP, 2=Damage)
    call Random4
    and 3
    cp 3
    jr z, .mutate_stats     ; Retry
    ld b, a                 ; B = Stat to INC index
    
    ; Pick Stat to DEC
    call Random4
    and 3
    cp 3
    jr z, .mutate_stats     ; Retry
    ld c, a                 ; C = Stat to DEC index
    
    cp b
    jr z, .mutate_stats     ; Retry if same
    
    ; --- Apply INC ---
    push de                 ; Save Genome Start
    
    ld a, b
    add a, OFF_GENOME_GENE_SPEED
    ld l, a
    ld h, 0
    add hl, de              ; HL = Address of Stat to INC
    
    ld a, [hl]
    inc a
    
    ; Check Max Bounds
    push af
    ld a, b
    cp 2
    jr z, .check_damage_max
    
    ; Speed/HP Max 3
    pop af
    cp 4
    jr nc, .stat_mutation_fail
    jr .store_inc
    
.check_damage_max:
    pop af
    cp 8
    jr nc, .stat_mutation_fail

.store_inc:
    ld [hl], a
    
    ; --- Apply DEC ---
    ld a, c
    add a, OFF_GENOME_GENE_SPEED
    ld l, a
    ld h, 0
    pop de                  ; Restore Genome Start
    push de                 ; Save again
    add hl, de              ; HL = Address of Stat to DEC
    
    ld a, [hl]
    sub 1
    jr c, .stat_mutation_fail_dec ; Underflow
    
    ld [hl], a
    
    pop de                  ; Restore Genome Start
    jr .mutation_done

.stat_mutation_fail:
    pop de                  ; Restore Genome Start
    jr .mutate_stats        ; Retry
    
.stat_mutation_fail_dec:
    ; Revert INC
    pop de                  ; Restore Genome Start
    push de
    
    ld a, b
    add a, OFF_GENOME_GENE_SPEED
    ld l, a
    ld h, 0
    add hl, de
    ld a, [hl]
    dec a
    ld [hl], a
    
    pop de
    jr .mutate_stats        ; Retry

.mutate_ai_type:
    pop af                  ; Clean stack
.mutate_ai_type_loop:
    call Random4            ; Get random 0-15
    ld b, a
    
    ld hl, OFF_GENOME_GENE_TYPE
    add hl, de
    ld a, [hl]
    cp b
    jr z, .mutate_ai_type_loop ; Ensure change
    
    ld [hl], b
    jr .mutation_done

.mutate_params:
    ; Mutate A, B, or C
    call Random4
    and 3
    cp 3
    jr z, .mutate_params
    
    add a, OFF_GENOME_GENE_A
    ld l, a
    ld h, 0
    add hl, de
    
    ld a, [hl]              ; Load current value
    
    ; Check bounds
    and a                   ; Check if 0
    jr z, .force_inc
    cp 3                    ; Check if 3
    jr z, .force_dec
    
    ; Randomly decide inc or dec
    call Random4
    bit 0, a
    jr nz, .force_dec
    
.force_inc:
    inc [hl]
    jr .mutation_done

.force_dec:
    dec [hl]
    
.mutation_done:
    ; --- 3. Reset Fitness ---
    ld hl, OFF_GENOME_FITNESS_COUNT
    add hl, de
    xor a
    ld [hli], a             ; Count
    ld [hli], a             ; Sum Low
    ld [hl], a              ; Sum High
    
    ; --- 4. Assign Unique Tile ID ---
    pop de                  ; Restore Start
    pop bc                  ; Restore Loop Counter (B) and Candidate ID (C)
    
    ; Find next valid Tile ID (Skip Winner's ID)
    ld a, [wTemp]           ; Winner ID
    cp c
    jr nz, .id_ok
    inc c                   ; Skip Winner ID
.id_ok:
    ld a, c
    inc c                   ; Prepare for next mutant
    
    ; Store Tile ID
    push hl
    ld hl, OFF_GENOME_GENE_TILE
    add hl, de
    ld [hl], a
    pop hl
    
    ; Advance DE to next genome
    ld hl, GENOME_STRUCT_SIZE
    add hl, de
    ld d, h
    ld e, l
    
    dec b
    jp nz, .mutate_loop
    
    ret
