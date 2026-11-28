-- TFA weapon adapter, server part (T-3.7; changes/planned/tfa-integration.md sections 5.3 to 5.5; notes/33
-- section 3). Builds are applied through TFA's own SetTFAAttachment without force, under the adapter's lock bypass
-- (PW._Tfa.applying), so TFA's own checks (exclusions, dependencies, the attachment's CanAttach and TFA_CanAttach)
-- decide what sticks; the result reads the weapon back.
if not PW or PW.API ~= 1 then return end

---Static check of a build (05-loadout.md d.15: runs when a class is saved). Reason codes: "unknown_slot",
---"unknown_option", "excluded", "missing_dependency". The attachment's own CanAttach needs a live weapon: only
---Apply reports it, as what stuck.
---@param class string
---@param build PW.Build
---@return PW.Build clean, table<PW.SlotId, string> rejected
function ADAPTER:Validate(class, build)
    local stored = PW.Tfa.Stored(class) or {}
    local deps = istable(stored.AttachmentDependencies) and stored.AttachmentDependencies or nil
    local excl = istable(stored.AttachmentExclusions) and stored.AttachmentExclusions or nil
    local slots = PW.Tfa.ClassSlots(class)
    return PW.Tfa._ValidateBuild(slots, build, deps, excl)
end

---The option id selected in a category of a live weapon, nil when none.
---@param gun PW.TfaWeapon
---@param cat integer
---@return string?
local function selected(gun, cat)
    local id = PW.Tfa._ReadBuild(gun.Attachments, { [tostring(cat)] = false })[tostring(cat)]
    return isstring(id) and id --[[@as string]] or nil
end

---Pass 1 detaches what the build clears; then attach passes until one attaches nothing, so dependencies attach
---after what they need (at most one pass per wanted option, plus the last empty one).
---@param gun PW.TfaWeapon
---@param effective table<integer, string|false>
local function applyPasses(gun, effective)
    ---@type integer[]
    local cats = table.GetKeys(effective) --[[@as integer[] ]]
    table.sort(cats)
    local wanted = 0
    for _, cat in ipairs(cats) do
        local option = effective[cat]
        if option == false and selected(gun, cat) ~= nil then
            gun:SetTFAAttachment(cat, "", true, false)
        elseif option ~= false then
            wanted = wanted + 1
        end
    end
    for _ = 1, wanted + 1 do
        local attached = 0
        for _, cat in ipairs(cats) do
            local option = effective[cat]
            if option ~= false and selected(gun, cat) ~= option and gun:SetTFAAttachment(cat, option, true, false) then
                attached = attached + 1
            end
        end
        if attached == 0 then break end
    end
end

---Applies build on a live weapon and returns what stuck (section 5.3). Unnamed slots and hidden categories get the
---class default; the weapon is sealed against TFA's delayed default selection (section 5.5).
---@param wep Weapon
---@param build PW.Build
---@return PW.Build
function ADAPTER:Apply(wep, build)
    local gun = wep --[[@as PW.TfaWeapon]]
    if not IsValid(gun) or not gun.IsTFAWeapon or not gun.HasInitAttachments or not istable(build) then return {} end
    local store, lib = PW._Tfa, PW.Tfa
    local slots = lib.ClassSlots(gun:GetClass())
    local effective = lib._EffectiveBuild(slots, build)
    local clip = gun:Clip1()
    local oldCapacity = math.floor(tonumber(gun:GetStatL("Primary.ClipSize")) or 0)
    store.applying[gun] = true
    store.pending[gun] = nil
    local ok, problem = pcall(applyPasses, gun, effective)
    store.applying[gun] = nil
    if not ok then error(problem, 0) end
    local newCapacity = math.floor(tonumber(gun:GetStatL("Primary.ClipSize")) or 0)
    if newCapacity > 0 and newCapacity ~= oldCapacity then
        gun:SetClip1(lib._ClipAfterApply(clip, oldCapacity, newCapacity))
    end
    return lib._ReadBuild(gun.Attachments, build)
end

---@param locked boolean
function ADAPTER:SetCustomizationLocked(locked)
    PW.Tfa.SetLocked(locked == true)
end

---Bots read no client ConVars and have no saved choices: nothing to prepare (notes/33 section 8).
---@param _ply Player
---@param wep Weapon
function ADAPTER:PrepareForBot(_ply, wep)
    if not (wep --[[@as PW.TfaWeapon]]).IsTFAWeapon then return end
end

---"firemode": TFA's own cycle on the server, only with selective fire (the last mode is safe, which the cycle never
---selects) and while the weapon is idle. "melee": not in this change (section 10 question 4).
---@param _ply Player
---@param wep Weapon
---@param action string
---@param _arg any
---@return boolean
function ADAPTER:BotAction(_ply, wep, action, _arg)
    local gun = wep --[[@as PW.TfaWeapon]]
    if not IsValid(gun) or not gun.IsTFAWeapon or action ~= "firemode" then return false end
    local modes = gun:GetStatL("FireModes")
    local tfa = rawget(_G, "TFA") --[[@as TFALib]]
    if not istable(modes) or #modes <= 2 or gun:GetStatus() ~= tfa.Enum.STATUS_IDLE then return false end
    gun:CycleFireMode()
    return true
end
