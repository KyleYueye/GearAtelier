local _, NS = ...
local Stats = {}
NS.Stats = Stats

local slots = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 }
local primaryNames = { [1] = "力量", [2] = "敏捷", [4] = "智力" }
local primaryKeys = { [1] = "STRENGTH", [2] = "AGILITY", [4] = "INTELLECT" }
local lastRequest = {}

local function secret(value)
    return issecretvalue and issecretvalue(value)
end

-- Only let ordinary values leave the API boundary. Stat restrictions also
-- occur outside combat, e.g. while inside certain instances.
local function read(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok or secret(a) or secret(b) then return nil end
    return a, b
end

local function specialization(wanted)
    if secret(wanted) then return end
    local api = C_SpecializationInfo or {}
    local info = api.GetSpecializationInfo or GetSpecializationInfo
    local index = read(api.GetSpecialization or GetSpecialization)
    if not info or not index then return end
    local function lookup(i)
        local ok, id, _, _, _, _, attr = pcall(info, i)
        if ok and not secret(id) and not secret(attr) then return id, attr end
    end
    local active, primary = lookup(index)
    if not wanted or wanted == 0 or active == wanted then return active, primary, true end
    local count = read(api.GetNumSpecializations or GetNumSpecializations)
    if not count and UnitClass then
        local _, _, classID = UnitClass("player")
        if not secret(classID) then count = read(api.GetNumSpecializationsForClassID, classID) end
    end
    for i = 1, count or 0 do
        local id, attr = lookup(i)
        if wanted == id then return id, attr, false end
    end
end

local function itemString(link)
    if type(link) == "string" then return link:match("(item:%d+[^|]*)") end
end

local function request(id)
    if secret(id) or not id or not C_Item.RequestLoadItemDataByID then return end
    local now = GetTime()
    if lastRequest[id] and now - lastRequest[id] < 5 then return end
    lastRequest[id] = now
    read(C_Item.RequestLoadItemDataByID, id)
end

-- Keep every bonus, upgrade, gem and crafted modifier. Only the tenth
-- item-string field is the specialization used for the stat preview.
local specField = "^(item:" .. string.rep("[^:]*:", 9) .. ")%d*:"
local function forSpec(link, specID)
    return (link:gsub(specField, function(prefix) return prefix .. specID .. ":" end, 1))
end

-- Some clients report only the active primary on adaptive armor. Check
-- explicit inactive stat lines, never infer a stat from a different one.
local function inactivePrimary(link, primary)
    -- Read only the item's own stat lines, not a socketed gem or enchant.
    link = link:gsub("^(item:%d+:)" .. string.rep("[^:]*:",5), "%1:::::", 1)
    local data = read(C_TooltipInfo and C_TooltipInfo.GetHyperlink, link)
    if not data or secret(data.lines) or not data.lines then return end
    local suffix = _G["ITEM_MOD_" .. primaryKeys[primary] .. "_SHORT"] or primaryNames[primary]
    for _, line in ipairs(data.lines) do
        local text = not secret(line) and line.leftText
        if not secret(text) and type(text) == "string" then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub(",", "")
            local amount, stat = text:match("^%s*%+(%d+)%s*([^%d]+)$")
            if stat and stat:find(suffix, 1, true) then return tonumber(amount) end
        end
    end
end

local function extract(link, specID, primary)
    local id = tonumber(link:match("^item:(%d+)"))
    if read(C_Item.IsItemDataCachedByID, id) == false then
        request(id)
        return nil
    end
    link = forSpec(link, specID)
    local stats = read(C_Item.GetItemStats, link)
    if type(stats) ~= "table" then
        request(id)
        return nil
    end
    for k, v in pairs(stats) do
        if secret(k) or secret(v) then return nil, true end
    end
    local function stat(name)
        local key = "ITEM_MOD_" .. name
        local value = stats[key .. "_SHORT"] or stats[key]
        return type(value)=="number" and value or nil
    end
    local main = stat(primaryKeys[primary])
    if not main and (stat("STRENGTH") or stat("AGILITY") or stat("INTELLECT")) then
        main = inactivePrimary(link, primary)
    end
    return {
        main or 0, stat("STAMINA") or 0, stat("HASTE_RATING") or 0,
        stat("CRIT_RATING") or 0, stat("MASTERY_RATING") or 0,
        stat("VERSATILITY") or stat("VERSATILITY_RATING") or 0,
    }
end

-- Show the candidate's own stats before committing it to the plan.
function Stats.ItemValues(item, spec)
    local specID,primary=specialization(spec or item.specID)
    if not primaryKeys[primary] or not specID or not item.link then return end
    return extract(item.link,specID,primary),primaryNames[primary]
end

-- The first UnitStat result already contains the gear. The character sheet
-- subtracts both signed modifiers to display its unmodified component.
local function attribute(index)
    local ok, total, effective, positive, negative = pcall(UnitStat, "player", index)
    if not ok or secret(total) or secret(effective) then return end
    local value = effective or total
    if type(value) ~= "number" then return end
    if secret(positive) or secret(negative) then return value end
    if type(total) == "number" and type(positive) == "number" and type(negative) == "number" then
        local base = total - positive - negative
        if base >= 0 and base < value and positive > 0 then return value, base end
    end
    return value
end

-- Match the character sheet's displayed crit type and the rating behind it.
local function crit()
    local spell
    for school = 2, MAX_SPELL_SCHOOLS or 7 do
        local v = read(GetSpellCritChance, school)
        if v and (not spell or v < spell) then spell = v end
    end
    spell = spell or read(GetSpellCritChance)
    local melee, ranged = read(GetCritChance), read(GetRangedCritChance)
    if spell and spell >= (melee or 0) and spell >= (ranged or 0) then
        return spell, CR_CRIT_SPELL or CR_CRIT_MELEE
    elseif ranged and ranged >= (melee or 0) then
        return ranged, CR_CRIT_RANGED or CR_CRIT_MELEE
    end
    return melee, CR_CRIT_MELEE
end

local function character(primary)
    local value, base, pct, bonus = {}, {}, {}, {}
    value[1], base[1] = attribute(primary)
    value[2], base[2] = attribute(3)
    if not value[1] or not value[2] then return end
    local rating = { [3]=CR_HASTE_MELEE, [5]=CR_MASTERY, [6]=CR_VERSATILITY_DAMAGE_DONE }
    pct[3] = read(GetHaste) or read(UnitSpellHaste, "player")
    pct[4], rating[4] = crit()
    local coefficient
    pct[5], coefficient = read(GetMasteryEffect)
    for i=3,6 do
        if not rating[i] then return end
        value[i] = read(GetCombatRating, rating[i])
        bonus[i] = read(GetCombatRatingBonus, rating[i])
        if not value[i] then return end
    end
    local extra = read(GetVersatilityBonus, rating[6])
    if extra and bonus[6] then pct[6] = bonus[6]+extra end
    return { value=value, primary=primary, base=base, percent=pct, rating=rating,
        bonus=bonus, coefficient=coefficient, factor={}, measured={} }
end

local function percentage(ref,i,new)
    local old,current,rating=ref.value[i],ref.percent[i],ref.rating[i]
    if not current or old==new then return current end
    -- Both points must be on a curve consistent with the recorded panel.
    local before = read(GetCombatRatingBonusForCombatRatingValue, rating, old)
    local after = read(GetCombatRatingBonusForCombatRatingValue, rating, new)
    if not before or not after or not ref.bonus[i] or math.abs(before-ref.bonus[i])>.025 then return end
    if i==3 then return (100+current)*(100+after)/(100+before)-100 end
    if i==5 then
        if not ref.coefficient then return end
        return current+(after-before)*ref.coefficient
    end
    return current+after-before
end

local function itemLinks(items)
    local links,missing={},0
    for _,slot in ipairs(slots) do
        local raw,id
        if items then
            local part=items[slot]
            if secret(part) then return end
            if type(part)=="table" then
                if secret(part.link) or secret(part.itemString) then return end
                raw,id=part.link or part.itemString,part.itemID
            else raw=part end
        else
            raw=GetInventoryItemLink("player",slot)
            if secret(raw) then return end
            if not raw and GetInventoryItemID then id=GetInventoryItemID("player",slot) end
        end
        if secret(id) then return end
        links[slot]=itemString(raw)
        if not links[slot] and (id or raw or (items and items[slot])) then
            request(id)
            missing=missing+1
        end
    end
    return links,missing
end

-- With a complete reference outfit include the entire set, so its observed
-- totals can be compared with the whole paper doll. Without one, equivalent
-- pieces cancel and need no item data.
local function totals(before,after,specID,primary,full)
    local old,new,cache={0,0,0,0,0,0},{0,0,0,0,0,0},{}
    local missing,locked=0,false
    local function add(sum,link)
        if not link then return end
        if cache[link]==nil then
            local vals,restricted=extract(link,specID,primary)
            if restricted then locked=true end
            if not vals then missing=missing+1 end
            cache[link]=vals or false
        end
        local vals=cache[link]
        if vals then for i=1,6 do sum[i]=sum[i]+vals[i] end end
    end
    for _,slot in ipairs(slots) do
        local a,b=before and before[slot],after and after[slot]
        if full or a~=b then add(old,a); add(new,b) end
    end
    if locked then return end
    return old,new,missing
end

local function buildAndLevel()
    local _,build=read(GetBuildInfo)
    local level=read(UnitLevel,"player")
    if not build or not level or level<=0 then return end
    return build,level,read(UnitEffectiveLevel,"player") or level
end

local function snapshot(specID,primary)
    local store=GearAtelierDB and GearAtelierDB.statProfiles
    local ref=store and store[specID]
    if type(ref)~="table" or ref.schema~=1 or ref.primary~=primary then return end
    local build,level,effective=buildAndLevel()
    if not build or ref.build~=build or ref.level~=level or ref.effective~=effective then return end
    return ref
end

-- Fixed contributions stay in the observed reference. This ratio is only
-- an estimate of the marginal multiplier when a physical swap isn't available.
local function fit(ref,gear)
    for i=1,2 do
        local base=ref.base[i]
        if base and gear[i]>0 then
            local ratio=ref.value[i]/(base+gear[i])
            if ratio>=.75 and ratio<=2.5 then ref.factor[i]=ratio end
        end
    end
end

local function talentKey()
    local config=read(C_ClassTalents and C_ClassTalents.GetActiveConfigID)
    if not config or not C_Traits or read(C_Traits.ConfigHasStagedChanges,config) then return end
    local key=read(C_Traits.GenerateImportString,config)
    if type(key)=="string" and key~="" then return key end
end

-- Never assume two live samples have the same buffs. This comparison is
-- optional, session-only, and abandoned if any relevant data is restricted.
local function context()
    local key=talentKey()
    local aura=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not key or not aura then return end
    local tags={}
    for _,filter in ipairs({"HELPFUL","HARMFUL"}) do
        for index=1,100 do
            local ok,a=pcall(aura,"player",index,filter)
            if not ok or secret(a) then return end
            if not a then break end
            if index==100 or secret(a.spellId) or secret(a.applications) or not a.spellId then return end
            tags[#tags+1]=filter..a.spellId.."/"..(a.applications or 0)
        end
    end
    table.sort(tags)
    return key.."|"..(read(GetShapeshiftFormID) or 0).."|"..table.concat(tags,",")
end

-- A single ordinary gear swap can reveal a more useful slope than the
-- aggregate estimate. Do not learn from a set change, changed sockets,
-- trinket procs, empty slots, different forms or different talent builds.
local recent
local function oneSwap(previous,links)
    local changed
    for _,slot in ipairs(slots) do
        local a,b=previous[slot],links[slot]
        if a~=b then
            if changed or not a or not b or slot==13 or slot==14 then return false end
            local fields="^item:%d+:("..string.rep("[^:]*:",5)..")"
            local aMods,bMods=a:match(fields),b:match(fields)
            if not aMods or aMods~=bMods then return false end
            -- Restrict tier slots to changes of rank on the same piece.
            if slot==1 or slot==3 or slot==5 or slot==7 or slot==10 then
                if a:match("^item:(%d+)")~=b:match("^item:(%d+)") then return false end
            end
            changed=slot
        end
    end
    return changed or 0
end

local function learn(ref,links,key)
    if not key or not recent or recent.key~=key then return end
    local prev=recent.ref
    if prev.specID~=ref.specID or prev.level~=ref.level or prev.effective~=ref.effective then return end
    local slot=oneSwap(recent.links,links)
    if not slot then return end
    for i=1,2 do
        local gearDelta=ref.gear[i]-prev.gear[i]
        local liveDelta=ref.value[i]-prev.value[i]
        local estimate=ref.factor[i]
        if estimate and ref.base[i]==prev.base[i] then
            local slope
            if slot~=0 and math.abs(gearDelta)>=30 then slope=liveDelta/gearDelta
            elseif gearDelta==0 and liveDelta==0 and prev.measured[i] then slope=prev.factor[i] end
            if slope and math.abs(slope-estimate)<=.05 and slope>=.75 and slope<=2.5 then
                ref.factor[i],ref.measured[i]=slope,true
            end
        end
    end
end

local function sample()
    if InCombatLockdown and InCombatLockdown() then return end
    local spec,primary=specialization()
    if not spec or not primaryKeys[primary] then return end
    local build,level,effective=buildAndLevel()
    if not build or effective~=level then return end
    local ref=character(primary)
    if not ref or ref.value[1]<=0 or ref.value[2]<=0 then return end
    local links,pending=itemLinks()
    if not links or pending>0 or not next(links) then return end
    local gear,_,missing=totals(links,nil,spec,primary,true)
    if not gear or missing>0 or gear[2]<=0 then return end
    ref.schema,ref.specID,ref.build,ref.level,ref.effective=1,spec,build,level,effective
    ref.gear,ref.time=gear,read(GetServerTime)
    fit(ref,gear)
    return {ref=ref,links=links,key=context()}
end

local function matches(a,b)
    if not a or not b or a.key~=b.key or a.ref.specID~=b.ref.specID or a.ref.level~=b.ref.level then return false end
    for _,slot in ipairs(slots) do if a.links[slot]~=b.links[slot] then return false end end
    for i=1,6 do
        if a.ref.value[i]~=b.ref.value[i] or a.ref.percent[i]~=b.ref.percent[i]
            or a.ref.gear[i]~=b.ref.gear[i] then return false end
    end
    return true
end

local function save(s)
    local ref=s.ref
    learn(ref,s.links,s.key)
    recent=s
    if not GearAtelierDB then GearAtelierDB={plans={},active=1,version=1} end
    GearAtelierDB.statProfiles=GearAtelierDB.statProfiles or {}
    -- Save just six numeric baselines per spec. Talent strings, auras and
    -- inventory links used for matching are kept in memory only.
    GearAtelierDB.statProfiles[ref.specID]=ref
    return true
end

function Stats.Capture()
    local s=sample()
    return s and save(s) or false
end

-- Never save the intermediate panel during a spec or gear switch.
local serial=0
function Stats.QueueCapture()
    serial=serial+1
    local id=serial
    Stats.deferred=false
    local function poll(previous,tries)
        if id~=serial then return end
        if InCombatLockdown() then Stats.deferred=true;return end
        local now=sample()
        if matches(previous,now) then
            save(now)
            if NS.Refresh then NS.Refresh() end
        elseif tries<4 then
            C_Timer.After(.8,function() poll(now,tries+1) end)
        end
    end
    C_Timer.After(.7,function() poll(nil,1) end)
end

local function waiting(rows,n)
    rows.pending=n
    rows.mode="pending"
    rows.note=("仍有 %d 件装备的属性待加载"):format(n)
    return rows
end
local function round(n)
    return n<0 and -math.floor(.5-n) or math.floor(.5+n)
end

-- A missing slot is empty. For inactive specs the comparison point is the
-- last real equipment worn with that spec, never the active spec's stats.
function Stats.Calculate(items,specID)
    local target,primary,active=specialization(specID)
    local rows={
        {key="primary",label=primaryNames[primary] or "主属性"},
        {key="stamina",label="耐力"},
        {key="haste",label="急速"},
        {key="crit",label="暴击"},
        {key="mastery",label="精通"},
        {key="versatility",label="全能"},
        mode="locked",pending=0,note="暂时无法读取角色属性",
    }
    if not primaryKeys[primary] or not target then rows.note="请先选择本职业专精";return rows end
    if InCombatLockdown and InCombatLockdown() then rows.note="战斗结束后刷新属性";return rows end

    local ref
    if active then
        ref=character(primary)
        if not ref then return rows end
    else
        ref=snapshot(target,primary)
    end
    local before,missing={},0
    if active or not ref then
        before,missing=itemLinks()
        if not before then return rows end
    end
    local after,unloaded=itemLinks(items)
    if not after then return rows end
    if missing+unloaded>0 then return waiting(rows,missing+unloaded) end
    local changed=false
    for _,slot in ipairs(slots) do
        if before[slot]~=after[slot] then changed=true;break end
    end

    local full=not active or ref.base[1]~=nil or ref.base[2]~=nil
    local old,new,pending=totals(before,after,target,primary,full)
    if not old then
        if not active or changed then return rows end
        full,old,new,pending=false,{0,0,0,0,0,0},{0,0,0,0,0,0},0
    end
    if pending>0 then
        -- Missing data on an unchanged item must never hide the real panel.
        if not active or changed then return waiting(rows,pending) end
        full=false
    end
    if active and full then
        fit(ref,old)
        local last=recent and recent.ref
        if last and last.specID==target and (last.measured[1] or last.measured[2])
            and recent.key==context() and oneSwap(recent.links,before)==0 then
            for i=1,2 do
                if last.measured[i] and ref.value[i]==last.value[i] and old[i]==last.gear[i] then
                    ref.factor[i],ref.measured[i]=last.factor[i],true
                end
            end
        end
    elseif not active and ref then
        old=ref.gear
    end

    for i,row in ipairs(rows) do
        local gearDelta=new[i]-old[i]
        if full then row.gearBefore,row.gearAfter=old[i],new[i] end
        row.gearDelta=gearDelta
        row.reference=ref and ref.value[i] or old[i]
        if ref then
            row.base=ref.base[i]
            row.factor=ref.factor[i]
            row.measured=ref.measured[i]
            row.referencePercent=ref.percent[i]
        end
        row.delta=round(gearDelta*(row.factor or 1))
        row.value=row.reference+row.delta
        if row.value<0 then row.value=nil
        elseif ref and i>=3 then row.percent=percentage(ref,i,row.value) end
    end

    if not active and not ref then
        rows.mode="gear"
        rows.note="暂无专精记录 · 仅统计装备属性"
        rows.detail="在游戏里实际切换到该专精，脱战后稍等几秒即可记录面板。现在只对比装备常驻数值，不包含角色基础值和天赋。"
    elseif not active then
        rows.mode="snapshot"
        rows.time=ref.time
        local stamp=ref.time and date and date("%m/%d %H:%M",ref.time)
        rows.note="按该专精"..(stamp and " "..stamp or " 上次").." 的实装记录估算"
        rows.detail="以该专精上次的角色面板为基础，计入当时生效的合剂、附魔和宝石加成。切到该专精后自动更新。"
    elseif changed then
        rows.mode="estimate"
        rows.note="按当前天赋与实装估算"
        rows.detail="以角色当前面板为基础，计入已生效的合剂、附魔和宝石加成。主属性和耐力按换装倍率估算，缺少可靠数据时按装备差值计算。"
    else
        rows.mode="live"
        rows.note="当前实装 · 含生效中的天赋与增益"
        rows.detail="直接读取角色当前面板，已计入生效中的合剂、附魔和宝石加成。鼠标移到属性行可查看具体数值。"
    end
    if rows.mode=="estimate" or rows.mode=="snapshot" then
        rows.detail=rows.detail.." 模拟换装时，附魔、宝石、套装和触发效果的变化不单独重算。"
    end
    return rows
end
