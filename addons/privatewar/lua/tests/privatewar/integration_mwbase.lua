-- T-3.8 MW Base integration addon (TASKS.md, "Mandatory test cases" T-3.6 to T-3.8;
-- changes/planned/mwbase-integration.md sections 5 and 8.1; notes/29). The helper cases are pure and need only the
-- addon privatewar-mwbase. In-game cases need MW Base and at least the Assault Rifles pack: without MW Base they are
-- skipped with one log line, never passed silently.

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.MwBaseLib
local function lib()
    return must(rawget(PW, "MwBase") --[[@as PW.MwBaseLib?]])
end

---@type table<string, boolean>
local logged = {}

---Skip rule of the pure cases: the addon privatewar-mwbase must be mounted. Logs the reason once.
---@return boolean
local function noAddon()
    if rawget(PW, "MwBase") ~= nil then return false end
    if not logged.addon then
        logged.addon = true
        print("[PW] MW Base helper cases SKIPPED: PW.MwBase is missing, the addon privatewar-mwbase is not mounted")
    end
    return true
end

---@param a number?
---@param b number
---@return boolean
local function near(a, b)
    return a ~= nil and math.abs(a - b) < 1e-6
end

---A small MW-shaped weapon table for the pure helpers.
---@return table<string, any>
local function fakeSwep()
    return {
        ClassName = "mg_fake_ar",
        PrintName = "Fake AR",
        SubCategory = "Assault Rifles",
        Primary = { RPM = 600, ClipSize = 30.5, Automatic = true, BurstRounds = 1 },
        Bullet = { Damage = { 30, 20 }, DropOffStartRange = 10, EffectiveRange = 40, NumBullets = 1 },
        Recoil = { Vertical = { 1, 3 }, Horizontal = { -2, 1 } },
        Cone = { Hip = 2, Ads = 0.5 },
        Animations = {
            Ads_In = { Fps = 60, Length = 0.6 },
            Sprint_Out = { Fps = 30, Length = 0.3 },
            Reload = { Fps = 30, Length = 2 }
        }
    }
end

local skipLogged = false

