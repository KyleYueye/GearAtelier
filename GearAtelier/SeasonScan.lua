local _,NS=...
local Scan={}
NS.SeasonScan=Scan
local job
local function get(fn,...)
    if not fn then return end
    local ok,a,b,c,d,e,f=pcall(fn,...)
    if ok and not (issecretvalue and issecretvalue(a)) then return a,b,c,d,e,f end
end
local function positive(x) return type(x)=="number" and x>0 end
local function sorted(set)
    local result={}
    for id in pairs(set) do result[#result+1]=id end
    table.sort(result)
    return result
end
local function add(dest,list)
    for _,id in ipairs(list) do dest[id]=true end
end

-- S3, 12.2. These are instance keys, never a baked loot table. The PTR
-- sometimes exposes the guide before populating ChallengeMode's map list.
local mapToJournal={[725]=67,[1195]=558,[1841]=1022,[2284]=1189,
    [2451]=1197,[2811]=1300,[2874]=1315,[3062]=1329}
local cmToMap={[541]=725,[169]=1195,[251]=1841,[380]=2284,
    [403]=2451,[558]=2811,[560]=2874,[593]=3062}

function Scan.Saved()
    local sd=GearAtelierDB and GearAtelierDB.seasonLoot
    if type(sd)~="table" or sd.schema~=1 or not sd.live or not NS.Advisor.IsSeasonThree(sd) then return end
    local _,_,class=UnitClass("player")
    if (issecretvalue and issecretvalue(class)) or class~=sd.class or sd.locale~=GetLocale() then return end
    if type(sd.dungeons)=="table" and type(sd.dungeonInstanceIDs)=="table" and
        type(sd.raids)=="table" and type(sd.instanceNames)=="table" then return sd end
end
local function blocked()
    if InCombatLockdown() then return "请在脱战后更新" end
    if IsInInstance and IsInInstance() then return "请在副本外更新" end
    if EncounterJournal and EncounterJournal:IsShown() then return "请先关闭冒险指南" end
    if not NS.Advisor.IsSeasonThree() then return "仅支持第 3 赛季" end
end

-- Some builds don't expose the last selection via getters. Track user
-- selections as a fallback; never hold the journal across timer callbacks.
local inside,lastInstance,lastBoss,lastClass,lastSpec
if hooksecurefunc then
    if EJ_SelectInstance then hooksecurefunc("EJ_SelectInstance",function(id)
        if not inside then lastInstance,lastBoss=id,nil end
    end) end
    if EJ_SelectEncounter then hooksecurefunc("EJ_SelectEncounter",function(id)
        if not inside then lastBoss=id end
    end) end
    if EJ_SetLootFilter then hooksecurefunc("EJ_SetLootFilter",function(c,s)
        if not inside then lastClass,lastSpec=c,s end
    end) end
end
local function journal(fn,...)
    local ej=C_EncounterJournal
    local tier=get(EJ_GetCurrentTier)
    local instance=get(EJ_GetCurrentInstance) or lastInstance or (EncounterJournal and EncounterJournal.instanceID)
    local boss=get(EJ_GetCurrentEncounter) or lastBoss or (EncounterJournal and EncounterJournal.encounterID)
    local diff=get(EJ_GetDifficulty)
    local class,spec=get(EJ_GetLootFilter)
    local slot=get(ej.GetSlotFilter)
    inside=true
    local ok,a,b=pcall(fn,...)
    if positive(tier) then get(EJ_SelectTier,tier) end
    if positive(instance) then get(EJ_SelectInstance,instance) end
    if positive(diff) then get(EJ_SetDifficulty,diff) end
    if positive(instance) and positive(boss) then get(EJ_SelectEncounter,boss) end
    if slot~=nil then get(ej.SetSlotFilter,slot) end
    get(EJ_SetLootFilter,class or lastClass or 0,spec or lastSpec or 0)
    inside=false
    if ok then return a,b end
    return nil,"冒险指南读取失败"
end

local function discover()
    local cm=C_ChallengeMode or {}
    local maps=get(cm.GetMapTable) or {}
    local known,byMap,byName,seasonal={},{},{},{}
    local raids={[1327]=true,[1328]=true}
    local weekly={}
    local kind=Enum and Enum.WeeklyRewardChestThresholdType and Enum.WeeklyRewardChestThresholdType.Raid
    if kind and C_WeeklyRewards then
        for i=1,3 do
            for _,r in ipairs(get(C_WeeklyRewards.GetActivityEncounterInfo,kind,i) or {}) do
                if positive(r.instanceID) then weekly[r.instanceID]=true end
            end
        end
    end
    for t=1,get(EJ_GetNumTiers) or 0 do
        EJ_SelectTier(t)
        local title=get(EJ_GetTierInfo,t) or ""
        local active=title:find("当前赛季",1,true) or title:find("本赛季",1,true)
            or title:find("當前賽季",1,true) or title:lower():find("current season",1,true)
        for _,isRaid in ipairs({false,true}) do
            for i=1,160 do
                local id,name,_,_,_,_,_,_,_,_,map=EJ_GetInstanceByIndex(i,isRaid)
                if not positive(id) then break end
                if not positive(map) then map=select(10,EJ_GetInstanceInfo(id)) end
                known[id]={tier=t,name=name,map=map}
                if isRaid then
                    if (weekly[id] or weekly[map]) and positive(map) then raids[id]=true end
                elseif positive(map) then
                    byMap[map]=id
                    if name then byName[name]=id end
                    if active then seasonal[id]=true end
                end
            end
        end
    end
    local chosen={}
    if #maps>0 then
        for _,key in ipairs(maps) do
            local name,_,_,_,_,map=get(cm.GetMapUIInfo,key)
            if not positive(map) then map=cmToMap[key] end
            local id=byMap[map] or mapToJournal[map] or byName[name]
            if not id and map then id=get(C_EncounterJournal.GetInstanceForGameMap,map) end
            if not positive(id) or chosen[id] then return nil,"钥石地图未就绪" end
            chosen[id]=true
        end
        if #maps<8 then return nil,"钥石地图尚未加载完整" end
    elseif #sorted(seasonal)==8 then
        chosen=seasonal
    else
        for _,id in pairs(mapToJournal) do chosen[id]=true end
    end
    local list,names,encounters={},{},{}
    local function source(id,raid)
        local info=known[id] or {}
        local name=info.name or get(EJ_GetInstanceInfo,id)
        if not name or name=="" then return end
        names[id]=name
        if info.tier then EJ_SelectTier(info.tier) end
        EJ_SelectInstance(id)
        if raid then
            local count=0
            for i=1,80 do
                local label,_,boss,_,_,parent=EJ_GetEncounterInfoByIndex(i,id)
                if not label then break end
                if not positive(boss) or (positive(parent) and parent~=id) or encounters[boss] then return end
                encounters[boss]=label
                count=count+1
                for _,diff in ipairs({14,15,16}) do
                    list[#list+1]={id=id,tier=info.tier,diff=diff,boss=boss,flex=id==1328 and diff==16}
                end
            end
            if count<(id==1327 and 8 or 1) then return end
        else
            list[#list+1]={id=id,tier=info.tier,diff=23}
        end
        return true
    end
    local dungeons=sorted(chosen)
    for _,id in ipairs(dungeons) do if not source(id,false) then return nil,"地下城列表未就绪" end end
    for _,id in ipairs(sorted(raids)) do if not source(id,true) then return nil,"团本列表未就绪" end end
    return list,{instanceNames=names,dungeonInstanceIDs=dungeons,dungeons={},raids={},
        raidEncounterCacheNames=encounters,season=19,display=3,class=job.class,
        locale=GetLocale(),build=select(2,GetBuildInfo()),schema=1}
end

local function wearable(id,raid)
    if raid and id>=281871 and id<=281890 then return true end
    local _,_,_,loc,_,class,sub=C_Item.GetItemInfoInstant(id)
    if not class then NS.Loot.Request(id);return end
    if (class~=2 and class~=4) or not loc or loc=="" or class==4 and sub==5 then return false end
    if get(C_Item.IsCosmeticItem,id) then return false end
    for _,slot in ipairs(NS.Plans.slots) do
        if NS.Loot.Fits(loc,slot,72) then return true end
    end
    return false
end
local function selectSource(task)
    if task.tier then EJ_SelectTier(task.tier) end
    EJ_SelectInstance(task.id)
    local diff=task.diff
    if task.flex then
        -- The guide uses the base difficulty on some PTR builds even
        -- though MapDifficulty advertises the flex variant.
        diff=task.tries>4 and 233 or get(C_EncounterJournal.GetBaseDifficultyID,233) or 16
        if not positive(diff) then diff=16 end
    end
    EJ_SetDifficulty(diff)
    local actual=EJ_GetDifficulty()
    if actual~=task.diff and not (task.flex and actual==233) then return false end
    if task.boss then EJ_SelectEncounter(task.boss) end
    local ej=C_EncounterJournal
    if ej.GetSlotFilter and ej.SetSlotFilter and ej.ResetSlotFilter then ej.ResetSlotFilter() end
    return true
end

local function read(task)
    if not selectSource(task) then return end
    local known={}
    local function pool(class,spec)
        EJ_SetLootFilter(class,spec)
        local n=EJ_GetNumLoot()
        if not n or (class==0 and n==0 and not task.parts) then return end
        local result={}
        for i=1,n do
            local row=C_EncounterJournal.GetLootInfoByIndex(i)
            local id=row and row.itemID
            if not positive(id) or task.boss and positive(row.encounterID) and row.encounterID~=task.boss then return end
            if class==0 then known[id]=wearable(id,task.diff~=23) end
            if known[id]==nil then return end
            if known[id] then result[id]=true end
        end
        return sorted(result)
    end
    local all=pool(0,0)
    if not all or #all==0 and not task.parts then return end
    local parts,bySpec,matched={table.concat(all,",")},{},0
    for _,spec in ipairs(job.specs) do
        local ids=pool(job.class,spec.id)
        if not ids then return end
        matched=matched+#ids
        bySpec[spec.id]=ids
        parts[#parts+1]=table.concat(ids,",")
    end
    if matched==0 and not task.boss then return end
    return {all=all,bySpec=bySpec},table.concat(parts,"/")
end

local function splitDungeon(task)
    if not selectSource(task) then return end
    local tasks,parts={},{}
    for i=1,60 do
        local name,_,id,_,_,parent=EJ_GetEncounterInfoByIndex(i,task.id)
        if not name then break end
        if not positive(id) or positive(parent) and parent~=task.id then return end
        tasks[#tasks+1]={id=task.id,tier=task.tier,diff=23,boss=id,parts=parts}
    end
    if #tasks>0 then return tasks end
end

local function accept(task,pool)
    local data=job.data
    local id=task.id
    if task.diff==23 then
        if not task.parts then data.dungeons[id]=pool;return end
        local bucket=task.parts
        bucket.all=bucket.all or {}
        add(bucket.all,pool.all)
        local merged={all=sorted(bucket.all),bySpec={}}
        for spec,list in pairs(pool.bySpec) do
            bucket[spec]=bucket[spec] or {}
            add(bucket[spec],list)
            merged.bySpec[spec]=sorted(bucket[spec])
        end
        data.dungeons[id]=merged
    else
        local r=data.raids[task.boss] or {instanceID=id,bySpec={}}
        data.raids[task.boss]=r
        r[task.diff]=pool.all
        r.bySpec[task.diff]=pool.bySpec
        if task.flex then r.mythicJournalID=233 end
    end
end

local function publish()
    local sd=job.data
    local found={}
    for _,id in ipairs(sd.dungeonInstanceIDs) do
        local d=sd.dungeons[id]
        if not d or #d.all==0 then return end
        local any=false
        for _,pool in pairs(d.bySpec) do if #pool>0 then any=true end end
        if not any then return end
        add(found,d.all)
    end
    local bosses,raidMatches=0,{}
    for id in pairs(sd.raidEncounterCacheNames) do
        local boss=sd.raids[id]
        if not boss or not boss[14] or not boss[15] or (not boss[16] and boss.instanceID~=1328) then return end
        bosses=bosses+1
        for _,diff in ipairs({14,15,16}) do
            add(found,boss[diff] or {})
            for spec,list in pairs(boss.bySpec[diff] or {}) do
                if #list>0 then
                    raidMatches[diff]=raidMatches[diff] or {}
                    raidMatches[diff][spec]=true
                end
            end
        end
    end
    -- An individual encounter may have no loot for a spec. An empty
    -- spec across the entire difficulty indicates a failed filter read.
    for _,diff in ipairs({14,15,16}) do
        for _,spec in ipairs(job.specs) do
            if not (raidMatches[diff] and raidMatches[diff][spec.id]) then return end
        end
    end
    sd.items=#sorted(found)
    sd.bosses=bosses
    sd.time=get(time) or get(GetServerTime)
    sd.live=true
    GearAtelierDB.seasonLoot=sd
    return ("更新完成   %d 个地下城 · %d 个团本首领 · %d 件装备及兑换物"):format(#sd.dungeonInstanceIDs,bosses,sd.items)
end

local function notify()
    if Scan.OnChange then Scan.OnChange(job) end
end
local function finish(message,success)
    job=nil
    Scan.lastMessage=message
    notify()
    NS.Refresh()
    NS.Notify(message,success and "mint" or "red")
end
local function step()
    local reason=blocked()
    if reason then finish(reason);return end
    if not job.tasks then
        job.discovery=job.discovery+1
        local tasks,data=journal(discover)
        if not tasks then
            if job.discovery<5 then return .5 end
            finish(data or "赛季列表未就绪");return
        end
        job.tasks,job.data,job.index=tasks,data,1
        return .05
    end
    local task=job.tasks[job.index]
    if not task then
        local message=publish()
        finish(message or "掉落数据不完整，未保存",message~=nil)
        return
    end
    task.tries=(task.tries or 0)+1
    local result,key=journal(read,task)
    if result and task.signature==key then
        accept(task,result)
    elseif task.diff==23 and not task.boss and task.tries==6 then
        local parts=journal(splitDungeon,task)
        if parts then
            for i,part in ipairs(parts) do table.insert(job.tasks,job.index+i,part) end
        else return .2 end
    elseif task.tries<10 then
        task.signature=result and key or nil
        return task.tries==1 and .08 or .20
    else
        -- Shared encounter loot can still be previewed from 15. Never
        -- fabricate a Mythic bank or discard a previously scanned one.
        local old=Scan.Saved()
        if not task.flex or (old and old.raids[task.boss] and old.raids[task.boss][16]) then
            local name=job.data.raidEncounterCacheNames[task.boss] or job.data.instanceNames[task.id]
            finish((name or "副本").." · 未读到完整掉落，未保存");return
        end
        job.data.flexFallback=true
    end
    job.index=job.index+1
    return .035
end
local function tick(current)
    if job~=current then return end
    local ok,delay=pcall(step)
    if not ok then finish("读取失败，原掉落数据已保留");return end
    if delay and job==current then
        notify()
        C_Timer.After(delay,function() tick(current) end)
    end
end
function Scan.Toggle()
    if job then finish("已取消更新");return end
    local reason=blocked()
    if reason then NS.Notify(reason,"red");return end
    if not (C_EncounterJournal and C_EncounterJournal.GetLootInfoByIndex and EJ_GetNumLoot
        and EJ_SelectInstance and EJ_SetDifficulty and EJ_SetLootFilter and EJ_GetDifficulty) then
        NS.Notify("冒险指南暂不可用","red");return
    end
    local _,_,class=UnitClass("player")
    local specs=NS.Plans.Specs()
    if not class or #specs==0 then NS.Notify("等待读取角色专精","red");return end
    job={class=class,specs=specs,discovery=0}
    get(C_MythicPlus and C_MythicPlus.RequestMapInfo)
    get(C_ChallengeMode and C_ChallengeMode.RequestMapInfo)
    notify()
    local current=job
    C_Timer.After(.25,function() tick(current) end)
end
function Scan.Busy() return job~=nil end
