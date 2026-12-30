-- Test placement policy at runtime definition construction; no model mounts or player slots are needed.
---@param world string
---@param hold string
---@return PW.PotatoProfile
local function profile(world, hold)
    return {
        source = "pw_test_grip", name = "Grip fixture", world = world, sound = "Test.Source", hold = hold,
        ammo = "AR2", rpm = 723, automatic = true, magazine = 29, pellets = 2,
        near = 34, far = 17, start = 100, finish = 1100, spread = 0.03, reload = 2
    }
end

---@param n any
---@return boolean
local function finite(n)
    return isnumber(n) and n > -math.huge and n < math.huge
end

return {
    groupName = "PW16 Potato Guns: hand placement",
    cases = {
        {
            name = "Every shipped CS:S substitute receives a finite hand pose without changing its source profile",
            func = function()
                local models = {
                    { "w_rif_ak47", "ar2" }, { "w_rif_m4a1", "ar2" }, { "w_smg_mp5", "smg" },
                    { "w_pist_deagle", "pistol" }, { "w_snip_awp", "ar2" }, { "w_shot_m3super90", "shotgun" }
                }
                for _, pair in ipairs(models) do
                    local model = "models/weapons/" .. pair[1] .. ".mdl"
                    local row = profile(model, pair[2])
                    local original = table.Copy(row) --[[@as table<string, any>]]
                    local definition = assert(PW.Potato._Definition(row))
                    local runtime = definition.PWPotato
                    local pose = assert(runtime.pose, "missing hand pose for " .. model)
                    for _, key in ipairs({ "right", "up", "pitch", "roll" }) do
                        assert(finite(pose[key]), "non-finite " .. key .. " for " .. model)
                    end
                    assert(pose.forward == nil or finite(pose.forward), "non-finite forward for " .. model)
                    expect(row.pose).to.beNil()
                    expect(table.Count(row)).to.equal(table.Count(original))
                    for field, value in pairs(original) do
                        expect((row --[[@as table<string, any>]])[field]).to.equal(value)
                    end
                    expect(definition.WorldModel).to.equal(model)
                    expect(definition.HoldType).to.equal(pair[2])
                    expect(definition.Primary.ClipSize).to.equal(row.magazine)
                    expect(definition.Primary.RPM).to.equal(row.rpm)
                    expect(definition.Primary.NumShots).to.equal(row.pellets)
                    expect(definition.Primary.Damage).to.equal(row.near)
                    expect(runtime.source).to.equal(row.source)
                    expect(runtime.sound).to.equal(row.sound)
                end
            end
        },
        {
            name = "Explicit IW3 poses are preserved and outrank stock model defaults",
            func = function()
                local row = profile("models/weapons/w_iw3_ak47.mdl", "ar2")
                row.pose = { right = 1, up = 0.5, pitch = -9, roll = 180 }
                for _, model in ipairs({ row.world, "models/weapons/w_rif_ak47.mdl" }) do
                    row.world = model
                    local definition = assert(PW.Potato._Definition(row))
                    local explicit = assert(row.pose)
                    local pose = assert(definition.PWPotato.pose)
                    expect(pose.right).to.equal(explicit.right)
                    expect(pose.up).to.equal(explicit.up)
                    expect(pose.pitch).to.equal(explicit.pitch)
                    expect(pose.roll).to.equal(explicit.roll)
                    expect(pose.forward).to.beNil()
                end
            end
        },
        {
            name = "Other unposed models keep plain drawing even with a matching rifle hold",
            func = function()
                local row = profile("models/weapons/w_pw_test_unknown.mdl", "ar2")
                local definition = assert(PW.Potato._Definition(row))
                expect(definition.PWPotato.pose).to.beNil()
            end
        }
    }
}
