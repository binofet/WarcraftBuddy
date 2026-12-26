-- Mana potions to the healer who has none. (The Blood Furnace, 2026-12-25: the
-- Alliance 62s' healer dry with "no mana potion to drink" at 23:12:06, the
-- tank beside her with six Major Mana Potions in his bags and the other three
-- with seven more; the Horde's healer dry in five fights, five of the same in
-- the bags of the others.) The healer says how many she has while they are
-- under five; whoever carries some and stands beside her hands them over, by
-- the trade that serves the mage's water (camp.hand). Out of fights only, and
-- nobody walks for it.
local M = {}

local ENOUGH = 5       -- the healer's: said and given while under it
local SAY = 80         -- ticks between two sayings
local FRESH = 40       -- seconds a saying is good for
local BESIDE = 8       -- yards: a trade reaches eleven
local OPENS = 24       -- ticks for the window to open
local AGAIN = 160      -- ticks between two offers of ours
local TRIES, REST = 4, 2400   -- offers that came to nothing, then ten minutes without

-- The healer's: "mp <how many>" to the others.
function M.tell(obs, have, tell_all)
  if obs.in_combat or obs.dead or obs.ghost or obs.power_type ~= 0 or have >= ENOUGH then return end
  local at = memory.potion_told
  if type(at) == "number" and obs.tick >= at and obs.tick - at < SAY then return end
  memory.potion_told = obs.tick
  tell_all(string.format("mp %d", have))
end

-- Heard by the others.
function M.heard(name, count, now)
  count = tonumber(count)
  if count then memory.potion_ask = { name = string.lower(name), have = count, time = now or 0 } end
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
  if #list == 0 or obs.in_combat or obs.dead or obs.ghost or not wb.trade_ask or not wb.trade_put or (wb.trade and wb.trade()) then return false end
  if type(a) ~= "table" or type(a.time) ~= "number" or type(a.have) ~= "number" or a.have >= ENOUGH or now - a.time > FRESH or now < a.time then return false end
  if g and (obs.tick - g.at < AGAIN or g.tries >= TRIES and obs.tick - g.at < REST) then return false end
  for _, m in ipairs(obs.party or {}) do
    if string.lower(m.name or "") == a.name and m.in_view and not m.dead and m.online ~= false and (m.distance or 99) <= BESIDE then
      local give, n = {}, 0
      for _, p in ipairs(list) do
        if a.have + n < ENOUGH and #give < 6 and p.level <= (m.level or 0) then give[#give + 1], n = p.guid, n + p.count end
      end
      if n == 0 then return false end
      memory.potion_gift = { at = obs.tick, tries = g and g.tries < TRIES and g.tries + 1 or 1, open = true, guid = m.guid, name = a.name, give = give, count = n }
      if obs.moving then wb.stop() end
      wb.trade_ask(m.guid)
      say(obs, string.format("%d mana potions to %s, who has %d", n, a.name, a.have))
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
    if type(a) == "table" then a.have = (a.have or 0) + (g.count or 0) end   -- until she says it herself
  end
  wb.log(string.format("DG mana potions to %s: %s", tostring(g.name), whole and "given" or "the trade came to nothing"))
end

return M
