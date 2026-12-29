local addon, NS = ...
local W = {}
NS.W = W
local palette = {
    base="0a1220", header="101e2c", panel="101d2b", deep="0b1725", card="152636",
    active="1a3c42", border="304559", faint="213446", edge="68624f", gold="f1d498",
    text="e4edf1", dim="a0b4c4", muted="819aad", mint="71e6ce", pos="7ce3b3",
    red="ff958d", purple="c3b0ff", blue="8ebbff", black="030911", white="ffffff",
    primary="edc47a", stamina="ef8c90", haste="64e4cb", crit="ffb071", mastery="bcabff", versatility="89b6fb",
}
local function rgb(c,a)
    c=palette[c] or c or palette.text
    return tonumber(c:sub(1,2),16)/255,tonumber(c:sub(3,4),16)/255,tonumber(c:sub(5,6),16)/255,a or 1
end
function W.Color(fs,c) fs:SetTextColor(rgb(c)) end
function W.Tint(tex,c,alpha) tex:SetVertexColor(rgb(c,alpha)) end
function W.Fill(tex,c,alpha) tex:SetColorTexture(rgb(c,alpha)) end
function W.Asset(name) return "Interface\\AddOns\\"..addon.."\\Art\\"..name end

local function place(obj,parent,x,y,w,h)
    obj:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    obj:SetSize(w,h)
    return obj
end
function W.Frame(parent,x,y,w,h,kind,level)
    local f=place(CreateFrame(kind or "Frame",nil,parent),parent,x,y,w,h)
    if level then f:SetFrameLevel(parent:GetFrameLevel()+level) end
    return f
end

function W.Rect(parent,x,y,w,h,c,alpha,layer)
    local t=place(parent:CreateTexture(nil,layer or "BACKGROUND"),parent,x,y,w,h)
    W.Fill(t,c,alpha)
    return t
end
function W.Texture(parent,texture,x,y,w,h,layer,color)
    local t=place(parent:CreateTexture(nil,layer or "ARTWORK"),parent,x,y,w,h)
    if texture then t:SetTexture(texture) end
    if color then W.Tint(t,color) end
    return t
end
function W.Art(parent,name,x,y,size,c)
    return W.Texture(parent,W.Asset(name),x,y,size,size,"ARTWORK",c)
end
function W.Edge(f,w,h,c,x,y)
    x,y=x or 0,y or 0
    local t = {
        W.Rect(f,x,y,w,1,c,nil,"BORDER"), W.Rect(f,x,y+h-1,w,1,c,nil,"BORDER"),
        W.Rect(f,x,y,1,h,c,nil,"BORDER"), W.Rect(f,x+w-1,y,1,h,c,nil,"BORDER"),
    }
    function t:Paint(color)
        for _,line in ipairs(self) do W.Fill(line,color) end
    end
    return t
end
function W.Box(f,w,h,bg,edge,alpha)
    f.fill=W.Rect(f,0,0,w,h,bg,alpha)
    f.fill:SetDrawLayer("BACKGROUND",-7)
    f.edge=W.Edge(f,w,h,edge)
end

-- A tool window is a sibling of the model, not a cover on top of it.
-- StartMoving detaches the default edge anchor. Keep that position while
-- browsing different slots, then let the next opening choose a free edge.
function W.Floating(root,height)
    local f=W.Frame(root,0,0,322,height,nil,12)
    f:Hide()
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:EnableMouseWheel(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function(self)
        self.dragging=true
        self:StartMoving()
    end)
    local function stop(self)
        if self.dragging then
            self:StopMovingOrSizing()
            self.dragging=false
        end
    end
    f:SetScript("OnDragStop",stop)
    f:SetScript("OnHide",stop)
    local shadow=W.Rect(f,-3,-3,328,height+6,"black",.45)
    shadow:SetDrawLayer("BACKGROUND",-8)
    W.Box(f,322,height,"deep","edge")
    function f:PanelHeight(h)
        if height==h then return end
        height=h
        self:SetHeight(h)
        shadow:SetHeight(h+6)
        self.fill:SetHeight(h)
        self.edge[2]:ClearAllPoints()
        self.edge[2]:SetPoint("TOPLEFT",self,"TOPLEFT",0,1-h)
        self.edge[3]:SetHeight(h)
        self.edge[4]:SetHeight(h)
    end
    W.Rect(f,1,1,320,38,"header")
    for i=0,1 do
        for j=0,2 do W.Rect(f,262+5*i,14+5*j,2,2,"muted",.9,"ARTWORK") end
    end
    return f
