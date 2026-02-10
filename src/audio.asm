INCLUDE "hUGEDriver.asm"
INCLUDE "title_screen_song.asm"
INCLUDE "gameplay_song.asm"


SECTION "AudioEngine", ROM0

init_audio:
; ======================================================================================================
    ; 1. Enable Sound Hardware
    ld a, $80
    ldh [rNR52], a      ; Turn sound ON

    ; 2. Max Volume and Panning (Left + Right)
    ld a, $77           ; Volume Max (7) for L and R
    ldh [rNR50], a
    ld a, $FF           ; Enable all channels for L and R
    ldh [rNR51], a

    ; 3. Clear Timers & Mute Mask
    xor a
    ld [wSFXTimerCH1], a
    ld [wSFXTimerCH2], a
    ld [wSFXTimerCH4], a
    ld [wAudioPauseTimer], a ; Clear Pause Timer
    
    ; Reset the hUGE driver mute mask (Unmute all)
    ld [_hUGE_mute_mask], a   

    ; 4. Start with Title Music by default
    call load_title_music
    ret


update_audio:
; ======================================================================================================
    
    ; --- 1. PAUSE LOGIC (Dramatic Stop) ---
    ; Check if we are in a "Hit Stop" phase
    ld a, [wAudioPauseTimer]
    and a
    jr z, .manage_timers    ; If 0, proceed normally
    
    dec a
    ld [wAudioPauseTimer], a
    jr nz, .skip_driver     ; If still > 0, do NOTHING (Silence/SFX only)
    
    ; Timer reached 0 -> Resume Music automatically!
    call resume_music
    
    ; Fall through to normal logic to let music tick immediately this frame


.manage_timers:
    ; --- 2. Manage Priority Timers (Channel Muting) ---
    ; We build a byte where: Bit 0=CH1, Bit 1=CH2, Bit 3=CH4
    
    ld c, 0             ; C will hold our mute mask
    
    ; --- Channel 1 Timer ---
    ld a, [wSFXTimerCH1]
    and a
    jr z, .ch1_done
    dec a               
    ld [wSFXTimerCH1], a
    set 0, c            
.ch1_done:

    ; --- Channel 2 Timer ---
    ld a, [wSFXTimerCH2]
    and a
    jr z, .ch2_done
    dec a
    ld [wSFXTimerCH2], a
    set 1, c            
.ch2_done:

    ; --- Channel 4 Timer ---
    ld a, [wSFXTimerCH4]
    and a
    jr z, .ch4_done
    dec a
    ld [wSFXTimerCH4], a
    set 3, c            
.ch4_done:

    ; Apply Mute Mask to Driver
    ld a, c
    ld [_hUGE_mute_mask], a


    ; --- 3. Process Music ---
    ld a, [wMusicActive]
    and a
    jr z, .skip_driver          
    
    call hUGE_dosound

.skip_driver:
    ret



; --- MUSIC CONTROL FUNCTIONS ---

load_title_music:
; ======================================================================================================
    ; 1. Silence old music first
    call stop_music

    ; 2. Init new song
    ld hl, title_screen_song    
    call hUGE_init
    
    ; 3. Resume
    call resume_music
    ret



load_gameplay_music:
; ======================================================================================================
    ; 1. Silence old music first
    call stop_music

    ; 2. Init new song
    ld hl, gameplay_song 
    call hUGE_init
    
    ; 3. Resume
    call resume_music
    ret



stop_music:
; ======================================================================================================
    xor a
    ld [wMusicActive], a        ; Set flag to 0
    
    ; --- Clear PAUSE TIMER ---
    ; If we don't do this, a pending "Hit-Stop" timer will resume the music
    ; automatically a few frames after we stopped it!
    ld [wAudioPauseTimer], a
    
    ; --- MUTE CHANNELS (Volume 0) ---
    ; CH1 (Square)
    ldh [rNR12], a      ; Vol 0
    
    ; CH2 (Square)
    ldh [rNR22], a      ; Vol 0
    
    ; CH3 (Wave)
    ldh [rNR30], a      ; Wave OFF (Standard way to silence CH3)
    ldh [rNR32], a      ; Vol 0
    
    ; CH4 (Noise)
    ldh [rNR42], a      ; Vol 0
    
    ret



resume_music:
; ======================================================================================================
    ld a, 1
    ld [wMusicActive], a
    ret


apply_upgrade_filter:
; ======================================================================================================
    ; Reduce master volume and mute CH4 for a softer, muffled feel.
    ld a, $22
    ldh [rNR50], a
    ld a, $77
    ldh [rNR51], a
    ret


clear_upgrade_filter:
; ======================================================================================================
    ; Restore full volume and channel routing.
    ld a, $77
    ldh [rNR50], a
    ld a, $FF
    ldh [rNR51], a
    ret



play_sfx:
; ======================================================================================================
    cp SFX_UI_SWITCH
    jp z, .sfx_ui_switch
    cp SFX_UI_SELECT
    jp z, .sfx_ui_select
    cp SFX_HIT_ENEMY
    jp z, .sfx_hit_enemy
    cp SFX_HIT_PLAYER
    jp z, .sfx_hit_player
    cp SFX_KILL_ENEMY
    jp z, .sfx_kill_enemy
    cp SFX_GAME_OVER
    jp z, .sfx_game_over
    cp SFX_UPGRADE_OPEN
    jp z, .sfx_upgrade_open
    cp SFX_UPGRADE_PICK
    jp z, .sfx_upgrade_pick
    ret




; --- SFX DEFINITIONS ---

