include("sh_giftwrap_utils.lua")
local utils = GW_Utils
local dbg   = GW_DBG

-- TODO: menu to update rule probs & parameters!

-- Rule Function Defs
local function PlaceXmasTreeInWorld()
    local treeWidth = 35
    local lookUpDist = 60

    local mins = Vector(-treeWidth, -treeWidth, 0)
    local maxs = Vector(treeWidth,   treeWidth, lookUpDist)

    local randomSpawns = table.Copy(GW_DryWepAmmoSpawns)
    table.Shuffle(randomSpawns)

    for _, spawn in ipairs(randomSpawns) do
        local spawnPos = spawn.pos + Vector(0, 0, 30)
        local lookUpPos = spawnPos + Vector(0, 0, lookUpDist)
        local lookDownPos = spawnPos - Vector(0, 0, 50)

        -- ensure no world geometry blocks it
        local hullTrace = util.TraceHull({
            start  = spawnPos, endpos = lookUpPos,
            mins = mins, maxs = maxs,
            mask = MASK_SOLID_BRUSHONLY
        })

        -- ensure it rests on world geometry (& not prop)
        lineTrace = util.TraceLine({
            start = spawnPos, endpos = lookDownPos,
            mask = MASK_SOLID,
            filter = function(ent)
                return ent.Base ~= "base_ammo_ttt" and not ent:IsWeapon()
            end
        })

        local valid = not hullTrace.Hit and lineTrace.HitWorld

        -- debug vision
        if GW_DBG.Cvar:GetBool() then
            local showTime = 20
            local col = valid and dbg.Green or dbg.Red

            debugoverlay.SweptBox(
                spawnPos, lookUpPos,
                mins, maxs, angle_zero,
                showTime, col
            )
        end

        if valid then
            dbg.Log("XMAS Tree: Placed in world!")
            local tree = ents.Create("prop_dynamic")
            tree:SetModel(XMAS_TREE_MODEL)
            tree:SetPos(lineTrace.HitPos)
            tree:SetAngles(Angle(0, math.random(0, 360), 0))
            tree:SetSolid(SOLID_VPHYSICS)
            tree:SetCollisionGroup(COLLISION_GROUP_NONE)
            tree:Spawn()
            tree:Activate()

            return tree
        end
    end

    dbg.Log("XMAS Tree: Unable to find place for the tree.")
end

function GetAroundTreePos(treePos, angle)
    local distance = math.random(55, 60)
    local presentPos = treePos + Vector(math.cos(angle) * distance, math.sin(angle) * distance, 0)

    -- trace down to find ground for gift
    local tr = util.TraceLine({
        start  = presentPos + Vector(0, 0, 50),
        endpos = presentPos - Vector(0, 0, 100),
    })

    return tr.HitPos
end

local function PlaceGiftsAroundTree(tree, cnt)
    local newGifts = {}
    local treePos = tree:GetPos()

    for i = 1, cnt do
        local overPrevious = (math.random() < 0.2 and -1 or 0)
        local angle = math.rad(((i + overPrevious) / cnt) * 360)
        local placePos = GetAroundTreePos(treePos, angle)

        local newGift = SpawnRandomGift(placePos + Vector(0, 0, overPrevious and 150 or 75), angle)
        table.insert(newGifts, newGift)
    end

    return newGifts
end

