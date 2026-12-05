-- The services area's lines of /cm help, in the order they're shown. A line may cover several commands,
-- which is why they're kept together here and not beside each handler. Add a new line at the end.
local _, ns = ...
local area = ns.Modules:area("services")

for _, line in ipairs({
  "/cm — show or hide the live feed",
  "/cm available | busy | away | guild | manual — who to alert for",
  "/cm market — the Market window; /cm market <days> — a summary in chat",
  "/cm sync — read your enchanting recipes",
  "/cm whisper <text> — your whisper template",
  "/cm known — only show requests you can do",
  "/cm sound — sound on or off",
  "/cm orders — open orders; /cm ledger — what you've earned",
  "/cm ad [demand | rare | best | pinned | post] — your advert; /cm ad opening|closing|channel <text>",
  "/cm pin <enchant> — always include it in adverts",
  "/cm fee <enchant> <amount> — your fee; /cm fees lists them",
  "/cm customers — your customers; /cm note <name> <text> — a note on one",
  "/cm link <enchant> — link it in chat; /cm book — link your enchanting book",
  "/cm mats <text> — the materials whisper (%s becomes the list)",
  "/cm thanks on | off | <text> — a thank-you whisper when someone pays",
  "/cm autoinvite — invite people with an open request who whisper \"inv\"",
}) do
  area:help(line)
end

-- Shown after every area's lines.
area:help("/cm test [message] — try a chat line", true)
