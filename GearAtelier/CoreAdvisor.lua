local _, NS = ...
local Advisor = {}
NS.Advisor = Advisor

-- VoidCore 1.0 keeps its namespace private. Read the live class cache and the
-- current character bank each time. A journal refresh can replace either one.
local refresh = "请在副本外使用 /vca refresh 更新掉落池"
local function secret(value)
    return issecretvalue and issecretvalue(value)
end

local function currentNumber(fn)
    if not fn then return end
    local ok, value = pcall(fn)
    if ok and not secret(value) and type(value) == "number" and value > 0 then
        return value
    end
end

-- Keep discovery separate from the small list of known upgrade tracks.
-- The display number alone repeats between expansions.
function Advisor.SeasonKey()
    local api = C_MythicPlus or {}
    local season = currentNumber(api.GetCurrentSeason)
    local display = currentNumber(api.GetCurrentUIDisplaySeason) or currentNumber(api.GetCurrentSeasonValues)
    if not season then
        local version=GetBuildInfo and GetBuildInfo()
        if version and version:match("^12%.1%.") and (not display or display==2) then season=18
        elseif version and version:match("^12%.2%.") and (not display or display==3) then season=19 end
    end
    return season,display or (season==18 and 2 or season==19 and 3 or nil)
end
function Advisor.MatchesSeason(sd)
    if not sd then return false end
    local season,display=Advisor.SeasonKey()
    if season and sd.season and season~=sd.season then return false end
    if display and sd.display and display~=sd.display then return false end
    return (season and sd.season and season==sd.season) or (display and display==sd.display) or false
end
local function known(sd,id,number)
    local season,display=Advisor.SeasonKey()
    return season==id and (not display or display==number) and (not sd or Advisor.MatchesSeason(sd))
end
function Advisor.IsSeasonTwo(sd)
    return known(sd,18,2)
end
function Advisor.IsSeasonThree(sd)
    return known(sd,19,3)
end

-- A stale journal selection can repeat an entire dungeon under other names.
-- Compare full pools without relying on order or sorting a borrowed table.
-- Shared drops or identical spec subsets are legitimate.
local function samePool(a, b)
    local seen = {}
    for _, id in ipairs(a) do seen[id] = true end
    for _, id in ipairs(b) do
        if not seen[id] then return false end
        seen[id] = nil
    end
    return not next(seen)
end

function Advisor.InvalidDungeons(sd)
    local pools = {}
    for _, id in ipairs(sd.dungeonInstanceIDs) do
        local dungeon = sd.dungeons[id]
        local all = dungeon and dungeon.all
        if all ~= nil then
            if type(all) ~= "table" then return true end
            for i = 1, #all do
                if type(all[i]) ~= "number" or all[i] <= 0 then return true end
            end
            if #all > 1 then
                for other, pool in pairs(pools) do
                    if id ~= other and #pool == #all and samePool(all, pool) then return true end
                end
                pools[id] = all
            end
        end
    end
    return false
end

local function borrowedSeason()
    local db = _G.VoidCoreDB
    if type(db) ~= "table" then return nil, "请启用 VoidCore（虚空核心）" end
    local _, _, classID = UnitClass("player")
    if secret(classID) or not classID then return nil, "等待角色数据" end
    local sd = type(db.ptrSeasons) == "table" and db.ptrSeasons[classID]
    if type(sd) ~= "table" or not sd.live or type(sd.dungeons) ~= "table"
        or type(sd.raids) ~= "table" or type(sd.dungeonInstanceIDs) ~= "table"
        or type(sd.instanceNames) ~= "table" then
        return nil, refresh
    end
    if not Advisor.MatchesSeason(sd)
        or (type(sd.cache) == "table" and sd.cache.class and sd.cache.class ~= classID) then
        return nil, "赛季缓存已过期，" .. refresh
    end
    return sd
end

