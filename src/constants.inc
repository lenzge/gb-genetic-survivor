

; Genome
; ======================================================================================================
DEF GENOME_BASE              EQU $C100 ; Reserve memory block for all genomes
DEF GENOME_COUNT             EQU 9  ; Number of genomes
DEF GENOME_FAMILY_COUNT      EQU 3  ; Number of different families (types) of genomes (must match the defined tiles in enemies)
DEF GENOME_MEMBER_COUNT      EQU 3  ; Number of members per family
DEF GENOME_STRUCT_SIZE       EQU 11 ; Total bytes per genome in WRAM

; Genome Struct Layout
DEF OFF_GENOME_INDEX         EQU 0  ; Byte - Index of this genome (0-15) - REPLACES AI TYPE
DEF OFF_GENOME_GENE_SPEED    EQU 1  ; Byte - Wait Timer Reset Value (0=Fast, 3=Slow)
DEF OFF_GENOME_GENE_MAX_HP   EQU 2  ; Byte - Maximum HP
DEF OFF_GENOME_GENE_DAMAGE   EQU 3  ; Byte - Damage to Player on Contact
DEF OFF_GENOME_GENE_A        EQU 4  ; Byte - Context Param A 
DEF OFF_GENOME_GENE_B        EQU 5  ; Byte - Context Param B
DEF OFF_GENOME_GENE_C        EQU 6  ; Byte - Context Param C
DEF OFF_GENOME_GENE_TILE     EQU 7  ; Byte - Tile ID to use for this genome
DEF OFF_GENOME_FITNESS_COUNT EQU 8  ; Byte - Number of spawned enemies contributing to fitness score
DEF OFF_GENOME_FITNESS_SUM   EQU 9  ; Word (2 Bytes) - Total (and reduced) Fitness Score accumulated from spawned enemies

DEF GENOME_FITNESS_MAX_COUNT EQU 8  ; Max number of enemies to evaluate per generation

DEF KILL_COUNT_GOAL          EQU 16 ; Number of kills to levelup



; Enemy
; ======================================================================================================
DEF ENEMY_BASE              EQU $C200 ; Reserve memory block for all enemies
DEF ENEMY_COUNT             EQU 14 ; Number of enemies (1 - 20)
DEF ENEMY_RESPAWN_DELAY     EQU 1  ; Frames to wait before respawn (60 = 1 sec)(can not be 0)

; Enemy Struct Layout
DEF OFF_ENEMY_Y             EQU 0  ; Word (2 Bytes)
DEF OFF_ENEMY_X             EQU 2  ; Word (2 Bytes)
DEF OFF_ENEMY_ERROR         EQU 4  ; Byte - Bresenham Error Accumulator
DEF OFF_ENEMY_LAST_MOVE     EQU 5  ; Byte - Last Move Direction 0=Right, 2=Up, 4=Left, 6=Down
DEF OFF_ENEMY_CURRENT_HP    EQU 6  ; Byte - 0=Dead, otherwise Alive with current HP
DEF OFF_ENEMY_STATE         EQU 7  ; Byte - Internal State Timer (not inherited)

; Genes (Mutable Parameters)
DEF OFF_ENEMY_GENOME_INDEX  EQU 8  ; Byte - Index of the parent Genome (0-15) - REUSES GENE TYPE SLOT!
DEF OFF_ENEMY_GENE_SPEED    EQU 9  ; Byte - Wait Timer Reset Value (0=Fast, 3=Slow)
DEF OFF_ENEMY_GENE_MAX_HP   EQU 10 ; Byte - Maximum HP
DEF OFF_ENEMY_GENE_DAMAGE   EQU 11 ; Byte - Damage to Player on Contact
DEF OFF_ENEMY_GENE_A        EQU 12 ; Byte - Inertia
DEF OFF_ENEMY_GENE_B        EQU 13 ; Byte - Avoidance
DEF OFF_ENEMY_GENE_C        EQU 14 ; Byte - Spiral
DEF OFF_ENEMY_GENE_TILE     EQU 15 ; Byte - Tile ID

