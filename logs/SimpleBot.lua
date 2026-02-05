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
local AVOID_DIST = 32
local HUNT_DIST  = 64
local MAX_FORCE   = 64 
local AVOID_ENTER = 25
local AVOID_EXIT  = 32     -- muss > AVOID_ENTER sein
local FLEE_HOLD_FRAMES = 12

local fleeHold = 0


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

local function clamp(v, minv, maxv)
    if v < minv then return minv end
    if v > maxv then return maxv end
    return v
end

local function choose_axis_move(dx, dy, toward)
    local ax = abs(dx)
    local ay = abs(dy)

    local preferX
    if ax > ay then
        preferX = true
    elseif ay > ax then
        preferX = false
    else
        preferX = (frame % 2 == 0)
    end

    if preferX then
        -- Horizontal move preferred
        if dx == 0 then
            -- fallback to vertical (must be true!)
            if dy == 0 then return { left = true } end
            if toward then
                return (dy < 0) and { up = true } or { down = true }
            else
                return (dy < 0) and { down = true } or { up = true }
            end
        end

        if toward then
            return (dx < 0) and { left = true } or { right = true }
        else
            return (dx < 0) and { right = true } or { left = true }
        end
    else
        -- Vertical move preferred
        if dy == 0 then
            -- fallback to horizontal (must be true!)
            if dx == 0 then return { up = true } end
            if toward then
                return (dx < 0) and { left = true } or { right = true }
            else
                return (dx < 0) and { right = true } or { left = true }
            end
        end

        if toward then
            return (dy < 0) and { up = true } or { down = true }
        else
            return (dy < 0) and { down = true } or { up = true }
        end
    end
end

local function decide_movement(px, py)
    local bestDist = 999999
    local bestDx, bestDy = 0, 0

    -- Avoid aggregation
    local sumX, sumY = 0, 0
    local pressX, pressY = 0, 0     -- how much "pressure" exists on each axis (even if it cancels)
    local upPress, downPress = 0, 0 -- to pick vertical direction when escaping orthogonally
    local leftPress, rightPress = 0, 0
    local avoidCount = 0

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

            if dist > 0 and dist <= AVOID_ENTER then
                local w = (AVOID_ENTER - dist) + 1

                -- Repulsion vector (dominant axis, 4-way friendly)
                if abs(dx) >= abs(dy) then
                    -- enemy right -> push left; enemy left -> push right
                    sumX = sumX - (dx > 0 and w or -w)
                    pressX = pressX + w
                    if dx > 0 then rightPress = rightPress + w else leftPress = leftPress + w end
                else
                    -- enemy below -> push up; enemy above -> push down
                    sumY = sumY - (dy > 0 and w or -w)
                    pressY = pressY + w
                    if dy > 0 then downPress = downPress + w else upPress = upPress + w end
                end

                avoidCount = avoidCount + 1
            end
        end
    end

    if avoidCount > 0 then
        fleeHold = FLEE_HOLD_FRAMES
    end

    if fleeHold > 0 or bestDist <= AVOID_EXIT then
        if fleeHold > 0 then fleeHold = fleeHold - 1 end

        -- Normal case: vector not cancelled -> follow it
        if sumX ~= 0 or sumY ~= 0 then
            if abs(sumX) > abs(sumY) then
                return (sumX > 0) and { right = true } or { left = true }
            else
                return (sumY > 0) and { down = true } or { up = true }
            end
        end

        -- Symmetry case: vector cancelled, but pressure exists.
        -- If pressure is mostly horizontal (left+right), escape vertically, and vice versa.
        if pressX > pressY then
            -- escape vertically: choose direction with LESS pressure
            if upPress < downPress then
                return { up = true }
            elseif downPress < upPress then
                return { down = true }
            else
                -- perfect tie: alternate
                return (frame % 2 == 0) and { up = true } or { down = true }
            end
        else
            -- escape horizontally: choose direction with LESS pressure
            if leftPress < rightPress then
                return { left = true }
            elseif rightPress < leftPress then
                return { right = true }
            else
                return (frame % 2 == 0) and { left = true } or { right = true }
            end
        end
    end

    -- Edge-case: same position
    if bestDist == 0 then
        if (frame % 4) == 0 then return { left = true } end
        if (frame % 4) == 1 then return { right = true } end
        if (frame % 4) == 2 then return { up = true } end
        return { down = true }
    end

    -- Hunt (safe)
    if bestDist <= HUNT_DIST then
        return choose_axis_move(bestDx, bestDy, true)
    end

    -- Roam (4-way only)
    return ((frame % 120) < 60) and { left = true } or { right = true }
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
