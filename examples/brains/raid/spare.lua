-- Gear nobody wears, after a night of raids.
--
--   spare.order(text)   "spare": each blue or purple piece we carry and do not wear, in the log, with
--                       what we wear in its place (somebody decides what becomes of those)
--                       "sell": armour and weapons we do not wear, to the vendor beside us, by the
--                       rule at M.sells; "sell to <guid> <x> <y> <z>": walked to first, and mended
--                       there too; "would sell": only says what would go. True when it was one of these
--   spare.run(obs)      out of a fight, every tick. True while it sells
--
-- Never sold, second copies apart: what keep.lua keeps, purple and better, trinkets, and a piece with
-- resistance to anything: it may be somebody's second set. Tools, shirts and tabards never.
local keep = include("keep")
local M = {}
-- Everything we hold: obs.items ends at 64 things, and 38 of our forty carry more (26 Dec 02:56), so
-- gear further back was neither named nor sold. The list is left on the observation as elsewhere.
local function held(obs)
  if obs.held then return obs.held end
  local all = wb.items and wb.items()
  if type(all) ~= "table" then return obs.items or {} end
  obs.held = all
  return all
end
local COLOUR = { [3] = "blue", [4] = "purple", [5] = "orange" }
local TOOLS = { [14] = true, [20] = true }      -- weapons that are none: picks and hammers, fishing poles
-- Kinds that go in one place though they are told apart.
local PLACE = { [20] = 5, [21] = 13, [22] = 13, [17] = 13, [26] = 15, [25] = 15, [23] = 14 }
local function place(kind) return PLACE[kind or 0] or kind or 0 end

local function gear(item)
  local f = not item.worn and wb.item(item.entry)
  if f and (f.class == 2 or f.class == 4) and (f.inventory_type or 0) > 0 then return f end
end

-- One-handers, two-handers and what is swung in the left hand; bows, guns and wands are apart.
local MELEE = { [13] = true, [21] = true, [22] = true, [17] = true }
local function resists(f) for _, n in ipairs(f.resist or {}) do if n ~= 0 then return true end end return false end
local function facts(item) return wb.item(item.entry) or {} end
-- The best of its sort in the bags stays, where none is worn: which (item) -> true.
local function best(obs, sort)
  local most
  for _, item in ipairs(held(obs)) do
    local f = facts(item)
    if sort(f) then
      if item.worn then return nil end
      local m = most and facts(most)
      if not m or (f.item_level or 0) > (m.item_level or 0) or (f.item_level or 0) == (m.item_level or 0) and item.guid < most.guid then most = item end
    end
  end
  return most and most.guid
end
-- The one weapon beside the worn ones that stays: the best that is no second copy.
local function second(obs, copy)
  local most
  for _, item in ipairs(held(obs)) do
    local f = facts(item)
    if f.class == 2 and MELEE[f.inventory_type or 0] and not item.worn and not copy[item.entry] and not TOOLS[f.subclass or 0] then
      local m = most and facts(most)
      if not m or (f.item_level or 0) > (m.item_level or 0) or (f.item_level or 0) == (m.item_level or 0) and item.guid < most.guid then most = item end
    end
  end
  return most and most.guid
end

-- Common goods that only fill the bags (Thrall, 27 Dec): Bone Fragments, Dark Iron Scraps, Core of Elements, Dark Iron
-- Residue, Evil Bat Eye and small potions; and the bags of 14 nobody wears since all have better ones. In the forty's
-- bags on 27 Dec at 13:14 these were some 170 stacks. Only while the client calls them common.
local NEEDLESS = { [22526] = true, [22528] = true, [22527] = true, [18945] = true, [11404] = true, [118] = true, [858] = true, [929] = true, [1710] = true, [2455] = true }
local OLD_BAG = { [14046] = true, [3914] = true }
local function needless(item)
  local f = not item.worn and (NEEDLESS[item.entry] or OLD_BAG[item.entry]) and wb.item(item.entry)
  if not f or (f.quality or 9) > 1 or (f.sell_price or 0) == 0 then return false end
  if NEEDLESS[item.entry] then return "common goods" end
  -- One in its place on the character (slots 19 to 22) is in use, though it is not called worn.
  return item.bag and item.slot and not (item.bag == 255 and item.slot >= 19 and item.slot <= 22) and "a bag nobody wears"
end

