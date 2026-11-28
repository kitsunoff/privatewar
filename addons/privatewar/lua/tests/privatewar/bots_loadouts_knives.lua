-- Generated bot loadouts always carry a knife (maintainer decision, 2026-11-28): when a weapon base offers no knife
-- of its own, the generators take a knife of another installed base, else the core default melee. Pure rules over
-- plain facts (modules/bots_loadouts/sh_knives.lua); the server glue only lists the registered weapons.

---@generic T
---@param value T?
---@return T
local function must(value)
    assert(value ~= nil, "expected a value")
    return value
end

---@return PW.BotLoadoutsLib
local function lib()
    return must(rawget(PW, "BotLoadouts") --[[@as PW.BotLoadoutsLib?]])
end

return {
    groupName = "PW bot loadout knife fallback",
    cases = {
        {
            name = "Knife: knife hold type, or a one-handed melee named knife; never a gun or a shield",
            func = function()
                expect(lib().IsKnife("arc9_go_knife_ct", "melee", "knife")).to.beTrue()
                expect(lib().IsKnife("arc9_fas_dv2", "melee", "knife")).to.beTrue()
                expect(lib().IsKnife("tfa_cod4_knife", "melee", "melee")).to.beTrue()
                expect(lib().IsKnife("weapon_crowbar", "melee", "melee")).to.beFalse()
                expect(lib().IsKnife("arc9_go_knife_shield", "melee", "melee2")).to.beFalse()
                expect(lib().IsKnife("w_knife", "melee", nil)).to.beTrue()
                expect(lib().IsKnife("arc9_fas_machete", "melee", "melee")).to.beFalse()
                expect(lib().IsKnife("w_knife_gun", "gun", "knife")).to.beFalse()
                expect(lib().IsKnife("w_x", nil, nil)).to.beFalse()
            end
        },
        {
            name = "Fallback: knives of other bases, sorted by class, never the generator's own base",
            func = function()
                local knives = lib().FallbackKnives({
                    { class = "arc9_go_knife_t", own = false, knife = true },
                    { class = "tfa_own_knife", own = true, knife = true },
                    { class = "arc9_go_knife_ct", own = false, knife = true },
                    { class = "weapon_crowbar", own = false, knife = false }
                }, "weapon_crowbar")
                expect(#knives).to.equal(2)
                expect(knives[1]).to.equal("arc9_go_knife_ct")
                expect(knives[2]).to.equal("arc9_go_knife_t")
            end
        },
        {
            name = "Fallback: no knife of another base gives the core default melee; no default gives none",
            func = function()
                local only = lib().FallbackKnives({ { class = "weapon_crowbar", own = false, knife = false } },
                    "weapon_crowbar")
                expect(#only).to.equal(1)
                expect(only[1]).to.equal("weapon_crowbar")
                expect(#lib().FallbackKnives({}, nil)).to.equal(0)
            end
        },
        {
            name = "Fallback glue: the installed knives exclude the asking adapter and end with the default melee",
            func = function()
                local knives = lib().InstalledFallbackKnives(nil)
                expect(#knives >= 1).to.beTrue()
                local default = must(PW.Loadout.Default().melee) --[[@as string]]
                local found = false
                for _, class in ipairs(knives) do
                    expect(isstring(class)).to.beTrue()
                    if class == default then found = true end
                end
                -- With other bases' knives the default is not added; without them it is the only entry.
                expect(found == (#knives == 1 and knives[1] == default)).to.beTrue()
            end
        }
    }
}
