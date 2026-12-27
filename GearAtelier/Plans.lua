local _, NS = ...
local P = {}
NS.Plans = P

P.slots = {1, 2, 3, 15, 5, 9, 10, 16, 6, 7, 8, 11, 12, 13, 14, 17}
P.names = {
    [1]="头部", [2]="颈部", [3]="肩部", [15]="披风", [5]="胸部", [9]="手腕", [10]="手部",
    [6]="腰部", [7]="腿部", [8]="脚部", [11]="戒指 1", [12]="戒指 2",
    [13]="饰品 1", [14]="饰品 2", [16]="主手", [17]="副手",
}
P.tokens = {
    [1]="HeadSlot", [2]="NeckSlot", [3]="ShoulderSlot", [15]="BackSlot", [5]="ChestSlot",
    [9]="WristSlot", [10]="HandsSlot", [6]="WaistSlot", [7]="LegsSlot", [8]="FeetSlot",
    [11]="Finger0Slot", [12]="Finger1Slot", [13]="Trinket0Slot", [14]="Trinket1Slot",
    [16]="MainHandSlot", [17]="SecondaryHandSlot",
}
local db, history
local function valid(v) return not (issecretvalue and issecretvalue(v)) end
local function fieldNames(item)
    local row = {}
    for _, key in ipairs({"itemID","link","kind","source","sourceID","name","icon","equipLoc",
            "quality","ilvl","track","rank","guid","specID","raidName","tokenID",
            "crest","craftRank","craftOption","effectID","season"}) do
        local v = item[key]
        if type(v) == "string" or type(v) == "number" then row[key] = v end
    end
    return row
end