.sfx_hit_player: 
; ======================================================================================================
; PUNISHMENT HIT
; Combination of a fast square sweep AND a harsh noise burst.
; Very short, aggressive, and stops the music briefly.

    ; 1. STOP MUSIC
    call stop_music
    
    ; 2. Set Pause Timer (Silence)
    ; 15 Frames = 0.25 seconds (Short but noticeable interruption)
    ld a, 25
    ld [wAudioPauseTimer], a


    ; --- CHANNEL 1: THE "ZAP" (Downward Sweep) ---

    ; NR10: Sweep Register
    ; Bit 6-4: Sweep Time (001 = 1, Very Fast update)
    ; Bit 3:   Direction  (1   = Decrease/Down)
    ; Bit 2-0: Shift      (100 = 4, Big steps down)
    ld a, %00011100
    ldh [rNR10], a

    ; NR11: Duty & Length
    ; Bit 7-6: Duty Cycle (10  = 50%, Square Wave)
    ; Bit 5-0: Length     (000000 = Max length, controlled by envelope)
    ld a, %10000000
    ldh [rNR11], a

    ; NR12: Volume & Envelope
    ; Bit 7-4: Initial Vol (1111 = 15, Max)
    ; Bit 3:   Env Dir     (0    = Decrease)
    ; Bit 2-0: Sweep Step  (001  = 1, Super Fast Decay -> "Choppy")
    ld a, %11110001
    ldh [rNR12], a

    ; NR13: Frequency Low
    ; 11111111 = Start at highest Low-Byte frequency
    ld a, %11111111
    ldh [rNR13], a

    ; NR14: Frequency High & Trigger
    ; Bit 7:   Trigger     (1 = Restart Sound)
    ; Bit 6:   Length En   (0 = Use Envelope)
    ; Bit 2-0: Freq High   (111 = High Pitch start)
    ld a, %10000111
    ldh [rNR14], a


    ; --- CHANNEL 4: THE "CRUNCH" (Noise) ---
    ; Adds texture and "pain" to the sound

    ; NR41: Sound Length
    ; Bit 5-0: Length (000000 = Max)
    ld a, %00000000
    ldh [rNR41], a

    ; NR42: Volume & Envelope
    ; Bit 7-4: Initial Vol (1111 = 15, Max)
    ; Bit 3:   Env Dir     (0    = Decrease)
    ; Bit 2-0: Sweep Step  (001  = 1, Super Fast Decay)
    ld a, %11110001
    ldh [rNR42], a

    ; NR43: Polynomial Counter (The "Flavor" of the noise)
    ; Bit 7-4: Clock Freq  (0101 = 5, Mid-Low Pitch -> "Crunchy")
    ; Bit 3:   Counter Step(0    = 15-bit, Standard Noise)
    ; Bit 2-0: Div Ratio   (000  = 0)
    ld a, %01010000
    ldh [rNR43], a

    ; NR44: Trigger
    ; Bit 7:   Trigger     (1 = Restart Sound)
    ld a, %10000000
    ldh [rNR44], a
    ret

.sfx_ui_switch:
    ld a, 10
    ld [wSFXTimerCH2], a
    
    ld a, $80
    ldh [rNR21], a
    ld a, $F1
    ldh [rNR22], a
    ld a, $C0
    ldh [rNR23], a
    ld a, $87
    ldh [rNR24], a
    ret

.sfx_ui_select:
    ld a, 20
    ld [wSFXTimerCH1], a
    
    xor a
    ldh [rNR10], a
    ld a, $80
    ldh [rNR11], a
    ld a, $F2
    ldh [rNR12], a
    ld a, $F0
    ldh [rNR13], a
    ld a, $87
    ldh [rNR14], a
    ret

.sfx_hit_enemy:
    ld a, 8
    ld [wSFXTimerCH4], a
    
    ld a, $00
    ldh [rNR41], a
    ld a, $F1
    ldh [rNR42], a
    ld a, $52
    ldh [rNR43], a
    ld a, $80
    ldh [rNR44], a
    ret

.sfx_kill_enemy:
    ld a, 25
    ld [wSFXTimerCH4], a

    ld a, $05
    ldh [rNR41], a
    ld a, $F2
    ldh [rNR42], a
    ld a, $65
    ldh [rNR43], a
    ld a, $80
    ldh [rNR44], a
    ret
    
.sfx_game_over:
    ; Dramatic, longer game over: descending tone + noise tail.
    call stop_music
    xor a
    ld [wAudioPauseTimer], a

    ld a, 120
    ld [wSFXTimerCH1], a
    ld a, 120
    ld [wSFXTimerCH4], a

    ; CH1: slow downward sweep
    ld a, %01111011
    ldh [rNR10], a
    ld a, %10000000
    ldh [rNR11], a
    ld a, %11100010
    ldh [rNR12], a
    ld a, %11000000
    ldh [rNR13], a
    ld a, %10000110
    ldh [rNR14], a

    ; CH4: long noise tail
    ld a, $20
    ldh [rNR41], a
    ld a, $F3
    ldh [rNR42], a
    ld a, $73
    ldh [rNR43], a
    ld a, $80
    ldh [rNR44], a
    ret

.sfx_upgrade_open:
    ld a, 20
    ld [wSFXTimerCH1], a

    ld a, $34
    ldh [rNR10], a
    ld a, $40
    ldh [rNR11], a
    ld a, $F4
    ldh [rNR12], a
    ld a, $80
    ldh [rNR13], a
    ld a, $86
    ldh [rNR14], a
    ret

.sfx_upgrade_pick:
    ld a, 20
    ld [wSFXTimerCH1], a

    ld a, $16
    ldh [rNR10], a
    ld a, $80
    ldh [rNR11], a
    ld a, $F2
    ldh [rNR12], a
    ld a, $00
    ldh [rNR13], a
    ld a, $84
    ldh [rNR14], a
    ret