local function PlaceGiftsUnderTree(tree)
    local giftCnt = math.random(1, math.Round(1.84 + 0.16 * #utils.GetLivingPlayerPool()))
    dbg.Log(" -> Placing random number of untargeted gifts; cnt: "..giftCnt)

    return PlaceGiftsAroundTree(tree, giftCnt)
end

local function PlaceGiftsUnderTreeForAll(tree)
    local livingPlayers = utils.GetLivingPlayerPool()
    local giftCnt = #livingPlayers
    dbg.Log(" -> Placing gifts for everyone; cnt: "..giftCnt)

    -- mark giftees
    local gifts = PlaceGiftsAroundTree(tree, giftCnt)
    if math.random() < 0.85 then
        for i, player in ipairs(livingPlayers) do
            gifts[i]:SetGiftee(player)
        end
    end

    if giftCnt >= 5 then -- play attract noise
        timer.Simple(0.8, function()
            if IsValid(tree) then
                --TODO: this seems not to work in local testing? does it work on servers?
                tree:EmitSound(utils.GetBellSFX(), 180, math.random(95, 105), 100)
            end
        end)
    end

    return gifts
end


local whitelist = { "goober", "cirno_fumo", "bouncy_ball", "explosive_barrel", "fan", "fortnite", "giftwrap", "giftwrap_item", "glue_trap", "glue_trap_item", "groovitron", "jarate", "jarate_item", "poison_station_v2", "pog", "teleport_grenade", "skeleton", "prisoner_pod", "airboat_seat", "jeep_seat", "cigarette", "extinguisher", "teleporter", "amaterasu", "glider" }
local blacklist = { "car_wreck", "computer", "super_smoke", "airboat", "buggy", "bb_launcher", "freeze_gun", "minifier", "p90", "railgun", "rocket_jumper", "ump_prototype", "radar" }

local whitelistDict = {}
for _, s in ipairs(whitelist) do
    whitelistDict[s] = true
end
local blacklistDict = {}
for _, s in ipairs(blacklist) do
    blacklistDict[s] = true
end

local function SetSharedSpecialGift(gifts)
    local tries = 15
    local livingPlayers = utils.GetLivingPlayerPool()
    local randomGiftData = GetRandomGiftData(livingPlayers[math.random(1, #livingPlayers)], 25, tries)

    local specialLabel

    for _, data in ipairs(randomGiftData) do
        local label = data.label

        if not blacklistDict[label] then
            local giftData = data.data
            local inWhitelist = whitelistDict[label] or giftData.category == GiftCategory.NPC

            if inWhitelist or (giftData.factor_quality > -5 and giftData.factor_rarity > 2) then
                specialLabel = label
                break
            end
        end
    end

    -- make all tree gifts use this label
    if specialLabel then
        dbg.Log(" -> Special gift for everyone: "..specialLabel)
        for _, gift in ipairs(gifts) do
            gift:SetCachedDataLabel(specialLabel)
            gift:UpdateScale()
        end

    else
        dbg.Log(" -> Special gift for everyone: no valid gift found in "..tries.." tries")
    end

    return specialLabel
end





-- Rule Logic
local rules = {
    xmas_tree = {
        fn = PlaceXmasTreeInWorld,
        desc = "Place a Christmas Tree somewhere in the world.",
        subrules = {
            basic_spawn       = { fn = PlaceGiftsUnderTree, desc = "Spawn a few presents under the Tree." },
            playercount_spawn = { fn = PlaceGiftsUnderTreeForAll, desc = "Spawn a present for every terrorist under the Tree.",
                subrules = {
                    all_same_special = { pDef = 0.35, fn = SetSharedSpecialGift, desc = "Force all spawned gifts to contain the same special contents." }
                }
            },
        },
    }
}

local function datetime(month, day, hour)
    return ((month * 32 + day) * 24 + hour) * 60
end

-- rules w/ probabilities
local rulesets = {
    xmas_light = { ["xmas_tree"] = 0.9, ["basic_spawn"] = 0.8,  ["playercount_spawn"] = 0.2 },
    xmas_high  = { ["xmas_tree"] = 1,   ["basic_spawn"] = 0.85, ["playercount_spawn"] = 0.7 },
    xmas_day   = { ["xmas_tree"] = 1,   ["basic_spawn"] = 0.9,  ["playercount_spawn"] = 0.95 },
}

local events = {
    christmas_season_pre  = { from = datetime(12, 1, 8),  to = datetime(12, 22, 8), ruleset = rulesets.xmas_light },
    christmas_week_pre    = { from = datetime(12, 22, 8), to = datetime(12, 25, 0), ruleset = rulesets.xmas_high  },
    christmas_day         = { from = datetime(12, 25, 0), to = datetime(12, 26, 8), ruleset = rulesets.xmas_day   },
    christmas_week_post   = { from = datetime(12, 26, 8), to = datetime(12, 28, 8), ruleset = rulesets.xmas_high  },
    christmas_season_post = { from = datetime(12, 28, 8), to = datetime(1, 11, 8),  ruleset = rulesets.xmas_light },
}

local function ProcessRule(event, rule, prevRet)
    local ret = rule.fn(prevRet)
    if not rule.subrules then return end

    for srName, subrule in pairs(rule.subrules) do
        local p = event.ruleset[srName] or subrule.pDef

        if p and math.random() < p then
            dbg.Log("Running subrule "..srName.."...")
            ProcessRule(event, subrule, ret)
        end
    end
end

function ApplyEventRules()
    local t = os.date("*t", os.time() + (TIMEZONE_OFFSET_HOURS:GetFloat() * 3600))
    local now = datetime(t.month, t.day, t.hour)
    local eventsActive = false

    for eventName, event in pairs(events) do
        local from, to = event.from, event.to
        local active = false

        if from <= to then
            active = now >= from and now < to
        else -- handle New Years crossover events
            active = now >= from or now < to
        end

        if active then
            dbg.Log("Round start: Event "..eventName.. " is active.")
            eventsActive = true

            for ruleName, p in pairs(event.ruleset) do
                if rules[ruleName] and p and math.random() < p then
                    dbg.Log("Running core rule "..ruleName.."...")
                    ProcessRule(event, rules[ruleName])
                end
            end
        end
    end

    if not eventsActive then
        dbg.Log("Round start: No events active.")
    end
end