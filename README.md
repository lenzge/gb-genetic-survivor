
## Genetic Survivor

Genetic Survivor was inspired by games such as Vampire Survivors and Halls of Torment. The player maneuvers through hordes of rushing enemies and receives experience points for each enemy defeated. When a level up is achieved, the player can choose from one of two random upgrades, e.g., higher attack speed or more damage.

During a round, enemies “mutate” using a genetic algorithm altering their parameters and movement patterns, to increase the difficulty level for players.

A round ends with the death of the player and an entry in the leaderboard with the level achieved and time played.


## Build Instructions

### Requirements:
[RGBDS](https://rgbds.gbdev.io/install)

### Manual Build:
```bash
    cd src/
    rgbasm -o main.o main.asm
    rgblink -o main.gb main.o
    rgbfix -v -p 0xFF main.gb
```

### Emulators:
- [BGB](https://bgb.bircd.org/#downloads)
- [Emulicious](https://emulicious.net/downloads/)


## Copyrights

**Audio Driver and Songs**:

By SuperDisk

Downloaded from https://github.com/SuperDisk/hUGETracker/releases

---

**Everything else**:

By Manuel Danze & Lena Sophie Musse