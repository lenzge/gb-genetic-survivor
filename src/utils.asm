SECTION "RandomCode", ROM0

;---------------------------------------
; Random8
; Returns:
;   A = new pseudo-random value (0–255)
; Uses:
;   modifies A only
; Notes:
;   Uses a simple LFSR (Linear Feedback Shift Register)
;---------------------------------------
Random8:
    push bc              ; Preserve BC register
    ld a, [wRandomSeed]   ; Load current seed
    ld b, a               ; Save copy in B
    ; Rotate left and XOR with bit pattern for better randomness
    rrca                  ; Rotate right through carry
    rrca                  ; Rotate again
    xor b                 ; XOR with original value
    add a, $3D            ; Add prime number to ensure non-zero cycle
    ld [wRandomSeed], a   ; Store new seed
    pop bc               ; Restore BC register
    ret


;---------------------------------------
; Random4
; Returns:
;   A = pseudo-random value (0–15)
; Uses:
;   modifies A
;---------------------------------------
Random4:
    call Random8
    and $0F          ; keep only lower 4 bits
    ret

