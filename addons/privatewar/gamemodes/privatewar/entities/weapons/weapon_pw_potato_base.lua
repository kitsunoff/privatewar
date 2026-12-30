-- Only derived, non-spawnable bot classes get a source profile. The engine invokes these attacks
-- through ordinary predicted input; the server owns hits, reserve consumption and timing.
---@class PW.PotatoGun : SWEP
---@field PWPotato? PW.PotatoProfile
---@field PWReloadAt? number
local gun = SWEP --[[@as PW.PotatoGun]]
gun.Base = "weapon_base"
gun.PrintName = "Potato Guns"
gun.Spawnable = false
gun.AdminOnly = true
gun.DoNotDuplicate = true
gun.DisableDuplicator = true
gun.AutoSwitchTo = false
gun.AutoSwitchFrom = false
gun.Primary = { DefaultClip = 0, ClipSize = -1, Ammo = "none", Automatic = false }
gun.Secondary = { DefaultClip = 0, ClipSize = -1, Ammo = "none", Automatic = false }

---@param ent Entity
---@return Player?
local function asBot(ent)
    if not IsValid(ent) or not ent:IsPlayer() then return nil end
    local ply = ent --[[@as Player]]
    if ply:IsBot() then return ply end
end

function gun:Initialize()
    if self.PWPotato ~= nil then self:SetHoldType(self.PWPotato.hold) end
end

---@param ply Player
function gun:Equip(ply)
    if SERVER and (self.PWPotato == nil or asBot(ply) == nil) then self:Remove() end
end

function gun:OnDrop()
    if SERVER then self:Remove() end
end

function gun:Holster()
    self.PWReloadAt = nil
    return true
end

function gun:SecondaryAttack() end

function gun:PrimaryAttack()
    if not SERVER or self.PWReloadAt ~= nil or self:Clip1() <= 0 then return end
    if self:GetNextPrimaryFire() > CurTime() then return end
    local bot, row = asBot(self:GetOwner()), self.PWPotato
    if row == nil or bot == nil or not bot:Alive() or bot:GetActiveWeapon() ~= self then return end
    self:SetNextPrimaryFire(CurTime() + 60 / row.rpm)
    self:SetClip1(self:Clip1() - 1)
    self:EmitSound(row.sound)
    bot:DoAttackEvent()
    bot:MuzzleFlash()
    local origin = bot:GetShootPos()
    bot:FireBullets({
        Attacker = bot, Src = origin, Dir = bot:GetAimVector(), Num = row.pellets, Tracer = 0, Force = 1,
        Spread = Vector(row.spread, row.spread, 0), Damage = row.near, AmmoType = row.ammo,
        Callback = function(_, trace, damage)
            damage:SetDamage(PW.Potato._Damage(row, origin:Distance(trace.HitPos)))
            damage:SetInflictor(self)
        end
    })
end

function gun:Reload()
    if not SERVER or self.PWReloadAt ~= nil then return end
    local bot, row = asBot(self:GetOwner()), self.PWPotato
    if row == nil or bot == nil or not bot:Alive() or bot:GetActiveWeapon() ~= self then return end
    if self:Clip1() >= row.magazine or bot:GetAmmoCount(self:GetPrimaryAmmoType()) <= 0 then return end
    self.PWReloadAt = CurTime() + row.reload
    bot:DoReloadEvent()
end

function gun:Think()
    if not SERVER or self.PWReloadAt == nil or CurTime() < self.PWReloadAt then return end
    self.PWReloadAt = nil
    local bot, row = asBot(self:GetOwner()), self.PWPotato
    if row == nil or bot == nil or not bot:Alive() or bot:GetActiveWeapon() ~= self then return end
    local ammo = self:GetPrimaryAmmoType()
    local count = math.min(row.magazine - self:Clip1(), bot:GetAmmoCount(ammo))
    if count <= 0 then return end
    bot:RemoveAmmo(count, ammo)
    self:SetClip1(self:Clip1() + count)
end

if CLIENT then
    ---@param flags integer?
    function gun:DrawWorldModel(flags)
        local pose = self.PWPotato and self.PWPotato.pose
        if pose == nil then self:DrawModel(flags) return end
        local bot = asBot(self:GetOwner())
        local bone = bot and bot:LookupBone("ValveBiped.Bip01_R_Hand")
        local hand = bot and bone and bot:GetBoneMatrix(bone)
        if not hand then self:DrawModel(flags) return end
        local ang = hand:GetAngles()
        local pos, offset = hand:GetTranslation(), ang:Right()
        offset:Mul(pose.right)
        pos:Add(offset)
        offset = ang:Up()
        offset:Mul(pose.up)
        pos:Add(offset)
        if pose.forward ~= nil then
            offset = ang:Forward()
            offset:Mul(pose.forward)
            pos:Add(offset)
        end
        ang:RotateAroundAxis(ang:Right(), pose.pitch)
        ang:RotateAroundAxis(ang:Forward(), pose.roll)
        self:SetRenderOrigin(pos)
        self:SetRenderAngles(ang)
        local ok, err = pcall(self.DrawModel, self, flags)
        self:SetRenderOrigin(nil)
        self:SetRenderAngles(nil)
        if not ok then ErrorNoHaltWithStack(tostring(err) .. "\n") end
    end
end
