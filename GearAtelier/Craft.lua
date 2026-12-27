local _,NS=...
local C={recipes=NS.RecipeData}
NS.Craft=C
local Loot=NS.Loot
local professions={[164]="锻造",[165]="制皮",[171]="炼金",[197]="裁缝",[202]="工程学",
    [333]="附魔",[755]="珠宝加工",[773]="铭文"}
-- CurrencyTypes, MCRCurrency, ItemBonus and ItemScalingConfig, XPTR 71601.
-- A craft has a crest and a quality, never a Hero/Myth upgrade track.
C.crests={
    {title="仅用火花",base=337},
    {title="英雄纹章",base=350,bonus=14090,currency=3600},
    {title="神话纹章",base=363,bonus=14089,currency=3602},
}
local offsets={0,3,6,9,13}
function C.Level(crest,quality)
    return C.crests[crest].base+offsets[quality]
end
local function plain(v) return not (issecretvalue and issecretvalue(v)) end
function C.CrestName(key)
    local track=C.crests[key]
    local fn=C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo
    if fn then
        local ok,data=pcall(fn,track.currency or 3626)
        if ok and plain(data) and data and plain(data.name) and data.name and data.name~="" then return data.name end
    end
    return track.title
end

-- Each pair of reagent qualities uses one bonus tree. Higher reagent quality
-- changes difficulty, not the secondary distribution at a given item level.
C.pair={
    {id=245786,bonus=8790,stats={32,36},label="暴击 / 急速",name="燎火"},
    {id=245790,bonus=8791,stats={32,49},label="暴击 / 精通",name="无双"},
    {id=245792,bonus=8795,stats={32,40},label="暴击 / 全能",name="快刀"},
    {id=245784,bonus=8793,stats={49,36},label="急速 / 精通",name="灼光"},
    {id=245782,bonus=8792,stats={36,40},label="急速 / 全能",name="曙光"},
    {id=245788,bonus=8794,stats={49,40},label="精通 / 全能",name="谐律"},
}
C.cog={
    {id=244698,bonus=11136,stats={32},label="暴击"},
    {id=244700,bonus=11138,stats={36},label="急速"},
    {id=244702,bonus=11137,stats={49},label="精通"},
    {id=244704,bonus=11139,stats={40},label="全能"},
}
function C.ReagentName(opt)
    local name=C_Item.GetItemInfo(opt.id)
    if name and plain(name) then return name end
    Loot.Request(opt.id)
    return opt.name and opt.name.."之萨拉斯公函" or opt.label.."齿轮"
end
local function option(r,item)
    return C[r.mode] and C[r.mode][item.craftOption]
end
function C.Caption(item)
    local r=C.recipes[item.itemID]
    if not r then return item.source end
    local opt=option(r,item)
    local suffix=opt and (opt.name and opt.label or opt.label.."齿轮") or ("固定"..(r.fixed or "效果"))
    return professions[r.skill].."  ·  "..suffix..(r.embellished and "  ·  自带美化" or item.effectID and "  ·  美化" or "")
end
function C.Cost(item)
    local r=C.recipes[item.itemID]
    if not r then return "" end
    local crest=C.crests[item.crest]
    return ("品质 %d/5  ·  火花 ×%d"):format(item.craftRank,r.sparks)..(crest.currency and "  ·  纹章 ×80" or "")
end
function C.Description(item)
    local r=C.recipes[item.itemID]
    if not r then return item.source end
    local opt=option(r,item)
    local text=C.Cost(item)
    if opt then text=text.."\n"..C.ReagentName(opt) end
    if r.engineer then text=text.."\n装备需要至暗之夜工程学 1 点" end
    local effect=C.EmbellishmentName(item)
    if effect~="" then text=text.."\n"..effect end
    return text
end

C.Conflict=NS.Embellishments.Conflict
C.Occupied=NS.Embellishments.Occupied
C.EmbellishmentName=NS.Embellishments.Name

local armor={"plate","plate","mail","leather","cloth","plate","mail","cloth","cloth","leather","leather","leather","mail"}
local armorKind={plate=true,mail=true,leather=true,cloth=true}
-- Fallback weapon proficiencies for an empty client item-spec cache.
local uses={
    dagger={1,3,4,5,7,8,9,11,13}, sword={1,2,3,4,6,8,9,10,12,13},
    axe={1,2,3,4,6,7,10,12,13}, mace={1,2,4,5,6,7,10,11,13},
    axe2h={1,2,3,6,7,13}, mace2h={1,2,6,7,11,13}, sword2h={1,2,3,6,13},
    polearm={1,2,3,6,10,11}, staff={1,3,5,7,8,9,10,11,13},
    fist={1,3,4,7,10,11,12,13}, warglaive={12}, wand={5,8,9},
    shield={1,2,7}, gun={3}, bow={3},
}
local function contains(t,n)
    for _,v in ipairs(t) do if v==n then return true end end
    return false
end
local function primary(spec)
    local api=C_SpecializationInfo or {}
    local count=api.GetNumSpecializations or GetNumSpecializations
    local info=api.GetSpecializationInfo or GetSpecializationInfo
    if not count or not info then return end
    for i=1,count() do
        local id,_,_,_,_,stat=info(i)
        if id==spec then return stat end
    end
end
local function eligible(r,slot,class,stat)
    if r.slot~=slot and not (slot==12 and r.slot==11 or slot==14 and r.slot==13 or slot==17 and r.slot==16) then return false end
    if armorKind[r.kind] then return armor[class]==r.kind end
    if r.primary and stat and not r.primary:find(tostring(stat),1,true) then return false end
    if uses[r.kind] and not contains(uses[r.kind],class) then return false end
    return true