-- Whether it goes, and why. The rule for blue and purple is Thrall's (25 Dec): a second copy of what is
-- worn goes, purple too; other purple stays. Blue goes five or more levels below what is worn there,
-- unless it resists something, is a trinket, or is the weapon or shield one should have by him.
function M.sells(obs, item)
  local why = needless(item)
  if why then return why end
  local f = gear(item)
  if not f or (f.sell_price or 0) == 0 then return false end
  if f.class == 2 and TOOLS[f.subclass or 0] then return false end
  if f.inventory_type == 4 or f.inventory_type == 19 then return false end
  local copy = {}
  for _, w in ipairs(held(obs)) do if w.worn then copy[w.entry] = true end end
  local q = f.quality or 9
  if obs.class == 3 and include("raid/second_bow").is(item) then return false end      -- for when the first is broken
  if copy[item.entry] then return q <= 4 and "second copy" end
  if q > 3 or f.inventory_type == 12 or resists(f) or keep.keep(obs, item) then return false end
  if obs.class == 1 or obs.class == 2 then
    if item.guid == best(obs, function(g) return g.inventory_type == 14 end) then return false end
    if item.guid == best(obs, function(g) return g.class == 2 and not TOOLS[g.subclass or 0] and (g.inventory_type == 13 or g.inventory_type == 21) end) then return false end
  elseif item.guid == second(obs, copy) then return false end
  if q < 3 then return "not blue" end
  local least
  for _, w in ipairs(held(obs)) do
    local g = w.worn and facts(w)
    if g and place(g.inventory_type) == place(f.inventory_type) then least = math.min(least or 999, g.item_level or 0) end
  end
  if least and f.item_level and f.item_level <= least - 5 then return "worn is " .. least end
  return false
end

function M.list(obs)
  local n = 0
  for _, item in ipairs(held(obs)) do
    local f = gear(item)
    if f and (f.quality or 0) >= 3 then
      local worn = {}
      for _, w in ipairs(held(obs)) do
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
  if text == "would sell" then memory.spare = "would" return true end
  if text == "sell" then memory.spare = { sold = 0, money = 0 } return true end
  local guid, x, y, z = string.match(text, "^sell to (%x+) (%-?[%d.]+) (%-?[%d.]+) (%-?[%d.]+)$")
  if guid then memory.spare = { sold = 0, money = 0, to = { guid = guid, x = tonumber(x), y = tonumber(y), z = tonumber(z) } } return true end
  return false
end

-- A visit's own ends, in ticks: the walk, the wait for the wares, and that many pieces at one in NEXT ticks. M.VISIT is
-- all of them, one after the other: whoever waits for a visitor (raid/bot.lua) waits no longer than this.
local WALK, WARES, PIECES, NEXT = 240, 40, 90, 2
M.VISIT = WALK + WARES + PIECES * NEXT

function M.run(obs)
  local s = memory.spare
  if not s or obs.in_combat or obs.dead or obs.ghost then return false end
  if s == "would" then
    memory.spare = nil
    local n = 0
    for _, item in ipairs(held(obs)) do
      local why = M.sells(obs, item)
      if why then n = n + 1 local f = facts(item) wb.log(string.format("WOULD %s|%d|quality %d|level %s|%s", f.name or "?", item.entry, f.quality, tostring(f.item_level), why)) end
    end
    wb.log(string.format("WOULD done: %d", n))
    return false
  end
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
  -- Named with his place: with forty of us about him he is not among the 24 nearest that are listed.
  if s.to then
    npc = s.to
    if (obs.x - npc.x) ^ 2 + (obs.y - npc.y) ^ 2 > 4.5 ^ 2 then
      s.walk = (s.walk or 0) + 1
      if s.walk > WALK then return over("a minute, and not at him") end
      if s.walk % 8 == 1 or not obs.moving then wb.move_to(npc.x, npc.y, npc.z) end
      return true
    end
    if obs.moving then wb.stop() return true end
  end
  if not npc then return over("no vendor beside me") end
  if s.asked and obs.tick < s.asked then return over("begun in another life") end
  local list = wb.vendor_items()
  if not s.asked or not list or list.npc ~= npc.guid then
    if not s.asked then s.asked = obs.tick wb.vendor(npc.guid)
    elseif obs.tick - s.asked > WARES then return over("he shows no wares") end
    return true
  end
  if s.next and obs.tick < s.next then return true end
  s.asked_for = s.asked_for or {}
  for _, item in ipairs(held(obs)) do
    local why = not s.asked_for[item.guid] and M.sells(obs, item)
    if why and s.plain and (facts(item).quality or 9) > 2 then why = nil end      -- at a repair bot nothing blue or better goes
    if why then
      local f = wb.item(item.entry)
      s.asked_for[item.guid], s.next, s.sold, s.money = true, obs.tick + NEXT, s.sold + 1, s.money + (f.sell_price or 0)
      wb.log(string.format("SELL %s|%d|quality %d|level %s|%s", f.name or "?", item.entry, f.quality, tostring(f.item_level), why))
      wb.sell(item.guid)
      if s.sold >= PIECES then return over("ninety, enough for one stop") end
      return true
    end
  end
  if s.to then wb.repair(npc.guid) end
  return over("all of it")
end

return M
