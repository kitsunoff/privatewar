-- MW Base weapon adapter, server part (T-3.8; changes/planned/mwbase-integration.md sections 5.1 and 5.2; notes/29
-- sections 2.3 and 3). Builds are applied by spawning MW Base's own networked attachment entity per changed slot,
-- exactly as MW Base's CreateAttachmentEntity does but with the explicit slot and index; MW Base's own Attach and
-- build then run synchronously and its own rules (blockers, the attachment limit, MW19_AllowAttachment) decide what
-- sticks. The customization lock closes only MW Base's player paths (its menu task and its net receiver).
if not PW or PW.API ~= 1 then return end

---@param wep any
---@return boolean
local function isMw(wep)
    return IsValid(wep) and istable(wep.Customization) and isfunction(wep.GetAttachmentInUseForSlot)
end

---Static check of a build (05-loadout.md d.15: runs when a class is saved). Reason codes: "unknown_slot",
---"unknown_option", "wrong_slot".
---@param class string
---@param build PW.Build
---@return PW.Build clean, table<PW.SlotId, string> rejected
function ADAPTER:Validate(class, build)
    return PW.MwBase._Validate(PW.MwBase.Customization(class), PW.MwBase.Registry(), build)
end

---@param list string[]
---@param option string
---@return integer?
local function indexOf(list, option)
    for index, value in ipairs(list) do
        if value == option then return index end
    end
    return nil
end

---Spawns one mg_attachment for slot and index, as MW Base's CreateAttachmentEntity does (its Initialize attaches
---and rebuilds on the server at once).
---@param gun PW.MwBaseWeapon
---@param slot integer
---@param index integer
local function spawnAttachment(gun, slot, index)
    local att = ents.Create("mg_attachment") --[[@as Entity]]
    if not IsValid(att) then return end
    att:SetOwner(gun)
    local fields = att --[[@as table<string, any>]]
    fields:SetSlot(slot)
    fields:SetIndex(index)
    att:Spawn()
    att:SetPos(gun:GetPos())
    att:SetParent(gun)
    gun:DeleteOnRemove(att)
end

---Per slot of build, the attachment class in use, false for the slot default (index 1) or a slot the weapon lacks.
---@param gun PW.MwBaseWeapon
---@param build PW.Build
---@return PW.Build
local function readBuild(gun, build)
    ---@type PW.Build
    local result = {}
    for id in pairs(build) do
        local slot = PW.MwBase._SlotOf(gun.Customization, id)
        local att = slot ~= nil and gun:GetAttachmentInUseForSlot(slot) or nil
        local class = att ~= nil and att.ClassName or nil
        result[id] = (att ~= nil and att.Index ~= 1 and isstring(class)) and class --[[@as string]] or false
    end
    return result
end

