local addon,NS=...
local W,P=NS.W,NS.Plans
local root,db,watchSeason
local width,height=1100,688
local function scale(extra)
    root:SetScale(math.min(1,(UIParent:GetWidth()-24)/(width+(extra or 0)),(UIParent:GetHeight()-24)/height))
end

-- Keep the item picker on the left. Only the ranking can switch sides.
-- Borrow space until the tool closes if its preferred edge is too narrow.
local function layout(force)
    local f=root
    local tool=f.picker:IsShown() and f.picker or f.ranking:IsShown() and f.ranking or nil
    if f.openTool==tool and not force then return end
    f.openTool=tool
    if f.home then
        f:ClearAllPoints()
        f:SetPoint(unpack(f.home,1,5))
        f.home=nil
    end
    scale()
    if not tool then return end
    local gap=12
    local extra=tool:GetWidth()+gap
    local uiWidth=UIParent:GetWidth()
    local s=f:GetScale()
    local x=(f:GetLeft() or 0)*s
    local right=uiWidth-x-width*s
    local needed=extra*s+8
    local leftSide=tool==f.picker or (right<needed and x>=needed)
    local room=leftSide and x or right
    if room<needed then
        local anchor,relative,point,dx,dy=f:GetPoint(1)
        f.home={anchor or "CENTER",relative or UIParent,point or anchor or "CENTER",dx or 0,dy or 0}
        scale(extra)
        f:ClearAllPoints()
        f:SetPoint("CENTER",UIParent,"CENTER",leftSide and extra/2 or -extra/2,0)
    end
    tool:ClearAllPoints()
    if leftSide then tool:SetPoint("RIGHT",f,"LEFT",-gap,0)
    else tool:SetPoint("LEFT",f,"RIGHT",gap,0) end
end

local function selectedSpec(id)
    for _,spec in ipairs(P.Specs()) do if spec.id==id then return spec end end
    return {name="未选专精",icon=134400}
end

local function specTip(owner,spec)
    W.Tip(owner,spec.name.."  ·  默认选装",NS.Equipment.Summary(spec.id))
end

local function hint()
    root.message:SetText("")
    W.Color(root.message,"dim")
end
local notification=0
function NS.Notify(message,c)
    notification=notification+1
    local token=notification
    root.message:SetText(message or "")
    W.Color(root.message,c or "dim")
    C_Timer.After(c=="red" and 3 or 1.4,function()
        if token==notification then hint() end
    end)
end

function NS.CloseTools()
    root.picker:Hide()
    root.ranking:Hide()
    NS.Refresh()
end

local function menu(parent)
    local overlay=W.Frame(parent,0,0,width,height,"Button",35)
    overlay:Hide()
    overlay:SetScript("OnClick",function(self) self:Hide() end)
    local panel=W.Frame(overlay,0,0,256,342)
    W.Box(panel,256,342,"deep","edge")
    panel:EnableMouse(true)
    local view=W.ScrollList(panel,6,6,244,36,2,1)
    overlay.view=view
    local function choose(self)
        overlay:Hide()
        local notice
        if overlay.mode=="spec" then
            local _
            _,notice=P.ChangeSpec(self.entry.id)
        else
            db.active=self.index
            root.picker:Hide()
            root.ranking:Hide()
        end
        NS.Refresh(true)
        if notice then NS.Notify(notice,"red") end
    end
    function view:MakeRow(content)
        local b=W.Button(content,0,0,244,34,"",choose,"quiet")
        b.icon=W.Texture(b,nil,6,5,24,24)
        b.icon:SetTexCoord(.08,.92,.08,.92)
        b.title=W.Label(b,"",38,0,142,34,14,"text")
        b.meta=W.Label(b,"",182,0,54,34,12,"dim","RIGHT")
        b.tip=function(self)
            if view:IsSliding() or not self.entry then return end
            if overlay.mode=="plan" then W.Tip(self,self.entry.name,self.spec.name)
            else specTip(self,self.spec) end
        end
        return b
    end
    function view:BindRow(b,index)
        local plan=overlay.mode=="plan"
        local entry=overlay.entries[index]
        b.entry,b.index=entry,index
        b.spec=plan and selectedSpec(entry.specID) or entry
        b:Paint((plan and db.active==index) or (not plan and entry.id==P.Current().specID))
        b.icon:SetTexture(b.spec.icon)
        b.title:SetText(entry.name)
        b.meta:SetText(plan and b.spec.name or (P.ActiveSpec()==entry.id and "当前" or ""))
    end
    function overlay:Open(mode,x)
        self.mode=mode
        self.entries=mode=="plan" and db.plans or P.Specs()
        local count=#self.entries
        local limit=math.max(1,math.min(9,count))
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT",self,"TOPLEFT",x,-55)
        local h=10+limit*36
        -- The list shrinks to fit the number of specializations on this class.
        panel:SetHeight(h)
        panel.fill:SetHeight(h)
        panel.edge[2]:ClearAllPoints()
        panel.edge[2]:SetPoint("TOPLEFT",panel,"TOPLEFT",0,1-h)
        panel.edge[3]:SetHeight(h)
        panel.edge[4]:SetHeight(h)
        self:Show()
        view:Refresh(limit,count,mode=="plan" and db.active or 1)
    end
    return overlay
