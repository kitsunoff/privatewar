-- December Gunsmith: a comparison is between two complete builds, not between unlock scores.
local function ui() return assert(PW.LoadoutUI) end
local function noAddon() return rawget(PW, "MwBase") == nil end

return {
    groupName = "PW Gunsmith: attachment effects",
    cases = {
        {
            name = "Compare the current build to a replacement; mixed signs, no ids or mutation",
            func = function()
                local draft = { a = "old", b = "keep" }
                local calls = 0
                local text = ui().AttachmentEffect(draft, "a", "mw_raw_id", function(build)
                    calls = calls + 1
                    expect(build.b).to.equal("keep")
                    build.b = false
                    if build.a == "old" then return { recoil = 50, adsTime = 0.25 } end
                    expect(build.a).to.equal("mw_raw_id")
                    return { recoil = 44, adsTime = 0.27 }
                end)
                expect(calls).to.equal(2)
                expect(text).to.equal("−12% recoil · +8% ADS time")
                expect(draft.a).to.equal("old")
                expect(draft.b).to.equal("keep")
            end
        },
        {
            name = "Default removes the existing choice, zero baseline and small changes give only a direction",
            func = function()
                local text = ui().AttachmentEffect({ a = "old" }, "a", "", function(build)
                    if build.a then return { rangeNear = 0, spread = 1 } end
                    expect(build.a).to.beNil()
                    return { rangeNear = 10, spread = 0.9999 }
                end)
                expect(text).to.equal("− spread · + falloff start")
            end
        },
        {
            name = "No fallback to base stats for absent, malformed, unchanged or partially unknown values",
            func = function()
                local compare = ui().AttachmentEffect
                expect(compare({}, "a", "part", function() return nil end)).to.beNil()
                expect(compare({}, "a", "part", function(build)
                    if build.a then return nil end
                    return { rpm = 700 }
                end)).to.beNil()
                expect(compare({}, "a", "part", function(build)
                    if build.a then return { rpm = 700, spread = math.huge, magazine = 40 } end
                    return { rpm = 700, spread = 5, damageNear = 50 }
                end)).to.beNil()
                expect(compare({ a = "part" }, "a", "part", function() error("already installed") end)).to.beNil()
            end
        },
        {
            name = "Fit complete effects on one line, never truncate a stat or percent",
            func = function()
                local text = ui().AttachmentEffect({}, "a", "part", function(build)
                    if build.a then return { recoil = 2, adsTime = 0.1, magazine = 30 } end
                    return { recoil = 1, adsTime = 0.2, magazine = 15 }
                end, function(line) return #line <= 14 end)
                expect(text).to.equal("+100% recoil")
            end
        },
        {
            name = "MW preview composes stock and chosen modifiers without changing the gun or the registry",
            skip = noAddon,
            func = function()
                local base = { Primary = { ClipSize = 30 } }
                local slots = { { "stock", "extended" }, { "standard", "double" } }
                ---@type table<string, MwAttachment>
                local atts = {
                    stock = { Stats = function(_, t)
                        t.Primary.ClipSize = assert(tonumber(t.Primary.ClipSize)) + 5
                    end },
                    extended = { Stats = function(self, t) self.Index = 8 t.Primary.ClipSize = 50 end },
                    standard = {},
                    double = { Stats = function(_, t)
                        t.Primary.ClipSize = assert(tonumber(t.Primary.ClipSize)) * 2
                    end }
                }
                local preview = PW.MwBase._PreviewStats
                local old = assert(preview(base, slots, atts, { ["2"] = "double" }))
                local new = assert(preview(base, slots, atts, { ["1"] = "extended", ["2"] = "double" }))
                local cleared = assert(preview(base, slots, atts, { ["1"] = false, ["2"] = "double" }))
                expect(old.magazine).to.equal(70)
                expect(new.magazine).to.equal(100)
                expect(cleared.magazine).to.equal(old.magazine)
                expect(base.Primary.ClipSize).to.equal(30)
                expect(atts.extended.Index).to.beNil()
            end
        },
        {
            name = "MW hides the effect if slot 1 cannot install before slot 2 replaces its blocker",
            skip = noAddon,
            func = function()
                local base = { Primary = { ClipSize = 30 } }
                local slots = { { "stock", "a" }, { "default", "b" } }
                ---@type table<string, MwAttachment>
                local atts = {
                    stock = {}, default = { Category = "slot2" }, b = {},
                    a = { Category = "slot1", Stats = function(_, t) t.Primary.ClipSize = 45 end }
                }
                local draft = { ["2"] = "b" }
                local function preview(build) return PW.MwBase._PreviewStats(base, slots, atts, build) end
                local function effect() return ui().AttachmentEffect(draft, "1", "a", preview) end

                -- The same A+B build is only safe to preview when the intermediate pair is also compatible.
                expect(effect()).to.equal("+50% magazine")
                atts.default.ExcludedAttachments = { "a" }
                expect(effect()).to.beNil()
                atts.default.ExcludedAttachments = nil
                atts.a.ExcludedByAttachments = { "default" }
                expect(effect()).to.beNil()
                atts.a.ExcludedByAttachments = nil
                atts.default.ExcludedCategories = { "slot1" }
                expect(effect()).to.beNil()
                atts.default.ExcludedCategories = nil
                atts.a.ExcludedByCategories = { "slot2" }
                expect(effect()).to.beNil()
                atts.a.ExcludedByCategories = nil
                expect(effect()).to.equal("+50% magazine")
                expect(draft).to.deepEqual({ ["2"] = "b" })
            end
        },
        {
            name = "MW previews a later pick unlocked by an earlier replacement",
            skip = noAddon,
            func = function()
                local base = { Primary = { ClipSize = 30 } }
                local slots = { [10] = { "default", "b" }, [2] = { "stock", "a" } }
                ---@type table<string, MwAttachment>
                local atts = {
                    stock = { ExcludedAttachments = { "b" } }, default = {}, a = {},
                    b = { Stats = function(_, t) t.Primary.ClipSize = 45 end }
                }
                local stats = assert(PW.MwBase._PreviewStats(base, slots, atts, { ["2"] = "a", ["10"] = "b" }))
                expect(stats.magazine).to.equal(45)
            end
        },
        {
            name = "MW checks the entire intermediate build, including stock after an earlier pick",
            skip = noAddon,
            func = function()
                local slots = { { "stock", "a" }, { "default", "b" } }
                local atts = { stock = {}, default = {}, a = { ExcludedAttachments = { "default" } }, b = {} }
                local preview = PW.MwBase._PreviewStats
                expect(preview({}, slots, atts, { ["1"] = "a", ["2"] = "b" })).to.beNil()
            end
        },
        {
            name = "MW refuses unknown, conflicting or broken builds instead of previewing part of a build",
            skip = noAddon,
            func = function()
                local slots = { { "default", "part" }, { "plain", "blocking" } }
                local atts = {
                    default = {}, plain = {}, part = {}, blocking = { ExcludedAttachments = { "part" } }
                }
                local preview = PW.MwBase._PreviewStats
                expect(preview({}, slots, atts, { ["1"] = "plain" })).to.beNil()
                expect(preview({}, slots, atts, { ["1"] = "part", ["2"] = "blocking" })).to.beNil()
                atts.part.Stats = function() error("requires a live weapon") end
                expect(preview({}, slots, atts, { ["1"] = "part" })).to.beNil()
                expect(preview({}, slots, {}, {})).to.beNil()
            end
        }
    }
}
