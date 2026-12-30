-- PW16 editor preview, focusable rows, option locks, prices and non-destructive draft changes.

local catalogue = {
    weapons = { pwt_primary = { Name = "Test primary", Category = "ar", Cost = 6 } },
    equipment = {
        pwt_frag = { Name = "Test Frag", Category = "lethal", Weapon = "pwt_swep" },
        pwt_alias = { Name = "Test Alias", Category = "lethal", Weapon = "pwt_swep" },
        pwt_mine = { Name = "Test Mine", Category = "lethal" },
        pwt_flash = { Name = "Test Flash", Category = "tactical" },
        pwt_stim = { Name = "Test Stim", Category = "tactical", Cost = 2 }
    },
    perks = {
        ready_up = { Name = "Ready Up", Group = 1 }, stockpile = { Name = "Stockpile", Group = 1 },
        soft_landing = { Name = "Soft Landing", Group = 1, Cost = 4 },
        flash_guard = { Name = "Flash Guard", Group = 1, Cost = 3 },
        fleet_foot = { Name = "Fleet Foot", Group = 1, Cost = 2, Unlock = 5 }
    },
    streaks = { pwt_uav = { Name = "Test UAV", Kills = 4 } }
}

---@type PW.LoadoutLookup
local function lookup(kind, id)
    if kind == "wildcards" or (kind == "perks" and id == "continuity") then
        return PW.Loadout._RegistryLookup(kind, id)
    end
    local defs = catalogue[kind]
    return defs ~= nil and defs[id] or nil
end