DEF OFF_ENEMY_INV_TIMER     EQU 16 ; Byte - If > 0 enemy is invicible and blinks
DEF ENEMY_HIT_FRAMES        EQU 10 ; For how many frames enemy blinks (10 Frames)

DEF OFF_ENEMY_MOVE_TIMER    EQU 17 ; Byte - Movement Wait Timer (Runtime)

; Fitness Metrics
DEF OFF_ENEMY_NEAR_COUNTER  EQU 18 ; Byte - Counts frames being near player (for Fitness calculation)
DEF OFF_ENEMY_FIT           EQU 19 ; Word (2 Bytes) - Total Damage dealt to player +  Survival Time (approx. Seconds)

DEF OFF_ENEMY_TARGET_Y      EQU 21 ; Word (2 Bytes) - Buffered Target Y
DEF OFF_ENEMY_TARGET_X      EQU 23 ; Word (2 Bytes) - Buffered Target X

DEF ENEMY_STRUCT_SIZE       EQU 25 ; Total bytes per enemy in WRAM

DEF AVOIDANCE_RADIUS        EQU 32 ; Pixel distance for avoidance behavior

DEF DESPAWN_LIMIT EQU 170 



; Player
; ======================================================================================================
DEF PLAYER_STRUCT_SIZE     EQU 3    ; Structure: Y, X, Status (can be expanded later)

DEF VISUAL_CENTER_X        EQU 80   ; Logical Center of screen X (160 / 2)
DEF VISUAL_CENTER_Y        EQU 72   ; Logical Center of screen Y (144 / 2)

DEF PLAYER_RENDER_X        EQU 84   ; Hardware Center of screen X --> 80 - 4(Center) + 8 (Hardware Offset)
DEF PLAYER_RENDER_Y        EQU 84   ; Hardware Center of screen Y --> 72 - 4(Center) + 16 (Hardware Offset)

; Player Speed Settings
; 0 = Move every frame (60 FPS movement - Fast/Smooth)
; 1 = Move every 2nd frame (30 FPS movement - Slower)
DEF PLAYER_MOVE_DELAY      EQU 0   
DEF PLAYER_MOVE_ANIM_SPEED EQU 10  ; Animation speed (higher = slower)

DEF PLAYER_DAMAGE          EQU 32

DEF PLAYER_START_HP        EQU 90  ; (0-180)
DEF PLAYER_HITBOX_SIZE     EQU 5   ; Pixel distance for collision (1/2 width + buffer)
DEF PLAYER_INV_TIME        EQU 60  ; 60 Frames = 1 second invincibility after hit

; Directions
DEF DIR_RIGHT       EQU 0
DEF DIR_RIGHT_UP    EQU 1
DEF DIR_UP          EQU 2
DEF DIR_LEFT_UP     EQU 3
DEF DIR_LEFT        EQU 4
DEF DIR_LEFT_DOWN   EQU 5
DEF DIR_DOWN        EQU 6
DEF DIR_RIGHT_DOWN  EQU 7

; XP System
DEF PLAYER_START_XP_GOAL    EQU 12  ; XP needed for Level 1 -> 2
DEF ENEMY_XP_VAL            EQU 1  ; XP gained per kill
DEF LEVEL_XP_INCREASE       EQU 1  ; Simple linear increase per level for now



; Weapon
; ======================================================================================================
DEF WEAPON_TILE_BASE    EQU 30
                         
DEF WEAPON_WAVE_SPEED    EQU 1   ; Wave Animation Step width in pixel
DEF WEAPON_ANIM_DELAY    EQU 0   ; ANIMATION SPEED: Frames to wait between steps (Higher = Slower Wave)

DEF WEAPON_COOLDOWN      EQU 25  ; Attack Speed (Frames to wait AFTER attack finishes (Higher = Slower fire rate))

