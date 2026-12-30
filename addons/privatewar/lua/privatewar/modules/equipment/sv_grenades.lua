-- Native grenade delivery and ammo, exact SWEP resolution, return and cooked death drops.
local lib = PW.Equipment --[[@as PW.EquipmentLib]]

---@return PW.EquipmentStore
local function store() return assert(PW._Equipment) end

---@param wep Entity?
---@return boolean
local function isGrenade(wep)
    return wep ~= nil and IsValid(wep) and (wep --[[@as table]]).PWGrenade == true
end

function lib._WeaponEntry(ply, class)
    for position = 1, 2 do
        local slot, index = lib.Position(ply, position)
        local entry = slot ~= nil and lib._Entry(ply, slot, index) or nil
        if entry ~= nil and entry.weapon == class then return slot, index end
    end
end

function lib._Remember(ply, old, new)
    if not isGrenade(new) or old == nil or not IsValid(old) or isGrenade(old) or lib.IsNativeOwned(ply, old) then
        return
    end
    store().previous[ply] = old:GetClass()
end

---@type Player?
local grantingPlayer
---@type string?
local grantingClass
local quietGrant = false

function lib._IsGrantingWeapon(ply, class)
    return grantingPlayer == ply and grantingClass == class
end

function lib._IsQuietGrant(ply, class)
    return quietGrant and lib._IsGrantingWeapon(ply, class)
end

---@param ply Player
---@param class string
---@param quiet? boolean
---@return boolean, any
local function giveEquippedWeapon(ply, class, quiet)
    local oldPlayer, oldClass, oldQuiet = grantingPlayer, grantingClass, quietGrant
    grantingPlayer, grantingClass, quietGrant = ply, class, quiet == true
    -- Give calls PlayerCanPickupWeapon synchronously; this permission never survives the call.
    local ok, result = pcall(ply.Give, ply, class, true)
    grantingPlayer, grantingClass, quietGrant = oldPlayer, oldClass, oldQuiet
    return ok, result
end

function lib._AmmoLimit(ammo)
    if ammo == nil then return 255 end
    local id = game.GetAmmoID(ammo)
    if id < 0 then return 0 end
    local limit = game.GetAmmoMax(id)
    if not isnumber(limit) or limit ~= limit or limit < 1 then return 0 end
    return math.min(255, math.floor(limit))
end

---@param ply Player
---@param class string
---@return Weapon?
local function ownedWeapon(ply, class)
    local wep = ply:GetWeapon(class)
    if not IsValid(wep) or (wep.GetClass ~= nil and wep:GetClass() ~= class) then return nil end
    if wep.GetOwner ~= nil and wep:GetOwner() ~= ply then return nil end
    return wep
end

---@param ply Player
---@param class string
---@param wep Weapon?
local function stripWeapon(ply, class, wep)
    if ply.StripWeapon == nil or (wep == nil and isentity(ply)) then return end
    if wep ~= nil and ownedWeapon(ply, class) ~= wep then return end
    ply:StripWeapon(class)
    -- StripWeapon can detach the entity now but defer deletion until after a same-tick hull trace.
    if wep == nil or not isentity(wep) or not IsValid(wep) or not wep:IsMarkedForDeletion() then return end
    local owner = wep:GetOwner()
    if IsValid(owner) and owner ~= ply then return end
    wep:SetSolid(SOLID_NONE)
end

---@param ply Player
---@param entry PW.EquipmentLiveEntry
function lib._StripEntry(ply, entry)
    if entry.weapon == nil or not IsValid(ply) or ply.GetWeapon == nil then return end
    local wep = ownedWeapon(ply, entry.weapon)
    if entry.native then
        if entry.nativeWeapon == nil then return end -- Installation never owned this reserve.
        if wep ~= nil and wep == entry.nativeWeapon then stripWeapon(ply, entry.weapon, wep) end
        if entry.ammo ~= nil and lib._NativeResourceFree(ply, entry) then ply:SetAmmo(0, entry.ammo) end
        return
    end
    if wep ~= nil and wep.SetDTFloat ~= nil then wep:SetDTFloat(0, 0) end
    stripWeapon(ply, entry.weapon, wep)
    if entry.ammo ~= nil and ply.SetAmmo ~= nil then ply:SetAmmo(0, entry.ammo) end
end

---@param ply Player
---@param entry PW.EquipmentLiveEntry
---@param s PW.EquipmentStore
---@return boolean
local function sameResource(ply, entry, s)
    if store() ~= s or not IsValid(ply) then return false end
    local entries = lib._Entries(ply) or {}
    for _, live in pairs(entries) do
        if live == entry then return true end
        if live.weapon == entry.weapon then return false end
        if live.ammo ~= nil and entry.ammo ~= nil and string.lower(live.ammo) == string.lower(entry.ammo) then
            return false
        end
    end
    return true
