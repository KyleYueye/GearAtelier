local addonName, NS = ...
local Loot = {}
NS.Loot = Loot

-- Keep upgrade tags separate from journal discovery. In later seasons the
-- journal remains browsable even before a new track has been verified.
local s2 = {
    hero = {305,308,311,315,318,321,[8]=328},
    myth = {318,321,324,328,331,334,[8]=341,[9]=344},
}
local s3 = {
    hero = { 350, 354, 357, 360, 363, 367 },
    myth = { 363, 367, 370, 373, 376, 380, [9]=389 },
}
local base2,base3 = {hero=12841,myth=12849},{hero=12889,myth=12897}
local tierTags2 = {[5]={13690,13698},[10]={13691,13697},[1]={13692,13698,13696},
    [7]={13693,13698},[3]={13694,13697},[6]={13696},[9]={13696}}
local tierTags3 = {[5]={13916},[10]={13917},[1]={13918},[7]={13919},[3]={13920},[6]={13898},[9]={13898}}
local unknown={}
function Loot.Tracks()
    if NS.Advisor.IsSeasonTwo() then return s2 end
    if NS.Advisor.IsSeasonThree() then return s3 end
    return unknown
end
function Loot.CanAscend(slot)
    return Loot.Tracks()==s2 and (slot==2 or slot==13 or slot==14 or slot==16 or slot==17)
end

-- 71601: the 28 equippable records on bonus tree 6159, cross-checked
-- against JournalEncounterItem. Keep the Myth 9/6 drop separate from
-- the ordinary Myth upgrade track of the same item from a Heroic roll.
local myth389,myth344={},{}
-- S2 item-specific effects are independent of the upgrade bonus. Keep
-- them on both the Heroic roll and the Mythic version of the same item.
local raidEffects2={
    [268202]=13847,[271875]=13847,[268207]=13708,[271878]=13708,
    [268215]=13846,[271874]=13846,[271876]=13846,[268265]=13987,
}
-- S2: bonus tree 6108. Only wearable drops, no quest rewards or tokens.
for boss,ids in pairs({
    [2883]={268209,268211,268213,268222,268225,268231,268237,268243,268253,268255,268256,268259,270169,270173},
    [2895]={268202,268207,268215,268265,270168,270175,271092,271093,271874,271875,271876,271878},
}) do
    for _,id in ipairs(ids) do myth344[id]=boss end
end
for boss,ids in pairs({
    [2904]={284458},[2906]={290267},
    [2908]={282502,282516,282515,282509,282440,282459,282469,282489,282531,
            282524,282523,282530,282541,284590},
    [2909]={282497,282514,282506,282446,282453,282474,282491,282543,282537,
            282522,282539,282542},
}) do
    for _,id in ipairs(ids) do myth389[id]=boss end
end
function Loot.IsDirectDrop(id,boss)
    local pool=Loot.Tracks()
    local source=pool==s2 and myth344[id] or pool==s3 and myth389[id]
    return not not (source and (not boss or source==boss))
end

-- Worn and bag snapshots have a level, but need not have a preview rank.
-- They must retain their original kind and GUID when opening the picker.
function Loot.IsDirectItem(item)
    if not item or (item.season and item.season~=NS.Advisor.SeasonKey()) then return false end
    if (item.kind=="raid" or item.kind=="dungeon") and item.dropLevel then
        return item.ilvl==item.dropLevel and (not item.rank or item.rank==9)
    end
    if (item.kind~="raid" and item.kind~="equipped" and item.kind~="bag")
        or not Loot.IsDirectDrop(item.itemID,item.sourceID) then return false end
    if item.rank then return item.track=="myth" and item.rank==9 end
    return item.ilvl==Loot.Tracks().myth[9]
end

function Loot.Season()
    return NS.Advisor.Season(NS.SeasonScan and "点击顶部「更新赛季装备」读取掉落")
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
    if loc == "INVTYPE_WEAPONOFFHAND" then return slotID == 17 and dualWield[specID] == true end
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

local function positive(v)
    return readable(v) and type(v)=="number" and v>0
end

