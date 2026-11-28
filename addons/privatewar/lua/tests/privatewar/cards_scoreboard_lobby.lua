-- Calling cards in the scoreboard and the lobby (06-progression.md d.6, approved 2026-11-28).
-- The shown card is the authoritative pw_card snapshot; clients only re-validate it against the registry.
---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "calling card scoreboard dependency is missing")
    return value
end

---@return PW.CallingCardsLib
local function cards()
    return must(rawget(PW, "CallingCards")) --[[@as PW.CallingCardsLib]]
end

---@return PW.UILib
local function ui()
    return must(PW.UI)
end

---@param actual number
---@param expected number
---@return boolean
local function near(actual, expected)
    return math.abs(actual - expected) < 0.0001
end

local enabledCard = { IsValid = function() return true end }
local disabledCard = { IsValid = function() return false end }

---@param id string
---@return PW.CallingCard?
local function fakeFind(id)
    if id == "level_20" then return enabledCard --[[@as PW.CallingCard]] end
    if id == "disabled" then return disabledCard --[[@as PW.CallingCard]] end
    return nil
end

---@param name string
---@param bot boolean
---@param initial? string
---@return Player, { value: string, writes: integer }
local function actor(name, bot, initial)
    local nw = { value = initial or "", writes = 0 }
    local entity = {
        IsValid = function() return true end,
        Nick = function() return name end,
        IsBot = function() return bot end,
        GetNW2String = function(_, key, fallback)
            assert(key == "pw_card", "unexpected card key")
            if nw.value == "" then return fallback end
            return nw.value
        end,
        SetNW2String = function(_, key, value)
            assert(key == "pw_card", "unexpected card key")
            nw.value, nw.writes = value, nw.writes + 1
        end
    }
    return entity --[[@as Player]], nw
end

---@return PW.CallingCardsStore, { locked: boolean, phase: string }
local function serverFixture()
    local facts = { locked = false, phase = "LOBBY" }
    local known = { IsValid = function() return true end }
    local store = must(cards()._NewStore)({
        find = function(id) return (id == "level_20" or id == "default") and known --[[@as PW.CallingCard]] or nil end,
        enabledIds = function() return { "default", "level_20" } end,
        unlocked = function(_, id) return id == "default" or not facts.locked end,
        phase = function() return facts.phase end,
        isPlayer = function(entity)
            return istable(entity) and isfunction(rawget(entity --[[@as table]], "IsBot"))
        end,
        isEnemy = function() return true end,
        rng = function() return 0 end,
        send = function() end
    })
    return store, facts
end

---@class PW.CardThumbTestOperation
---@field op string
---@field rarity? string
---@field x? number
---@field y? number
---@field w? number
---@field h? number