---Skip rule of the in-game cases: MW Base and the addon privatewar-mwbase must be installed. Logs the reason once.
---@return boolean
local function noMw()
    if rawget(_G, "MW_ATTS") ~= nil and rawget(PW, "MwBase") ~= nil and weapons.GetStored("mg_base") ~= nil then
        return false
    end
    if not skipLogged then
        skipLogged = true
        ---@type string[]
        local seen = {}
        for _, addon in ipairs(engine.GetAddons() --[[@as table<string, any>[] ]]) do
            local title = tostring(addon.title)
            local lower = string.lower(title)
            if tostring(addon.wsid) == "2459720887" or string.find(lower, "modern warfare", 1, true)
                or string.find(lower, "wokefare", 1, true) then
                seen[#seen + 1] = string.format("%s (%s, mounted=%s)", title, tostring(addon.wsid),
                    tostring(addon.mounted))
            end
        end
        print("[PW] MW Base integration cases SKIPPED: MW_ATTS=" .. tostring(rawget(_G, "MW_ATTS") ~= nil) ..
            ", PW.MwBase=" .. tostring(rawget(PW, "MwBase") ~= nil) .. "; Workshop items named MW: " ..
            (#seen > 0 and table.concat(seen, "; ") or "none"))
    end
    return true
end

---@return PW.Adapter
local function adapter()
    local registry = must(rawget(PW, "WeaponAdapters") --[[@as PW.Registry?]])
    local found = registry.Get("mwbase") --[[@as PW.Adapter?]]
    assert(found ~= nil, "the mwbase adapter is not registered: is addons/privatewar-mwbase deployed and mounted?")
    return found
end

---@param method string
---@param ... any
---@return any
local function call(method, ...)
    return PW.Adapters.Call(adapter(), method, ...)
end

---@param list PW.Option[]
---@return PW.OptionId[]
local function ids(list)
    ---@type PW.OptionId[]
    local result = {}
    for _, option in ipairs(list) do result[#result + 1] = option.id end
    return result
end

---The guns of the installed packs, of category when given.
---@param category? string
---@return string[]
local function guns(category)
    ---@type string[]
    local result = {}
    for _, info in ipairs(call("ListWeapons") --[[@as PW.WeaponInfo[] ]]) do
        if info.kind == "gun" and (category == nil or info.category == category) then
            result[#result + 1] = info.class
        end
    end
    return result
end

---@class PWTestMwPick
---@field class string
---@field slot PW.SlotId
---@field options PW.OptionId[]

---The first AR with a functional slot that offers two options; filter may ask for more.
---@param filter? fun(class: string, slot: PW.Slot, options: PW.OptionId[]): boolean
---@return PWTestMwPick?
local function find(filter)
    for _, class in ipairs(guns("ar")) do
        for _, slot in ipairs(call("GetSlots", class, nil) --[[@as PW.Slot[] ]]) do
            local options = ids(call("GetOptions", class, slot.id) --[[@as PW.Option[] ]])
            if not slot.cosmetic and #options >= 2 and (filter == nil or filter(class, slot, options)) then
                return { class = class, slot = slot.id, options = options }
            end
        end
    end
    return nil
end

---@return PWTestMwPick
local function pick()
    return must(find(nil))
end

---@param state table<string, any>
---@param key "a"|"b"
---@return Player
local function bot(state, key)
    local pool = state.pool --[[@as table<string, Player>]]
    local found = pool[key]
    if found == nil or not IsValid(found) then
        found = player.CreateNextBot("PW mw test " .. key)
        assert(IsValid(found), "could not create a bot: needs a listen server with free slots")
        pool[key] = found
    end
    if not found:Alive() then found:Spawn() end
    return found
end

---Gives class to ply through the ammo module (the loadout path); a held copy is stripped first.
---@param ply Player
---@param class string
---@return PW.MwBaseWeapon
local function give(ply, class)
    if ply:HasWeapon(class) then ply:StripWeapon(class) end
    local wep = must(PW.WeaponAmmo.Give(ply, class, { magazines = 1 }))
    assert(IsValid(wep), "could not give " .. class .. " to " .. ply:Nick())
    return wep --[[@as PW.MwBaseWeapon]]
end

---The attachment class in use in a slot, false for the slot default.
---@param wep PW.MwBaseWeapon
---@param slot PW.SlotId
---@return string|false
local function installed(wep, slot)
    local att = wep:GetAttachmentInUseForSlot(must(tonumber(slot)) --[[@as integer]])
    if att == nil or att.Index == 1 or not isstring(att.ClassName) then return false end
    return att.ClassName --[[@as string]]
end

---@class PWTestMwConflict
---@field class string
---@field build PW.Build
---@field first PW.SlotId the slot whose option sticks
---@field refused PW.SlotId the slot whose option MW Base reverts
---@field wanted PW.OptionId

---@param list any
---@param value any
---@return boolean
local function listHas(list, value)
    return istable(list) and value ~= nil and table.HasValue(list --[[@as table]], value)
end

---Whether attachment a, in use, makes MW Base refuse attachment b (its GetBlockerAttachment rules: a's
---ExcludedAttachments or ExcludedCategories, or b's ExcludedByAttachments or ExcludedByCategories).
---@param a table<string, any>
---@param b table<string, any>
---@param aId string
---@param bId string
---@return boolean
local function blocks(a, b, aId, bId)
    return listHas(a.ExcludedAttachments, bId) or listHas(a.ExcludedCategories, b.Category)
        or listHas(b.ExcludedByAttachments, aId) or listHas(b.ExcludedByCategories, a.Category)
end

---A pair the installed pack blocks one way only through MW Base's blocker rules, the blocking option in the lower
---slot (applied first), in two different slots of one class; found at run time.
---@param class string
---@return PWTestMwConflict?
local function blockerIn(class)
    local atts = lib().Registry()
    ---@type table<PW.OptionId, PW.SlotId>
    local slotOf = {}
    for _, slot in ipairs(call("GetSlots", class, nil) --[[@as PW.Slot[] ]]) do
        for _, id in ipairs(ids(call("GetOptions", class, slot.id) --[[@as PW.Option[] ]])) do slotOf[id] = slot.id end
    end
    for a, sa in pairs(slotOf) do
        local attA = atts[a] --[[@as table<string, any>]]
        for b, sb in pairs(slotOf) do
            local attB = atts[b] --[[@as table<string, any>]]
            if must(tonumber(sa)) < must(tonumber(sb)) and blocks(attA, attB, a, b)
                and not blocks(attB, attA, b, a) then
                return { class = class, build = { [sa] = a, [sb] = b }, first = sa, refused = sb, wanted = b }
            end
        end
    end
    return nil
end

---@type PWTestMwConflict|false|nil
local conflictCache = nil

---@return PWTestMwConflict?
local function conflict()
    if conflictCache == nil then
        conflictCache = false
        for _, class in ipairs(guns(nil)) do
            local found = blockerIn(class)
            if found ~= nil then
                conflictCache = found
                break
            end
        end
    end
    return conflictCache ~= false and conflictCache --[[@as PWTestMwConflict]] or nil
end

---@return boolean
local function noConflict()
    if noMw() then return true end
    if conflict() ~= nil then return false end
    if not logged.conflict then
        logged.conflict = true
        print("[PW] mwbase: conflicting-build case SKIPPED: no installed MW pack blocks one offered option " ..
            "with another")
    end
    return true
end

---The first reload animation of a weapon: "Reload", else the first name starting with "reload".
---@param wep PW.MwBaseWeapon
---@return string
local function reloadName(wep)
    if wep:GetAnimation("Reload") ~= nil then return "Reload" end
    ---@type string[]
    local names = {}
    for name in pairs(wep.Animations) do
        if isstring(name) and string.StartsWith(string.lower(name), "reload") then names[#names + 1] = name end
    end
    table.sort(names)
    return must(names[1])
end

---A copy of the stat tables of a stored class, to show that no build writes into them.
---@param class string
---@return table<string, any>
local function storedSnapshot(class)
    local stored = must(weapons.GetStored(class)) --[[@as table<string, any>]]
    return table.Copy({ Bullet = stored.Bullet, Recoil = stored.Recoil, Primary = stored.Primary, Cone = stored.Cone,
        Animations = stored.Animations }) --[[@as table<string, any>]]
end

---@param state table<string, any>
local function restoreNative(state)
    hook.Remove("PW_PlayerLoadout", "PW test mw native loadout")
    for _, ply in pairs(state.pool --[[@as table<string, Player>]]) do
        PW.BotInput.SetScripted(ply, nil)
        if IsValid(ply) then
            PW.SetStatMods(ply, {})
            ply:Kick("PW mw test finished")
        end
    end
    local native = state.native --[[@as { ownsMatch: boolean }]]
    if native.ownsMatch then
        must(PW.Match).Abort("MW Base native fixture finished")
        native.ownsMatch = false
    end
    for name, value in pairs(state.saved --[[@as table<string, string>]]) do must(GetConVar(name)):SetString(value) end
    lib().SetLocked(true)
end

local known = { ar = true, smg = true, sniper = true, shotgun = true, pistol = true, lmg = true, special = true }

return {
    groupName = "PW MW Base integration",
    beforeAll = function(state)
        state.pool = {}
        state.saved = {}
        state.native = { ownsMatch = false } -- case state is copied; retain ownership in the shared fixture table
    end,
    afterAll = function(state)
        if rawget(PW, "MwBase") ~= nil and rawget(_G, "MW_ATTS") ~= nil then restoreNative(state) end
    end,
    cases = {
        {
            name = "Helpers: SubCategory maps to categories; launchers and melee get their kinds and slots",
            skip = noAddon,
            func = function()
                local categories = lib().Categories
                expect(categories["assault rifles"]).to.equal("ar")
                expect(categories["submachine guns"]).to.equal("smg")
                expect(categories["shotguns"]).to.equal("shotgun")
                expect(categories["sniper rifles"]).to.equal("sniper")
                expect(categories["marksman rifles"]).to.equal("sniper")
                expect(categories["light machine guns"]).to.equal("lmg")
                expect(categories["lightmachine guns"]).to.equal("lmg")
                expect(categories["pistols"]).to.equal("pistol")
                expect(categories["launchers"]).to.equal("special")
                expect(table.Count(categories)).to.equal(9)
                local ar = lib()._InfoFrom(fakeSwep())
                expect(ar).to.deepEqual({ class = "mg_fake_ar", name = "Fake AR", kind = "gun", category = "ar",
                    slot = 1 })
                local pistol = lib()._InfoFrom({ ClassName = "mg_p", SubCategory = "PISTOLS" })
                expect(pistol.category).to.equal("pistol")
                expect(pistol.slot).to.equal(2)
                expect(pistol.name).to.equal("mg_p")
                local launcher = lib()._InfoFrom({ ClassName = "mg_l", SubCategory = "Launchers",
                    UseLauncherLogic = true })
                expect(launcher.kind).to.equal("launcher")
                expect(launcher.category).to.equal("special")
                expect(launcher.slot).to.equal(1)
                expect(lib()._InfoFrom({ ClassName = "mg_e", Explosive = {} }).kind).to.equal("launcher")
                local melee = lib()._InfoFrom({ ClassName = "mg_m", SubCategory = "Melee" })
                expect(melee.kind).to.equal("melee")
                expect(melee.slot).to.equal(3)
                expect(melee.category).to.beNil()
                -- A SubCategory outside the table (the installed "Specials") gets no category, never a guess.
                local special = lib()._InfoFrom({ ClassName = "mg_s", SubCategory = "Specials" })
                expect(special.category).to.beNil()
                expect(special.kind).to.equal("gun")
            end
        },
        {
            name = "Helpers: animation length is case-insensitive and merges Base animations",
            skip = noAddon,
            func = function()
                local animations = {
                    Reload = { Fps = 30, Length = 2 },
                    reload_empty = { Base = "Reload", Length = 3 },
                    Ads_In = { Fps = 60, Length = 0.6 },
                    Broken = { Fps = "x", Length = 1 }
                }
                expect(near(lib()._AnimLength(animations, "RELOAD"), 2)).to.beTrue()
                expect(near(lib()._AnimLength(animations, "Reload_Empty"), 3)).to.beTrue()
                expect(near(lib()._AnimLength(animations, "ads_in"), 0.3)).to.beTrue()
                expect(lib()._AnimLength(animations, "Missing")).to.beNil()
                expect(lib()._AnimLength(animations, "Broken")).to.beNil()
                expect(lib()._AnimLength(nil, "Reload")).to.beNil()
                -- The merge copies: the base animation itself is unchanged.
                expect(animations.Reload.Length).to.equal(2)
            end
        },
        {
            name = "Helpers: stats read damage per trigger pull, ranges in metres and timings from animations",
            skip = noAddon,
            func = function()
                local stats = lib()._StatsFrom(fakeSwep())
                expect(stats.damageNear).to.equal(30)
                expect(stats.damageFar).to.equal(20)
                expect(stats.rangeNear).to.equal(10)
                expect(stats.rangeFar).to.equal(50)
                expect(stats.rpm).to.equal(600)
                expect(stats.magazine).to.equal(30)
                expect(near(stats.adsTime, 0.3)).to.beTrue()
                expect(stats.pellets).to.equal(1)
                expect(stats.recoil).to.equal(2)
                expect(stats.spread).to.equal(2)
                expect(near(stats.sprintToFire, 0.3)).to.beTrue()
                expect(stats.moveMult).to.beNil()
                -- A shotgun's damage is already per trigger pull: not multiplied by the pellets.
                local shotgun = fakeSwep()
                shotgun.Bullet.NumBullets = 8
                expect(lib()._StatsFrom(shotgun).damageNear).to.equal(30)
                expect(lib()._StatsFrom(shotgun).pellets).to.equal(8)
                -- No fall-off start reads as 0; non-number inputs give nil for their field only.
                local odd = fakeSwep()
                local oddBullet = odd.Bullet --[[@as table<string, any>]]
                local oddPrimary = odd.Primary --[[@as table<string, any>]]
                oddBullet.DropOffStartRange = nil
                oddBullet.EffectiveRange = "far"
                oddPrimary.RPM = nil
                odd.Recoil = nil
                local partial = lib()._StatsFrom(odd)
                expect(partial.rangeNear).to.equal(0)
                expect(partial.rangeFar).to.beNil()
                expect(partial.rpm).to.beNil()
                expect(partial.recoil).to.beNil()
                expect(partial.damageNear).to.equal(30)
                expect(lib()._StatsFrom({})).to.deepEqual({})
            end
        },
        {
            name = "Helpers: option stats are ratios of the changed copy and omit unchanged fields",
            skip = noAddon,
            func = function()
                local base = fakeSwep()
                expect(lib()._OptionStats(base, table.Copy(base))).to.beNil()
                local changed = table.Copy(base) --[[@as table<string, any>]]
                changed.Bullet.Damage = { 45, 30 }
                changed.Bullet.EffectiveRange = 90
                changed.Primary.ClipSize = 40.5
                changed.Cone.Hip = 1
                changed.Cone.Ads = 1
                changed.Animations.Reload = { Fps = 30, Length = 1 }
                local stats = must(lib()._OptionStats(base, changed))
                expect(near(stats.damage, 1.5)).to.beTrue()
                expect(near(stats.range, 2)).to.beTrue()
                expect(stats.magazineAdd).to.equal(10)
                expect(near(stats.spread, 0.5 * 2 ^ 0.5)).to.beTrue()
                expect(near(stats.reloadTime, 0.5)).to.beTrue()
                expect(stats.rpm).to.beNil()
                expect(stats.recoil).to.beNil()
                expect(stats.adsTime).to.beNil()
                expect(stats.sprintToFire).to.beNil()
                local faster = table.Copy(base) --[[@as table<string, any>]]
                faster.Primary.RPM = 900
                faster.Recoil.Vertical = { 0.5, 1.5 }
                faster.Animations.Ads_In = { Fps = 60, Length = 0.3 }
                faster.Animations.Sprint_Out = { Fps = 30, Length = 0.6 }
                expect(lib()._OptionStats(base, faster)).to.deepEqual({ rpm = 1.5, recoil = 0.5, adsTime = 0.5,
                    sprintToFire = 2 })
            end
        },
        {
            name = "Helpers: fire kind and input rules follow Automatic, BurstRounds, Lowered and UseLauncherLogic",
            skip = noAddon,
            func = function()
                expect(lib()._FireKind({ lowered = false }, { Automatic = true, BurstRounds = 1 })).to.equal("auto")
                expect(lib()._FireKind({ lowered = false }, { Automatic = false, BurstRounds = 3 })).to.equal("burst")
                expect(lib()._FireKind({ lowered = false }, { Automatic = false })).to.equal("semi")
                expect(lib()._FireKind({ lowered = true }, { Automatic = true })).to.equal("safe")
                local auto = lib()._BotRules(fakeSwep())
                expect(auto.releaseBetweenShots).to.beFalse()
                expect(auto.reloadTap).to.beFalse()
                expect(auto.reloadTapMax).to.equal(0.3)
                expect(auto.forbidWithAttack).to.equal(IN_USE)
                expect(auto.forbidWithReload).to.equal(IN_USE)
                expect(auto.noSprintWhileFiring).to.beTrue()
                expect(near(auto.sprintToFire, 0.3)).to.beTrue()
                expect(auto.reselectEveryTick).to.beTrue()
                local burst = fakeSwep()
                burst.Primary.BurstRounds = 3
                expect(lib()._BotRules(burst).releaseBetweenShots).to.beTrue()
                local semi = fakeSwep()
                semi.Primary.Automatic = false
                local semiAnimations = semi.Animations --[[@as table<string, any>]]
                semiAnimations.Sprint_Out = nil
                expect(lib()._BotRules(semi).releaseBetweenShots).to.beTrue()
                expect(lib()._BotRules(semi).sprintToFire).to.equal(0.25)
                -- GetFireInfo of the adapter on a weapon-shaped table: the ADS key follows UseLauncherLogic.
                local registry = rawget(PW, "WeaponAdapters") --[[@as PW.Registry?]]
                local found = registry ~= nil and registry.Get("mwbase") or nil
                if found == nil or not SERVER then return end
                ---@param flags table<string, boolean>
                ---@param swep table<string, any>
                ---@return table<string, any>
                local function weapon(flags, swep)
                    swep.HasFlag = function(_, name) return flags[name] == true end
                    return swep
                end
                local info = PW.Adapters.Call(found --[[@as PW.Adapter]], "GetFireInfo",
                    weapon({}, fakeSwep())) --[[@as PW.FireInfo]]
                expect(info).to.deepEqual({ kind = "auto", burst = 1, rpm = 600, adsKey = IN_ATTACK2 })
                local launcher = fakeSwep()
                launcher.UseLauncherLogic = true
                launcher.Primary.BurstRounds = 3
                launcher.Primary.Automatic = false
                launcher.Projectile = { Speed = 3000, Gravity = 8 }
                info = PW.Adapters.Call(found --[[@as PW.Adapter]], "GetFireInfo",
                    weapon({ Lowered = true }, launcher)) --[[@as PW.FireInfo]]
                expect(info).to.deepEqual({ kind = "safe", burst = 3, rpm = 600, adsKey = IN_ATTACK,
                    projectileSpeed = 3000, projectileGravity = 8 })
            end
        },
        {
            name = "IsHeadshot: the MW head marker answers true, anything else nil",
            skip = function() return noAddon() or not SERVER end,
            func = function()
                ---@param custom integer
                ---@return CTakeDamageInfo
                local function dmg(custom)
                    return { GetDamageCustom = function() return custom end } --[[@as any]]
                end
                expect(call("IsHeadshot", dmg(1))).to.beTrue()
                expect(call("IsHeadshot", dmg(0))).to.beNil()
                expect(call("IsHeadshot", dmg(2))).to.beNil()
            end
        },
        {
            name = "Validate: unknown slot, unknown option and wrong slot are rejected; false is kept",
            skip = noAddon,
            func = function()
                local customization = { [1] = { "a_def", "a1", "a2", "a_gone" }, [2] = { "b_def", "b1" },
                    [-999] = { "conv" }, BaseClass = { "x" } }
                ---@type table<string, MwAttachment>
                local atts = { a_def = { Category = "Barrels" }, a1 = { Name = "A one" },
                    a2 = { CosmeticChange = true },
                    b_def = { CosmeticChange = true }, b1 = { CosmeticChange = true }, conv = {} }
                local clean, rejected = lib()._Validate(customization, atts, { ["1"] = "a1", ["2"] = false,
                    ["3"] = "b1", ["-999"] = "conv" })
                expect(clean).to.deepEqual({ ["1"] = "a1", ["2"] = false })
                expect(rejected).to.deepEqual({ ["3"] = "unknown_slot", ["-999"] = "unknown_slot" })
                _, rejected = lib()._Validate(customization, atts, { ["1"] = "zzz" })
                expect(rejected["1"]).to.equal("unknown_option")
                _, rejected = lib()._Validate(customization, atts, { ["1"] = "b1" })
                expect(rejected["1"]).to.equal("wrong_slot")
                _, rejected = lib()._Validate(customization, atts, { ["1"] = "a_def" })
                expect(rejected["1"]).to.equal("wrong_slot")
                -- The slots and options the validation agrees with: integer slots ascending, index 1 is the default.
                expect(lib()._SlotsFrom(customization, atts)).to.deepEqual({
                    { id = "1", name = "Barrels", cosmetic = false, default = "a_def" },
                    { id = "2", name = "Slot 2", cosmetic = true, default = "b_def" }
                })
                expect(lib()._OptionsFrom(customization, "1", atts, false)).to.deepEqual({
                    { id = "a1", name = "A one", cosmetic = false }, { id = "a2", name = "a2", cosmetic = true }
                })
                expect(#lib()._OptionsFrom(customization, "9", atts, false)).to.equal(0)
                expect(lib()._IsCosmetic(customization, atts, "1", "a2")).to.beTrue()
                expect(lib()._IsCosmetic(customization, atts, "1", "a1")).to.beFalse()
                expect(lib()._IsCosmetic(customization, atts, "2", "a2")).to.beFalse()
                expect(lib()._IsCosmetic(nil, atts, "1", "a2")).to.beNil()
                if noMw() or not SERVER then return end
                local chosen = pick()
                ---@type PW.Build, table<PW.SlotId, string>
                local good, bad = adapter():Validate(chosen.class, { [chosen.slot] = chosen.options[1], ["999"] = "x" })
                expect(good[chosen.slot]).to.equal(chosen.options[1])
                expect(bad["999"]).to.equal("unknown_slot")
            end
        },
        {
            name = "Adapter: claims MW Base classes above the fallback; absent MW Base makes it unavailable",
            skip = noMw,
            func = function()
                local a = adapter()
                expect((a.Priority or 0) > -100).to.beTrue()
                expect(a:IsAvailable()).to.beTrue()
                local first = must(guns("ar")[1])
                expect(PW.Adapters.For(first)).to.equal(a)
                expect(a:Claims("weapon_smg1", weapons.GetStored("weapon_smg1"))).to.beFalse()
                expect(a:Claims(first, nil)).to.beFalse()
                expect(a:Claims("mg_base", weapons.GetStored("mg_base"))).to.beFalse()
                local saved = rawget(_G, "MW_ATTS")
                rawset(_G, "MW_ATTS", nil)
                local ok, available = pcall(a.IsAvailable, a)
                rawset(_G, "MW_ATTS", saved)
                expect(ok).to.beTrue()
                expect(available).to.beFalse()
                -- MW Base, ARC9 and TFA claims are disjoint.
                for _, class in ipairs(guns(nil)) do
                    expect(weapons.IsBasedOn(class, "arc9_base")).to.beFalse()
                    expect(weapons.IsBasedOn(class, "tfa_gun_base")).to.beFalse()
                end
            end
        },
        {
            name = "Catalogue: the pack's weapons are listed with categories and reach the weapons registry",
            skip = noMw,
            func = function()
                local list = call("ListWeapons") --[[@as PW.WeaponInfo[] ]]
                assert(#list > 0, "MW Base is installed but no MW weapon pack is: the catalogue is empty")
                ---@type table<string, integer>
                local counts = {}
                local ar = 0
                for _, info in ipairs(list) do
                    expect(weapons.IsBasedOn(info.class, "mg_base")).to.beTrue()
                    expect(info.class).toNot.equal("mg_base")
                    local key = info.category or "none"
                    counts[key] = (counts[key] or 0) + 1
                    if info.category ~= nil then expect(known[info.category]).to.beTrue() end
                    if info.category == "ar" and info.kind == "gun" and info.slot == 1 then ar = ar + 1 end
                end
                expect(ar > 0).to.beTrue()
                ---@type string[]
                local parts = {}
                local keys = table.GetKeys(counts) --[[@as string[] ]]
                table.sort(keys)
                for _, key in ipairs(keys) do parts[#parts + 1] = key .. "=" .. counts[key] end
                print(string.format("[PW] mwbase: catalogue: %d weapons (%s)", #list, table.concat(parts, " ")))
                for _, info in ipairs(list) do
                    local entry = PW.Weapons.Get(info.class) --[[@as PW.Weapon?]]
                    expect(entry ~= nil).to.beTrue()
                    if entry ~= nil and info.category ~= nil then expect(entry.Category).to.equal(info.category) end
                end
            end
        },
        {
            name = "Attachments: slots and options come from the class's Customization and MW_ATTS",
            skip = noMw,
            func = function()
                local atts = lib().Registry()
                local total = 0
                for _, class in ipairs(guns(nil)) do
                    local customization = must(lib().Customization(class))
                    for _, slot in ipairs(call("GetSlots", class, nil) --[[@as PW.Slot[] ]]) do
                        total = total + 1
                        local list = customization[must(tonumber(slot.id))] --[[@as string[] ]]
                        expect(slot.default).to.equal(list[1])
                        for _, option in ipairs(call("GetOptions", class, slot.id) --[[@as PW.Option[] ]]) do
                            expect(table.HasValue(list, option.id)).to.beTrue()
                            expect(option.id).toNot.equal(list[1])
                            expect(atts[option.id]).toNot.beNil()
                        end
                    end
                end
                print(string.format("[PW] mwbase: %d offered slots over %d guns", total, #guns(nil)))
                expect(total > 0).to.beTrue()
                expect(#(call("GetOptions", guns(nil)[1], "999") --[[@as PW.Option[] ]])).to.equal(0)
                local key = call("GetOptionSetKey") --[[@as string]]
                expect(string.StartsWith(key, table.Count(atts) .. ":")).to.beTrue()
            end
        },
        {
            name = "Stats: GetBaseStats of a class matches GetLiveStats of a fresh weapon without a build",
            skip = noMw,
            func = function(state)
                local ply = bot(state, "a")
                local compared = 0
                for _, class in ipairs(guns("ar")) do
                    local base = call("GetBaseStats", class) --[[@as PW.Stats]]
                    local wep = give(ply, class)
                    local live = call("GetLiveStats", wep) --[[@as PW.Stats]]
                    for _, field in ipairs({ "damageNear", "damageFar", "rangeNear", "rangeFar", "rpm", "magazine",
                        "pellets", "recoil", "spread", "adsTime", "sprintToFire" }) do
                        local want = (base --[[@as table<string, any>]])[field]
                        if want ~= nil then
                            local got = (live --[[@as table<string, any>]])[field]
                            if got == nil or math.abs(got - want) > 1e-4 * math.max(1, math.abs(want)) then
                                error(string.format("%s %s: base %s, live %s", class, field, tostring(want),
                                    tostring(got)))
                            end
                            compared = compared + 1
                        end
                    end
                    ply:StripWeapon(class)
                end
                expect(compared > 0).to.beTrue()
            end
        },
        {
            name = "Native fixture: public match start admits both MW Base actors as live non-observers",
            skip = noMw,
            async = true,
            timeout = 10,
            func = function(state)
                local match = must(PW.Match)
                assert(match.GetPhase() == "LOBBY", "MW Base fixture needs an idle lobby, never a foreign match")
                local saved = state.saved --[[@as table<string, string>]]
                for _, name in ipairs({ "pw_prematch_timeout", "pw_countdown" }) do
                    saved[name] = must(GetConVar(name)):GetString()
                    must(GetConVar(name)):SetString("0")
                end
                local a, b = bot(state, "a"), bot(state, "b")
                hook.Add("PW_PlayerLoadout", "PW test mw native loadout", function(ply)
                    if ply == a or ply == b then return {} end -- no unrelated class perks or weapons
                end)
                local native = state.native --[[@as { ownsMatch: boolean }]]
                native.ownsMatch = true
                assert(match.Start(must(PW.Modes.Get("tdm"))), "MW Base fixture could not start TDM")
                local deadline = CurTime() + 5
                local function ready()
                    if match.GetPhase() ~= "LIVE" then
                        assert(CurTime() < deadline, "MW Base fixture never reached LIVE")
                        timer.Simple(0.1, ready)
                        return
                    end
                    for _, ply in ipairs({ a, b }) do
                        assert(ply:Alive() and ply:GetObserverMode() == OBS_MODE_NONE, "MW Base actor is not admitted")
                        PW.BotInput.SetScripted(ply, { buttons = 0 })
                    end
                    done()
                end
                timer.Simple(0.1, ready)
            end
        },
        {
            name = "Apply on a bot's weapon returns the applied build",
            skip = noMw,
            async = true,
            timeout = 5,
            func = function(state)
                local chosen = pick()
                local wep = give(bot(state, "a"), chosen.class)
                local option = chosen.options[2]
                local result = call("Apply", wep, { [chosen.slot] = option }) --[[@as PW.Build]]
                expect(result).to.deepEqual({ [chosen.slot] = option })
                expect(installed(wep, chosen.slot)).to.equal(option)
                local cleared = call("Apply", wep, { [chosen.slot] = false }) --[[@as PW.Build]]
                expect(cleared).to.deepEqual({ [chosen.slot] = false })
                expect(must(wep:GetAttachmentInUseForSlot(must(tonumber(chosen.slot)) --[[@as integer]])).Index)
                    .to.equal(1)
                expect(call("Apply", wep, { [chosen.slot] = option })[chosen.slot]).to.equal(option)
                timer.Simple(0.2, function()
                    expect(installed(wep, chosen.slot)).to.equal(option)
                    done()
                end)
            end
        },
        {
            name = "Apply with a conflicting build returns what stuck",
            skip = noConflict,
            async = true,
            timeout = 5,
            func = function(state)
                local found = must(conflict())
                local wep = give(bot(state, "a"), found.class)
                local result = call("Apply", wep, found.build) --[[@as PW.Build]]
                print(string.format("[PW] mwbase: conflict %s: %s in %s blocks %s in %s, got %s", found.class,
                    tostring(found.build[found.first]), found.first, found.wanted, found.refused,
                    tostring(result[found.refused])))
                expect(result[found.first]).to.equal(found.build[found.first])
                expect(result[found.refused]).to.beFalse()
                expect(installed(wep, found.refused)).to.beFalse()
                timer.Simple(0.1, function() done() end)
            end
        },
        {
            name = "Apply: a larger magazine is full after Apply when the magazine was full before",
            skip = noMw,
            async = true,
            timeout = 5,
            func = function(state)
                ---@type { class: string, slot: string, option: string }?
                local mag = nil
                for _, class in ipairs(guns(nil)) do
                    for _, slot in ipairs(call("GetSlots", class, nil) --[[@as PW.Slot[] ]]) do
                        for _, id in ipairs(ids(call("GetOptions", class, slot.id) --[[@as PW.Option[] ]])) do
                            local s = call("GetOptionStats", class, slot.id, id) --[[@as PW.OptionStats?]]
                            if mag == nil and s ~= nil and (s.magazineAdd or 0) > 0 then
                                mag = { class = class, slot = slot.id, option = id }
                            end
                        end
                    end
                    if mag ~= nil then break end
                end
                if mag == nil then
                    print("[PW] mwbase: no installed MW gun offers a larger magazine; the full-clip rule is untested")
                    done()
                    return
                end
                local wep = give(bot(state, "a"), mag.class)
                local before = wep:GetMaxClip1()
                expect(wep:Clip1()).to.equal(before)
                local slotId, option = mag.slot --[[@as string]], mag.option --[[@as string]]
                ---@type PW.Build
                local build = { [slotId] = option }
                local applied = call("Apply", wep, build) --[[@as PW.Build]]
                expect(applied[slotId]).to.equal(option)
                expect(wep:GetMaxClip1() > before).to.beTrue()
                expect(wep:Clip1()).to.equal(wep:GetMaxClip1())
                timer.Simple(0.1, function() done() end)
            end
        },
        {
            name = "Customization lock: MW Base's own customization paths refuse",
            skip = noMw,
            async = true,
            timeout = 5,
            func = function(state)
                local chosen = pick()
                local ply = bot(state, "a")
                local wep = give(ply, chosen.class)
                expect(PW._MwBase.lock.on).to.beTrue()
                expect(GetConVar("mgbase_sv_customization"):GetString()).to.equal("0")
                expect(GetConVar("mgbase_sv_customization_limit"):GetString()).to.equal("0")
                ---@type table<string, any>?
                local task = nil
                for _, candidate in pairs(wep:GetTable().Tasks --[[@as table<any, table<string, any>>]]) do
                    if candidate.Name == "Customize" then task = candidate end
                end
                expect(must(task):CanBeSet(wep)).to.beFalse()
                local before = installed(wep, chosen.slot)
                local receiver = must(net.Receivers["mgbase_customize_att"] --[[@as function?]])
                timer.Simple(1.2, function()
                    -- Past MW Base's one-second restore window; the receiver returns at its ConVar check.
                    local ok = pcall(receiver, 0, ply)
                    expect(ok).to.beTrue()
                    expect(installed(wep, chosen.slot)).to.equal(before)
                    done()
                end)
            end
        },
        {
            name = "Lock: unlocking restores the host's values; locking twice keeps the saved originals",
            skip = noMw,
            cleanup = function() lib().SetLocked(true) end,
            func = function()
                local saved = table.Copy(PW._MwBase.lock.saved) --[[@as table<string, string>]]
                expect(saved.mgbase_sv_customization).toNot.beNil()
                local module = must(PW.Modules.Get("mwbase")) --[[@as table<string, any>]]
                local hooks = must(rawget(module, "_EngineHooks")) --[[@as table<string, function>]]
                expect(isfunction(hooks.ShutDown)).to.beTrue()
                call("SetCustomizationLocked", false)
                expect(PW._MwBase.lock.on).to.beFalse()
                for name, value in pairs(saved) do expect(GetConVar(name):GetString()).to.equal(value) end
                call("SetCustomizationLocked", true)
                call("SetCustomizationLocked", true)
                expect(PW._MwBase.lock.saved).to.deepEqual(saved)
                expect(GetConVar("mgbase_sv_customization"):GetString()).to.equal("0")
            end
        },
        {
            name = "Stat mods change the server-side reload time and removal restores it",
            skip = noMw,
            async = true,
            timeout = 5,
            cleanup = function(state)
                for _, ply in pairs(state.pool --[[@as table<string, Player>]]) do
                    if IsValid(ply) then PW.SetStatMods(ply, {}) end
                end
            end,
            func = function(state)
                local chosen = pick()
                local ply = bot(state, "a")
                local wep = give(ply, chosen.class)
                PW.SetStatMods(ply, {})
                timer.Simple(0.2, function()
                    local name = reloadName(wep)
                    local base = wep:GetAnimLength(name)
                    expect(base > 0).to.beTrue()
                    PW.SetStatMods(ply, { reload_time = 0.5 })
                    timer.Simple(0.3, function()
                        local faster = wep:GetAnimLength(name)
                        print(string.format("[PW] mwbase: %s %s: %.3f s, with reload_time 0.5: %.3f s",
                            chosen.class, name, base, faster))
                        expect(math.abs(faster - base * 0.5) < 1e-6).to.beTrue()
                        expect(call("SupportedStatMods").reload_time).to.beTrue()
                        PW.SetStatMods(ply, {})
                        timer.Simple(0.3, function()
                            expect(math.abs(wep:GetAnimLength(name) - base) < 1e-6).to.beTrue()
                            done()
                        end)
                    end)
                end)
            end
        },
        {
            name = "Stat mods: recoil, spread and draw scale on the rebuilt weapon; the class table is untouched",
            skip = noAddon,
            func = function()
                local t = {
                    Animations = { Reload = { Fps = 30 }, Reload_Empty_Fast = { Fps = 60 }, Draw = { Fps = 30 },
                        Holster = { Fps = 30 }, Ads_In = { Fps = 30 }, Sprint_Out = { Fps = 30 }, Fire = { Fps = 30 } },
                    Recoil = { Vertical = { 1, 2 }, Horizontal = { -1, 1 } },
                    Cone = { Hip = 2, Ads = 1, TacStance = 1.5, Increase = 0.1, Max = 9 }
                }
                lib()._ScaleStats(t, { reload_time = 0.5, draw_time = 2, recoil = 0.5, spread = 0.5 })
                expect(t.Animations.Reload.Fps).to.equal(60)
                expect(t.Animations.Reload_Empty_Fast.Fps).to.equal(120)
                expect(t.Animations.Draw.Fps).to.equal(15)
                expect(t.Animations.Holster.Fps).to.equal(15)
                expect(t.Animations.Ads_In.Fps).to.equal(30)
                expect(t.Animations.Fire.Fps).to.equal(30)
                expect(t.Recoil).to.deepEqual({ Vertical = { 0.5, 1 }, Horizontal = { -0.5, 0.5 } })
                expect(t.Cone).to.deepEqual({ Hip = 1, Ads = 0.5, TacStance = 0.75, Increase = 0.05, Max = 9 })
                lib()._ScaleStats(t, { ads_time = 1, sprint_to_fire = 0.5 })
                expect(t.Animations.Ads_In.Fps).to.equal(30)
                expect(t.Animations.Sprint_Out.Fps).to.equal(60)
            end
        },
        {
            name = "PrepareForBot runs without errors; two bots keep different builds of the same class",
            skip = noMw,
            async = true,
            timeout = 5,
            func = function(state)
                local chosen = pick()
                local snapshot = storedSnapshot(chosen.class)
                local a, b = bot(state, "a"), bot(state, "b")
                local wepA, wepB = give(a, chosen.class), give(b, chosen.class)
                call("PrepareForBot", a, wepA)
                call("PrepareForBot", b, wepB)
                expect(adapter():IsValid()).to.beTrue()
                local first, second = chosen.options[1], chosen.options[2]
                expect((call("Apply", wepA, { [chosen.slot] = first }) --[[@as PW.Build]])[chosen.slot]).to.equal(first)
                expect((call("Apply", wepB, { [chosen.slot] = second }) --[[@as PW.Build]])[chosen.slot])
                    .to.equal(second)
                timer.Simple(0.5, function()
                    assert(IsValid(wepA) and IsValid(wepB), "MW build instances were removed before observation")
                    expect(installed(wepA, chosen.slot)).to.equal(first)
                    expect(installed(wepB, chosen.slot)).to.equal(second)
                    expect(storedSnapshot(chosen.class)).to.deepEqual(snapshot)
                    done()
                end)
            end
        },
        {
            name = "BotAction: firemode switches to the given index and to the next one; a single-mode weapon refuses",
            skip = noMw,
            func = function(state)
                ---@type string?
                local multi, single = nil, nil
                for _, class in ipairs(guns(nil)) do
                    local modes = must(lib().Stored(class)).Firemodes
                    local count = istable(modes) and #modes or 0
                    if multi == nil and count >= 2 then multi = class end
                    if single == nil and count < 2 then single = class end
                end
                local ply = bot(state, "b")
                if multi ~= nil then
                    local wep = give(ply, multi)
                    local count = #must(wep.Firemodes)
                    expect(call("BotAction", ply, wep, "firemode", 2)).to.beTrue()
                    expect(wep:GetFiremode()).to.equal(2)
                    expect(call("BotAction", ply, wep, "firemode", nil)).to.beTrue()
                    expect(wep:GetFiremode()).to.equal((2 % count) + 1)
                    expect(call("BotAction", ply, wep, "firemode", count + 1)).to.beFalse()
                    expect(call("BotAction", ply, wep, "no_such_action", nil)).to.beFalse()
                else
                    print("[PW] mwbase: no installed MW gun has two firemodes; the firemode switch is untested")
                end
                if single ~= nil then
                    expect(call("BotAction", ply, give(ply, single), "firemode", nil)).to.beFalse()
                else
                    print("[PW] mwbase: every installed MW gun has two firemodes; the single-mode refusal is untested")
                end
            end
        },
        {
            name = "BotAction: melee is refused without a target in reach",
            skip = noMw,
            func = function(state)
                local ply = bot(state, "a")
                local wep = give(ply, pick().class)
                ply:SelectWeapon(wep:GetClass())
                ply:SetEyeAngles(Angle(-89, 0, 0))
                expect(call("BotAction", ply, wep, "melee", nil)).to.beFalse()
                expect(wep:HasFlag("Meleeing")).to.beFalse()
                expect(call("BotAction", bot(state, "b"), wep, "melee", nil)).to.beFalse()
            end
        },
        {
            name = "HUD: MW Base firemode HUD and control tips are off while the gamemode runs; the crosshair stays",
            skip = noAddon,
            func = function()
                local hud = lib().ClientHudConVars
                expect(hud).to.deepEqual({ mgbase_hud_firemode = "0", mgbase_hud_controls = "0" })
                for name in pairs(hud) do expect(string.find(name, "xhair", 1, true)).to.beNil() end
                local current = { mgbase_hud_firemode = "1", mgbase_hud_controls = "1", mgbase_hud_xhair = "1" }
                ---@type PW.ConVarIO
                local io = { get = function(name) return current[name] end,
                    set = function(name, value) current[name] = value end }
                ---@type PW.ConVarSwap
                local swap = { on = false, saved = {} }
                PW.WeaponConVars.Swap(swap, hud, true, io)
                expect(current).to.deepEqual({ mgbase_hud_firemode = "0", mgbase_hud_controls = "0",
                    mgbase_hud_xhair = "1" })
                PW.WeaponConVars.Swap(swap, hud, false, io)
                expect(current).to.deepEqual({ mgbase_hud_firemode = "1", mgbase_hud_controls = "1",
                    mgbase_hud_xhair = "1" })
                expect(PW._MwBase.hud).toNot.beNil()
            end
        },
        {
            name = "Bots: a bot fires and reloads an MW rifle",
            skip = noMw,
            async = true,
            timeout = 20,
            cleanup = function(state)
                for _, ply in pairs(state.pool --[[@as table<string, Player>]]) do
                    if IsValid(ply) then PW.BotInput.SetScripted(ply, { buttons = 0 }) end
                end
            end,
            func = function(state)
                local ply = bot(state, "a")
                ply:StripWeapons()
                local wep = give(ply, pick().class)
                call("PrepareForBot", ply, wep)
                ply:SelectWeapon(wep:GetClass())
                local full = wep:Clip1()
                local phase, deadline = "fire", CurTime() + 15
                local function watch()
                    assert(IsValid(wep) and ply:Alive(), "the bot or its MW weapon is gone")
                    assert(CurTime() < deadline, "MW bot smoke stalled in phase " .. phase .. ", clip " ..
                        wep:Clip1() .. "/" .. full)
                    if phase == "fire" then
                        PW.BotInput.SetScripted(ply, { buttons = IN_ATTACK, weapon = wep:GetClass() })
                        if wep:Clip1() < full then
                            phase = "reload"
                            PW.BotInput.SetScripted(ply, { buttons = 0, weapon = wep:GetClass() })
                        end
                    elseif phase == "reload" then
                        local wanted = call("IsReloading", wep) and 0 or IN_RELOAD
                        PW.BotInput.SetScripted(ply, { buttons = wanted, weapon = wep:GetClass() })
                        if call("IsReloading", wep) then phase = "reloading" end
                    elseif wep:Clip1() >= full - 1 and not call("IsReloading", wep) then
                        print(string.format("[PW] mwbase: bot fired and reloaded %s (%d rounds)", wep:GetClass(), full))
                        done()
                        return
                    end
                    timer.Simple(0.1, watch)
                end
                timer.Simple(0.5, watch)
            end
        },
        {
            name = "Native fixture: abort returns to lobby and restores every changed match setting",
            skip = noMw,
            async = true,
            timeout = 5,
            func = function(state)
                restoreNative(state)
                timer.Simple(0.1, function()
                    expect(must(PW.Match).GetPhase()).to.equal("LOBBY")
                    for name, value in pairs(state.saved --[[@as table<string, string>]]) do
                        expect(must(GetConVar(name)):GetString()).to.equal(value)
                    end
                    done()
                end)
            end
        }
    }
}
