-- MW Base performance profile (T-3.8; changes/planned/mwbase-integration.md section 6; 04-weapons.md d.7; DESIGN.md
-- "Global rules" 7, optimisation first). Shared. Two parts:
--   1. ConVars: the deck values per realm and the options of the shared helper PW.WeaponConVars.InstallPerf, which
--      applies, restores and backs them up exactly as arc9.perf does. The glue (init.lua on the server, cl_init.lua
--      on the client) installs one realm each through InstallRealm.
--   2. Per-weapon cuts: MW Base has no ConVar for reverb, ricochet, shell effects, tracers or penetration, so the
--      listener PW.MwBase.Perf on MW Base's own build hook (OnBuildCustomizedGun, both realms, after every build)
--      sets public per-instance fields and method overrides (approved 2026-11-22, 04-weapons.md d.7). MW Base's build
--      copies every class field and function back onto the instance first, so the cuts are re-applied on every build;
--      they are not ConVars, so nothing is saved: with off the next build leaves the class behaviour.
-- Levers marked "measure-then-decide" (penetration, bot_tracers) join deck only after the measurement of section 9.3.

local module = MODULE
local lib = PW.MwBase

lib.PerfProfiles = { "deck", "off" }

lib.PerfConVars = {
    client = { mgbase_fx_blur = "0", mgbase_fx_debris = "0" },
    server = {
        mgbase_sv_full_penetration = "0",
        mgbase_debug_range = "0",
        mgbase_debug_reverb = "0",
        mgbase_debug_projectiles = "0"
    }
}

-- Section 6.3. A dev toggle (scripts/deck/cmd.sh "lua PW.MwBase.PerfWeaponCuts.deck.<cut> = true") takes effect at
-- each weapon's next build.
lib.PerfWeaponCuts = {
    deck = { reverb = true, ricochet = true, tp_shells = true, penetration = false, bot_tracers = false }
}
lib.PerfCutRealms = { reverb = "both", ricochet = "both", tp_shells = "client", penetration = "both",
    bot_tracers = "server" }

function lib.PerfBackupPath(realm)
    return "privatewar/mwbase_perf_" .. realm .. ".json"
end

function lib.PerfOptions(realm, io)
    return {
        available = function() return rawget(_G, "MW_ATTS") ~= nil end,
        store = PW._MwBase.perf,
        values = lib.PerfConVars[realm],
        setting = "mwbase.perf",
        backupPath = lib.PerfBackupPath(realm),
        io = io,
        label = "MW Base",
        prefix = "mwbase",
        realm = realm
    }
end

-- Which weapons a cut targets, beyond its realm.
---@type table<string, fun(facts: PW.MwPerfFacts): boolean>
local targets = {
    tp_shells = function(facts) return not facts.localCarried end,
    bot_tracers = function(facts) return facts.botOwned end
}

