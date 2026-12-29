local _,NS=...
local W,C,E=NS.W,NS.Craft,NS.Embellishments

-- Only the chosen recipe's compatible reagents are displayed. This overlay
-- belongs to the floating picker so it moves with it and leaves the model free.
local function buildEffects(f,panel,ui,reset)
    local overlay=W.Frame(f,0,0,322,628,"Button",45)
    overlay:Hide()
    local function dismiss() overlay:Hide();W.HideTip() end
    overlay:SetScript("OnClick",dismiss)
    overlay:EnableMouseWheel(true)
    local popup=W.Frame(overlay,16,0,290,1)
    popup:EnableMouse(true)
    local fill=W.Rect(popup,0,0,290,1,"edge")
    local inner=W.Rect(popup,1,1,288,1,"deep",1,"BORDER")
    local choices={}
    local function pick(self)
        if self.reason then NS.Notify(self.reason,"red");return end
        local id=ui.target and ui.target.itemID
        if not id or id~=overlay.recipeID then dismiss();return end
        ui.effects[id]=self.option and self.option.id or nil
        dismiss()
        reset()
    end
    local function entry(i)
        if choices[i] then return choices[i] end
        local b=W.Button(popup,5,5+(i-1)*31,280,30,"",pick,"quiet")
        b.icon=W.Texture(b,nil,5,4,22,22)
        b.icon:SetTexCoord(.08,.92,.08,.92)
        b.name=W.Label(b,"",33,0,174,30,14,"text")
        b.tag=W.Label(b,"",205,0,67,30,12,"dim","RIGHT")
        b.tip=function(self)
            local opt=self.option
            if opt then W.Tip(self,opt.name,opt.tip..(self.reason and "\n"..self.reason or "")) end
        end
        choices[i]=b
        return b
    end
    local function populate()
        local target=ui.target
        local recipe=target and C.recipes[target.itemID]
        local options=recipe and E.groups[recipe.effectSlot]
        if not options then dismiss();return end
        local p=f.checked or NS.Plans.Current()
        overlay.recipeID=target.itemID
        local height=10+(#options+1)*31
        popup:ClearAllPoints()
        popup:SetPoint("TOPLEFT",overlay,"TOPLEFT",16,height-500)
        popup:SetHeight(height)
        fill:SetHeight(height)
        inner:SetHeight(height-2)
        for i=1,#options+1 do
            local b=entry(i)
            local opt=options[i-1]
            local isSelected=target.effectID==(opt and opt.id)
            b.option=opt
            b.reason=opt and E.Conflict(p,f.slot,target,opt.limit)
            b:Show()
            b:Paint(isSelected)
            b.icon:SetShown(opt~=nil)
            if opt then
                local _,_,_,_,icon=C_Item.GetItemInfoInstant(opt.id)
                b.icon:SetTexture(icon or 134400)
            end
            b.name:SetText(opt and opt.name or "无美化")
            W.Color(b.name,b.reason and "muted" or isSelected and "mint" or "text")
            b.tag:SetText(b.reason and (b.reason:find("美化") and "已满" or "受限") or isSelected and "已选" or
                opt and (opt.limit==697 and "户外" or opt.limit==0 and "不占位") or "")
            W.Color(b.tag,b.reason and "red" or isSelected and "mint" or "dim")
        end
        for i=#options+2,#choices do choices[i]:Hide() end
    end
    local control=W.Button(panel,9,99,279,29,"",function()
        if ui.target and C.recipes[ui.target.itemID].effectSlot then
            W.HideTip()
            overlay:Show()
            populate()
        end
    end)
    local label=W.Label(control,"美化",8,0,38,29,13,"gold")
    local name=W.Label(control,"",53,0,157,29,13,"text")
    local count=W.Label(control,"",210,0,38,29,13,"dim","RIGHT")
    local arrow=W.Art(control,"down",255,7,15,"gold")
    control.tip=function(self)
        local opt=ui.target and E.byID[ui.target.effectID]
        if opt then W.Tip(self,opt.name,opt.tip) end
    end
    function control:Refresh(item)
        local recipe=item and C.recipes[item.itemID]
        self:SetShown(recipe~=nil)
        if not recipe or overlay.recipeID~=item.itemID or not recipe.effectSlot then overlay:Hide() end
        if not recipe then return end
        local opt=E.byID[item.effectID]
        arrow:SetShown(recipe.effectSlot~=nil)
        name:SetText(recipe.embellished and "图纸自带" or (opt and opt.name or "无美化"))
        W.Color(name,opt and "mint" or "dim")
        local occupied=C.Occupied(NS.Plans.Current().items)
        count:SetText(#occupied.."/2")
        W.Color(count,#occupied>=2 and "gold" or "dim")
        if overlay:IsShown() then populate() end
    end
    control.overlay=overlay
    return control
end

-- The controls affect the preview only. A row click or the explicit apply
-- button commits one item to the plan and creates one undo checkpoint.
function NS.BuildCraftPanel(f,reset)
    local ui={crest=3,craftRank=5,pair=1,cog=1,effects={}}
    local crests,quality,options={},{},{}
    for i,track in ipairs(C.crests) do
        local key=i
        local b=W.Button(f,12+(i-1)*100,79,97,28,track.title,function()
            ui.crest=key
            if not C.VenomLevel(f.slot,key) then ui.venom=false end
            reset()
        end)
        b.tip=function(self)
            local first,last=C.Level(key,1),C.Level(key,5)
            if first and last then W.Tip(self,C.CrestName(key),("装等 %d – %d"):format(first,last)) end
        end
        crests[i]=b
    end
    for i=1,5 do
        local key=i
        local b=W.Button(f,12+(i-1)*60,114,57,27,"",function()
            ui.craftRank=key
            ui.venom=false
            reset()
        end)
        b.tip=function(self)
            local level=C.Level(ui.crest,key)
            if level then W.Tip(self,"成品品质 "..key.."/5",C.CrestName(ui.crest).."  ·  装等 "..level) end
        end
        quality[i]=b
    end
    -- The space beside the recipe list status is unused by crafting.
    local venom=W.Button(f,234,325,75,25,"",function()
        if not C.VenomLevel(f.slot,ui.crest) then return end
        ui.venom=not ui.venom
        ui.craftRank=5
        reset()
    end,"small")
    venom.tip=function(self)
        local level=C.VenomLevel(f.slot,ui.crest)
        if level then
            W.Tip(self,"晋升毒液石 ×10","品质 5/5  ·  装等 "..(level-6).." → "..level
                .."\n仅预览强化效果，不会消耗材料。")
        end
    end
    local previewItem=W.ItemPreview(f,355)
    local panel=W.Frame(f,12,404,297,175)
    W.Box(panel,297,175,"panel","border")
    local title=W.Label(panel,"",10,5,125,24,14,"gold")
    local selected=W.Label(panel,"",116,5,171,24,12,"mint","RIGHT")
    local note=W.Label(panel,"",10,32,277,62,13,"dim","CENTER",true)
    local effects=buildEffects(f,panel,ui,reset)
    for i=1,6 do
        local index=i
        local b=W.Button(panel,9+(i-1)%3*94,33+math.floor((i-1)/3)*34,91,30,"",function(self)
            if not self.opt then return end
            ui[ui.mode]=index
            reset()
        end,"small")
        b.tip=function(self)
            if self.opt then
                W.Tip(self,C.ReagentName(self.opt),self.opt.label)
            end
        end
        options[i]=b
    end
    local use=W.Button(panel,9,131,279,34,"",function()
        if ui.target then NS.SetSlot(f.slot,ui.target) end
    end,"accent")
    use.tip=function(self)
        local item=ui.target
        if item then W.ItemTip(self,item,C.Description(item)) end
    end
    function ui:Open(item)
        effects.overlay:Hide()
        self.committed=item
        self.venom=C.HasVenom(item) or false
        self.effects={}
        if item and C.recipes[item.itemID] then
            local _,opt=E.Info(item)
            self.effects[item.itemID]=opt and opt.id
        end
        if item and item.kind=="craft" and C.crests[item.crest] then
            self.crest=item.crest
            self.craftRank=item.craftRank or 5
            local recipe=C.recipes[item.itemID]
            if recipe and item.craftOption and C[recipe.mode] and C[recipe.mode][item.craftOption] then
                self[recipe.mode]=item.craftOption
            end
        end
    end
    function ui:Refresh(active,list,current)
        active=active and C.Level(1,1)~=nil
        local enhanced=active and C.VenomLevel(f.slot,self.crest)
        if not enhanced then self.venom=false end
        venom:SetShown(not not enhanced)
        if enhanced then
            venom.label:SetText("毒液石 "..enhanced)
            venom:Paint(self.venom)
        end
        for i,b in ipairs(crests) do
            b:SetShown(active)
            if active then b:Paint(i==self.crest) end
        end
        for i,b in ipairs(quality) do
            b:SetShown(active)
            if active then
                b.label:SetText(C.Level(self.crest,i))
                b:Paint(i==self.craftRank)
            end
        end
        panel:SetShown(active)
        if not active then self.target=nil;previewItem(nil);effects.overlay:Hide();return end
        local item=list[1]
        if current and C.recipes[current.itemID] then
            for _,candidate in ipairs(list) do
                if candidate.itemID==current.itemID then item=candidate;break end
            end
        end
        self.target=item
        previewItem(item)
        local recipe=item and C.recipes[item.itemID]
        local mode=recipe and recipe.mode
        self.mode=mode
        local choices=C[mode]
        local chosen=choices and choices[self[mode]]
        title:SetText(mode=="pair" and "公函" or mode=="cog" and "齿轮" or mode=="fixed" and "固定属性" or "")
        selected:SetText(chosen and C.ReagentName(chosen) or "")
        for i,b in ipairs(options) do
            local opt=choices and choices[i]
            b.opt=opt
            b:SetShown(opt~=nil)
            if opt then
                b.label:SetText(opt.label)
                b:Paint(opt==chosen)
                local x,y=9+(i-1)%3*94,33+math.floor((i-1)/3)*34
                if mode=="cog" then x,y=9+(i-1)%2*94,33+math.floor((i-1)/2)*34 end
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT",panel,"TOPLEFT",x+(mode=="cog" and 47 or 0),-y)
            end
        end
        note:SetShown(not choices)
        if not choices then
            note:SetText(recipe and (recipe.fixed or "固定效果") or "")
        end
        local same=item and current and current.link==item.link
        local reason=item and not same and E.Conflict(f.checked or NS.Plans.Current(),f.slot,item)
        local allowed=item~=nil and not same and not reason
        use:SetEnabled(allowed)
        use:Paint(allowed)
        use:SetAlpha(item and 1 or .5)
        use.label:SetText(reason or (item and (same and "已应用" or "应用到方案") or "暂无装备"))
        if reason then W.Color(use.label,"red") end
        effects:Refresh(item)
    end
    return ui
end