-- Use the same read-only source for previews and roll probabilities. Never
-- replace a player's saved scan or VoidCore tables with the recovery data.
function Advisor.Season(unavailableMessage)
    local saved, invalid
    if NS.SeasonScan then saved, invalid = NS.SeasonScan.Saved() end
    if saved then return saved end
    local sd, reason = borrowedSeason()
    local recovery = NS.RecoverSeasonTwo and Advisor.IsSeasonTwo()
    if sd and not Advisor.InvalidDungeons(sd) then
        if not (recovery and sd.incomplete and not next(sd.raids)) then return sd end
    end
    if recovery then return NS.RecoverSeasonTwo() end
    if sd or invalid then return nil, "掉落数据异常，请在副本外点击「更新赛季装备」" end
    return nil, unavailableMessage or reason
end

-- Use VoidCore's two keystone banks and three separate raid difficulties.
-- These are targeting hints. Journal entries do not certify reward ilvl.
local modes = {
    dungeon = {
        hero = {{diff = 23, suffix = ":L", label = "10 层以下"}},
        myth = {{diff = 23, suffix = ":H", label = "10 层及以上"}},
    },
    raid = {
        hero = {{diff = 14, label = "普通团本"}},
        myth = {{diff = 15, label = "英雄团本"}, {diff = 16, label = "史诗团本"}},
    },
}

-- A tier piece is wearable, but only its armor-class token exists in the
-- journal and the per-character roll history.
function Advisor.TargetID(item)
    if item.kind == "tier" then return item.tokenID end
    return item.itemID
end

local function collectTargets(items)
    local groups = {}
    local season=Advisor.SeasonKey()
    for _, item in pairs(items or {}) do
        local kind = type(item) == "table" and item.kind
        local id, track = kind and item.sourceID, kind and item.track
        local target = kind and Advisor.TargetID(item)
        if kind == "tier" then kind = "raid" end
        if modes[kind] and modes[kind][track] and type(id) == "number" and type(target) == "number"
            and (not item.season or item.season==season) then
            local key = kind .. ":" .. id .. ":" .. track
            local group = groups[key]
            if not group then
                group = {kind = kind, id = id, track = track, wanted = {}, matched = {}}
                groups[key] = group
            end
            -- The same ID can represent a Heroic bonus roll (Myth 1–6)
            -- or the separate Myth 9/6 version. Keep the full denominator
            -- of each source pool and only restrict which targets can hit.
            local required=true
            if kind=="raid" and track=="myth" and (item.dropLevel or
                item.rank and NS.Loot and NS.Loot.IsDirectDrop and NS.Loot.IsDirectDrop(target,id)) then
                required=(item.rank==9 or not item.rank and item.ilvl==item.dropLevel) and 16 or 15
            end
            local prior=group.wanted[target]
            group.wanted[target]=(prior and prior~=required) or required
        end
    end
    return groups
end

