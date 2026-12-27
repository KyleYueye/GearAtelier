local addonName, NS = ...
local Loot = {}
NS.Loot = Loot

-- Midnight S3 (XPTR 12.2). A rank is not determined by its item level:
-- Hero 5 and Myth 1 share an ilvl but use different upgrade bonus IDs.
local levels = {
    hero = { 350, 354, 357, 360, 363, 367 },
    myth = { 363, 367, 370, 373, 376, 380 },
}
local firstBonus = { hero = 12889, myth = 12897 }
local tierSlotBonus = {[5]=13916,[10]=13917,[1]=13918,[7]=13919,[3]=13920,[6]=13898,[9]=13898}

-- 71601: the 28 equippable records on bonus tree 6159, cross-checked
-- against JournalEncounterItem. Keep the Myth 9/6 drop separate from
-- the ordinary Myth upgrade track of the same item from a Heroic roll.
local myth389={}
for boss,ids in pairs({
    [2904]={284458},[2906]={290267},
    [2908]={282502,282516,282515,282509,282440,282459,282469,282489,282531,
            282524,282523,282530,282541,284590},
    [2909]={282497,282514,282506,282446,282453,282474,282491,282543,282537,
            282522,282539,282542},
}) do
    for _,id in ipairs(ids) do myth389[id]=boss end
end
function Loot.IsMyth389(id,boss)
    return myth389[id]~=nil and (not boss or myth389[id]==boss)
end

function Loot.Tracks()
    return levels
end

function Loot.Season()
    local saved=NS.SeasonScan and NS.SeasonScan.Saved()
    if saved then return saved end
    local sd,why=NS.Advisor.Season()
    if sd then return sd end
    if NS.SeasonScan then return nil,"点击顶部「更新赛季装备」读取掉落" end
    return nil,why
end

local fixedSlot = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3,
    INVTYPE_CHEST = 5, INVTYPE_ROBE = 5, INVTYPE_WAIST = 6,
    INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10,
    INVTYPE_CLOAK = 15, INVTYPE_WEAPONMAINHAND = 16, INVTYPE_RANGED = 16,
    INVTYPE_RANGEDRIGHT = 16, INVTYPE_HOLDABLE = 17, INVTYPE_SHIELD = 17,
    INVTYPE_WEAPONOFFHAND = 17,
}
local dualWield = {
    [72] = true, [251] = true, [255] = true, [259] = true, [260] = true,
    [261] = true, [263] = true, [268] = true, [269] = true, [577] = true,
    [581] = true, [1480] = true,
}

function Loot.Fits(loc, slotID, specID)
    if loc == "INVTYPE_FINGER" then return slotID == 11 or slotID == 12 end
    if loc == "INVTYPE_TRINKET" then return slotID == 13 or slotID == 14 end
    if loc == "INVTYPE_WEAPON" then return slotID == 16 or (slotID == 17 and dualWield[specID] == true) end
    if loc == "INVTYPE_2HWEAPON" then return slotID == 16 or (slotID == 17 and specID == 72) end
    return slotID ~= nil and fixedSlot[loc] == slotID
end

local function readable(value)
    return not issecretvalue or not issecretvalue(value)
end

local function itemLevels(ref)
    local ok, actual, _, base = pcall(C_Item.GetDetailedItemLevelInfo, ref)
    if ok and readable(actual) and readable(base) then return actual, base end
end

-- Avoid an ITEM_DATA_LOAD_RESULT refresh starting another immediate request.
local lastRequest = {}
local function request(id)
    if not C_Item.RequestLoadItemDataByID then return end
    local now = GetTime()
    if lastRequest[id] and now - lastRequest[id] < 5 then return end
    lastRequest[id] = now
    C_Item.RequestLoadItemDataByID(id)
end
Loot.Request = request

