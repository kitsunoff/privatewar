return {
    groupName = "PW Hardcore playlist",
    cases = {
        {
            name = "Hardcore is permanent TDM with shared rules, ordinary guns and no FAS or settings dependency",
            func = function()
                local playlists = assert(PW.Playlist)
                local def = assert(assert(PW.Playlists).GetStored("hardcore"))
                local data = assert(playlists.Resolve(def, {}))
                expect(def._ReducedRules).to.beTrue()
                expect(data.Name).to.equal("Hardcore")
                expect(data.Modes).to.deepEqual({ tdm = 1 })
                expect(data.Settings).to.deepEqual({})
                expect(data.Weapons == nil and data.Classes == nil).to.beTrue()
                local ready = true
                stub(assert(PW.RulesOverrides), "_Ready").with(function() return ready end)
                for _, now in ipairs({ 1, 86400, 1700000000 }) do
                    expect(playlists._Evaluate(def, now)).to.deepEqual({ valid = true, active = true })
                end
                ready = false
                expect(playlists._Evaluate(def, 1).active).to.beFalse()
            end
        }
    }
}