function lib._PerfCuts(profile, facts)
    ---@type string[]
    local result = {}
    for id, on in pairs(lib.PerfWeaponCuts[profile] or {}) do
        local realm = lib.PerfCutRealms[id]
        local target = targets[id]
        if on == true and (realm == "both" or realm == facts.realm) and (target == nil or target(facts)) then
            result[#result + 1] = id
        end
    end
    table.sort(result)
    return result
end

-- The reverb job picks the indoor or outdoor sound layer with long hull traces on both realms: never started, the
-- outdoor layer stays (LastReverbState = true).
local function noReverb() end

local function noTracer() end

---Shell ejection of a weapon another player carries: handled, so the viewmodel spawns no shell effect. A weapon the
---local player carries (built before its owner was known) keeps the viewmodel's own ejection.
---@param self PW.MwBaseWeapon
---@param name string
---@return boolean?
local function noOtherShells(self, name)
    if not self:IsCarriedByLocalPlayer() then return true end
    local vm = self:GetViewModel() --[[@as table<string, any>]]
    if IsValid(vm) and isfunction(vm.HandleEjection) then return vm:HandleEjection(name) end
    return nil
end

---@param bullet any
local function noRicochet(bullet)
    if istable(bullet) then bullet.Ricochet = false end
end

---@type table<string, fun(wep: PW.MwBaseWeapon)>
local appliers = {
    reverb = function(wep)
        wep.CreateAndResumeReverbJob = noReverb
        wep.LastReverbState = true
    end,
    ricochet = function(wep)
        noRicochet(wep.Bullet)
        if istable(wep.Secondary) then noRicochet(wep.Secondary.Bullet) end
    end,
    tp_shells = function(wep) wep.HandleEjection = noOtherShells end,
    penetration = function(wep)
        local penetration = istable(wep.Bullet) and wep.Bullet.Penetration or nil --[[@as table<string, any>?]]
        if istable(penetration) then penetration.MaxCount = 0 end
    end,
    bot_tracers = function(wep) wep.FireTracer = noTracer end
}

---@param bullet any
---@param classBullet any
local function undoRicochet(bullet, classBullet)
    if not istable(bullet) then return end
    local fields = bullet --[[@as table<string, any>]]
    local classDefines = istable(classBullet) and (classBullet --[[@as table<string, any>]]).Ricochet ~= nil
    if fields.Ricochet == false and not classDefines then fields.Ricochet = nil end
end

-- MW Base's build copies back only what the class defines: the reverb job, FireTracer and the penetration count are
-- restored by the build itself; a field the class leaves nil (HandleEjection, often Ricochet) is undone here.
---@type table<string, fun(wep: PW.MwBaseWeapon, stored: table<string, any>)>
local undo = {
    ricochet = function(wep, stored)
        undoRicochet(wep.Bullet, stored.Bullet)
        local secondary = istable(stored.Secondary) and stored.Secondary or {}
        if istable(wep.Secondary) then undoRicochet(wep.Secondary.Bullet, secondary.Bullet) end
    end,
    tp_shells = function(wep)
        if wep.HandleEjection == noOtherShells then wep.HandleEjection = nil end
    end
}

function lib.ApplyCuts(wep, cuts)
    ---@type table<string, boolean>
    local active = {}
    for _, id in ipairs(cuts) do
        active[id] = true
        local apply = appliers[id]
        if apply ~= nil then apply(wep) end
    end
    local last = wep.pwMwCuts
    ---@type table<string, any>?
    local stored = nil
    for id in pairs(last or {}) do
        local revert = undo[id]
        if not active[id] and revert ~= nil then
            stored = stored or lib.Stored(wep:GetClass()) or {}
            revert(wep, stored)
        end
    end
    wep.pwMwCuts = next(active) ~= nil and active or nil
end

---@param wep PW.MwBaseWeapon
---@return PW.MwPerfFacts
local function factsOf(wep)
    local owner = wep:GetOwner()
    return {
        realm = SERVER and "server" or "client",
        localCarried = CLIENT and wep:IsCarriedByLocalPlayer() or false,
        botOwned = IsValid(owner) and owner:IsPlayer() and (owner --[[@as Player]]):IsBot() or false
    }
end

---@param wep PW.MwBaseWeapon
hook.Add("OnBuildCustomizedGun", "PW.MwBase.Perf", function(wep)
    if not module:IsValid() or not IsValid(wep) then return end
    lib.ApplyCuts(wep, lib._PerfCuts(tostring(PW.Setting("mwbase.perf")), factsOf(wep)))
end)

-- Thin glue (both realms): the realm's profile through the shared helper, which owns the module's Think; the
-- stat-mod retry of shared.lua runs in the same Think.
function lib.InstallRealm(target, realm, io)
    local control = PW.WeaponConVars.InstallPerf(target, lib.PerfOptions(realm, io))
    local hooks = rawget(target, "_EngineHooks") --[[@as table<string, function>]]
    local perfThink = hooks.Think
    PW.HookFor(target, "Think", function(self)
        perfThink(self)
        lib.RetryPending()
    end)
    return control
end
