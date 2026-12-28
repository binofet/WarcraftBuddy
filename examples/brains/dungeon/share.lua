-- Mana potions to the healer who has none. (The Blood Furnace, 2026-12-25: the
-- Alliance 62s' healer dry with "no mana potion to drink" at 23:12:06, the
-- tank beside her with six Major Mana Potions in his bags and the other three
-- with seven more; the Horde's healer dry in five fights, five of the same in
-- the bags of the others.) The healer says how many she has while they are
-- under five; whoever carries some and stands beside her hands them over, by
-- the trade that serves the mage's water (camp.hand). Out of fights only, and
-- nobody walks for it.
-- Five of a poor kind are no reason to keep silent: a fight allows one potion.
-- (Uldaman, 2026-12-27 02:58:34: the Alliance 39s' healer drank a Minor one at
-- 31% and was at 9% thirty seconds later, all five dead at the last boss; she
-- had sixteen Minor, so she never asked, and the warlock beside her carried two
-- Greater, four Mana and six Lesser.) So she also says of what level her best
-- five are, and is given better ones.
local M = {}

local ENOUGH = 5       -- the healer's: said and given while under it
local SAY = 80         -- ticks between two sayings
local FRESH = 40       -- seconds a saying is good for
local BESIDE = 8       -- yards: a trade reaches eleven
local OPENS = 24       -- ticks for the window to open
local AGAIN = 160      -- ticks between two offers of ours
local TRIES, REST = 4, 2400   -- offers that came to nothing, then ten minutes without

