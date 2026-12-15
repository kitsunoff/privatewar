---@meta
-- Types of the weapon ammo module (T-3.4; docs/api/adapter.md "Ammo"). Code: lua/privatewar/modules/weapons_ammo/.

---@class PW.WeaponGiveOptions
---@field magazines? integer spare magazines to give; defaults to the setting weapons_ammo.magazines

---Ammo is owned by the core: a weapon given through Give has its default ammo suppressed and gets the configured
---number of magazines.
---@class PW.WeaponAmmoLib
---Gives a registered Lua SWEP or a stock HL2 class supported by the fallback adapter (server). Default ammo is
---suppressed (adapter SuppressDefaultAmmo), the clip is filled and the reserve of GetAmmoType is set to magazines
---times the clip size. Returns nil if the class is unsupported, the player already holds it, or nothing was given.
---@field Give fun(ply: Player, class: string, opts?: PW.WeaponGiveOptions): Weapon?
---Internal loadout path: give and suppress defaults, then provision once after the build and bot preparation.
---@field _GiveDeferred fun(ply: Player, class: string): Weapon?
---@field _Provision fun(ply: Player, wep: Weapon, opts?: PW.WeaponGiveOptions)
---Internal, pure: the reserve for a clip size and a number of magazines (rounded down, never negative). A weapon
---without a clip (capacity of 0 or less) gets one round per magazine.
---@field _ReserveFor fun(capacity: number, magazines: number): integer
---Internal: the configured magazines (the setting, a non-negative integer).
---@field _Magazines fun(): integer
---@field Resupply fun(ply: Player, weapons: Weapon[], opts?: PW.ResupplyOptions): table<integer, integer>
---The owner's weapon a damage event is credited to, and whether the hit was direct. The default provenance serves
---weapon XP and Retaliation; Scavenger passes `projectiles` (design/05-loadout.md d.16, 2026-11-28 note).
---@field DamageWeapon fun(owner: Player, dmg: CTakeDamageInfo?, opts?: PW.DamageWeaponOptions): Weapon?, boolean
---@field _ResupplyAmount fun(capacity: number, reserve: number, fraction: number, maxMagazines: number): integer
---@field _ResupplyPlan fun(entries: PW.ResupplyEntry[], fraction: number,
---maxMagazines: number): table<integer, integer>
---@field _DamageSource fun(facts: PW.DamageSourceFacts): string?, boolean

---@class PW.ResupplyOptions
---@field fraction? number magazine fraction, default one
---@field maxMagazines? number ordinary reserve ceiling, default three

---@class PW.ResupplyEntry
---@field ammo integer
---@field capacity number
---@field reserve number

---@class PW.DamageWeaponOptions
---@field projectiles? boolean credit a bullet-like projectile to its firing gun: DMG_SNIPER counts as direct and a
---projectile inflictor owned by the owner is traced through its recorded `Weapon` (owned, active, not a grenade)

---@class PW.DamageSourceFacts
---@field weapon? boolean
---@field owned? boolean
---@field grenade? boolean
---@field playerInflictor? boolean
---@field active? boolean
---@field direct? boolean
---@field projectile? boolean the inflictor is a non-weapon entity owned by the owner (projectiles option only)
---@field firingOwned? boolean the projectile's recorded firing gun is a weapon owned by the owner
---@field firingActive? boolean that gun is the owner's active weapon at kill time
---@field firingGrenade? boolean that gun is a grenade SWEP

---@class PW
---@field WeaponAmmo PW.WeaponAmmoLib
