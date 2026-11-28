-- ARC9 weapon categories (privatewar-arc9, modules/arc9/sh_categories.lua). ARC9 guesses a weapon type from the
-- pack's localized SWEP.Class and misses many packs (CS:GO GS:R and FA:S rifles and pistols are type 0, "misc"), so
-- the integration derives the PW category itself: the pack's SubCategory and Class texts (English, or a localized
-- text mapped back to its ARC9 phrase key), then ARC9's type, then pellets and pistol hold types. The facts below
-- are the fields the installed packs actually expose (read on the test device, 2026-11-28).

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value")
    return value
end

---@return PW.Arc9Lib
local function lib()
    return must(rawget(PW, "Arc9") --[[@as PW.Arc9Lib?]])
end

---@param facts PW.Arc9CategoryFacts
---@return string?
local function category(facts)
    facts.kind = facts.kind or "gun"
    return lib().CategoryOf(facts)
end

-- Localized phrases of the CS:GO pack as ARC9.PhraseTable maps them back. Placeholders stand in for the real
-- non-English texts: CategoryOf never reads their words, only the keys they map to.
local csgoKeys = {
    ["Loc 01"] = "csgo_category_slot_4",
    ["Loc 02"] = "csgo_class_weapon_ar",
    ["Loc 03"] = "csgo_category_slot_2",
    ["Loc 04"] = "csgo_class_weapon_lmg",
    ["Loc 05"] = "csgo_category_slot_1",
    ["Loc 06"] = "csgo_class_weapon_pistol",
    ["Loc 07"] = "csgo_class_weapon_sniper",
    ["Loc 08"] = "csgo_category_slot_5",
    ["Loc 09"] = "csgo_class_weapon_special",
    ["Loc 10"] = "csgo_category_slot_0",
    ["Loc 11"] = "csgo_class_weapon_shotguns"
}

