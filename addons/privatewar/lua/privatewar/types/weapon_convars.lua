---@meta
-- Types of the shared ConVar swap and perf profile helper of the weapon-base integrations (04-weapons.md d.7;
-- changes/planned/mwbase-integration.md section 6.5). Code: lua/privatewar/modules/weapons_core/sh_convars.lua.

---One set of session ConVars, on or off, and what it replaced.
---@class PW.ConVarSwap
---@field on boolean
---@field saved table<string, string> ConVar name to the value before the swap

---How the helper reads and writes ConVars (GetConVar in the glue, a plain table in tests). get returns nil for a
---ConVar that does not exist.
---@class PW.ConVarIO
---@field get fun(name: string): string?
---@field set fun(name: string, value: string)

---Where a realm keeps the originals a perf profile replaced (a JSON file in data/ in the glue, a table in tests).
---read returns nil when there is no backup.
---@class PW.ConVarBackup
---@field read fun(): table<string, string>?
---@field write fun(values: table<string, string>)
---@field remove fun()

---What a profile does to the ConVars of a realm: "apply" its values (saving the originals), "restore" the
---originals, "none" (nothing).
---@alias PW.PerfAction "apply"|"restore"|"none"

---Options of InstallPerf: one realm of one integration's perf profile.
---@class PW.PerfInstallOpts
---@field available fun(): boolean the weapon base is installed (nothing happens while it is missing)
---@field store PW.ConVarSwap the realm's perf swap (kept across a reload by the integration's store)
---@field values table<string, string> the realm's deck values
---@field setting string the host setting id, for example "tfa.perf"
---@field backupPath string DATA path of the realm's backup file
---@field io PW.ConVarIO
---@field label string base name in the log line, for example "TFA"
---@field prefix string log prefix after "[PW] ", for example "tfa"
---@field realm "server"|"client"

---What InstallPerf returns: the realm's apply and restore.
---@class PW.PerfControl
---Applies profile (default: the setting) after recovering a backup left by a session without ShutDown, once per
---session; nothing while the base is missing.
---@field Apply fun(profile: string?)
---Restores the ConVars the profile replaced and deletes the backup (ShutDown).
---@field Restore fun()

---@class PW.WeaponConVarsLib
---Pure: sets values through io when on and not yet on (saving what it replaces, skipping missing ConVars); restores
---the saved values when off. Idempotent.
---@field Swap fun(swap: PW.ConVarSwap, values: table<string, string>, on: boolean, io: PW.ConVarIO)
---Pure: "apply" for "deck", "restore" for "off", "none" for anything else.
---@field PerfAction fun(profile: string): PW.PerfAction
---Pure: a copy of values for "deck", {} for anything else.
---@field PerfValues fun(profile: string, values: table<string, string>): table<string, string>
---Pure: brings the ConVars to profile. "deck" when not on: sets values, keeps the originals in swap and writes them
---to backup; "off" when on: restores them and removes backup. Idempotent.
---@field ApplyPerf fun(swap: PW.ConVarSwap, profile: string, values: table<string, string>, io: PW.ConVarIO,
---backup: PW.ConVarBackup)
---Pure: puts back what the profile replaced and removes backup (ShutDown). Idempotent.
---@field RestorePerf fun(swap: PW.ConVarSwap, values: table<string, string>, io: PW.ConVarIO, backup: PW.ConVarBackup)
---Pure: when swap is off and backup holds values, sets the ConVars of values that exist back to them and removes
---backup; returns how many it set (0: nothing to recover).
---@field RecoverPerf fun(swap: PW.ConVarSwap, values: table<string, string>, io: PW.ConVarIO,
---backup: PW.ConVarBackup): integer
---A backup as a JSON file at path in this realm's data/ (an unreadable file reads as {}, a missing one as nil).
---@field FileBackup fun(path: string): PW.ConVarBackup
---Glue: Apply and Restore of one realm's profile, plus the module's once-a-second Think check.
---@field InstallPerf fun(module: table, opts: PW.PerfInstallOpts): PW.PerfControl

---@class PW
---@field WeaponConVars PW.WeaponConVarsLib
