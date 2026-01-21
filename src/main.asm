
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




SECTION "Header", ROM0[$0100]

jp entry_point

    ; Fill up with 0 till $0147 
    ds $147 - @, 0 

    ; Create space for Savegame
    db $03          ; $0147: Cartridge Type (MBC1 + RAM + BATTERY)
    db $00          ; $0148: ROM Size (0 = 32KB, Standard)
    db $02          ; $0149: RAM Size (2 = 8KB)

    ; Fill rest with 0 till $0150 
    ds $150 - @, 0

entry_point:
; ======================================================================================================
    ; --- Init stack pointer ---
    ; Essential! The Stack Pointer (SP) determines where functions return to after call
    ; Stack grows downwards
    ; default = random location in WRAM (not good)
    ; $E000 is the top of WRAM (biggest WRAM address)
    ; So e.g. when call wait_for_start returns it is not on a random position in the stack
    ld sp, $E000


    ; --- Copy RunDMA Routine in HRAM ---
    ; The DMA transfer (OAM copy) blocks WRAM/ROM.
    ; The CPU can only read from HRAM (High RAM) during DMA
    ; **Look up Wiki for more Info**
    call InitDMA

    ; --- Highscore Memory Init ---
    ; Check if SRAM is valid, otherwise format it
    call init_highscore_memory

    call init_audio

    ; --- Start in Title Screen ---
    ld a, STATE_TITLE_SCREEN
    ld [wGameState], a

    call init_title_screen


    ; --- Init Variables ---
    xor a                    ; Quick way to set A = 0
    ld [wCurKeys], a
    ld [wNewKeys], a    



main_loop:
; ======================================================================================================
    ; --- Read Input (important for all states) ---
    call update_keys

    ; --- Check State ---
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

    jr main_loop                ; Fallback



    ; --- RUN: Title Screen --------------------------------------------------------------------------------
    .run_title_state:
    call update_title_screen
    jr main_loop    ; Infinite loop


    ; --- RUN: Gameplay State ------------------------------------------------------------------------------
    .run_gameplay_state:
    call update_gameplay_state
    jr main_loop


    ; --- RUN: Upgrade State -------------------------------------------------------------------------------
    .run_upgrade_state:
    call update_upgrade_state
    jr main_loop

    ; --- RUN: Name Entry State ----------------------------------------------------------------------------
    .run_name_entry_state:
    call update_name_entry
    jr main_loop

    ; --- RUN: Leaderboard State ---------------------------------------------------------------------------
    .run_leaderboard_state:
    call update_leaderboard
    jr main_loop