---Applies build on a live weapon and returns what stuck (section 5.1). Slots apply in ascending order; MW Base
---silently reverts a disallowed pick to the slot default, so the result reads the weapon back.
---@param wep Weapon
---@param build PW.Build
---@return PW.Build
function ADAPTER:Apply(wep, build)
    local gun = wep --[[@as PW.MwBaseWeapon]]
    if not isMw(gun) or not istable(build) then return {} end
    local full = gun:Clip1() >= gun:GetMaxClip1()
    ---@type integer[]
    local slots = {}
    for id in pairs(build) do
        local slot = PW.MwBase._SlotOf(gun.Customization, id)
        if slot ~= nil then slots[#slots + 1] = slot end
    end
    table.sort(slots)
    for _, slot in ipairs(slots) do
        local option = build[tostring(slot)]
        ---@type integer?
        local wanted = nil
        if option == false then
            wanted = 1
        elseif isstring(option) then
            wanted = indexOf(gun.Customization[slot], option --[[@as string]])
        end
        local inUse = gun:GetAttachmentInUseForSlot(slot)
        if wanted ~= nil and (inUse == nil or inUse.Index ~= wanted) then spawnAttachment(gun, slot, wanted) end
    end
    if full then gun:SetClip1(gun:GetMaxClip1()) end
    return readBuild(gun, build)
end

---@param locked boolean
function ADAPTER:SetCustomizationLocked(locked)
    PW.MwBase.SetLocked(locked == true)
end

---Nothing to prepare: spawn presets are client-only and Give adds no reserve ammo (notes/29 section 2.2). The body
---exists so the bot path runs through this adapter.
---@param _ply Player
---@param wep Weapon
function ADAPTER:PrepareForBot(_ply, wep)
    if not isMw(wep) then return end
end

---@param wep Weapon
---@return PW.Recoil
function ADAPTER:GetRecoil(wep)
    local gun = wep --[[@as PW.MwBaseWeapon]]
    local convar = GetConVar("mgbase_sv_recoil")
    local scale = convar ~= nil and convar:GetFloat() or 1
    local recoil = istable(gun.Recoil) and gun.Recoil or {}
    local vertical = istable(recoil.Vertical) and recoil.Vertical or {}
    local horizontal = istable(recoil.Horizontal) and recoil.Horizontal or {}
    local pitch = ((tonumber(vertical[1]) or 0) + (tonumber(vertical[2]) or 0)) / 2
    local yaw = math.max(math.abs(tonumber(horizontal[1]) or 0), math.abs(tonumber(horizontal[2]) or 0))
    return { pitch = pitch * scale, yaw = yaw * scale, affectsBotAim = true }
end

---MW Base marks a head hit with SetDamageCustom(1); anything else lets the core decide.
---@param dmginfo CTakeDamageInfo
---@return boolean?
function ADAPTER:IsHeadshot(dmginfo)
    return dmginfo:GetDamageCustom() == 1 or nil
end

---@param gun PW.MwBaseWeapon
---@param index any
---@return boolean
local function setFiremode(gun, index)
    local modes = gun.Firemodes
    local count = istable(modes) and #modes or 0
    if count < 2 then return false end
    local wanted = (gun:GetFiremode() % count) + 1
    if index ~= nil then
        if not isnumber(index) or index ~= math.floor(index) or index < 1 or index > count then return false end
        wanted = index --[[@as integer]]
    end
    gun:ApplyFiremode(wanted)
    return gun:GetFiremode() == wanted
end

local reachHalf = 2

---Whether a player, NPC or nextbot is in reach of MW Base's melee along the owner's aim. Range and hull size are
---read from the weapon's "Melee" animation, where MW Base's melee task reads them (installed version check).
---@param ply Player
---@param gun PW.MwBaseWeapon
---@return boolean
local function meleeTarget(ply, gun)
    local melee = gun:GetAnimation("Melee")
    if melee == nil or gun:GetAnimation("Melee_Hit") == nil then return false end
    local half = tonumber(melee.Size) or reachHalf
    local from = ply:EyePos()
    local tr = util.TraceHull({ start = from, endpos = from + ply:GetAimVector() * (tonumber(melee.Range) or 0),
        mask = MASK_SHOT, filter = ply, mins = Vector(-half, -half, -half), maxs = Vector(half, half, half) })
    local hit = tr.Entity
    if hit == nil or not IsValid(hit) then return false end
    return hit:IsPlayer() or hit:IsNPC() or hit:IsNextBot()
end

---"firemode": arg is the firemode index, or nil for the next one (MW Base reads its firemode bind from the client).
---"melee": MW Base's own melee task, only with a target in reach (a bot never whiffs). "safety_off": MW Base's own
---raise task. Anything else: false.
---@param ply Player
---@param wep Weapon
---@param action string
---@param arg any
---@return boolean
function ADAPTER:BotAction(ply, wep, action, arg)
    local gun = wep --[[@as PW.MwBaseWeapon]]
    if not isMw(gun) then return false end
    if action == "firemode" then return setFiremode(gun, arg) end
    if action == "safety_off" then
        if not gun:HasFlag("Lowered") then return true end
        gun:TrySetTask("Raise")
        return not gun:HasFlag("Lowered")
    end
    if action ~= "melee" or not IsValid(ply) or gun:GetOwner() ~= ply or not meleeTarget(ply, gun) then return false end
    gun:TrySetTask("Melee")
    return gun:HasFlag("Meleeing")
end
