-- A button on the minimap's edge, made without a library. What a click opens isn't decided here: an area
-- registers a window with `minimap = "LeftButton"` (or "RightButton") and a `minimapTip` line
-- (Core/Modules.lua). Shift-drag moves it round the edge; /cm minimap hides it.
local _, ns = ...
local core = ns.Modules:area("core")

local Minimap_ = {}
ns.Minimap = Minimap_

local DEFAULT_ANGLE = 200 -- degrees round the minimap: 0 is right, 90 is up

function Minimap_:init(app)
  self.app = app
  app.bus:on("CraftSettingsChanged", function() self:update() end)
  self:update()
end

function Minimap_:place()
  local angle = math.rad(tonumber(self.app.db.settings.minimapAngle) or DEFAULT_ANGLE)
  local radius = ((Minimap.GetWidth and Minimap:GetWidth()) or 140) / 2 + 10
  self.button:ClearAllPoints()
  self.button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- The window registered for a mouse button, if any area brought one.
local function windowFor(mouse)
  for _, window in ipairs(ns.Modules:windows()) do
    if window.minimap == mouse then return window end
  end
end

function Minimap_:build()
  local b = CreateFrame("Button", "CommerceMinimapButton", Minimap)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:SetSize(32, 32)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetMovable(true)
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  local background = b:CreateTexture(nil, "BACKGROUND")
  background:SetSize(20, 20)
  background:SetPoint("TOPLEFT", 5, -5)
  background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(18, 18)
  icon:SetPoint("TOPLEFT", 7, -7)
  icon:SetTexture("Interface\\Icons\\Trade_Engraving")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  b:SetScript("OnClick", function(_, mouse)
    local window = windowFor(mouse == "RightButton" and "RightButton" or "LeftButton")
    if window then window.toggle() end
  end)
  b:SetScript("OnEnter", function(btn)
    GameTooltip:SetOwner(btn, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText("Commerce")
    for _, mouse in ipairs({ "LeftButton", "RightButton" }) do
      local window = windowFor(mouse)
      if window and window.minimapTip then GameTooltip:AddLine(window.minimapTip, 1, 1, 1) end
    end
    GameTooltip:AddLine("Shift-drag: move this button", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", GameTooltip_Hide)
  b:SetScript("OnDragStart", function(btn) if IsShiftKeyDown() then btn:StartMoving() end end)
  b:SetScript("OnDragStop", function(btn)
    btn:StopMovingOrSizing()
    -- Keep the angle, so the button stays on the edge.
    local mx, my = Minimap:GetCenter()
    local bx, by = btn:GetCenter()
    if mx and bx then self.app.db.settings.minimapAngle = math.deg(math.atan2(by - my, bx - mx)) end
    self:place()
  end)
  self.button = b
  self:place()
end

function Minimap_:update()
  if not Minimap then return end
  local on = self.app.db.settings.minimapButton
  if on and not self.button then self:build() end
  if self.button then self.button:SetShown(on and true or false) end
end

core:start(function(app) Minimap_:init(app) end)

core:command("minimap", function(app)
  app.db.settings.minimapButton = not app.db.settings.minimapButton
  ns.WoW.print("Minimap button" .. (app.db.settings.minimapButton and " on." or " off."))
  app.bus:emit("CraftSettingsChanged")
end)
