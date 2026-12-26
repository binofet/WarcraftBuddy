-- Gear nobody wears, after a night of raids.
--
--   spare.order(text)   "spare": each blue or purple piece we carry and do not wear, in the log, with
--                       what we wear in its place (somebody decides what becomes of those)
--                       "sell": grey, white and green armour and weapons we do not wear, to the vendor
--                       beside us. True when it was one of these
--   spare.run(obs)      out of a fight, every tick. True while it sells
--
-- Never sold: what keep.lua keeps, blue and better, tools, shirts and tabards, trinkets, and a piece
-- with resistance to anything: it may be somebody's second set.
local keep = include("keep")
local M = {}
local COLOUR = { [3] = "blue", [4] = "purple", [5] = "orange" }
local TOOLS = { [14] = true, [20] = true }      -- weapons that are none: picks and hammers, fishing poles
-- Kinds that go in one place though they are told apart.
local PLACE = { [20] = 5, [21] = 13, [22] = 13, [17] = 13, [26] = 15, [25] = 15, [23] = 14 }
local function place(kind) return PLACE[kind or 0] or kind or 0 end

local function gear(item)
  local f = not item.worn and wb.item(item.entry)
  if f and (f.class == 2 or f.class == 4) and (f.inventory_type or 0) > 0 then return f end
end

function M.sells(obs, item)
  local f = gear(item)
  if not f or (f.quality or 9) > 2 or (f.sell_price or 0) == 0 then return false end
  if f.class == 2 and TOOLS[f.subclass or 0] then return false end
  if f.inventory_type == 4 or f.inventory_type == 19 or f.inventory_type == 12 then return false end
  for _, n in ipairs(f.resist or {}) do if n ~= 0 then return false end end
  return not keep.keep(obs, item)
end

function M.list(obs)
  local n = 0
  for _, item in ipairs(obs.items or {}) do
    local f = gear(item)
    if f and (f.quality or 0) >= 3 then
      local worn = {}
      for _, w in ipairs(obs.items) do
        local g = w.worn and wb.item(w.entry)
        if g and place(g.inventory_type) == place(f.inventory_type) then worn[#worn + 1] = string.format("%s %s", g.name or "?", tostring(g.item_level)) end
      end
      n = n + 1
      wb.log(string.format("SPARE %s|%s|%d|%s|%s", COLOUR[f.quality] or "better", f.name or "?", item.entry, tostring(f.item_level), #worn > 0 and table.concat(worn, " + ") or "nothing"))
    end
  end
  wb.log(string.format("SPARE done: %d", n))
end

function M.order(text)
  if text == "spare" then memory.spare = "list" return true end
  if text == "sell" then memory.spare = { sold = 0, money = 0 } return true end
  return false
end

function M.run(obs)
  local s = memory.spare
  if not s or obs.in_combat or obs.dead or obs.ghost then return false end
  if s == "list" then memory.spare = nil M.list(obs) return false end
  local function over(why)
    wb.log(string.format("SOLD %d pieces for %d copper: %s", s.sold, s.money, why))
    memory.spare = nil
    return false
  end
  local npc
  for _, u in ipairs(obs.units or {}) do
    if not u.is_player and not u.dead and u.hostile ~= true and math.floor((u.npc_flags or 0) / 0x80) % 2 == 1 and u.distance < 8 and (not npc or u.distance < npc.distance) then npc = u end
  end
  if not npc then return over("no vendor beside me") end
  if s.asked and obs.tick < s.asked then return over("begun in another life") end
  local list = wb.vendor_items()
  if not s.asked or not list or list.npc ~= npc.guid then
    if not s.asked then s.asked = obs.tick wb.vendor(npc.guid)
    elseif obs.tick - s.asked > 40 then return over("he shows no wares") end
    return true
  end
  if s.next and obs.tick < s.next then return true end
  for _, item in ipairs(obs.items or {}) do
    if item.guid ~= s.last and M.sells(obs, item) then
      local f = wb.item(item.entry)
      s.last, s.next, s.sold, s.money = item.guid, obs.tick + 2, s.sold + 1, s.money + (f.sell_price or 0)
      wb.log(string.format("SELL %s (item %d), quality %d", f.name or "?", item.entry, f.quality))
      wb.sell(item.guid)
      if s.sold >= 90 then return over("ninety, enough for one stop") end
      return true
    end
  end
  return over("all of it")
end

return M