---@return PW.CardPainter, PW.CardThumbTestOperation[]
local function paintLog()
    ---@type PW.CardThumbTestOperation[]
    local log = {}
    return {
        plate = function(rarity, x, y, w, h)
            log[#log + 1] = { op = "plate", rarity = rarity, x = x, y = y, w = w, h = h }
        end,
        art = function(_, x, y, w, h) log[#log + 1] = { op = "art", x = x, y = y, w = w, h = h } end,
        gradient = function() log[#log + 1] = { op = "gradient" } end,
        text = function() log[#log + 1] = { op = "text" } end
    }, log
end

---@param scale number
---@return fun(value: number): number
local function pxAt(scale)
    return function(value) return value * scale end
end

---@param id integer
---@param bot boolean
---@return PW.UIBoardRow
local function boardRow(id, bot)
    return { id = id, name = "Player " .. id, team = 1, kills = 3, deaths = 1, score = 30, bot = bot, me = id == 1 }
end

return {
    groupName = "PW calling cards in scoreboard and lobby",
    cases = {
        {
            name = "ShownCard: a published, registered and enabled card is shown",
            func = function()
                expect(must(cards()._ShownCard)("level_20", fakeFind)).to.equal("level_20")
            end
        },
        {
            name = "ShownCard: empty, unknown or disabled cards show none",
            func = function()
                local shown = must(cards()._ShownCard)
                for _, id in ipairs({ "", "unknown", "disabled" }) do
                    expect(shown(id, fakeFind)).to.beNil()
                end
            end
        },
        {
            name = "ShownCard: malformed or over-long published ids show none",
            func = function()
                local shown = must(cards()._ShownCard)
                local finds = 0
                local counting = function(id)
                    finds = finds + 1
                    return fakeFind(id)
                end
                for _, value in ipairs({ false, 7, {}, "LEVEL_20", "level 20", "level_20\000", string.rep("a", 33) }) do
                    expect(shown(value, counting)).to.beNil()
                end
                expect(shown(nil, counting)).to.beNil()
                expect(finds).to.equal(0)
            end
        },
        {
            name = "PlayerCard reads the authoritative pw_card snapshot; bots without a card show none",
            func = function()
                local read = must(cards().PlayerCard)
                local human = actor("Human", false, "default")
                local cardless = actor("Bot", true)
                local unknown = actor("Other", false, "unregistered_test_card")
                expect(read(human)).to.equal("default")
                expect(read(cardless)).to.beNil()
                expect(read(unknown)).to.beNil()
                expect(read(NULL --[[@as Player]])).to.beNil()
            end
        },
        {
            name = "Late join: the card is published before the first spawn, in the lobby",
            func = function()
                local lib = cards()
                local store = serverFixture()
                local human, nw = actor("Human", false)
                expect(must(lib._OnChoice)(store, human, "level_20")).to.beTrue()
                expect(nw.value).to.equal("level_20")
                expect(nw.writes).to.equal(1)
                expect(lib.CardKey).to.equal("pw_card")
            end
        },
        {
            name = "Unlock changes re-check the published card; a locked card is never left equipped",
            func = function()
                local lib = cards()
                local store, facts = serverFixture()
                local human, nw = actor("Human", false)
                local recheck = must(lib._OnUnlocksChanged)
                facts.locked = true
                must(lib._OnChoice)(store, human, "level_20")
                expect(nw.value).to.equal("default")
                facts.locked = false
                recheck(store, human)
                expect(nw.value).to.equal("level_20")
                facts.locked = true
                recheck(store, human)
                expect(nw.value).to.equal("default")
                recheck(store, {} --[[@as Player]])
                expect(nw.writes).to.equal(3)
            end
        },
        {
            name = "Calling cards subscribe to unlock grants, revokes and phase changes",
            func = function()
                local module = must(PW.Modules.Get("calling_cards"))
                local methods = module --[[@as table<string, any>]]
                expect(isfunction(methods.PW_UnlockGranted)).to.beTrue()
                expect(isfunction(methods.PW_UnlockRevoked)).to.beTrue()
                expect(isfunction(methods.PW_PhaseChanged)).to.beTrue()
            end
        },
        {
            name = "Scoreboard rows carry the attached card through sections and board lines",
            func = function()
                local sb, board = must(ui().Scoreboard), must(ui().Board)
                local rows = { boardRow(1, false), boardRow(2, true), boardRow(3, false) }
                must(sb.AttachCards)(rows, { [1] = "level_20", [3] = "default" })
                local sections = sb.Sections(rows, { teams = 0, ownTeam = 1 })
                ---@type table<string, string|false>
                local byName = {}
                for _, line in ipairs(board.Lines(sections)) do
                    if line.header then
                        expect(line.card).to.beNil()
                    else
                        byName[line.title] = line.card or false
                    end
                end
                expect(byName["Player 1"]).to.equal("level_20")
                expect(byName["Player 2"]).to.equal(false)
                expect(byName["Player 3"]).to.equal("default")
            end
        },
        {
            name = "AttachCards drops ids that are not wire-safe and leaves cardless bots empty",
            func = function()
                local rows = { boardRow(1, false), boardRow(2, true) }
                must(must(ui().Scoreboard).AttachCards)(rows, { [1] = "BAD ID", [2] = string.rep("c", 33) })
                expect(rows[1].card).to.beNil()
                expect(rows[2].card).to.beNil()
            end
        },
        {
            name = "ThumbRect: 4:1, vertically centred inside the row at Deck and 1080p scales",
            func = function()
                local thumb = must(cards()._ThumbRect)
                for _, scale in ipairs({ math.min(1280 / 1920, 800 / 1080), 1 }) do
                    local rowTop, rowH, right = 100 * scale, 40 * scale, 900 * scale
                    local x, y, w, h = thumb(right, rowTop, rowH, 6 * scale)
                    expect(near(w, 4 * h)).to.beTrue()
                    expect(near(x + w, right)).to.beTrue()
                    expect(near(y - rowTop, rowTop + rowH - (y + h))).to.beTrue()
                    expect(y >= rowTop and y + h <= rowTop + rowH).to.beTrue()
                end
            end
        },
        {
            name = "PaintThumb: art fills, icons centred, missing uses a rarity plate, never text or gradient",
            func = function()
                local thumb = must(cards()._PaintThumb)
                local rect = { x = 10, y = 20, w = 112, h = 28 }
                local sink, log = paintLog()
                thumb({ style = "art", title = "Veteran", rarity = "rare" }, sink, rect)
                expect(#log).to.equal(1)
                expect(log[1].op).to.equal("art")
                expect(log[1].w).to.equal(112)
                local iconSink, iconLog = paintLog()
                thumb({ style = "icon", title = "Bomb", rarity = "epic", width = 16, height = 16 }, iconSink, rect)
                expect(#iconLog).to.equal(2)
                expect(iconLog[1].op).to.equal("plate")
                expect(iconLog[2].x).to.equal(58)
                expect(iconLog[2].y).to.equal(26)
                expect(iconLog[2].w).to.equal(16)
                local missingSink, missingLog = paintLog()
                thumb({ style = "missing", title = "Elite", rarity = "epic" }, missingSink, rect)
                expect(#missingLog).to.equal(1)
                expect(missingLog[1].rarity).to.equal("epic")
            end
        },
        {
            name = "Scoreboard columns keep the card left of the K column and the name before the card",
            func = function()
                local columns = must(must(ui().Board).Columns)
                for _, case in ipairs({ { width = 1067, scale = 1067 / 1600 }, { width = 1600, scale = 1 } }) do
                    local c = columns(case.width, pxAt(case.scale))
                    expect(c.cardW > 0).to.beTrue()
                    expect(near(c.cardW, 4 * c.cardH)).to.beTrue()
                    expect(c.cardX + c.cardW < c.killsX - 40 * case.scale).to.beTrue()
                    expect(c.nameEnd <= c.cardX).to.beTrue()
                    expect(c.nameEnd > c.nameX).to.beTrue()
                    expect(c.cardY >= 0 and c.cardY + c.cardH <= 40 * case.scale).to.beTrue()
                end
                local narrow = columns(500, pxAt(1))
                expect(narrow.cardW).to.equal(0)
                expect(narrow.nameEnd).to.equal(narrow.killsX - 48)
            end
        },
        {
            name = "Lobby party rows keep each human's card while bots stay collapsed",
            func = function()
                local sections = ui().PlayerList({
                    { name = "Host", host = true, card = "level_20" },
                    { name = "Friend", card = "default" },
                    { name = "Bot", bot = true, card = "level_20" }
                }, { phase = "LOBBY" })
                local party = sections[1]
                expect(#party.rows).to.equal(2)
                expect(party.rows[1].card).to.equal("level_20")
                expect(party.rows[2].card).to.equal("default")
                expect(party.bots).to.equal(1)
            end
        },
        {
            name = "Lobby refresh key changes when a human's card changes and ignores bots and order",
            func = function()
                local key = must(ui().PartyCardsKey)
                local base = key({ { name = "A", card = "default" }, { name = "B" }, { name = "Bot", bot = true } })
                expect(key({ { name = "B" }, { name = "A", card = "default" } })).to.equal(base)
                expect(key({ { name = "A", card = "level_20" }, { name = "B" } }) ~= base).to.beTrue()
                expect(key({ { name = "A", card = "default" }, { name = "B", card = "default" } }) ~= base).to.beTrue()
                expect(key({ { name = "A", card = "default" }, { name = "B" },
                    { name = "Bot", bot = true, card = "level_20" } })).to.equal(base)
            end
        },
        {
            name = "Lobby row slots: the card sits left of the HOST badge and the name ends before it",
            func = function()
                local slots = must(ui().PlayerRowSlots)
                for _, scale in ipairs({ math.min(1280 / 1920, 800 / 1080), 1 }) do
                    local w, h = 460 * scale, 44 * scale
                    local hosted = slots(w, h, pxAt(scale), 60 * scale, true)
                    local card = must(hosted.card)
                    expect(near(card.w, 4 * card.h)).to.beTrue()
                    expect(card.x + card.w <= w - 20 * scale - 60 * scale).to.beTrue()
                    expect(hosted.nameX + hosted.nameW <= card.x).to.beTrue()
                    expect(card.y >= 0 and card.y + card.h <= h).to.beTrue()
                    local plain = slots(w, h, pxAt(scale), 0, false)
                    expect(plain.card).to.beNil()
                    expect(plain.nameW > hosted.nameW).to.beTrue()
                end
                expect(slots(200, 44, pxAt(1), 60, true).card).to.beNil()
            end
        }
    }
}
