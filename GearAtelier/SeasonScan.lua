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

-- Known rotations supply missing instance keys on cold login. Never apply
-- these sizes, IDs or token ranges to a different season.
local rotations={
    [18]={display=2,firstToken=270910,raids={[1317]=1,[1320]=8,[1324]=1},
        map={[1877]=1030,[1762]=1041,[2521]=1202,[2813]=1304,
             [2859]=1309,[2825]=1311,[2923]=1313,[2993]=1322},
        keys={[249]=1762,[250]=1877,[399]=2521,[584]=2859,
              [585]=2923,[586]=2825,[587]=2813,[588]=2993}},
    [19]={display=3,firstToken=281871,raids={[1327]=8,[1328]=1},
        map={[725]=67,[1195]=558,[1841]=1022,[2284]=1189,
             [2451]=1197,[2811]=1300,[2874]=1315,[3062]=1329},
        keys={[541]=725,[169]=1195,[251]=1841,[380]=2284,
              [403]=2451,[558]=2811,[560]=2874,[593]=3062}},
}
local function cacheKey(sd)
    -- The UI season can arrive later and repeats across expansions. Use
    -- the global season ID for storage, and check the UI number if supplied.
    if type(sd)=="table" and positive(sd.season) and
        positive(sd.class) and type(sd.locale)=="string" then
        return table.concat({sd.season,sd.class,sd.locale},"/")
    end
end
local function identity()
    local season,display=NS.Advisor.SeasonKey()
    local _,_,class=UnitClass("player")
    if issecretvalue and issecretvalue(class) then return end
    local id={season=season,display=display,class=class,locale=GetLocale()}
    return cacheKey(id),id
end

function Scan.Saved()
    local key=identity()
    if not key or not GearAtelierDB then return end
    local sd=GearAtelierDB.seasonLoot
    local history=GearAtelierDB.seasonLootHistory
    if cacheKey(sd)~=key then sd=type(history)=="table" and history[key] end
    if cacheKey(sd)~=key or sd.schema~=1 or not sd.live or not NS.Advisor.MatchesSeason(sd) then return end
    if type(sd.dungeons)=="table" and type(sd.dungeonInstanceIDs)=="table" and
        type(sd.raids)=="table" and type(sd.instanceNames)=="table" then return sd end