end

local function dialog(parent)
    local overlay=W.Frame(parent,0,0,width,height,nil,55)
    overlay:EnableMouse(true)
    overlay:Hide()
    W.Rect(overlay,0,0,width,height,"black",.77)
    local f=W.Frame(overlay,345,240,410,207)
    W.Box(f,410,207,"panel","edge")
    W.Art(f,"Seal",17,14,32)
    local title=W.Label(f,"",59,12,330,37,18,"gold")
    local subtitle=W.Label(f,"",23,53,364,29,14,"dim")
    local edit=W.Input(f,23,86,364,32,"输入方案名称")
    local problem=W.Label(f,"",23,121,364,29,13,"red")
    local function dismiss()
        edit:ClearFocus()
        overlay:Hide()
    end
    local function confirm()
        local ok,message=P.Manage(overlay.mode,edit:GetText())
        if not ok then problem:SetText(message);return end
        dismiss()
        root.picker:Hide()
        root.ranking:Hide()
        NS.Refresh(true)
        if message then NS.Notify(message,"red") end
    end
    edit:SetScript("OnEscapePressed",dismiss)
    edit:SetScript("OnEnterPressed",confirm)
    W.Button(f,172,156,102,33,"取消",dismiss)
    local accept=W.Button(f,284,156,103,33,"确定",confirm,"accent")
    local names={new="新建方案",copy="复制方案",rename="重命名方案",delete="删除方案",import="导入身上装备"}
    function overlay:Open(mode)
        if root.openTool then NS.CloseTools() end
        self.mode=mode
        local p=P.Current()
        title:SetText(names[mode])
        problem:SetText("")
        local descriptions={
            new="从当前装备新建",
            copy=p.name,
            rename="给当前方案换个名字",
            delete="确认删除？此操作无法撤销。",
            import="用身上装备覆盖该方案？",
        }
        subtitle:SetText(descriptions[mode])
        local editable=mode~="delete" and mode~="import"
        edit:GetParent():SetShown(editable)
        if not editable then problem:SetText(p.name) end
        accept.label:SetText(mode=="delete" and "删除" or mode=="import" and "导入" or "保存")
        self:Show()
        if editable then
            edit:SetText(mode=="rename" and p.name or (mode=="copy" and p.name.." 副本" or ""))
            edit:SetFocus()
            edit:HighlightText()
        end
    end
    return overlay
end

