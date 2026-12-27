local _,NS=...
local E={groups={},byID={}}
NS.Embellishments=E
local byBonus={}
for _,e in ipairs(NS.CraftEffects) do
    E.byID[e.id]=e
    for _,n in ipairs(e.bonuses) do
        if n~=8960 and n~=13555 then byBonus[n]=e end
    end
    for _,key in ipairs(e.slots) do
        local options=E.groups[key] or {}
        E.groups[key]=options
        options[#options+1]=e
    end
end
function E.Select(recipe,id)
    if recipe and recipe.effectSlot and id then
        for _,opt in ipairs(E.groups[recipe.effectSlot] or {}) do
            if opt.id==id then return opt end
        end
    end
end

-- Previous expansions' built-in embellishments (71601 ItemXBonusTree /
-- ItemSparse). An owned item can report another unique category first.
local inherent={}
for _,id in ipairs({190519,190522,190523,190526,191623,191985,192081,193001,193002,
    193512,193513,193520,193521,194894,204401,204704,204706,205025,205046,205168,
    210646,215133,215134,215139,215143,217853,219489,219492,219501,219502,
    222458,222459,222463}) do inherent[id]=true end
for _,range in ipairs({{193451,193466},{193494,193496},{193524,193527},{193530,193532},
    {193535,193537},{219507,219509},{219511,219513},{222807,222810}}) do
    for id=range[1],range[2] do inherent[id]=true end
end
-- Read only the bonus section. An enchant, gem or optional material may
-- have the same number. One item always uses at most one allowance.
local function inspect(link)
    local raw=link and link:match("(item:%d+[^|]*)")
    if not raw then return end
    local i,last,limit,effect=0,14
    for s in (raw..":"):gmatch("([^:]*):") do
        i=i+1
        if i==14 then last=i+(tonumber(s) or 0)
        elseif i>last then break
        elseif i>14 then
            if s=="8960" then limit=512
            elseif s=="13555" then limit=697
            else effect=byBonus[tonumber(s)] or effect end
        end
    end
    return limit,effect
end
function E.Info(item)
    if not item then return end
    local recipe=NS.RecipeData[item.itemID]
    if (recipe and recipe.embellished) or inherent[item.itemID] then return 512 end
    local effect=E.Select(recipe,item.effectID)
    if effect then return effect.limit,effect end
    local limit,opt=inspect(item.link)
    if limit or opt then return limit or opt.limit,opt end
    if item.link and C_Item.GetItemUniquenessByID then
        local ok,_,_,_,key=pcall(C_Item.GetItemUniquenessByID,item.link)
        if ok and not (issecretvalue and issecretvalue(key)) and (key==512 or key==697) then return key end
    end
end
function E.Name(item)
    local limit,opt=E.Info(item)
    if opt then return opt.name end
    return limit==697 and "户外美化" or limit==512 and "自带美化" or ""
end
function E.Occupied(items)
    local result={}
    for _,pos in ipairs(NS.Plans.slots) do
        local key=E.Info(items[pos])
        if key and key>0 then result[#result+1]=pos end
    end
    return result
end

-- The planner caps all counted effects at two. The client's outdoor
-- category also has its own one-piece restriction.
function E.Conflict(plan,slot,item,previewLimit)
    local r=NS.RecipeData[item.itemID]
    local limit=previewLimit or E.Info(item)
    local counts=limit and limit>0
    if not counts and not (r and (r.limit or r.kind=="ring")) then return end
    local total=0
    for pos,other in pairs(plan.items) do
        if pos~=slot and not (slot==16 and pos==17 and NS.Plans.OffLocked(item,plan.specID)) then
            local info=NS.RecipeData[other.itemID]
            if r and r.kind=="ring" and other.itemID==item.itemID then return "同款戒指限一件" end
            if r and r.limit and info and info.limit==r.limit then
                return r.limit==472 and "暗月卡牌只能佩戴一件" or "炼金石只能佩戴一件"
            end
            if counts then
                local category=E.Info(other)
                if category==697 and limit==697 then return "户外美化限一件" end
                if category and category>0 then total=total+1 end
            end
        end
    end
    if total>=2 then return "美化已满（2/2）" end
end

function E.Validate(items)
    local total,outdoor=0,0
    for _,part in pairs(items) do
        local limit=E.Info(part)
        if limit and limit>0 then total=total+1 end
        if limit==697 then outdoor=outdoor+1 end
    end
    if outdoor>1 then return "户外美化限一件" end
    if total>2 then return "全身美化限两件" end
end