end

local face = GameFontNormal:GetFont()
function W.Label(parent,s,x,y,w,h,sz,c,align,wrap)
    local t=place(parent:CreateFontString(nil,"OVERLAY","GameFontNormal"),parent,x,y,w,h)
    t:SetFont(face,sz,"")
    t:SetJustifyH(align or "LEFT")
    t:SetJustifyV("MIDDLE")
    t:SetWordWrap(wrap or false)
    t:SetShadowColor(0,0,0,.65)
    t:SetShadowOffset(1,-1)
    W.Color(t,c)
    t:SetText(s or "")
    return t
end

local function anchor(owner)
    local x=owner:GetRight()
    if x and x*owner:GetEffectiveScale() > (UIParent:GetWidth()-350)*UIParent:GetEffectiveScale() then
        return "ANCHOR_LEFT"
    end
    return "ANCHOR_RIGHT"
end
function W.Tip(owner,title,body)
    GameTooltip:SetOwner(owner,anchor(owner))
    GameTooltip:SetText(title,1,.86,.58)
    if body and body~="" then GameTooltip:AddLine(body,.78,.85,.91,true) end
    GameTooltip:Show()
end
function W.ItemTip(owner,item,extra)
    if not item or not item.link then return end
    GameTooltip:SetOwner(owner,anchor(owner))
    GameTooltip:SetHyperlink(item.link)
    if extra then GameTooltip:AddLine(extra,.46,.91,.81,true) end
    GameTooltip:Show()
end
function W.HideTip() GameTooltip:Hide() end
function W.Hover(parent,x,y,w,h,tip)
    local hover=W.Frame(parent,x,y,w,h)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter",tip)
    hover:SetScript("OnLeave",W.HideTip)
    return hover
end
function W.Button(parent,x,y,w,h,title,fn,style)
    local b=W.Frame(parent,x,y,w,h,"Button")
    local quiet=style=="quiet"
    W.Box(b,w,h,quiet and "deep" or "card","border",quiet and 0 or .98)
    b.label=W.Label(b,title,3,0,w-6,h,style=="small" and 12 or 14,"text","CENTER")
    function b:Paint(active)
        self.selected=active
        local focus=active or self.hot
        W.Fill(self.fill,active and "active" or (self.hot and "213b49" or "card"),focus and 1 or (quiet and 0 or .98))
        self.edge:Paint(focus and "5ab8af" or "border")
        for _,line in ipairs(self.edge) do line:SetShown(focus or not quiet) end
        W.Color(self.label,active and "mint" or (self.hot and "white" or (quiet and "dim" or "text")))
    end
    b:Paint(style=="accent")
    b:SetScript("OnEnter",function(self)
        self.hot=true
        self:Paint(self.selected)
        if self.tip then self:tip() end
    end)
    b:SetScript("OnLeave",function(self)
        self.hot=false
        self:Paint(self.selected)
        W.HideTip()
    end)
    b:SetScript("OnHide",function(self)
        self.hot=false
        self:Paint(self.selected)
    end)
    if fn then b:SetScript("OnClick",fn) end
    return b
end

