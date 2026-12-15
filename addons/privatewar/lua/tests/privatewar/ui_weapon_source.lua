-- Weapon source labels: shared formatting, keyboard-navigable card models, and adapter lookup caching.
local kit = assert(PW.UI)

---@return fun(class: string): string
local function source()
    return assert(rawget(kit, "WeaponSource") --[[@as fun(class: string): string]])
end

---@param id string
---@param short? string
---@return PW.Adapter
local function adapter(id, short)
    return { ClassName = id, Short = short, IsAvailable = function() return true end,
        Claims = function() return true end, ListWeapons = function() return {} end } --[[@as PW.Adapter]]
end

return {
    groupName = "PW weapon source labels",
    cases = {
        {
            name = "Weapon source uses the installed adapter short label or the stock SWEP label",
            func = function()
                local registry, lib = assert(PW.WeaponAdapters), assert(PW.Adapters)
                ---@type table<string, string>
                local classes = { pw_test_source_arc9 = "arc9", pw_test_source_tfa = "tfa",
                    pw_test_source_mw = "mwbase", weapon_ar2 = "sweps" }
                ---@type table<string, string>
                local short = { arc9 = "ARC9", tfa = "TFA", mwbase = "MW", sweps = "SWEP" }
                stub(lib, "For").with(function(class)
                    local id = classes[class]
                    local def = registry.GetStored(id)
                    if def ~= nil then
                        expect(rawget(def, "Short")).to.equal(short[id])
                        return def
                    end
                    return adapter(id, short[id])
                end)
                local f = source()
                expect(f("pw_test_source_arc9")).to.equal("ARC9 · pw_test_source_arc9")
                expect(f("pw_test_source_tfa")).to.equal("TFA · pw_test_source_tfa")
                expect(f("pw_test_source_mw")).to.equal("MW · pw_test_source_mw")
                expect(f("weapon_ar2")).to.equal("SWEP · weapon_ar2")
            end
        },
        {
            name = "Weapon source uppercases an adapter without Short and caches once per distinct class",
            func = function()
                local calls = 0
                stub(assert(PW.Adapters), "For").with(function(class)
                    calls = calls + 1
                    if class == "pw_test_source_missing" then return nil end
                    return adapter("some_pack")
                end)
                local f = source()
                for _ = 1, 3 do
                    expect(f("pw_test_source_custom")).to.equal("SOME_PACK · pw_test_source_custom")
                    expect(f("pw_test_source_missing")).to.equal("SWEP · pw_test_source_missing")
                end
                expect(calls).to.equal(2)
            end
        },
        {
            name = "Narrow card fitting keeps the base and class tail",
            func = function()
                local fit = assert(kit._FitWeaponSource)
                local result = fit("ARC9 · arc9_something_ak74", 22, string.len)
                expect(string.StartsWith(result, "ARC9 · arc9")).to.beTrue()
                expect(string.EndsWith(result, "ak74")).to.beTrue()
                expect(#result <= 22).to.beTrue()
            end
        },
        {
            name = "A long fallback adapter still leaves a readable class in the available pixels",
            func = function()
                stub(assert(PW.Adapters), "For").with(function()
                    return adapter(string.rep("wide_adapter_", 20))
                end)
                local raw = source()("pw_test_source_fallback_width")
                local function measure(text)
                    local wider = string.gsub(text, "[WM]", "WW")
                    return utf8.len(wider) or math.huge
                end
                local result = assert(kit._FitWeaponSource)(raw, 33, measure)
                expect(string.StartsWith(result, "WIDE")).to.beTrue()
                expect(string.find(result, " · ", 1, true) ~= nil).to.beTrue()
                expect(string.EndsWith(result, "width")).to.beTrue()
                expect(measure(result) <= 33).to.beTrue()
            end
        },
        {
            name = "Middle ellipsis keeps the class prefix and tail within a UTF-8-safe byte limit",
            func = function()
                local ellipsize = assert(kit._Ellipsize)
                expect(ellipsize("weapon_ar2", 27)).to.equal("weapon_ar2")
                expect(ellipsize("arc9_long_middle_of_a_class_name_0123456789", 27))
                    .to.equal("arc9_long_…ame_0123456789")
                for limit = 0, 27 do
                    local result = ellipsize("אבגדהוזחטיכלמנסעפצקרשת", limit)
                    expect(#result <= limit).to.beTrue()
                    expect(utf8.len(result) ~= nil).to.beTrue()
                end
                expect(ellipsize("１２３４５６７８９０", 15)).to.equal("１…８９０")
            end
        }
    }
}
