-- Mesen (Game Boy): Hold UP continuously (Player 1 / Port 0)

-- ----------------------------
-- Config
-- ----------------------------
local PORT = 0
local MEM = emu.memType.gbWorkRam
local START_TAP_INTERVAL = 15
local A_TAP_INTERVAL     = 10

local frame = 0

-- ----------------------------
-- Adresses
-- ----------------------------
local GAME_STATE_ADDR = 0xC0A8

local PLAYER_Y_ADDR = 0xC400
local PLAYER_X_ADDR = 0xC402

local ENEMY_BASE_ADDR = 0xC200
local ENEMY_COUNT = 14
local ENEMY_STRIDE = 25         -- bytes per enemy struct
local ENEMY_Y_OFF = 0           -- u16
local ENEMY_X_OFF = 2           -- u16

-- Game states
local STATE_TITLE_SCREEN   = 0
local STATE_GAMEPLAY       = 1
local STATE_UPGRADE_SCREEN = 2
local STATE_CREDITS_SCREEN = 3
local STATE_NAME_ENTRY     = 4
local STATE_LEADERBOARD    = 5

-- ----------------------------
-- Params (may tune)
-- ----------------------------
local DANGER_DIST = 24

-- ----------------------------
-- Helpers
-- ----------------------------
local function readWramByte(absAddr)
    local offset = absAddr - 0xC000
    return emu.read(offset, MEM)
end


local function readWramU16LE(absAddr)
    local lo = readWramByte(absAddr)
    local hi = readWramByte(absAddr + 1)
    return lo + hi * 256
end


local function any_button_pressed(inp)
    -- inp is a table like {a=false,b=false,up=false,...}
    for _, v in pairs(inp) do
        if v == true then return true end
    end
    return false
end

local function abs(a) return (a < 0) and -a or a end

local function read_player_pos()
    local px = readWramU16LE(PLAYER_X_ADDR)
    local py = readWramU16LE(PLAYER_Y_ADDR)
    return px, py
end

local function read_enemy_pos(i)
    local base = ENEMY_BASE_ADDR + i * ENEMY_STRIDE
    local ex = readWramU16LE(base + ENEMY_X_OFF)
    local ey = readWramU16LE(base + ENEMY_Y_OFF)
    return ex, ey
end

local function decide_movement(px, py)
    local bestDist = 999999
    local bestDx, bestDy = 0, 0

    for i = 0, ENEMY_COUNT - 1 do
        local ex, ey = read_enemy_pos(i)
        local dx = ex - px
        local dy = ey - py
        local dist = abs(dx) + abs(dy)
        if dist < bestDist then
            bestDist = dist
            bestDx, bestDy = dx, dy
        end
    end

    if bestDist < DANGER_DIST then
        -- Move away from the nearest enemy
        if abs(bestDx) > abs(bestDy) then
            return (bestDx < 0) and { right = true } or { left = true }
        else
            return (bestDy < 0) and { down = true } or { up = true }
        end
    end

    return { up = true }
end
-- ----------------------------
-- MAIN
-- ----------------------------

local function on_input_polled()
    frame = frame + 1

    -- If you press anything manually, don't override your input.
    local userInp = emu.getInput(PORT)
    if userInp and any_button_pressed(userInp) then
        return
    end

    local gs = readWramByte(GAME_STATE_ADDR)

    if gs == STATE_GAMEPLAY then
        local px, py = read_player_pos()
	    local input = decide_movement(px, py)
	
	    emu.setInput(input, PORT)
	    return
    end

    if gs == STATE_UPGRADE_SCREEN then
        -- Tap A every A_TAP_INTERVAL frames (1-frame pulse)
        if (frame % A_TAP_INTERVAL) == 0 then
            emu.setInput({ a = true }, PORT)
        end
        return
    end

    if gs == STATE_TITLE_SCREEN
        or gs == STATE_NAME_ENTRY
        or gs == STATE_LEADERBOARD
        or gs == STATE_CREDITS_SCREEN then
        -- Tap Start every START_TAP_INTERVAL frames (1-frame pulse)
        if (frame % START_TAP_INTERVAL) == 0 then
            emu.setInput({ start = true }, PORT)
        end
        return
    end
end

emu.addEventCallback(on_input_polled, emu.eventType.inputPolled)
