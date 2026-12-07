ZSExpandedCompat = ZSExpandedCompat or {}
local C = ZSExpandedCompat

local VIEWPOINT_READY = {
    AAVolatile_Costume = true,
    AARadiationZed_Costume = true,
    AARunnerZed_Costume = true,
    AATankyZed_Costume = true,
    AAWoodZed_Costume = true,
    AADemolisher01_Costume = true,
    AARevenant01_Costume = true,
    AAGoon01_Costume = true,
    AABoomer01_Costume = true,
    AACharge01_Costume = true,
    AAOgre01_Costume = true,
    AASummoner01_Costume = true,
    AAToad01_Costume = true,
    AACloaker01_Costume = true,
    AAExperiment1_Costume = true,
    AAExperiment2_Costume = true,
    AAExperiment3_Costume = true,
    AAExperiment4_Costume = true,
    AAExperiment5_Costume = true,
    AAExperiment6_Costume = true,
    AAExperiment7_Costume = true,
    AAGrey01_Costume = true,
    AASkinnyBob01_Costume = true,
}

local RADIO_TRADERS_SKIPS = {
    AAGrey01_Costume = true,
    AASkinnyBob01_Costume = true,
}

local cache = {}

function C.modActive(id)
    if cache[id] ~= nil then return cache[id] end
    local ok, mods = pcall(getActivatedMods)
    if not ok or mods == nil then return false end
    local found = false
    local lower = string.lower(id)
    for _, key in ipairs({ "\\" .. id, id, "\\" .. lower, lower }) do
        local ok2, hit = pcall(function() return mods:contains(key) end)
        if ok2 and hit then found = true break end
    end
    cache[id] = found
    return found
end

function C.viewpointActive() return C.modActive("Viewpoint") end
function C.radioTradersActive() return C.modActive("RadioTraders") end

function C.skinAllowed(outfit)
    if C.viewpointActive() and not VIEWPOINT_READY[outfit] then return false end
    if C.radioTradersActive() and RADIO_TRADERS_SKIPS[outfit] then return false end
    return true
end

function C.describe()
    local seen = {}
    local ok, mods = pcall(getActivatedMods)
    if ok and mods ~= nil then
        for i = 0, mods:size() - 1 do
            local id = tostring(mods:get(i))
            local low = string.lower(id)
            if string.find(low, "viewpoint", 1, true) or string.find(low, "radiotraders", 1, true)
                or string.find(low, "dyinglight", 1, true) or string.find(low, "zombiebuddy", 1, true) then
                seen[#seen + 1] = id
            end
        end
    end
    return string.format("Viewpoint=%s RadioTraders=%s; related mod ids as the game spells them: %s",
        tostring(C.viewpointActive()), tostring(C.radioTradersActive()), table.concat(seen, ", "))
end

function C.isDyingLightZombie(zombie, md)
    if md and (md.DLZ_t ~= nil or md.DLZ_st ~= nil or md.DLZ_vm ~= nil) then return true end
    local ok, name = pcall(function() return zombie:getOutfitName() end)
    return ok and type(name) == "string" and string.sub(name, 1, 4) == "DLZ_"
end

return C
