require 'ZSExpanded/ZSExpanded_Night'
require 'ZSExpanded/ZSExpanded_Compat'
require 'ZSExpanded/ZSExpanded_Skins'

local skinData = {}

local naturalSpawn = {}
local updateInterval = 200
local toxicRadius, toxicDamage, toxicCooldown = 5, 0.5, 120
local screamerRadius, screamerCooldown = 100, 300
local screamerVolume = 50
local exploderRadius, exploderDamagePlayers, exploderDamageZombies = 5, 3, 0.2
local exploderEmitFire, exploderFireEnergy, exploderFireDuration = false, 5.0, 300

local precipitationOnly = false

local nightOnly = false

local alienVoices = true
local flashOn = true
local smashWindowsOn = true
local climbFencesOnly = false
local dlClimb = false
local dlSmash = false
local windowVaultChance = 50
local compatLogged = false

local function isSingleplayer()
    return not isClient() and not isServer()
end

local function pick(v, default)
    if v == nil then return default end
    return v
end

local isNight = ZSExpandedNight.isNight

local nightState = { night = false, quiet = false, intensity = 0, spawnMult = 1 }
local lastNightLogged = nil
local nightDebug = false
local worldSpeed = nil

local function isPrecipitating()
    local ok, climate = pcall(getClimateManager)
    if not ok or not climate then return false end
    local rainOk, raining = pcall(function() return climate:isRaining() end)
    local snowOk, snowing = pcall(function() return climate:isSnowing() end)
    local fogOk, fog = pcall(function() return climate:getFogIntensity() end)
    return (rainOk and raining) or (snowOk and snowing) or (fogOk and fog and fog > 0)
end

local phunSprintersActive = nil
local function isPhunSprinters2Active()
    if phunSprintersActive == nil then
        local ok, mods = pcall(getActivatedMods)
        phunSprintersActive = ok and mods ~= nil and mods:contains("\\phunsprinters2") or false
    end
    return phunSprintersActive
end

local function markSprinterForPhunSprinters(zombie, md)
    if not isPhunSprinters2Active() then return end
    if md.brain then return end
    md.brain = "ZSExpanded"
end

local function isALifeActor(zombie, md)
    if ProjectALife == nil then return false end
    if md and (md.ProjectALifeOwned == true or md.ProjectALifeActor == true) then return true end
    local ok, flagged = pcall(function()
        return zombie:getVariableBoolean("ALife") or zombie:getVariableBoolean("ALifeActor")
    end)
    return ok and flagged == true
end

local function isMarkedSpecialZed(zombie, md)
    local ok, isBandit = pcall(function() return zombie:getVariableBoolean("Bandit") end)
    if ok and isBandit then return true end
    if isALifeActor(zombie, md) then return true end

    if md.brain ~= nil and md.brain ~= "ZSExpanded" then return true end
    local okHuman, isRoamer = pcall(function() return zombie:getVariableBoolean("RNPCHuman") end)
    if okHuman and isRoamer then return true end
    if md.RNPC ~= nil or md.RNPCIgnore then return true end
    if ZSExpandedCompat.isDyingLightZombie(zombie, md) then return true end
    if PZTheMutants
        and PZTheMutants.API
        and PZTheMutants.API.isMutant(zombie) then
        return true
    end
    return false
end

