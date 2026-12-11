return {
    groupName = "PW battle pass view",
    cases = {
        {
            name = "The hub adds PASSES between PROGRESS and STORE only with available pass content",
            func = function()
                local router, passes = assert(PW.UI.Router), assert(PW.Passes)
                local fixture = assert(passes._Compile("fixture", { Name = "Fixture", Description = "Fixture",
                    Price = 0, Tiers = { { id = "first", xp = 100, reward = { xp = 30 } } } },
                    function() return true end))
                local installed = false
                stub(passes, "Definitions").with(function() return installed and { fixture } or {} end)
                local screen = { ClassName = "passes_home", Tab = "passes", Root = true,
                    Build = function() return {} end } --[[@as PW.Screen]]
                local view = router.New({ screen })
                expect(#view.tabs).to.equal(4)
                expect(view.tabById.passes).to.beNil()
                installed = true
                view = router.New({ screen })
                expect(view.tabs[3].id).to.equal("progress")
                expect(view.tabs[4].id).to.equal("passes")
                expect(view.tabs[4].locked).to.beFalse()
                expect(view.tabs[5].id).to.equal("store")
            end
        },
        {
            name = "Tier cards display receipts by stable ID, not their position or threshold",
            func = function()
                local passes = assert(PW.Passes)
                local fixture = assert(passes._Compile("field", { Name = "Field", Description = "Field",
                    Price = 0, Tiers = { { id = "starter", xp = 100, reward = { xp = 30 } },
                        { id = "final", xp = 200, reward = { xp = 100 } } } }, function() return true end))
                local claimed = function(id) return id == "pass:field:starter" end
                local rows = passes._TierRows(fixture, 150, claimed)
                expect(rows[1].claimed).to.beTrue()
                expect(rows[2].claimed).to.beFalse()
                expect(rows[2].into).to.equal(50)
                fixture.tiers[1], fixture.tiers[2] = fixture.tiers[2], fixture.tiers[1]
                rows = passes._TierRows(fixture, 150, claimed)
                expect(rows[1].claimed).to.beFalse()
                expect(rows[2].claimed).to.beTrue()
                expect(rows[1].into).to.equal(150)
            end
        }
    }
}