local api = C_SpecializationInfo or {}
local specInfo = api.GetSpecializationInfo or GetSpecializationInfo
function P.Specs()
    local result = {}
    for i=1,(api.GetNumSpecializations or GetNumSpecializations)() do
        local id, name, _, icon = specInfo(i)
        if id then result[#result+1] = {id=id, index=i, name=name, icon=icon} end
    end
    return result
end

function P.ActiveSpec()
    local index = (api.GetSpecialization or GetSpecialization)()
    return (specInfo(index or 1))
end

function P.Current()
    return db.plans[db.active]
end

-- Only called directly by the player's button click. The API takes the
-- class-local index, whereas plans store the specialization ID.
function P.SwitchPlayerSpec()
    if InCombatLockdown() then return false,"战斗中无法切换专精" end
    if P.switching then return false,"正在切换专精" end
    local id=P.Current().specID
    if P.ActiveSpec()==id then return false,"角色已是该专精" end
    local target
    for _,entry in ipairs(P.Specs()) do
        if entry.id==id then target=entry;break end
    end
    if not target then return false,"方案专精不可用" end
    local canUse=api.CanPlayerUseTalentSpecUI or CanPlayerUseTalentSpecUI
    if canUse then
        local allowed,reason=canUse()
        if not allowed then return false,reason or "当前无法切换专精" end
    end
    if not api.SetSpecialization then return false,"请在天赋界面切换专精" end
    local ok,started=pcall(api.SetSpecialization,target.index)
    if not ok or not started then return false,"未能切换，请检查天赋界面" end
    P.switching=target
    -- Cast interruption does not always fire a specialization event.
    C_Timer.After(8,function()
        if P.switching~=target then return end
        P.switching=nil
        NS.Refresh()
    end)
    return true
end

function P.Describe(item)
    if not item then return end
    local ref = item.link or item.itemID
    local _, _, _, loc, icon = C_Item.GetItemInfoInstant(ref)
    item.equipLoc = loc or item.equipLoc
    item.icon = icon or item.icon
    if not item.name or not item.quality or not item.ilvl then
        local name, _, quality = C_Item.GetItemInfo(ref)
        item.name, item.quality = name or item.name, quality or item.quality
        if item.link then
            local level = C_Item.GetDetailedItemLevelInfo(ref)
            if level and level > 0 then item.ilvl = level end
        end
    end
    return item
end

local function getGUID(equipment, bag, slot)
    if not ItemLocation or not C_Item.GetItemGUID then return end
    local location
    if equipment then location = ItemLocation:CreateFromEquipmentSlot(slot)
    else location = ItemLocation:CreateFromBagAndSlot(bag, slot) end
    if location and location:IsValid() then
        local guid = C_Item.GetItemGUID(location)
        if valid(guid) then return guid end
    end
end

function P.Worn(slot)
    local id = GetInventoryItemID("player",slot)
    if not valid(id) or not id then return end
    local link = GetInventoryItemLink("player",slot)
    if not valid(link) then return end
    return P.Describe({itemID=id, link=link, kind="equipped", source="身上装备", guid=getGUID(true,nil,slot)})
end

local function snapshot()
    local items = {}
    for _,slot in ipairs(P.slots) do items[slot] = P.Worn(slot) end
    return items
end

-- Only fill in a missing link while the same piece is still worn.
function P.Resolve(items)
    for slot,item in pairs(items) do
        if not item.link and item.kind == "equipped" then
            local worn = P.Worn(slot)
            if worn and worn.itemID == item.itemID and (not item.guid or item.guid == worn.guid) then
                item.link = worn.link
            end
        end
        P.Describe(item)
    end
end

function P.Open()
    if not db then
        db = GearAtelierDB
        if type(db) ~= "table" or type(db.plans) ~= "table" then
            db = {plans={}, active=1, version=1}
            GearAtelierDB = db
        end
        if not db.plans[1] then
            local items=snapshot()
            if NS.Embellishments and NS.Embellishments.Validate(items) then
                local accepted={}
                for _,slot in ipairs(P.slots) do
                    accepted[slot]=items[slot]
                    if NS.Embellishments.Validate(accepted) then accepted[slot]=nil end
                end
                P.initialNotice="已跳过超出上限的美化装备"
                items=accepted
            end
            db.plans[1] = {name="初始配装", specID=P.ActiveSpec(), items=items}
        end
        if not db.plans[db.active] then db.active = 1 end
        history = {}
    end
    return db
end

function P.OffLocked(main, spec)
    if not main then return false end
    if main.equipLoc == "INVTYPE_2HWEAPON" then return spec ~= 72 end
    if main.equipLoc == "INVTYPE_RANGED" or main.equipLoc == "INVTYPE_RANGEDRIGHT" then
        local _, _, _, _, _, _, subClass = C_Item.GetItemInfoInstant(main.itemID)
        return subClass ~= 19 -- wands are one-handed
    end
    return false
end

function P.Average(items,spec)
    local total = 0
    for _,slot in ipairs(P.slots) do
        local item = items[slot]
        if slot==17 and P.OffLocked(items[16],spec) then item = items[16] end
        if item and not item.ilvl then return "…" end
        total = total + (item and item.ilvl or 0)
    end
    return ("%.1f"):format(total/16)
end

function P.Bags(slot, spec)
    local list, missing = {}, false
    for bag=0,NUM_BAG_SLOTS or 4 do
        for pos=1,C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag,pos)
            if info and valid(info.itemID) and info.itemID then
                local id = info.itemID
                local _, _, _, loc = C_Item.GetItemInfoInstant(id)
                if loc and NS.Loot.Fits(loc,slot,spec) and C_Item.IsEquippableItem(id)
                    and not (C_Item.IsCosmeticItem and C_Item.IsCosmeticItem(id)) then
                    local link = info.hyperlink or C_Container.GetContainerItemLink(bag,pos)
                    if valid(link) and link then
                        local item = P.Describe({itemID=id, link=link, kind="bag", source="背包",
                            guid=getGUID(false,bag,pos)})
                        list[#list+1] = item
                    else
                        missing = true
                        NS.Loot.Request(id)
                    end
                end
            end
        end
    end
    table.sort(list, function(a,b)
        if a.ilvl ~= b.ilvl then return (a.ilvl or 0) > (b.ilvl or 0) end
        return a.itemID < b.itemID
    end)
    if missing then return list, "正在读取背包装备…" end
    return list
end

local function checkpoint()
    local p = P.Current()
    local stack = history[p] or {}
    history[p] = stack
    if #stack >= 30 then table.remove(stack,1) end
    -- Items are replaced atomically. Cosmetic cache enrichment can be shared.
    local items = {}
    for slot,item in pairs(p.items) do items[slot] = item end
    stack[#stack+1] = {items=items,specID=p.specID}
end

function P.CanUndo()
    local stack = history[P.Current()]
    return stack and #stack>0
end

function P.Undo()
    if not P.CanUndo() then return end
    local p = P.Current()
    local old = table.remove(history[p])
    p.items, p.specID = old.items, old.specID
end

local function checkOffhand(p)
    local off = p.items[17]
    if P.OffLocked(p.items[16],p.specID)
        or (off and off.equipLoc and not NS.Loot.Fits(off.equipLoc,17,p.specID)) then
        p.items[17] = nil
    end
end

function P.Import()
    local items=snapshot()
    local message=NS.Embellishments and NS.Embellishments.Validate(items)
    if message then return false,message end
    checkpoint()
    P.Current().items = items
    checkOffhand(P.Current())
    return true
end

function P.ChangeSpec(id)
    local p = P.Current()
    if p.specID==id then return end
    checkpoint()
    p.specID = id
    checkOffhand(p)
end

local function conflict(items,slot,item,spec)
    local unique,category,limit,catID
    if C_Item.GetItemUniquenessByID then
        unique,category,limit,catID = C_Item.GetItemUniquenessByID(item.link or ("item:"..item.itemID))
    end
    local count = 0
    local grouped = ((catID and catID>0) or (category and category~="")) and limit and limit>0
    for other,part in pairs(items) do
        if other ~= slot and not (slot==16 and other==17 and P.OffLocked(item,spec)) then
            if item.guid and part.guid == item.guid then return "这件装备已在"..P.names[other] end
            if unique and not grouped and part.itemID == item.itemID then return "这件装备只能佩戴一件" end
            if grouped then
                local _,name,_,id = C_Item.GetItemUniquenessByID(part.link or ("item:"..part.itemID))
                local ids = catID and catID>0 and id and id>0
                if (ids and id==catID) or (not ids and category and category~="" and category == name) then
                    count=count+1
                    if count >= limit then return "已达到同类装备上限" end
                end
            end
        end
    end
end

function P.Set(slot, item)
    local p = P.Current()
    if not P.names[slot] then return false,"无效的装备部位" end
    if item then
        if item.equipLoc and not NS.Loot.Fits(item.equipLoc,slot,p.specID) then
            return false,"当前专精无法将其放在此部位"
        end
        if slot==17 and P.OffLocked(p.items[16],p.specID) then return false,"请先换下双手武器" end
        if NS.Fabled and item.itemID==NS.Fabled.ring and (slot==11 or slot==12) then
            local other=23-slot
            if p.items[other] and p.items[other].itemID==item.itemID then
                if item.kind~="fabled" then return false,"异闻戒指限一枚" end
                -- Preserve both rings (including real gems and enchants) when
                -- moving the unique ring to the opposite finger.
                checkpoint()
                p.items[slot],p.items[other]=p.items[other],p.items[slot]
                return true
            end
        end
        local message = (NS.Craft and NS.Craft.Conflict(p,slot,item)) or conflict(p.items,slot,item,p.specID)
        if message then return false,message end
    end
    checkpoint()
    p.items[slot] = item and fieldNames(item) or nil
    if item and (item.kind=="tier" or item.kind=="craft" or item.kind=="fabled") and NS.Advisor then
        p.items[slot].season=item.season or NS.Advisor.SeasonKey()
    end
    if slot==16 and P.OffLocked(item,p.specID) then p.items[17] = nil end
    return true
end

function P.Manage(action, name)
    if action=="delete" then
        if #db.plans<=1 then return false,"请至少保留一套方案" end
        history[P.Current()]=nil
        table.remove(db.plans,db.active)
        db.active=math.min(db.active,#db.plans)
    elseif action=="import" then return P.Import()
    else
        name = (name or ""):gsub("[|%c]",""):match("^%s*(.-)%s*$")
        if name=="" then return false,"请输入方案名称" end
        for i,p in ipairs(db.plans) do
            if p.name==name and (action~="rename" or i~=db.active) then return false,"方案名称已存在" end
        end
        if action=="rename" then P.Current().name=name
        else
            local items, spec = {}, P.ActiveSpec()
            if action=="copy" then
                for slot,item in pairs(P.Current().items) do items[slot]=fieldNames(item) end
                spec=P.Current().specID
            else items=snapshot() end
            local message=NS.Embellishments and NS.Embellishments.Validate(items)
            if message then return false,message end
            db.plans[#db.plans+1]={name=name, specID=spec, items=items}
            db.active=#db.plans
        end
    end
    return true
end