local function buildSkinData()
    local vars = SandboxVars.ZSExpanded
    if not vars then return end

    toxicRadius      = pick(vars.ToxicRadius, 5)
    toxicDamage      = pick(vars.ToxicDamage, 0.5)
    toxicCooldown    = pick(vars.ToxicCooldown, 120)
    screamerRadius   = pick(vars.ScreamerRadius, 100)
    screamerVolume   = pick(vars.ScreamerVolume, 50)
    screamerCooldown = pick(vars.ScreamerCooldown, 300)
    exploderRadius        = pick(vars.ExploderRadius, 5)
    exploderDamagePlayers = pick(vars.ExploderDamagePlayers, 3)
    exploderDamageZombies = pick(vars.ExploderDamageZombies, 0.2)
    exploderEmitFire      = pick(vars.ExploderEmitFire, false)
    exploderFireEnergy    = pick(vars.ExploderFireEnergy, 5.0)
    exploderFireDuration  = pick(vars.ExploderFireDuration, 300)
    precipitationOnly       = pick(vars.PrecipitationOnly, false)
    nightOnly               = ZSExpandedNight.nightOnly()
    alienVoices             = pick(vars.AlienVoices, true)
    flashOn                 = pick(vars.ExplosionFlash, true)
    smashWindowsOn          = pick(vars.RunnerSmashWindows, true)
    climbFencesOnly         = pick(vars.ClimbFencesOnly, false)
    dlClimb                 = pick(vars.DyingLightSprintersClimb, false)
    dlSmash                 = pick(vars.DyingLightSprintersSmashWindows, false)
    windowVaultChance       = pick(vars.WindowVaultChance, 50)
    nightDebug              = pick(vars.NightDebug, false)
    local okSpeed, speed = pcall(function() return getSandboxOptions():getOptionByName("ZombieLore.Speed"):getValue() end)
    worldSpeed = okSpeed and tonumber(speed) or nil

    nightState = ZSExpandedNight.state()
    if nightDebug and not compatLogged then
        compatLogged = true
        print("[ZSExpanded] compat: " .. ZSExpandedCompat.describe())
    end
    if nightDebug and nightState.night then
        local idx = ZSExpandedNight.nightIndex()
        if idx ~= lastNightLogged then
            lastNightLogged = idx
            print(string.format("[ZSExpanded] night %d: quiet=%s intensity=%.2f spawnMult=%.2f",
                idx, tostring(nightState.quiet), nightState.intensity, nightState.spawnMult))
        end
    end

    skinData = {}
    for _, sk in ipairs(ZSExpandedSkins.list) do
        local base = sk.base
        skinData[sk.outfit] = {
            health        = pick(vars[base .. "Health"], sk.health),
            isRunner      = ZSExpandedSkins.has("runner", base),
            isClimber     = ZSExpandedSkins.has("climber", base),
            isWallBreaker = ZSExpandedSkins.has("wallBreaker", base),
            isToxic       = ZSExpandedSkins.has("toxic", base),
            isScreamer    = ZSExpandedSkins.has("screamer", base),
            isExploder    = ZSExpandedSkins.has("exploder", base),
            noKnockdown   = ZSExpandedSkins.has("noKnockdown", base),
        }
    end

    naturalSpawn = {}
    for outfitName in pairs(skinData) do
        local base = tostring(outfitName):gsub("^AA", "")
        base = base:gsub("_Costume$", "")
        local en = vars[base .. "Enable"]
        local ch = vars[base .. "SpawnChance"]
        if en ~= false and ch and ch > 0 and ZSExpandedCompat.skinAllowed(outfitName) then
            naturalSpawn[#naturalSpawn + 1] = { outfit = outfitName, chance = ch, nightOnly = ZSExpandedSkins.has("nightOnly", base) }
        end
    end
end

local function forEachLocalPlayer(callback)
    for i = 0, 3 do
        local p = getSpecificPlayer(i)
        if p and not p:isDead() then callback(p) end
    end
end

local function damagePlayer(player, dmg)
    local bd = player:getBodyDamage()
    if not bd then return end
    local parts = bd:getBodyParts()
    for i = 0, parts:size() - 1 do
        local bp = parts:get(i)
        if bp then
            bp:AddDamage(dmg)
            syncBodyPart(bp, 0xFFFFFFFFFFF)
        end
    end
end

local function playExplosionSoundAt(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    if sq then
        getSoundManager():PlayWorldSound("IZ_ZExplode", sq, 0, 20, 1.0, true)
    end
end

local SCREAM_VOICES = {
    grey   = { prefix = "ZSE_GreyVoice",   count = 12 },
    skinny = { prefix = "ZSE_SkinnyVoice", count = 12 },
}

local VOICE_BY_OUTFIT = {
    ["AAGrey01_Costume"]       = "grey",
    ["AASkinnyBob01_Costume"]  = "skinny",
}

local function screamSoundName(voice)
    local set = type(voice) == "string" and SCREAM_VOICES[voice] or nil
    if set then
        local n = ZombRand(set.count) + 1
        return set.prefix .. (n < 10 and ("0" .. tostring(n)) or tostring(n))
    end
    return "screamer" .. tostring(ZombRand(2) + 1)
end

local function playScreamSoundAt(x, y, z, voice)
    local sq = getCell():getGridSquare(x, y, z)
    if sq then
        getSoundManager():PlayWorldSound(screamSoundName(voice), sq, 0, 30, 1.0, false)
    end
end

local function debugLog(msg)
    if nightDebug then print("[ZSExpanded] " .. msg) end
end

local function delaySeconds(func, seconds)
    local target = getTimestampMs() + seconds * 1000
    local function onTick()
        if getTimestampMs() < target then return end
        Events.OnTick.Remove(onTick)
        func()
    end
    Events.OnTick.Add(onTick)
end

local flashStages = {}
local flashRiseUsers = {}
local flashActive = 0
local flashTicking = false
local recentFlashes = {}
local lastReap = 0
local MAX_FLASH_LAMPS = 24

local STAGE_LOOKS = {
    { 1.0, 0.85, 0.4, 8 }, { 1.0, 0.65, 0.2, 5 }, { 1.0, 0.5, 0.1, 3 }, { 0.7, 0.35, 0.1, 6 },
}

local function liftFns()
    local rise, drop = zseLampRise, zseLampRiseDrop
    if type(rise) ~= "function" or type(drop) ~= "function" then rise, drop = rtLampRise, rtLampRiseDrop end
    if type(rise) == "function" and type(drop) == "function" then return rise, drop end
    return nil, nil
end

local function near(a, b)
    return type(a) == "number" and math.abs(a - b) < 0.02
end

local function ourLook(light)
    local ok, yes = pcall(function()
        local r, g, b, rad = light:getR(), light:getG(), light:getB(), light:getRadius()
        for _, look in ipairs(STAGE_LOOKS) do
            if near(r, look[1]) and near(g, look[2]) and near(b, look[3]) and rad == look[4] then return true end
        end
        return false
    end)
    return ok and yes == true
end

local function killLight(light)
    pcall(function() getCell():removeLamppost(light) end)
    pcall(function()
        local posts = getCell():getLamppostPositions()
        if posts and posts:contains(light) then posts:remove(light) end
    end)
end

local function lampCount()
    local ok, n = pcall(function() return getCell():getLamppostPositions():size() end)
    return ok and n or -1
end

local function reapOrphans()
    local tracked = {}
    for _, st in ipairs(flashStages) do if st.light then tracked[st.light] = true end end
    local removed = 0
    pcall(function()
        local posts = getCell():getLamppostPositions()
        for i = posts:size() - 1, 0, -1 do
            local light = posts:get(i)
            if not tracked[light] and ourLook(light) then
                killLight(light)
                removed = removed + 1
            end
        end
    end)
    if removed > 0 then debugLog("removed " .. removed .. " leftover explosion lamps") end
end

local function flashSweep()
    local now = getTimestampMs()
    local rise, drop = liftFns()
    for i = #flashStages, 1, -1 do
        local st = flashStages[i]
        if not st.light and now >= st.start and now < st.stop and flashActive < MAX_FLASH_LAMPS then
            if rise then
                flashRiseUsers[st.key] = (flashRiseUsers[st.key] or 0) + 1
                if flashRiseUsers[st.key] == 1 then pcall(rise, st.x, st.y, st.z, 0.05) end
                st.holdsRise = true
            end
            local ok, light = pcall(function()
                local l = IsoLightSource.new(st.x, st.y, st.z, st.r, st.g, st.b, st.radius)
                getCell():addLamppost(l)
                return l
            end)
            if ok and light then
                st.light = light
                flashActive = flashActive + 1
            end
        end
        if now >= st.stop then
            if st.light then
                killLight(st.light)
                pcall(function() IsoGridSquare.setRecalcLightTime(-1) end)
                st.light = nil
                flashActive = flashActive - 1
            end
            if st.holdsRise then
                flashRiseUsers[st.key] = (flashRiseUsers[st.key] or 1) - 1
                if flashRiseUsers[st.key] <= 0 then
                    flashRiseUsers[st.key] = nil
                    if drop then pcall(drop, st.x, st.y, st.z) end
                end
            end
            table.remove(flashStages, i)
        end
    end
    if #flashStages == 0 and flashTicking then
        Events.OnTick.Remove(flashSweep)
        flashTicking = false
        flashActive = 0
        reapOrphans()
        debugLog("explosion lamps all removed, lamps left in the world: " .. tostring(lampCount()))
    elseif now - lastReap > 1500 then
        lastReap = now
        reapOrphans()
    end
end

local function addFlashStage(x, y, z, look, startMs, stopMs)
    local now = getTimestampMs()
    flashStages[#flashStages + 1] = {
        x = x, y = y, z = z, r = look[1], g = look[2], b = look[3], radius = look[4],
        start = now + startMs, stop = now + stopMs, key = x .. "," .. y .. "," .. z,
    }
    if not flashTicking then
        flashTicking = true
        Events.OnTick.Add(flashSweep)
    end
end

local function flashAt(x, y, z)
    if not flashOn then return end
    local now = getTimestampMs()
    for i = #recentFlashes, 1, -1 do
        local f = recentFlashes[i]
        if now - f.t > 400 then
            table.remove(recentFlashes, i)
        elseif math.abs(f.x - x) <= 4 and math.abs(f.y - y) <= 4 and f.z == z then
            return
        end
    end
    recentFlashes[#recentFlashes + 1] = { x = x, y = y, z = z, t = now }
    addFlashStage(x, y, z, STAGE_LOOKS[1], 0, 180)
    addFlashStage(x, y, z, STAGE_LOOKS[2], 0, 180)
    addFlashStage(x, y, z, STAGE_LOOKS[3], 0, 180)
    addFlashStage(x, y, z, STAGE_LOOKS[4], 180, 450)
    debugLog("explosion flash started, lamps in the world: " .. tostring(lampCount()))
end

-- the loud bang in IZ_ZExplode.ogg lands about 2 seconds after the sound starts
local function flashWithBang(x, y, z)
    delaySeconds(function() flashAt(x, y, z) end, 2.0)
end

local function explodePlayerDamage(cx, cy, cz)
    forEachLocalPlayer(function(player)
        if math.floor(player:getZ() + 0.5) == math.floor(cz + 0.5) then
            local dx, dy = player:getX() - cx, player:getY() - cy
            if math.sqrt(dx * dx + dy * dy) <= exploderRadius then
                damagePlayer(player, exploderDamagePlayers)
            end
        end
    end)
end

local function explodeWorldDamage(cx, cy, cz, includeFire)
    local r = exploderRadius
    for x = cx - r, cx + r do
        for y = cy - r, cy + r do
            local dx, dy = x - cx, y - cy
            if math.sqrt(dx * dx + dy * dy) <= r then
                local osq = getCell():getGridSquare(x, y, cz)
                if osq then
                    local mObjs = osq:getMovingObjects()
                    for k = mObjs:size() - 1, 0, -1 do
                        local o = mObjs:get(k)

                        if o and instanceof(o, "IsoZombie") and not o:isDead()
                            and not isALifeActor(o, o:getModData()) then
                            o:setHealth(o:getHealth() - exploderDamageZombies)
                            if o:getHealth() <= 0 then
                                local attacker = getCell():getFakeZombieForHit()
                                if o.becomeCorpse then
                                    o:changeState(ZombieOnGroundState.instance())
                                    o:setAttackedBy(attacker)
                                    o:becomeCorpse()
                                else

                                    local ok, err = pcall(function() o:Kill(attacker) end)
                                    if not ok then print("[ZSExpanded] blast could not kill zombie: " .. tostring(err)) end
                                end
                            else
                                o:knockDown(true)
                            end
                        end
                    end
                end
            end
        end
    end
    if includeFire and exploderEmitFire then
        local sq = getCell():getGridSquare(cx, cy, cz)
        if sq then
            IsoFireManager.StartFire(getCell(), sq, true, exploderFireEnergy, exploderFireDuration)
        end
    end
end


local function triggerClimb(zombie)
    zombie:setVariable("hitreaction", "ZombieClimbWallReactionStart")
    zombie:setVariable("ZombieClimbWallChanceNumber", ZombRand(0, 100))
end

local ZSE_fenceAhead, ZSE_describeAhead
local function climbWallFunction(zombie)
    if zombie:isOnFloor() or zombie:isStaggerBack() then return end

    local sq = zombie:getCurrentSquare()
    if not sq then return end
    local z = sq:getZ()

    local squareAbove = getCell():getGridSquare(sq:getX(), sq:getY(), z + 1)
    if squareAbove ~= nil and squareAbove:getFloor() ~= nil then return end

    local fd = zombie:getForwardDirection()
    local nx = sq:getX() + math.floor(fd:getX() + 0.5)
    local ny = sq:getY() + math.floor(fd:getY() + 0.5)
    local squareAheadAbove = getCell():getGridSquare(nx, ny, z + 1)
    if squareAheadAbove ~= nil and squareAheadAbove:getFloor() ~= nil then return end

    if zombie:isCollidedThisFrame() and not zombie:getVariableBoolean("ZombieClimbWallStarted") then
        if climbFencesOnly and ZSE_fenceAhead ~= nil and ZSE_fenceAhead(zombie, sq) == false then
            if ZSE_describeAhead then ZSE_describeAhead(zombie, sq) end
        else
            triggerClimb(zombie)
            local md = zombie:getModData()
            local now = getTimestampMs()
            if nightDebug and (not md.IZSkins_climbLog or now - md.IZSkins_climbLog > 3000) then
                md.IZSkins_climbLog = now
                debugLog("climber started a climb")
            end
        end
    end

    if zombie:getVariableBoolean("ZombieClimbWallStarted") and not zombie:isDead() and not zombie:isOnFloor() then
        local chance = zombie:getVariableFloat("ZombieClimbWallChanceNumber", 0)
        if chance > 40 then
            if not zombie:isVariable("hitreaction", "ZombieClimbWallReactionFail") then
                zombie:setVariable("hitreaction", "ZombieClimbWallReactionFail")
            end
        elseif chance > 0 then
            if zombie:isCollidable() then zombie:setCollidable(false) end
            if not zombie:isVariable("hitreaction", "ZombieClimbWallReactionSuccess") then
                zombie:setVariable("hitreaction", "ZombieClimbWallReactionSuccess")
            end
        else
            if not zombie:isVariable("hitreaction", "ZombieClimbWallReactionFail") then
                zombie:setVariable("hitreaction", "ZombieClimbWallReactionFail")
            end
        end
    end
end

local function isBreakable(o)
    return o and (instanceof(o, "IsoThumpable") or instanceof(o, "IsoBarricade")
        or instanceof(o, "IsoWindow") or instanceof(o, "IsoDoor"))
end

local function clearConstructionsFromList(sq, objs)
    if not objs then return end
    for i = objs:size() - 1, 0, -1 do
        local o = objs:get(i)
        if isBreakable(o) then
            sq:transmitRemoveItemFromSquare(o)
        end
    end
end

local function clearConstructionsOnSquare(sq)
    if not sq then return end
    clearConstructionsFromList(sq, sq:getObjects())
    clearConstructionsFromList(sq, sq:getSpecialObjects())
end

local function wallBreakFunction(zombie)
    local md = zombie:getModData()
    local now = getTimestampMs()
    if md.IZSkins_wallNext and now < md.IZSkins_wallNext then return end
    md.IZSkins_wallNext = now + 1000

    local sq = zombie:getCurrentSquare()
    if not sq then return end

    local fd = zombie:getForwardDirection()
    local nx = sq:getX() + math.floor(fd:getX() + 0.5)
    local ny = sq:getY() + math.floor(fd:getY() + 0.5)
    local ahead = getCell():getGridSquare(nx, ny, sq:getZ())

    clearConstructionsOnSquare(sq)
    clearConstructionsOnSquare(ahead)
end

local function isWearingHazmat(player)
    local worn = player:getWornItems()
    for i = 0, worn:size() - 1 do
        local item = worn:getItemByIndex(i)
        if item and string.find(string.lower(item:getType()), "hazmat") then
            return true
        end
    end
    return false
end

local function toxicFunction(zombie)
    local md = zombie:getModData()
    md.IZSkins_toxicTicks = (md.IZSkins_toxicTicks or 0) + 1
    if md.IZSkins_toxicTicks < toxicCooldown then return end
    md.IZSkins_toxicTicks = 0

    forEachLocalPlayer(function(player)
        if not isWearingHazmat(player) and zombie:DistTo(player) <= toxicRadius then
            if isSingleplayer() then
                damagePlayer(player, toxicDamage)
            else

                sendClientCommand(player, "ZSExpanded", "ToxicDamage", { dmg = toxicDamage })
            end
        end
    end)
end

local function screamerFunction(zombie)
    local md = zombie:getModData()
    md.IZSkins_screamerTicks = (md.IZSkins_screamerTicks or 0) + 1
    if md.IZSkins_screamerTicks < screamerCooldown then return end
    md.IZSkins_screamerTicks = 0

    local x, y, z = zombie:getX(), zombie:getY(), zombie:getZ()
    local voice = alienVoices and VOICE_BY_OUTFIT[zombie:getOutfitName()] or nil
    if isSingleplayer() then
        addSound(zombie, x, y, z, screamerRadius, screamerVolume)
        playScreamSoundAt(x, y, z, voice)
    else

        sendClientCommand(getPlayer(), "ZSExpanded", "Scream", { x = x, y = y, z = z, voice = voice })
    end
end

local function triggerExplosion(cx, cy, cz)
    if isSingleplayer() then

        playExplosionSoundAt(cx, cy, cz)
        flashWithBang(cx, cy, cz)
        delaySeconds(function()
            explodePlayerDamage(cx, cy, cz)
            explodeWorldDamage(cx, cy, cz, true)
        end, 2)
    else

        sendClientCommand(getPlayer(), "ZSExpanded", "Explode", {
            x = cx, y = cy, z = cz,
            radius = exploderRadius, dmg = exploderDamagePlayers,
            emitFire = exploderEmitFire, fireEnergy = exploderFireEnergy, fireDuration = exploderFireDuration,
        })
    end
end

local function clearBodyVisuals(zombie)
    local ok, hadAny = pcall(function()
        local visuals = zombie:getHumanVisual():getBodyVisuals()
        if visuals and visuals:size() > 0 then
            visuals:clear()
            return true
        end
        return false
    end)
    if ok and hadAny then
        pcall(function() zombie:resetModelNextFrame() end)
    end
end

local function removeLightItems(zombie)
    local inv = zombie:getInventory()
    local items = inv:getItems()
    for i = items:size() - 1, 0, -1 do
        local item = items:get(i)
        if string.find(item:getType(), "_Costume_Light") then
            inv:Remove(item)
        end
    end
end


local MAX_SAFE_HEALTH = 30

local function applyHealth(zombie, md, data)
    local health = math.min(data.health, MAX_SAFE_HEALTH)
    local ok, id = pcall(function() return zombie:getPersistentOutfitID() end)
    local key = tostring(zombie:getOutfitName()) .. ":" .. tostring(health) .. ":" .. tostring(ok and id or "")
    if md.IZSkins_hpKey == key then return end
    md.IZSkins_hpKey = key
    zombie:setHealth(health)

    debugLog(string.format("health set on %s: wanted %s, engine reads %s", tostring(zombie:getOutfitName()),
        tostring(health), tostring(zombie:getHealth())))
end

local function normalizeWalk(zombie, md, data)
    if data and data.isRunner then return end
    if md.IZSkins_sprint ~= true then return end
    md.IZSkins_sprint = nil
    pcall(function()
        zombie:makeInactive(true)
        zombie:makeInactive(false)
    end)
    debugLog(string.format("%s was sprinting without being one of our runners: speed re-rolled from the world setting",
        tostring(zombie:getOutfitName())))
end

local function isFenceObject(obj)
    local ok, yes = pcall(function()
        local props = obj:getProperties()
        if props and (props:has("FenceTypeHigh") or props:has("FenceTypeLow")) then return true end
        local sprite = obj:getSprite()
        local name = sprite and sprite:getName()
        return name ~= nil and string.find(string.lower(name), "fenc", 1, true) ~= nil
    end)
    return ok and yes == true
end

local fenceDescribeNext = 0
ZSE_describeAhead = function(zombie, sq)
    local now = getTimestampMs()
    if now < fenceDescribeNext then return end
    fenceDescribeNext = now + 3000
    pcall(function()
        local fd = zombie:getForwardDirection()
        local dx = math.abs(fd:getX()) >= math.abs(fd:getY()) and (fd:getX() >= 0 and 1 or -1) or 0
        local dy = dx == 0 and (fd:getY() >= 0 and 1 or -1) or 0
        local square = getCell():getGridSquare(sq:getX() + dx, sq:getY() + dy, sq:getZ())
        local names = {}
        local objects = square and square:getObjects()
        if objects then
            for i = 0, math.min(objects:size(), 8) - 1 do
                local o = objects:get(i)
                local sprite = o:getSprite()
                names[#names + 1] = (sprite and sprite:getName()) or "?"
            end
        end
        debugLog("climber blocked by: " .. (#names > 0 and table.concat(names, ", ") or "nothing on the square ahead"))
    end)
end

ZSE_fenceAhead = function(zombie, sq)
    local ok, found = pcall(function()
        local fd = zombie:getForwardDirection()
        local fx, fy = fd:getX(), fd:getY()
        local stepX = fx >= 0 and 1 or -1
        local stepY = fy >= 0 and 1 or -1
        local reachX = math.abs(fx) > 0.3 and 3 or 0
        local reachY = math.abs(fy) > 0.3 and 3 or 0
        local cell = getCell()
        local x0, y0, z0 = sq:getX(), sq:getY(), sq:getZ()
        for dx = 0, reachX * stepX, stepX do
            for dy = 0, reachY * stepY, stepY do
                local square = cell:getGridSquare(x0 + dx, y0 + dy, z0)
                local objects = square and square:getObjects()
                if objects then
                    for i = 0, objects:size() - 1 do
                        if isFenceObject(objects:get(i)) then return true end
                    end
                end
            end
        end
        return false
    end)
    if not ok then return nil end
    return found
end

local function trySmashWindow(zombie, win, source)
    if not smashWindowsOn or not win then return end
    local blocked = true
    local okState = pcall(function()
        blocked = win:isSmashed() or win:IsOpen() or win:isBarricaded() or win:isDestroyed()
    end)
    if not okState or blocked then return end
    local invincible = false
    pcall(function() invincible = win:isInvincible() end)
    if invincible then return end
    local wsq = win:getSquare()
    if not pcall(function() win:smashWindow() end) then pcall(function() win:smashWindow(false) end) end
    pcall(function() win:update() end)
    debugLog("runner smashed a window (" .. tostring(source or "?") .. ", state " .. tostring(select(2, pcall(function() return zombie:getCurrentState() end))) .. ")")

    local vaultRoll = ZombRand(100)
    if vaultRoll < windowVaultChance then
        local ok = pcall(function()
            local zsq = zombie:getCurrentSquare()
            if not zsq or zsq:getZ() ~= wsq:getZ() then error("not level") end
            local name
            if win:getNorth() then
                name = (zsq:getY() >= wsq:getY()) and "N" or "S"
            else
                name = (zsq:getX() >= wsq:getX()) and "W" or "E"
            end
            local md = zombie:getModData()
            md.IZSkins_vaultDir = name
            zombie:climbOverFence(IsoDirections[name])
        end)
        if ok then
            local md = zombie:getModData()
            md.IZSkins_vault = true
            md.IZSkins_vaultSeen = nil
            md.IZSkins_vaultTries = 1
            md.IZSkins_vaultNext = getTimestampMs() + 120
            md.IZSkins_vaultUntil = getTimestampMs() + 4000
            debugLog("runner vaulted over the broken window (roll " .. tostring(vaultRoll) .. " < " .. tostring(windowVaultChance) .. ")")
        else
            debugLog("vault could not start (the climb call failed)")
        end
    else
        debugLog("no vault this time (roll " .. tostring(vaultRoll) .. " >= " .. tostring(windowVaultChance) .. ")")
    end
end

local function smashWindowFunction(zombie)
    if not smashWindowsOn then return end
    local md = zombie:getModData()
    local now = getTimestampMs()
    if md.IZSkins_winNext and now < md.IZSkins_winNext then return end
    md.IZSkins_winNext = now + 500
    local okThump, thump = pcall(function() return zombie:getThumpTarget() end)
    if okThump and thump and instanceof(thump, "IsoWindow") then trySmashWindow(zombie, thump, "attacking it") end
end

local function dyingLightSprinter(zombie, md)
    if not dlClimb and not dlSmash then return false end
    if md.DLZ_t == nil then return false end
    local ok, crawling = pcall(function() return zombie:isCrawling() end)
    if ok and crawling then return false end
    local okWalk, walk = pcall(function() return zombie:getVariableString("zombiewalktype") end)
    return okWalk and type(walk) == "string" and string.sub(walk, 1, 6) == "sprint"
end

local function onObjectCollide(character, collider)
    if not smashWindowsOn or not character or not collider then return end
    if not instanceof(character, "IsoZombie") or not instanceof(collider, "IsoWindow") then return end
    local md = character:getModData()
    if isMarkedSpecialZed(character, md) then return end
    local outfit = character:getOutfitName()
    local data = outfit and skinData[outfit]
    if data and data.isRunner then
        trySmashWindow(character, collider, "collision")
    elseif not data and dlSmash and dyingLightSprinter(character, md) then
        trySmashWindow(character, collider, "collision")
    end
end

local function onZombieUpdate(zombie)
    if not zombie or zombie:isDead() then return end

    local md = zombie:getModData()

    if isALifeActor(zombie, md) then
        if md.IZSkins_isExploder then md.IZSkins_isExploder = nil end
        return
    end

    if isMarkedSpecialZed(zombie, md) then return end

    local firstSight = not md.IZSkins_stripped
    if firstSight then
        removeLightItems(zombie)
        md.IZSkins_stripped = true
        md.IZSkins_seen = 0
        md.IZSkins_rollDone = nil
    end

    local outfit = zombie:getOutfitName()
    if not outfit then return end
    local data = skinData[outfit]

    if md.IZSkins_vault then
        local okState, state = pcall(function() return zombie:getCurrentState() end)
        local inClimb = okState and ClimbOverFenceState ~= nil and state == ClimbOverFenceState.instance()
        if inClimb then
            if not md.IZSkins_vaultSeen then debugLog("vault: the zombie entered the fence-climb state") end
            md.IZSkins_vaultSeen = true
            if not zombie:isVariable("ClimbFenceOutcome", "falling") then
                zombie:setVariable("ClimbFenceOutcome", "success")
            end
        elseif not md.IZSkins_vaultSeen and (md.IZSkins_vaultTries or 0) < 8
            and getTimestampMs() >= (md.IZSkins_vaultNext or 0) and md.IZSkins_vaultDir then
            md.IZSkins_vaultTries = (md.IZSkins_vaultTries or 0) + 1
            md.IZSkins_vaultNext = getTimestampMs() + 120
            pcall(function() zombie:climbOverFence(IsoDirections[md.IZSkins_vaultDir]) end)
            debugLog("vault: asked again (try " .. md.IZSkins_vaultTries .. ", state " .. tostring(okState and state or "unknown") .. ")")
        elseif md.IZSkins_vaultSeen or getTimestampMs() > (md.IZSkins_vaultUntil or 0) then
            if md.IZSkins_vaultSeen then
                debugLog("vault: finished, back to running")
            else
                debugLog("vault: never entered the climb state (state was " .. tostring(okState and state or "unknown") .. ")")
            end
            md.IZSkins_vault = nil
            md.IZSkins_vaultSeen = nil
            if data and data.isRunner then zombie:setWalkType("sprint4") end
        end
    end

    local walkCount = (md.IZSkins_w or 0) + 1
    if walkCount >= 200 then walkCount = 0 end
    md.IZSkins_w = walkCount
    if walkCount <= 1 then normalizeWalk(zombie, md, data) end

    local isExploderNow = (data and data.isExploder) or false
    if isExploderNow and not md.IZSkins_isExploder then
        md.IZSkins_isExploder = true
    elseif not isExploderNow and md.IZSkins_isExploder then
        md.IZSkins_isExploder = nil
    end

    if md.IZSkins_seen ~= nil and not md.IZSkins_rollDone and not data and isSingleplayer() and #naturalSpawn > 0 then
        md.IZSkins_seen = md.IZSkins_seen + 1
        if md.IZSkins_seen < 60 then return end
        md.IZSkins_rollDone = true
        if (not precipitationOnly or isPrecipitating()) and (not nightOnly or isNight()) then
            local night = isNight()
            local roll = ZombRand(10000) / 100
            local cumulative = 0
            for _, s in ipairs(naturalSpawn) do
                if night or not s.nightOnly then
                    cumulative = cumulative + s.chance * nightState.spawnMult
                    if roll < cumulative then
                        pcall(function()
                            zombie:dressInNamedOutfit(s.outfit)
                            zombie:resetModelNextFrame()
                        end)
                        break
                    end
                end
            end
        end
        return
    end

    if not data then
        if dyingLightSprinter(zombie, md) then
            if dlClimb then climbWallFunction(zombie) end
            if dlSmash then smashWindowFunction(zombie) end
        end
        return
    end

    if data.isClimber then
        climbWallFunction(zombie)
    end

    if data.isWallBreaker then
        wallBreakFunction(zombie)
    end

    if data.isToxic then
        toxicFunction(zombie)
    end

    if data.isRunner then
        smashWindowFunction(zombie)
    end

    if data.isScreamer then
        screamerFunction(zombie)
    end

    md.IZSkins_ticks = (md.IZSkins_ticks or 0) + 1

    if md.IZSkins_ticks == 1 or md.IZSkins_ticks >= updateInterval then
        clearBodyVisuals(zombie)
        applyHealth(zombie, md, data)

        if nightDebug and (md.IZSkins_dbgN or 0) < 6 then
            md.IZSkins_dbgN = (md.IZSkins_dbgN or 0) + 1
            debugLog(string.format("%s health now %s (update %d)", tostring(outfit), tostring(zombie:getHealth()),
                md.IZSkins_ticks))
        end
    end

    if data.isRunner and (md.IZSkins_ticks == 1 or md.IZSkins_ticks >= updateInterval) then
        zombie:setWalkType("sprint4")
        md.IZSkins_sprint = true
        markSprinterForPhunSprinters(zombie, md)
        if nightDebug and (md.IZSkins_dbgW or 0) < 4 then
            md.IZSkins_dbgW = (md.IZSkins_dbgW or 0) + 1
            local okWalk, walk = pcall(function() return zombie:getVariableString("zombieWalkType") end)
            debugLog(string.format("%s runner walk type set: engine now reads %s (world speed setting %s)",
                tostring(outfit), tostring(okWalk and walk or "?"), tostring(worldSpeed)))
        end
    end

    if md.IZSkins_ticks >= updateInterval then
        md.IZSkins_ticks = 0
    end
end

local function onHitZombie(zombie, wielder, bodyPart, weapon)
    if not zombie then return end
    local md = zombie:getModData()
    if isMarkedSpecialZed(zombie, md) then return end
    local outfit = zombie:getOutfitName()
    if not outfit then return end
    local data = skinData[outfit]
    if not data then
        if dlClimb and md.DLZ_t ~= nil then
            zombie:setCollidable(true)
            zombie:setVariable("ZombieClimbWallStarted", false)
            if zombie:isVariable("hitreaction", "ZombieClimbWallReactionSuccess") or zombie:isVariable("hitreaction", "ZombieClimbWallReactionFail") then
                zombie:setVariable("hitreaction", nil)
            end
        end
        return
    end

    if data.isClimber then
        zombie:setCollidable(true)
        zombie:setVariable("ZombieClimbWallStarted", false)
        if zombie:isVariable("hitreaction", "ZombieClimbWallReactionSuccess") or zombie:isVariable("hitreaction", "ZombieClimbWallReactionFail") then
            zombie:setVariable("hitreaction", nil)
        end
    end

    if data.noKnockdown and wielder and instanceof(wielder, "IsoPlayer") and wielder:isDoShove() then
        wielder:setCriticalHit(false)
    end
end

local function onZombieDead(zombie)
    if not zombie then return end
    local md = zombie:getModData()
    if nightDebug and md.IZSkins_hpKey then
        local okFire, fire = pcall(function() return zombie:isOnFire() end)
        debugLog(string.format("%s died: health %s, on fire %s", tostring(zombie:getOutfitName()),
            tostring(zombie:getHealth()), tostring(okFire and fire)))
    end

    if isALifeActor(zombie, md) then return end
    if not md.IZSkins_isExploder then return end
    local sq = zombie:getSquare()
    if not sq then return end
    triggerExplosion(sq:getX(), sq:getY(), sq:getZ())
end

local function onServerCommand(module, command, args)
    if module ~= "ZSExpanded" then return end
    if command == "Scream" then
        addSound(nil, args.x, args.y, args.z, screamerRadius, screamerVolume)
        playScreamSoundAt(args.x, args.y, args.z, args.voice)
    elseif command == "Explode" then

        playExplosionSoundAt(args.x, args.y, args.z)
        flashWithBang(args.x, args.y, args.z)
        delaySeconds(function()
            explodeWorldDamage(args.x, args.y, args.z, false)
        end, 2)
    end
end

Events.OnGameStart.Add(buildSkinData)
Events.EveryOneMinute.Add(buildSkinData)
Events.OnZombieUpdate.Add(onZombieUpdate)
Events.OnHitZombie.Add(onHitZombie)
Events.OnZombieDead.Add(onZombieDead)
Events.EveryOneMinute.Add(function() if not flashTicking then reapOrphans() end end)
Events.OnObjectCollide.Add(onObjectCollide)
Events.OnServerCommand.Add(onServerCommand)
