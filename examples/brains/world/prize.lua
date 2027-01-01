-- A piece made to order for a feast, to be won there (the owner, 28 Dec: "I really like the idea of our crafters making the
-- prizes"). Whoever has the order learns up to it, buys what it takes with its own money, makes it, and keeps it: not
-- worn, not sold, not posted. The game writes the maker's name on it.
--
--   wb ctl <name> brain input "prize 63742 4306:12 3182:6"   -- the recipe's spell; and what to lay by before it is learnt
--   wb ctl <name> brain input "prize 26928 818:2 @30"        -- @: the skill the teacher asks for it, which the client does not tell
--   wb ctl <name> brain input "prize none"
--
--   prize.order()        -- { spell =, item =, line =, also = { [item] = count } }, or nil
--   prize.mine(item)     -- a held thing is the prize itself (keep.lua asks through its hook)
--   prize.busy()          -- one is ordered and not made yet: its maker goes about alone, for in a group it neither makes nor hunts
--   prize.tell(obs, skill, done)   -- on the board "prizes", for whoever wants to know how far it is
--
-- The order lies in wb.kept(), so that it outlasts a restart; nothing of it is in `memory`.
local M = {}
local protect = include("keep")

local read, now = false, nil
local function facts(k)
  if type(k) ~= "table" or type(k.spell) ~= "number" then return nil end
  local r = wb.recipe and wb.recipe(k.spell)
  if type(r) ~= "table" or not r.makes then return nil end
  local also = {}
  for item, n in pairs(type(k.also) == "table" and k.also or {}) do
    if tonumber(item) and tonumber(n) then also[tonumber(item)] = tonumber(n) end
  end
  return { spell = k.spell, item = r.makes, line = r.skill, also = also, asks = tonumber(k.asks) }
end
function M.order()
  if not read and wb.kept then
    local k = wb.kept()
    k = type(k) == "table" and k.prize or nil
    now = facts(k)
    read = now ~= nil or k == nil                          -- the client may not know its recipes in the first ticks
  end
  return now
end

function M.mine(item) local p = M.order() return p ~= nil and not item.worn and item.entry == p.item end
protect.prize = M.mine
function M.busy()
  if not M.order() then return false end
  for _, i in ipairs(wb.items and wb.items() or {}) do if M.mine(i) then return false end end
  return true
end

function M.input(text)
  local what = type(text) == "string" and text:match("^prize (.+)$")
  if not what then return false end
  if not (wb.keep and wb.kept) then return false end
  local k = wb.kept()
  if type(k) ~= "table" then k = {} end
  if what == "none" then
    k.prize = nil
  else
    local spell, also = tonumber(what:match("^(%d+)")), {}
    for item, n in what:gmatch("(%d+):(%d+)") do also[item] = tonumber(n) end
    if not facts({ spell = spell }) then wb.log("prize: no such recipe: " .. what) return true end
    k.prize = { spell = spell, also = also, asks = tonumber(what:match("@(%d+)")) }
  end
  wb.keep(k)
  read, now = true, facts(k.prize)
  if not now and wb.post then wb.post("prizes", nil) end
  wb.log(now and string.format("prize: %s is ordered of us", wb.item_name and wb.item_name(now.item) or now.item) or "prize: none is ordered of us")
  return true
end

local EVERY, posted = 300, nil                              -- seconds between two notes
function M.tell(obs, skill, done)
  local p = M.order()
  if not p or not wb.post or not obs.time then return end
  if posted and posted.done == done and obs.time >= posted.at and obs.time - posted.at < EVERY then return end
  posted = { at = obs.time, done = done }
  wb.post("prizes", { item = p.item, spell = p.spell, line = p.line, skill = skill, done = done, at = obs.time })
end

return M
