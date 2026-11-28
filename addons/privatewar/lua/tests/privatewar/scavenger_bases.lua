-- Scavenger with TFA and MW Base guns (design/05-loadout.md d.16). The stub cases run each integration adapter's
-- real ammo and clip methods on plain weapon tables, so they need only the integration addon on the Lua path. The
-- live cases fire a real bullet from a bot's gun into a second bot and need the weapon base and a gun pack; without
-- them they are skipped with one log line.

local hookName = "PW test scavenger bases"
---@type table<string, boolean>
local logged = {}

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@param key string
---@param message string
local function logOnce(key, message)
    if logged[key] then return end
    logged[key] = true
    print(message)
end

local adapterFiles = {
    tfa = "privatewar/weapon_adapters/tfa/shared.lua",
    mwbase = "privatewar/weapon_adapters/mwbase/shared.lua"
}

---The adapter's shared methods compiled into a fresh table, independent of the base being installed.
---@param id "tfa"|"mwbase"
---@return PW.Adapter
local function sandboxAdapter(id)
    ---@type table<string, any>
    local adapter = { ClassName = "pw_test_" .. id }
    local env = setmetatable({ ADAPTER = adapter }, { __index = _G })
    setfenv(assert(CompileFile(adapterFiles[id])), env)()
    return adapter --[[@as PW.Adapter]]
end

---@param id "tfa"|"mwbase"
---@return fun(): boolean
local function noAdapterFile(id)
    return function()
        if file.Exists(adapterFiles[id], "LUA") then return false end
        logOnce("file" .. id,
            "[PW] Scavenger " .. id .. " stub cases SKIPPED: " .. adapterFiles[id] .. " is not mounted")
        return true
    end
end

---@param patches { target: table, key: string, value: any }[]
---@param body fun()
local function patched(patches, body)
    ---@type table<integer, any>
    local old = {}
    for i, patch in ipairs(patches) do
        old[i] = rawget(patch.target, patch.key)
        rawset(patch.target, patch.key, patch.value)
    end
    local ok, err = pcall(body)
    for i, patch in ipairs(patches) do rawset(patch.target, patch.key, old[i]) end
    if not ok then error(err, 0) end
end

---@return table<string, any>
local function scavenger()
    return setmetatable({}, { __index = must(must(PW.Registries.perks).Get("scavenger")) })
end

---@param ammo any what the weapon's GetPrimaryAmmoType returns
---@param extra table<string, any> base-specific methods
---@return Player, Weapon, table<integer, integer>
local function stubKiller(ammo, extra)
    ---@type table<integer, integer>
    local reserves = {}
    ---@type table<string, any>
    local owner
    ---@type table<string, any>
    local weapon = {
        IsValid = function() return true end, IsWeapon = function() return true end,
        GetClass = function() return "pw_test_scavenger_stub" end, GetOwner = function() return owner end,
        GetPrimaryAmmoType = function() return ammo end,
        Clip1 = function() return 7 end, GetMaxClip1 = function() return 30 end,
        SetClip1 = function() error("scavenging must never refill a clip") end
    }
    for key, fn in pairs(extra) do weapon[key] = fn end
    owner = {
        IsValid = function() return true end, IsPlayer = function() return true end,
        Alive = function() return true end, IsBot = function() return true end,
        GetActiveWeapon = function() return weapon end,
        GetAmmoCount = function(_, id) return reserves[id] or 0 end,
        SetAmmo = function(_, count, id) reserves[id] = count end
    }
    return owner --[[@as Player]], weapon --[[@as Weapon]], reserves
end

---@param inflictor any
---@param attacker Player
---@param kind integer
---@return CTakeDamageInfo
local function stubDamage(inflictor, attacker, kind)
    return {
        GetInflictor = function() return inflictor end, GetAttacker = function() return attacker end,
        IsDamageType = function(_, mask) return bit.band(kind, mask) ~= 0 end
    } --[[@as CTakeDamageInfo]]
end

