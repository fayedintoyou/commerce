-- The live feed's Advert tab: the profile, the message as it will be posted, and a Post button.
local _, ns = ...
local Util = ns.Util
local Live = ns.Live
local button, WIDTH = Live.button, Live.WIDTH

local GREY = "|cff9d9d9d"

function Live:buildAdvert(f)
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", 8, -50)
  p:SetPoint("BOTTOMRIGHT", -8, 8)
  local prev = button(p, 24)
  prev:SetPoint("TOPLEFT", 0, 0)
  prev:SetText("<")
  prev:SetScript("OnClick", function() self.app:cycleAdvertProfile(-1) end)
  local nextButton = button(p, 24)
  nextButton:SetPoint("TOPRIGHT", 0, 0)
  nextButton:SetText(">")
  nextButton:SetScript("OnClick", function() self.app:cycleAdvertProfile(1) end)
  p.profile = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  p.profile:SetPoint("TOP", 0, -5)
  p.text = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.text:SetPoint("TOPLEFT", 2, -30)
  p.text:SetWidth(WIDTH - 24)
  p.text:SetJustifyH("LEFT")
  p.text:SetWordWrap(true)
  p.info = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  p.info:SetPoint("BOTTOMLEFT", 2, 30)
  p.info:SetWidth(WIDTH - 24)
  p.info:SetJustifyH("LEFT")
  p.post = button(p, 120)
  p.post:SetPoint("BOTTOMLEFT", 0, 0)
  p.post:SetScript("OnClick", function() self.app:postAdvert() end)
  local link = button(p, 120)
  link:SetPoint("LEFT", p.post, "RIGHT", 4, 0)
  link:SetText("Link book")
  link.tip = "Puts a link to your enchanting book in the chat box (Enchanting must be open)."
  link:SetScript("OnClick", function() self.app:linkBook() end)
  self.advert = p
end

function Live:fillAdvert(now)
  local app, p = self.app, self.advert
  local profile = app.db.settings.adProfile or "demand"
  local message, ids, left, reason = app:advert()
  p.profile:SetText(profile .. GREY .. ": " .. ns.AdvertService.PROFILES[profile] .. "|r")
  p.text:SetText(message or (GREY .. (app.ADVERT_REASONS[reason] or "") .. "|r"))
  local channel = app.db.settings.adChannel or "Trade"
  p.post:SetText(#channel <= 8 and ("Post to " .. channel) or "Post")
  p.post.tip = "Posts the advert above to " .. channel .. ". Commerce never posts on its own."
  p.post:SetEnabled(message ~= nil)
  local last = app.db.settings.adPosted
  p.info:SetText(string.format("%d/%d characters · %d listed, %d left out%s", message and #message or 0,
    Util.MAX_MESSAGE, #ids, #left, last and (" · posted " .. Util.ago(now - last)) or ""))
end

ns.Modules:area("services"):tab({
  id = "advert", label = "Advert",
  build = function(live, frame)
    live:buildAdvert(frame)
    return live.advert
  end,
  show = function(live, now) live:fillAdvert(now) end,
})