return {
    groupName = "PW ARC9 weapon categories",
    skip = function()
        if rawget(PW, "Arc9") ~= nil then return false end
        print("[PW] ARC9 category cases SKIPPED: the addon privatewar-arc9 is not mounted")
        return true
    end,
    cases = {
        {
            name = "Categories: FA:S sub-categories decide over the class and ARC9's guessed type",
            func = function()
                expect(category({ weptype = 0, sub = "Sniper Rifles", class = "Assault Rifle" })).to.equal("sniper")
                expect(category({ weptype = 0, sub = "Machine Guns", class = "Assault Rifle" })).to.equal("lmg")
                expect(category({ weptype = 4, sub = "Machine Guns", class = "General-Purpose Machine Gun" }))
                    .to.equal("lmg")
                expect(category({ weptype = 4, sub = "Sniper Rifles", class = "Bolt-Action Rifle" }))
                    .to.equal("sniper")
                expect(category({ weptype = 0, sub = "Rifles", class = "Assault Rifle" })).to.equal("ar")
                expect(category({ weptype = 4, sub = "Rifles", class = "Battle Rifle" })).to.equal("ar")
                expect(category({ weptype = 0, sub = "Pistols", class = "Machine Pistol" })).to.equal("pistol")
                expect(category({ weptype = 0, sub = "Pistols", class = "Pistol" })).to.equal("pistol")
                expect(category({ weptype = 3, sub = "Submachine Guns", class = "Submachine Gun" })).to.equal("smg")
                expect(category({ weptype = 2, sub = "Shotguns", class = "Shotgun" })).to.equal("shotgun")
                expect(category({ kind = "launcher", weptype = 6, sub = "Equipment", class = "Grenade Launcher" }))
                    .to.equal("special")
            end
        },
        {
            name = "Categories: localized CS:GO texts resolve through ARC9 phrase keys; sort digits are ignored",
            func = function()
                expect(category({ weptype = 0, sub = "4Loc 01", class = "Loc 02",
                    keys = csgoKeys })).to.equal("ar")
                expect(category({ weptype = 4, sub = "2Loc 03", class = "Loc 04",
                    keys = csgoKeys })).to.equal("lmg")
                expect(category({ weptype = 0, sub = "1Loc 05", class = "Loc 06", keys = csgoKeys }))
                    .to.equal("pistol")
                expect(category({ weptype = 5, sub = "4Loc 01", class = "Loc 07",
                    keys = csgoKeys })).to.equal("sniper")
                expect(category({ weptype = 2, sub = "0Loc 10", class = "Loc 11", keys = csgoKeys }))
                    .to.equal("shotgun")
                -- The Zeus taser is ARC9's "special" class: a special weapon, as ARC9 type 9.
                expect(category({ weptype = 0, sub = "5Loc 08", class = "Loc 09", keys = csgoKeys }))
                    .to.equal("special")
                -- The same pack on an English server.
                expect(category({ weptype = 0, sub = "4Assault Rifles", class = "Assault Rifle" })).to.equal("ar")
            end
        },
        {
            name = "Categories: without known text ARC9's type decides, then pellets and pistol hold types",
            func = function()
                expect(category({ weptype = 2 })).to.equal("shotgun")
                expect(category({ weptype = 4, class = "Unknown" })).to.equal("ar")
                expect(category({ weptype = 9 })).to.equal("special")
                expect(category({ weptype = 0, num = 8 })).to.equal("shotgun")
                expect(category({ weptype = 0, holdType = "revolver" })).to.equal("pistol")
                expect(category({ weptype = 0, holdType = "duel" })).to.equal("pistol")
                expect(category({ weptype = 0, holdType = "ar2", class = "Loc 09" })).to.beNil()
                expect(category({ kind = "melee", weptype = 7, class = "Bladed Weapon" })).to.beNil()
                expect(category({ kind = "throwable", weptype = 8, class = "Grenade" })).to.beNil()
            end
        },
        {
            name = "PhraseKeys: class and category phrases of every language map back to the smallest key",
            func = function()
                local keys = lib().PhraseKeys({
                    en = { csgo_class_weapon_ar = "Assault Rifle", b_class_x = "Same", a_class_y = "Same",
                        csgo_hint_reload = "Reload", csgo_category_weapon_pistol = "Pistols" },
                    ru = { csgo_class_weapon_ar = "Loc 02", bad = 5 }
                })
                expect(keys["Assault Rifle"]).to.equal("csgo_class_weapon_ar")
                expect(keys["Loc 02"]).to.equal("csgo_class_weapon_ar")
                expect(keys["Pistols"]).to.equal("csgo_category_weapon_pistol")
                expect(keys["Same"]).to.equal("a_class_y")
                expect(keys["Reload"]).to.beNil()
                expect(next(lib().PhraseKeys(nil))).to.beNil()
            end
        },
        {
            name = "Info: an ARC9 type 0 gun gets its category; a pistol takes the secondary slot",
            func = function()
                local rifle = lib()._InfoFrom({ ClassName = "arc9_fas_rk95", PrintName = "RK 95",
                    SubCategory = "Rifles", Class = "Assault Rifle", HoldType = "ar2", Num = 1 }, 0, {})
                expect(rifle.kind).to.equal("gun")
                expect(rifle.category).to.equal("ar")
                expect(rifle.slot).to.equal(1)
                local pistol = lib()._InfoFrom({ ClassName = "arc9_go_glock", SubCategory = "1Loc 05",
                    Class = "Loc 06", HoldType = "revolver" }, 0, csgoKeys)
                expect(pistol.category).to.equal("pistol")
                expect(pistol.slot).to.equal(2)
                local knife = lib()._InfoFrom({ ClassName = "arc9_go_knife_ct", HoldType = "knife" }, 7)
                expect(knife.kind).to.equal("melee")
                expect(knife.category).to.beNil()
                expect(knife.slot).to.equal(3)
            end
        },
        {
            name = "Mounted: every installed ARC9 gun and launcher in the weapons registry has a category",
            func = function()
                if rawget(_G, "ARC9") == nil then
                    print("[PW] ARC9 mounted category case SKIPPED: ARC9 is not installed")
                    return
                end
                local arc9 = must(PW.WeaponAdapters.Get("arc9")) --[[@as PW.Adapter]]
                ---@type string[]
                local missing = {}
                local checked = 0
                for _, entity in ipairs(PW.Weapons.GetList()) do
                    local data = entity --[[@as table<string, any>]]
                    local class = entity.ClassName --[[@as string]]
                    if PW.Adapters.For(class) == arc9 and (data.Kind == "gun" or data.Kind == "launcher") then
                        checked = checked + 1
                        if data.Category == nil then missing[#missing + 1] = class end
                    end
                end
                table.sort(missing)
                print(string.format("[PW] ARC9 categories: %d guns checked, unclassified: %s", checked,
                    #missing > 0 and table.concat(missing, ", ") or "none"))
                expect(#missing).to.equal(0)
            end
        }
    }
}
