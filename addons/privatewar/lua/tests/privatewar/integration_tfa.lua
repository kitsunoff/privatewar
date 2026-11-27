-- T-3.7 TFA integration addon (TASKS.md, "Mandatory test cases" T-3.6 to T-3.8; changes/planned/tfa-integration.md
-- sections 4, 5 and 8.1; notes/33). In-game cases need TFA Base and at least one TFA weapon pack: without TFA they
-- are skipped with one log line, never passed silently. Two bots live for the whole group (beforeAll prepares the
-- pool, afterAll kicks them), and a public TDM match admits them as live players as in integration_arc9.lua.

---Fails the case when a value is nil; returns it narrowed for the type checker.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value, got nil")
    return value
end

---@return PW.TfaLib
local function lib()
    return must(rawget(PW, "Tfa") --[[@as PW.TfaLib?]])
end

local skipLogged = false

---Skip rule of the in-game cases: TFA Base and the addon privatewar-tfa must be installed. Logs the reason once.
---@return boolean
local function noTfa()
    if rawget(_G, "TFA") ~= nil and rawget(PW, "Tfa") ~= nil then return false end
    if not skipLogged then
        skipLogged = true
        ---@type string[]
        local seen = {}
        for _, addon in ipairs(engine.GetAddons() --[[@as table<string, any>[] ]]) do
            local title = tostring(addon.title)
            if string.find(string.lower(title), "tfa", 1, true) then
                seen[#seen + 1] = string.format("%s (%s, mounted=%s)", title, tostring(addon.wsid),
                    tostring(addon.mounted))
            end
        end
        print("[PW] TFA integration cases SKIPPED: TFA=" .. tostring(rawget(_G, "TFA") ~= nil) .. ", PW.Tfa=" ..
            tostring(rawget(PW, "Tfa") ~= nil) .. "; Workshop items named TFA: " ..
            (#seen > 0 and table.concat(seen, "; ") or "none"))
    end
    return true
end

---@return PW.Adapter
local function adapter()
    local registry = must(rawget(PW, "WeaponAdapters") --[[@as PW.Registry?]])
    local found = registry.Get("tfa") --[[@as PW.Adapter?]]
    assert(found ~= nil, "the tfa adapter is not registered: is addons/privatewar-tfa deployed and mounted?")
    return found
end

---@param method string
---@param ... any
---@return any
local function call(method, ...)
    return PW.Adapters.Call(adapter(), method, ...)
end

---@return TFALib
local function tfa()
    return must(rawget(_G, "TFA") --[[@as TFALib?]])
end

---@param list PW.Option[]
---@return PW.OptionId[]
local function ids(list)
    ---@type PW.OptionId[]
    local result = {}
    for _, option in ipairs(list) do result[#result + 1] = option.id end
    return result
end

---The guns of the installed packs.
---@return string[]
local function guns()
    ---@type string[]
    local result = {}
    for _, info in ipairs(call("ListWeapons") --[[@as PW.WeaponInfo[] ]]) do
        if info.kind == "gun" then result[#result + 1] = info.class end
    end
    return result
end

---@class PWTestTfaPick
---@field class string
---@field slot PW.SlotId
---@field cat integer
---@field options PW.OptionId[]
---@field default? PW.OptionId

---The first gun with a functional slot that offers two options; filter may ask for more.
---@param filter? fun(class: string, slot: PW.Slot, options: PW.OptionId[]): boolean
---@return PWTestTfaPick?
local function find(filter)
    for _, class in ipairs(guns()) do
        for _, slot in ipairs(call("GetSlots", class, nil) --[[@as PW.Slot[] ]]) do
            local options = ids(call("GetOptions", class, slot.id) --[[@as PW.Option[] ]])
            if not slot.cosmetic and #options >= 2 and (filter == nil or filter(class, slot, options)) then
                return { class = class, slot = slot.id, cat = must(tonumber(slot.id)) --[[@as integer]],
                    options = options, default = slot.default }
            end
        end
    end
    return nil
end

---A gun with a slot of two options and no class default in it (a clean slate after Give).
---@return PWTestTfaPick
local function pick()
    return must(find(function(_, slot) return slot.default == nil end)
        or find(nil))
end

---@param state table<string, any>
---@param key "a"|"b"
---@return Player
local function bot(state, key)
    local pool = state.pool --[[@as table<string, Player>]]
    local found = pool[key]
    if found == nil or not IsValid(found) then
        found = player.CreateNextBot("PW tfa test " .. key)
        assert(IsValid(found), "could not create a bot: needs a listen server with free slots")
        pool[key] = found
    end
    if not found:Alive() then found:Spawn() end
    return found
end

---Gives class to ply through the ammo module (the loadout path); a held copy is stripped first.
---@param ply Player
---@param class string
---@return PW.TfaWeapon
local function give(ply, class)
    if ply:HasWeapon(class) then ply:StripWeapon(class) end
    local wep = must(PW.WeaponAmmo.Give(ply, class, { magazines = 1 }))
    assert(IsValid(wep), "could not give " .. class .. " to " .. ply:Nick())
    return wep --[[@as PW.TfaWeapon]]
end

---@param wep PW.TfaWeapon
---@param slot PW.SlotId
---@return string|false
local function installed(wep, slot)
    return lib()._ReadBuild(wep.Attachments, { [slot] = false })[slot] or false
end

---A conflict the installed packs define: an excluded pair in two slots, or an option with a dependency that the
---build leaves out. Found at run time.
---@class PWTestTfaConflict
---@field class string
---@field build PW.Build
---@field first PW.SlotId the slot whose option sticks
---@field refused PW.SlotId the slot whose option does not stick
---@field wanted PW.OptionId

---@param class string
---@return table<PW.OptionId, PW.Slot>
local function optionSlots(class)
    ---@type table<PW.OptionId, PW.Slot>
    local byOption = {}
    for _, slot in ipairs(call("GetSlots", class, nil) --[[@as PW.Slot[] ]]) do
        for _, id in ipairs(ids(call("GetOptions", class, slot.id) --[[@as PW.Option[] ]])) do byOption[id] = slot end
    end
    return byOption
end

---@param class string
---@param byOption table<PW.OptionId, PW.Slot>
---@return PWTestTfaConflict?
local function exclusionIn(class, byOption)
    local stored = must(lib().Stored(class))
    ---@type table<string, PW.OptionId[]>
    local exclusions = istable(stored.AttachmentExclusions) and stored.AttachmentExclusions or {}
    ---@param a PW.OptionId
    ---@param b PW.OptionId
    ---@return PWTestTfaConflict?
    local function pair(a, b)
        local sa, sb = byOption[a], byOption[b]
        if sa == nil or sb == nil or sa.id == sb.id then return nil end
        if must(tonumber(sb.id)) < must(tonumber(sa.id)) then
            return { class = class, build = { [sb.id] = b, [sa.id] = a }, first = sb.id, refused = sa.id, wanted = a }
        end
        return { class = class, build = { [sa.id] = a, [sb.id] = b }, first = sa.id, refused = sb.id, wanted = b }
    end
    for a, list in pairs(exclusions) do
        for _, b in ipairs(istable(list) and list or {}) do
            local found = pair(a, b)
            if found ~= nil then return found end
        end
    end
    return nil
end

---A build with option id and every offered slot that holds one of needs cleared; nil when a needed option is not
---offered (a hidden class default could satisfy it).
---@param class string
---@param byOption table<PW.OptionId, PW.Slot>
---@param id PW.OptionId
---@param needs PW.OptionId[]
---@return PWTestTfaConflict?
local function withoutNeeds(class, byOption, id, needs)
    local slot = byOption[id]
    if slot == nil or #needs == 0 then return nil end
    ---@type PW.Build
    local build = { [slot.id] = id }
    for _, other in ipairs(needs) do
        local holder = byOption[other]
        if holder == nil or holder.id == slot.id then return nil end
        build[holder.id] = false
    end
    return { class = class, build = build, first = "", refused = slot.id, wanted = id }
end

---@param class string
---@param byOption table<PW.OptionId, PW.Slot>
---@return PWTestTfaConflict?
local function dependencyIn(class, byOption)
    local stored = must(lib().Stored(class))
    ---@type table<string, any>
    local dependencies = istable(stored.AttachmentDependencies) and stored.AttachmentDependencies or {}
    for id, need in pairs(dependencies) do
        local needs = isstring(need) and { need } or (istable(need) and need or {})
        local found = withoutNeeds(class, byOption, id, needs --[[@as PW.OptionId[] ]])
        if found ~= nil then return found end
    end
    return nil
end

---@type PWTestTfaConflict|false|nil
local conflictCache = nil

---@return PWTestTfaConflict?
local function conflict()
    if conflictCache == nil then
        conflictCache = false
        for _, class in ipairs(guns()) do
            local byOption = optionSlots(class)
            local found = exclusionIn(class, byOption) or dependencyIn(class, byOption)
            if found ~= nil then
                conflictCache = found
                break
            end
        end
    end
    return conflictCache ~= false and conflictCache --[[@as PWTestTfaConflict]] or nil
end

local conflictLogged = false

---@return boolean
local function noConflict()
    if noTfa() then return true end
    if conflict() ~= nil then return false end
    if not conflictLogged then
        conflictLogged = true
        print("[PW] tfa: conflicting-build case SKIPPED: no installed TFA pack defines an attachment exclusion " ..
            "or dependency between offered options")
    end
    return true
end

---@param state table<string, any>
local function restoreNative(state)
    hook.Remove("PW_PlayerLoadout", "PW test tfa native loadout")
    hook.Remove("TFA_CanAttach", "PW test tfa refusal")
    for _, ply in pairs(state.pool --[[@as table<string, Player>]]) do
        PW.BotInput.SetScripted(ply, nil)
        if IsValid(ply) then
            PW.SetStatMods(ply, {})
            ply:Kick("PW tfa test finished")
        end
    end
    local native = state.native --[[@as { ownsMatch: boolean }]]
    if native.ownsMatch then
        must(PW.Match).Abort("TFA native fixture finished")
        native.ownsMatch = false
    end
    for name, value in pairs(state.saved --[[@as table<string, string>]]) do must(GetConVar(name)):SetString(value) end
    lib().SetLocked(true)
end

---TFA's reload duration of a live weapon on the server: the procedural time for procedural reloads, else the
---length of the reload activity (TFA divides it by the animation rate).
---@param wep PW.TfaWeapon
---@return number
local function reloadTime(wep)
    if wep:GetStatL("IsProceduralReloadBased") then return tonumber(wep:GetStatL("ProceduralReloadTime")) or 0 end
    return wep:GetActivityLength(ACT_VM_RELOAD)
end

local known = { ar = true, smg = true, sniper = true, shotgun = true, pistol = true, lmg = true, special = true }

return {
    groupName = "PW TFA integration",
    beforeAll = function(state)
        state.pool = {}
        state.saved = {}
        state.native = { ownsMatch = false } -- case state is copied; retain ownership in the shared fixture table
    end,
    afterAll = function(state)
        if rawget(PW, "Tfa") ~= nil then restoreNative(state) end
    end,
    cases = {
        {
            name = "Adapter: claims TFA classes above the fallback; absent TFA makes it unavailable",
            skip = noTfa,
            func = function()
                local a = adapter()
                expect((a.Priority or 0) > -100).to.beTrue()
                expect(a:IsAvailable()).to.beTrue()
                local first = must(guns()[1])
                expect(PW.Adapters.For(first)).to.equal(a)
                expect(a:Claims("weapon_smg1", weapons.GetStored("weapon_smg1"))).to.beFalse()
                expect(a:Claims(first, nil)).to.beFalse()
                local saved = rawget(_G, "TFA")
                rawset(_G, "TFA", nil)
                local ok, available = pcall(a.IsAvailable, a)
                rawset(_G, "TFA", saved)
                expect(ok).to.beTrue()
                expect(available).to.beFalse()
                -- ARC9 and TFA claims are disjoint.
                for _, class in ipairs(guns()) do expect(weapons.IsBasedOn(class, "arc9_base")).to.beFalse() end
            end
        },
        {
            name = "Catalogue: the pack's weapons are listed with categories and reach the weapons registry",
            skip = noTfa,
            func = function()
                local list = call("ListWeapons") --[[@as PW.WeaponInfo[] ]]
                assert(#list > 0, "TFA Base is installed but no TFA weapon pack is: the catalogue is empty")
                ---@type table<string, integer>
                local counts = {}
                for _, info in ipairs(list) do
                    expect(weapons.IsBasedOn(info.class, "tfa_gun_base")).to.beTrue()
                    expect(string.EndsWith(info.class, "_base")).to.beFalse()
                    local key = info.category or "none"
                    counts[key] = (counts[key] or 0) + 1
                    if info.category ~= nil then expect(known[info.category]).to.beTrue() end
                end
                expect(#list - (counts.none or 0) > 0).to.beTrue()
                ---@type string[]
                local parts = {}
                local keys = table.GetKeys(counts) --[[@as string[] ]]
                table.sort(keys)
                for _, key in ipairs(keys) do parts[#parts + 1] = key .. "=" .. counts[key] end
                print(string.format("[PW] tfa: catalogue: %d weapons (%s)", #list, table.concat(parts, " ")))
                for _, info in ipairs(list) do
                    local entry = PW.Weapons.Get(info.class) --[[@as PW.Weapon?]]
                    expect(entry ~= nil).to.beTrue()
                    if entry ~= nil and info.category ~= nil then expect(entry.Category).to.equal(info.category) end
                end
            end
        },
        {
            name = "Attachments: slots and options come from SWEP.Attachments and the TFA registry",
            skip = noTfa,
            func = function()
                local registry = tfa().Attachments.Atts
                local total = 0
                for _, class in ipairs(guns()) do
                    local stored = must(lib().Stored(class))
                    local cats = istable(stored.Attachments) and stored.Attachments or {}
                    for _, slot in ipairs(call("GetSlots", class, nil) --[[@as PW.Slot[] ]]) do
                        total = total + 1
                        local data = cats[tonumber(slot.id)] --[[@as table<string, any>]]
                        expect(istable(data)).to.beTrue()
                        expect(data.hidden == true).to.beFalse()
                        ---@type string[]
                        local expected = {}
                        for _, id in ipairs(data.atts --[[@as string[] ]]) do
                            if registry[id] ~= nil then expected[#expected + 1] = id end
                        end
                        local options = call("GetOptions", class, slot.id) --[[@as PW.Option[] ]]
                        expect(table.concat(ids(options), " ")).to.equal(table.concat(expected, " "))
                        for _, option in ipairs(options) do
                            local att = registry[option.id]
                            expect(option.name).to.equal(isstring(att.Name) and att.Name or option.id)
                        end
                    end
                end
                print(string.format("[PW] tfa: %d offered slots over %d guns", total, #guns()))
                expect(total > 0).to.beTrue()
                expect(#(call("GetOptions", guns()[1], "999") --[[@as PW.Option[] ]])).to.equal(0)
            end
        },
        {
            name = "Stats: GetBaseStats of a class matches GetLiveStats of a fresh weapon without a build",
            skip = noTfa,
            func = function(state)
                local ply = bot(state, "a")
                local compared = 0
                for _, class in ipairs(guns()) do
                    local base = call("GetBaseStats", class) --[[@as PW.Stats]]
                    -- Same tick as Give: TFA re-applies the class defaults one tick later (notes/33 section 3.2).
                    local wep = give(ply, class)
                    local live = call("GetLiveStats", wep) --[[@as PW.Stats]]
                    for _, field in ipairs({ "damageNear", "rpm", "magazine", "pellets", "adsTime", "moveMult",
                        "recoil", "spread", "rangeNear", "rangeFar" }) do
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
            name = "Ammo: GetAmmoType is the integer ammo id and the core gives reserve ammo",
            skip = noTfa,
            func = function(state)
                local ply = bot(state, "a")
                local class = pick().class
                local wep = give(ply, class)
                local id = call("GetAmmoType", wep)
                expect(isnumber(id)).to.beTrue()
                expect(id >= 0).to.beTrue()
                expect(id).to.equal(game.GetAmmoID(tostring(wep:GetStatL("Primary.Ammo"))))
                local _, capacity = call("GetClip", wep) --[[@as integer, integer]]
                expect(wep:Clip1()).to.equal(capacity)
                -- SuppressDefaultAmmo stays the default no-op: Give(class, true) left no TFA ammo of its own, so the
                -- reserve is exactly the one magazine the core gave.
                expect(ply:GetAmmoCount(id)).to.equal(capacity)
            end
        },
        {
            name = "Native fixture: public match start admits both TFA actors as live non-observers",
            skip = noTfa,
            async = true,
            timeout = 10,
            func = function(state)
                local match = must(PW.Match)
                assert(match.GetPhase() == "LOBBY", "TFA fixture needs an idle lobby, never a foreign match")
                local saved = state.saved --[[@as table<string, string>]]
                for _, name in ipairs({ "pw_prematch_timeout", "pw_countdown" }) do
                    saved[name] = must(GetConVar(name)):GetString()
                    must(GetConVar(name)):SetString("0")
                end
                local a, b = bot(state, "a"), bot(state, "b")
                hook.Add("PW_PlayerLoadout", "PW test tfa native loadout", function(ply)
                    if ply == a or ply == b then return {} end -- no unrelated class perks or weapons
                end)
                local native = state.native --[[@as { ownsMatch: boolean }]]
                native.ownsMatch = true
                assert(match.Start(must(PW.Modes.Get("tdm"))), "TFA fixture could not start TDM")
                local deadline = CurTime() + 5
                local function ready()
                    if match.GetPhase() ~= "LIVE" then
                        assert(CurTime() < deadline, "TFA fixture never reached LIVE")
                        timer.Simple(0.1, ready)
                        return
                    end
                    for _, ply in ipairs({ a, b }) do
                        assert(ply:Alive() and ply:GetObserverMode() == OBS_MODE_NONE, "TFA actor is not admitted")
                        PW.BotInput.SetScripted(ply, { buttons = 0 })
                    end
                    done()
                end
                timer.Simple(0.1, ready)
            end
        },
        {
            name = "Apply on a bot's weapon returns the applied build",
            skip = noTfa,
            async = true,
            timeout = 5,
            func = function(state)
                local chosen = pick()
                local wep = give(bot(state, "a"), chosen.class)
                local option = chosen.options[2]
                local result = call("Apply", wep, { [chosen.slot] = option }) --[[@as PW.Build]]
                expect(result[chosen.slot]).to.equal(option)
                expect(installed(wep, chosen.slot)).to.equal(option)
                expect(adapter():IsValid()).to.beTrue()
                expect(PW._Tfa.applying[wep]).to.beNil()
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
                print(string.format("[PW] tfa: conflict %s %s: wanted %s in %s, got %s", found.class,
                    found.first ~= "" and "exclusion" or "dependency", found.wanted, found.refused,
                    tostring(result[found.refused])))
                if found.first ~= "" then expect(result[found.first]).to.equal(found.build[found.first]) end
                expect(result[found.refused]).toNot.equal(found.wanted)
                expect(result[found.refused]).to.equal(installed(wep, found.refused))
                expect(result["999"]).to.beNil()
                timer.Simple(0.1, function() done() end)
            end
        },
        {
            name = "Attachments: Apply keeps TFA's own checks (a TFA_CanAttach refusal does not stick)",
            skip = noTfa,
            async = true,
            timeout = 5,
            cleanup = function() hook.Remove("TFA_CanAttach", "PW test tfa refusal") end,
            func = function(state)
                local chosen = pick()
                local refused = chosen.options[2]
                hook.Add("TFA_CanAttach", "PW test tfa refusal", function(_, id)
                    if id == refused then return false end
                end)
                local wep = give(bot(state, "a"), chosen.class)
                local result = call("Apply", wep, { [chosen.slot] = refused }) --[[@as PW.Build]]
                hook.Remove("TFA_CanAttach", "PW test tfa refusal")
                expect(result[chosen.slot]).toNot.equal(refused)
                expect(installed(wep, chosen.slot)).toNot.equal(refused)
                expect(adapter():IsValid()).to.beTrue()
                timer.Simple(0.1, function() done() end)
            end
        },
        {
            name = "Attachments: a weapon without a build gets its class defaults on the server",
            skip = noTfa,
            async = true,
            timeout = 5,
            func = function(state)
                local chosen = find(function(_, slot) return slot.default ~= nil end)
                if chosen == nil then
                    print("[PW] tfa: no installed TFA gun pre-selects an attachment; class defaults are untested")
                    done()
                    return
                end
                local wep = give(bot(state, "b"), chosen.class)
                timer.Simple(0.3, function()
                    expect(installed(wep, chosen.slot)).to.equal(chosen.default)
                    done()
                end)
            end
        },
        {
            name = "Attachments: the delayed class default does not override an applied build",
            skip = noTfa,
            async = true,
            timeout = 5,
            func = function(state)
                local chosen = find(function(_, slot) return slot.default ~= nil end)
                if chosen == nil then
                    print("[PW] tfa: no installed TFA gun pre-selects an attachment; the default race is untested")
                    done()
                    return
                end
                ---@type PW.OptionId|false
                local other = false
                for _, id in ipairs(chosen.options) do
                    if id ~= chosen.default then other = id end
                end
                local wep = give(bot(state, "b"), chosen.class)
                local result = call("Apply", wep, { [chosen.slot] = other }) --[[@as PW.Build]]
                expect(result[chosen.slot]).to.equal(other)
                timer.Simple(0.3, function()
                    expect(installed(wep, chosen.slot)).to.equal(other)
                    expect(PW._Tfa.pending[wep]).to.beNil()
                    done()
                end)
            end
        },
        {
            name = "Attachments: live stats follow the applied build",
            skip = noTfa,
            async = true,
            timeout = 5,
            func = function(state)
                local chosen = must(find(function(class, slot, options)
                    for _, id in ipairs(options) do
                        local s = call("GetOptionStats", class, slot.id, id) --[[@as PW.OptionStats?]]
                        if s ~= nil and (s.spread ~= nil or s.recoil ~= nil or s.adsTime ~= nil) then return true end
                    end
                    return false
                end))
                ---@type PW.OptionId?
                local option = nil
                for _, id in ipairs(chosen.options) do
                    local s = call("GetOptionStats", chosen.class, chosen.slot, id) --[[@as PW.OptionStats?]]
                    if option == nil and s ~= nil and (s.spread ~= nil or s.recoil ~= nil or s.adsTime ~= nil) then
                        option = id
                    end
                end
                local wep = give(bot(state, "a"), chosen.class)
                call("Apply", wep, { [chosen.slot] = false })
                local before = call("GetLiveStats", wep) --[[@as PW.Stats]]
                expect(call("Apply", wep, { [chosen.slot] = must(option) })[chosen.slot]).to.equal(option)
                local after = call("GetLiveStats", wep) --[[@as PW.Stats]]
                local changed = before.spread ~= after.spread or before.recoil ~= after.recoil
                    or before.adsTime ~= after.adsTime
                expect(changed).to.beTrue()
                timer.Simple(0.1, function() done() end)
            end
        },
        {
            name = "Attachments: an extended magazine refills the clip to the new capacity",
            skip = noTfa,
            async = true,
            timeout = 5,
            func = function(state)
                ---@type { class: string, slot: string, option: string, add: number }?
                local mag = nil
                for _, class in ipairs(guns()) do
                    for _, slot in ipairs(call("GetSlots", class, nil) --[[@as PW.Slot[] ]]) do
                        for _, id in ipairs(ids(call("GetOptions", class, slot.id) --[[@as PW.Option[] ]])) do
                            local s = call("GetOptionStats", class, slot.id, id) --[[@as PW.OptionStats?]]
                            if mag == nil and slot.default == nil and s ~= nil and (s.magazineAdd or 0) > 0 then
                                mag = { class = class, slot = slot.id, option = id, add = s.magazineAdd }
                            end
                        end
                    end
                end
                if mag == nil then
                    print("[PW] tfa: no installed TFA gun offers an extended magazine; the clip refill is untested")
                    done()
                    return
                end
                local wep = give(bot(state, "a"), mag.class)
                local _, before = call("GetClip", wep) --[[@as integer, integer]]
                expect(wep:Clip1()).to.equal(before)
                expect(call("Apply", wep, { [mag.slot] = mag.option })[mag.slot]).to.equal(mag.option)
                local _, after = call("GetClip", wep) --[[@as integer, integer]]
                expect(after).to.equal(before + mag.add)
                expect(wep:Clip1()).to.equal(after)
                timer.Simple(0.1, function() done() end)
            end
        },
        {
            name = "Customization lock: TFA's own attachment request path refuses",
            skip = noTfa,
            async = true,
            timeout = 5,
            func = function(state)
                local chosen = pick()
                local ply = bot(state, "a")
                local wep = give(ply, chosen.class)
                expect(PW._Tfa.lock.on).to.beTrue()
                -- After the defaults-pending tick, as a client's TFA_Attachment_Set would arrive.
                timer.Simple(0.2, function()
                    local before = wep.Attachments[chosen.cat].sel
                    expect(wep:SetTFAAttachment(chosen.cat, chosen.options[2], ply)).to.beFalse()
                    expect(wep.Attachments[chosen.cat].sel).to.equal(before)
                    expect(wep:SetTFAAttachment(chosen.cat, chosen.options[1], ply)).to.beFalse()
                    expect(wep.Attachments[chosen.cat].sel).to.equal(before)
                    done()
                end)
            end
        },
        {
            name = "Lock: a detach outside Apply is refused; unlocking allows it again",
            skip = noTfa,
            async = true,
            timeout = 5,
            cleanup = function() lib().SetLocked(true) end,
            func = function(state)
                local chosen = pick()
                local wep = give(bot(state, "a"), chosen.class)
                local option = chosen.options[1]
                expect(call("Apply", wep, { [chosen.slot] = option })[chosen.slot]).to.equal(option)
                timer.Simple(0.2, function()
                    expect(wep:SetTFAAttachment(chosen.cat, "", true, false)).to.beFalse()
                    expect(installed(wep, chosen.slot)).to.equal(option)
                    call("SetCustomizationLocked", false)
                    expect(PW._Tfa.lock.on).to.beFalse()
                    expect(wep:SetTFAAttachment(chosen.cat, "", true, false)).to.beTrue()
                    expect(installed(wep, chosen.slot)).to.equal(chosen.default or false)
                    call("SetCustomizationLocked", true)
                    call("SetCustomizationLocked", true)
                    expect(PW._Tfa.lock.on).to.beTrue()
                    done()
                end)
            end
        },
        {
            name = "Lock: sv_tfa_cmenu is 0 and sv_tfa_attachments_enabled is 1 while the mode runs; " ..
                "ShutDown restores them",
            skip = noTfa,
            cleanup = function() lib().SetLocked(true) end,
            func = function()
                expect(GetConVar("sv_tfa_cmenu"):GetString()).to.equal("0")
                expect(GetConVar("sv_tfa_attachments_enabled"):GetString()).to.equal("1")
                local saved = table.Copy(PW._Tfa.lock.saved) --[[@as table<string, string>]]
                expect(saved.sv_tfa_cmenu).toNot.beNil()
                local module = must(PW.Modules.Get("tfa")) --[[@as table<string, any>]]
                local hooks = must(rawget(module, "_EngineHooks")) --[[@as table<string, function>]]
                expect(isfunction(hooks.ShutDown)).to.beTrue()
                -- ShutDown lifts the lock: the replaced values come back.
                lib().SetLocked(false)
                for name, value in pairs(saved) do expect(GetConVar(name):GetString()).to.equal(value) end
                lib().SetLocked(true)
                expect(GetConVar("sv_tfa_cmenu"):GetString()).to.equal("0")
            end
        },
        {
            name = "HUD: TFA's hitmarker, key hints and ammo HUD are hidden on clients; the crosshair stays",
            skip = function() return rawget(PW, "Tfa") == nil end,
            func = function()
                local hud = lib().ClientHudConVars
                expect(hud).to.deepEqual({ cl_tfa_hud_hitmarker_enabled = "0", cl_tfa_hud_keybindhints_enabled = "0" })
                expect(lib().HiddenHud.TFA_HUDAmmo).to.beTrue()
                expect(lib().HiddenHud.TFA_HUDFallback).to.beTrue()
                expect(lib().HiddenHud.CHudCrosshair).to.beNil()
                for name in pairs(hud) do expect(string.find(name, "crosshair", 1, true)).to.beNil() end
                -- The swap sets and restores the player's own values.
                local current = { cl_tfa_hud_hitmarker_enabled = "1", cl_tfa_hud_keybindhints_enabled = "1" }
                ---@type PW.ConVarIO
                local io = { get = function(name) return current[name] end,
                    set = function(name, value) current[name] = value end }
                ---@type PW.ConVarSwap
                local swap = { on = false, saved = {} }
                PW.WeaponConVars.Swap(swap, hud, true, io)
                expect(current).to.deepEqual(hud)
                PW.WeaponConVars.Swap(swap, hud, false, io)
                expect(current.cl_tfa_hud_hitmarker_enabled).to.equal("1")
                expect(current.cl_tfa_hud_keybindhints_enabled).to.equal("1")
                local module = must(PW.Modules.Get("tfa")) --[[@as table<string, any>]]
                local hooks = must(rawget(module, "_EngineHooks")) --[[@as table<string, function>]]
                if CLIENT then expect(isfunction(hooks.HUDShouldDraw)).to.beTrue() end
                expect(hooks.TFA_GetStat).toNot.beNil()
            end
        },
        {
            name = "Stat mods change the server-side reload time and removal restores it",
            skip = noTfa,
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
                    local base = reloadTime(wep)
                    expect(base > 0).to.beTrue()
                    PW.SetStatMods(ply, { reload_time = 0.5 })
                    timer.Simple(0.2, function()
                        local faster = reloadTime(wep)
                        print(string.format("[PW] tfa: reload time %s: %.3f s, with reload_time 0.5: %.3f s",
                            chosen.class, base, faster))
                        expect(math.abs(faster - base * 0.5) < 1e-3).to.beTrue()
                        expect(call("SupportedStatMods").reload_time).to.beTrue()
                        expect(call("SupportedStatMods").sprint_to_fire).to.beNil()
                        PW.SetStatMods(ply, {})
                        timer.Simple(0.2, function()
                            expect(math.abs(reloadTime(wep) - base) < 1e-3).to.beTrue()
                            done()
                        end)
                    end)
                end)
            end
        },
        {
            name = "PrepareForBot runs without errors; two bots keep different builds of the same class",
            skip = noTfa,
            async = true,
            timeout = 5,
            func = function(state)
                local chosen = pick()
                local a, b = bot(state, "a"), bot(state, "b")
                local wepA, wepB = give(a, chosen.class), give(b, chosen.class)
                call("PrepareForBot", a, wepA)
                call("PrepareForBot", b, wepB)
                expect(adapter():IsValid()).to.beTrue()
                local first, second = chosen.options[1], chosen.options[2]
                local resultA = call("Apply", wepA, { [chosen.slot] = first }) --[[@as PW.Build]]
                expect(resultA[chosen.slot]).to.equal(first)
                expect((call("Apply", wepB, { [chosen.slot] = second }) --[[@as PW.Build]])[chosen.slot])
                    .to.equal(second)
                expect(installed(wepA, chosen.slot)).to.equal(first)
                expect(installed(wepB, chosen.slot)).to.equal(second)
                timer.Simple(0.5, function()
                    assert(IsValid(wepA) and IsValid(wepB), "TFA build instances were removed before observation")
                    expect(installed(wepA, chosen.slot)).to.equal(first)
                    expect(installed(wepB, chosen.slot)).to.equal(second)
                    done()
                end)
            end
        },
        {
            name = "BotAction: firemode cycles a selective-fire TFA weapon; melee returns false",
            skip = noTfa,
            async = true,
            timeout = 8,
            func = function(state)
                ---@type string?
                local class = nil
                for _, candidate in ipairs(guns()) do
                    local stored = must(lib().Stored(candidate))
                    local modes = stored.FireModes or (istable(stored.Primary) and stored.Primary.FireModes)
                    if class == nil and istable(modes) and #modes > 2 then class = candidate end
                end
                local ply = bot(state, "b")
                local wep = give(ply, class or pick().class)
                ply:SelectWeapon(wep:GetClass())
                expect(call("BotAction", ply, wep, "melee", nil)).to.beFalse()
                expect(call("BotAction", ply, wep, "no_such_action", nil)).to.beFalse()
                if class == nil then
                    print("[PW] tfa: no installed TFA gun has selective fire; firemode returns false")
                    expect(call("BotAction", ply, wep, "firemode", nil)).to.beFalse()
                    done()
                    return
                end
                local tries = 0
                local function try()
                    tries = tries + 1
                    local before = wep:GetFireMode()
                    if call("BotAction", ply, wep, "firemode", nil) then
                        expect(wep:GetFireMode()).toNot.equal(before)
                        done()
                        return
                    end
                    assert(tries < 20, "BotAction firemode never ran: the weapon never became idle")
                    timer.Simple(0.25, try)
                end
                timer.Simple(0.25, try)
            end
        },
        {
            name = "Bots: a bot fires and reloads a TFA rifle",
            skip = noTfa,
            async = true,
            timeout = 20,
            cleanup = function(state)
                for _, ply in pairs(state.pool --[[@as table<string, Player>]]) do
                    if IsValid(ply) then PW.BotInput.SetScripted(ply, { buttons = 0 }) end
                end
            end,
            func = function(state)
                ---@type string?
                local class = nil
                for _, info in ipairs(call("ListWeapons") --[[@as PW.WeaponInfo[] ]]) do
                    if class == nil and info.kind == "gun" and info.category == "ar" then class = info.class end
                end
                class = class or pick().class
                local ply = bot(state, "a")
                ply:StripWeapons()
                local wep = give(ply, must(class))
                call("PrepareForBot", ply, wep)
                ply:SelectWeapon(wep:GetClass())
                local full = wep:Clip1()
                local phase, deadline = "fire", CurTime() + 15
                local function watch()
                    assert(IsValid(wep) and ply:Alive(), "the bot or its TFA weapon is gone")
                    assert(CurTime() < deadline, "TFA bot smoke stalled in phase " .. phase .. ", clip " ..
                        wep:Clip1() .. "/" .. full .. ", status " .. tostring(wep:GetStatus()))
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
                        print(string.format("[PW] tfa: bot fired and reloaded %s (%d rounds)", wep:GetClass(), full))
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
            skip = noTfa,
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
