SECTION "GenomeCode", ROM0

; ======================================================================================================
; init_genomes
; Initializes ALL genomes in the wGenomeData block.
; 1. Iterates through each Family.
; 2. Generates a random "Leader" for the first slot of the family.
; 3. Copies and mutates the Leader into the remaining slots of the family.
; ======================================================================================================
init_genomes:
    ld de, wGenomeData       ; Start of Genome Data
    
    ld a, GENOME_FAMILY_COUNT
    ld [wTemp], a            ; Family Counter (Outer Loop)
    
    xor a
    ld [wTemp2], a          ; Current Family Index (0, 1, 2...) starting at 0

    xor a
    ld [wTemp3], a          ; Index Counter

.family_loop:
    push de                  ; Save Current Family Start (Dest for Leader)
    
    ; --- 1. Generate Leader (Random) ---
    ; We fill the genome at DE with random data
    
    ; --- Gene 0: Genome Index ---
    ld a, [wTemp3]          ; Load current index
    ld [de], a
    inc a
    ld [wTemp3], a          ; Increment index for next Genome
    inc de                  ; DE -> Offset 1 (Speed)

    ; --- POINT DISTRIBUTION SYSTEM (Total 8 Points) ---
    ; Speed(0-3), HP(0-3), Damage(0-7)
    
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
    ; Tile ID = Current Family Index
    ld a, [wTemp2]
    ld [de], a
    inc de                  ; DE -> Offset 8 (Fitness Count)

    ; --- Init Fitness Data (Count & Sum) ---
    xor a
    ld [de], a              ; Count
    inc de
    ld [de], a              ; Sum Low
    inc de
    ld [de], a              ; Sum High
    inc de                  ; DE -> Offset 11 (Next Genome Start / Start of Member 2)

    ; --- Leader Done. Pointer DE is now at Member 2 ---
    
    pop hl                  ; Restore Family Start (Pointer to Member 1 / Leader)
    
    ; --- 2. Generate Mutants ---
    ld a, GENOME_MEMBER_COUNT
    dec a
    jr z, .next_family      ; Skip if only 1 member (Leader is enough)
    
    ld b, a                 ; Inner Loop Counter (Mutants to create)
    
.mutant_loop:
    push bc                 ; Save Inner Counter
    push de                 ; Save Destination (Mutant Start)
    push hl                 ; Save Source (Leader Start)
    
    ; --- Inline Copy Leader(HL) to Mutant(DE) ---
    ; Note: HL and DE will advance during copy, so we must restore them for mutation logic
    ld c, GENOME_STRUCT_SIZE
