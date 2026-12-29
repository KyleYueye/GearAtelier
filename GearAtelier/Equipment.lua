local _,NS=...
local E,Loot={},NS.Loot
NS.Equipment=E

-- ItemSpec for 12.1.7.71586 and 12.2.0.71601. These are spec-appropriate
-- defaults, not the list of every item the player can physically equip.
-- A positive Blizzard item result can also describe an ItemSpecOverride.
local armor={4,4,3,2,1,4,3,1,1,2,2,2,3}
local weapons,classes,primary={},{},{}
local function group(class,stat,ids,subtypes)
    local set={}
    for _,sub in ipairs(subtypes) do set[sub]=true end
    for _,spec in ipairs(ids) do
        weapons[spec],classes[spec],primary[spec]=set,class,stat
    end
end
-- Weapon subclasses from GetItemInfoInstant. Negative keys are armor
-- inventory types used in weapon slots, not weapon subclass IDs.
local shield,held=-1,-2
group(1,1,{71,72},{1,5,6,8,10})
group(1,1,{73},{0,4,7,13,15,shield})
group(2,4,{65},{0,1,4,5,6,7,8,shield})
group(2,1,{66},{0,4,7,shield})
group(2,1,{70},{1,5,6,8})
group(3,2,{253,254},{2,3,18})
group(3,2,{255},{0,1,6,7,8,10,15})
group(4,2,{259,261},{15})
group(4,2,{260},{0,4,7,13})
group(5,4,{256,257,258},{4,10,15,19,held})
group(6,1,{250,252},{1,5,6,8})
group(6,1,{251},{0,1,4,5,6,7,8})
group(7,4,{262,264},{0,1,4,5,10,13,15,shield})
group(7,2,{263},{0,4,13})
group(8,4,{62,63,64},{7,10,15,19,held})
group(9,4,{265,266,267},{7,10,15,19,held})
group(10,2,{268,269},{0,4,6,7,10,13})
group(10,4,{270},{0,4,6,7,10,13,held})
group(11,4,{102,105},{4,5,6,10,13,15,held})
group(11,2,{103,104},{5,6,10})
group(12,2,{577,581},{0,7,9,13})
group(12,4,{1480},{0,7,9,13,15})
group(13,4,{1467,1468,1473},{0,1,4,5,7,8,10,13,15,held})

-- These off-hand choices can be absent from the specialization's loot list.
local function extraOffhand(spec,sub)
    return (spec==260 and sub==15) or
        (spec==261 and (sub==0 or sub==4 or sub==7 or sub==13))
end

local function weaponAllowed(spec,slot,sub)
    local types=weapons[spec]
    return types and (types[sub] or (slot==17 and extraOffhand(spec,sub)))
end

