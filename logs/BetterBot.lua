-- ============================================================
-- SimpleBot.lua – Mesen (Game Boy)
-- Robust multi-enemy avoidance + basic hunt
-- ============================================================

-- ----------------------------
-- Config
-- ----------------------------
local PORT = 0
local MEM  = emu.memType.gbWorkRam

local START_TAP_INTERVAL = 15
local A_TAP_INTERVAL     = 10

local frame = 0

-- ----------------------------
-- Addresses
-- ----------------------------
local GAME_STATE_ADDR = 0xC0A8

local PLAYER_Y_ADDR = 0xC400
local PLAYER_X_ADDR = 0xC402

local ENEMY_BASE_ADDR = 0xC200
local ENEMY_COUNT  = 14
local ENEMY_STRIDE = 25
local ENEMY_Y_OFF  = 0
local ENEMY_X_OFF  = 2

-- ----------------------------
-- Game states
-- ----------------------------
local STATE_TITLE_SCREEN   = 0
local STATE_GAMEPLAY       = 1
local STATE_UPGRADE_SCREEN = 2
local STATE_CREDITS_SCREEN = 3
local STATE_NAME_ENTRY     = 4
local STATE_LEADERBOARD    = 5

-- ----------------------------
-- AI Params (tune here)
-- ----------------------------
local AVOID_ENTER = 20
local AVOID_EXIT  = 28
local HUNT_DIST   = 120

local STEP = 16                -- approx movement per decision
local FLEE_HOLD_FRAMES = 12
local STUCK_FRAMES = 10

-- ----------------------------
-- Internal state
-- ----------------------------
local fleeHold = 0
local lastPx, lastPy = nil, nil
local stuckCounter = 0

-- ----------------------------
-- Helpers
-- ----------------------------
local function abs(a) return (a < 0) and -a or a end

local function readWramByte(absAddr)
    return emu.read(absAddr - 0xC000, MEM)
end

local function readWramU16LE(absAddr)
    local lo = readWramByte(absAddr)
    local hi = readWramByte(absAddr + 1)
    return lo + hi * 256
end

local function read_player_pos()
    return readWramU16LE(PLAYER_X_ADDR), readWramU16LE(PLAYER_Y_ADDR)
end

local function read_enemy_pos(i)
    local base = ENEMY_BASE_ADDR + i * ENEMY_STRIDE
    return readWramU16LE(base + ENEMY_X_OFF),
           readWramU16LE(base + ENEMY_Y_OFF)
end

local function any_button_pressed(inp)
    for _, v in pairs(inp) do
        if v == true then return true end
    end
    return false
end

-- ----------------------------
-- Avoid scoring
-- ----------------------------
local function score_position(tx, ty)
    local score = 0

    for i = 0, ENEMY_COUNT - 1 do
        local ex, ey = read_enemy_pos(i)
        if ex ~= nil and ey ~= nil then
            local dist = abs(ex - tx) + abs(ey - ty)
            if dist < AVOID_EXIT then
                local d = (AVOID_EXIT - dist)
                score = score - (d * d)
            end
        end
    end

    return score
end

local function decide_avoid(px, py)
    local candidates = {
        { btn = { up = true },    x = px,       y = py - STEP },
        { btn = { down = true },  x = px,       y = py + STEP },
        { btn = { left = true },  x = px - STEP, y = py },
        { btn = { right = true }, x = px + STEP, y = py },
    }

    local bestScore = -999999999
    local bestBtn = { up = true }

    for _, c in ipairs(candidates) do
        local s = score_position(c.x, c.y)

        if stuckCounter >= STUCK_FRAMES then
            s = s + ((frame % 2 == 0) and 25 or 0)
        end

        if s > bestScore then
            bestScore = s
            bestBtn = c.btn
        end
    end

    return bestBtn
end

-- ----------------------------
-- Main AI decision
-- ----------------------------
local function decide_movement(px, py)
    local bestDist = 999999
    local bestDx, bestDy = 0, 0
    local nearCount = 0

    for i = 0, ENEMY_COUNT - 1 do
        local ex, ey = read_enemy_pos(i)
        if ex ~= nil and ey ~= nil then
            local dx = ex - px
            local dy = ey - py
            local dist = abs(dx) + abs(dy)

            if dist < bestDist then
                bestDist = dist
                bestDx, bestDy = dx, dy
            end

            if dist <= AVOID_ENTER then
                nearCount = nearCount + 1
            end
        end
    end

    if nearCount > 0 then
        fleeHold = FLEE_HOLD_FRAMES
    end

    if fleeHold > 0 or bestDist <= AVOID_EXIT then
        if fleeHold > 0 then fleeHold = fleeHold - 1 end
        return decide_avoid(px, py)
    end

    if bestDist <= HUNT_DIST then
        if abs(bestDx) > abs(bestDy) then
            return (bestDx < 0) and { left = true } or { right = true }
        else
            return (bestDy < 0) and { up = true } or { down = true }
        end
    end

    return ((frame % 120) < 60) and { left = true } or { right = true }
end

-- ----------------------------
-- MAIN LOOP
-- ----------------------------
local function on_input_polled()
    frame = frame + 1

    local userInp = emu.getInput(PORT)
    if userInp and any_button_pressed(userInp) then
        return
    end

    local gs = readWramByte(GAME_STATE_ADDR)

    if gs == STATE_GAMEPLAY then
        local px, py = read_player_pos()

        if lastPx ~= nil and lastPy ~= nil then
            if px == lastPx and py == lastPy then
                stuckCounter = stuckCounter + 1
            else
                stuckCounter = 0
            end
        end
        lastPx, lastPy = px, py

        local input = decide_movement(px, py)
        emu.setInput(input, PORT)
        return
    end

    if gs == STATE_UPGRADE_SCREEN then
        if (frame % A_TAP_INTERVAL) == 0 then
            emu.setInput({ a = true }, PORT)
        end
        return
    end

    if gs == STATE_TITLE_SCREEN
        or gs == STATE_NAME_ENTRY
        or gs == STATE_LEADERBOARD
        or gs == STATE_CREDITS_SCREEN then
        if (frame % START_TAP_INTERVAL) == 0 then
            emu.setInput({ start = true }, PORT)
        end
        return
    end
end

emu.addEventCallback(on_input_polled, emu.eventType.inputPolled)
