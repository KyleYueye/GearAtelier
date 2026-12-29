local _, NS = ...
local P, W, Tier = NS.Plans, NS.W, NS.Tier
local Loot=NS.Loot
local tabs = {{"bag","背包"},{"dungeon","地下城"},{"raid","团本"},{"craft","制造"}}
local collections = {{"tier","职业套装"},{"fabled","异闻装备"}}
local visible = 8
local tierAliases = {[6]="腰带 腰封",[9]="护腕 腕部",[8]="鞋子 靴子",[15]="背部 斗篷"}
local function includes(item,search)
    if search=="" then return true end
    local text=table.concat({item.name or "",item.source or "",item.raidName or "",item.itemID,
        item.tokenName or "",item.tokenID or "",P.names[item.slot] or "",tierAliases[item.slot] or "",
        item.craftSearch or "",item.ilvl or ""}," ")
    return text:lower():find(search,1,true)~=nil
end

local function directTab(item)
    if Loot.IsDirectItem(item) then return item.kind=="dungeon" and "dungeon" or "raid" end
end

local function details(item)
    if item.journalOnly and item.dropLevel then return "超出升级上限  ·  "..item.source end
    if item.dropLevel and Loot.IsDirectItem(item) then return "史诗掉落  ·  "..item.source end
    if item.kind=="raid" and item.track=="myth" and (item.dropLevel or Loot.IsDirectDrop(item.itemID,item.sourceID)) then
        return (item.rank==9 and "史诗掉落" or "英雄额外拾取").."  ·  "..item.source
    end
    if item.kind=="tier" or item.kind=="fabled" then return P.names[item.slot].."  ·  "..item.source end
    if item.kind=="craft" then return NS.Craft.Caption(item) end
    if item.kind=="bag" then
        return item.equipLoc=="INVTYPE_2HWEAPON" and "双手武器" or "背包"
    end
    return item.source
end

local function setSlot(slot,item,why)
    if not item and why then NS.Notify(why,"red");return end
    local ok,reason=P.Set(slot,item)
    if not ok then NS.Notify(reason,"red"); return end
    NS.Refresh(true)
    W.HideTip()
    NS.Notify(P.names[slot].."  ·  "..(item and W.Name(item) or "已清空"),"mint")
end
NS.SetSlot=setSlot

local function buildTierSummary(parent)
    local frame=W.Frame(parent,12,527,297,38)
    local bars={}
    for i=1,5 do bars[i]=W.Rect(frame,1+(i-1)*60,1,55,4,"border",1,"ARTWORK") end
    local labels={}
    for i=1,2 do
        labels[i]=W.Label(frame,i==1 and "两件套" or "四件套",49+(i-1)*120,9,79,23,13,"dim","CENTER")
    end
    function frame:Refresh(items)
        local n=Tier.Count(items)
        for i,bar in ipairs(bars) do W.Fill(bar,i<=n and "mint" or "border") end
        for i,label in ipairs(labels) do
            W.Color(label,n>=i*2 and "mint" or "muted")
        end
    end
    return frame
end