-- Inspect the exact difficulty link, never the sparse level of an item ID.
-- A cold link can be resolved on the next item data event.
local function journalLevel(id,link)
    if not readable(link) or type(link)~="string" or tonumber(link:match("item:(%d+)"))~=id then return end
    local level=itemLevels(link)
    if positive(level) then return level end
    local lineType=Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemLevel
    if lineType and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local ok,tip=pcall(C_TooltipInfo.GetHyperlink,link)
        if ok and readable(tip) and tip and readable(tip.lines) and type(tip.lines)=="table" then
            for _,line in ipairs(tip.lines) do
                if readable(line) and readable(line.type) and line.type==lineType then
                    if positive(line.actualItemLevel) then return line.actualItemLevel end
                    if positive(line.itemLevel) then return line.itemLevel end
                end
            end
        end
    end
    return nil,"loading"
end

-- The normal cap excludes exceptional drops. S2 ascension counts towards
-- the cap only on slots that support it. Future seasons may have no local
-- track table, in which case use only an explicit client upgrade limit.
function Loot.VerifiedDirectLink(id,source,link,kind,loc)
    if not source or not link then return end
    local level,status=journalLevel(id,link)
    if not level then return nil,nil,status end
    local tracks=Loot.Tracks()
    if tracks.myth then
        local known=tracks==s2 and myth344[id] or tracks==s3 and myth389[id]
        if known and (kind=="dungeon" or known~=source) then return end
        local cap=tracks.myth[6]
        if level<=cap then return end
        if tracks.myth[8] then
            loc=loc or select(4,C_Item.GetItemInfoInstant(id))
            if not loc or loc=="INVTYPE_WEAPON" or loc=="INVTYPE_TRINKET" or Loot.CanAscend(fixedSlot[loc]) then
                cap=tracks.myth[8]
            end
        end
        if level>cap then return link,level end
    elseif C_Item.GetItemUpgradeInfo then
        local ok,info=pcall(C_Item.GetItemUpgradeInfo,link)
        if ok and readable(info) and type(info)=="table" and
            ((positive(info.maxItemLevel) and level>info.maxItemLevel) or
             (positive(info.currentLevel) and positive(info.maxLevel) and info.currentLevel>info.maxLevel)) then
            return link,level
        end
    end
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
    local levels=Loot.Tracks()
    local firstBonus=levels==s2 and base2 or base3
    if not levels[track] or not levels[track][rank] then return nil,"mismatch" end
    if rank==8 and (kind=="tier" or not (loc=="INVTYPE_WEAPON" or loc=="INVTYPE_TRINKET" or
        Loot.CanAscend(fixedSlot[loc]))) then return nil,"mismatch" end
    if rank==9 then
        if not myth or kind~="raid" or not Loot.IsDirectDrop(id) then return nil,"mismatch" end
    end
    if rank==9 and levels==s3 then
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
    local target, bonus = levels[track][rank], rank==9 and 13848 or firstBonus[track] + rank - 1
    local context, tags
    if kind == "dungeon" then
        context = myth and 35 or 16
        local weapon = select(6, C_Item.GetItemInfoInstant(id)) == 2
        tags = { bonus, 13440, 6652, weapon and 12701 or 12699 }
    elseif kind == "tier" then
        context = levels==s2 and (myth and 6 or 5) or 163
        tags = { bonus, myth and 13335 or 13334 }
        local bySlot = levels==s2 and tierTags2 or tierTags3
        for _,tag in ipairs(bySlot[fixedSlot[loc]] or {}) do tags[#tags+1]=tag end
    else
        context = myth and 6 or 5
        tags = { bonus, myth and 13335 or 13334, 6652 }
    end
    local jewelry = loc == "INVTYPE_FINGER" or loc == "INVTYPE_NECK"
    if jewelry then tags[#tags + 1] = 13668 end
    local effect=levels==s2 and kind=="raid" and raidEffects2[id]
    if effect then tags[#tags+1]=effect end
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
    if effect then ptr[#ptr+1]=effect end
    local altContext = kind == "tier" and (myth and 6 or 5) or (kind == "dungeon" and 162 or 163)
    link = build(altContext, ptr)
    if itemLevels(link) == target then return link end
    if kind == "tier" or rank>6 then return nil, "mismatch" end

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
        if effect then alt[#alt+1]=effect end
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

local function hasHeroicVersion(boss,id)
    for _,item in ipairs(boss[15] or {}) do if item==id then return true end end
    for _,pool in pairs(boss.bySpec and boss.bySpec[15] or {}) do
        for _,item in ipairs(pool) do if item==id then return true end end
    end
    return false
end

-- Read the selected specialization's journal pool without changing loot spec,
-- the Encounter Journal or the other addon's cache.
function Loot.List(slotID, specID, track, rank, guideDifficulty, tab)
    local rows = {}
    local sd, reason = Loot.Season()
    if not sd then return rows, reason end
    local levels=Loot.Tracks()
    local journalOnly=levels==unknown
    local direct=not journalOnly and track=="myth" and rank==9
    local ilvl = levels[track] and levels[track][rank]
    if not journalOnly and not ilvl then return rows, "请选择英雄或神话等级" end
    local loading,mismatch,hasHigh,highLevel=false,false,false,nil
    local ctx=NS.Equipment.Context(specID)
    -- Keep the journal's actual roll pools intact. For weapon slots the
    -- full catalog can also contain a confirmed usable weapon that
    -- isn't tagged for this loot spec (e.g. an off-hand dagger).
    local function candidates(pool,all)
        if slotID<16 or not all then return pool end
        local seen,out={},nil
        for _,id in ipairs(pool or {}) do seen[id]=true end
        for _,id in ipairs(all) do
            if not seen[id] then
                local _,_,_,loc=C_Item.GetItemInfoInstant(id)
                if not loc then
                    request(id)
                    loading=true
                elseif Loot.Fits(loc,slotID,specID) then
                    local ok,_,confirmed=NS.Equipment.Check({itemID=id},slotID,specID,ctx)
                    if ok==nil then loading=true end
                    if ok and confirmed then
                        if not out then
                            out={}
                            for _,v in ipairs(pool or {}) do out[#out+1]=v end
                        end
                        out[#out+1]=id
                        seen[id]=true
                    end
                end
            end
        end
        return out or pool
    end
    -- De-duplicate within one source only. Other bosses can legitimately
    -- drop the same item and count as separate roll targets.
    local collected = {dungeon={}, raid={}}
    local function collect(pool, kind, sourceID, source, raidName, links, mythic)
        if (tab and tab~=kind) or not pool or collected[kind][sourceID] then return end
        collected[kind][sourceID] = true
        local seen = {}
        for _, id in ipairs(pool) do
            local _, _, _, loc, icon = C_Item.GetItemInfoInstant(id)
            if not loc then
                request(id)
                loading = true
            elseif not seen[id] and Loot.Fits(loc, slotID, specID) and (not direct or mythic) then
                seen[id] = true
                local ok=NS.Equipment.Check({itemID=id},slotID,specID,ctx)
                if ok==nil then
                    loading=true
                elseif ok then
                    local raw=links and links[id]
                    local isMythic=mythic==true or type(mythic)=="table" and mythic[id]
                    local known=isMythic and track=="myth" and kind=="raid" and Loot.IsDirectDrop(id,sourceID)
                    local dropLink,dropLevel,state
                    if isMythic and (journalOnly or track=="myth") and raw then
                        dropLink,dropLevel,state=Loot.VerifiedDirectLink(id,sourceID,raw,kind,loc)
                        if state=="loading" then request(id) end
                    end
                    if known and not dropLink then
                        dropLevel=levels.myth[9]
                        dropLink,state=preview(id,loc,kind,specID,"myth",9)
                    end
                    if dropLevel and not journalOnly then
                        hasHigh=true
                        if not highLevel then highLevel=dropLevel
                        elseif highLevel~=dropLevel then highLevel=0 end
                    end
                    local name = C_Item.GetItemInfo(id)
                    if not name then
                        request(id)
                        loading = true
                    else
                        local function makeRow(link,level,index)
                            return {
                                itemID = id, name = name, icon = icon, equipLoc = loc,
                                kind = kind, sourceID = sourceID, source = source or ("#" .. sourceID),
                                raidName = raidName, specID = specID,
                                link=link,track=not journalOnly and track or nil,rank=index,
                                ilvl=level,season=sd.season,dropLevel=dropLevel,journalOnly=journalOnly,
                            }
                        end
                        local row,status
                        if journalOnly then
                            if type(raw)~="string" or tonumber(raw:match("item:(%d+)"))~=id then raw=nil end
                            row=makeRow(raw,dropLevel or journalLevel(id,raw),nil)
                        else
                            -- Actual future drops may have many different levels.
                            -- Never invent an upgrade rank or modify a journal link.
                            local variant=dropLink and makeRow(dropLink,dropLevel,
                                known and dropLevel==levels.myth[9] and 9 or nil)
                            -- Don't advertise a Heroic roll for a new Mythic-only item.
                            if not direct and (not variant or known or kind~="raid" or hasHeroicVersion(sd.raids[sourceID],id)) then
                                local link
                                link,status=preview(id,loc,kind,specID,track,rank)
                                if link then
                                    row=makeRow(link,ilvl,rank)
                                    row.direct=variant
                                end
                            elseif known then status=state end
                            if not row then row=variant end
                        end
                        if row then rows[#rows+1]=row end
                        if status=="loading" or state=="loading" then
                            request(id)
                            if not row or not row.ilvl then loading=true end
                        elseif status=="mismatch" and not row then
                            mismatch=true
                        end
                    end
                end
            end
        end
    end
    for _, id in ipairs(sd.dungeonInstanceIDs) do
        local entry = sd.dungeons[id]
        if entry and (not direct or entry.links) then
            collect(candidates(entry.bySpec and entry.bySpec[specID],entry.all), "dungeon", id, sd.instanceNames[id],nil,entry.links,true)
        end
    end
    local difficulty = track == "myth" and 16 or 15
    if journalOnly then difficulty=guideDifficulty end
    for id, boss in pairs(sd.raids) do
        local byDiff=boss.bySpec
        local mergedLinks,mergedMyth
        local selected=difficulty
        local function forDifficulty(diff)
            local pools=byDiff and byDiff[diff]
            return candidates(pools and pools[specID],boss[diff])
        end
        local pool=forDifficulty(difficulty)
        -- Some single-boss raids use a different Mythic difficulty.
        -- Borrow IDs for previews only, never create a missing roll pool.
        if journalOnly and not difficulty then
            local seen={}
            pool,mergedLinks,mergedMyth={},{},{}
            for _,diff in ipairs({16,233,15,14}) do
                local links=boss.linksByDiff and boss.linksByDiff[diff]
                for _,item in ipairs(forDifficulty(diff) or {}) do
                    if not seen[item] then pool[#pool+1]=item;seen[item]=true end
                    if links and links[item] and not mergedLinks[item] then
                        mergedLinks[item]=links[item]
                        mergedMyth[item]=diff==16 or diff==233
                    end
                end
            end
        elseif journalOnly and difficulty==16 and not pool then
            pool,selected=forDifficulty(233),233
        elseif not journalOnly and track=="myth" and (byDiff and byDiff[233] or boss.instanceID==1328 or boss.instanceID==1317 or boss.instanceID==1324) then
            for _,diff in ipairs({233,16,15}) do
                local candidate=forDifficulty(diff)
                if candidate and #candidate>0 then pool,selected=candidate,diff;break end
            end
        end
        if pool then
            local name = sd.raidEncounterCacheNames and sd.raidEncounterCacheNames[id]
            collect(pool,"raid",id,name,sd.instanceNames[boss.instanceID],mergedLinks or boss.linksByDiff and boss.linksByDiff[selected],
                mergedMyth or selected==16 or selected==233)
        end
    end
    table.sort(rows, order)
    if loading then return rows, "正在读取物品数据…",hasHigh,highLevel end
    if mismatch then return rows, "已隐藏装等无法核实的物品",hasHigh,highLevel end
    return rows,nil,hasHigh,highLevel
end

-- Change only the upgrade bonus in an owned item. All enchant, gem, socket
-- and modifier fields survive, even when a modifier has the same numeric ID.
local function rerank(item, track, rank)
    local levels=Loot.Tracks()
    local firstBonus=levels==s2 and base2 or base3
    local capBonus=levels==s2 and 13848 or 13955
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
        if b==capBonus and Loot.IsDirectDrop(item.itemID) then
            if index then return end
            index,original=i,levels.myth[9]
        end
        if Loot.IsDirectDrop(item.itemID) and (b==13334 or b==13335) then
            fields[i]=track=="myth" and 13335 or 13334
        end
        for key, start in pairs(firstBonus) do
            if b and b>=start and b<=start+7 and levels[key][b-start+1] then
                if index then return end
                index, original = i, levels[key][b - start + 1]
            end
        end
    end
    if not index or itemLevels(raw) ~= original then return end
    fields[index] = rank==9 and capBonus or firstBonus[track] + rank - 1
    return table.concat(fields, ":")
end

local function sourceDrop(item)
    if not item.sourceID or (item.kind~="raid" and item.kind~="dungeon") then return end
    local sd=Loot.Season()
    local raid=item.kind=="raid"
    local entry=sd and (raid and sd.raids or sd.dungeons)[item.sourceID]
    local function checked(link)
        return Loot.VerifiedDirectLink(item.itemID,item.sourceID,link,item.kind,item.equipLoc)
    end
    if entry then
        if raid then
            for _,d in ipairs({233,16}) do
                local links=entry.linksByDiff and entry.linksByDiff[d]
                local link,level=checked(links and links[item.itemID])
                if link then return link,level end
            end
        elseif entry.links then
            local link,level=checked(entry.links[item.itemID])
            if link then return link,level end
        end
    end
    if Loot.IsDirectItem(item) then return checked(item.link) end
end

function Loot.Upgrade(item, track, rank, specID)
    local levels=Loot.Tracks()
    if levels==unknown then return nil,"本赛季仅显示冒险指南装等" end
    if item and item.season and item.season~=NS.Advisor.SeasonKey() then return nil,"请重新选择本赛季装备" end
    if item and NS.Fabled and NS.Fabled.IsItem(item.itemID) then return nil,"异闻装备装等固定" end
    if item and item.kind=="craft" then return nil,"请到制造页调整纹章、品质和公函" end
    local special=item and track=="myth" and (item.kind=="raid" or item.kind=="bag" or item.kind=="equipped")
        and Loot.IsDirectDrop(item.itemID,item.sourceID)
    local ilvl = levels[track] and levels[track][rank]
    local link
    if rank==9 then
        if not item or track~="myth" then return nil,"当前装备没有该装等" end
        local actual
        link,actual=sourceDrop(item)
        if link then
            ilvl=actual
            if not special or actual~=levels.myth[9] then rank=nil end
        elseif not special then return nil,"当前装备没有该装等" end
    elseif item and item.kind=="raid" and item.dropLevel and not special and track=="myth" then
        local sd=Loot.Season()
        local boss=sd and sd.raids[item.sourceID]
        if not boss or not hasHeroicVersion(boss,item.itemID) then return nil,"未查到该装备的英雄掉落版本" end
    end
    if rank==8 and item and not (item.equipLoc=="INVTYPE_WEAPON" or item.equipLoc=="INVTYPE_TRINKET"
        or Loot.CanAscend(fixedSlot[item.equipLoc])) then return nil,"该部位不可强化" end
    if not item or not ilvl then return nil, "请选择装备和等级" end
    specID = specID or item.specID
    if not link then
        if (item.kind == "raid" or item.kind == "dungeon" or item.kind == "tier") and specID then
            link=preview(item.itemID, item.equipLoc, item.kind, specID, track, rank)
        else
            link = rerank(item, track, rank)
        end
        if not link or itemLevels(link) ~= ilvl then
            return nil, "仅支持可核实装等的本季英雄、神话装备"
        end
    end
    local copy = {}
    for k, v in pairs(item) do if k~="direct" then copy[k] = v end end
    copy.specID = specID
    if not rank or rank==9 then copy.dropLevel=ilvl end
    copy.link, copy.track, copy.rank, copy.ilvl = link, track, rank, ilvl
    return copy
end
