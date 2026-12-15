-- Weapon source labels are formatted only when cards are built, and reused until adapter availability changes.
local lib = assert(PW.UI)
local ellipsis, separator = "…", " · "
local classBytes = 10 + #ellipsis + 14

---@param text string
---@param index integer
---@return boolean
local function continuation(text, index)
    local byte = string.byte(text, index)
    return byte ~= nil and byte >= 128 and byte < 192
end

function lib._Ellipsize(text, maxBytes)
    if maxBytes <= 0 then return "" end
    if #text <= maxBytes then return text end
    if maxBytes < #ellipsis then return "" end
    local room = maxBytes - #ellipsis
    local head = math.floor(room * 10 / 24)
    while head > 0 and continuation(text, head + 1) do head = head - 1 end
    local tail = #text - (room - head) + 1
    while continuation(text, tail) do tail = tail + 1 end
    return string.sub(text, 1, head) .. ellipsis .. string.sub(text, tail)
end

---@param prefix string
---@param class string
---@param width number
---@param measure fun(text: string): number
---@return string?
local function fitClass(prefix, class, width, measure)
    if measure(prefix .. class) <= width then return prefix .. class end
    if measure(prefix) >= width then return nil end
    ---@type string?, string?
    local head, tail = string.match(class, "^(.-)…(.*)$")
    if head ~= nil and tail ~= nil then class = head .. tail end
    for limit = #class - 1, #ellipsis + 1, -1 do
        local part = lib._Ellipsize(class, limit)
        if part ~= ellipsis and measure(prefix .. part) <= width then return prefix .. part end
    end
    return nil
end

function lib._FitWeaponSource(text, width, measure)
    if width <= 0 then return "" end
    if measure(text) <= width then return text end
    ---@type string?, string?
    local base, class = string.match(text, "^(.-) · (.*)$")
    if base == nil or class == nil then return lib.Board.Fit(text, width, measure) end
    local fitted = fitClass(base .. separator, class, width, measure)
    if fitted ~= nil then return fitted end
    -- Abbreviate a wide adapter only when the full name cannot leave any of the class visible.
    local compact = lib.Board.Fit(base, (width - measure(separator)) / 2, measure)
    if compact == "" or compact == "..." then return "" end
    return fitClass(compact .. separator, class, width, measure) or ""
end

---@type table<string, string>
local cache = {}

---@param adapter? PW.Adapter
---@return string
local function baseOf(adapter)
    if adapter == nil then return "SWEP" end
    local short = adapter.Short
    if type(short) == "string" and short ~= "" and #short <= 8 then return short end
    return string.upper(adapter.ClassName)
end

function lib.WeaponSource(class)
    local label = cache[class]
    if label == nil then
        local adapters = PW.Adapters
        local adapter = adapters ~= nil and adapters.For(class) or nil
        label = baseOf(adapter) .. separator .. lib._Ellipsize(class, classBytes)
        cache[class] = label
    end
    return label
end

local function invalidate()
    cache = {}
end

function MODULE:PW_RegistriesLoaded() invalidate() end
function MODULE:PW_WeaponsLoaded() invalidate() end
function MODULE:PW_PhaseChange() invalidate() end
function MODULE:PW_PhaseChanged() invalidate() end
function MODULE:PW_EntityDisabled() invalidate() end
