-- Bots navigation, route variety (changes/planned/snd-bot-behaviour.md step 3; included by shared.lua). Pure:
--   Hash01: a seeded hash to [0, 1), exact on LuaJIT (32-bit multiplication split into 16-bit halves, no
--     math.randomseed), so the same seed and key give the same value on every machine and every reload.
--   The round seed: drawn once per round in round modes and once per match in respawn modes (maintainer decision 6,
--     2026-11-28; the hooks are in init.lua); tests set it.
--   RoundNoiseLayer: the cost layer `round_noise` = amplitude x Hash01(seed, node) x span(node). It is never negative,
--     so the straight-line heuristic stays admissible; it is the same for every bot, so it moves the corridor of a
--     round, not of a bot (per-bot variety comes from the portal offsets of bots_goal).

local lib = PW.BotNav

local band, bxor, rshift, lshift, tobit = bit.band, bit.bxor, bit.rshift, bit.lshift, bit.tobit

PW._BotNavSeed = rawget(PW, "_BotNavSeed") or { seed = 0 }

-- 0.10, not the record's suggested 0.25: on the Deck (gm_construct) 0.25 raised the mean A* iterations per found
-- path by about 48 %, 0.10 by about 24 %, inside the +30 % budget of decision 4; via-point lanes are the primary
-- source of route variety (orchestrator decision 2026-11-28, reversible).
lib.NoiseAmplitude = 0.10

---a * b modulo 2^32 as a signed 32-bit integer, exact in doubles (each partial product stays below 2^33).
---@param a integer
---@param b integer
---@return integer
local function mul32(a, b)
    local al, ah = band(a, 0xFFFF), rshift(a, 16)
    local bl, bh = band(b, 0xFFFF), rshift(b, 16)
    local high = band(ah * bl + al * bh, 0xFFFF)
    return tobit(lshift(high, 16) + al * bl)
end

---A 32-bit integer for a key: integers as they are, strings by FNV-1a over their bytes.
---@param key any
---@return integer
local function keyInt(key)
    if isnumber(key) then return tobit(math.floor(key)) end
    local h = tobit(0x811C9DC5)
    local text = tostring(key)
    for i = 1, #text do h = mul32(bxor(h, string.byte(text, i)), 0x01000193) end
    return h
end

function lib.Hash01(seed, key)
    local h = bxor(tobit(math.floor(tonumber(seed) or 0)), mul32(keyInt(key), 0x9E3779B1))
    h = mul32(bxor(h, rshift(h, 16)), 0x7FEB352D)
    h = mul32(bxor(h, rshift(h, 15)), 0x846CA68B)
    h = bxor(h, rshift(h, 16))
    return (h % 4294967296) / 4294967296
end

function lib.SubSeed(seed, key)
    return math.floor(lib.Hash01(seed, key) * 2147483647)
end

function lib.RoundSeed()
    return PW._BotNavSeed.seed
end

function lib.SetRoundSeed(seed)
    PW._BotNavSeed.seed = math.floor(tonumber(seed) or 0)
end

function lib.NewRoundSeed(random)
    local draw = random or math.random
    lib.SetRoundSeed(draw(1, 2147483646))
    return PW._BotNavSeed.seed
end

function lib.RoundNoiseLayer(opts)
    local options = opts or {}
    local seedOf = options.seed or lib.RoundSeed
    local amplitude = options.amplitude or lib.NoiseAmplitude
    local fallback = options.span or 0
    ---@type PW.NavCostLayer
    return function(node, graph)
        local span = graph.Span ~= nil and graph.Span(node) or fallback
        if amplitude <= 0 or span <= 0 then return 0 end
        return amplitude * lib.Hash01(seedOf(), node) * span
    end
end
