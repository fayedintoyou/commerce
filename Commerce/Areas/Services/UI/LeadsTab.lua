-- The live feed's Leads tab: who's asking, for what, and the buttons to answer them.
local _, ns = ...
local Util = ns.Util
local Live = ns.Live
local setButton = Live.setButton

local GOLD, GREY, GREEN, RED = "|cffd8b25b", "|cff9d9d9d", "|cff7fd27f", "|cffe06c6c"

local STATUS_LABEL = { new = "", contacted = "whispered", invited = "invited" }

function Live:describe(lead)
  local parts = {}
  for _, r in ipairs(lead.requests) do
    local id = r.recipeId or r.candidates[1]
    local recipe = id and self.app.enchanting.index:get(id)
    if recipe then
      local mark = self.app:knows(id) and GREEN or RED
      local unsure = r.confidence ~= "high" and "?" or ""
      local times = (r.quantity or 1) > 1 and (" x" .. r.quantity) or ""
      table.insert(parts, mark .. Live.shortEnchant(recipe) .. unsure .. times .. "|r")
    end
  end
  if #parts == 0 then
    local slot = lead.slots and lead.slots[1]
    return GREY .. (slot and ("wants a " .. slot .. " enchant") or "wants an enchanter") .. "|r"
  end
  return table.concat(parts, ", ")
end

function Live:fillLead(row, lead, now)
  local app = self.app
  local label = STATUS_LABEL[lead.status] or lead.status
  local repeats = lead.count > 1 and (GREY .. " ×" .. lead.count .. "|r") or ""
  local customer = app.marketData.customers[lead.sender]
  local done = customer and customer.completed or 0
  local regular = done > 0 and (GOLD .. "  regular, " .. done .. (done == 1 and " order" or " orders") .. "|r") or ""
  row.name:SetText(Util.shortName(lead.sender) .. repeats .. regular .. GREY .. "  " .. (lead.channel or "") .. "|r")
  row.when:SetText((label ~= "" and (GOLD .. label .. "|r  ") or "") .. Util.ago(now - lead.lastSeen))
  local extras = {}
  if lead.materials == "customer" then table.insert(extras, "their mats") end
  if lead.materials == "enchanter" then table.insert(extras, "needs mats") end
  if lead.offerCopper then table.insert(extras, Util.money(lead.offerCopper)) end
  if lead.tip then table.insert(extras, "tip") end
  local tail = #extras > 0 and (GREY .. "  · " .. table.concat(extras, " · ") .. "|r") or ""
  row.what:SetText(self:describe(lead) .. tail)
  row.quote:SetText("“" .. lead.message .. "”")
  local b = row.buttons
  setButton(b[1], "Invite", nil, function() app:invite(lead) end)
  setButton(b[2], "Whisper", "Click: send your whisper template.\nShift-click: write your own.", function()
    if IsShiftKeyDown() then app:startWhisper(lead) else app:whisper(lead) end
  end)
  setButton(b[3], "Order", "Start an order for what they asked for.", function() app:orderFromLead(lead) end)
  setButton(b[4], "Dismiss", "Shift-click: ignore this person from now on.", function()
    if IsShiftKeyDown() then app:ignore(lead) else app:dismiss(lead) end
  end)
end

ns.Modules:area("services"):tab({
  id = "leads", label = "Leads", empty = "Nobody asking right now.",
  title = function(live) return "Leads " .. #live.app.leads:open() end,
  list = function(live) return live.app.leads:open() end,
  fill = function(live, row, lead, now) live:fillLead(row, lead, now) end,
})