-- What we can hand back in a trade to make room for what we are given: things
-- for the vendor and nothing else, the grey first. What lies in the window
-- takes no room by the server's own count, so full bags can still be given to.
-- (dg4h, Gnomeregan, 2026-12-26 00:08-01:03: seven gifts of mana potions to
-- the priest, each "trade ended: status 12, inventory result 4", bags full;
-- she was dry with none left when all five died at 01:02.) Never what a quest
-- in our log collects, nor what keep.lua keeps: all quest things and keys.
local function vendor_things(obs)
  local list, wanted, keep = {}, include("wanted").by_quests(obs), include("keep")
  for _, i in ipairs(obs.items or {}) do
    if i.guid and not i.worn and not i.key_ring and not (i.bag == 255 and (i.slot or 0) < 23) and (i.quality or 9) <= 1 and (i.sell_price or 0) > 0 and
       (i.inventory_type or 1) == 0 and not i.use_spell and not wanted[i.entry] and not keep.keep(obs, i) then
      local d = wb.item and wb.item(i.entry)
      if i.quality == 0 or type(d) == "table" and d.class == 15 then list[#list + 1] = i end
    end
  end
  table.sort(list, function(a, b)
    if a.quality ~= b.quality then return a.quality < b.quality end
    local x, y = a.sell_price * (a.count or 1), b.sell_price * (b.count or 1)
    if x ~= y then return x < y end
    return a.guid < b.guid
  end)
  return list
end

-- How many stacks we can take: free slots and what can be handed back, six at most.
local function room(obs) return math.min(6, (obs.free_slots or 0) + #vendor_things(obs)) end

-- Given to, and fewer free slots than stacks in the window: one of ours in for
-- each that lacks a place, one a tick. True when it used the tick.
function M.make_room(obs, t, h)
  local lack = #(type(t.their_items) == "table" and t.their_items or {}) - (obs.free_slots or 0)
  local n = h.handed_back or 0
  if n >= lack then return false end
  if not h.back then h.back = {} for k, i in ipairs(vendor_things(obs)) do h.back[k] = { guid = i.guid, name = i.name or tostring(i.entry) } end end
  local i = h.back[n + 1]
  if not i then return false end
  h.handed_back = n + 1
  wb.trade_put(i.guid)
  wb.log(string.format("DG no room for what we are given: %s handed back for it", i.name))
  return true
end

-- Of what level the poorest of our best five is; 0 with fewer than five.
local function poorest(list)
  table.sort(list, function(a, b) return a.level > b.level end)
  local n = 0
  for _, p in ipairs(list) do
    n = n + p.count
    if n >= ENOUGH then return p.level end
  end
  return 0
end

-- The best kind there is at a level, by what each asks for.
local function best_at(level)
  for _, d in ipairs(include("camp").MANA_POTIONS) do if d[1] <= (level or 0) then return d[1] end end
  return 0
end

-- The healer's: "mp <how many> <stacks she has room for> <level of her best
-- five>" to the others. `list`: her mana potions, { guid, count, level }.
function M.tell(obs, list, tell_all)
  if obs.in_combat or obs.dead or obs.ghost or obs.power_type ~= 0 then return end
  local have, level = 0, poorest(list)
  for _, p in ipairs(list) do have = have + p.count end
  if have >= ENOUGH and level >= best_at(obs.level) then return end
  local at = memory.potion_told
  if type(at) == "number" and obs.tick >= at and obs.tick - at < SAY then return end
  memory.potion_told = obs.tick
  tell_all(string.format("mp %d %d %d", have, room(obs), level))
end

-- Heard by the others.
function M.heard(name, count, now, stacks, level)
  count = tonumber(count)
  if count then memory.potion_ask = { name = string.lower(name), have = count, time = now or 0, room = tonumber(stacks), level = tonumber(level) } end
end

-- A Healthstone to the healer, then to the tank: it has a lock of its own, so the fight's one potion
-- stays for mana. (Vendan's five at General Drakkisath, 2026-12-28 01:22:17: the priest drank a healing
-- potion at 30% health, and at 34% mana the mana potion was refused; the warlock held the only stone.)
-- A character carries one at most (item_template: ItemLimitCategory 3). The two say it while they have
-- none; the warlock gives its own and makes the next at rest (warlock.lua).
local WARLOCK, SHARD = 9, 6265
local function held(obs) return obs.held or rawget(wb, "items") and wb.items() or obs.items or {} end   -- obs.items stops at 64
local function stone_of(obs)
  for _, i in ipairs(held(obs)) do
    local d = wb.item and wb.item(i.entry)
    d = type(d) == "table" and d or {}
    local name = i.name or d.name
    if name and string.find(name, "Healthstone", 1, true) then return i, d.required_level or 0 end
  end
end

-- "stone <healer or tank>" to the others, while a warlock is with us. `keeps`: one of the raid's fives,
-- which hands nothing back to make room, so it asks with a free slot only.
function M.stone_tell(obs, role, tell_all, keeps)
  if role ~= "healer" and role ~= "tank" or obs.class == WARLOCK or obs.in_combat or obs.dead or obs.ghost then return end
  local at = memory.stone_told
  if type(at) == "number" and obs.tick >= at and obs.tick - at < SAY then return end
  local maker
  for _, m in ipairs(obs.party or {}) do
    local u = m.unit and (obs.units or {})[m.unit]
    if u and u.class == WARLOCK then maker = true end
  end
  if not maker or stone_of(obs) or (keeps and (obs.free_slots or 0) or room(obs)) < 1 then return end
  memory.stone_told = obs.tick
  tell_all("stone " .. role)
end

function M.stone_heard(name, role, now)
  if type(memory.stone_ask) ~= "table" then memory.stone_ask = {} end
  if role == "healer" or role == "tank" then memory.stone_ask[string.lower(name)] = { role = role, time = now or 0 } end
end

-- The warlock's: true when it asked for the trade. To the tank only with a shard left for the next.
local function stone_offer(obs, now, say, g)
  if obs.class ~= WARLOCK or type(memory.stone_ask) ~= "table" or next(memory.stone_ask) == nil then return false end
  local stone, level = stone_of(obs)
  if not stone then return false end
  local shard, to = false, nil
  for _, i in ipairs(held(obs)) do if i.entry == SHARD then shard = true end end
  for _, m in ipairs(obs.party or {}) do
    local a = memory.stone_ask[string.lower(m.name or "")]
    if a and now >= a.time and now - a.time <= FRESH and m.in_view and not m.dead and m.online ~= false and (m.distance or 99) <= BESIDE and
       level <= (m.level or 0) and (a.role == "healer" or shard and not to) then to = m end
  end
  if not to then return false end
  local name = string.lower(to.name)
  memory.potion_gift = { at = obs.tick, tries = g and g.tries < TRIES and g.tries + 1 or 1, open = true, guid = to.guid, name = name, give = { stone.guid }, count = 0, stone = true }
  if obs.moving then wb.stop() end
  wb.trade_ask(to.guid)
  say(obs, string.format("a Healthstone to %s, the %s", name, memory.stone_ask[name].role))
  return true
end

-- One who carries some: true while the tick is the offer's. `list`: our mana
-- potions, { guid, count, level }.
function M.offer(obs, list, now, say)
  local g = memory.potion_gift
  if type(g) ~= "table" or type(g.at) ~= "number" or type(g.tries) ~= "number" or obs.tick < g.at then g = nil memory.potion_gift = nil end
  if g and g.open then
    if obs.in_combat or obs.tick - g.at > OPENS then g.open = nil return false end
    return true
  end
  local a = memory.potion_ask
  if obs.in_combat or obs.dead or obs.ghost or not wb.trade_ask or not wb.trade_put or (wb.trade and wb.trade()) then return false end
  local resting = g and (obs.tick - g.at < AGAIN or g.tries >= TRIES and obs.tick - g.at < REST)
  if not resting and stone_offer(obs, now, say, g) then return true end
  if #list == 0 then return false end
  if type(a) ~= "table" or type(a.time) ~= "number" or type(a.have) ~= "number" or a.have >= ENOUGH and type(a.level) ~= "number" or now - a.time > FRESH or now < a.time then return false end
  if resting then return false end
  for _, m in ipairs(obs.party or {}) do
    if string.lower(m.name or "") == a.name and m.in_view and not m.dead and m.online ~= false and (m.distance or 99) <= BESIDE then
      local give, n = {}, 0
      local most = type(a.room) == "number" and math.min(a.room, 6) or 6
      if most < 1 then
        if memory.potion_no_room ~= a.name then
          memory.potion_no_room = a.name
          say(obs, string.format("no mana potions to %s: no room in those bags and nothing to hand back", a.name))
        end
        return false
      end
      memory.potion_no_room = nil
      -- Fewer than five: whatever she can drink. Five: five better than those.
      local held, above = a.have, 0
      if held >= ENOUGH then held, above = 0, a.level end
      table.sort(list, function(x, y) return x.level > y.level end)
      for _, p in ipairs(list) do
        if held + n < ENOUGH and #give < most and p.level <= (m.level or 0) and p.level > above then give[#give + 1], n = p.guid, n + p.count end
      end
      if n == 0 then return false end
      memory.potion_gift = { at = obs.tick, tries = g and g.tries < TRIES and g.tries + 1 or 1, open = true, guid = m.guid, name = a.name, give = give, count = n }
      if obs.moving then wb.stop() end
      wb.trade_ask(m.guid)
      say(obs, string.format("%d mana potions to %s, who has %d%s", n, a.name, a.have, a.have >= ENOUGH and ", but none so good" or ""))
      return true
    end
  end
  return false
end

-- The window open with her: ours put in, one a tick, then accepted. True when
-- the trade is this one. `h`: camp.hand's note of the trade.
function M.put(obs, t, h)
  local g = memory.potion_gift
  if type(g) ~= "table" or not g.open or g.guid ~= t.with or type(g.give) ~= "table" then return false end
  g.at = obs.tick
  h.potions = true
  local n = (h.potion_puts or 0) + 1
  if g.give[n] then
    h.potion_puts = n
    wb.trade_put(g.give[n])
    return true
  end
  if not t.we_accepted and obs.tick - h.since > 4 and obs.tick - (h.accepted or -99) >= 8 then h.accepted = obs.tick wb.trade_accept() end
  return true
end

-- The window gone: `whole` when both had accepted.
function M.over(whole)
  local g, a = memory.potion_gift, memory.potion_ask
  if type(g) ~= "table" or not g.open then return end
  g.open = nil
  if whole then
    g.tries = 0
    if g.stone then
      if type(memory.stone_ask) == "table" then memory.stone_ask[g.name] = nil end
    elseif type(a) == "table" then a.have, a.level = (a.have or 0) + (g.count or 0), nil end   -- until she says it herself
  end
  wb.log(string.format("DG %s to %s: %s", g.stone and "a Healthstone" or "mana potions", tostring(g.name), whole and "given" or "the trade came to nothing"))
end

return M
