INCLUDE "hardware.inc"
INCLUDE "constants.inc"
INCLUDE "memory.asm"
INCLUDE "utils.asm"
INCLUDE "audio.asm"
INCLUDE "text_engine.asm"
INCLUDE "graphics.asm"
INCLUDE "genomes.asm"
INCLUDE "enemies.asm"
INCLUDE "player.asm"
INCLUDE "camera.asm"
INCLUDE "weapon.asm"
INCLUDE "title_screen_state.asm"
INCLUDE "upgrade_state.asm"
INCLUDE "gameplay_state.asm"
INCLUDE "leaderboard_state.asm"


; ======================================================================================================
; INTERRUPT VECTORS
; ======================================================================================================

; --- VBlank Interrupt Vector ($0040) ---
; The Game Boy hardware automatically jumps to this address 
; every time the VBlank phase starts (approx. 59.7 times per second).
SECTION "VBlank Interrupt", ROM0[$0040]
    jp VBlankHandler



; ======================================================================================================
; CARTRIDGE HEADER
; ======================================================================================================
SECTION "Header", ROM0[$0100]

    jp entry_point

    ; Padding until $0147 
    ds $147 - @, 0 

    ; Cartridge Configuration
    db $03          ; $0147: Cartridge Type (MBC1 + RAM + BATTERY)
    db $00          ; $0148: ROM Size (0 = 32KB, Standard)
    db $02          ; $0149: RAM Size (2 = 8KB)

    ; Padding until $0150 
    ds $150 - @, 0


; ======================================================================================================
; PROGRAM ENTRY POINT
; ======================================================================================================
entry_point:

    ; --- 1. Init Stack Pointer (CRITICAL) ---
    ; The Stack Pointer (SP) determines where 'push', 'pop', 'call', and 'ret' store data.
    ; We set it to the top of WRAM ($E000). The stack grows downwards.
    ; Without this, any subroutine call would crash the game immediately.
    ld sp, $E000


    ; --- 2. Setup DMA Transfer ---
    ; We cannot write to OAM (Sprite Memory) directly during gameplay.
    ; We must use a DMA transfer routine. This routine MUST run from HRAM (High RAM),
    ; because the ROM/WRAM is inaccessible during the transfer.
    call InitDMA


    ; --- 3. Initialize Memory & Subsystems ---
    
    ; Highscore / Save Memory
    ; Checks if the SRAM contains valid data ("Magic Byte"). If not, it formats it.
    call init_highscore_memory

    ; Audio Driver
    ; Resets sound registers and prepares the engine.
    call init_audio


    ; --- 4. Enable VBlank Interrupt (THE HEARTBEAT) ---
    ; We need the VBlank interrupt for two reasons:
    ; 1. Music Stability: To play music at a constant speed regardless of game lag.
    ; 2. Power Saving: To use the 'halt' instruction, which waits for this interrupt.
    
    ld a, IEF_VBLANK
    ldh [rIE], a    ; Write to Interrupt Enable Register (Enable VBlank bit)
    ei              ; Enable Global Interrupts (Master Switch ON)


    ; --- 5. Start Game State ---
    ld a, STATE_TITLE_SCREEN
    ld [wGameState], a

    call init_title_screen


    ; --- 6. Init Input Variables ---
    xor a           
    ld [wCurKeys], a
    ld [wNewKeys], a    



; ======================================================================================================
; MAIN GAME LOOP
; ======================================================================================================
main_loop:
    
    ; --- Read Input ---
    ; Updates wCurKeys and wNewKeys. 
    ; Must be called once per frame before state updates.
    call update_keys

    ; --- State Machine ---
    ; Check the current Game State ID and jump to the corresponding logic.
    ld a, [wGameState]

    cp STATE_TITLE_SCREEN
    jr z, .run_title_state

    cp STATE_GAMEPLAY
    jr z, .run_gameplay_state

    cp STATE_UPGRADE_SCREEN
    jr z, .run_upgrade_state

    cp STATE_NAME_ENTRY
    jr z, .run_name_entry_state

    cp STATE_LEADERBOARD
    jr z, .run_leaderboard_state

    jr main_loop                ; Fallback (Safety Loop)


    ; --- STATE: Title Screen ---
.run_title_state:
    call update_title_screen
    jr main_loop


    ; --- STATE: Gameplay ---
.run_gameplay_state:
    call update_gameplay_state
    jr main_loop


    ; --- STATE: Upgrade Screen ---
.run_upgrade_state:
    call update_upgrade_state
    jr main_loop

    ; --- STATE: Name Entry ---
.run_name_entry_state:
    call update_name_entry
    jr main_loop

    ; --- STATE: Leaderboard ---
.run_leaderboard_state:
    call update_leaderboard
    jr main_loop



; ======================================================================================================
; INTERRUPT HANDLERS
; ======================================================================================================

VBlankHandler:
; ======================================================================================================
; TRIGGER: Automatic call every 16.7ms (Line 144 of Display)
; PURPOSE: Handle tasks that MUST run at steady 60Hz (Audio, Timers)
; ======================================================================================================

    ; --- 1. CONTEXT SAVING (CRITICAL) ---
    ; This interrupt stops the Main Loop at a RANDOM moment.
    ; The CPU registers (AF, BC, DE, HL) contain important data from the Main Loop.
    ; We MUST save them to the Stack ("push") before we touch them.
    ; If we don't, the Main Loop will crash when we return.
    push af
    push bc
    push de
    push hl
    
    ; --- 2. UPDATE AUDIO ---
    ; The music driver needs to advance one "tick" every frame.
    ; By doing it here, the music speed remains constant (steady beat),
    ; even if the gameplay code slows down due to many enemies on screen.
    call update_audio
    
    ; --- 3. OPTIONAL: GLOBAL TIMERS ---
    ; If you need a global frame counter that never stops (even in lag),
    ; you would increment it here.
    ; ld hl, wFrameCounter
    ; inc [hl]
    
    ; --- 4. CONTEXT RESTORE ---
    ; We retrieve the original values from the Stack ("pop").
    ; IMPORTANT: Must be in REVERSE order of the "push" commands (LIFO).
    pop hl
    pop de
    pop bc
    pop af

    ; --- 5. RETURN ---
    ; 'reti' = Return and Enable Interrupts.
    ; The CPU jumps back to exactly where it was in the Main Loop.
    reti