---@param kind string
---@return table<string, any>[]
local function list(kind)
    ---@type table<string, any>[]
    local out = {}
    local ids = table.GetKeys(catalogue[kind] or {}) --[[@as string[] ]]
    if kind == "wildcards" then ids = { "double_lethal", "double_tactical", "specialist", "perk_greed" } end
    if kind == "perks" then ids[#ids + 1] = "continuity" end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local data = lookup(kind, id)
        if data ~= nil then
            local item = table.Copy(data) --[[@as table<string, any>]]
            item.ClassName = id
            out[#out + 1] = item
        end
    end
    return out
end

---@param value PW.Loadout
---@return PW.LoadoutUIEditorInput
local function input(value)
    return { declared = PW._Loadout.slots, order = PW.Loadout.GetSlotIds(), loadout = value, list = list,
        ctx = { lookup = lookup, budget = 10, maxattachments = 5 } }
end

---@param model PW.LoadoutUIEditor
---@param id string
---@return PW.LoadoutUIRow?
local function rowOf(model, id)
    for _, row in ipairs(model.rows) do
        if row.id == id then return row end
    end
end

---@param data PW.LoadoutUIEditorInput
---@param rowId string
---@param id string
---@return PW.LoadoutUIOption?
local function optionOf(data, rowId, id)
    local ui = assert(PW.LoadoutUI)
    local model = ui.Editor(data)
    local row = rowOf(model, rowId)
    if row == nil then return nil end
    for _, option in ipairs(ui.Options(data, row, model.slots)) do
        if option.id == id then return option end
    end
end

---@param text string?
---@param term string
---@return boolean
local function contains(text, term)
    return (text or ""):lower():find(term:lower(), 1, true) ~= nil
end

return {
    groupName = "PW16 wildcard class editor",
    cases = {
        {
            name = "Dual preview: warn about equipment replacement and show projected cost before changing the draft",
            func = function()
                local ui = assert(PW.LoadoutUI)
                local classic = { primary = "pwt_primary", lethal = "pwt_frag", tactical = "pwt_flash" }
                local data = input(classic)
                local model = ui.Editor(data)
                expect(model.meter.text).to.equal("8 / 10")
                local choice = optionOf(data, "wildcard#1", "double_lethal")
                expect(choice).to.exist()
                if choice == nil then return end
                expect(choice.cost).to.equal(1)
                expect(contains(choice.description, "tactical") or contains(choice.hint, "tactical")).to.beTrue()
                expect(contains(choice.hint, "8 / 10")).to.beTrue()
                expect(data.loadout.tactical).to.equal("pwt_flash")
                data.loadout = ui.SetItem(data, "wildcard#1", "double_lethal")
                model = ui.Editor(data)
                expect(rowOf(model, "tactical")).to.beNil()
                expect(rowOf(model, "lethal#1")).to.exist()
                expect(rowOf(model, "lethal#2")).to.exist()
                expect(rowOf(model, "wildcard#1")).to.exist() -- Focus identity survives a row rebuild.
                data.loadout = ui.SetItem(data, "lethal#2", "pwt_mine")
                expect(ui.Editor(data).meter.text).to.equal("9 / 10")
                expect(classic.tactical).to.equal("pwt_flash")
                expect((classic --[[@as PW.Loadout]]).wildcard).to.beNil()
            end
        },
        {
            name = "Dual picker: the other card, sibling pick and SWEP aliases are unavailable for different reasons",
            func = function()
                local data = input({ wildcard = "double_lethal", lethal = { "pwt_frag" } })
                local rival = optionOf(data, "wildcard#2", "double_tactical")
                expect(rival).to.exist()
                if rival == nil then return end
                expect(rival.locked).to.beTrue()
                expect(contains(rival.reason, "double lethal") or contains(rival.reason, "conflict")).to.beTrue()
                local duplicate = assert(optionOf(data, "lethal#2", "pwt_frag"))
                expect(duplicate.locked).to.beTrue()
                expect(duplicate.reason).to.equal("Already picked")
                local alias = assert(optionOf(data, "lethal#2", "pwt_alias"))
                expect(alias.locked).to.beTrue()
                expect(contains(alias.reason, "weapon")).to.beTrue()
                expect(optionOf(data, "lethal#2", "pwt_flash")).to.beNil()
                expect(assert(optionOf(data, "lethal#2", "pwt_mine")).locked).to.beFalse()
                expect(assert(optionOf(data, "wildcard#2", "specialist")).locked).to.beFalse()
                expect(assert(optionOf(data, "wildcard#2", "perk_greed")).locked).to.beFalse()
                expect(assert(optionOf(data, "wildcard#1", "double_tactical")).locked).to.beFalse()
            end
        },
        {
            name = "Dual draft: clearing row one promotes row two; removing the card restores normal rows",
            func = function()
                local ui = assert(PW.LoadoutUI)
                local raw = { wildcard = "double_tactical", tactical = { "pwt_stim", "pwt_flash" } }
                local data = input(raw)
                local model = ui.Editor(data)
                expect(rowOf(model, "lethal")).to.beNil()
                expect(rowOf(model, "tactical#1")).to.exist()
                expect(rowOf(model, "tactical#2")).to.exist()
                data.loadout = ui.SetItem(data, "tactical#1", nil)
                expect(PW.Loadout._Items(data.loadout.tactical)).to.deepEqual({ "pwt_flash" })
                expect(rowOf(ui.Editor(data), "tactical#1")).to.exist()
                data.loadout = ui.SetItem(data, "wildcard#1", nil)
                expect(data.loadout.tactical).to.equal("pwt_flash")
                model = ui.Editor(data)
                expect(rowOf(model, "lethal")).to.exist()
                expect(rowOf(model, "tactical")).to.exist()
                expect(rowOf(model, "tactical#2")).to.beNil()
                expect(raw.tactical).to.deepEqual({ "pwt_stim", "pwt_flash" })
            end
        },
        {
            name = "Specialist editor: replace Classic rows with three ordered free milestones in kills or score",
            func = function()
                local ui, earn = assert(PW.LoadoutUI), "kills"
                local setting = PW.Setting
                stub(PW, "Setting").with(function(id)
                    if id == "streaks.earn" then return earn end
                    return setting(id)
                end)
                local classic = { perk1 = "ready_up", perk3 = "continuity", streak1 = "pwt_uav" }
                local data = input(classic)
                expect(rowOf(ui.Editor(data), "streak1")).to.exist()
                data.loadout = ui.SetItem(data, "wildcard#1", "specialist")
                data.loadout = ui.SetItem(data, "specialist#1", "flash_guard")
                data.loadout = ui.SetItem(data, "specialist#2", "soft_landing")
                data.loadout = ui.SetItem(data, "specialist#3", "stockpile")
                local model = ui.Editor(data)
                expect(rowOf(model, "streak1")).to.beNil()
                expect(rowOf(model, "perk1")).to.exist()
                expect(#model.rows >= 5).to.beTrue()
                expect(model.rows[#model.rows - 3].id).to.equal("wildcard#2")
                local rewards = { "flash_guard", "soft_landing", "stockpile" }
                for index, id in ipairs(rewards) do
                    local rowId = "specialist#" .. index
                    local row = rowOf(model, rowId)
                    expect(row).to.exist()
                    if row == nil then return end
                    expect(model.rows[#model.rows - 3 + index].id).to.equal(rowId)
                    expect(row.item).to.equal(id)
                    expect(row.cost).to.equal(0)
                    expect(contains(row.label .. " " .. row.costText, (index * 3) .. " kills")).to.beTrue()
                    local option = assert(optionOf(data, rowId, id))
                    expect(option.cost).to.equal(0)
                    expect(option.costText == "0" or option.costText:upper() == "FREE").to.beTrue()
                end
                expect(model.meter.text).to.equal("3 / 10")
                expect(model.check).to.beNil()
                earn = "score"
                local score = ui.Editor(data)
                for index = 1, 3 do
                    local row = assert(rowOf(score, "specialist#" .. index))
                    expect(contains(row.label .. " " .. row.costText, tostring(index * 300))).to.beTrue()
                    expect(contains(row.label .. " " .. row.costText, "points") or
                        contains(row.label .. " " .. row.costText, "score")).to.beTrue()
                end
                expect(classic.streak1).to.equal("pwt_uav")
                data.loadout = ui.SetItem(data, "wildcard#1", nil)
                expect(data.loadout.specialist).to.beNil()
                expect(rowOf(ui.Editor(data), "streak1")).to.exist()
            end
        },
        {
            name = "Specialist picker: block reward siblings and spawn picks including Greed; retain unlock reasons",
            func = function()
                local data = input({ wildcard = { "specialist", "perk_greed" },
                    perk1 = { "ready_up", "stockpile" }, specialist = { "soft_landing" } })
                data.ctx.isUnlocked = function(kind, id) return kind ~= "perks" or id ~= "fleet_foot" end
                local spawn = optionOf(data, "specialist#2", "stockpile")
                expect(spawn).to.exist()
                if spawn == nil then return end
                expect(spawn.locked).to.beTrue()
                expect(contains(spawn.reason, "equipped") or contains(spawn.reason, "picked")).to.beTrue()
                expect(assert(optionOf(data, "specialist#2", "soft_landing")).locked).to.beTrue()
                expect(assert(optionOf(data, "specialist#2", "flash_guard")).locked).to.beFalse()
                local unlock = assert(optionOf(data, "specialist#2", "fleet_foot"))
                expect(unlock.locked).to.beTrue()
                expect(contains(unlock.reason, "level 5")).to.beTrue()
                local deferred = assert(optionOf(data, "perk1#2", "soft_landing"))
                expect(deferred.locked).to.beTrue()
                expect(contains(deferred.reason, "specialist") or contains(deferred.reason, "picked")).to.beTrue()
            end
        },
        {
            name = "Continuity remains legal but the Specialist editor warns for an inherited equipped Continuity",
            func = function()
                local ui = assert(PW.LoadoutUI)
                local raw = { wildcard = "specialist", perk3 = "continuity" }
                local data = input(raw)
                local model = ui.Editor(data)
                expect(model.check).to.beNil()
                local row = assert(rowOf(model, "perk3"))
                expect(row.item).to.equal("continuity")
                local warning = (model --[[@as table<string, any>]]).warning or
                    (row --[[@as table<string, any>]]).warning or row.problem
                expect(contains(warning, "does not work with specialist")).to.beTrue()
                local option = assert(optionOf(data, "perk3", "continuity"))
                expect(option.locked).to.beFalse()
                expect(contains(option.description, "does not work with specialist")).to.beTrue()
            end
        }
    }
}