-- Derive the in-game summary from the same per-spec and per-hand checks.
local armorName={"布甲","皮甲","锁甲","板甲"}
local statName={[1]="力量",[2]="敏捷",[4]="智力"}
local weaponNames={
    {0,"单手斧"},{4,"单手锤"},{7,"单手剑"},{9,"战刃"},{13,"拳套"},{15,"匕首"},
    {19,"魔杖","RANGEDRIGHT"},
    {1,"双手斧","2HWEAPON"},{5,"双手锤","2HWEAPON"},{8,"双手剑","2HWEAPON"},
    {6,"长柄武器","2HWEAPON"},{10,"法杖","2HWEAPON"},
    {2,"弓","RANGED"},{18,"弩","RANGEDRIGHT"},{3,"枪械","RANGEDRIGHT"},
    {shield,"盾牌","SHIELD"},{held,"副手物品","HOLDABLE"},
}
function E.Summary(spec)
    if not weapons[spec] then return end
    local lines={armorName[armor[classes[spec]]].."  ·  "..statName[primary[spec]]}
    local main,both,ranged,off={},{},{},{}
    for _,entry in ipairs(weaponNames) do
        local sub,name,kind=unpack(entry)
        local loc="INVTYPE_"..(kind or "WEAPON")
        if Loot.Fits(loc,16,spec) and weaponAllowed(spec,16,sub) then
            local list=kind=="2HWEAPON" and both or (not kind or sub==19) and main or ranged
            list[#list+1]=name
        end
        if Loot.Fits(loc,17,spec) and weaponAllowed(spec,17,sub) then off[#off+1]=name end
    end
    local function line(label,names)
        if #names>0 then lines[#lines+1]=label.."    "..table.concat(names,"、") end
    end
    line("主手",main)
    line("双手",both)
    line("远程",ranged)
    line("副手",off)
    if spec==262 and NS.Advisor and NS.Advisor.IsSeasonThree() then
        lines[#lines+1]="副手也可选「至暗之夜的回响」"
    end
    return table.concat(lines,"\n")
end

-- ItemSpecOverride 12.2. Only consult these if the client knows no list.
local skyShaper={[70]=true,[71]=true,[72]=true,[103]=true,[104]=true,[250]=true,[251]=true,[252]=true}
local function plain(v) return not issecretvalue or not issecretvalue(v) end
local function read(fn,...)
    if not fn then return end
    local ok,a,b,c,d,e,f,g=pcall(fn,...)
    if ok and plain(a) and plain(b) and plain(c) and plain(d) and plain(e) and plain(f) and plain(g) then
        return a,b,c,d,e,f,g
    end
end

-- Reuse the specialization metadata for a batch, never cache eligibility or
-- negative API results (the game can finish loading an item at any time).
function E.Context(spec)
    local _,_,class=read(UnitClass,"player")
    local api=C_SpecializationInfo or {}
    local active=read(api.GetSpecialization or GetSpecialization)
    local info=api.GetSpecializationInfo or GetSpecializationInfo
    local stat,current
    local count=read(api.GetNumSpecializations or GetNumSpecializations) or 0
    for i=1,count do
        local id,_,_,_,_,attr=read(info,i)
        if id==spec then stat=attr end
        if i==active then current=id end
    end
    local classID=read(api.GetClassIDFromSpecID,spec)
    if not classID or classID==0 then classID=classes[spec] end
    return {spec=spec,class=class,wrong=classID and classID~=class,
        stat=(stat and stat>0 and stat) or primary[spec],active=current==spec}
end

local function itemSpec(id,class,spec)
    -- A missing/empty list isn't a prohibition. A nonempty one describes
    -- suitability, which may differ from the active character's usability.
    local ids=read(C_Item.GetItemSpecInfo,id)
    local known=false
    if type(ids)=="table" then
        for _,other in ipairs(ids) do
            if plain(other) and type(other)=="number" and other>0 then
                if other==spec then return true end
                known=true
            end
        end
    end
    if read(C_Item.DoesItemContainSpec,id,class,spec)==true then return true end
    if known then return false end
end

local statKeys={[1]="STRENGTH",[2]="AGILITY",[4]="INTELLECT"}
local function matchesPrimary(id,stat,spec)
    if not statKeys[stat] then return end
    -- Use a clean item string, without enchant/gem stats or the live
    -- player's specialization, for the fallback primary-stat check.
    local link=("item:%d::::::::%d:%d:::::::"):format(id,read(UnitLevel,"player") or 0,spec)
    local values=read(C_Item.GetItemStats,link)
    if type(values)~="table" then return end
    local found=false
    for key,name in pairs(statKeys) do
        local v=values["ITEM_MOD_"..name.."_SHORT"]
        if not plain(v) then return end
        if not v then v=values["ITEM_MOD_"..name] end
        if not plain(v) then return end
        if type(v)=="number" and v>0 then
            if key==stat then return true end
            found=true
        end
    end
    if found then return false end
end

local function pending(id)
    if id then Loot.Request(id) end
    return nil,"装备数据读取中"
end

-- One check for bag, guide, crafted, set, Fabled, imported and saved gear.
-- true = suitable; false = incompatible; nil = wait, never remove the item.
function E.Check(item,slot,spec,ctx)
    if not item or not plain(item.itemID) or not plain(spec) then return pending() end
    local id=item.itemID
    if type(id)~="number" or id<=0 then return pending() end
    ctx=ctx or E.Context(spec)
    if not ctx.class or not spec or ctx.spec~=spec then return pending() end
    if ctx.wrong then return false,"专精与职业不符" end
    local _,_,_,loc,_,kind,sub=read(C_Item.GetItemInfoInstant,id)
    if not loc then return pending(id) end
    if C_Item.IsItemDataCachedByID and read(C_Item.IsItemDataCachedByID,id)~=true then return pending(id) end
    if not Loot.Fits(loc,slot,spec) then return false,"部位或持握方式不符" end
    if read(C_Item.IsEquippableItem,id)==false or read(C_Item.IsCosmeticItem,id) then
        return false,"该物品不可作为装备"
    end
    if slot<=10 and slot~=2 and kind==4 and sub and sub>=1 and sub<=4
        and armor[ctx.class] and sub~=armor[ctx.class] then
        return false,"护甲类型与职业不符"
    end
    local owner=NS.Tier and NS.Tier.owner and NS.Tier.owner[id]
    if owner and owner~=ctx.class then return false,"其他职业的套装" end
    local recipe=NS.RecipeData and NS.RecipeData[id]
    if recipe and recipe.primary and ctx.stat and not recipe.primary:find(tostring(ctx.stat),1,true) then
        return false,"主属性与专精不符"
    end
    local weapon=slot==16 or slot==17
    local subtype=loc=="INVTYPE_SHIELD" and shield or loc=="INVTYPE_HOLDABLE" and held or (kind==2 and sub)
    if subtype==shield and ctx.class~=1 and ctx.class~=2 and ctx.class~=7 then
        return false,"该职业无法使用盾牌"
    end
    if slot==17 and (loc=="INVTYPE_WEAPON" or loc=="INVTYPE_WEAPONOFFHAND" or loc=="INVTYPE_2HWEAPON")
        and ctx.active and read(CanDualWield)==false then return false,"当前专精无法双持" end

    local suited=itemSpec(id,ctx.class,spec)
    if suited==nil then
        if id==282542 and spec==262 then suited=true end
        if id==284590 then suited=skyShaper[spec] or false end
    end
    local intDagger=spec==1480 and subtype==15
    local rogueOff=slot==17 and extraOffhand(spec,subtype)
    local confirmed=suited==true
    if not confirmed then
        -- Some loot tables omit otherwise valid off-hand combinations.
        local match
        if recipe and recipe.primary and ctx.stat then match=true
        elseif weapon or slot==13 or slot==14 then match=matchesPrimary(id,ctx.stat,spec) end
        if match==false then return false,"主属性与专精不符" end
        if suited==false and not (match==true and (intDagger or rogueOff)) then
            return false,"不适合方案专精"
        end
        if weapon and subtype and weapons[spec] then
            if not weaponAllowed(spec,slot,subtype) then return false,"武器类型与专精不符" end
            -- A matching primary stat AND weapon type can fill an untagged
            -- preview from the full catalog. Never infer a roll from this.
            confirmed=match==true
        end
    end
    -- This API only describes the live player. A simulated specialization
    -- must not inherit a denial from the specialization currently active.
    if ctx.active and C_PlayerInfo and read(C_PlayerInfo.CanUseItem,id)==false then
        return false,"当前角色无法使用"
    end
    return true,nil,confirmed
end

function E.BlocksOffhand(main,spec)
    if not main then return false end
    local _,_,_,loc,_,_,sub=read(C_Item.GetItemInfoInstant,main.itemID)
    if not loc or loc=="" then loc=main.equipLoc end
    if loc=="INVTYPE_2HWEAPON" then return spec~=72 end
    if loc=="INVTYPE_RANGED" or loc=="INVTYPE_RANGEDRIGHT" then
        return sub~=nil and sub~=19 -- a wand permits a held item
    end
    return false
end