function NS.BuildPicker(root)
    local bottom=187+visible*46
    local f=W.Floating(root,bottom+73)
    f.tab,f.track,f.rank="dungeon","myth",6
    f.slotTab="dungeon"
    function f:IsCollection() return self.tab=="tier" or self.tab=="fabled" end
    f.title=W.Label(f,"",13,7,238,29,17,"gold")
    W.Action(f,282,5,30,"close","关闭选装窗口",function() NS.CloseTools() end)
    local buttons,ranks={},{}
    local view=W.ScrollList(f,12,187,297,46,2,4)
    f.view=view
    local function capacity() return f.tab=="tier" and 7 or f.tab=="craft" and 3 or f.tab=="fabled" and 4 or visible end
    local function reset()
        f.reveal=true
        f:Refresh()
    end
    local forge=NS.BuildCraftPanel(f,reset)
    for i,tab in ipairs(tabs) do
        local kind = tab[1]
        buttons[kind]=W.Button(f,12+(i-1)*75,43,72,28,tab[2],function()
            f.tab,f.slotTab=kind,kind
            if kind=="craft" then forge:Open(P.Current().items[f.slot]) end
            f.reveal=true
            f.search:SetText("")
            NS.Refresh()
        end)
    end
    for i,tab in ipairs(collections) do
        local kind=tab[1]
        buttons[kind]=W.Button(f,12+(i-1)*151,43,146,28,tab[2],function()
            if f.tab~=kind then f:OpenCollection(kind);NS.Refresh() end
        end)
    end
    for i,track in ipairs({"hero","myth"}) do
        local key=track
        buttons[key]=W.Button(f,12+(i-1)*74,79,71,28,track=="hero" and "英雄" or "神话",function()
            f.track=key
            reset()
        end)
    end
    local apply=W.Button(f,164,79,145,28,"应用到当前装备",function()
        local item=P.Current().items[f.slot]
        local upgrade,reason=NS.Loot.Upgrade(item,f.track,f.onlyDirect and 9 or f.rank,P.Current().specID)
        if not upgrade then NS.Notify(reason,"red"); return end
        setSlot(f.slot,upgrade)
    end,"small")
    apply.tip=function(self)
        W.Tip(self,"调整当前部位的装等")
    end
    for i=1,6 do
        local index=i
        local r=W.Button(f,12+(i-1)*50,114,47,27,"",function()
            f.rank,f.wantDirect=index,false
            reset()
        end)
        r.tip=function(self)
            local levels=Loot.Tracks()[f.track]
            if levels then W.Tip(self,(f.track=="hero" and "英雄" or "神话").." "..index.."/6","物品等级 "..levels[index]) end
        end
        ranks[i]=r
    end
    local ascend=W.Button(f,270,114,39,27,"",function()
        f.rank,f.wantDirect=8,false
        reset()
    end)
    ascend.tip=function(self) W.Tip(self,"晋升毒液石","满级武器、副手、饰品或项链") end
    local high=W.Button(f,270,114,39,27,"",function()
        f.wantDirect=f.tab
        reset()
    end)
    high.tip=function(self) W.Tip(self,"史诗直掉","仅显示高于常规升级上限的史诗掉落") end
    local native=W.Label(f,"冒险指南原始装等",12,114,297,27,13,"dim","CENTER")
    local guideButtons={}
    for i,title in ipairs({"全部","普通","英雄","史诗"}) do
        local diff=i==1 and 0 or i+12
        guideButtons[diff]=W.Button(f,12+(i-1)*75,79,72,28,title,function()
            f.guideDifficulty=diff~=0 and diff or nil
            reset()
        end)
    end
    f.search=W.Input(f,12,149,297,30,"搜索装备、副本或首领",true)
    f.search.changed=reset
    f.search:SetScript("OnEscapePressed",function(self)
        if self:GetText()~="" then self:SetText("");reset() else self:ClearFocus() end
    end)

    f.empty=W.Label(f,"",30,187+visible*23-59,262,118,14,"dim","CENTER",true)
    local summary=buildTierSummary(f)
    local ring=W.Frame(f,12,275,297,30)
    W.Label(ring,"指环位置",1,0,86,30,14,"gold")
    local fingers={}
    for i=1,2 do
        local slot=i+10
        local b=W.Button(ring,89+(i-1)*106,0,102,30,P.names[slot],function()
            f.ringSlot=slot
            if f.slot==11 or f.slot==12 then f.slot=slot end
            NS.Refresh()
        end)
        b.tip=function(self)
            local item=P.Current().items[slot]
            if item then W.ItemTip(self,item,P.names[slot]) else W.Tip(self,P.names[slot],"空") end
        end
        fingers[slot]=b
    end
    local preview=W.ItemPreview(f,315)
    local previewTarget
    function view:MakeRow(parent)
        local b=W.Button(parent,0,0,297,44,"",function(self)
            if self.item then
                if self.item.journalOnly and not self.item.link then
                    NS.Notify("手册未提供链接，当前仅可查看","red");return
                end
                if f:IsCollection() then f.slot=self.item.slot end
                setSlot(f.slot,self.item)
            end
        end)
        b.icon=W.Icon(b,5,4,36)
        b.name=W.Label(b,"",48,2,190,21,14,"text")
        b.source=W.Label(b,"",48,22,215,18,12,"dim")
        b.level=W.Label(b,"",241,2,47,21,14,"gold","RIGHT")
        b.mark=W.Art(b,"check",272,23,16,"mint")
        -- One catalog row, two distinct selections. The main row keeps
        -- its Heroic bonus-roll version at the currently selected level.
        b.direct=W.Button(b,202,22,64,20,"",function()
            if b.item and b.item.direct and not view:IsSliding() then
                setSlot(f.slot,b.item.direct)
            end
        end,"small")
        b.direct.tip=function(self)
            local drop=b.item and b.item.direct
            if drop and not view:IsSliding() then
                W.ItemTip(self,drop,"点击选择史诗掉落  ·  "..drop.source)
            end
        end
        b.direct:HookScript("OnHide",function(self)
            if GameTooltip.GetOwner and GameTooltip:GetOwner()==self then W.HideTip() end
        end)
        b.tip=function(self)
            if self.item and not view:IsSliding() then
                local note = self.item.raidName or details(self.item)
                if self.item.dropLevel and not self.item.rank then
                    note=details(self.item).."  ·  装等 "..self.item.ilvl
                elseif self.item.kind=="raid" and self.item.track=="myth" and (self.item.dropLevel or Loot.IsDirectDrop(self.item.itemID,self.item.sourceID)) then
                    note=details(self.item).."  ·  "..W.Track(self.item).."/6"
                elseif self.item.kind=="fabled" then
                    preview(self.item)
                    note="化生台  ·  "..self.item.source
                elseif self.item.kind=="craft" then
                    note=NS.Craft.Description(self.item)
                elseif self.item.kind=="tier" then
                    local item=self.item
                    if item.tokenID then
                        note=note.."\n"..(item.tokenName or "套装兑换物").."  →  "..P.names[item.slot]
                    else
                        note="配套散件"
                    end
                end
                W.ItemTip(self,self.item,note)
            end
        end
        b:HookScript("OnLeave",function(self)
            if self.item and self.item.kind=="fabled" and f.tab=="fabled" then preview(previewTarget) end
        end)
        b:Hide()
        return b
    end
    local status=W.Label(f,"",12,bottom,220,27,12,"muted")
    local previous=W.Action(f,245,bottom,28,"down","上一页",function() view:Page(-1) end)
    previous.symbol:SetRotation(math.pi)
    local nextPage=W.Action(f,280,bottom,28,"down","下一页",function() view:Page(1) end)
    local restore=W.Button(f,12,bottom+32,145,29,"还原身上",function() setSlot(f.slot,P.Worn(f.slot)) end)
    local clear=W.Button(f,164,bottom+32,145,29,"清空部位",function() setSlot(f.slot,nil) end)
    function view:BindRow(b,i)
        local item=f.list[i]
        b.item=item
        local items=P.Current().items
        local selected=items[item.slot or f.slot]
        local match=selected and selected.link==item.link and selected.guid==item.guid
            and selected.sourceID==item.sourceID
        if item.kind=="raid" and Loot.IsDirectItem(item) and selected and selected.itemID==item.itemID
            and selected.ilvl==item.ilvl and (not selected.sourceID or selected.sourceID==item.sourceID)
            and Loot.IsDirectItem(selected) then match=true end
        if item.kind=="tier" or item.kind=="fabled" then
            b:Paint(item.slot==f.slot)
            local worn=selected and selected.itemID==item.itemID
            if item.itemID==NS.Fabled.ring then worn=NS.Fabled.RingSlot(items)~=nil end
            b.mark:SetShown(worn or false)
            W.Color(b.source,item.kind=="fabled" and "purple" or item.tokenID and "dim" or "blue")
        else
            b:Paint(match)
            b.mark:SetShown(match or false)
            W.Color(b.source,"dim")
        end
        b.icon(item)
        b.name:SetText(W.Name(item))
        b.direct:SetShown(item.direct~=nil)
        b.source:SetWidth(item.direct and 151 or 215)
        if item.direct then
            b.direct.label:SetText("史诗 "..item.direct.ilvl)
            b.direct:Paint(true)
        end
        b.source:SetText(details(item))
        b.level:SetText(item.ilvl or (item.journalOnly and "—" or "…"))
        W.Color(b.level,Loot.IsDirectItem(item) and "mint" or "gold")
    end
    function view:Range(first,last,up,down)
        local paging=not f:IsCollection() and f.tab~="craft"
        previous:SetShown(paging and up)
        nextPage:SetShown(paging and down)
        status:SetShown((paging and (up or down)) or (f.notice~=nil and not f:IsCollection()))
        if f.notice then status:SetText(#f.list>0 and f.notice or "")
        elseif #f.list>0 then
            status:SetText(("%d – %d  /  %d"):format(first,last,#f.list))
        else status:SetText("") end
    end
    local function move(obj,x,y)
        obj:ClearAllPoints()
        obj:SetPoint("TOPLEFT",f,"TOPLEFT",x,-y)
    end
    local function resize(b,x,y,width)
        if b:GetWidth()==width and b.rankX==x then return end
        b.rankX=x
        b:SetWidth(width)
        b.fill:SetWidth(width)
        b.edge[1]:SetWidth(width)
        b.edge[2]:SetWidth(width)
        b.edge[4]:ClearAllPoints()
        b.edge[4]:SetPoint("TOPLEFT",b,"TOPLEFT",width-1,0)
        b.label:SetWidth(width-6)
        move(b,x,y)
    end
    function f:Refresh()
        local p=P.Current()
        local tracks=Loot.Tracks()
        local hasFabled=NS.Advisor.IsSeasonThree()
        if self.tab=="fabled" and not hasFabled then self.tab="tier" end
        local tier=self.tab=="tier"
        local craft=self.tab=="craft"
        local fabled=self.tab=="fabled"
        local group=self:IsCollection()
        -- Reconcile actual plan edits (including undo) without discarding
        -- unapplied previews on every item-data refresh or tab change.
        local selected=p.items[self.slot]
        if not group and selected~=self.committed then
            local prior=self.committed
            self.committed=selected
            self.wantDirect=directTab(selected)
            if self.wantDirect then
                self.track="myth"
            elseif Loot.IsDirectItem(prior) and selected and selected.track and selected.rank then
                self.track,self.rank=selected.track,selected.rank
            end
        end
        local levels=not craft and not fabled and tracks[self.track]~=nil
        local canAscend=levels and not group and Loot.CanAscend(self.slot)
        if self.rank==8 and not canAscend then self.rank=6 end
        self.onlyDirect=levels and self.tab==self.wantDirect and self.track=="myth" or false
        local guide=not levels and (self.tab=="dungeon" or self.tab=="raid")
        local limit=capacity()
        if self.limit~=limit then
            self.limit=limit
            local top=fabled and 83 or 187
            self:PanelHeight(fabled and 411 or bottom+73)
            local y=top+limit*46
            move(status,12,y)
            move(previous,245,y)
            move(nextPage,280,y)
            move(self.empty,30,top+limit*23-59)
            move(restore,12,fabled and 370 or bottom+32)
            move(clear,164,fabled and 370 or bottom+32)
        end
        self.search:GetParent():SetShown(not fabled)
        self.search.hint:SetText("搜索")
        for _,tab in ipairs(tabs) do buttons[tab[1]]:SetShown(not group) end
        buttons.tier:SetShown(group)
        resize(buttons.tier,12,43,hasFabled and 146 or 297)
        buttons.fabled:SetShown(group and hasFabled)
        native:SetShown(guide)
        native:SetText(self.tab=="dungeon" and "冒险指南 · 史诗地下城" or "冒险指南原始装等")
        for diff,b in pairs(guideButtons) do
            b:SetShown(guide and self.tab=="raid")
            b:Paint(diff==(self.guideDifficulty or 0))
        end
        buttons.hero:SetShown(levels)
        buttons.myth:SetShown(levels)
        apply:SetShown(levels)
        summary:SetShown(tier)
        if tier then summary:Refresh(root.checked and root.checked.items or p.items) end
        for kind,button in pairs(buttons) do
            button:Paint(kind==self.tab or kind==self.track)
        end
        local source,notice,hasHigh,highLevel
        local locked=self.slot==17 and P.OffLocked((root.checked or p).items[16],p.specID)
        -- Rebuild links from the committed settings on undo or restore.
        -- Cache refreshes keep the user's unapplied preview.
        if craft and p.items[self.slot]~=forge.committed then forge:Open(p.items[self.slot]) end
        if locked then source,notice={},"双手武器占用副手"
        elseif self.tab=="bag" then source,notice=P.Bags(self.slot,p.specID)
        elseif tier then source,notice=Tier.List(p.specID,self.track,self.rank)
        elseif fabled then source,notice=NS.Fabled.List(p.specID,self.ringSlot)
        elseif craft then source,notice=NS.Craft.List(self.slot,p.specID,forge)
        else source,notice,hasHigh,highLevel=NS.Loot.List(self.slot,p.specID,self.track,self.onlyDirect and 9 or self.rank,self.guideDifficulty,self.tab) end
        hasHigh=levels and self.track=="myth" and (hasHigh or self.onlyDirect or false)
        local n=6+(hasHigh and 1 or 0)+(canAscend and 1 or 0)
        local step=n==8 and 38 or n==7 and 43 or 50
        local width=n==8 and 34 or n==7 and 39 or 47
        ascend:SetShown(canAscend)
        if canAscend then
            resize(ascend,12+6*step,114,width)
            ascend.label:SetText(tracks[self.track][8])
            ascend:Paint(self.rank==8 and not self.onlyDirect)
        end
        high:SetShown(hasHigh)
        if hasHigh then
            resize(high,12+(n-1)*step,114,width)
            high.label:SetText(highLevel and highLevel>0 and highLevel or "直掉")
        end
        high:Paint(self.onlyDirect)
        for i,b in ipairs(ranks) do
            b:SetShown(levels)
            resize(b,12+(i-1)*step,114,width)
            if levels then b.label:SetText(tracks[self.track][i]) end
            b:Paint(i==self.rank and not self.onlyDirect)
        end
        if group and not self.slot and source[1] then self.slot=source[1].slot end
        local part=P.names[self.slot] or ""
        local title=tier and Tier.Name() or "选择"..part
        self.title:SetText(fabled and "化生台   ·   装等 389" or craft and ("火花制造   ·   "..part) or
            title..(levels and ("   ·   "..(self.onlyDirect and "史诗直掉" or W.Track(self).."/6")) or ""))
        restore.label:SetText(group and "还原"..part or "还原身上")
        clear.label:SetText(group and "清空"..part or "清空部位")
        restore:SetShown(not group or #source>0)
        clear:SetShown(not group or #source>0)
        apply.label:SetText(tier and "调整"..part.."装等" or "调整装等")
        ring:SetShown(fabled and #source>0)
        if fabled then
            for slot,b in pairs(fingers) do b:Paint(slot==self.ringSlot) end
            local focused=source[1]
            for _,row in ipairs(source) do if row.slot==self.slot then focused=row end end
            previewTarget=focused
            preview(focused)
        else preview(nil) end
        local search=self.search:GetText():lower()
        if tier and Tier.Name():lower():find(search,1,true) then search="" end
        self.list,self.notice={},notice
        for _,item in ipairs(source) do
            if item.direct and search==tostring(item.direct.ilvl) then item=item.direct end
            if item.kind==self.tab and includes(item,search) then
                P.Describe(item)
                self.list[#self.list+1]=item
            end
        end
        local focus=self.reveal and 1 or nil
        if self.reveal then
            local selected=p.items[self.slot]
            for i,item in ipairs(self.list) do
                if (tier and item.slot==self.slot) or (craft and selected and item.itemID==selected.itemID) then
                    focus=i
                    break
                end
            end
            self.reveal=notice~=nil and #self.list==0
        end
        self.empty:SetShown(#self.list==0 and (not fabled or notice~=nil))
        local noMatch = search~="" and "无匹配装备" or (self.tab=="bag" and "背包暂无装备" or "暂无掉落")
        if craft and search=="" then noMatch="暂无火花图纸" end
        self.empty:SetText(notice or noMatch)
        forge:Refresh(craft,self.list,p.items[self.slot])
        view:Refresh(limit,#self.list,focus,fabled and 83 or 187)
    end
    function f:OpenCollection(tab)
        local items=P.Current().items
        self.onlyDirect,self.wantDirect=false,false
        self.slot,self.tab,self.reveal=nil,tab,true
        self.ringSlot=NS.Fabled.RingSlot(items) or (items[11] and not items[12] and 12 or 11)
        self.search:ClearFocus()
        self.search:SetText("")
        self:Show()
    end
    function f:Open(slot)
        local item=P.Current().items[slot]
        self.committed=item
        self.wantDirect=directTab(item)
        self.slot,self.reveal=slot,true
        self.tab=self.slotTab
        if item then
            if item.kind=="bag" or item.kind=="raid" or item.kind=="dungeon" or item.kind=="craft" then
                self.tab=item.kind
            end
            if item.track and item.rank then self.track,self.rank=item.track,item.rank==8 and 8 or math.min(6,item.rank) end
            if self.wantDirect then self.tab,self.track=self.wantDirect,"myth" end
        end
        if self.tab=="craft" then forge:Open(item)
        elseif not NS.Loot.Season() then self.tab="bag" end
        self.onlyDirect=self.tab==self.wantDirect
        self.slotTab=self.tab
        self.search:SetText("")
        self.search:ClearFocus()
        self:Show()
    end
    return f
end
