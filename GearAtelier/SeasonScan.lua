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
        type(sd.raids)=="table" and type(sd.instanceNames)=="table" then
        if NS.Advisor.InvalidDungeons(sd) then return nil,true end
        return sd
    end
end
local function blocked()
    if InCombatLockdown() then return "请在脱战后更新" end
    if IsInInstance and IsInInstance() then return "请在副本外更新" end
    if EncounterJournal and EncounterJournal:IsShown() then return "请先关闭冒险指南" end
    if job and job.key and identity()~=job.key then return "赛季或角色已变化，请重新更新" end
end

-- Some builds expose only the selected game map. Hooks also let us yield
-- ownership immediately if another addon or the player changes the page.
local inside,lastInstance,lastBoss,lastClass,lastSpec
local function freshness()
    return EJ_IsLootListOutOfDate or (C_EncounterJournal and C_EncounterJournal.IsLootListOutOfDate)
end
local function canWait()
    -- A client without the freshness API may still load asynchronously.
    -- When hooks are available we can hold the page and yield on real navigation.
    return freshness() or hooksecurefunc
end
local function currentInstance()
    local id=get(EJ_GetCurrentInstance)
    if positive(id) then return id end
    if EJ_GetInstanceInfo and C_EncounterJournal.GetInstanceForGameMap then
        local map=get(function() return select(10,EJ_GetInstanceInfo()) end)
        if positive(map) then return get(C_EncounterJournal.GetInstanceForGameMap,map) end
    end
end
local function changed()
    if job then
        job.restore=nil
        job.filterClass,job.filterSpec=nil,nil
    end
end
if hooksecurefunc then
    if EJ_SelectInstance then hooksecurefunc("EJ_SelectInstance",function(id)
        if not inside then changed();lastInstance,lastBoss=id,nil end
    end) end
    if EJ_SelectEncounter then hooksecurefunc("EJ_SelectEncounter",function(id)
        if not inside then changed();lastBoss=id end
    end) end
    if EJ_SetLootFilter then hooksecurefunc("EJ_SetLootFilter",function(c,s)
        if not inside then
            -- Reapplying the same filter doesn't change the page we own.
            if job and job.restore and job.filterClass==c and job.filterSpec==(s or 0)
                and not (EncounterJournal and EncounterJournal:IsShown()) then return end
            changed();lastClass,lastSpec=c,s
        end
    end) end
    if EJ_SetDifficulty then hooksecurefunc("EJ_SetDifficulty",function() if not inside then changed() end end) end
    if EJ_SelectTier then hooksecurefunc("EJ_SelectTier",function() if not inside then changed() end end) end
end
local function saveJournal()
    local ej=C_EncounterJournal
    local tier=get(EJ_GetCurrentTier)
    local instance=currentInstance() or lastInstance or (EncounterJournal and EncounterJournal.instanceID)
    local boss=get(EJ_GetCurrentEncounter) or lastBoss or (EncounterJournal and EncounterJournal.encounterID)
    local diff=get(EJ_GetDifficulty)
    local class,spec=get(EJ_GetLootFilter)
    local slot=get(ej.GetSlotFilter)
    return function()
        if positive(tier) then get(EJ_SelectTier,tier) end
        if positive(instance) then get(EJ_SelectInstance,instance) end
        if positive(diff) then get(EJ_SetDifficulty,diff) end
        if positive(instance) and positive(boss) then get(EJ_SelectEncounter,boss) end
        if slot~=nil then get(ej.SetSlotFilter,slot) end
        get(EJ_SetLootFilter,class or lastClass or 0,spec or lastSpec or 0)
    end
end
local function release()
    local restore=job and job.restore
    if not restore then return end
    job.restore=nil
    job.filterClass,job.filterSpec=nil,nil
    if EncounterJournal and EncounterJournal:IsShown() then return end
    inside=true
    pcall(restore)
    inside=false
end