.copy_leader:
    ld a, [hli]
    ld [de], a
    inc de
    dec c
    jr nz, .copy_leader
    
    ; Restore Pointers for Mutation Logic
    pop hl                  ; Restore Leader Start. Stack: [BC] [DE]
    pop de                  ; Restore Mutant Start. Stack: [BC]

    ; --- Set Correct Genome Index for Mutant ---
    ld a, [wTemp3]          ; Load current index
    ld [de], a              ; Overwrite Offset 0 (Index)
    inc a 
    ld [wTemp3], a          ; Increment index for next Genome
    
    ; Save Pointers again because Mutation/Advances need them protected/restored
    push de                 ; Save Mutant Start
    push hl                 ; Save Leader Start (Just to keep stack aligned with logic flow, though we don't strictly need HL for mutation)
    
    ; --- Mutate Mutant (at DE) ---
    call _apply_mutation_to_de
    
    ; --- Reset Fitness of Mutant ---
    ; (Mutation might preserve fitness or leave garbage)
    ld hl, OFF_GENOME_FITNESS_COUNT
    add hl, de
    xor a
    ld [hli], a             ; Count = 0
    ld [hli], a             ; Sum Low = 0
    ld [hl], a              ; Sum High = 0
    
    pop hl                  ; Restore Leader Start
    pop de                  ; Restore Mutant Start
    pop bc                  ; Restore Inner Counter
    
    ; --- Advance DE to next member ---
    ; DE = DE + GENOME_STRUCT_SIZE
    push hl                 ; Save HL (Leader) because we use HL for math
    ld hl, GENOME_STRUCT_SIZE
    add hl, de
    ld d, h
    ld e, l
    pop hl                  ; Restore HL (Leader)
    
    dec b
    jp nz, .mutant_loop
    
.next_family:
    ; Loop Control
    ld a, [wTemp2]
    inc a
    ld [wTemp2], a         ; Increment Family Index
    
    ld a, [wTemp]
    dec a
    ld [wTemp], a
    jp z, .done

    ; DE is already pointing to start of next family 
    ; (because it advanced after last member)
    jp .family_loop

.done:
    ret

; ======================================================================================================
; evaluate_generation
; Finds the genome with the highest fitness inside a family and moves it to the first slot of the family.
; The rest of the genomes are effectively discarded (ignored).
; ======================================================================================================
evaluate_generation:
    ld de, wGenomeData       ; DE = Start of current family

    ld a, GENOME_FAMILY_COUNT
    ld [wTemp], a            ; Outer Loop Counter (Families)

.family_loop:
    push de                  ; Save FAMILY START (for final copy destination & reset)
    
    ; --- Init Best with First Member of Family ---
    ld h, d
    ld l, e                  ; HL = Best Genome Pointer
    
    ; Load Fitness of first member into BC for comparison
    push de
    push hl
    ld bc, OFF_GENOME_FITNESS_SUM
    add hl, bc
    ld a, [hli]              ; Low
    ld b, [hl]               ; High
    ld c, a                  ; BC = Best Fitness (High=B, Low=C)
    pop hl
    pop de                   ; Restore Current pointer (to start of family)
    
    ; --- Inner Loop Setup ---
    ld a, GENOME_MEMBER_COUNT
    ld [wTemp2], a            ; Save Inner Loop Counter to wTemp2

.member_loop:
    ; DE = Current Member Pointer, HL = Best Member Pointer, BC = Best Fitness
    
    ; 1. Get Fitness of Current Member (DE)
    push bc                  ; Save Best Fitness
    push hl                  ; Save Best Ptr
    
    ld hl, OFF_GENOME_FITNESS_SUM
    add hl, de
    ld a, [hli]              ; Fitness Low
    ld b, [hl]               ; Fitness High
    ld c, a                  ; BC = Current Fitness
    
    ; 2. Compare Current(BC) vs Best(Stack)
    ld hl, sp+2              ; Point to Saved Best Fitness
    ld a, [hli]              ; A = Best Low
    ld h, [hl]               ; H = Best High
    ld l, a                  ; L = Best Low -> HL = Best Fitness
    
    ; Compare BC (Current) with HL (Best)
    ld a, b
    cp h
    jr c, .not_better        ; Current < Best
    jr nz, .is_better        ; Current > Best
    ld a, c
    cp l
    jr c, .not_better
    jr z, .not_better        ; Equal
    
.is_better:
    ; Current is better!
    pop hl                   ; Discard Old Best Ptr
    pop af                   ; Discard Old Best Fit
    ld h, d
    ld l, e                  ; New Best Ptr = DE
    jr .next_member

.not_better:
    pop hl                   ; Restore Best Ptr
    pop bc                   ; Restore Best Fit
    
.next_member:
    ; Advance Current Ptr (DE)
    push hl
    push bc
    ld hl, GENOME_STRUCT_SIZE
    add hl, de
    ld d, h
    ld e, l
    pop bc
    pop hl
    
    ; Loop Control
    ld a, [wTemp2]      ; Inner Counter
    dec a
    ld [wTemp2], a
    jr nz, .member_loop
    
    ; --- Found Best in Family (HL) ---
    pop de      ; DE = Family Start (Dest)
    push de     ; Save Family Start AGAIN (for reset and next loop)

    ; Check if Best (HL) is already at Family Start (DE)
    ld a, h
    cp d
    jr nz, .do_copy_best
    ld a, l
    cp e
    jr z, .reset_family_fitness
    
.do_copy_best:
    push de ; Save Dest (for reset)
    ld b, GENOME_STRUCT_SIZE
.copy_loop_manual:
    ld a, [hli]
    ld [de], a
    inc de
    dec b
    jr nz, .copy_loop_manual
    pop de ; Restore Dest (Family Start)

.reset_family_fitness:
    ; Reset Fitness of the First Slot (Family Start)
    ld hl, OFF_GENOME_FITNESS_COUNT
    add hl, de
    xor a
    ld [hli], a             ; Count = 0
    ld [hli], a             ; Sum Low = 0
    ld [hl], a              ; Sum High = 0

    ; Advance to Next Family
    pop de                  ; DE = Current Family Start
    ld hl, GENOME_MEMBER_COUNT * GENOME_STRUCT_SIZE
    add hl, de
    ld d, h
    ld e, l                 ; DE = Next Family Start
    
    ld a, [wTemp]
    dec a
    ld [wTemp], a
    jp nz, .family_loop
    
    ret

; ======================================================================================================
; mutate_genome
; Takes the best genome (at wGenomeData) and creates mutated copies
; in the remaining slots.
; ======================================================================================================
; ======================================================================================================
; mutate_genome
; Mutates the N-1 members of each family, basing them on the 1st member (Leader).
; ======================================================================================================
mutate_genome:
    ld hl, wGenomeData       ; HL = Source (Leader of Family 0)
    
    ld a, GENOME_FAMILY_COUNT
    ld [wTemp], a            ; Outer Loop Counter
    
    xor a
    ld [wTemp3], a          ; Reset Global Index Counter

.family_loop:
    ; --- Normalize Leader Index ---
    ; Ensure Leader has correct sequential index (0, 4, 8, 12)
    ld a, [wTemp3]
    ld [hl], a              ; Set Index at Offset 0
    inc a
    ld [wTemp3], a          ; Increment for next slot
    
    push hl                  ; Save Family Leader (Source)
    
    ld a, GENOME_MEMBER_COUNT
    dec a 
    jp z, .next_family       ; If members=1, no mutants needed
    
    ld [wTemp2], a                  ; Inner Loop Counter (Mutants to create)
    
    ; Setup DE to point to First Mutant (HL + StructSize)
    ld de, GENOME_STRUCT_SIZE
    add hl, de
    ld d, h
    ld e, l
    
    pop hl                   ; Restore Leader
    push hl                  ; Save Source (Leader)
    
    ; HL = Leader (Source)
    ; DE = Mutant (Dest)
    
.mutant_loop:
    push de                  ; Save Mutant Ptr
    push hl                  ; Save Leader Ptr

    ; --- 1. Copy Leader (HL) to Mutant (DE) ---
    ld c, GENOME_STRUCT_SIZE
.copy_loop:
    ld a, [hli]
    ld [de], a
    inc de
    dec c
    jr nz, .copy_loop
    
    ; --- 2. Apply Mutation ---
    pop hl ; Leader
    pop de ; Mutant (Start)
    
    push hl 
    push de 
    
    call _apply_mutation_to_de
    
    ; --- Fix Mutant Index ---
    ; Mutation copied Leader's index. We must overwrite it with correct unique index.
    ld a, [wTemp3]
    ld [de], a              ; Set Index at Offset 0
    inc a
    ld [wTemp3], a          ; Increment for next slot

    ; --- 3. Reset Fitness ---
    ; DE points to Mutant (Start)
    ld hl, OFF_GENOME_FITNESS_COUNT
    add hl, de
    xor a
    ld [hli], a
    ld [hli], a
    ld [hl], a
    
    pop de ; Mutant
    pop hl ; Leader
    
    ; Advance DE to next member slot
    push hl
    ld hl, GENOME_STRUCT_SIZE
    add hl, de
    ld d, h
    ld e, l
    pop hl
    
    ld a, [wTemp2]
    dec a               ; Decrease Inner Counter
    ld [wTemp2], a
    jp nz, .mutant_loop
    
.next_family:
    pop hl                  ; Restore Current Family Start
    
    ; Advance HL to Next Family
    ld de, GENOME_MEMBER_COUNT * GENOME_STRUCT_SIZE
    add hl, de
    ; HL = Next Family Start
    
    ld a, [wTemp]
    dec a
    ld [wTemp], a
    jp nz, .family_loop
    
    ret


; ----------------------------------------------------------------------
; Helper: Mutates the genome at DE
; ----------------------------------------------------------------------
_apply_mutation_to_de:
    call Random8

    bit 7, a        ; 50% chance to mutate stats vs params
    jr nz, .mutate_params
    
    ; --- SAFETY BREAKER (Stack Counter) ---
    ld a, 20
    push af                 ; Push retry counter. Stack: [Counter] [Ret]

.mutate_stats:
    pop af                  ; Get counter
    dec a
    jr z, .abort_clean      ; If 0, abort (Stack is clean 20->19...->0)
    push af                 ; Save counter back
    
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
    
    cp b
    jr z, .mutate_stats     ; Retry if same
    
    ld c, a                 ; Store Stat to DEC index in C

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
    pop de                  ; Restore Genome Start (from INC)
    push de                 ; Save again (for DEC)
    add hl, de              ; HL = Address of Stat to DEC
    
    ld a, [hl]
    sub 1
    jr c, .stat_mutation_fail_dec ; Underflow
    
    ld [hl], a
    
    pop de                  ; Restore Genome Start (from DEC)
    pop af                  ; CLEAN STACK: Remove Retry Counter
    ret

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

.abort_clean:
    ; Stack is clean (pop af happened before dec a)
    ret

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
    ret

.force_dec:
    dec [hl]
    ret