end
local function forSpec(id,r,spec)
    if r.slot<16 or not C_Item.GetItemSpecInfo then return true end
    local ok,list=pcall(C_Item.GetItemSpecInfo,id)
    if ok and plain(list) and type(list)=="table" and #list>0 then return contains(list,spec) end
    return true
end

-- Currency reagent IDs carry the high bit in item strings. The modifier
-- keys are specific to the recipe's ModifiedCraftingSpellSlot order.
local function makeLink(id,r,spec,settings,opt,effect,compact)
    local crest,rank=C.crests[settings.crest],settings.craftRank
    local tags={12214,13667,12492+rank,14087,r.sparks==4 and 14096 or 14097}
    if r.embellished then tags[#tags+1]=8960 end
    if effect then
        for _,bonus in ipairs(effect.bonuses) do tags[#tags+1]=bonus end
    end
    if opt then tags[#tags+1]=opt.bonus end
    if crest.bonus then tags[#tags+1]=crest.bonus end
    local mods={28,3615}
    local function add(k,v) mods[#mods+1]=k;mods[#mods+1]=v end
    if opt then
        add(29,opt.stats[1])
        if opt.stats[2] then add(30,opt.stats[2]) end
    end
    add(38,3+rank)
    add(40,r.data)
    if not compact then
        add(r.sparkKey,3626-2147483648)
        if effect then add(r.effectKey,effect.id) end
        if opt then add(r.statKey,opt.id) end
        if crest.currency then add(r.crestKey,crest.currency-2147483648) end
    end
    return ("item:%d::::::::%d:%d::13:%d:%s:%d:%s::::::"):format(id,UnitLevel("player"),spec,
        #tags,table.concat(tags,":"),#mods/2,table.concat(mods,":"))
end
local keys={[32]="CRIT_RATING",[36]="HASTE_RATING",[49]="MASTERY_RATING",[40]="VERSATILITY"}
local function verified(link,target,opt)
    local ok,level=pcall(C_Item.GetDetailedItemLevelInfo,link)
    if not ok or not plain(level) or not level or level==0 then return "loading" end
    if level~=target then return "level" end
    if not opt then return "ok" end
    local read,stats=pcall(C_Item.GetItemStats,link)
    if not read or not plain(stats) or type(stats)~="table" or not next(stats) then return "loading" end
    for id,key in pairs(keys) do
        local k="ITEM_MOD_"..key
        local val=stats[k.."_SHORT"] or stats[k]
        if id==40 then val=val or stats.ITEM_MOD_VERSATILITY_RATING_SHORT or stats.ITEM_MOD_VERSATILITY_RATING end
        if not plain(val) then return "loading" end
        if (type(val)=="number" and val>0)~=contains(opt.stats,id) then return "stats" end
    end
    return "ok"
end
local function build(id,r,slot,spec,settings)
    local _,_,_,loc,icon=C_Item.GetItemInfoInstant(id)
    if not loc then return nil,"loading" end
    if not Loot.Fits(loc,slot,spec) then return end
    local name,_,quality=C_Item.GetItemInfo(id)
    if not name then return nil,"loading" end
    if quality~=4 or not forSpec(id,r,spec) then return end
    local pick=settings[r.mode]
    local opt=C[r.mode] and C[r.mode][pick]
    local effect=NS.Embellishments.Select(r,settings.effects and settings.effects[id])
    local target=C.Level(settings.crest,settings.craftRank)
    local link=makeLink(id,r,spec,settings,opt,effect,false)
    local check=verified(link,target,opt)
    if check~="ok" then
        -- Older PTR clients may not accept currency material modifiers.
        link=makeLink(id,r,spec,settings,opt,effect,true)
        check=verified(link,target,opt)
    end
    if check~="ok" then return nil,check end
    local row={kind="craft",itemID=id,name=name,icon=icon,quality=quality,equipLoc=loc,
        specID=spec,source=professions[r.skill],link=link,ilvl=target,
        crest=settings.crest,craftRank=settings.craftRank,craftOption=pick,effectID=effect and effect.id}
    row.craftSearch=C.Caption(row).." "..(opt and C.ReagentName(opt) or "").." "..(r.mode=="cog" and "齿轮" or "").." "..(effect and effect.name or "")
    return row
end
local priority={pair=1,cog=2,fixed=3}
function C.List(slot,spec,settings)
    local rows={}
    if not NS.Advisor.IsSeasonThree() then return rows,"制造装等表仅适用于 12.2 第 3 赛季" end
    local _,_,class=UnitClass("player")
    if not plain(class) or not armor[class] then return rows,"等待职业数据" end
    local stat=primary(spec)
    local loading,mismatch=false,nil
    for id,r in pairs(C.recipes) do
        if eligible(r,slot,class,stat) then
            local row,why=build(id,r,slot,spec,settings)
            if row then rows[#rows+1]=row
            elseif why=="loading" then
                loading=true
                Loot.Request(id)
            elseif why then mismatch=why end
        end
    end
    table.sort(rows,function(a,b)
        local x,y=C.recipes[a.itemID],C.recipes[b.itemID]
        if x.mode~=y.mode then return priority[x.mode]<priority[y.mode] end
        if x.embellished~=y.embellished then return not x.embellished end
        return a.itemID<b.itemID
    end)
    if loading then return rows,"正在读取制造装备…" end
    if mismatch=="stats" then return rows,"已隐藏副属性无法核实的装备" end
    if mismatch then return rows,"已隐藏装等无法核实的装备" end
    return rows
end
