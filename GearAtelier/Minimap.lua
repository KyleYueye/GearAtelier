local addon = ...
if not Minimap then return end

local map, button, angle = Minimap, nil, 220
local dragging, moved = false, false

-- Minimap collectors may take ownership of the button and its anchors.
local function onMap()
    if button:GetParent() ~= map then return false end
    local point, relative, anchor = button:GetPoint()
    return not point or (point == "CENTER" and relative == map and anchor == "CENTER")
end

local function place()
    if not onMap() then return end
    local rx, ry = map:GetWidth() / 2, map:GetHeight() / 2
    if rx <= 0 or ry <= 0 then return end
    local square = GetMinimapShape and GetMinimapShape() == "SQUARE"
    -- A cropped rectangular map can still report its original square size.
    if square and map.GetHitRectInsets then
        local l, r, t, b = map:GetHitRectInsets()
        if l and l == r and l > 0 and l < rx then rx = rx - l end
        if t and t == b and t > 0 and t < ry then ry = ry - t end
    end
    local radians = math.rad(angle)
    local x, y = math.cos(radians), math.sin(radians)
    local u, v = math.abs(x) / rx, math.abs(y) / ry
    local distance = 1 / (square and math.max(u, v) or math.sqrt(u*u + v*v))
    distance = distance / button:GetScale()
    button:ClearAllPoints()
    button:SetPoint("CENTER", map, "CENTER", x * distance, y * distance)
end

local function drag()
    if not onMap() then return end
    local cx, cy = map:GetCenter()
    if not cx or not cy then return end
    local x, y = GetCursorPosition()
    local scale = map:GetEffectiveScale()
    x, y = x / scale - cx, y / scale - cy
    if x*x + y*y < 1 then return end
    angle = math.deg(math.atan2(y, x)) % 360
    moved = true
    place()
end

local function stop()
    if not dragging then return end
    dragging = false
    button:SetScript("OnUpdate", nil)
    if not moved then return end
    -- Allow a drag before the planner or the first stats capture has run.
    if not GearAtelierDB then GearAtelierDB = {plans={}, active=1, version=1} end
    if type(GearAtelierDB) == "table" then GearAtelierDB.minimap = angle end
end

local function hideTip(self)
    if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
end

local function create()
    local saved = type(GearAtelierDB) == "table" and GearAtelierDB.minimap
    if type(saved) == "number" and math.abs(saved) < math.huge then angle = saved % 360 end
    button = CreateFrame("Button", "GearAtelierMinimapButton", map)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(map:GetFrameLevel() + 8)
    button:SetClampedToScreen(true)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    local backing = button:CreateTexture(nil, "BACKGROUND")
    backing:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    backing:SetSize(26, 26)
    backing:SetPoint("CENTER")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetTexture("Interface\\AddOns\\" .. addon .. "\\Art\\Seal")
    button.icon:SetSize(26, 26)
    button.icon:SetPoint("CENTER")
    local rim = button:CreateTexture(nil, "OVERLAY")
    rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    rim:SetSize(53, 53)
    rim:SetPoint("TOPLEFT")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    button:SetScript("OnClick", function()
        if not dragging then SlashCmdList.GEARATELIER() end
    end)
    button:SetScript("OnEnter", function(self)
        if dragging then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("星盘 · 配装助手", 1, .83, .52)
        GameTooltip:AddLine("左键打开或关闭   /pz", 1, 1, 1)
        if onMap() then GameTooltip:AddLine("拖动调整位置", .58, .83, .84) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", hideTip)
    button:SetScript("OnDragStart", function(self)
        if not onMap() then return end
        hideTip(self)
        dragging, moved = true, false
        self:SetScript("OnUpdate", drag)
    end)
    button:SetScript("OnDragStop", stop)
    button:SetScript("OnHide", function(self) stop(); hideTip(self) end)
    map:HookScript("OnSizeChanged", place)
    place()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("UI_SCALE_CHANGED")
events:SetScript("OnEvent", function(_, event)
    if not button then
        if event ~= "UI_SCALE_CHANGED" then create() end
    elseif not dragging then
        place()
    end
end)
