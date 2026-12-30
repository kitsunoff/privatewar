-- From the repository root: nix develop --command luajit tests/gates/potato-pose.lua
local probe = "scripts/deck/potato-pose.lua"
local vectorMeta = {}
local function vector(x, y, z) return setmetatable({ x = x, y = y, z = z }, vectorMeta) end
vectorMeta.__add = function(a, b) return vector(a.x + b.x, a.y + b.y, a.z + b.z) end
vectorMeta.__mul = function(a, n) return vector(a.x * n, a.y * n, a.z * n) end
vectorMeta.__index = { Length2D = function(v) return math.sqrt(v.x ^ 2 + v.y ^ 2) end }

local angleMeta = { __index = {
    Forward = function(a) return a.p == -9 and vector(2, 0, 0) or vector(1, 0, 0) end,
    Right = function() return vector(0, -1, 0) end,
    Up = function() return vector(0, 0, 1) end,
    RotateAroundAxis = function(a, axis, degrees)
        -- A sentinel, not an engine rotation implementation: check the axis and order.
        if degrees == -9 then assert(axis.y == -1 and a.r == 0) a.p = degrees
        else assert(degrees == 180 and axis.x == 2) a.r = degrees end
    end
} }
local function angle(p, y, r) return setmetatable({ p = p, y = y, r = r }, angleMeta) end
local function constant(value) return function() return value end end
local function forbidden() error("unexpected access", 2) end

---@return table<string, any>
local function fixture()
    local f = { reads = 0, traces = 0, lines = 0 }
    local camera, handAngle = vector(-20, 0, 60), angle(0, 0, 0)
    local host = { IsListenServerHost = constant(true), GetObserverMode = constant(0), GetObserverTarget = forbidden }
    local gun = {
        GetClass = constant("weapon_pw_potato_iw3_ak47"), GetModel = constant("models/weapons/w_ak.mdl"),
        GetHoldType = constant("ar2"), HoldType = "smg", WorldModel = "models/weapons/w_declared.mdl",
        PWPotato = { source = "iw3_ak47", hold = "ar2", pose = { right = 1, up = 0.5, pitch = -9, roll = 180 } },
        IsWeapon = constant(true), IsDormant = constant(false),
        GetPos = constant(vector(8, 0, 47)), GetAngles = constant(angle(0, 0, 0)),
        GetRenderOrigin = constant(vector(9, 0, 47)), GetRenderAngles = constant(angle(0, 0, 0)),
        LookupAttachment = function(_, name)
            if name == "muzzle" then return 5 end
            assert(name == "muzzle_flash") return 0
        end,
        GetAttachment = function(_, id) assert(id == 5) return { Pos = vector(14, 0, 50), Ang = angle(0, 0, 0) } end
    }
    local bot = {
        IsPlayer = constant(true), IsBot = constant(true), Alive = constant(true),
        IsDormant = constant(false), GetNoDraw = constant(false), EntIndex = constant(2),
        GetModel = constant("models/player/rig.mdl"), GetPos = constant(vector(0, 0, 0)),
        GetAngles = constant(angle(0, 0, 0)), GetSequence = constant(4), GetSequenceActivity = constant(23),
        Crouching = constant(true), OnGround = constant(true), GetVelocity = constant(vector(3, 4, 0)),
        GetActiveWeapon = function() f.reads = f.reads + 1 return gun end,
        LookupBone = function(_, name)
            if name == "ValveBiped.Bip01_R_Hand" then return 0 end
            assert(name == "ValveBiped.Bip01_L_Hand") return 1
        end,
        GetBoneMatrix = function(_, id)
            assert(id == 0 or id == 1)
            return { GetTranslation = constant(vector(8, id, 50)), GetAngles = constant(handAngle) }
        end,
        LookupAttachment = function(_, name)
            if name == "anim_attachment_RH" then return 3 end
            assert(name == "anim_attachment_LH") return 0
        end,
        GetAttachment = function(_, id) assert(id == 3) return { Pos = vector(8, 0, 51), Ang = handAngle } end
    }
    gun.GetOwner = constant(bot)
    f.trace = { Hit = true, Entity = bot, Fraction = 0.125 }
    f.bot, f.gun, f.host, f.handAngle = bot, gun, host, handAngle
    f.env = setmetatable({
        CLIENT = true, LocalPlayer = constant(host), IsValid = function(v) return v ~= nil and v ~= false end,
        player = { GetHumans = constant({ host }), GetBots = forbidden },
        GetConVar = function(name) assert(name == "p2p_enabled") return { GetBool = constant(false) } end,
        engine = { ActiveGamemode = constant("privatewar") }, PW = { Phase = { GetPhase = constant("LIVE") } },
        game = { GetMap = constant("gm_test") }, CurTime = constant(30),
        MainEyePos = constant(camera), MainEyeAngles = constant(angle(0, 0, 0)), GetViewEntity = constant(host),
        OBS_MODE_NONE = 0, OBS_MODE_CHASE = 5, MASK_SHOT = 0x40, MASK_VISIBLE = 0x80, bit = require("bit"),
        Angle = angle, isvector = function(v) return getmetatable(v) == vectorMeta end,
        isangle = function(v) return getmetatable(v) == angleMeta end,
        WorldToLocal = function(pos, ang, origin, frame)
            assert(frame.p == 0, "fixture only supplies zero-pitch reference frames")
            return vector(pos.x - origin.x, pos.y - origin.y, pos.z - origin.z), angle(ang.p, ang.y, ang.r)
        end,
        util = {
            TraceLine = function(data)
                f.traces = f.traces + 1
                assert(f.traces == 1 and data.start == camera and data.endpos.x == 1004)
                assert(data.filter == host and data.mask == 0xc0)
                return f.trace
            end,
            TableToJSON = function(row) assert(f.row == nil) f.row = row return "json" end
        },
        print = function(text) assert(text == "json") f.lines = f.lines + 1 end
    }, { __index = _G, __newindex = forbidden })
    return f