---One kill with the real Scavenger, provenance and resupply; only the adapter lookup and relationship are pinned.
---@param adapter PW.Adapter
---@param ammo any
---@param extra table<string, any>
---@param kind integer
---@param viaPlayer boolean Player:FireBullets reports the shooter as inflictor; the held gun is then credited
---@return table<integer, integer>
local function stubKill(adapter, ammo, extra, kind, viaPlayer)
    local owner, weapon, reserves = stubKiller(ammo, extra)
    local victim = { IsValid = function() return true end, IsPlayer = function() return true end }
    local originalFor = PW.Adapters.For
    patched({
        { target = PW, key = "IsEnemy", value = function(a, b) return a == owner and b == victim end },
        { target = PW.Adapters, key = "For", value = function(w)
            if w == weapon then return adapter end
            return originalFor(w)
        end }
    }, function()
        scavenger():OnKill(owner, victim, stubDamage(viaPlayer and owner or weapon, owner, kind))
    end)
    return reserves
end

---Rounds added for SMG1 by each direct damage kind, credited through the gun and through the shooter.
---@param id "tfa"|"mwbase"
---@param ammo any
---@param extra table<string, any>
---@return integer[]
local function stubRefills(id, ammo, extra)
    local adapter = sandboxAdapter(id)
    local smg = game.GetAmmoID("SMG1")
    ---@type integer[]
    local added = {}
    for _, kind in ipairs({ DMG_BULLET, DMG_BUCKSHOT, bit.bor(DMG_BULLET, DMG_AIRBOAT, DMG_NEVERGIB) }) do
        added[#added + 1] = stubKill(adapter, ammo, extra, kind, false)[smg] or 0
        added[#added + 1] = stubKill(adapter, ammo, extra, kind, true)[smg] or 0
    end
    return added
end

---@param adapterId "tfa"|"mwbase"
---@return PW.Adapter?
local function liveAdapter(adapterId)
    local registry = rawget(PW, "WeaponAdapters") --[[@as PW.Registry?]]
    local found = registry ~= nil and registry.Get(adapterId) or nil
    if found == nil or not PW.Adapters.Call(found --[[@as PW.Adapter]], "IsAvailable") then return nil end
    return found --[[@as PW.Adapter]]
end

---A hitscan rifle (or any hitscan gun) of the installed packs; projectile guns are left out.
---@param adapter PW.Adapter
---@return string?
local function hitscanGun(adapter)
    ---@type string?
    local fallback
    for _, info in ipairs(PW.Adapters.Call(adapter, "ListWeapons") --[[@as PW.WeaponInfo[] ]]) do
        local stored = weapons.GetStored(info.class) --[[@as table<string, any>?]]
        local primary = stored ~= nil and istable(stored.Primary) and stored.Primary or {}
        local projectile = stored ~= nil and (istable(stored.Projectile) or primary.Projectile ~= nil)
        if info.kind == "gun" and not projectile then
            if info.category == "ar" then return info.class end
            fallback = fallback or info.class
        end
    end
    return fallback
end

---An MW Base gun that fires a bullet-like projectile entity (mg_sniper_bullet); launchers are left out.
---@param adapter PW.Adapter
---@return string?
local function projectileGun(adapter)
    for _, info in ipairs(PW.Adapters.Call(adapter, "ListWeapons") --[[@as PW.WeaponInfo[] ]]) do
        local stored = weapons.GetStored(info.class) --[[@as table<string, any>?]]
        local projectile = stored ~= nil and istable(stored.Projectile) and stored.Projectile or nil
        if info.kind == "gun" and projectile ~= nil and projectile.Class == "mg_sniper_bullet"
            and stored ~= nil and stored.UseLauncherLogic ~= true then
            return info.class
        end
    end
    return nil
end

---@return boolean
local function noLiveProjectile()
    local adapter = liveAdapter("mwbase")
    if adapter ~= nil and projectileGun(adapter) ~= nil then return false end
    logOnce("liveprojectile", "[PW] Scavenger live MW Base projectile case SKIPPED: adapter available=" ..
        tostring(adapter ~= nil) .. ", projectile gun=" .. tostring(adapter ~= nil and projectileGun(adapter) or nil))
    return true
end

---@param adapterId "tfa"|"mwbase"
---@return fun(): boolean
local function noLiveBase(adapterId)
    return function()
        local adapter = liveAdapter(adapterId)
        if adapter ~= nil and hitscanGun(adapter) ~= nil then return false end
        logOnce("live" .. adapterId, "[PW] Scavenger live " .. adapterId .. " case SKIPPED: adapter available=" ..
            tostring(adapter ~= nil) .. ", hitscan gun=" .. tostring(adapter ~= nil and hitscanGun(adapter) or nil))
        return true
    end
end

---@param state table<string, any>
---@param key "killer"|"target"
---@return Player
local function bot(state, key)
    local pool = state.pool --[[@as table<string, Player>]]
    local found = pool[key]
    if found == nil or not IsValid(found) then
        found = player.CreateNextBot("PW scavenger " .. key)
        assert(IsValid(found), "could not create a bot: needs a listen server with free slots")
        pool[key] = found
    end
    if not found:Alive() then found:Spawn() end
    return found
end

---Fires the bot's real gun at a second bot until one bullet lands; Scavenger runs inside that damage event.
---@param state table<string, any>
---@param adapterId "tfa"|"mwbase"
---@param expect fun(value: any): any GLuaTest's expect of the calling case (helpers do not get the case environment)
---@param done fun() GLuaTest's done of the calling case
---@param projectile? boolean fire a projectile gun and judge the final damage, as Scavenger's kill event sees it
local function liveScavenge(state, adapterId, expect, done, projectile)
    local adapter = must(liveAdapter(adapterId))
    local class = must((projectile and projectileGun or hitscanGun)(adapter))
    local killer, target = bot(state, "killer"), bot(state, "target")
    killer:StripWeapons()
    local wep = must(PW.WeaponAmmo.Give(killer, class, { magazines = 1 }))
    PW.Adapters.Call(adapter, "PrepareForBot", killer, wep)
    killer:SelectWeapon(class)
    local ammo = PW.Adapters.Call(adapter, "GetAmmoType", wep) --[[@as integer]]
    local capacity = select(2, PW.Adapters.Call(adapter, "GetClip", wep)) --[[@as integer]]
    assert(isnumber(ammo) and ammo >= 0 and isnumber(capacity) and capacity > 0, "no ordinary ammo on " .. class)
    killer:SetAmmo(0, ammo)
    target:SetMaxHealth(100000)
    target:SetHealth(100000)
    PW.BotInput.SetScripted(target, { buttons = 0 })
    ---@type table<string, any>?
    local seen
    -- ScalePlayerDamage sees a hitscan bullet before team rules can drop it in EntityTakeDamage. A projectile bullet
    -- rewrites the damage in its FireBullets callback, after ScalePlayerDamage: only the final damage, as the kill
    -- event receives it, carries the firing gun and DMG_SNIPER, so that case observes PostEntityTakeDamage.
    local event = projectile and "PostEntityTakeDamage" or "ScalePlayerDamage"
    ---@param victim Entity
    ---@param dmg CTakeDamageInfo
    ---@return boolean?
    local function observe(victim, dmg)
        if seen ~= nil or victim ~= target or dmg:GetAttacker() ~= killer then return end
        -- Inside the projectile's callback MW Base fires a zero-damage player bullet (impact and penetration
        -- effects) at the same target; it can never be the killing blow.
        if projectile and dmg:GetDamage() <= 0 then return end
        local inflictor = dmg:GetInflictor()
        local credited, direct = PW.WeaponAmmo.DamageWeapon(killer, dmg, projectile and { projectiles = true } or nil)
        local ok, err = pcall(patched, {
            { target = PW, key = "IsEnemy", value = function(a, b) return a == killer and b == target end }
        }, function() scavenger():OnKill(killer, target, dmg) end)
        seen = { credited = credited, direct = direct, reserve = killer:GetAmmoCount(ammo), err = err, ok = ok,
            inflictor = IsValid(inflictor) and inflictor:GetClass() or tostring(inflictor), kind = dmg:GetDamageType() }
        return true
    end
    if projectile then
        hook.Add(event, hookName, function(victim, dmg) observe(victim, dmg) end)
    else
        hook.Add(event, hookName, function(victim, _, dmg) return observe(victim, dmg) end)
    end
    local deadline, tick = CurTime() + 12, 0
    local function watch()
        assert(IsValid(wep) and killer:Alive() and IsValid(target), "the bots or the " .. class .. " are gone")
        if seen ~= nil then
            hook.Remove(event, hookName)
            PW.BotInput.SetScripted(killer, { buttons = 0 })
            print(string.format("[PW] scavenger %s: %s hit by inflictor %s type %d, credited %s direct %s, reserve %d",
                adapterId, class, seen.inflictor, seen.kind, tostring(seen.credited), tostring(seen.direct),
                seen.reserve))
            assert(seen.ok, seen.err)
            if projectile then
                expect(seen.inflictor).to.equal(class)
                expect(bit.band(seen.kind, DMG_SNIPER)).to.equal(DMG_SNIPER)
            end
            expect(seen.credited).to.equal(wep)
            expect(seen.direct).to.beTrue()
            expect(seen.reserve).to.equal(math.max(1, math.floor(capacity / 2)))
            done()
            return
        end
        assert(CurTime() < deadline, "no bullet of " .. class .. " reached the target bot")
        tick = tick + 1
        target:SetPos(killer:GetPos() + killer:GetForward() * 96)
        target:SetVelocity(-target:GetVelocity())
        local view = (target:WorldSpaceCenter() - killer:EyePos()):Angle()
        -- Alternate the trigger so semi-automatic guns fire again.
        local buttons = tick % 2 == 0 and IN_ATTACK or 0
        PW.BotInput.SetScripted(killer, { buttons = buttons, weapon = class, view = view })
        timer.Simple(0.05, watch)
    end
    timer.Simple(0.3, watch)
end

---@return boolean
local function noLiveAny()
    return noLiveBase("tfa")() and noLiveBase("mwbase")()
end

---Bots shoot only as live non-observers: a public TDM match admits both, without class weapons or perks.
---@param state table<string, any>
---@param done fun() GLuaTest's done of the calling case
local function startMatch(state, done)
    local match = must(PW.Match)
    assert(match.GetPhase() == "LOBBY", "Scavenger fixture needs an idle lobby, never a foreign match")
    local saved = state.saved --[[@as table<string, string>]]
    for _, name in ipairs({ "pw_prematch_timeout", "pw_countdown" }) do
        saved[name] = must(GetConVar(name)):GetString()
        must(GetConVar(name)):SetString("0")
    end
    local killer, target = bot(state, "killer"), bot(state, "target")
    hook.Add("PW_PlayerLoadout", hookName, function(ply)
        if ply == killer or ply == target then return {} end
    end)
    local native = state.native --[[@as { ownsMatch: boolean }]]
    native.ownsMatch = true
    assert(match.Start(must(PW.Modes.Get("tdm"))), "Scavenger fixture could not start TDM")
    local deadline = CurTime() + 5
    local function ready()
        if match.GetPhase() ~= "LIVE" then
            assert(CurTime() < deadline, "Scavenger fixture never reached LIVE")
            timer.Simple(0.1, ready)
            return
        end
        for _, ply in ipairs({ killer, target }) do
            assert(ply:Alive() and ply:GetObserverMode() == OBS_MODE_NONE, "Scavenger actor is not admitted")
            PW.BotInput.SetScripted(ply, { buttons = 0 })
        end
        done()
    end
    timer.Simple(0.1, ready)
end

---@param state table<string, any>
local function stopMatch(state)
    hook.Remove("ScalePlayerDamage", hookName)
    hook.Remove("PostEntityTakeDamage", hookName)
    hook.Remove("PW_PlayerLoadout", hookName)
    for _, ply in pairs(state.pool --[[@as table<string, Player>]]) do
        PW.BotInput.SetScripted(ply, nil)
        if IsValid(ply) then ply:Kick("PW scavenger test finished") end
    end
    state.pool = {}
    local native = state.native --[[@as { ownsMatch: boolean }]]
    if native.ownsMatch then
        must(PW.Match).Abort("Scavenger fixture finished")
        native.ownsMatch = false
    end
    for name, value in pairs(state.saved --[[@as table<string, string>]]) do must(GetConVar(name)):SetString(value) end
    state.saved = {}
end

---@param state table<string, any>
local function cleanupLive(state)
    hook.Remove("ScalePlayerDamage", hookName)
    hook.Remove("PostEntityTakeDamage", hookName)
    for _, ply in pairs(state.pool --[[@as table<string, Player>]]) do
        if IsValid(ply) then PW.BotInput.SetScripted(ply, { buttons = 0 }) end
    end
end

return {
    groupName = "PW Scavenger with TFA and MW Base guns",
    beforeAll = function(state)
        state.pool = {}
        state.saved = {}
        state.native = { ownsMatch = false } -- case state is copied; retain ownership in the shared fixture table
    end,
    afterAll = stopMatch,
    cases = {
        {
            name = "Scavenger: TFA-style gun with a named ammo type restores half its magazine through the adapter",
            skip = noAdapterFile("tfa"),
            func = function()
                expect(stubRefills("tfa", "SMG1", {
                    GetStatL = function(_, path) return path == "Primary.ClipSize" and 30 or nil end
                })).to.deepEqual({ 15, 15, 15, 15, 15, 15 })
            end
        },
        {
            name = "Scavenger: MW Base-style gun restores half its magazine through the adapter",
            skip = noAdapterFile("mwbase"),
            func = function()
                expect(stubRefills("mwbase", game.GetAmmoID("SMG1"), {})).to.deepEqual({ 15, 15, 15, 15, 15, 15 })
            end
        },
        {
            name = "Scavenger: MW Base-style sniper projectile damage restores half its magazine through the adapter",
            skip = noAdapterFile("mwbase"),
            func = function()
                -- mg_sniper_bullet hands the damage to its firing gun as DMG_DIRECT + DMG_SNIPER, never DMG_BULLET.
                local adapter = sandboxAdapter("mwbase")
                local smg = game.GetAmmoID("SMG1")
                ---@type integer[]
                local added = {}
                local kinds = { bit.bor(DMG_DIRECT, DMG_SNIPER), bit.bor(DMG_DIRECT, DMG_SNIPER, DMG_SLASH) }
                for _, kind in ipairs(kinds) do
                    added[#added + 1] = stubKill(adapter, smg, {}, kind, false)[smg] or 0
                end
                added[#added + 1] = stubKill(adapter, smg, {}, bit.bor(DMG_SNIPER, DMG_BLAST), false)[smg] or 0
                expect(added).to.deepEqual({ 15, 15, 0 })
            end
        },
        {
            name = "Scavenger live fixture: public match start admits both actors as live non-observers",
            skip = noLiveAny,
            async = true,
            timeout = 10,
            func = function(state) startMatch(state, done) end
        },
        {
            name = "Scavenger live: a TFA bullet credits the held gun and restores half a magazine",
            skip = noLiveBase("tfa"),
            async = true,
            timeout = 20,
            cleanup = cleanupLive,
            func = function(state) liveScavenge(state, "tfa", expect, done) end
        },
        {
            name = "Scavenger live: an MW Base bullet credits the held gun and restores half a magazine",
            skip = noLiveBase("mwbase"),
            async = true,
            timeout = 20,
            cleanup = cleanupLive,
            func = function(state) liveScavenge(state, "mwbase", expect, done) end
        },
        {
            name = "Scavenger live: an MW Base sniper projectile credits the firing gun and restores half a magazine",
            skip = noLiveProjectile,
            async = true,
            timeout = 20,
            cleanup = cleanupLive,
            func = function(state)
                liveScavenge(state, "mwbase", expect, done, true)
            end
        },
        {
            name = "Scavenger live fixture: abort returns to lobby and restores the changed match settings",
            skip = noLiveAny,
            async = true,
            timeout = 5,
            func = function(state)
                stopMatch(state)
                timer.Simple(0.1, function()
                    expect(must(PW.Match).GetPhase()).to.equal("LOBBY")
                    done()
                end)
            end
        }
    }
}
