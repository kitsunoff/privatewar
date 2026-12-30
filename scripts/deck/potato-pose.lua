-- Dev only: nix develop --command make lua-eval LUA=scripts/deck/potato-pose.lua REALM=client
-- In a physically isolated, live listen-host test scene (P2P off, no guests), center the camera on a visible bot.
-- One synchronous sample, outside DrawWorldModel. No hooks, forced bone setup, drawing or writes.
local function emit(status, sample, viewer)
    print(assert(util.TableToJSON({ probe = "potato-pose/v1", status = status, sample = sample, viewer = viewer })))
end

local function finite(n)
    return type(n) == "number" and n == n and math.abs(n) < math.huge
end

local function validPos(pos)
    return isvector(pos) and finite(pos.x) and finite(pos.y) and finite(pos.z)
end

local function validAng(ang)
    return isangle(ang) and finite(ang.p) and finite(ang.y) and finite(ang.r)
end

local function text(value)
    return type(value) == "string" and value ~= "" and value:sub(1, 192) or false
end

---@class PW.DevPotatoFrame
---@field pos Vector
---@field ang Angle

---@class PW.DevPotatoAnchor : PW.DevPotatoFrame
---@field id integer
---@field name string

---@param pos Vector?
---@param ang Angle?
local function transform(pos, ang)
    if not pos or not ang or not validPos(pos) or not validAng(ang) then return false end
    return { pos = { x = pos.x, y = pos.y, z = pos.z }, ang = { p = ang.p, y = ang.y, r = ang.r } }
end

---@param point PW.DevPotatoFrame?
---@param frame PW.DevPotatoFrame?
local function relative(point, frame)
    if not point or not frame then return false end
    return transform(WorldToLocal(point.pos, point.ang, frame.pos, frame.ang))
end

---@param point PW.DevPotatoFrame?
local function world(point)
    return point and transform(point.pos, point.ang) or false
end

---@param point PW.DevPotatoAnchor?
local function anchor(point)
    return point and { id = point.id, name = point.name, world = world(point) } or false
end

---@param ent Entity
---@param name string
---@return PW.DevPotatoAnchor?
local function bone(ent, name)
    local id = ent:LookupBone(name)
    if not id or id < 0 then return nil end -- Bone index zero is valid.
    local matrix = ent:GetBoneMatrix(id)
    if not matrix then return nil end
    local pos, ang = matrix:GetTranslation(), matrix:GetAngles()
    if validPos(pos) and validAng(ang) then return { name = name, id = id, pos = pos, ang = ang } end
end

---@param ent Entity
---@param name string
---@return PW.DevPotatoAnchor?
local function attachment(ent, name)
    local id = ent:LookupAttachment(name)
    if not id or id <= 0 then return nil end -- Attachment index zero is not valid.
    local data = ent:GetAttachment(id)
    if data and validPos(data.Pos) and validAng(data.Ang) then
        return { name = name, id = id, pos = data.Pos, ang = data.Ang }
    end
end

---@param isPotato boolean
---@param profile PW.PotatoProfile?
---@param hand PW.DevPotatoAnchor?
local function potatoDraw(isPotato, profile, hand)
    if not isPotato then return "native_not_inspected", false end
    if not profile then return "potato_profile_missing", false end
    local pose = profile.pose
    if pose == nil then return "potato_plain_unposed", false end
    if not hand then return "potato_plain_no_hand", false end
    if type(pose) ~= "table" or not finite(pose.right) or not finite(pose.up)
        or (pose.forward ~= nil and not finite(pose.forward))
        or not finite(pose.pitch) or not finite(pose.roll) then return "potato_pose_invalid", false end

    -- Mirror the shipped opaque pass math on a private Angle, not the sampled matrix or the weapon.
    local ang = Angle(hand.ang.p, hand.ang.y, hand.ang.r)
    local pos = hand.pos + ang:Right() * pose.right + ang:Up() * pose.up
    if pose.forward ~= nil then pos = pos + ang:Forward() * pose.forward end
    ang:RotateAroundAxis(ang:Right(), pose.pitch)
    ang:RotateAroundAxis(ang:Forward(), pose.roll)
    local calculated = transform(pos, ang)
    if not calculated then return "potato_pose_invalid", false end
    return "potato_pose", calculated
end

