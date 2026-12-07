ZSExpandedSkins = ZSExpandedSkins or {}
local S = ZSExpandedSkins

local BASES = {
    { "Volatile", 5 }, { "RadiationZed", 5 }, { "RunnerZed", 5 }, { "TankyZed", 15 }, { "WoodZed", 5 },
    { "Demolisher01", 30 }, { "Revenant01", 5 }, { "Goon01", 15 }, { "Boomer01", 15 }, { "Charge01", 15 },
    { "Ogre01", 5 }, { "Summoner01", 5 }, { "Toad01", 5 }, { "Cloaker01", 5 },
    { "Experiment1", 5 }, { "Experiment2", 5 }, { "Experiment3", 5 }, { "Experiment4", 5 },
    { "Experiment5", 5 }, { "Experiment6", 5 }, { "Experiment7", 5 },
    { "Grey01", 10 }, { "SkinnyBob01", 5 },
}

S.list = {}
for _, b in ipairs(BASES) do
    S.list[#S.list + 1] = { base = b[1], health = b[2], outfit = "AA" .. b[1] .. "_Costume" }
end

local ABILITIES = {
    runner      = { key = "RunnerSkins",      default = "Volatile, RunnerZed, Demolisher01, Charge01, Grey01, SkinnyBob01" },
    climber     = { key = "ClimberSkins",     default = "Charge01, Toad01, Grey01, SkinnyBob01" },
    wallBreaker = { key = "WallBreakerSkins", default = "Demolisher01, Goon01" },
    toxic       = { key = "ToxicSkins",       default = "RadiationZed, Toad01" },
    screamer    = { key = "ScreamerSkins",    default = "Volatile, Cloaker01, Grey01, SkinnyBob01" },
    exploder    = { key = "ExploderSkins",    default = "Boomer01, Ogre01" },
    noKnockdown = { key = "NoKnockdownSkins", default = "all" },
    nightOnly   = { key = "NightOnlySkins",   default = "Grey01, SkinnyBob01" },
}

local parsed = {}

local function parse(text)
    local set = {}
    for token in string.gmatch(string.lower(text), "[%w_]+") do set[token] = true end
    return set
end

function S.has(ability, base)
    local def = ABILITIES[ability]
    if not def then return false end
    local vars = SandboxVars and SandboxVars.ZSExpanded
    local text = vars and vars[def.key]
    if type(text) ~= "string" then text = def.default end
    local entry = parsed[ability]
    if not entry or entry.text ~= text then
        entry = { text = text, set = parse(text) }
        parsed[ability] = entry
    end
    return entry.set.all == true or entry.set[string.lower(base)] == true
end

function S.baseOf(outfit)
    return string.match(outfit, "^AA(.+)_Costume$")
end

return S