local function header(f)
    W.Rect(f,1,1,width-2,63,"header")
    W.Rect(f,1,64,width-2,1,"border")
    W.Art(f,"Seal",18,9,46)
    W.Label(f,"星盘配装",75,7,130,29,20,"gold")
    W.Label(f,"GEAR ATELIER",76,34,130,20,11,"dim")
    W.Rect(f,191,16,1,32,"border")
    W.Label(f,"方案",210,12,40,40,14,"dim")
    local plan=W.Button(f,249,15,225,34,"",function() f.menu:Open("plan",249) end)
    f.planName=W.Label(plan,"",11,0,178,34,15,"text")
    plan.tip=function(self) W.Tip(self,P.Current().name) end
    W.Art(plan,"down",195,8,18,"gold")
    W.Label(f,"专精",493,12,40,40,14,"dim")
    local spec=W.Button(f,532,15,145,34,"",function() f.menu:Open("spec",532) end)
    f.specIcon=W.Texture(spec,nil,6,5,24,24)
    f.specIcon:SetTexCoord(.07,.93,.07,.93)
    f.specName=W.Label(spec,"",38,0,76,34,14,"text")
    spec.tip=function(self) specTip(self,selectedSpec(P.Current().specID)) end
    W.Art(spec,"down",118,8,18,"gold")
    local create=W.Button(f,699,15,94,34,"",function() f.dialog:Open("new") end,"accent")
    W.Art(create,"plus",10,8,18,"mint")
    W.Label(create,"新建",34,0,45,34,14,"mint","CENTER")
    W.Action(f,812,15,34,"copy","复制方案",function() f.dialog:Open("copy") end)
    W.Action(f,854,15,34,"edit","重命名",function() f.dialog:Open("rename") end)
    W.Action(f,896,15,34,"trash","删除方案",function()
        if #db.plans==1 then NS.Notify("请至少保留一套方案","red")
        else f.dialog:Open("delete") end
    end)
    local scan=NS.SeasonScan
    local update=W.Button(f,936,15,91,34,"更新赛季装备",function()
        W.HideTip()
        scan.Toggle()
    end,"small")
    local progress=W.Rect(update,2,31,1,2,"mint",1,"OVERLAY")
    progress:Hide()
    scan.OnChange=function(job)
        update:Paint(job~=nil)
        local current=job and job.tasks and math.min(job.index,#job.tasks)
        progress:SetShown(current~=nil)
        if current then
            update.label:SetText(("扫描 %d/%d"):format(current,#job.tasks))
            progress:SetWidth(math.max(1,87*current/#job.tasks))
        else update.label:SetText(job and "读取副本…" or "更新赛季装备") end
    end
    update.tip=function(self)
        if scan.Busy() then W.Tip(self,"正在扫描","点击取消");return end
        local sd=scan.Saved()
        local _,display=NS.Advisor.SeasonKey()
        local text=(display and "第 "..display.." 赛季  ·  " or "").."在副本外脱战后更新\n请关闭冒险指南，插件会自动逐个读取副本。"
        if sd then
            local stamp=sd.time and date and date("%m-%d %H:%M",sd.time)
            text=text.."\n上次更新  "..(stamp or "").."  ·  "..sd.items.." 件"
            if sd.flexFallback then text=text.."\n部分弹性史诗预览沿用英雄物品列表。" end
        else
            local current=NS.Loot.Season()
            if current and current.recovered then
                text=text.."\n当前使用内置的第 2 赛季掉落表。"
            end
        end
        if scan.lastFailure then text=text.."\n最近一次未完成  "..scan.lastFailure end
        W.Tip(self,"更新赛季装备  ·  /ga refresh",text)
    end
    W.Rect(f,1035,16,1,32,"border")
    W.Action(f,1047,14,36,"close","关闭",function() f:Hide() end)
end

local function footer(f)
    W.Art(f,"check",21,650,18,"mint")
    W.Label(f,"自动保存",46,642,84,34,13,"mint")
    f.message=W.Label(f,"",146,642,660,34,14,"dim","CENTER")
    f.undo=W.Button(f,839,643,94,32,"",function() P.Undo();NS.Refresh(true) end)
    W.Art(f.undo,"undo",12,7,17,"dim")
    W.Label(f.undo,"撤销",36,0,45,32,14,"text","CENTER")
    W.Button(f,943,643,141,32,"导入身上装备",function() f.dialog:Open("import") end)
end

local function slotButton(f,slot,index)
    local left=index<=8
    local pos=(index-1)%8
    local y=pos==7 and 553 or 94+pos*63
    local x=left and 28 or 550
    local b=W.Frame(f,x,y,184,54,"Button",5)
    W.Box(b,184,54,"base","border",.89)
    b:RegisterForClicks("LeftButtonUp","RightButtonUp")
    local _,empty=GetInventorySlotInfo(P.tokens[slot])
    local setIcon=W.Icon(b,left and 6 or 136,6,42)
    local offset=left and 56 or 8
    local name=W.Label(b,"",offset,24,120,23,14,"text",left and "LEFT" or "RIGHT")
    local label=W.Label(b,P.names[slot],offset,5,74,19,12,"dim")
    local level=W.Label(b,"",offset+75,4,45,20,15,"gold","RIGHT")
    local marker=W.Rect(b,left and 0 or 181,0,3,54,"mint",1,"OVERLAY")
    local function paint(self)
        local selected=f.picker:IsShown() and f.picker.slot==slot
        local item=P.Current().items[slot]
        W.Fill(self.fill,(selected or self.hot) and "active" or "base",.9)
        local invalid=f.issues and f.issues[slot]
        self.edge:Paint(invalid and "red" or selected and "mint" or self.hot and "689da7" or "border")
        marker:SetShown(item and (item.kind~="equipped" or item.track~=nil) or false)
        if item then
            setIcon(item)
            level:SetText(item.ilvl or "…")
            name:SetText(W.Name(item))
            W.Color(name,invalid and "red" or W.Quality(item))
        else
            setIcon(nil,empty)
            name:SetText((slot==17 and P.OffLocked((f.checked or P.Current()).items[16],P.Current().specID)) and "双手占用" or "选择装备")
            W.Color(name,"muted")
            level:SetText("—")
        end
    end
    b.Paint=paint
    b:SetScript("OnEnter",function(self)
        self.hot=true
        paint(self)
        local item=P.Current().items[slot]
        if item then
            local source=item.source or ""
            if item.kind=="craft" then source=NS.Craft.Description(item) end
            if item.dropLevel and not item.rank then source=source.."  ·  史诗掉落 "..item.dropLevel
            elseif item.track then source=source.."  ·  "..W.Track(item).."/6" end
            if f.issues and f.issues[slot] then
                source=source.."\n|cffff827c"..f.issues[slot].." · 未计入配装|r"
            end
            W.ItemTip(self,item,source)
        else W.Tip(self,P.names[slot],"点击选择装备") end
    end)
    b:SetScript("OnLeave",function(self) self.hot=false;paint(self);W.HideTip() end)
    b:SetScript("OnClick",function(_,key)
        W.HideTip()
        if key=="RightButton" then NS.SetSlot(slot,P.Worn(slot));return end
        if f.picker:IsShown() and not f.picker:IsCollection() and f.picker.slot==slot then NS.CloseTools();return end
        f.ranking:Hide()
        f.picker:Open(slot)
        NS.Refresh()
    end)
    return b
end

local function stage(f)
    W.Texture(f,W.Asset("Sky"),16,78,730,552,"BACKGROUND")
    W.Edge(f,730,552,"edge",16,78)
    W.Rect(f,42,539,156,1,"edge")
    W.Rect(f,564,539,156,1,"edge")
    f.character=W.Label(f,"",224,89,314,29,19,"text","CENTER")
    f.average=W.Label(f,"",220,120,322,26,16,"gold","CENTER")
    local model=W.Frame(f,213,147,336,391,"DressUpModel")
    f.model=model
    model:EnableMouse(true)
    model:SetScript("OnMouseDown",function(self,key)
        if key~="LeftButton" then return end
        local last=GetCursorPosition()
        self:SetScript("OnUpdate",function(m)
            local x=GetCursorPosition()
            m:SetFacing(m:GetFacing()+(x-last)*.014)
            last=x
        end)
    end)
    model:SetScript("OnMouseUp",function(self)
        self:SetScript("OnUpdate",nil)
        f.facing=self:GetFacing()
    end)
    model:SetScript("OnHide",function(self) self:SetScript("OnUpdate",nil) end)
    local visibleSlots={1,3,5,6,7,8,9,10,15,16,17}
    local function dress()
        if not model:IsVisible() or InCombatLockdown() then return end
        model:SetFacing(f.facing or .18)
        local items=(f.checked or P.Current()).items
        for _,slot in ipairs(visibleSlots) do
            local item=items[slot]
            if not item and model.UndressSlot then
                pcall(model.UndressSlot,model,slot)
            elseif item and item.link and item.link~=GetInventoryItemLink("player",slot) then
                local hand=(slot==17 and "SECONDARYHANDSLOT") or (slot==16 and "MAINHANDSLOT")
                if hand then pcall(model.TryOn,model,item.link,hand)
                else pcall(model.TryOn,model,item.link) end
            end
        end
    end
    -- Guard against a TryOn firing another OnModelLoaded on some PTR builds.
    model:SetScript("OnModelLoaded",function(self)
        if self.awaiting then
            self.awaiting=false
            C_Timer.After(0,dress)
        end
    end)
    function f:Preview()
        local look={}
        model.awaitingItem=false
        for _,slot in ipairs(visibleSlots) do
            local item=(f.checked or P.Current()).items[slot]
            if item and not item.link then model.awaitingItem=true end
            look[#look+1]=item and item.link or "-"
        end
        local key=table.concat(look,";")
        if key==self.look then return end
        self.look=key
        model.awaiting=true
        model:SetUnit("player")
        dress()
        -- OnShow can run before the model becomes visible for the first time.
        if not model:IsVisible() then C_Timer.After(0,dress) end
    end
    W.Art(f,"rotate",371,553,20,"dim")
    local function catalogue(x,tab)
        return W.Button(f,x,580,155,36,"",function()
            W.HideTip()
            if f.picker:IsShown() and f.picker.tab==tab then NS.CloseTools();return end
            f.ranking:Hide()
            f.picker:OpenCollection(tab)
            NS.Refresh()
        end)
    end
    f.season=catalogue(221,"tier")
    f.fabled=catalogue(386,"fabled")
    f.season.tip=function(self)
        W.Tip(self,NS.Tier.Name())
    end
    f.fabled.tip=function(self) W.Tip(self,"异闻装备","化生台  ·  装等 389") end
    f.slots={}
    for i,slot in ipairs(P.slots) do f.slots[slot]=slotButton(f,slot,i) end
end

function NS.Refresh(appearance)
    local f=root
    if not f or not f:IsShown() or InCombatLockdown() then return end
    local p=P.Current()
    P.Resolve(p.items)
    local hadIssues=f.issues and next(f.issues)
    f.checked,f.issues=P.Review(p.items,p.specID)
    f.picker.checked=f.checked
    local items=f.checked.items
    local spec=selectedSpec(p.specID)
    f.specName:SetText(spec.name)
    f.specIcon:SetTexture(spec.icon)
    f.planName:SetText(p.name)
    f.character:SetText((UnitName("player") or "").."   ·   "..spec.name..(UnitClass("player") or ""))
    f.average:SetText("平均装等   "..P.Average(items,p.specID))
    f.undo:SetEnabled(not not P.CanUndo())
    f.undo:SetAlpha(P.CanUndo() and 1 or .42)
    local count=NS.Tier.Count(items)
    local fabled=NS.Advisor.IsSeasonThree()
    if f.hasFabled~=fabled then
        f.hasFabled=fabled
        f.season:ClearAllPoints()
        f.season:SetPoint("TOPLEFT",f,"TOPLEFT",fabled and 221 or 303,-580)
        f.fabled:SetShown(fabled)
    end
    f.season:Paint(f.picker:IsShown() and f.picker.tab=="tier")
    f.season.label:SetText("职业套装     "..count.."/5")
    f.fabled:Paint(f.picker:IsShown() and f.picker.tab=="fabled")
    f.fabled.label:SetText("异闻装备     "..NS.Fabled.Count(items).."/4")
    f.panel:Refresh(f.checked)
    layout()
    if f.picker:IsShown() then f.picker:Refresh() end
    for _,b in pairs(f.slots) do b:Paint() end
    if appearance or f.model.awaitingItem or hadIssues or next(f.issues) then f:Preview() end
end

local function build()
    local f=CreateFrame("Frame","GearAtelierFrame",UIParent)
    root=f
    f:Hide()
    f:SetSize(width,height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function(self) self:StartMoving() end)
    f:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        self.home=nil
        layout(true)
    end)
    scale()
    W.Box(f,width,height,"base","edge")
    header(f)
    stage(f)
    footer(f)
    f.panel=NS.BuildPanel(f)
    f.picker=NS.BuildPicker(f)
    f.menu=menu(f)
    f.dialog=dialog(f)
    f:SetScript("OnUpdate",watchSeason)
    f:SetScript("OnShow",function()
        hint()
        if P.initialNotice then NS.Notify(P.initialNotice,"red");P.initialNotice=nil end
        f.look=nil
        NS.Refresh(true)
        NS.Stats.QueueCapture()
    end)
    f:SetScript("OnHide",function(self)
        self:StopMovingOrSizing()
        self.picker:Hide()
        self.ranking:Hide()
        layout()
        self.menu:Hide()
        self.dialog:Hide()
        W.HideTip()
    end)
    table.insert(UISpecialFrames,"GearAtelierFrame")
end

local function toggle()
    if root and root:IsShown() then root:Hide();return end
    if InCombatLockdown() then print("|cffedd19c星盘配装|r  脱离战斗后可打开。");return end
    local reason
    db,reason=P.Open()
    if not db then print("|cffedd19c星盘配装|r  "..reason);return end
    if not root then build() end
    root:Show()
end
SLASH_GEARATELIER1="/ga"
SLASH_GEARATELIER2="/gearatelier"
SlashCmdList.GEARATELIER=function(message)
    if type(message)~="string" or not message:lower():match("^%s*refresh%s*$") then
        return toggle()
    end
    if not root or not root:IsShown() then toggle() end
    if root and root:IsShown() and not NS.SeasonScan.Busy() then NS.SeasonScan.Toggle() end
end

local events=CreateFrame("Frame")
local queued,redress=false,false
local function schedule(preview)
    redress=redress or preview
    if queued then return end
    queued=true
    C_Timer.After(.22,function()
        local redraw=redress
        queued,redress=false,false
        NS.Refresh(redraw)
    end)
end
local captureEvents={
    PLAYER_ENTERING_WORLD=true,PLAYER_SPECIALIZATION_CHANGED=true,PLAYER_EQUIPMENT_CHANGED=true,
    PLAYER_LEVEL_UP=true,TRAIT_CONFIG_UPDATED=true,PLAYER_TALENT_UPDATE=true,
}
for event in pairs(captureEvents) do events:RegisterEvent(event) end
for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","BAG_UPDATE_DELAYED",
    "ITEM_DATA_LOAD_RESULT","COMBAT_RATING_UPDATE","MASTERY_UPDATE","UI_SCALE_CHANGED",
    "UPDATE_SHAPESHIFT_FORM"}) do
    events:RegisterEvent(event)
end
for _,event in ipairs({"UNIT_STATS","UNIT_AURA","UNIT_SPELL_HASTE"}) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then
        events:RegisterUnitEvent(event,"player")
    end
end
events:SetScript("OnEvent",function(_,event,unit)
    if event=="PLAYER_SPECIALIZATION_CHANGED" and unit and unit~="player" then return end
    if event=="PLAYER_SPECIALIZATION_CHANGED" then P.switching=nil end
    -- Learn from the player's actual gear and talents even if the planner
    -- hasn't been opened. No loadout, specialization or gear is switched here.
    if captureEvents[event] or (event=="PLAYER_REGEN_ENABLED" and NS.Stats.deferred) then
        NS.Stats.QueueCapture()
    end
    if not root then return end
    if event=="UI_SCALE_CHANGED" then layout(true);return end
    if not root:IsShown() then return end
    if event=="PLAYER_REGEN_DISABLED" then root:Hide();return end
    local redraw=event=="PLAYER_EQUIPMENT_CHANGED" or event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_SPECIALIZATION_CHANGED"
    if redraw then root.look=nil end
    schedule(redraw)
end)
-- VoidCore swaps the season table after its async journal scan, without an
-- external callback. Watch for that swap only while this window is visible.
local elapsed,lastSeason,lastObtained,lastID=0,nil,nil,nil
watchSeason=function(_,dt)
    elapsed=elapsed+dt
    if elapsed<2 then return end
    elapsed=0
    local season=NS.Loot.Season()
    local id=NS.Advisor.SeasonKey()
    local total=0
    for _ in pairs(VoidCoreCharDB and VoidCoreCharDB.obtained or {}) do total=total+1 end
    if season~=lastSeason or id~=lastID or total~=lastObtained or root.panel.data.mode=="pending" then
        lastSeason,lastObtained,lastID=season,total,id
        schedule(false)
    end
end
