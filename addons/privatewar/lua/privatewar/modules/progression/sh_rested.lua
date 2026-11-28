-- Progression, rested XP (06-progression.md d.10, d.0; record changes/planned/progression-rebalance.md Q22, Q23).
-- Pure rules over plain numbers, loaded by shared.lua before sh_storage.lua.
--
-- The pool is a local, forgeable client value (d.0) in units of 1/1000 match-equivalent (one match-equivalent is the
-- host's progression.matchxp, d.4). It accrues 0.5 match-equivalent per real day since the last play (the client
-- stamps the time of every applied delta), up to 4 match-equivalents. The wall clock is untrusted: a clock set back
-- accrues nothing and resyncs the stamp, a jump forward is bounded by the cap.
--
-- While the pool lasts, account XP gains are doubled: the bonus is min(gain, pool in XP) and drains the pool. The
-- server applies it (it accumulates every gain, d.5), sends the drain in the 10 s delta and the bonus in the summary.
-- Weapon XP and claimed reward XP are not doubled (the pool is measured in account match-equivalents).

local lib = PW.Progression --[[@as PW.ProgressionLib]]

lib.RestedPerDay = 0.5
lib.RestedCap = 4
lib.RestedUnit = 1000
lib.RestedCapUnits = lib.RestedCap * lib.RestedUnit
lib.RestedDay = 86400
-- Summary sources that are not score events (score event ids never start with "@").
lib.SourceRewards, lib.SourceOther = "@rewards", "@other"

---@param value any
---@return number?
local function finite(value)
    if not isnumber(value) then return nil end
    local number = value --[[@as number]]
    if number ~= number or math.abs(number) == math.huge then return nil end
    return number
end

function lib._CheckRested(raw)
    local value = raw
    if istable(raw) then value = (raw --[[@as table<string, any>]]).pool end
    local number = finite(value)
    if number == nil then return 0 end
    return math.Clamp(math.floor(number), 0, lib.RestedCapUnits)
end

function lib._RestedAccrue(rested, now)
    local source = istable(rested) and rested --[[@as table<string, any>]] or {}
    local pool = lib._CheckRested(source.pool)
    local seen = finite(source.seen)
    if seen == nil or seen <= 0 then return { pool = pool, seen = now } end
    -- Seconds that fill the whole pool from empty: a longer gap cannot add more.
    local full = lib.RestedCap / lib.RestedPerDay * lib.RestedDay
    local elapsed = math.Clamp(now - seen, 0, full)
    local gained = math.floor(elapsed / lib.RestedDay * lib.RestedPerDay * lib.RestedUnit)
    return { pool = math.min(lib.RestedCapUnits, pool + gained), seen = now }
end

function lib._RestedBonus(pool, gain, matchXp)
    local units = lib._CheckRested(pool)
    local amount = math.max(0, math.floor(finite(gain) or 0))
    local perMatch = math.max(1, finite(matchXp) or 1)
    if units <= 0 or amount <= 0 then return 0, 0 end
    local poolXp = math.floor(units * perMatch / lib.RestedUnit)
    local bonus = math.min(amount, poolXp)
    if bonus >= poolXp then return bonus, units end
    return bonus, math.min(units, math.ceil(bonus * lib.RestedUnit / perMatch))
end

function lib._RestedMatches(pool)
    return lib._CheckRested(pool) / lib.RestedUnit
end
