-- Spawn perk cards: every required presentation behavior is independent of engine painting.
local hud = assert(PW.HUD)

return {
    groupName = "PW spawn perk cards",
    cases = {
        {
            name = "Spawn wire round trips perk and wildcard IDs and refuses truncated or trailing data",
            func = function()
                local loadout = assert(PW.Loadout)
                local encode, decode = assert(loadout._EncodeSpawnPerks), assert(loadout._DecodeSpawnPerks)
                local data = assert(encode({ "ghost", "stockpile" }, { "perk_greed" }))
                local received = assert(decode(12.5, 4, data))
                expect(received).to.deepEqual({ at = 12.5, phaseSeq = 4,
                    perks = { "ghost", "stockpile" }, wildcards = { "perk_greed" } })
                for last = 0, #data - 1 do
                    expect(decode(12.5, 4, string.sub(data, 1, last)) == nil).to.beTrue()
                end
                expect(decode(12.5, 4, data .. "x") == nil).to.beTrue()
                expect(decode(12.5, 4, string.char(255) .. data) == nil).to.beTrue()
                expect(encode({ string.rep("a", 129) }, {}) == nil).to.beTrue()
                expect(encode({ "not valid" }, {}) == nil).to.beTrue()
                expect(assert(decode(12.5, 4, assert(encode({}, {})))).perks).to.deepEqual({})
            end
        },
        {
            name = "Spawn snapshot uses the separate owner-only channel without sending class state",
            func = function()
                local loadout = assert(PW.Loadout)
                local send = assert(loadout._SendSpawnPerks)
                local owner = { IsBot = function() return false end } --[[@as Player]]
                local bot = { IsBot = function() return true end } --[[@as Player]]
                ---@type Player[]
                local recipients = {}
                ---@type string[]
                local channels = {}
                local wire, at, seq = "", 0, 0
                local oversized = string.rep("a", 129)
                local perks = { oversized, "ready_up" }
                stub(assert(PW.Perks), "Get").with(function(ply)
                    expect(ply).to.equal(owner)
                    return perks
                end)
                local equipped = assert(PW._Wildcards)
                equipped[owner] = { "perk_greed", oversized }
                stub(net, "Start").with(function(name) channels[#channels + 1] = name end)
                stub(net, "WriteFloat").with(function(value) at = value end)
                stub(net, "WriteUInt").with(function(value) seq = value end)
                stub(net, "WriteData").with(function(data) wire = data end)
                stub(net, "Send").with(function(ply) recipients[#recipients + 1] = ply end)
                send(bot)
                send(owner)
                equipped[owner] = nil
                expect(channels).to.deepEqual({ "pw_loadout_spawn_perks" })
                expect(recipients).to.deepEqual({ owner })
                local snapshot = assert(loadout._DecodeSpawnPerks(at, seq, wire))
                expect(snapshot.perks).to.deepEqual({ "ready_up" })
                expect(snapshot.wildcards).to.deepEqual({ "perk_greed" })
                -- A spawn with no encodable picks must still replace the previous owner's snapshot.
                perks = { oversized }
                wire = ""
                send(owner)
                expect(recipients).to.deepEqual({ owner, owner })
                local empty = assert(loadout._DecodeSpawnPerks(at, seq, wire))
                expect(empty.perks).to.deepEqual({})
                expect(empty.wildcards).to.deepEqual({})
            end
        },
        {
            name = "Rows keep loadout order within each perk group and append wildcards",
            func = function()
                local rows = assert(hud._PerkCardRows)({ "late", "first", "middle", "second" }, { "wild" }, {
                    perks = {
                        late = { Name = "Late", Group = 3 }, first = { Name = "First", Group = 1 },
                        middle = { Name = "Middle", Group = 2 }, second = { Name = "Second", Group = 1 }
                    },
                    wildcards = { wild = { Name = "Wildcard" } }
                })
                expect({ rows[1].name, rows[2].name, rows[3].name, rows[4].name, rows[5].name }).to.deepEqual({
                    "First", "Second", "Middle", "Late", "Wildcard"
                })
                expect({ rows[1].group, rows[2].group, rows[3].group, rows[4].group }).to.deepEqual({ 1, 1, 2, 3 })
                expect(rows[5].group == nil).to.beTrue()
            end
        },
        {
            name = "Multiword and single-word monograms fall back when the icon is missing or invalid",
            func = function()
                local rows = assert(hud._PerkCardRows)({ "flak", "ghost" }, { "wild" }, {
                    perks = {
                        flak = { Name = "Flak Jacket", Group = 1 },
                        ghost = { Name = "Ghost", Group = 2, Icon = "missing" }
                    },
                    wildcards = { wild = { Name = "Perk Greed", Icon = "valid" } },
                    validIcon = function(path) return path == "valid" end
                })
                expect(rows[1].badge).to.equal("FJ")
                expect(rows[2].badge).to.equal("GH")
                expect(rows[2].icon == nil).to.beTrue()
                expect(rows[3].icon).to.equal("valid")
                expect(rows[3].badge == nil).to.beTrue()
            end
        },
        {
            name = "Fallback badges take whole UTF-8 characters and do not resolve empty icon paths",
            func = function()
                local rows = assert(hud._PerkCardRows)({ "accented", "short" }, { "wild" }, {
                    perks = {
                        accented = { Name = "Élan", Group = 1, Icon = "" },
                        short = { Name = "X", Group = 1 }
                    },
                    wildcards = { wild = { Name = "Élan Boost" } },
                    validIcon = function() error("No material path to resolve") end
                })
                expect(rows[1].badge).to.equal("ÉL")
                expect(rows[2].badge).to.equal("X")
                expect(rows[3].badge).to.equal("ÉB")
            end
        },
        {
            name = "Zero-based row index staggers entry; every row fades to zero at the configured duration",
            func = function()
                local alpha = assert(hud._PerkCardAlpha)
                local timing = { duration = 3, stagger = 0.08, fade = 0.4 }
                expect(alpha(-1, 0, timing)).to.equal(0)
                expect(alpha(0.15, 0, timing)).to.equal(1)
                expect(alpha(0.15, 2, timing)).to.equal(0)
                expect(alpha(0.16, 2, timing)).to.equal(0)
                expect(alpha(1, 2, timing)).to.equal(1)
                expect(math.abs(alpha(2.8, 2, timing) - 0.5) < 0.0001).to.beTrue()
                expect(alpha(3, 2, timing)).to.equal(0)
                expect(alpha(9, 2, timing)).to.equal(0)
                timing.duration = 4
                expect(alpha(3, 2, timing)).to.equal(1)
                expect(alpha(4, 2, timing)).to.equal(0)
            end
        },
        {
            name = "The last visible perk gets a readable hold at both minimum and default duration",
            func = function()
                local alpha = assert(hud._PerkCardAlpha)
                local timing = { duration = 0.5, stagger = 0.08, fade = 0.4 }
                expect(alpha(0, 5, timing, 6)).to.equal(0)
                expect(alpha(0.13, 5, timing, 6)).to.equal(1)
                expect(alpha(0.33, 5, timing, 6)).to.equal(1)
                expect(alpha(0.5, 5, timing, 6)).to.equal(0)
                timing.duration = 3
                expect(alpha(0.39, 5, timing, 6)).to.equal(0)
                expect(alpha(0.49, 5, timing, 6)).to.equal(1)
                expect(alpha(2.59, 5, timing, 6)).to.equal(1)
                expect(alpha(3, 5, timing, 6)).to.equal(0)
            end
        },
        {
            name = "Perk cards anchor above current streak bounds or the stock column at each HUD scale",
            func = function()
                local cfg = hud.Streaks
                for _, screen in ipairs({ { 1280, 800 }, { 1920, 1080 }, { 3440, 1440 } }) do
                    local _, sy, scale = hud._Scale(screen[1], screen[2])
                    local bottom = math.floor(cfg.bottom * sy)
                    local side, gap = math.floor(cfg.size * scale), math.floor(cfg.gap * scale)
                    local stock = hud._StreakSquareTop(bottom, side, gap, cfg.max)
                    local painted = bottom - side - gap - 23 * scale -- one square and an extra status line
                    local pad = 10 * scale
                    local anchor = hud._PerkCardBottom
                    expect(stock).to.equal(bottom - 3 * side - 2 * gap)
                    expect(anchor(stock, pad, 10, 10, painted)).to.equal(painted - pad)
                    expect(anchor(stock, pad, 10, 9, painted)).to.equal(stock - pad)
                    expect(anchor(stock, pad, 10)).to.equal(stock - pad)
                    expect(anchor(stock, pad, 10, 10)).to.equal(stock - pad)
                end
            end
        },
        {
            name = "An oversized perk list stays in the viewport and reserves a row for its hidden count",
            func = function()
                ---@type PW.PerkCardRow[]
                local rows = {}
                for index = 1, 64 do
                    rows[index] = { name = tostring(index), group = index <= 2 and 1 or 2 }
                end
                local slots = hud._PerkCardSlots
                ---@type number[]
                local offsets = {}
                local visible, hidden, height = slots(rows, 155, 40, 1, offsets)
                expect(visible).to.equal(3)
                expect(hidden).to.equal(62)
                expect(height).to.equal(134)
                expect(offsets).to.deepEqual({ 40, 84, 134 })
                visible, hidden = slots(rows, 155 * 0.66, 40 * 0.66, 0.66)
                expect(visible).to.equal(3)
                expect(hidden).to.equal(62)
                visible, hidden = slots(rows, 40, 40, 1)
                expect(visible).to.equal(1)
                expect(hidden).to.equal(64)
                visible, hidden = slots(rows, 39, 40, 1)
                expect(visible).to.equal(0)
                expect(hidden).to.equal(64)
                visible, hidden = slots({ rows[1], rows[2], rows[3] }, 134, 40, 1)
                expect(visible).to.equal(3)
                expect(hidden).to.equal(0)
            end
        },
        {
            name = "Tall perk columns stop below a painted challenge toast without moving the bottom anchor",
            func = function()
                ---@type PW.PerkCardRow[]
                local rows = {}
                for index = 1, 12 do
                    rows[index] = { name = tostring(index), group = math.ceil(index / 4) }
                end
                local cfg = hud.Streaks
                for _, screen in ipairs({ { 1280, 800 }, { 1920, 1080 }, { 3440, 1440 } }) do
                    local sx, sy, scale = hud._Scale(screen[1], screen[2])
                    local stock = hud._StreakSquareTop(math.floor(cfg.bottom * sy), math.floor(cfg.size * scale),
                        math.floor(cfg.gap * scale), cfg.max)
                    local anchor = hud._PerkCardBottom(stock, 10 * scale, 10)
                    local right = math.floor(cfg.right * sx)
                    local left, side = right - 318 * scale, 40 * scale
                    local toast = { left = screen[1] - 452 * scale, right = screen[1] - 32 * scale,
                        top = 120 * scale, bottom = 238 * scale, frame = 10 }
                    local room = hud._PerkCardRoom(anchor, left, right, scale, 10, toast)
                    local count, hidden, height = hud._PerkCardSlots(rows, room, side, scale)
                    expect(count > 0 and count < 12).to.beTrue()
                    expect(hidden).to.equal(12 - (count - 1))
                    expect(anchor - height >= toast.bottom + 8 * scale - 0.001).to.beTrue()
                    local short = { rows[1], rows[2], rows[3] }
                    local plain = hud._PerkCardRoom(anchor, left, right, scale, 10)
                    local _, _, plainHeight = hud._PerkCardSlots(short, plain, side, scale)
                    local shortCount, shortHidden, shortHeight = hud._PerkCardSlots(short, room, side, scale)
                    expect(shortCount).to.equal(3)
                    expect(shortHidden).to.equal(0)
                    expect(shortHeight).to.equal(plainHeight)
                    local all = hud._PerkCardSlots(rows, plain, side, scale)
                    expect(all).to.equal(12)
                    expect(hud._PerkCardRoom(anchor, left, right, scale, 11, toast)).to.equal(plain)
                    expect(hud._PerkCardRoom(anchor, toast.right, toast.right + 1, scale, 10, toast)).to.equal(plain)
                end
            end
        },
        {
            name = "The perk element suppresses empty, non-live, expired and disabled overlays",
            func = function()
                local rows = assert(hud._PerkCardRows)({}, {}, { perks = {}, wildcards = {} })
                local visible = assert(hud._PerkCardVisible)
                expect(#rows).to.equal(0)
                expect(visible("LIVE", true, #rows, 1, 3)).to.beFalse()
                expect(visible("PREMATCH", true, 1, 1, 3)).to.beFalse()
                expect(visible("LIVE", true, 1, 3, 3)).to.beFalse()
                expect(visible("LIVE", false, 1, 1, 3)).to.beFalse()
                expect(visible("LIVE", true, 1, 1, 3)).to.beTrue()
            end
        }
    }
}