-- A wheel notch moves part of a row. Keep one extra row for the two
-- clipped edges, so a large bag or a long plan history stays inexpensive.
function W.ScrollList(parent,x,top,width,stride,gap,barGap)
    local height=stride-gap
    local view=W.Frame(parent,x,top,width,height,"ScrollFrame")
    local content=CreateFrame("Frame",nil,view)
    content:SetSize(width,height)
    view:SetScrollChild(content)
    view.content=content
    local barX=x+width+(barGap or 3)
    local track=W.Rect(parent,barX,top,3,height,"border",.6)
    local thumb=W.Rect(parent,barX,top,3,height,"mint",.8,"ARTWORK")
    track:Hide()
    thumb:Hide()
    local pos,goal,maximum=0,0,0
    local size,count,first,last=0,0,1,0
    local rows={}
    local moving=false
    local function clamp(n) return math.max(0,math.min(n,maximum)) end
    local function hideOwned(b)
        if GameTooltip.GetOwner and GameTooltip:GetOwner()==b then W.HideTip() end
    end
    local function render(force)
        local a=math.floor((pos+gap)/stride)+1
        local z=math.min(count,math.ceil((pos+height)/stride))
        if not force and a==first and z==last then return end
        first,last=a,z
        for _,b in pairs(rows) do
            local i=b.listIndex
            if i and (i<a or i>z or force and b~=rows[1+(i-1)%(size+1)]) then
                hideOwned(b)
                b.listIndex=nil
                b:Hide()
            end
        end
        for i=a,z do
            local slot=1+(i-1)%(size+1)
            local b=rows[slot]
            if not b then
                b=view:MakeRow(content)
                rows[slot]=b
                b:HookScript("OnHide",hideOwned)
            end
            local changed=b.listIndex~=i
            if changed then
                b.listIndex=i
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT",content,"TOPLEFT",0,-(i-1)*stride)
            end
            if force or changed then
                view:BindRow(b,i)
                b:Show()
            end
        end
    end
    local function tip()
        if moving or not view:IsVisible() or not view:IsMouseOver() then return end
        for _,b in pairs(rows) do
            if b.listIndex and b.tip and b:IsMouseOver() and b.hot then b:tip();return end
        end
    end
    local function place(n,force)
        local wasTop,wasBottom=pos==0,pos==maximum
        local oldFirst,oldLast=first,last
        pos=n
        view:SetVerticalScroll(n)
        if maximum>0 then
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPLEFT",parent,"TOPLEFT",barX,-top-(height-thumb:GetHeight())*n/maximum)
        end
        render(force)
        if view.Range and (force or first~=oldFirst or last~=oldLast
            or wasTop~=(n==0) or wasBottom~=(n==maximum)) then
            view:Range(first,last,n>0,n<maximum)
        end
    end
    local function stop()
        moving=false
        goal=pos
        view:SetScript("OnUpdate",nil)
    end
    local function slide(_,dt)
        local n=goal+(pos-goal)*math.exp(-22*dt)
        if math.abs(n-goal)<.1 then
            place(goal)
            stop()
            tip()
        else place(n) end
    end
    local function glide(n)
        goal=clamp(n)
        if goal==pos then stop();tip();return end
        if not moving then
            for _,b in pairs(rows) do hideOwned(b) end
            moving=true
            view:SetScript("OnUpdate",slide)
        end
    end
    function view:Wheel(delta)
        if maximum>0 then glide(goal-delta*22) end
    end
    function view:Page(direction)
        glide((math.floor(goal/stride+.5)+size*direction)*stride)
    end
    function view:IsSliding() return moving end
    view:EnableMouseWheel(true)
    view:SetScript("OnMouseWheel",view.Wheel)
    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel",function(_,delta) view:Wheel(delta) end)
    view:SetScript("OnHide",stop)
    function view:Refresh(capacity,total,focus,y)
        if y and top~=y then
            top=y
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-top)
            track:ClearAllPoints()
            track:SetPoint("TOPLEFT",parent,"TOPLEFT",barX,-top)
        end
        size,count=math.max(1,capacity),total
        height=size*stride-gap
        maximum=math.max(0,(count-size)*stride)
        local resized=self:GetHeight()~=height or content:GetHeight()~=height+maximum
        if resized then
            self:SetHeight(height)
            track:SetHeight(height)
            content:SetHeight(height+maximum)
            if self.UpdateScrollChildRect then self:UpdateScrollChildRect() end
        end
        track:SetShown(maximum>0)
        thumb:SetShown(maximum>0)
        thumb:SetHeight(math.max(12,height*height/(height+maximum)))
        goal=clamp(goal)
        if focus then
            pos=clamp((focus-1)*stride-(height-stride+gap)/2)
            stop()
        elseif goal==clamp(pos) then
            pos=goal
            stop()
        end
        place(clamp(pos),true)
        tip()
    end
    return view