end

---@param f table<string, any>
---@return table<string, any>
local function run(f)
    setfenv(assert(loadfile(probe)), f.env)()
    assert(f.lines == 1)
    return assert(f.row)
end

---@param change fun(f: table<string, any>)
local function rejected(change, status, traces, reads)
    local f = fixture()
    change(f)
    local row = run(f)
    assert(row.status == status and row.sample == nil)
    assert(f.traces == traces and f.reads == (reads or 0))
end

local cases = {
    { "wrong realm never accesses the scene", function()
        local f = fixture()
        f.env.CLIENT, f.env.LocalPlayer = false, forbidden
        assert(run(f).status == "client_only" and f.traces == 0)
    end },
    { "only the local host can sample", function()
        rejected(function(f) f.host.IsListenServerHost = constant(false) end, "isolated_host_only", 0)
        rejected(function(f) f.env.player.GetHumans = constant({ f.host, {} }) end, "isolated_host_only", 0)
    end },
    { "P2P enabled or unknown fails closed", function()
        rejected(function(f) f.env.GetConVar = constant({ GetBool = constant(true) }) end, "p2p_not_disabled", 0)
        rejected(function(f) f.env.GetConVar = constant(nil) end, "p2p_not_disabled", 0)
    end },
    { "only live Private War scenes", function()
        rejected(function(f) f.env.PW.Phase.GetPhase = constant("LOBBY") end, "not_live_privatewar", 0)
    end },
    { "restricted observer or custom view cannot sample", function()
        rejected(function(f) f.host.GetObserverMode = constant(4) end, "unsupported_view", 0)
        rejected(function(f) f.env.GetViewEntity = constant({}) end, "unsupported_view", 0)
        rejected(function(f) f.env.GetViewEntity = constant(nil) end, "unsupported_view", 0)
        rejected(function(f) f.host.GetObserverMode, f.host.GetObserverTarget = constant(5), constant({}) end,
            "no_visible_bot", 1)
    end },
    { "world, solid start, unknown trace, human and invisible bot reveal no data", function()
        rejected(function(f) f.trace.HitWorld = true end, "no_visible_bot", 1)
        rejected(function(f) f.trace.StartSolid = true end, "no_visible_bot", 1)
        rejected(function(f) f.trace = nil end, "no_visible_bot", 1)
        rejected(function(f) f.bot.IsBot = constant(false) end, "no_visible_bot", 1)
        rejected(function(f) f.bot.GetNoDraw = constant(true) end, "no_visible_bot", 1)
        rejected(function(f) f.bot.IsDormant = constant(true) end, "no_visible_bot", 1)
    end },
    { "detached weapon is not sampled", function()
        rejected(function(f) f.gun.GetOwner = constant({}) end, "no_owned_weapon", 1, 1)
    end },
    { "posed Potato exposes both hands, relative model and muzzle, and a separate calculation", function()
        local f = fixture()
        local row = run(f)
        local s = row.sample
        assert(row.status == "ok" and row.viewer.mode == "external" and s.activeClass == "weapon_pw_potato_iw3_ak47")
        assert(s.sourceClass == "iw3_ak47" and s.weaponKind == "potato" and s.profileHold == "ar2")
        assert(s.owner.id == 2 and s.owner.model == "models/player/rig.mdl")
        assert(s.hold == "ar2" and s.declaredHold == "smg")
        assert(s.owner.crouching and s.owner.onGround and s.owner.speed2D == 5 and s.owner.activity == 23)
        assert(s.entityModel == "models/weapons/w_ak.mdl" and s.declaredWorldModel == "models/weapons/w_declared.mdl")
        assert(s.observed.rightBone.id == 0 and s.observed.leftBone.id == 1 and s.observed.rightAttachment.id == 3)
        assert(s.observed.rightAttachment.world.pos.z == 51 and s.observed.leftAttachment == false)
        assert(s.observed.weaponEntityInRightHand.pos.z == -3 and s.observed.muzzleInWeapon.pos.x == 6)
        assert(s.observed.muzzleInRightHand.pos.x == 6 and s.observed.weaponRenderOutsideDraw.pos.x == 9)
        assert(s.predictedDrawPath == "potato_pose" and s.calculatedPotatoRender.pos.z == 50.5)
        assert(s.calculatedPotatoRender.pos.y == -1 and s.calculatedPotatoRender.ang.r == 180)
        assert(f.handAngle.p == 0 and f.handAngle.r == 0 and f.reads == 1)
    end },
    { "missing anchors and malformed pose are not inferred", function()
        local f = fixture()
        f.bot.GetBoneMatrix, f.gun.GetAttachment = constant(nil), constant(nil)
        local s = run(f).sample
        assert(s.observed.rightBone == false and s.observed.muzzle == false and s.observed.muzzleInWeapon == false)
        assert(s.calculatedPotatoRender == false and s.predictedDrawPath == "potato_plain_no_hand")
        f = fixture()
        f.gun.PWPotato.pose.pitch = math.huge
        s = run(f).sample
        assert(s.calculatedPotatoRender == false and s.predictedDrawPath == "potato_pose_invalid")
    end },
    { "forward offset uses the unrotated hand frame", function()
        local f = fixture()
        f.gun.PWPotato.pose.forward = -2
        local s = run(f).sample
        assert(s.calculatedPotatoRender.pos.x == 6 and s.observed.weaponEntity.pos.x == 8)
        f = fixture()
        f.gun.PWPotato.pose.forward = math.huge
        s = run(f).sample
        assert(s.calculatedPotatoRender == false and s.predictedDrawPath == "potato_pose_invalid")
    end },
    { "CS:S muzzle_flash is an observed fallback on the weapon only", function()
        local f = fixture()
        f.gun.LookupAttachment = function(_, name)
            if name == "muzzle" then return 0 end
            assert(name == "muzzle_flash") return 9
        end
        f.gun.GetAttachment = function(_, id)
            assert(id == 9)
            return { Pos = vector(14, 1, 50), Ang = angle(0, 0, 0) }
        end
        local s = run(f).sample
        assert(s.observed.muzzle.name == "muzzle_flash" and s.observed.muzzle.id == 9)
        assert(s.observed.muzzleInWeapon.pos.x == 6 and s.observed.muzzleInWeapon.pos.y == 1)
    end },
    { "native and unposed Potato remain distinct; chase selects only its target", function()
        local f = fixture()
        f.gun.GetClass = constant("iw3_ak47")
        rawset(f.gun, "PWPotato", nil)
        f.host.GetObserverMode, f.host.GetObserverTarget = constant(5), constant(f.bot)
        local row = run(f)
        assert(row.viewer.mode == "chase" and row.sample.weaponKind == "native")
        assert(row.sample.sourceClass == "iw3_ak47")
        assert(row.sample.predictedDrawPath == "native_not_inspected" and row.sample.calculatedPotatoRender == false)
        f = fixture()
        rawset(f.gun.PWPotato, "pose", nil)
        assert(run(f).sample.predictedDrawPath == "potato_plain_unposed")
        f = fixture()
        rawset(f.gun, "PWPotato", nil)
        local s = run(f).sample
        assert(s.weaponKind == "potato" and s.sourceClass == false and s.predictedDrawPath == "potato_profile_missing")
    end }
}

for _, case in ipairs(cases) do
    local ok, err = pcall(case[2])
    assert(ok, case[1] .. ": " .. tostring(err))
end
print(string.format("potato-pose: %d fixture groups passed", #cases))
