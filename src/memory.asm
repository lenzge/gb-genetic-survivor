
; --- DISCLAIMER ---

; ds 1 = reserve 1 byte 
; db 1 = in WRAM0 -> reserve 1 byte | in ROM0 -> write this value 1 exactly here
; --> Better use ds

; WRAM (Working RAM) - Bank 0



; Reserved for SHADOW OAM 
; We use the constant _OAMRAM ($C000) from hardware.inc to set the start address
; We reserve 160 bytes here so no other variables are placed in this range
; ======================================================================================================
SECTION "ShadowOAM", WRAM0[_OAMRAM]
    ds 160              ; Skip 160 bytes (reserved for DMA transfer)



; General
; These will automatically be placed AFTER the 160 bytes reserved above (starting at $C0A0)
; ======================================================================================================
SECTION "GameVariables", WRAM0
wTemp:                  ds 1    ; Temporary byte
wTemp2:                 ds 1    ; Temporary byte 2
wTemp3:                 ds 1    ; Temporary byte 3
wFrameCounter:          ds 1    ; Global frame counter
wRandomSeed:            ds 1    ; RNG Seed
wKillCount:             ds 1    ; Counter for killed enemies
wGameTimeSeconds:       ds 2    ; Track playtime in seconds

; --- HUD Optimization Cache ---
wLastDrawnHP:           ds 1    ; Stores last drawn HP to prevent redraws
wLastDrawnXP:           ds 2    ; Stores last drawn XP to prevent redraws

; --- Upgrade System ---
wUpgradeOptionLeft:     ds 1    ; ID of left option
wUpgradeOptionRight:    ds 1    ; ID of right option
wUpgradeCursor:         ds 1    ; 0 = Left, 1 = Right

wGameState:             ds 1    ; Save current state (0=TitleScreen, 1=Gameplay..)    
wPlayerDiagCounter:     ds 1    ; Counter for player diagonal movespeed

wLevelUpTimer:          ds 1    ; Timer to delay the level up screen

; NEW: SFX Mailbox / Queue
; Stores the ID of a sound effect requested by the Main Loop.
; 0 = No Request, >0 = SFX ID to play.
wPendingSFX:            ds 1
wAudioSFXPriority:      ds 1    ; Timer/Flag for SFX Priority    
wMusicActive:           ds 1    ; 1 = Play Music, 0 = Silence (SFX only)

; Audio Priority Timers
wSFXTimerCH1:           ds 1    ; Timer to block Music on Channel 1
wSFXTimerCH2:           ds 1    ; Timer to block Music on Channel 2
wSFXTimerCH4:           ds 1    ; Timer to block Music on Channel 4 (Noise)

wAudioPauseTimer:       ds 1    ; Timer to keep music paused for dramatic effect

; Highscore Input Variables
wNameEntryChars:        ds 3    ; The 3 letters currently selected
wNameEntryCursor:       ds 1    ; 0, 1, or 2 (which char we are editing)
wNewHighscorePos:       ds 1    ; Rank 0-4 (where the new score goes)



; Input    
; ======================================================================================================
SECTION "Input Variables", WRAM0
wCurKeys: ds 1    ; Keys currently held down        
wNewKeys: ds 1    ; Keys pressed THIS frame (not held)


    
; Genome data
; ======================================================================================================
SECTION "Genomes", WRAM0[GENOME_BASE]            ; Reserve memory block for all genomes
wGenomeData: ds GENOME_COUNT * GENOME_STRUCT_SIZE



; Enemy data
; ======================================================================================================
SECTION "Enemies", WRAM0[ENEMY_BASE]            ; Reserve memory block for all enemies
wEnemyData: ds ENEMY_COUNT * ENEMY_STRUCT_SIZE



; Player data
; ======================================================================================================
DEF PLAYER_BASE EQU ENEMY_BASE + (ENEMY_COUNT * ENEMY_STRUCT_SIZE)

SECTION "Player", WRAM0[PLAYER_BASE]
wPlayerY:               ds 2    ; 16-bit world position Y (Low Byte, High Byte)
wPlayerX:               ds 2    ; 16-bit world position X
wPlayerDir:             ds 1    ; 0=Right, 1=RightUp, 2=Up, 3=LeftUp, 4=Left, 5=LeftDown, 6=Down, 7=RightDown

; --- Player Timer (Replaces Sub-Pixels) ---
wPlayerMoveTimer:       ds 1 ; Countdown until next move (0 = move now)

; --- Player Health & Status ---
wPlayerHP:              ds 1    ; Health
wPlayerMaxHP:           ds 1    ; Max HP
wPlayerInvTimer:        ds 1    ; If > 0, player has iFrame(invincibility)

; --- XP System ---
wPlayerXP:              ds 2    ; 16-bit Current XP (Low, High)
wPlayerXPGoal:          ds 2    ; 16-bit XP needed for next level (Low, High)
wPlayerLevel:           ds 1    ; Current Level (Starts at 1)

wPlayerDamage:          ds 1    ; Player Damage Stat (variable)
wPlayerMoveDelay:       ds 1    ; Player Move Delay (0=Fast, higher=Slow)
wPlayerBoostThreshold:  ds 1    ; At which frame interval to boost? (0 = Disabled)
wPlayerBoostTimer:      ds 1    ; Counter for the boost interval



; Camera
; ======================================================================================================
SECTION "Camera", WRAM0[PLAYER_BASE + 20]
wCameraY: ds 2 ; 16-bit camera position (Top-Left corner of screen in World)
wCameraX: ds 2



; Animation    
; ======================================================================================================    
SECTION "Animation", WRAM0  ; Assembler places this automatically after Camera
wPlayerAnimTimer: ds 1  ; countdown to next frame
wPlayerAnimFrame: ds 1  ; 0=Frame 1,  1=Frame 2
wPlayerFacing:    ds 1  ; Saves 0 (right) or $20 (left/X-Flip)    
wTitleTimer:      ds 1  ; Timer for flashing prompt in title screen

    

; Weapon    
; ======================================================================================================
SECTION "Weapon", WRAM0
wWeaponCooldown:       ds 1 ; Timer until next attack possible
wWeaponActive:         ds 1 ; 0 = Idle, 1 = Attacking

; Swing Logic
wWeaponTimer:          ds 1 ; Timer for the current animation step
wWeaponStep:           ds 1 ; Current step index in the arc (0 to WEAPON_ARC_STEPS)
wWeaponBaseDir:        ds 1 ; Snapshot: Which way was player facing when attack started?
wWeaponRenderDir:      ds 1 ; The CALCULATED direction (0-7) to draw the sword this frame
  
wWeaponWidth:          ds 1 ; 0 = Normal, 1 = +Half, 2 = +Full, etc.
wWeaponSpriteCount:    ds 1 ; Number of active weapon sprites (for collision optimization)

; --- Upgradeable Stats ---
wPlayerAttackCooldown: ds 1 ; Current Cooldown (Starts at WEAPON_COOLDOWN)
wPlayerAttackRange:    ds 1 ; Current Max Dist (Starts at WEAPON_WAVE_MAX_DIST)



; SRAM Memory (Saved Battery RAM)
; Must be in external RAM Section
; ======================================================================================================
SECTION "SavedMemory", SRAM
sHighscoreMagic: ds 1    ; Byte to check if initialized
sHighscoreData:  ds HIGHSCORE_COUNT * HS_ENTRY_SIZE
