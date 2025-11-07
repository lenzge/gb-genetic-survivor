INCLUDE "hardware.inc"
INCLUDE "constants.inc"
INCLUDE "memory.asm"
INCLUDE "utils.asm"
INCLUDE "enemies.asm"

SECTION "Header", ROM0[$0100]

    jp EntryPoint
    ds $150 - @, 0 ; Make room for the header


SECTION "Main", ROM0[$0150]

EntryPoint:
    ; --- Wait until current frame ends ---
.wait_vblank:
    ld a, [rLY] ; Read current scanline
    cp 144 ; Compare with 144 (start of VBlank) -> sets carry if LY < 144
    jr c, .wait_vblank ; If carry is set, we are still in visible frame, so wait

    ; --- LCD off for safe initialization ---
    ld a, 0 
    ld [rLCDC], a

    ; --- Initialize random seed ---
    ; Use the DIV register for better randomness (it increments at 16384 Hz)
    ld a, [rDIV]
    or a              ; Check if it's zero
    jr nz, .seed_ok   ; If not zero, use it
    ld a, $B7         ; If zero, use a non-zero default
.seed_ok:
    ld [wRandomSeed], a

    call initEnemies

    ; --- LCD on ---
    ld a, LCDCF_ON | LCDCF_BGON | LCDCF_OBJON ; constants : turn on LCD (bit 7) and background (bit 0) and object (bit 1) | bitwise OR
    ld [rLCDC], a ; LCD Control Register

    ; --- Set palettes ---
    ld a, %11100100 ; set color palette
    ld [rBGP], a ; Background Palette register
    ld a, %11100100
    ld [rOBP0], a ; Object Palette register     

MainLoop:
    ; Wait for start of VBlank (new frame)
.wait_vblank2:
    ld a, [rLY]
    cp 144
    jr c, .wait_vblank2

    call UpdateEnemies   ; Enemy logic
    jp MainLoop          ; Infinite loop


; Functions