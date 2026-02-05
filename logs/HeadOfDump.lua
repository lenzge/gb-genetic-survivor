-- Mesen Game Boy Debug Monitor
-- Writes ONLY CSV lines into a new timestamped file per session/reset.

-- ----------------------------
-- Configuration
-- ----------------------------
local LOG_FLAG     = 0xCF00      -- wLogFlag absolute WRAM address
local GENOME_BASE  = 0xCF01      -- wGenomeSnap absolute WRAM address (99 bytes after wLogFlag)
local STRUCT_SIZE  = 11
local GENOME_COUNT = 9

-- Log directory (UNC path to WSL)
local LOG_DIR = "\\\\wsl.localhost\\Ubuntu\\home\\lenzge\\project\\project-gameboy-game\\logs\\"

-- Which genomes to log (0-based): first, fourth, seventh
local SELECTED_GENOMES = { 0, 3, 6 }

-- ----------------------------
-- State
-- ----------------------------
local lastLogFlag = nil
local logFile = nil

-- ----------------------------
-- Helpers
-- ----------------------------
local function readWramByte(absAddr)
    local offset = absAddr - 0xC000
    return emu.read(offset, emu.memType.gbWorkRam)
end

local function bytesToCSV(bytes)
    local parts = {}
    for i = 1, #bytes do
        parts[i] = tostring(bytes[i]) -- decimal
    end
    return table.concat(parts, ",")
end

local function readSelectedGenomes()
    local bytes = {}
    for _, g in ipairs(SELECTED_GENOMES) do
        local base = GENOME_BASE + g * STRUCT_SIZE
        for i = 0, STRUCT_SIZE - 1 do
            bytes[#bytes + 1] = readWramByte(base + i)
        end
    end
    return bytes
end

-- Read ALL genomes (flat snapshot)
local function readAllGenomes()
    local bytes = {}
    for g = 0, GENOME_COUNT - 1 do
        local base = GENOME_BASE + g * STRUCT_SIZE
        for i = 0, STRUCT_SIZE - 1 do
            bytes[#bytes + 1] = readWramByte(base + i)
        end
    end
    return bytes
end

-- Build CSV header matching your struct layout (11 bytes)
local function buildCsvHeader()
    local fields = {
        "index",         -- OFF_GENOME_INDEX (0)
        "speed",         -- OFF_GENOME_GENE_SPEED (1)
        "max_hp",        -- OFF_GENOME_GENE_MAX_HP (2)
        "damage",        -- OFF_GENOME_GENE_DAMAGE (3)
        "gene_a",        -- OFF_GENOME_GENE_A (4)
        "gene_b",        -- OFF_GENOME_GENE_B (5)
        "gene_c",        -- OFF_GENOME_GENE_C (6)
        "tile",          -- OFF_GENOME_GENE_TILE (7)
        "fitness_count", -- OFF_GENOME_FITNESS_COUNT (8)
        "fitness_sum_lo",-- OFF_GENOME_FITNESS_SUM low byte (9)
        "fitness_sum_hi" -- OFF_GENOME_FITNESS_SUM high byte (10)
    }

    local cols = {}
    for g = 0, GENOME_COUNT - 1 do
        for _, f in ipairs(fields) do
            cols[#cols + 1] = string.format("g%d_%s", g, f)
        end
    end

    return table.concat(cols, ",")
end


local function openNewLogFile()
    -- Close old file if any
    if logFile then
        logFile:flush()
        logFile:close()
        logFile = nil
    end

    -- Timestamped filename: YYYY-MM-DD_HH-MM-SS.csv
    local stamp = os.date("%Y-%m-%d_%H-%M-%S")
    local path = LOG_DIR .. stamp .. ".csv"

    logFile = io.open(path, "w")
    if logFile then
        -- Header line (first line of the file)
        logFile:write(buildCsvHeader() .. "\n")
        logFile:flush()
    end


    -- Reset flag-tracking so first frame after restart just initializes
    lastLogFlag = nil

    if not logFile then
        -- We keep the file clean; errors go to Mesen's log, not into the CSV.
        emu.log("ERROR: Could not open log file: " .. path)
    else
        emu.log("Logging CSV to: " .. path)
    end
end

local function writeCsvLine(line)
    if not logFile then return end
    logFile:write(line .. "\n")
    logFile:flush()
end


-- ----------------------------
-- Start: always create a fresh file when script runs
-- ----------------------------
openNewLogFile()

-- ----------------------------
-- Optional: create a new file on reset/power (if supported by your Mesen build)
-- ----------------------------
pcall(function()
    if emu.eventType and emu.eventType.reset then
        emu.addEventCallback(function()
            openNewLogFile()
        end, emu.eventType.reset)
    end
end)

pcall(function()
    if emu.eventType and emu.eventType.powerOn then
        emu.addEventCallback(function()
            openNewLogFile()
        end, emu.eventType.powerOn)
    end
end)

-- ----------------------------
-- Main callback: check flag once per frame
-- ----------------------------
emu.addEventCallback(function(cpuType)
    local currentFlag = readWramByte(LOG_FLAG)

    -- First frame init (per file/session)
    if lastLogFlag == nil then
        lastLogFlag = currentFlag
        return
    end

    -- Trigger on change
    if currentFlag ~= lastLogFlag then
        local bytes = readAllGenomes()
        writeCsvLine(bytesToCSV(bytes)) -- ONLY CSV DATA
        lastLogFlag = currentFlag
    end
end, emu.eventType.endFrame)