-- A roll claimed on any loot spec is removed for all of the character's
-- specs. Spec 0 denotes a manual/legacy mark. Unsuffixed keys cover both tiers.
local function ownership(obtained, group, mode, specs)
    local kind = group.kind == "raid" and "RAID" or "MYTHIC_PLUS"
    local prefix = kind .. ":" .. group.id .. ":" .. mode.diff .. ":"
    local prefixes = {prefix .. "0:"}
    for _, spec in ipairs(specs) do prefixes[#prefixes + 1] = prefix .. spec.id .. ":" end
    local memo = {}
    return function(itemID)
        if memo[itemID] ~= nil then return memo[itemID] end
        for _, part in ipairs(prefixes) do
            local key = part .. itemID
            if obtained[key] or (mode.suffix ~= ":L" and obtained[key .. ":H"])
                or (mode.suffix ~= ":H" and obtained[key .. ":L"]) then
                memo[itemID] = true
                return true
            end
        end
        memo[itemID] = false
        return false
    end
end

local function evaluate(group, mode, spec, pool, claimed)
    local seen, matches = {}, {}
    local remaining = 0
    for _, id in ipairs(pool or {}) do
        -- VoidCore excludes this non-rollable encounter item from the pool.
        local excluded = group.kind == "raid" and group.id == 2895 and id == 270909
        if not excluded and not seen[id] then
            seen[id] = true
            local wanted=group.wanted[id]
            local eligible=wanted==true or wanted==mode.diff
            if eligible then group.matched[id] = true end
            if not claimed(id) then
                remaining = remaining + 1
                if eligible then matches[#matches + 1] = id end
            end
        end
    end
    if #matches == 0 then return end
    return {
        kind = group.kind, sourceID = group.id, track = group.track,
        difficulty = mode.diff, tier = mode.label,
        specID = spec.id, specName = spec.name, specIcon = spec.icon,
        hits = #matches, remaining = remaining, odds = #matches / remaining, itemIDs = matches,
    }
end

function Advisor.Rank(items, specID)
    if type(_G.VoidCoreDB) ~= "table" then return {}, "请启用 VoidCore（虚空核心）" end
    local sd, reason = Advisor.Season()
    if not sd then return {}, reason end
    local char = _G.VoidCoreCharDB
    if type(char) ~= "table" or type(char.obtained) ~= "table"
        or (char.ptrSeason and sd.season and char.ptrSeason ~= sd.season) then
        return {}, refresh
    end
    local groups = collectTargets(items)
    if not next(groups) then return {}, "从赛季掉落中选择目标装备" end
    local api, specs = C_SpecializationInfo or {}, {}
    local info = api.GetSpecializationInfo or GetSpecializationInfo
    local count = currentNumber(api.GetNumSpecializations or GetNumSpecializations)
    if not info or not count then return {}, "等待专精数据" end
    for i = 1, count do
        local id, name, _, icon = info(i)
        if secret(id) or secret(name) or secret(icon) or not id then return {}, "等待专精数据" end
        specs[#specs + 1] = {id = id, name = name, icon = icon}
    end
    local function better(a, b)
        if a.odds ~= b.odds then return a.odds > b.odds end
        if a.hits ~= b.hits then return a.hits > b.hits end
        if a.specID ~= b.specID then
            if a.specID == specID or b.specID == specID then return a.specID == specID end
            return a.specID < b.specID
        end
        if a.difficulty ~= b.difficulty then return a.difficulty < b.difficulty end
        if a.sourceID ~= b.sourceID then return a.sourceID < b.sourceID end
        return a.track < b.track
    end

    local rows, unknown = {}, false
    for _, group in pairs(groups) do
        local raid, id = group.kind == "raid", group.id
        local source = (raid and sd.raids or sd.dungeons)[id]
        local best
        if source and source.bySpec then
            for _, mode in ipairs(modes[group.kind][group.track]) do
                local pools = source.bySpec
                if raid then pools = pools[mode.diff] or mode.diff==16 and pools[233] end
                if pools then
                    local claimed = ownership(char.obtained, group, mode, specs)
                    for _, spec in ipairs(specs) do
                        local row = evaluate(group, mode, spec, pools[spec.id], claimed)
                        if row and (not best or better(row, best)) then best = row end
                    end
                end
            end
        end
        for target in pairs(group.wanted) do
            if not group.matched[target] then unknown = true end
        end
        if best then
            best.instanceName = sd.instanceNames[raid and source.instanceID or id]
            local names = raid and sd.raidEncounterCacheNames or sd.dungeonVoidcacheNames
            best.name = (names and names[id]) or best.instanceName or ("#" .. id)
            rows[#rows + 1] = best
        end
    end
    table.sort(rows, better)
    if #rows > 0 then return rows end
    if unknown then return rows, "未匹配到当前赛季掉落池" end
    return rows, "目标装备均已在对应档位获取"
end