end


function W.Action(parent,x,y,size,icon,label,fn,color)
    local b=W.Button(parent,x,y,size,size,"",fn,"quiet")
    local iconSize=math.floor(size*.56+.5)
    local margin=math.floor((size-iconSize)/2)
    b.symbol=W.Art(b,icon,margin,margin,iconSize,color or "dim")
    b.tip=function(self) W.Tip(self,label) end
    return b
end

function W.Input(parent,x,y,w,h,placeholder,search)
    local shell=W.Frame(parent,x,y,w,h)
    W.Box(shell,w,h,"base","border")
    if search then W.Art(shell,"search",8,(h-16)/2,16,"muted") end
    local indent=search and 30 or 10
    local edit=W.Frame(shell,indent,1,w-indent-9,h-2,"EditBox")
    edit:SetFont(face,14,"")
    edit:SetTextColor(rgb("text"))
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(search and 40 or 18)
    edit.hint=W.Label(shell,placeholder,indent,1,w-indent-8,h-2,13,"muted")
    edit:SetScript("OnTextChanged",function(self,user)
        self.hint:SetShown(self:GetText()=="")
        if user and self.changed then self:changed() end
    end)
    edit:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    edit:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    edit:SetScript("OnEditFocusGained",function() shell.edge:Paint("mint") end)
    edit:SetScript("OnEditFocusLost",function() shell.edge:Paint("border") end)
    shell:EnableMouse(true)
    shell:SetScript("OnMouseDown",function() edit:SetFocus() end)
    return edit
end

function W.Quality(item)
    return ({[0]="929597",[1]="d6e1ea",[2]="7ad869",[3]="6caeff",[4]="c68af5",
        [5]="ffad5a",[6]="f2d393",[7]="89cfec",[8]="88d6ed"})[item and item.quality] or "muted"
end
function W.Icon(parent,x,y,size)
    local t=W.Texture(parent,nil,x+2,y+2,size-4,size-4)
    t:SetTexCoord(.075,.925,.075,.925)
    local edge=W.Edge(parent,size,size,"border",x,y)
    return function(item,placeholder)
        t:SetTexture(item and item.icon or placeholder or 134400)
        t:SetAlpha(item and 1 or .62)
        edge:Paint(W.Quality(item))
    end
end

function W.Track(item)
    if not item or not item.track then return "" end
    return (item.track=="hero" and "英雄 " or "神话 ")..(item.rank or "?")
end
function W.Name(item)
    return item.name or ("物品 #"..item.itemID)
end

function W.ItemPreview(f,y)
    local preview=W.Frame(f,12,y,297,43)
    W.Box(preview,297,43,"deep","border")
    local name=W.Label(preview,"",8,1,212,19,12,"gold")
    local level=W.Label(preview,"",221,1,68,19,12,"dim","RIGHT")
    local values=W.Label(preview,"",8,20,281,21,12,"text")
    local stats={"主属性","耐力","急速","暴击","精通","全能"}
    return function(item)
        preview:SetShown(item~=nil)
        if not item then return end
        name:SetText(W.Name(item))
        level:SetText("装等 "..item.ilvl)
        local result,primary=NS.Stats.ItemValues(item,NS.Plans.Current().specID)
        local parts={}
        if result then
            for i,value in ipairs(result) do
                if value>0 then
                    parts[#parts+1]=(i==1 and primary or stats[i]).." "..value
                end
            end
        end
        values:SetText(#parts>0 and table.concat(parts,"    ") or "—")
    end
end
