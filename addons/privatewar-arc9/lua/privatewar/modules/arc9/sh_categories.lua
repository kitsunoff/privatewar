-- PW categories of ARC9 weapons. Pure rules over plain facts of a SWEP; the adapter's ListWeapons passes them.
--
-- ARC9 guesses a weapon type from the pack's SWEP.Class (ARC9.GuessWeaponTypeByClass). Its table misses common
-- phrase keys (csgo_class_weapon_ar, csgo_class_weapon_pistol) and folds machine guns and bolt-action rifles into
-- its rifle type, so the installed CS:GO and FA:S packs leave their rifles and pistols at type 0 ("misc"): no PW
-- category, no autounlock level, absent from the loadout slots.
--
-- Decisions of the lane agent:
--   1. Texts first: SubCategory, then Class, each as written (English packs) and as its ARC9 phrase key (localized
--      packs: ARC9.PhraseTable maps a localized text back to a key such as csgo_class_weapon_lmg). A SubCategory
--      such as FA:S "Sniper Rifles" or "Machine Guns" names the role better than its Class ("Assault Rifle"); a
--      SubCategory that names only a menu slot (csgo_category_slot_4) matches no rule and leaves the Class to decide.
--   2. Rules in order, the first needle found wins: machine pistol (pistol, as TFA), submachine gun, shotgun,
--      sniper/marksman/bolt-action, machine gun (lmg), launcher and ARC9's "special" class, pistol, rifle (ar).
--   3. Without a matching text the ARC9 type decides (Categories); without one, several pellets make a shotgun and a
--      pistol hold type a pistol. Melee weapons and throwables keep no category (their slot filters use the kind).
local lib = PW.Arc9 --[[@as PW.Arc9Lib]]

lib.CategoryRules = {
    { category = "pistol", needles = { "machine pistol" } },
    { category = "smg", needles = { "submachine", "smg", "pdw", "personal defense" } },
    { category = "shotgun", needles = { "shotgun" } },
    { category = "sniper", needles = { "sniper", "marksman", "bolt", "antimateriel", "anti-materiel", "dmr" } },
    { category = "lmg", needles = { "lmg", "machine gun", "squad assault", "squad automatic" } },
    { category = "special", needles = { "launcher", "special" } },
    { category = "pistol", needles = { "pistol", "revolver" } },
    -- "_ar " is a phrase key ending in _ar (csgo_class_weapon_ar): every text is matched with a trailing space.
    { category = "ar", needles = { "assault", "rifle", "carbine", "battle", "_ar " } }
}

local pistolHolds = { pistol = true, revolver = true, duel = true }
local minShotgunPellets = 4

---@param text string
---@return string?
local function ruleFor(text)
    local lower = string.lower(text) .. " "
    for _, rule in ipairs(lib.CategoryRules) do
        for _, needle in ipairs(rule.needles) do
            if string.find(lower, needle, 1, true) then return rule.category end
        end
    end
    return nil
end

---The texts of a fact as written and as its phrase key; a leading sort digit (GS:R "4...") is dropped.
---@param out string[]
---@param text string?
---@param keys table<string, string>
local function addTexts(out, text, keys)
    if not isstring(text) or text == "" then return end
    local bare = string.gsub(text --[[@as string]], "^%d+", "")
    out[#out + 1] = bare
    local key = keys[text] or keys[bare]
    if key ~= nil then out[#out + 1] = key end
end

function lib.CategoryOf(facts)
    if facts.kind == "melee" or facts.kind == "throwable" then return nil end
    ---@type string[]
    local texts = {}
    local keys = facts.keys or {}
    addTexts(texts, facts.sub, keys)
    addTexts(texts, facts.class, keys)
    for _, text in ipairs(texts) do
        local found = ruleFor(text)
        if found ~= nil then return found end
    end
    local byType = lib.Categories[facts.weptype or 0]
    if byType ~= nil then return byType end
    if (facts.num or 1) >= minShotgunPellets then return "shotgun" end
    if pistolHolds[facts.holdType or ""] then return "pistol" end
    return nil
end

---@param key any
---@return boolean
local function namesCategory(key)
    return isstring(key) and (string.find(key, "class_", 1, true) ~= nil
        or string.find(key, "category_", 1, true) ~= nil)
end

---@param out table<string, string>
---@param phrases table<any, any>
local function addPhrases(out, phrases)
    for key, text in pairs(phrases) do
        if namesCategory(key) and isstring(text) and (out[text] == nil or key < out[text]) then out[text] = key end
    end
end

function lib.PhraseKeys(phraseTable)
    ---@type table<string, string>
    local out = {}
    for _, phrases in pairs(phraseTable or {}) do
        if istable(phrases) then addPhrases(out, phrases) end
    end
    return out
end
