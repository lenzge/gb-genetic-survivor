

SECTION "RandomCode", ROM0
; Random8
; Returns:
;   A = new pseudo-random value (0–255)
; Uses:
;   modifies A only
; Notes:
;   Uses a simple LFSR (Linear Feedback Shift Register)
;   It takes the old seed, rotates it, and XORs it.
Random8:
; ======================================================================================================    
    push bc               ; Preserve BC register
    ld a, [wRandomSeed]   ; Load current seed
    ld b, a               ; Save copy in B

    ; Rotate left and XOR with bit pattern for better randomness
    rrca                  ; Rotate right through carry
    rrca                  ; Rotate again
    xor b                 ; XOR with original value
    add a, $3D            ; Add prime number to ensure non-zero cycle
    ld [wRandomSeed], a   ; Store new seed
    pop bc                ; Restore BC register
    ret
    
; wRandomSeed must never be 0
Random8_LFSR:
    ld a, [wRandomSeed]
    or a
    jr nz, .nz
    ld a, $A5          ; fallback seed if 0
.nz:
    srl a              ; shift right, LSB -> carry
    jr nc, .no_xor
    xor $B8            ; polynomial mask (one common choice)
.no_xor:
    ld [wRandomSeed], a
    ret


; Random4
; Returns:
;   A = pseudo-random value (0–15)
; Uses:
;   modifies A
Random4:
; ======================================================================================================    
    push bc               ; Preserve BC
    ld b, 4               ; Generate 4 bits
    ld c, 0               ; Accumulator
.loop:
    call Random8          ; Get random byte
    rrca                  ; Move LSB to Carry
    rl c                  ; Shift Carry into C
    dec b                 ; Decrement counter
    jr nz, .loop          ; Loop until 4 bits are gathered

    ld a, c               ; Move result to A
    and $0F               ; Mask result (0-15)
    pop bc                ; Restore BC
    ret


Random16:
; ======================================================================================================    
    call Random8
    ld l, a           ; Low byte
    call Random8
    ld h, a           ; high byte
    ret



SECTION "OAM DMA", ROM0
; DMA Transfer Routine
; RunDMA code must be copied to HRAM (High RAM) at $FF80
; Because initiating a DMA transfer kills access to ROM and WRAM for about 160 microseconds
; The CPU can only read instructions from HRAM
; **Look up Wiki for more Info**
InitDMA:
; ======================================================================================================    
    ld de, RunDMA           ; Source
    ld hl, _HRAM            ; Save destination of our RunDMA function HRAM ($FF80 at the end of OAM)
    ld bc, EndDMA - RunDMA  ; Length
    call memcopy
    ret

    RunDMA:
    ld a, $C0       ; Address to be copied: Shadow OAM ($C000 in OAM) ( $"C0"_00 only High Bit of address neccessary)
    ldh [rDMA], a   ; Writing a start address in rDMA triggers hardcoded DMA transfer 
                    ; --> Now DMA copys the next exact 160bytes to $FE00->$FE9F (save space at near end of OAM)
                    ;   --> In our case: Shadow-OAM($C000 WRAM) byte-to-byte into $FE00->$FE9F OAM       
                    ; --> While CPU runs the save code from _HRAM             
                    ; This takes exactly 160µs 

    ld a, 40        ; So we keep the CPU busy waiting (40 * 4 cycles = 160µs)
    .wait:
    dec a           
    jr nz, .wait    ; The CPU is stuck here while the DMA chip copies sprites
    
    ret
    EndDMA:


        
SECTION "Memory Helper", ROM0
; Fills a memory area with a specific byte value
; @param A: Value to fill
; @param HL: Destination Address
; @param BC: Count (Length)
memfill:
; ======================================================================================================    
    ld [hli], a     ; Write value and increment HL
    dec bc          ; Decrement counter
    
    ; Check if BC == 0
    ld d, a         ; Save A temporarily
    ld a, b
    or c
    jr z, .done     ; If BC is 0, done
    ld a, d         ; Restore A (Value)
    jr memfill      ; Loop
    
    .done:
    ret     
    
    

; Copy bytes from one area to another
; @param de: Source
; @param hl: Destination
; @param bc: Length
memcopy:
; ======================================================================================================    
    ld a, [de]          ; Copy byte from Source
    ld [hli], a         ; Paste to Dest and then Auto-inc HL
    inc de              ; Manually inc DE
    dec bc              ; Decrease counter
    ld a, b             ; Check if BC is zero (16-bit check) (but in two steps because 16bit can't be checked directly)
    or a, c             ; "OR" combines bits: if result is not zero, BC wasn't zero (if one of its non-zero, nz flag is set)
    jr nz, memcopy      ; If not zero, repeat
    
    ret        



SECTION "LCD Helper", ROM0

; We don't know where the drawing beam rLY is when the Game Boy turns on
; We must wait for VBlank (LY >= 144) before turning off the LCD
; to prevent physical damage to the screen hardware
stop_lcd_safe:
; ======================================================================================================
    ; Check if LCD is already off
    ld a, [rLCDC]
    and LCDCF_ON    ; Bit 7 (LCD on/off)
    ret z           ; If zero Flag set --> LCD already off, return!

    ; If LCD on wait for VBlank
    .wait:
    ld a, [rLY]     ; Read current scanline
    cp 144          ; Compare with 144 (start of VBlank) -> sets carry if LY < 144
    jr c, .wait     ; If carry is set, we are still in visible frame, so wait
    
    ; Now it is safe to turn off the LCD
    ; This gives us unlimited VRAM access to load tiles
    xor a
    ld [rLCDC], a
    ret      


/*    
; HELPER: Wait for START button to be pressed
; ======================================================================================================
wait_for_start:
    ld a, [rDIV]        ; Hardware counter in the Game Boy that continuously counts up (0 - 255)
    ld [wRandomSeed], a ; Permanently overwriting wRandsomSeed thousends of times per second
                        ; The moment the player presses START it stops --> "random" seed between 0-255
    
; Check for START button using the Matrix
    ; The gameboy has 8 buttons but only 4 channels to read them,
    ; So it groups them in a matrix: Group1 P14 --> direction buttons
    ;                                Group2 P15 --> action buttons

    ld a, P1F_GET_BTN      ; Select P15 (Action buttons: A, B, Select, Start)
    ld [rP1], a            ; Load P15 in rP1
    ld a, [rP1]            ; Read twice for stable value
    ld a, [rP1]

    cpl                    ; Invert value of rP1 (all 0=1, all 1=0)
    and %0000_1000         ; and compares inverted rP1 with %0000_1000 (3rd bit is the START button) --> START pressed => rP1 -> 3rd bit = 0 -> cpl 0=1
                           ;                                                                             START pressed => rP1 -> %0000_1000                               
    jr z, wait_for_start   ; If Zero flag is set(rP1 != %0000_1000) keep waiting (Start not pressed)
    
    ld a, P1F_GET_NONE     ; Reset rP1, Deselect buttons
    ld [rP1], a

    ret
*/