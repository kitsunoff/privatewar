-- Scavenger projectile kills (design/05-loadout.md d.16, maintainer approval 2026-11-28). The classifier is pure;
-- the DamageWeapon cases run the real provenance over plain entity tables. Only the Scavenger option changes the
-- result: the default provenance used by weapon XP and Retaliation stays as it was.

---@param name string
---@return fun(...: any): any
local function api(name)
    local fn = rawget(PW.WeaponAmmo, name)
    assert(isfunction(fn), "ordinary reserve API missing: " .. name)
    return fn
end

local sniperKind = bit.bor(DMG_DIRECT, DMG_SNIPER)
local scavenge = { projectiles = true }

---@return table<string, any> owner, table<string, any> gun, table<string, any> other a second owned gun
local function killer()
    ---@type table<string, any>
    local owner
    local function gun(class)
        return {
            IsValid = function() return true end, IsWeapon = function() return true end,
            GetClass = function() return class end, GetOwner = function() return owner end
        }
    end
    local a, b = gun("pwt_sniper"), gun("pwt_pistol")
    owner = {
        IsValid = function() return true end, IsPlayer = function() return true end,
        Alive = function() return true end, GetActiveWeapon = function() return a end
    }
    return owner, a, b
end

---A bullet-like projectile entity: not a weapon, owned by owner, recording its firing gun in Weapon.
---@param owner any
---@param gun any
---@return table<string, any>
local function projectile(owner, gun)
    return {
        IsValid = function() return true end, IsWeapon = function() return false end,
        IsPlayer = function() return false end, GetClass = function() return "pwt_bullet" end,
        GetOwner = function() return owner end, Weapon = gun
    }
end

---@param inflictor any
---@param owner any
---@param kind integer
---@return CTakeDamageInfo
local function damage(inflictor, owner, kind)
    return {
        GetInflictor = function() return inflictor end, GetAttacker = function() return owner end,
        IsDamageType = function(_, mask) return bit.band(kind, mask) ~= 0 end
    } --[[@as CTakeDamageInfo]]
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

return {
    groupName = "PW Scavenger projectile kills",
    cases = {
        {
            name = "Projectile source: recorded owned active gun is credited; switched dropped or grenade never",
            func = function()
                local classify = api("_DamageSource")
                local facts = { projectile = true, firingOwned = true, firingActive = true, firingGrenade = false }
                facts.direct = true
                expect({ classify(facts) }).to.deepEqual({ "projectile", true })
                facts.direct = false
                expect({ classify(facts) }).to.deepEqual({ "projectile", false })
                facts.direct = true
                facts.firingActive = false
                expect(classify(facts)).to.beNil()
                facts.firingActive, facts.firingOwned = true, false
                expect(classify(facts)).to.beNil()
                facts.firingOwned, facts.firingGrenade = true, true
                expect(classify(facts)).to.beNil()
                expect(classify({ projectile = true, direct = true })).to.beNil()
            end
        },
        {
            name = "Provenance: MW Base sniper damage credits its owned gun only with the Scavenger option",
            func = function()
                local owner, gun = killer()
                local dmg = damage(gun, owner, sniperKind)
                -- Default provenance (weapon XP, Retaliation): the gun is named but the hit is not direct.
                expect({ api("DamageWeapon")(owner, dmg) }).to.deepEqual({ gun, false })
                expect({ api("DamageWeapon")(owner, dmg, scavenge) }).to.deepEqual({ gun, true })
                expect({ api("DamageWeapon")(owner, damage(gun, owner, bit.bor(DMG_SNIPER, DMG_SLASH)), scavenge) })
                    .to.deepEqual({ gun, true })
                expect({ api("DamageWeapon")(owner, damage(gun, owner, bit.bor(sniperKind, DMG_BLAST)), scavenge) })
                    .to.deepEqual({ gun, false })
                rawset(gun, "GetOwner", function() return NULL end) -- dropped before the bullet landed
                expect(api("DamageWeapon")(owner, dmg, scavenge)).to.beNil()
            end
        },
        {
            name = "Provenance: projectile entity credits its recorded gun only while owned active and direct",
            func = function()
                local owner, gun, other = killer()
                local bullet = projectile(owner, gun)
                local kind = sniperKind
                local dmg = damage(bullet, owner, kind)
                expect(api("DamageWeapon")(owner, dmg)).to.beNil()
                expect({ api("DamageWeapon")(owner, dmg, scavenge) }).to.deepEqual({ gun, true })
                expect({ api("DamageWeapon")(owner, damage(bullet, owner, DMG_BULLET), scavenge) })
                    .to.deepEqual({ gun, true })
                expect({ api("DamageWeapon")(owner, damage(bullet, owner, bit.bor(sniperKind, DMG_BURN)), scavenge) })
                    .to.deepEqual({ gun, false })
                rawset(owner, "GetActiveWeapon", function() return other end) -- switched away
                expect(api("DamageWeapon")(owner, dmg, scavenge)).to.beNil()
                rawset(owner, "GetActiveWeapon", function() return gun end)
                rawset(gun, "PWGrenade", true)
                expect(api("DamageWeapon")(owner, dmg, scavenge)).to.beNil()
                rawset(gun, "PWGrenade", nil)
                rawset(gun, "GetOwner", function() return NULL end) -- dropped
                expect(api("DamageWeapon")(owner, dmg, scavenge)).to.beNil()
            end
        },
        {
            name = "Provenance: foreign unrecorded world and streak projectiles never borrow the held gun",
            func = function()
                local owner, gun = killer()
                local foreign = killer()
                -- Fired by someone else, even when it names the killer's gun.
                expect(api("DamageWeapon")(owner, damage(projectile(foreign, gun), owner, sniperKind), scavenge))
                    .to.beNil()
                -- No recorded firing gun: no fallback to the active weapon (a quick-thrown grenade looks like this).
                expect(api("DamageWeapon")(owner, damage(projectile(owner, nil), owner, sniperKind), scavenge))
                    .to.beNil()
                expect(api("DamageWeapon")(owner, damage(projectile(owner, owner), owner, sniperKind), scavenge))
                    .to.beNil()
                expect(api("DamageWeapon")(owner, damage(game.GetWorld(), owner, sniperKind), scavenge)).to.beNil()
                patched({ { target = PW.Streaks, key = "IsDamage", value = function() return true end } }, function()
                    expect(api("DamageWeapon")(owner, damage(projectile(owner, gun), owner, sniperKind), scavenge))
                        .to.beNil()
                    expect(api("DamageWeapon")(owner, damage(gun, owner, sniperKind), scavenge)).to.beNil()
                end)
            end
        },
        {
            name = "Scavenger: perk asks for projectile-aware provenance and refills the credited gun",
            func = function()
                local owner, gun = killer()
                local victim = { IsValid = function() return true end, IsPlayer = function() return true end }
                local dmg = damage(projectile(owner, gun), owner, sniperKind)
                ---@type table<string, any>[]
                local calls = {}
                patched({
                    { target = PW, key = "IsEnemy", value = function(a, b) return a == owner and b == victim end },
                    { target = PW.WeaponAmmo, key = "Resupply", value = function(ply, list, opts)
                        calls[#calls + 1] = { ply = ply, weapons = list, opts = opts }
                        return {}
                    end }
                }, function()
                    local perk = setmetatable({}, { __index = assert(PW.Registries.perks.Get("scavenger")) })
                    perk:OnKill(owner, victim, dmg)
                end)
                expect(calls).to.deepEqual({ { ply = owner, weapons = { gun },
                    opts = { fraction = 0.5, maxMagazines = 3 } } })
            end
        }
    }
}