end
local function blocked()
    if InCombatLockdown() then return "请在脱战后更新" end
    if IsInInstance and IsInInstance() then return "请在副本外更新" end
    if EncounterJournal and EncounterJournal:IsShown() then return "请先关闭冒险指南" end
    if job and job.key and identity()~=job.key then return "赛季或角色已变化，请重新更新" end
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
    local key,profile=identity()
    if not key or profile.class~=job.class then return nil,"赛季或职业信息尚未就绪" end
    job.key=key
    local knownSeason=rotations[profile.season]
    if knownSeason and profile.display and knownSeason.display~=profile.display then knownSeason=nil end
    job.rotation=knownSeason
    local cm=C_ChallengeMode or {}
    local maps=get(cm.GetMapTable) or {}
    local known,byMap,byName,seasonal,raids,weekly={},{},{},{},{},{}
    local kind=Enum and Enum.WeeklyRewardChestThresholdType and Enum.WeeklyRewardChestThresholdType.Raid
    if kind and C_WeeklyRewards then
        for i=1,3 do
            for _,row in ipairs(get(C_WeeklyRewards.GetActivityEncounterInfo,kind,i) or {}) do
                if positive(row.instanceID) then weekly[row.instanceID]=true end
            end
        end
    end
    local function raidSource(id,name)
        if positive(id) and name~="至暗之夜" and name~="Midnight" then raids[id]=true end
    end
    local function index(t,k,id)
        if not k then return end
        if t[k]==nil then t[k]=id elseif t[k]~=id then t[k]=false end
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
                known[id]={tier=t,name=name,map=map,raid=isRaid}
                if isRaid then
                    if active or weekly[id] or weekly[map] then raidSource(id,name) end
                elseif name~="史诗钥石地下城" and name~="傳奇鑰石地城" and name~="Mythic Keystone Dungeons"
                    and (not MYTHIC_PLUS_DUNGEONS or name~=MYTHIC_PLUS_DUNGEONS) then
                    if positive(map) then index(byMap,map,id) end
                    index(byName,name,id)
                    if active then seasonal[id]=true end
                end
            end
        end
    end
    local vc=VoidCoreDB and VoidCoreDB.ptrSeasons and VoidCoreDB.ptrSeasons[job.class]
    if type(vc)~="table" or not vc.live or vc.season~=profile.season or
        (vc.display and profile.display and vc.display~=profile.display) then
        vc=nil
    end
    if knownSeason then
        for id in pairs(knownSeason.raids) do raids[id]=true end
    elseif vc then
        for id in pairs(vc.raidInstanceIDs or {}) do raidSource(id,(vc.instanceNames or {})[id]) end
        for _,boss in pairs(vc.raids or {}) do
            raidSource(boss.instanceID,(vc.instanceNames or {})[boss.instanceID])
        end
    end
    if not next(raids) then return nil,"当季团本列表未就绪" end
    local chosen={}
    if #maps>0 then
        for _,cmID in ipairs(maps) do
            local name,_,_,_,_,map=get(cm.GetMapUIInfo,cmID)
            local expected=knownSeason and knownSeason.keys[cmID]
            if knownSeason and (not expected or positive(map) and map~=expected) then
                return nil,"钥石地图与当前赛季不符"
            end
            if not positive(map) then map=expected end
            local id=positive(map) and (byMap[map] or get(C_EncounterJournal.GetInstanceForGameMap,map))
            if not positive(id) then id=knownSeason and knownSeason.map[map] or byName[name] end
            if not positive(id) or chosen[id] or known[id] and known[id].raid then return nil,"钥石地图未就绪" end
            chosen[id]=true
        end
        if knownSeason and #maps~=#sorted(knownSeason.map) then return nil,"钥石地图尚未加载完整" end
    elseif knownSeason then
        for _,id in pairs(knownSeason.map) do chosen[id]=true end
    elseif vc and vc.dungeonInstanceIDs and #vc.dungeonInstanceIDs>0 then
        add(chosen,vc.dungeonInstanceIDs)
    else
        chosen=seasonal
    end
    if not next(chosen) then return nil,"当季地下城列表未就绪" end
    local previous=Scan.Saved()
    if previous and #sorted(chosen)<#previous.dungeonInstanceIDs then return nil,"钥石地图尚未加载完整" end
    local list,names,encounters={},{},{}
    local function source(id,raid)
        local info=known[id] or {}
        if not raid and knownSeason and positive(info.map) and knownSeason.map[info.map]~=id then return end
        local name=info.name or get(EJ_GetInstanceInfo,id)
        if not name or name=="" then return end
        names[id]=name
        if info.tier then EJ_SelectTier(info.tier) end
        EJ_SelectInstance(id)
        if raid then
            local count=0
            local expected=knownSeason and knownSeason.raids[id]
            local has=C_EncounterJournal.InstanceHasDifficultyID or EJ_IsValidInstanceDifficulty
            local myth,flex=get(has,16),get(has,233)
            local optional=expected==1 or (not expected and myth~=true)
            local skip=optional and myth==false and flex==false
            local difficulties={}
            for _,diff in ipairs({14,15,16}) do
                if diff==16 and not skip or diff~=16 and (expected or get(has,diff)~=false) then
                    difficulties[#difficulties+1]=diff
                end
            end
            if #difficulties==0 then return end
            for i=1,80 do
                local label,_,boss,_,_,parent=EJ_GetEncounterInfoByIndex(i,id)
                if not label then break end
                if not positive(boss) or (positive(parent) and parent~=id) or encounters[boss] then return end
                encounters[boss]=label
                count=count+1
                for _,diff in ipairs(difficulties) do
                    list[#list+1]={id=id,tier=info.tier,diff=diff,boss=boss,flex=optional and diff==16}
                end
            end
            if count==0 or expected and count~=expected then return end
        else
            list[#list+1]={id=id,tier=info.tier,diff=23}
        end
        return true
    end
    local dungeons=sorted(chosen)
    for _,id in ipairs(dungeons) do if not source(id,false) then return nil,"地下城列表未就绪" end end
    for _,id in ipairs(sorted(raids)) do if not source(id,true) then return nil,"团本列表未就绪" end end
    return list,{instanceNames=names,dungeonInstanceIDs=dungeons,dungeons={},raids={},
        raidEncounterCacheNames=encounters,season=profile.season,display=profile.display,class=job.class,
        locale=GetLocale(),build=select(2,GetBuildInfo()),schema=1}
end

local function wearable(id,raid)
    -- Five slot tokens for four armor types. The final boss's universal
    -- curio (270909) is not eligible for a Voidcore roll.
    local token=raid and job.rotation and job.rotation.firstToken
    if token and id>=token and id<token+20 then return true end
    if id==270909 or id==6948 or id==258045 then return false end
    local _,_,_,loc,_,class,sub=C_Item.GetItemInfoInstant(id)
    if not class then NS.Loot.Request(id);return end
    if (class~=2 and class~=4) or not loc or loc=="" or class==4 and sub==5 then return false end
    if get(C_Item.IsCosmeticItem,id) or get(C_Item.IsDecorItem,id) then return false end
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
        -- The guide normally uses base Mythic even for flex instances.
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
    task.links=task.links or {}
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
            if known[id] then
                result[id]=true
                local link=row.link
                if not (issecretvalue and issecretvalue(link)) and type(link)=="string"
                    and tonumber(link:match("item:(%d+)"))==id then task.links[id]=link end
            end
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
    local links={}
    for _,id in ipairs(all) do
        if task.links[id] then links[id]=task.links[id]
        elseif not job.rotation and task.tries<3 then return end
    end
    return {all=all,bySpec=bySpec,links=links},table.concat(parts,"/")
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
        bucket.links=bucket.links or {}
        for item,link in pairs(pool.links) do bucket.links[item]=link end
        local merged={all=sorted(bucket.all),bySpec={},links=bucket.links}
        for spec,list in pairs(pool.bySpec) do
            bucket[spec]=bucket[spec] or {}
            add(bucket[spec],list)
            merged.bySpec[spec]=sorted(bucket[spec])
        end
        data.dungeons[id]=merged
    else
        local r=data.raids[task.boss] or {instanceID=id,bySpec={},linksByDiff={}}
        data.raids[task.boss]=r
        r[task.diff]=pool.all
        r.bySpec[task.diff]=pool.bySpec
        r.linksByDiff[task.diff]=pool.links
        if task.flex then r.mythicJournalID=233 end
    end
end

local function publish()
    local sd=job.data
    local current,profile=identity()
    if cacheKey(sd)~=current or not NS.Advisor.MatchesSeason(sd) then return end
    sd.display=sd.display or profile.display
    local old=Scan.Saved()
    local found={}
    for _,id in ipairs(sd.dungeonInstanceIDs) do
        local d=sd.dungeons[id]
        if not d or #d.all==0 then return end
        local any=false
        for _,pool in pairs(d.bySpec) do if #pool>0 then any=true end end
        if not any then return end
        add(found,d.all)
    end
    local bosses,raidMatches,seen=0,{},{}
    for id in pairs(sd.raidEncounterCacheNames) do
        local boss=sd.raids[id]
        if not boss then return end
        local expected=job.rotation and job.rotation.raids[boss.instanceID]
        if expected and (not boss[14] or not boss[15] or expected>1 and not boss[16]) then return end
        if not boss[16] and boss[15] then sd.flexFallback=true end
        if old and old.raids[id] then
            for _,diff in ipairs({14,15,16}) do
                if old.raids[id][diff] and not boss[diff] then return end
            end
        end
        bosses=bosses+1
        for _,diff in ipairs({14,15,16}) do
            if boss[diff] then seen[diff]=true end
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
    if old then
        for id in pairs(old.raids) do if not sd.raids[id] then return end end
    end
    for diff in pairs(seen) do
        for _,spec in ipairs(job.specs) do
            if not (raidMatches[diff] and raidMatches[diff][spec.id]) then return end
        end
    end
    sd.items=#sorted(found)
    sd.bosses=bosses
    sd.time=get(time) or get(GetServerTime)
    sd.live=true
    if not GearAtelierDB then GearAtelierDB={plans={},active=1,version=1} end
    local previous=GearAtelierDB.seasonLoot
    local key=cacheKey(previous)
    local history=GearAtelierDB.seasonLootHistory
    if type(history)~="table" then history={} end
    if key and key~=job.key then history[key]=previous end
    history[job.key]=nil
    GearAtelierDB.seasonLootHistory=history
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