local waiting={}
local function journal(fn,task)
    local resumed=job.restore~=nil
    if not resumed then job.restore=saveJournal() end
    inside=true
    local ok,a,b=pcall(fn,task,resumed)
    inside=false
    -- Keep a pending page through the confirming read, including on clients
    -- that provide hooks but no freshness indicator.
    local hold=ok and canWait() and task and
        (b==waiting or (a and b and task.signature~=b))
    if not hold then release() end
    if ok then return a,b end
    if task then task.reason="指南接口读取失败" end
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
    end
    -- A new raid can appear in the current class cache before the weekly
    -- rewards page lists it. Confirm additions against the client's journal.
    if vc and (type(vc.cache)~="table" or not vc.cache.class or vc.cache.class==job.class) then
        local function cachedRaid(id)
            local info=known[id]
            if info and info.raid then raidSource(id,info.name)
            elseif not knownSeason and not info then raidSource(id,(vc.instanceNames or {})[id]) end
        end
        for id in pairs(vc.raidInstanceIDs or {}) do cachedRaid(id) end
        for _,boss in pairs(vc.raids or {}) do cachedRaid(boss.instanceID) end
    end
    if not next(raids) then return nil,"当季团本列表未就绪" end
    local chosen={}
    if #maps>0 then
        local seen={}
        for _,cmID in ipairs(maps) do
            if not positive(cmID) or seen[cmID] then return nil,"钥石地图未就绪" end
            seen[cmID]=true
            local name,_,_,_,_,map=get(cm.GetMapUIInfo,cmID)
            local expected=knownSeason and knownSeason.keys[cmID]
            if expected and positive(map) and map~=expected then
                return nil,"钥石地图与当前赛季不符"
            end
            if not positive(map) then map=expected end
            local id=positive(map) and (byMap[map] or get(C_EncounterJournal.GetInstanceForGameMap,map))
            if expected then
                local required=knownSeason.map[expected]
                if positive(id) and id~=required then return nil,"钥石地图与当前赛季不符" end
                id=required
            elseif knownSeason then
                -- A new key needs both a real map and an EJ mapping. Never
                -- substitute an unknown key for a missing baseline dungeon.
                if not positive(map) or knownSeason.map[map] or not positive(id) then
                    return nil,"钥石地图与当前赛季不符"
                end
            elseif not positive(id) then id=byName[name] end
            if not positive(id) or chosen[id] or known[id] and known[id].raid then return nil,"钥石地图未就绪" end
            chosen[id]=map or true
        end
        if knownSeason then
            for cmID in pairs(knownSeason.keys) do
                if not seen[cmID] then return nil,"钥石地图尚未加载完整" end
            end
        end
    elseif knownSeason then
        for map,id in pairs(knownSeason.map) do chosen[id]=map end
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
        if not raid and positive(chosen[id]) and positive(info.map) and info.map~=chosen[id] then return end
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
            if count==0 or expected and count<expected then return end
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

-- Compare only observations of the same item, source and difficulty.
-- Keep a resolved exceptional drop over a generic or still-loading link.
local function preferLink(id,source,kind,old,new)
    if old==new or not old then return new end
    if new and NS.Loot.VerifiedDirectLink(id,source,new,kind) then return new end
    local verified,_,status=NS.Loot.VerifiedDirectLink(id,source,old,kind)
    if verified or status=="loading" and new and new:find(":1:3524:",1,true)
        and not old:find(":1:3524:",1,true) then return old end
    return new
end

local function setFilter(class,spec)
    job.filterClass,job.filterSpec=class,spec
    EJ_SetLootFilter(class,spec)
end

-- There are two complete reads. Remember the furthest *confirmed* step
-- within them. Repeating the same step never buys unlimited retry time.
local function advanced(task,stage)
    if task.signature then stage=stage+#job.specs+1 end
    if stage>(task.progress or 0) then
        task.progress,task.stalled=stage,0
    end
