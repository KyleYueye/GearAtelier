local _,NS=...
local F,Loot={},NS.Loot
NS.Fabled=F

-- XPTR 12.2.0.71601. ItemXBonusTree 6191 includes non-equippable
-- materials as well. Only the ten wearable ItemSparse records belong here.
-- Inventory slot, item ID, pair of fixed traits.
local groups={
    [1]={{5,288774,1},{8,288773,2}},
    [2]={{7,288776,1},{6,288775,2}},
    [3]={{1,288778,1},{3,288777,2}},
    [4]={{5,284155,1},{10,288779,2}},
}
F.ring=285241
local shared={{15,288780,3},{11,F.ring,4}}
local traits={
    {"13964:13959:13974","强效爆击","精神充盈"},
    {"13956:13961:13974","趁势收割","坚毅不屈"},
    {"13958:13960:13974","时流涌动","防御整备"},
    {"13954:13962:13668","进攻整备","聚能结界"},
}
local byID={}
for _,pieces in ipairs(groups) do
    for _,piece in ipairs(pieces) do byID[piece[2]]=piece end
end
for _,piece in ipairs(shared) do byID[piece[2]]=piece end
function F.IsItem(id) return byID[id]~=nil end
function F.RingSlot(items)
    for i=11,12 do if items[i] and items[i].itemID==F.ring then return i end end
end
function F.Count(items)
    local n=F.RingSlot(items) and 1 or 0
    for pos,item in pairs(items) do
        local piece=byID[item.itemID]
        if piece and piece[1]~=11 and piece[1]==pos then n=n+1 end
    end
    return n
end
local function build(piece,armor,spec,ringSlot,ctx)
    local slot,id,group=unpack(piece)
    local t=traits[group]
    local _,_,_,loc,icon,_,sub=C_Item.GetItemInfoInstant(id)
    local name=C_Item.GetItemInfo(id)
    if not name or not loc then return nil,"loading" end
    if group==4 then slot=ringSlot end
    if not Loot.Fits(loc,slot,spec) or (group<=2 and sub and sub~=armor) then return nil,"mismatch" end
    local ok=NS.Equipment.Check({itemID=id},slot,spec,ctx)
    if not ok then return nil,ok==nil and "loading" or "unavailable" end
    -- Catalyst context 196. 13955 sets scaling config 480, 14052 marks
    -- Fabled. These pieces have neither a Hero nor a Myth upgrade track.
    local marked=slot==1 or slot==6
    local suffix=marked and t[1]:gsub("13974$","13898:13974") or t[1]
    local link=("item:%d::::::::%d:%d::196:%d:13955:14052:%s:1:28:483:::::"):format(
        id,UnitLevel("player"),spec,marked and 6 or 5,suffix)
    local ok,level=pcall(C_Item.GetDetailedItemLevelInfo,link)
    if not ok or (issecretvalue and issecretvalue(level)) or not level or level==0 then return nil,"loading" end
    if level~=389 then return nil,"mismatch" end
    return {kind="fabled",itemID=id,name=name,icon=icon,quality=4,slot=slot,equipLoc=loc,
        link=link,ilvl=level,specID=spec,source=t[2].." / "..t[3]}
end
function F.List(spec,ringSlot)
    local armor=NS.Tier.Armor()
    local pieces=groups[armor]
    local rows={}
    if not pieces or not NS.Advisor.IsSeasonThree() then return rows end
    local ctx=NS.Equipment.Context(spec)
    local waiting=false
    for _,part in ipairs({pieces[1],pieces[2],shared[1],shared[2]}) do
        local item,reason=build(part,armor,spec,ringSlot==12 and 12 or 11,ctx)
        if item then rows[#rows+1]=item
        elseif reason=="loading" then
            Loot.Request(part[2])
            waiting=true
        end
    end
    if waiting then return rows,"正在读取异闻装备…" end
    return rows
end
