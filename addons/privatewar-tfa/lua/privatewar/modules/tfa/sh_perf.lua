-- TFA performance profile (T-3.7; changes/planned/tfa-integration.md section 6; 04-weapons.md d.7; DESIGN.md
-- "Global rules" 7, optimisation first). Shared and pure data: the deck values per realm and the options of the
-- shared helper PW.WeaponConVars.InstallPerf, which applies, restores and backs them up exactly as arc9.perf does.
-- The glue (init.lua on the server, cl_init.lua on the client) installs one realm each.
--
-- Realms (notes/33 section 10): the cl_tfa_* ConVars are client ConVars; the sv_tfa_* ones are replicated server
-- ConVars set on the server. Levers of section 6.2 join deck only after the measurement of section 9.3.

local lib = PW.Tfa

lib.PerfProfiles = { "deck", "off" }

lib.PerfConVars = {
    client = {
        cl_tfa_fx_rtscopeblur_mode = "0",
        cl_tfa_3dscope_quality = "1",
        cl_tfa_fx_ejectionlife = "2",
        cl_tfa_fx_ejectionsmoke = "0",
        cl_tfa_fx_muzzlesmoke = "0",
        cl_tfa_fx_muzzleflashsmoke = "0",
        cl_tfa_fx_impact_ricochet_enabled = "0",
        cl_tfa_laser_trails = "0",
        cl_tfa_fx_gasblur = "0",
        cl_tfa_fx_ads_dof = "0",
        cl_tfa_fx_ads_dof_hd = "0",
        cl_tfa_inspection_bokeh = "0",
        cl_tfa_3dscope_overlay = "0"
    },
    server = {
        sv_tfa_ballistics_enabled = "0",
        sv_tfa_bullet_ricochet = "0",
        sv_tfa_fx_penetration_decal = "0"
    }
}

function lib.PerfBackupPath(realm)
    return "privatewar/tfa_perf_" .. realm .. ".json"
end

function lib.PerfOptions(realm, io)
    return {
        available = function() return rawget(_G, "TFA") ~= nil end,
        store = PW._Tfa.perf,
        values = lib.PerfConVars[realm],
        setting = "tfa.perf",
        backupPath = lib.PerfBackupPath(realm),
        io = io,
        label = "TFA",
        prefix = "tfa",
        realm = realm
    }
end