end
local function read(task,resumed)
    task.reason="等待副本页面"
    task.filter=nil
    if not resumed then
        task.pass=nil
        if not selectSource(task) then task.reason="难度切换未完成";return end
        -- Kick off the asynchronous list request. Leave a newly selected
        -- instance in place for a tick instead of immediately undoing it.
        if canWait() and not task.primed then
            setFilter(0,0)
            EJ_GetNumLoot()
            task.primed=true
            return nil,waiting
        end
    end
    local current=currentInstance()
    if positive(current) and current~=task.id then return nil,waiting end
    local diff=get(EJ_GetDifficulty)
    if diff~=task.diff and not (task.flex and diff==233) then task.reason="难度已切换";return end
    -- A successful switch can still expose the previous instance's rows.
    -- Retry those reads, then let the existing per-boss fallback take over.
    local encounters
    if not task.boss then
        for i=1,60 do
            local name,_,boss,_,_,parent=EJ_GetEncounterInfoByIndex(i,task.id)
            if not name then break end
            if not positive(boss) or positive(parent) and parent~=task.id then
                task.reason="首领列表尚未切换"
                return nil,waiting
            end
            encounters=encounters or {}
            encounters[boss]=true
        end
    end
    -- A spec filter can finish loading after the unfiltered list. Resume
    -- that filter instead of restarting the whole sequence on every tick.
    local pass=task.pass or {known={},bySpec={}}
    task.pass=pass
    local known,owners=pass.known,{}
    task.links=task.links or {}
    local function pool(class,spec)
        task.filter=spec
        task.reason="等待筛选结果"
        local c,s=get(EJ_GetLootFilter)
        if job.filterClass~=class or job.filterSpec~=spec then
            -- Poll a requested filter without submitting it over and over
            -- when the readback still describes the previous spec.
            if c~=class or (s or 0)~=spec then setFilter(class,spec)
            else job.filterClass,job.filterSpec=class,spec end
        end
        local n=EJ_GetNumLoot()
        c,s=get(EJ_GetLootFilter)
        if c and (c~=class or (s or 0)~=spec) then return end
        -- Zero matching items for a spec is valid. An unfiltered empty
        -- encounter is not proof that this boss has no loot.
        if not n then task.reason="掉落列表未加载";return end
        if class==0 then pass.empty=nil end
        if class==0 and n==0 then
            task.reason="掉落列表为空"
            if not (task.parts and task.parts.prior and task.tries>=4) then return end
            -- Some encounters really have no table. Only allow this case
            -- if the finished merge can be checked against this build.
            pass.empty=true
        end
        local result={}
        for i=1,n do
            local row=C_EncounterJournal.GetLootInfoByIndex(i)
            local id=row and row.itemID
            if not positive(id) then task.reason="等待掉落详情";return end
            local boss=row.encounterID
            if positive(boss) and ((task.boss and boss~=task.boss) or (encounters and not encounters[boss])) then
                task.reason="掉落属于其他首领"
                return
            end
            if positive(boss) and not owners[boss] then
                local _,_,_,_,_,parent=get(EJ_GetEncounterInfo,boss)
                if positive(parent) and parent~=task.id then task.reason="掉落属于其他副本";return end
                owners[boss]=true
            end
            if class==0 then known[id]=wearable(id,task.diff~=23) end
            if known[id]==nil then task.reason=class==0 and "物品信息未加载" or "筛选结果与总表不符";return end
            if known[id] then
                result[id]=true
                local link=row.link
                if not (issecretvalue and issecretvalue(link)) and type(link)=="string"
                    and tonumber(link:match("item:(%d+)"))==id and link~=task.links[id] then
                    -- A later spec pass can return the generic journal link.
                    if task.diff==16 or task.diff==23 then
                        local raid=task.diff==16
                        link=preferLink(id,raid and task.boss or task.id,raid and "raid" or "dungeon",task.links[id],link)
                    end
                    task.links[id]=link
                end
            end
        end
        if get(freshness())==true then task.reason="掉落列表仍在加载";return end
        return sorted(result)
    end
    local all=pass.all or pool(0,0)
    if not all then return nil,waiting end
    if #all==0 and not task.parts then task.reason="未取得可用装备";return nil,waiting end
    pass.all=all
    if task.diff==23 and not task.boss then task.observed=all end
    advanced(task,1)
    local parts,bySpec,matched={table.concat(all,",")},pass.bySpec,0
    for index,spec in ipairs(job.specs) do
        local ids=bySpec[spec.id] or pool(job.class,spec.id)
        if not ids then return nil,waiting end
        advanced(task,index+1)
        matched=matched+#ids
        bySpec[spec.id]=ids
        parts[#parts+1]=table.concat(ids,",")
    end
    task.pass=nil
    if matched==0 and not task.boss then task.reason="所有专精均未读到装备";return nil,waiting end
    local links={}
    for _,id in ipairs(all) do
        if task.links[id] then links[id]=task.links[id]
        elseif not job.rotation and task.tries<3 then return end
    end
    return {all=all,bySpec=bySpec,links=links,empty=pass.empty},table.concat(parts,"/")
end

local function splitDungeon(task)
    if not selectSource(task) then return end
    local tasks,parts={},{expected=task.observed}
    local saved=Scan.Saved()
    if saved and saved.build==job.data.build then parts.prior=saved.dungeons[task.id] end
    for i=1,60 do
        local name,_,id,_,_,parent=EJ_GetEncounterInfoByIndex(i,task.id)
        if not name then break end
        if not positive(id) or positive(parent) and parent~=task.id then return end
        tasks[#tasks+1]={id=task.id,tier=task.tier,diff=23,boss=id,bossName=name,parts=parts}
    end
    if #tasks>0 then parts.remaining=#tasks;return tasks end
end

local function covered(list,set)
    for _,id in ipairs(list or {}) do
        if not set[id] then return false end
    end
    return true
end

local function accept(task,pool)
    local data=job.data
    local id=task.id
    if task.diff==23 then
        if not task.parts then data.dungeons[id]=pool;return end
        local bucket=task.parts
        if pool.empty then bucket.emptyBoss=bucket.emptyBoss or task.bossName end
        bucket.all=bucket.all or {}
        add(bucket.all,pool.all)
        bucket.remaining=bucket.remaining-1
        bucket.links=bucket.links or {}
        for item,link in pairs(pool.links) do
            bucket.links[item]=preferLink(item,id,"dungeon",bucket.links[item],link)
        end
        for spec,list in pairs(pool.bySpec) do
            bucket[spec]=bucket[spec] or {}
            add(bucket[spec],list)
        end
        if bucket.remaining~=0 then return end
        if not covered(bucket.expected,bucket.all) then
            return data.instanceNames[id].." · 首领掉落与副本总表不符，未保存"
        end
        if bucket.emptyBoss then
            local prior=bucket.prior
            local complete=prior and covered(prior.all,bucket.all)
            for _,spec in ipairs(job.specs) do
                complete=complete and prior.bySpec and prior.bySpec[spec.id]
                    and covered(prior.bySpec[spec.id],bucket[spec.id])
            end
            if not complete then
                return data.instanceNames[id].." · "..bucket.emptyBoss.." · 首领掉落为空，未保存"
            end
        end
        local merged={all=sorted(bucket.all),bySpec={},links=bucket.links}
        for _,spec in ipairs(job.specs) do merged.bySpec[spec.id]=sorted(bucket[spec.id]) end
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

local function keepDrops(items,id,kind,prior,links)
    if not prior or not links then return end
    for _,item in ipairs(items or {}) do
        links[item]=preferLink(item,id,kind,prior[item],links[item])
    end
end

local function publish()
    local sd=job.data
    local current,profile=identity()
    if cacheKey(sd)~=current or not NS.Advisor.MatchesSeason(sd) then return end
    if NS.Advisor.InvalidDungeons(sd) then return nil,"多个地下城返回相同掉落，已保留原数据" end
    sd.display=sd.display or profile.display
    local old=Scan.Saved()
    local found={}
    for _,id in ipairs(sd.dungeonInstanceIDs) do
        local d=sd.dungeons[id]
        if not d or #d.all==0 then return nil,(sd.instanceNames[id] or "地下城").." · 首领掉落不完整，未保存" end
        if old and old.build==sd.build and old.dungeons[id] then
            keepDrops(d.all,id,"dungeon",old.dungeons[id].links,d.links)
        end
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
            -- Reuse a verified link only for a still-present Mythic drop
            -- of the same encounter and build. Never bring back a removed ID.
            local previous=old.raids[id].linksByDiff
            if previous and old.build==sd.build and old.raids[id].instanceID==boss.instanceID then
                keepDrops(boss[16],id,"raid",previous[16],boss.linksByDiff[16])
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
    release()
    job=nil
    Scan.lastMessage=message
    if success then Scan.lastFailure=nil
    elseif message~="已取消更新" then Scan.lastFailure=message end
    notify()
    NS.Refresh()
    NS.Notify(message,success and "mint" or "red")
end
local function failedSource(task)
    local name=job.data.instanceNames[task.id] or "副本"
    local boss=task.bossName or job.data.raidEncounterCacheNames[task.boss]
    if boss then name=name.." · "..boss end
    local filter
    if task.filter==0 then filter="全部掉落"
    elseif task.filter then
        for _,spec in ipairs(job.specs) do
            if spec.id==task.filter then filter=spec.name or tostring(spec.id);break end
        end
    end
    local detail=task.reason or "掉落未稳定"
    return name.." · "..(filter and filter.." · " or "")..detail.."，未保存"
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
        local message,why=publish()
        finish(message or why or "掉落数据不完整，未保存",message~=nil)
        return
    end
    task.tries=(task.tries or 0)+1
    task.stalled=(task.stalled or 0)+1
    local retry=canWait() and 12 or 6
    local limit=canWait() and 24 or 10
    local result,key=journal(read,task)
    if result and task.signature==key then
        local problem=accept(task,result)
        if problem then finish(problem);return end
    elseif not result and task.diff==23 and not task.boss and not task.signature
        and task.stalled==retry then
        -- Split only a genuinely stalled first read. Never throw away a
        -- complete dungeon pass while its spec filters are being confirmed.
        release()
        local parts=journal(splitDungeon,task)
        if parts then
            for i,part in ipairs(parts) do table.insert(job.tasks,job.index+i,part) end
        else return .2 end
    elseif task.stalled<limit and task.tries<limit*(#job.specs+2) then
        if result then
            task.signature=key
            task.reason="两次掉落列表不一致"
        elseif key~=waiting or not job.restore then
            task.signature=nil
        end
        if task.stalled==retry and not task.signature then release() end
        return task.tries==1 and .08 or .20
    else
        release()
        -- Shared encounter loot can still be previewed from 15. Never
        -- fabricate a Mythic bank or discard a previously scanned one.
        local old=Scan.Saved()
        if not task.flex or (old and old.raids[task.boss] and old.raids[task.boss][16]) then
            finish(failedSource(task));return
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
    if not EncounterJournal then
        if EncounterJournal_LoadUI then get(EncounterJournal_LoadUI)
        elseif C_AddOns then get(C_AddOns.LoadAddOn,"Blizzard_EncounterJournal") end
    end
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