local function preview(id, loc, kind, specID, track, rank)
    local myth = track == "myth"
    if rank==9 then
        if not myth or kind~="raid" or not myth389[id] then return nil,"mismatch" end
        local jewelry=loc=="INVTYPE_FINGER" or loc=="INVTYPE_NECK"
        local pos=fixedSlot[loc]
        local armor=pos and (pos<=10 or pos==15)
        local marked=pos==1 or pos==6
        local extra=jewelry and "13668:" or marked and "13898:13974:" or armor and "13974:" or ""
        -- Match PTR vendor links while omitting the random tertiary roll.
        local link=("item:%d::::::::%d:%d::163:%d:6652:%s13335:13955:1:28:%d:::::"):format(
            id,UnitLevel("player"),specID,marked and 5 or extra=="" and 3 or 4,extra,loc=="INVTYPE_TRINKET" and 883 or 483)
        local level=itemLevels(link)
        if level==389 then return link end
        if not level or level==0 then return nil,"loading" end
        return nil,"mismatch"
    end
    if not levels[track] or not levels[track][rank] then return nil,"mismatch" end
    local target, bonus = levels[track][rank], firstBonus[track] + rank - 1
    local context, tags
    if kind == "dungeon" then
        context = myth and 35 or 16
        local weapon = select(6, C_Item.GetItemInfoInstant(id)) == 2
        tags = { bonus, 13440, 6652, weapon and 12701 or 12699 }
    elseif kind == "tier" then
        -- Same slot tags as the XPTR vendor. Do not grant random tertiary stats.
        context = 163
        tags = { bonus, myth and 13335 or 13334 }
        local slotTag = tierSlotBonus[fixedSlot[loc]]
        if slotTag then tags[#tags+1] = slotTag end
    else
        context = myth and 6 or 5
        tags = { bonus, myth and 13335 or 13334, 6652 }
    end
    local jewelry = loc == "INVTYPE_FINGER" or loc == "INVTYPE_NECK"
    if jewelry then tags[#tags + 1] = 13668 end
    local function build(ctx, ids)
        return string.format("item:%d::::::::%d:%d::%s:%d:%s::::::",
            id, UnitLevel("player"), specID, ctx, #ids, table.concat(ids, ":"))
    end
    local link = build(context, tags)
    local actual = itemLevels(link)
    if actual == target then return link end
    if not actual or actual == 0 then return nil, "loading" end

    -- The PTR vendors can use different contexts for the same seasonal items.
    -- Try their shorter, independent set of tags before a base level offset.
    local ptr = {bonus, kind == "dungeon" and 13440 or (myth and 13335 or 13334)}
    if jewelry then ptr[#ptr + 1] = 13668 end
    local altContext = kind == "tier" and (myth and 6 or 5) or (kind == "dungeon" and 162 or 163)
    link = build(altContext, ptr)
    if itemLevels(link) == target then return link end
    if kind == "tier" then return nil, "mismatch" end

    -- Some older dungeon items need an explicit adjustment from their sparse
    -- base level. Only use the alternate link if the client confirms it.
    local _, base = itemLevels(id)
    if base then
        local diff = target - base
        local alt = { bonus, 1674 }
        if diff >= -100 and diff <= 200 and diff ~= 0 then
            alt[#alt + 1] = 1472 + diff
        elseif diff > 200 and diff <= 400 then
            alt[#alt + 1] = 2929 + diff
        end
        if jewelry then alt[#alt + 1] = 13668 end
        link = build("", alt)
        if itemLevels(link) == target then return link end
    end
    return nil, "mismatch"
end
Loot.Preview = preview

local function order(a, b)
    if a.kind ~= b.kind then return a.kind < b.kind end
    if a.sourceID ~= b.sourceID then return a.sourceID < b.sourceID end
    return a.itemID < b.itemID
end

-- Read the selected specialization's journal pool without changing loot spec,
-- the Encounter Journal or the other addon's cache.
function Loot.List(slotID, specID, track, rank)
    local rows = {}
    local sd, reason = Loot.Season()
    if not sd then return rows, reason end
    if not NS.Advisor.IsSeasonThree(sd) then
        return rows, "装等表仅适用于 12.2 第 3 赛季"
    end
    local direct=track=="myth" and rank==9
    local ilvl = direct and 389 or levels[track] and levels[track][rank]
    if not ilvl then return rows, "请选择英雄或神话等级" end
    local loading, mismatch,hasHigh = false, false,false
    local function collect(pool, kind, sourceID, source, raidName)
        for _, id in ipairs(pool or {}) do
            local _, _, _, loc, icon = C_Item.GetItemInfoInstant(id)
            if not loc then
                request(id)
                loading = true
            elseif Loot.Fits(loc, slotID, specID) and (not direct or
                    (kind=="raid" and Loot.IsMyth389(id,sourceID))) then
                if track=="myth" and kind=="raid" and Loot.IsMyth389(id,sourceID) then hasHigh=true end
                local name = C_Item.GetItemInfo(id)
                if not name then
                    request(id)
                    loading = true
                else
                    local link, status = preview(id, loc, kind, specID, track, rank)
                    if link then
                        rows[#rows + 1] = {
                            itemID = id, name = name, icon = icon, equipLoc = loc,
                            kind = kind, sourceID = sourceID, source = source or ("#" .. sourceID),
                            raidName = raidName, specID = specID,
                            link = link, track = track, rank = rank, ilvl = ilvl,
                        }
                    elseif status == "loading" then
                        request(id)
                        loading = true
                    else
                        mismatch = true
                    end
                end
            end
        end
    end
    for _, id in ipairs(sd.dungeonInstanceIDs) do
        local entry = sd.dungeons[id]
        if not direct and entry and entry.bySpec then
            collect(entry.bySpec[specID], "dungeon", id, sd.instanceNames[id])
        end
    end
    local difficulty = track == "myth" and 16 or 15
    for id, boss in pairs(sd.raids) do
        local byDiff=boss.bySpec
        local pool=byDiff and byDiff[difficulty] and byDiff[difficulty][specID]
        -- Map 3086 uses difficulty 233 (flex Mythic), fallback 15.
        -- Some VoidCore versions only scan 14, 15 and 16.
        -- Borrow IDs only; never change VoidCore's roll or ownership tables.
        if track=="myth" and id==2910 and boss.instanceID==1328 and byDiff then
            for _,diff in ipairs({233,16,15}) do
                local candidate=byDiff[diff] and byDiff[diff][specID]
                if candidate and #candidate>0 then pool=candidate;break end
            end
        end
        if pool then
            local name = sd.raidEncounterCacheNames and sd.raidEncounterCacheNames[id]
            collect(pool, "raid", id, name, sd.instanceNames[boss.instanceID])
        end
    end
    table.sort(rows, order)
    if loading then return rows, "正在读取物品数据…",hasHigh end
    if mismatch then return rows, "已隐藏装等无法核实的物品",hasHigh end
    return rows,nil,hasHigh
end

-- Change only the upgrade bonus in an owned item. All enchant, gem, socket
-- and modifier fields survive, even when a modifier has the same numeric ID.
local function rerank(item, track, rank)
    if not readable(item.link) or type(item.link) ~= "string" then return end
    local raw = item.link:match("(item:%d+[^|]*)")
    if not raw then return end
    local fields = {}
    for field in (raw .. ":"):gmatch("([^:]*):") do fields[#fields + 1] = field end
    local count = tonumber(fields[14])
    if tonumber(fields[2]) ~= item.itemID or not count or count < 1 or count > #fields - 14 then return end
    local index, original
    for i = 15, 14 + count do
        local b = tonumber(fields[i])
        if b==13955 and myth389[item.itemID] then
            if index then return end
            index,original=i,389
        end
        if myth389[item.itemID] and (b==13334 or b==13335) then
            fields[i]=track=="myth" and 13335 or 13334
        end
        for key, start in pairs(firstBonus) do
            if b and b >= start and b < start + #levels[key] then
                if index then return end
                index, original = i, levels[key][b - start + 1]
            end
        end
    end
    if not index or itemLevels(raw) ~= original then return end
    fields[index] = rank==9 and 13955 or firstBonus[track] + rank - 1
    return table.concat(fields, ":")
end

function Loot.Upgrade(item, track, rank)
    if item and NS.Fabled and NS.Fabled.IsItem(item.itemID) then return nil,"异闻装备装等固定" end
    if item and item.kind=="craft" then return nil,"请到制造页调整纹章、品质和公函" end
    local special=item and track=="myth" and (item.kind=="raid" or item.kind=="bag" or item.kind=="equipped")
        and Loot.IsMyth389(item.itemID,item.sourceID)
    local ilvl = levels[track] and levels[track][rank]
    if special and rank==9 then ilvl=389 end
    if not item or not ilvl then return nil, "请选择装备和等级" end
    local link
    if (item.kind == "raid" or item.kind == "dungeon" or item.kind == "tier") and item.specID then
        link = preview(item.itemID, item.equipLoc, item.kind, item.specID, track, rank)
    else
        link = rerank(item, track, rank)
    end
    if not link or itemLevels(link) ~= ilvl then
        return nil, "仅支持可核实装等的本季英雄、神话装备"
    end
    local copy = {}
    for k, v in pairs(item) do copy[k] = v end
    copy.link, copy.track, copy.rank, copy.ilvl = link, track, rank, ilvl
    return copy
end
