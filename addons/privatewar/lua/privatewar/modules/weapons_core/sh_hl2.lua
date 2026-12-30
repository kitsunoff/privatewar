-- Stock HL2 weapon data shared by the fallback adapter and the ammo give path.
-- Gameplay values have yet to be confirmed by the user; slots are 1 primary, 2 secondary, 3 equipment.
---@class PW.StockHL2Weapon
---@field slot integer
---@field kind PW.WeaponKind
---@field category? string
---@field name string
---@field ammo? string known reserve, including before a stock weapon entity is initialized
---@field stats PW.Stats

---@alias PW.StockHL2Weapons table<string, PW.StockHL2Weapon>

---@type PW.StockHL2Weapons
local hl2 = {
    weapon_crowbar = {
        slot = 3, kind = "melee", name = "Crowbar", stats = { damageNear = 25, damageFar = 25, rpm = 120 }
    },
    weapon_stunstick = {
        slot = 3, kind = "melee", name = "Stunstick", stats = { damageNear = 40, damageFar = 40, rpm = 90 }
    },
    weapon_pistol = {
        slot = 2, kind = "gun", category = "pistol", name = "9MM Pistol",
        stats = { damageNear = 8, damageFar = 8, rpm = 400, magazine = 18 }
    },
    weapon_357 = {
        slot = 2, kind = "gun", category = "pistol", name = ".357 Magnum",
        stats = { damageNear = 75, damageFar = 75, rpm = 70, magazine = 6 }
    },
    weapon_smg1 = {
        slot = 1, kind = "gun", category = "smg", name = "SMG",
        stats = { damageNear = 8, damageFar = 8, rpm = 800, magazine = 45 }
    },
    weapon_ar2 = {
        slot = 1, kind = "gun", category = "ar", name = "Pulse Rifle",
        stats = { damageNear = 12, damageFar = 12, rpm = 600, magazine = 30 }
    },
    weapon_shotgun = {
        slot = 1, kind = "gun", category = "shotgun", name = "Shotgun",
        stats = { damageNear = 8, damageFar = 8, rpm = 70, magazine = 6, pellets = 7 }
    },
    weapon_crossbow = {
        slot = 1, kind = "gun", category = "special", name = "Crossbow",
        stats = { damageNear = 100, damageFar = 100, rpm = 40, magazine = 1 }
    },
    weapon_rpg = {
        slot = 1, kind = "launcher", category = "special", name = "RPG Launcher",
        stats = { damageNear = 150, damageFar = 150, rpm = 30, magazine = 1 }
    },
    weapon_frag = {
        slot = 3, kind = "throwable", name = "Frag Grenade", stats = { damageNear = 125, damageFar = 125 }
    },
    weapon_slam = {
        slot = 3, kind = "throwable", name = "S.L.A.M.", ammo = "slam", stats = { damageNear = 150, damageFar = 150 }
    }
}

return hl2