end

---@param ply Player
---@param entry PW.EquipmentLiveEntry
---@param target integer
---@param allowGive boolean?
---@param quiet boolean?
---@return boolean, function?
function lib._StageAmmo(ply, entry, target, allowGive, quiet)
    local ammo, class = entry.ammo, entry.weapon
    if ammo == nil or class == nil then return true end
    local s = store()
    local original = ply:GetAmmoCount(ammo)
    local existing = ownedWeapon(ply, class)
    local previousNative = entry.nativeWeapon
    if entry.native and ((existing ~= nil and existing ~= previousNative)
        or not lib._NativeResourceFree(ply, entry)) then
        return false
    end
    local occupied = isentity(ply) and ply:GetActiveWeapon() or nil
    local gave = existing == nil and allowGive == true
    if gave then giveEquippedWeapon(ply, class, entry.native == true and quiet == true) end
    local wep = ownedWeapon(ply, class)
    local function rollback()
        if not sameResource(ply, entry, s) then return end
        if gave and wep ~= nil then stripWeapon(ply, class, wep) end
        if entry.native then
            entry.nativeWeapon = previousNative
            if not lib._NativeResourceFree(ply, entry) then return end
        end
        if ply:GetAmmoCount(ammo) ~= original then pcall(ply.SetAmmo, ply, original, ammo) end
    end
    if wep == nil or not lib._EntryCurrent(ply, entry) then
        rollback()
        return false
    end
    local matches = not isentity(wep) or (entry.native and lib._NativeAmmoMatches(wep, ammo))
        or (not entry.native and wep:GetPrimaryAmmoType() == game.GetAmmoID(ammo))
    if not matches then
        rollback()
        return false
    end
    if quiet and gave and isentity(ply) and ply:GetActiveWeapon() == wep and occupied ~= wep then
        if entry.native then rollback() return false end
        if occupied == nil or not IsValid(occupied) then rollback() return false end
        ply:SelectWeapon(occupied:GetClass())
    end
    if entry.native then
        if gave then PW.Adapters.CallFor(wep, "SuppressDefaultAmmo", wep) end
        entry.nativeWeapon = wep
        if not lib._NativeResourceFree(ply, entry) or not lib._EntryCurrent(ply, entry) then rollback() return false end
    end
    local reserve = entry.native and target - math.max(0, wep:Clip1()) or target
    if reserve < 0 then rollback() return false end
    if ply:GetAmmoCount(ammo) ~= reserve then pcall(ply.SetAmmo, ply, reserve, ammo) end
    if ownedWeapon(ply, class) ~= wep then rollback() return false end
    local after = entry.native and lib._NativeCount(ply, wep, ammo) or ply:GetAmmoCount(ammo)
    if after ~= target then rollback() return false end
    return true, rollback
end

function lib._MirrorSpawn(ply, entry)
    if entry.weapon == nil then return true end
    -- The injected store accepts a provisioner with only the legacy HasWeapon/SetAmmo contract.
    if ply.GetWeapon == nil or ply.GetAmmoCount == nil then
        if not ply:HasWeapon(entry.weapon) then
            local ok, result = giveEquippedWeapon(ply, entry.weapon)
            if not ok then error(result, 0) end
        end
        if ply.SetAmmo ~= nil and entry.ammo ~= nil then ply:SetAmmo(entry.count, entry.ammo) end
        return ply:HasWeapon(entry.weapon)
    end
    local ok = lib._StageAmmo(ply, entry, entry.count, true, entry.native)
    return ok
end

function lib._ReturnTo(ply)
    if not IsValid(ply) or not ply:Alive() then return nil end
    ---@type string[]
    local owned = {}
    ---@type table<string, boolean>
    local grenades = {}
    for _, wep in ipairs(ply:GetWeapons()) do
        local class = wep:GetClass()
        owned[#owned + 1] = class
        if isGrenade(wep) or lib.IsNativeOwned(ply, wep) then grenades[class] = true end
    end
    ---@type string[]
    local candidates = {}
    candidates[#candidates + 1] = store().previous[ply]
    local before = ply:GetPreviousWeapon()
    if IsValid(before) and (before --[[@as Entity]]):IsWeapon() then
        candidates[#candidates + 1] = (before --[[@as Weapon]]):GetClass()
    end
    local class = lib._ReturnWeapon(candidates, owned, grenades)
    if class ~= nil then ply:SelectWeapon(class) end
    return class
end

function lib._AfterThrow(ply, slot, count, index)
    if not lib._ShouldSwitchBack(count) then return end
    local s, entry = store(), lib._Entry(ply, slot, index)
    if entry == nil then return end
    timer.Simple(lib.SwitchDelay, function()
        if store() ~= s or not IsValid(ply) or not ply:Alive() or not lib._EntryCurrent(ply, entry) then return end
        local active = ply:GetActiveWeapon()
        if isGrenade(active) and active:GetClass() == entry.weapon and lib._ShouldSwitchBack(entry.count) then
            lib._ReturnTo(ply)
        end
    end)
end

function lib._Release(ply, wep, opts)
    if isentity(ply) and not IsValid(wep) then return false end
    local class = wep:GetClass()
    if isentity(ply) and (ownedWeapon(ply, class) ~= wep or ply:GetActiveWeapon() ~= wep) then
        return false
    end
    local slot, index = lib._WeaponEntry(ply, class)
    if slot == nil then return false end
    local before = lib._Entry(ply, slot, index)
    local entry = lib._UsableEntry(ply, slot, index)
    if entry == nil or entry.native or entry ~= before or (entry.ammo ~= nil and ply:GetAmmoCount(entry.ammo) < 1) then
        return false
    end
    if isentity(ply) and (not IsValid(wep) or ownedWeapon(ply, class) ~= wep) then return false end
    local use = { cooked = opts and opts.cooked, drop = opts and opts.drop, weapon = wep }
    if not lib._Spend(ply, slot, entry, use) then return false end
    store().afterThrow(ply, slot, entry.count, index)
    return true
end

function lib.BotThrowing(ply, now)
    local s = store()
    local untilTime = s.throwing[ply]
    return untilTime ~= nil and (now or s.clock()) < untilTime
end

---@param ply Player
---@param entry PW.EquipmentLiveEntry
---@param hold number
local function pollReturn(ply, entry, hold)
    local s, started = store(), store().clock()
    s.throwing[ply] = started + lib.BotPollMax
    local name = "pw_bot_throw_" .. ply:EntIndex()
    timer.Create(name, lib.BotPoll, math.ceil(lib.BotPollMax / lib.BotPoll) + 1, function()
        local current = store() == s and IsValid(ply) and lib._EntryCurrent(ply, entry)
        local active = current and ply:GetActiveWeapon() or nil
        local holding = active ~= nil and isGrenade(active) and active:GetClass() == entry.weapon
        local due = current and lib._BotReturnDue(s.clock() - started, holding, hold, lib.BotPollMax) or "stop"
        if due == "wait" then return end
        if due == "return" then lib._ReturnTo(ply) end
        s.throwing[ply] = nil
        timer.Remove(name)
    end)
end

function lib._BotThrow(ply, slot, entry, opts)
    if entry.native then return false end
    local class = assert(entry.weapon)
    if not ply:HasWeapon(class) and not lib._MirrorSpawn(ply, entry) then return false end
    local wep = ownedWeapon(ply, class)
    if wep == nil or not lib._EntryCurrent(ply, entry) or not lib._Playable(ply) then return false end
    local active = ply:GetActiveWeapon()
    if IsValid(active) and not isGrenade(active) then store().previous[ply] = active:GetClass() end
    ply:SelectWeapon(class)
    local use = { cooked = opts and opts.cooked, drop = opts and opts.drop, weapon = wep }
    local thrown = lib._Spend(ply, slot, entry, use)
    if lib._EntryCurrent(ply, entry) then pollReturn(ply, entry, thrown and lib.BotHold or 0) end
    return thrown
end

function lib._Inflictor(owner, wep, class, fallback)
    if wep ~= nil and IsValid(wep) and wep:GetOwner() == owner then return wep end
    if class ~= nil and IsValid(owner) and owner:IsPlayer() then
        local held = (owner --[[@as Player]]):GetWeapon(class)
        if IsValid(held) then return held end
    end
    return fallback
end

function lib._DropOnDeath(ply)
    local wep = IsValid(ply) and ply:GetActiveWeapon() or nil
    if not isGrenade(wep) or store().phase() ~= "LIVE" then return false end
    local grenade = wep --[[@as Weapon]]
    local slot, index = lib._WeaponEntry(ply, grenade:GetClass())
    local entry = slot ~= nil and lib._Entry(ply, slot, index) or nil
    if entry == nil or not lib._EntryCurrent(ply, entry) or ownedWeapon(ply, grenade:GetClass()) ~= grenade then
        return false
    end
    local def = store().lookup(entry.id)
    local start = (grenade --[[@as table]]):PWCookStart() --[[@as number]]
    local cooked = lib._DeathDrop(start, store().clock(), def ~= nil and def.Cook == true, lib.CookCap)
    if cooked == nil then return false end
    grenade:SetDTFloat(0, 0)
    return PW.Call(entry.instance, "OnUse", ply, { cooked = cooked, death = true, weapon = grenade }) ~= false
end
