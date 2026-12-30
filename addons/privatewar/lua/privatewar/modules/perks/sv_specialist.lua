-- Add and retire one earned source without restarting any ordinary perk instance.
local lib = assert(PW.Perks)

function lib._SameApplied(a, b)
    if a == nil then return false end
    local loadout = PW.Loadout
    local same = (loadout ~= nil and rawget(loadout, "SameApplied") or nil)
        --[[@as (fun(a: PW.Loadout, b: PW.Loadout): boolean)?]]
    return same ~= nil and same(a, b) or rawequal(a, b)
end

---@param def PW.Perk
---@param ply Player
---@return PW.Instance
local function construct(def, ply)
    -- Set instance-only fields before OnEquip and retain exact-definition cleanup in the core.
    local source = setmetatable({
        IsValid = function() return not isfunction(def.IsValid) or def:IsValid() end,
        OnEquip = function(self, owner)
            self.PerkSource, self._Definition, self.OnEquip = "specialist", def, def.OnEquip
            if def.OnEquip ~= nil then PW.Call(self, "OnEquip", owner) end
        end
    }, { __index = def })
    return PW.Instance(source, ply)
end

function lib.IsEarned(ply, instance)
    local entry = assert(PW._Perks).players[ply]
    return entry ~= nil and entry.earned ~= nil and entry.earned[instance] == true and instance:IsValid()
end

function lib._MatchesApplied(ply, applied)
    local entry = assert(PW._Perks).players[ply]
    return entry ~= nil and lib._SameApplied(entry.applied, applied)
end

function lib._GrantSpecialist(ply, id, applied, current)
    if not lib._Active() or PW.Ask("PW_CanUseLoadoutKind", ply, "perks") == false then return nil end
    local store = assert(PW._Perks)
    local entry = store.players[ply]
    if entry == nil or not lib._SameApplied(entry.applied, applied) or table.HasValue(entry.ids, id) then return nil end
    local def = store.lookup(id)
    if def == nil or not current() or store.players[ply] ~= entry then return nil end
    local instance = construct(def, ply)
    if not instance:IsValid() or not current() or store.players[ply] ~= entry or not rawequal(store.lookup(id), def)
        or table.HasValue(entry.ids, id) then
        instance:Remove()
        return nil
    end
    local earned = entry.earned or {}
    entry.earned = earned
    earned[instance] = true
    entry.ids[#entry.ids + 1], entry.instances[#entry.instances + 1] = id, instance
    assert(lib._Recompute)(ply)
    if current() and lib.IsEarned(ply, instance) then return instance end
    -- A publish callback may revoke the life. If it left this exact instance installed, retire that instance only.
    if store.players[ply] ~= entry or entry.earned ~= earned or earned[instance] == nil then return nil end
    for index, item in ipairs(entry.instances) do
        if not rawequal(item, instance) then continue end
        table.remove(entry.instances, index)
        table.remove(entry.ids, index)
        earned[instance] = nil
        instance:Remove()
        if store.players[ply] == entry then assert(lib._Recompute)(ply) end
        break
    end
end

function lib._ClearSpecialist(ply)
    local store = assert(PW._Perks)
    local entry = store.players[ply]
    if entry == nil then return end
    local earned = entry.earned
    if earned == nil or next(earned) == nil then return end
    entry.earned = nil
    -- Detach before running callbacks; no old instance may re-enter the event/stat dispatch.
    for index = #entry.instances, 1, -1 do
        if not earned[entry.instances[index]] then continue end
        table.remove(entry.instances, index)
        table.remove(entry.ids, index)
    end
    for instance in pairs(earned) do instance:Remove() end
    if store.players[ply] == entry then assert(lib._Recompute)(ply) end
end