---@param bot Player
---@param gun Weapon
local function sampleWeapon(bot, gun)
    local activeClass = gun:GetClass()
    local isPotato = activeClass:match("^weapon_pw_potato_") ~= nil
    local fields = gun --[[@as Weapon|SWEP|PW.PotatoGun]]
    local profile = isPotato and type(fields.PWPotato) == "table" and fields.PWPotato or nil
    local right = bone(bot, "ValveBiped.Bip01_R_Hand")
    local left = bone(bot, "ValveBiped.Bip01_L_Hand")
    local rightAttachment = attachment(bot, "anim_attachment_RH")
    local leftAttachment = attachment(bot, "anim_attachment_LH")
    local muzzle = attachment(gun, "muzzle") or attachment(gun, "muzzle_flash")
    local entity = { pos = gun:GetPos(), ang = gun:GetAngles() }
    local owner = { pos = bot:GetPos(), ang = bot:GetAngles() }
    local entityFrame = world(entity) and entity or nil
    local ownerFrame = world(owner) and owner or nil
    local drawPath, calculated = potatoDraw(isPotato, profile, right)
    local holdOK, hold = pcall(gun.GetHoldType, gun)
    local sequence = bot:GetSequence()
    local sourceClass = text(activeClass)
    if isPotato then sourceClass = text(profile and profile.source) end
    return {
        weaponKind = isPotato and "potato" or "native", activeClass = text(activeClass), sourceClass = sourceClass,
        entityModel = text(gun:GetModel()), declaredWorldModel = text(fields.WorldModel),
        hold = holdOK and text(hold) or false, declaredHold = text(fields.HoldType),
        profileHold = text(profile and profile.hold),
        owner = {
            id = bot:EntIndex(), model = text(bot:GetModel()), crouching = bot:Crouching(), onGround = bot:OnGround(),
            speed2D = bot:GetVelocity():Length2D(), sequence = sequence, activity = bot:GetSequenceActivity(sequence)
        },
        observed = {
            ownerEntity = world(owner), weaponEntity = world(entity),
            -- These accessors report override fields only; nil does not mean a mesh was not rendered.
            weaponRenderOutsideDraw = transform(gun:GetRenderOrigin(), gun:GetRenderAngles()),
            rightBone = anchor(right), leftBone = anchor(left),
            rightAttachment = anchor(rightAttachment), leftAttachment = anchor(leftAttachment),
            muzzle = anchor(muzzle), rightBoneInOwner = relative(right, ownerFrame),
            rightAttachmentInOwner = relative(rightAttachment, ownerFrame),
            weaponEntityInRightHand = relative(entityFrame, right),
            weaponEntityInRightAttachment = relative(entityFrame, rightAttachment),
            muzzleInWeapon = relative(muzzle, entityFrame), muzzleInRightHand = relative(muzzle, right)
        },
        predictedDrawPath = drawPath, calculatedPotatoRender = calculated
    }
end

---@param host Player
---@param target Entity?
---@param origin Vector
---@param angles Angle
local function cameraSubject(host, target, origin, angles)
    -- One central ray from the actual main view, never a bot list, x-ray or implied spectator target.
    local trace = util.TraceLine({
        start = origin, endpos = origin + angles:Forward() * 1024,
        filter = host, mask = bit.bor(MASK_VISIBLE, MASK_SHOT)
    })
    if not trace or not trace.Hit or trace.HitWorld or trace.StartSolid or trace.AllSolid then return nil end
    local bot = trace.Entity
    if not bot or not IsValid(bot) or not bot:IsPlayer() or (target and target ~= bot) then return nil end
    local ply = bot --[[@as Player]]
    if not ply:IsBot() or not ply:Alive() or ply:IsDormant() or ply:GetNoDraw() then return nil end
    return ply, trace.Fraction * 1024
end

if not CLIENT then return emit("client_only") end
local host = LocalPlayer()
if not IsValid(host) or not host:IsListenServerHost() then return emit("isolated_host_only") end
local humans = player.GetHumans()
if #humans ~= 1 or humans[1] ~= host then return emit("isolated_host_only") end
local p2p = GetConVar("p2p_enabled")
if not p2p or p2p:GetBool() ~= false then return emit("p2p_not_disabled") end
if engine.ActiveGamemode() ~= "privatewar" or not PW or not PW.Phase or PW.Phase.GetPhase() ~= "LIVE" then
    return emit("not_live_privatewar")
end

local mode = host:GetObserverMode()
if mode ~= OBS_MODE_NONE and mode ~= OBS_MODE_CHASE then return emit("unsupported_view") end
local target = mode == OBS_MODE_CHASE and host:GetObserverTarget() or nil
if mode == OBS_MODE_CHASE and not IsValid(target) then return emit("unsupported_view") end
local viewEntity = GetViewEntity()
if viewEntity ~= host and (not target or viewEntity ~= target) then return emit("unsupported_view") end
local origin, angles = MainEyePos(), MainEyeAngles()
if not validPos(origin) or not validAng(angles) then return emit("unsupported_view") end
local bot, distance = cameraSubject(host, target, origin, angles)
if not bot then return emit("no_visible_bot") end
local gun = bot:GetActiveWeapon()
if not IsValid(gun) or not gun:IsWeapon() or gun:IsDormant() or gun:GetOwner() ~= bot then
    return emit("no_owned_weapon")
end

return emit("ok", sampleWeapon(bot, gun), {
    mode = mode == OBS_MODE_CHASE and "chase" or "external", observerMode = mode,
    angles = { p = angles.p, y = angles.y, r = angles.r }, hitDistance = distance,
    map = text(game.GetMap()), time = CurTime()
})
