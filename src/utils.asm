

SECTION "RandomCode", ROM0

;---------------------------------------
; Random8
; Returns:
;   A = new pseudo-random value (0–255)
; Uses:
;   modifies A only
; Notes:
;   Uses a simple LFSR (Linear Feedback Shift Register)
;   It takes the old seed, rotates it, and XORs it.
;---------------------------------------
Random8:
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


;---------------------------------------
; Random4
; Returns:
;   A = pseudo-random value (0–15)
; Uses:
;   modifies A
;---------------------------------------
Random4:
    call Random8
    and $0F          ; Mask upper 4 bits (keep only 0-15)
    ret


Random16:
    call Random8
    ld l, a           ; Low byte
    call Random8
    ld h, a           ; high byte
    ret


SECTION "OAM DMA", ROM0

; --- DMA Transfer Routine ---
; This code must be copied to HRAM (High RAM) at $FF80
; Because initiating a DMA transfer kills access to ROM and WRAM for about 160 microseconds
; The CPU can only read instructions from HRAM
; **Look up Wiki for more Info**
InitDMA:
    ld de, RunDMA           ; Source in ROM
    ld hl, $FF80            ; Destination in HRAM
    ld bc, EndDMA - RunDMA  ; Length
    call memcopy
    ret

RunDMA:
    ld a, $C0       ; $C0 = High byte of source address ($C000 - Shadow OAM)
    ldh [rDMA], a   ; Write to DMA register to start transfer
    ld a, 40        ; Delay counter (160ms) (waiting time (40 * 4 cycles))
    .wait:
    dec a           ; Busy wait loop
    jr nz, .wait    ; The CPU is stuck here while the DMA chip copies sprites
    ret
    EndDMA: