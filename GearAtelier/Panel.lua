local _,NS=...
local W,P=NS.W,NS.Plans
local function chance(row)
    return (row.odds==1 and "100%" or ("%.1f%%"):format(row.odds*100))
end
local function hits(row)
    return ("%d / %d"):format(row.hits,row.remaining)
end

local function targets(row)
    local labels={}
    for _,id in ipairs(row.itemIDs) do
        for _,item in pairs(P.Current().items) do
            if NS.Advisor.TargetID(item)==id and item.sourceID==row.sourceID and item.track==row.track then
                local name=W.Name(item)
                if item.kind=="tier" then
                    name=(C_Item.GetItemInfo(id) or "套装兑换物").." → "..name
                end
                labels[#labels+1]=name
                break
            end
        end
    end
    return table.concat(labels,"、")
end

local function coreTip(button,row)
    if not row then
        W.Tip(button,"虚空核心","地下城、团本及套装兑换物")
        return
    end
    local title=row.name
    if row.kind=="raid" and row.instanceName then title=row.instanceName.." · "..title end
    local note=""
    if row.difficulty==16 then
        for _,id in ipairs(row.itemIDs) do
            if id==284458 or id==290267 then note="\n极稀有装备的额外拾取装等尚未确认";break end
        end
    end
    W.Tip(button,title,row.tier.."   ·   拾取专精 "..row.specName.."\n目标装备  "..targets(row)
        .."\n目标 "..row.hits.." / 剩余 "..row.remaining.."  ·  等概率估算"..note)
end

local function buildRanking(root)
    local f=W.Floating(root,536)
    W.Art(f,"Core",11,8,30)
    W.Label(f,"核心使用顺序",48,9,207,28,17,"purple")
    W.Action(f,282,7,30,"close","关闭核心排行",function() NS.CloseTools() end)
    W.Label(f,"来源 / 拾取专精",15,42,180,22,13,"dim")
    W.Label(f,"预计概率",205,42,93,22,13,"dim","RIGHT")
    local view=W.ScrollList(f,12,72,298,65,4)
    f.view=view
    function view:MakeRow(content)
        local b=W.Frame(content,0,0,298,61,"Button")
        W.Box(b,298,61,"card","border")
        b.number=W.Label(b,"",5,4,30,53,16,"muted","CENTER")
        b.name=W.Label(b,"",42,5,178,24,15,"text")
        b.spec=W.Label(b,"",42,30,185,23,12,"dim")
        b.odds=W.Label(b,"",215,5,73,24,17,"mint","RIGHT")
        b.hits=W.Label(b,"",222,30,66,23,12,"dim","RIGHT")
        function b:tip()
            if not view:IsSliding() then coreTip(self,self.row) end
        end
        b:SetScript("OnEnter",function(self) self.hot=true;self:tip() end)
        b:SetScript("OnLeave",function(self) self.hot=false;W.HideTip() end)
        b:SetScript("OnHide",function(self) self.hot=false end)
        return b
    end
    local foot=W.Label(f,"",14,465,205,26,12,"dim")
    local up=W.Action(f,242,463,28,"down","上一页",function() view:Page(-1) end)
    up.symbol:SetRotation(math.pi)
    local down=W.Action(f,278,463,28,"down","下一页",function() view:Page(1) end)
    function view:Range(_,last,canUp,canDown)
        up:SetShown(canUp)
        down:SetShown(canDown)
    end
    function view:BindRow(b,index)
        local row=f.list[index]
        b.row=row
        b.number:SetText(("%02d"):format(index))
        b.edge:Paint(index==1 and "7b77a0" or "border")
        b.name:SetText(row.name)
        b.spec:SetText(row.tier.."  ·  "..row.specName)
        b.odds:SetText(chance(row))
        b.hits:SetText(hits(row))
    end
    function f:Refresh(list)
        self.list=list
        view:Refresh(6,#list,self.reset and 1 or nil)
        self.reset=false
        foot:SetText(("共 %d 项"):format(#list))
    end
    return f
end

local function numeric(value)
    if value==nil then return "—" end
    if BreakUpLargeNumbers then return BreakUpLargeNumbers(value) end
    return tostring(value)
end

local function statTip(owner,data,index)
    local stat=data and data[index]
    if not stat then return end
    if not stat.value then W.Tip(owner,stat.label,data.note);return end
    local source=data.mode=="snapshot" and "该专精记录" or data.mode=="gear" and "身上装备" or "当前实装"
    local title=stat.label.."   "..numeric(stat.value)
    local details={source.."   "..numeric(stat.reference)}
    if stat.base then details[#details+1]="角色基础   "..numeric(stat.base) end
    if stat.gearBefore and data.mode~="gear" then
        local gear=numeric(stat.gearBefore)
        if data.mode~="live" then gear=gear.." → "..numeric(stat.gearAfter) end
        details[#details+1]="装备属性   "..gear
    end
    if stat.factor then
        local method=stat.measured and "实测换装" or "面板反推"
        details[#details+1]=("换装倍率   ×%.3f  （%s）"):format(stat.factor,method)
    elseif index<=2 and data.mode~="gear" and data.mode~="live" then
        details[#details+1]="无法确认倍率，按装备差值估算"
    end
    if stat.referencePercent then
        local effect=("%.2f%%"):format(stat.referencePercent)
        if data.mode~="live" then
            effect=effect.." → "..(stat.percent and ("%.2f%%"):format(stat.percent) or "暂无可靠换算")
        end
        details[#details+1]="面板效果   "..effect
    end
    if data.mode~="live" then details[#details+1]="方案数值   "..numeric(stat.value) end
    W.Tip(owner,title,table.concat(details,"\n"))
end

function NS.BuildPanel(root)
    local f=W.Frame(root,760,78,324,348)
    W.Box(f,324,348,"panel","border")
    W.Rect(f,17,17,3,19,"gold")
    W.Label(f,"角色属性",29,10,126,33,18,"gold")
    f.badge=W.Label(f,"",163,11,144,30,13,"mint","RIGHT")
    W.Label(f,"属性",18,46,65,20,12,"muted")
    W.Label(f,"数值",90,46,67,20,12,"muted","RIGHT")
    W.Label(f,"效果",163,46,70,20,12,"muted","RIGHT")
    f.comparison=W.Label(f,"较实装",236,46,71,20,12,"muted","RIGHT")
    W.Rect(f,15,70,294,1,"border")
    local lines={}
    local lineHeight=35
    for i,key in ipairs({"primary","stamina","haste","crit","mastery","versatility"}) do
        local y=72+(i-1)*lineHeight
        local h=lineHeight-1
        if i%2==1 then W.Rect(f,10,y,304,h,"card",.61,"BORDER") end
        W.Art(f,key,17,y+8,18,key)
        lines[i]={
            title=W.Label(f,"",43,y,52,h,15,"text"),
            value=W.Label(f,"",89,y,68,h,16,"text","RIGHT"),
            percent=W.Label(f,"",159,y,74,h,14,"dim","RIGHT"),
            delta=W.Label(f,"",235,y,72,h,14,"dim","RIGHT"),
        }
        local index=i
        W.Hover(f,10,y,304,h,function(self) statTip(self,f.data,index) end)
    end
    f.basis=W.Label(f,"",10,282,304,25,12,"dim","CENTER")
    W.Rect(f,15,307,294,1,"border")
    local function showBasis(self)
        W.Tip(self,"属性计算说明",f.data.note..(f.data.detail and ("\n"..f.data.detail) or ""))
    end
    W.Hover(f,10,282,304,25,showBasis)
    local modeTip=W.Hover(f,162,10,145,33,showBasis)
    local switch=W.Button(f,208,11,100,30,"",function()
        W.HideTip()
        local ok,reason=P.SwitchPlayerSpec()
        if ok then NS.Refresh() else NS.Notify(reason,"red") end
    end,"accent")
    switch.tip=function(self)
        W.Tip(self,"切换角色专精","切换后自动记录角色属性，不会应用模拟装备。")
    end
    f.switch=switch
    local embellishments=W.Label(f,"",17,310,290,34,14,"mint")
    local icons={}
    for i=1,2 do
        local x=130+(i-1)*93
        local chip=W.Frame(f,x,312,89,29)
        chip.icon=W.Icon(chip,0,2,25)
        chip.part=W.Label(chip,"",30,0,57,29,13,"dim")
        W.Hover(chip,0,0,89,29,function(self)
            if chip.item then W.ItemTip(self,chip.item,NS.Craft.EmbellishmentName(chip.item)) end
        end)
        icons[i]=chip
    end
    local ranking=buildRanking(root)
    root.ranking=ranking
    local card=W.Frame(root,760,438,324,192,"Button")
    W.Box(card,324,192,"161d32","484664")
    W.Art(card,"Core",12,9,33)
    W.Label(card,"虚空核心",53,9,130,32,18,"purple")
    card.more=W.Label(card,"",194,10,110,30,13,"purple","RIGHT")
    W.Rect(card,16,48,292,1,"373953")
    card.title=W.Label(card,"",17,64,203,30,17,"text")
    card.odds=W.Label(card,"",215,61,92,34,22,"mint","RIGHT")
    card.spec=W.Label(card,"",17,100,211,23,13,"dim")
    card.hits=W.Label(card,"",226,100,81,23,13,"dim","RIGHT")
    card.target=W.Label(card,"",17,139,290,30,13,"gold","LEFT",true)
    card.empty=W.Label(card,"",24,55,276,125,14,"dim","CENTER",true)
    card:SetScript("OnEnter",function(self)
        self.edge:Paint("9e8adb")
        coreTip(self,self.first)
    end)
    card:SetScript("OnLeave",function(self)
        self.edge:Paint("484664")
        W.HideTip()
    end)
    card:SetScript("OnClick",function(self)
        if not self.first then return end
        if ranking:IsShown() then NS.CloseTools();return end
        root.picker:Hide()
        ranking.reset=true
        ranking:Show()
        NS.Refresh()
    end)

    function f:Refresh(p)
        local data=NS.Stats.Calculate(p.items,p.specID)
        self.data=data
        local basis=data.note
        if data.mode=="live" or data.mode=="estimate" then
            basis="以角色当前属性为基础，含合剂、附魔和宝石加成"
        elseif data.mode=="snapshot" then
            basis="按专精记录估算，含当时的合剂、附魔和宝石加成"
        end
        self.basis:SetText(basis)
        self.badge:SetText(({live="当前实装",estimate="配装预估",snapshot="专精记录预估",gear="装备合计",pending="读取中",locked="暂不可用"})[data.mode])
        local other=p.specID~=P.ActiveSpec()
        switch:SetShown(other)
        if other then
            switch:SetEnabled(not P.switching)
            switch.label:SetText(P.switching and "切换中…" or "切至"..root.specName:GetText())
            if data.mode=="snapshot" then self.badge:SetText("记录预估") end
        end
        local x,w=other and 116 or 163,other and 84 or 144
        self.badge:ClearAllPoints()
        self.badge:SetPoint("TOPLEFT",self,"TOPLEFT",x,-11)
        self.badge:SetWidth(w)
        modeTip:ClearAllPoints()
        modeTip:SetPoint("TOPLEFT",self,"TOPLEFT",x,-10)
        modeTip:SetWidth(w)
        self.comparison:SetText(data.mode=="snapshot" and "较记录" or data.mode=="gear" and "较身上" or "较实装")
        W.Color(self.badge,(data.mode=="snapshot" or data.mode=="gear") and "gold" or "mint")
        for i,v in ipairs(data) do
            local line=lines[i]
            line.title:SetText(v.label)
            line.value:SetText(numeric(v.value))
            line.percent:SetText(v.percent and ("%.2f%%"):format(v.percent) or (i>2 and "—" or ""))
            local delta=v.delta
            line.delta:SetText(delta and delta~=0 and ((delta>0 and "+" or "−")..numeric(math.abs(delta))) or "—")
            W.Color(line.delta,delta and (delta>0 and "pos" or delta<0 and "red") or "muted")
        end
        local occupied=NS.Craft.Occupied(p.items)
        embellishments:SetText("美化   "..#occupied.." / 2")
        W.Color(embellishments,#occupied>2 and "red" or #occupied==0 and "dim" or "mint")
        for i,chip in ipairs(icons) do
            local slot=occupied[i]
            chip.item=p.items[slot]
            chip:SetShown(slot~=nil)
            if slot then
                chip.icon(chip.item)
                chip.part:SetText(P.names[slot])
            end
        end
        local list,message=NS.Advisor.Rank(p.items,p.specID)
        local best=list[1]
        card.first=best
        card.empty:SetShown(not best)
        for _,label in ipairs({card.title,card.odds,card.spec,card.hits,card.target}) do label:SetShown(best~=nil) end
        if best then
            card.more:SetText(ranking:IsShown() and "收起排行" or ("全部 "..#list.." 项  >"))
            card.title:SetText(best.name)
            card.odds:SetText(chance(best))
            card.spec:SetText(best.tier.."  ·  拾取 "..best.specName)
            card.hits:SetText(hits(best))
            card.target:SetText(targets(best))
            if ranking:IsShown() then ranking:Refresh(list) end
        else
            ranking:Hide()
            card.more:SetText("VoidCore")
            card.empty:SetText(message)
        end
    end
    return f
end
