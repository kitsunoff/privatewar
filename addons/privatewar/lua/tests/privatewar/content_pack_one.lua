local packId = "pack1_crossfire"
local killhouse = "gm_hl_killhouse_v3"
local crook = "de_crookcounty"
local deconstruct = "dm_deconstruct"
local postbellum = "tdm_postbellum"
local sunny = "de_crookcounty_sunny"

local function absent()
    return not file.Exists("privatewar/passes/" .. packId .. ".lua", "LUA")
        and not file.Exists("privatewar/playlists/" .. packId .. ".lua", "LUA")
end

---@param map string
---@param audited boolean
---@return PW.MapEntry
local function spawnFixture(map, audited)
    -- Synthetic points for the admission test only; these are not BSP geometry.
    return { ClassName = map, Pack1Audited = audited, Spawns = {
        [1] = { { pos = Vector(10, 20, 30), yaw = 90 } },
        [2] = { { pos = Vector(-10, -20, 30), yaw = 0 } }
    } } --[[@as PW.MapEntry]]
end

return {
    groupName = "PW Content Pack 1: Crossfire pilot",
    cases = {
        {
            name = "The registered paid pass has stable rising thresholds and real grant-only card rewards",
            skip = absent,
            func = function()
                local pass = assert(assert(PW.Passes).GetDefinition(packId))
                expect(pass.price).to.equal(9000)
                expect(pass.total).to.equal(222000)
                expect(#pass.tiers).to.equal(24)
                local previous, xp, currency, exclusiveCards = 0, 0, 0, 0
                ---@type table<string, boolean>
                local ids = {}
                local unlocks = assert(PW.Unlocks)
                for i, tier in ipairs(pass.tiers) do
                    expect(tier.id).to.equal(string.format("t%02d", i))
                    expect(tier.xp > previous).to.beTrue()
                    previous = tier.xp
                    expect((tier.reward.xp or 0) > 0).to.beTrue()
                    xp = xp + (tier.reward.xp or 0)
                    currency = currency + (tier.reward.currency or 0)
                    for _, item in ipairs(tier.reward.items or {}) do
                        expect(item.kind).to.equal("cards")
                        expect(ids[item.id]).to.beNil()
                        ids[item.id], exclusiveCards = true, exclusiveCards + 1
                        local description = unlocks.Describe(item)
                        expect(description.valid).to.beTrue()
                        local card = assert(PW.Registries.cards.Get(item.id)) --[[@as PW.CallingCard]]
                        expect(file.Exists("materials/" .. card.Material, "GAME")).to.beTrue()
                        expect(card.Unlock).to.deepEqual({ level = false, reward = "pass",
                            hint = "Earned at Crossfire Pass tier " .. i })
                    end
                end
                expect(xp).to.equal(19350)
                expect(currency).to.equal(1200)
                expect(exclusiveCards).to.equal(8)
            end
        },
        {
            name = "Crossfire quotes 9000 credits for new buyers and never charges an existing owner again",
            skip = absent,
            func = function()
                local passes, economy = assert(PW.Passes), assert(PW.Economy)
                local pass = assert(passes.GetDefinition(packId))
                local key = "passes:" .. packId
                local enabled, paid = true, false
                ---@type PW.EconomyContext
                local context = { catalogue = economy._LiveCatalogue(), offered = {}, currency = 8999,
                    unlocked = function() return true end, owned = function(offer) return paid and offer == key end }
                local _, reason = economy._Quote(context, key)
                expect(reason).to.equal("funds")
                context.currency = 9000
                local quote = assert(economy._Quote(context, key))
                expect(quote.price).to.equal(9000)
                expect(quote.grants).to.deepEqual({ key })
                expect(assert(passes.GetDefinition("vanilla")).price).to.equal(0)

                stub(economy, "_Active").with(function() return enabled end)
                stub(assert(PW.Unlocks), "IsEntitled").with(function(_, kind, id)
                    return paid and kind == "passes" and id == packId
                end)
                local ply = {} --[[@as Player]]
                local function route()
                    return passes._RouteXP({ pass }, {}, 3000, packId, function() return passes.IsOwned(ply, pass) end)
                end
                expect(route()[packId]).to.beNil()
                paid, context.currency = true, 0
                local _, owned = economy._Quote(context, key)
                expect(owned).to.equal("owned")
                expect(route()[packId]).to.equal(3000)
                paid, enabled = false, false
                expect(route()[packId]).to.equal(3000)
            end
        },
        {
            name = "Missing card art refuses registration and the actual tier quote pays its published fallback",
            skip = absent,
            func = function()
                local passes = assert(PW.Passes)
                local tier = assert(passes.GetDefinition(packId)).tiers[1]
                local reward = assert(tier.reward.items)[1]
                local loadCard = assert(CompileFile("privatewar/cards/" .. reward.id .. ".lua"))
                local missingArt = { CARD = {}, file = { Exists = function() return false end } }
                setfenv(loadCard, setmetatable(missingArt, { __index = _G }))
                local ok, reason = pcall(loadCard)
                expect(ok).to.beFalse()
                expect(string.find(tostring(reason), "missing calling card material", 1, true) ~= nil).to.beTrue()
                local cards = PW.Registries.cards
                local get = cards.Get
                stub(cards, "Get").with(function(id) if id ~= reward.id then return get(id) end end)
                local unlocks = assert(PW.Unlocks)
                expect(unlocks.Describe(reward).valid).to.beFalse()
                local quote = passes._QuoteTierReward(unlocks, {} --[[@as Player]], tier.reward,
                    "pass:" .. packId .. ":" .. tier.id)
                expect(quote.items).to.deepEqual({})
                expect(quote.opts.currency).to.equal(50)
                expect(quote.opts.xp).to.equal(250)
            end
        },
        {
            name = "Eight registered templates yield four deterministic pass challenges and never enter weeklies",
            skip = absent,
            func = function()
                local pass = assert(assert(PW.Passes).GetDefinition(packId))
                local ch = assert(PW.Challenges)
                ---@type PW.ChallengeCandidate[]
                local catalogue = {}
                ---@type table<string, boolean>
                local events = {}
                for _, candidate in ipairs(ch._ChallengeCatalogue()) do
                    local template = candidate.template
                    if pass.challenges[template.id] then
                        expect(template.pool).to.equal("none")
                        expect(template.definition.PassXP).to.equal(3000)
                        expect(next(template.params)).to.beNil()
                        local objective = template.objectives[1]
                        expect(#objective.events).to.equal(1)
                        events[objective.events[1]] = true
                        catalogue[#catalogue + 1] = candidate
                    end
                end
                expect(table.Count(pass.challenges)).to.equal(8)
                expect(#catalogue).to.equal(8)
                expect(events).to.deepEqual({ kill = true, match_end = true, score = true,
                    medal = true, streak_earned = true })
                expect(pass.count).to.equal(4)
                local opts = { count = pass.count, bonusNeeded = 0, pool = "none", salt = "pass:" .. packId,
                    maxId = math.min(ch._MaxInstanceId, 49 - #packId), seed = 17 }
                local week = ch._Select(2967, catalogue, opts)
                expect(#week.items).to.equal(4)
                expect(ch._Select(2967, catalogue, opts)).to.deepEqual(week)
                expect(ch._Select(2967, catalogue, {}).items).to.deepEqual({})
            end
        },
        {
            name = "Audited Killhouse registers both measured native spawn banks and resolves TDM and KC",
            skip = absent,
            func = function()
                local map = assert(PW.Map)
                local entry = assert(map.Get(killhouse))
                expect(entry.Pack1Audited).to.beTrue()
                local spawns = assert(entry.Spawns)
                expect(#spawns[1]).to.equal(5)
                expect(#spawns[2]).to.equal(6)
                expect(spawns[1][1].pos).to.equal(Vector(-11, -473.5, -383))
                expect(spawns[2][3].pos).to.equal(Vector(1847, -381, -383))
                expect(spawns[2][3].yaw).to.equal(211.5)
                for _, id in ipairs({ "tdm", "kc", "dom", "hardpoint", "snd" }) do
                    local mode = assert(assert(PW.Modes).Get(id)) --[[@as PW.Mode]]
                    expect(map.ModeFits(mode, killhouse)).to.equal(id == "tdm" or id == "kc")
                end
                ---@param path string
                ---@param realm string
                local function installed(path, realm)
                    return realm == "GAME" and (path == "maps/" .. killhouse .. ".bsp"
                        or path == "maps/" .. killhouse .. ".nav")
                end
                stub(file, "Exists").with(installed)
                local definition = table.Copy(assert(assert(PW.Playlists).Get(packId)))
                local data = assert(assert(PW.Playlist).Resolve(definition))
                expect(data.Maps).to.deepEqual({ killhouse })
                expect(data.Modes).to.deepEqual({ tdm = 2, kc = 1 })
            end
        },
        {
            name = "Deconstruct registers measured DOM and Hardpoint candidates"
                .. " without changing spawn or playlist admission",
            skip = absent,
            func = function()
                local map = assert(PW.Map)
                local entry = assert(map.Get(deconstruct))
                expect(entry.Pack1Audited).to.beNil()
                expect(entry.Spawns).to.beNil()
                local modes = assert(entry.Modes)
                expect(modes.snd).to.beNil()
                local flags = assert(assert(modes.dom).flags)
                expect(flags.A).to.equal(Vector(-225, -525, -383.96875))
                expect(flags.B).to.equal(Vector(-275, -1412.5, 112.03125))
                expect(flags.C).to.equal(Vector(-1237.5, 337.5, 280.03125))
                local layout = assert(modes.hardpoint) --[[@as PW.HardpointLayout]]
                local zones = layout.zones
                expect(#zones).to.equal(3)
                for index, letter in ipairs({ "A", "B", "C" }) do
                    local zone = zones[index]
                    expect(zone.id).to.equal(letter)
                    expect(zone.pos).to.equal(flags[letter])
                    expect(rawequal(zone.pos, flags[letter])).to.beFalse()
                    expect(zone.radius).to.equal(128)
                    expect(zone.above).to.equal(48)
                    expect(zone.below).to.equal(16)
                end
                for _, id in ipairs({ "tdm", "kc", "dom", "hardpoint", "snd" }) do
                    local mode = assert(assert(PW.Modes).Get(id)) --[[@as PW.Mode]]
                    expect(map.ModeFits(mode, deconstruct)).to.equal(id ~= "snd")
                end
                -- Measured shared XY: the lower floor must not count in the proposed higher capture zone.
                local lower = Vector(-243, -1412.5, -15.96875)
                local upper = Vector(-243, -1412.5, 112.03125)
                expect(assert(PW.DomFlags)._Inside(lower, upper)).to.beTrue()
                expect(assert(PW.DomFlags)._Inside(flags.B, lower)).to.beFalse()
                expect(assert(PW.DomFlags)._Inside(flags.B, upper)).to.beTrue()
                expect(assert(PW.Hardpoint).Inside(zones[2], lower)).to.beFalse()
                expect(assert(PW.Hardpoint).Inside(zones[2], upper)).to.beTrue()
                ---@param path string
                ---@param realm string
                local function installed(path, realm)
                    return realm == "GAME" and (path == "maps/" .. deconstruct .. ".bsp"
                        or path == "maps/" .. deconstruct .. ".nav")
                end
                stub(file, "Exists").with(installed)
                local definition = table.Copy(assert(assert(PW.Playlists).Get(packId)))
                local resolved, reason = assert(PW.Playlist).Resolve(definition)
                expect(resolved).to.beNil()
                expect(string.find(assert(reason), deconstruct .. " has no audited spawn layout", 1, true) ~= nil)
                    .to.beTrue()
            end
        },
        {
            name = "The real resolver includes installed audited pack maps only and fails closed on a removed layout",
            skip = absent,
            func = function()
                local source = assert(assert(PW.Playlists).Get(packId))
                local definition = table.Copy(source)
                ---@type table<string, PW.MapEntry>
                local layouts = {
                    [killhouse] = spawnFixture(killhouse, true), [crook] = spawnFixture(crook, true),
                    [postbellum] = spawnFixture(postbellum, true), [deconstruct] = spawnFixture(deconstruct, false),
                    [sunny] = spawnFixture(sunny, true), gm_construct = spawnFixture("gm_construct", true)
                }
                local installed = { [killhouse] = true, [postbellum] = true, [deconstruct] = true,
                    [sunny] = true, gm_construct = true }
                local nav = { [killhouse] = true, [postbellum] = true }
                ---@param map string?
                local function lookup(map) return map ~= nil and layouts[map] or nil end
                stub(assert(PW.Map), "Get").with(lookup)
                ---@param path string
                ---@param realm string
                local function exists(path, realm)
                    if realm ~= "GAME" then return false end
                    local bsp = path:match("^maps/(.+)%.bsp$")
                    if bsp ~= nil then return installed[bsp] == true end
                    local name = path:match("^maps/(.+)%.nav$")
                    return name ~= nil and nav[name] == true
                end
                stub(file, "Exists").with(exists)
                local lib = assert(PW.Playlist)
                local data = assert(lib.Resolve(definition))
                expect(data.Maps).to.deepEqual({ killhouse, postbellum })
                expect(data.Modes).to.deepEqual({ tdm = 2, kc = 1 })
                local store = assert(lib._NewStore)()
                local picked = assert(lib.Sample(data, { fits = store.fits, rng = function() return 0.5 end }))
                expect(picked.map).to.equal(postbellum)
                expect(lib._Evaluate(definition, 0).active).to.beTrue()
                nav[killhouse] = nil
                expect(assert(lib.Resolve(table.Copy(source))).Maps).to.deepEqual({ postbellum })
                local withoutNav, navProblem = lib._Evaluate(definition, 0)
                expect(withoutNav.valid).to.beFalse()
                expect(string.find(assert(navProblem), killhouse .. " has no mounted navmesh", 1, true) ~= nil)
                    .to.beTrue()
                layouts[killhouse] = nil
                local availability, problem = lib._Evaluate(definition, 0)
                expect(availability.active).to.beFalse()
                expect(availability.valid).to.beFalse()
                expect(string.find(assert(problem), killhouse .. " has no audited spawn layout", 1, true) ~= nil)
                    .to.beTrue()
                layouts[postbellum] = nil
                local rejected, reason = lib.Resolve(table.Copy(source))
                expect(rejected).to.beNil()
                for _, message in ipairs({ killhouse .. " has no audited spawn layout", crook .. " is not mounted",
                    deconstruct .. " has no audited spawn layout", postbellum .. " has no audited spawn layout" }) do
                    expect(string.find(assert(reason), message, 1, true) ~= nil).to.beTrue()
                end
                installed[crook] = true
                assert(layouts[crook].Spawns)[2][1].pos.x = math.huge
                local _, bad = lib.Resolve(table.Copy(source))
                expect(string.find(assert(bad), crook .. " has invalid team spawns", 1, true) ~= nil).to.beTrue()
            end
        }
    }
}