DEF WEAPON_BASE_RANGE   EQU 24  ; Starting range (approx 4 tiles)
DEF WEAPON_RANGE_INC    EQU 8   ; Growth per upgrade (1 tile)
DEF WEAPON_MAX_RANGE    EQU 72  ; Hard Limit (Half screen width to prevent wrapping)

; Weapon Width Levels (Number of extra sprite pairs/singles)
DEF WEAPON_WIDTH_LVL0   EQU 0   ; Single (1 Direction)
DEF WEAPON_WIDTH_LVL1   EQU 1   ; +1 (2 Directions)
DEF WEAPON_WIDTH_LVL2   EQU 2   ; +1 (3 Directions)
DEF WEAPON_WIDTH_LVL3   EQU 3   ; +1 (4 Directions)
DEF WEAPON_WIDTH_LVL4   EQU 4   ; +1 (5 Directions)
DEF WEAPON_WIDTH_LVL5   EQU 5   ; +1 (6 Directions)
DEF WEAPON_WIDTH_LVL6   EQU 6   ; +1 (7 Directions)
DEF WEAPON_WIDTH_LVL7   EQU 7   ; +1 (8 Directions / Full Circle) - MAX

DEF HIT_DIST EQU 8   



; Upgrade Types
; ======================================================================================================
DEF UPGRADE_HEAL        EQU 0   ; Heal HP + MaxHP
DEF UPGRADE_ATK_SPD     EQU 1   ; Reduce Cooldown
DEF UPGRADE_RANGE       EQU 2   ; Increase Range
DEF UPGRADE_WIDTH       EQU 3   ; Increase Width
DEF UPGRADE_DAMAGE      EQU 4   ; Increases Damage
DEF UPGRADE_MOVESPEED   EQU 5   ; Reduces Move-Delay



; Game States
; ======================================================================================================
DEF STATE_TITLE_SCREEN   EQU 0
DEF STATE_GAMEPLAY       EQU 1
DEF STATE_UPGRADE_SCREEN EQU 2  
DEF STATE_CREDITS_SCREEN EQU 3
DEF STATE_NAME_ENTRY     EQU 4
DEF STATE_LEADERBOARD    EQU 5



; Title Screen
; ======================================================================================================
DEF TITLE_BLINK_SPEED EQU 45   ; higher = slower



; Highscore
; ======================================================================================================
DEF HIGHSCORE_MAGIC_BYTE EQU $55 ; 'G' to verify SRAM is initialized
DEF HIGHSCORE_COUNT      EQU 5   ; Top 5

; SRAM Structure per entry (Total 6 bytes)
DEF OFF_HS_NAME_0        EQU 0   ; Char 1
DEF OFF_HS_NAME_1        EQU 1   ; Char 2
DEF OFF_HS_NAME_2        EQU 2   ; Char 3
DEF OFF_HS_LEVEL         EQU 3   ; Level reached
DEF OFF_HS_TIME          EQU 4   ; Time played (High Byte)
DEF OFF_HS_TIME_L        EQU 5   ; Time played (Low Byte) (Just for sorting, maybe not displayed)
DEF HS_ENTRY_SIZE        EQU 6



; Text Engine
; ======================================================================================================
DEF FONT_START_TILE EQU 128 ; Start Index for ASCII Font in VRAM ($8500) needs to be big enough for Title Screen Pixel Art

DEF TILE_SPACE      EQU 128 ; Space is the first char in our font (Tile 128)
DEF TILE_ARROW      EQU 48  ; The arrow from upgrade_tiles is at Index 48



; Audio
; ======================================================================================================
DEF SFX_NONE            EQU 0
DEF SFX_UI_SWITCH       EQU 1
DEF SFX_UI_SELECT       EQU 2
DEF SFX_HIT_ENEMY       EQU 3
DEF SFX_HIT_PLAYER      EQU 4
DEF SFX_KILL_ENEMY      EQU 5
DEF SFX_GAME_OVER       EQU 6
DEF SFX_UPGRADE_OPEN    EQU 7
DEF SFX_UPGRADE_PICK    EQU 8