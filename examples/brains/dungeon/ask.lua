-- "PLACE US" at a dungeon's door only when all five are fit to go in.
-- (Husdan's five, 2026-12-26 01:43 to 01:50: the ask came in the middle of
-- the shop round and again at its end, with a hunter still without an arrow;
-- set down at Blackfathom, one second later home by the hearthstone to buy
-- them, and the fifth alone at the door.)
local M = {}

local MOST = 600      -- seconds one of us may be short before we ask all the same
local ROUND = 1800    -- and a shop round may hold the ask
local SETTLE = 180    -- after being set down at the door: no hearthstone for the shops

local function state(obs, key)
  local st = memory.ask_hold
  if type(st) ~= "table" or st.key ~= key or type(st.since) ~= "number" or obs.time < st.since then
    st = { key = key, since = obs.time }
    memory.ask_hold = st
  end
  return st
end

-- Does one of us raise the dead? A priest, a shaman or a paladin that does not say "v". One is enough: what another
-- of these classes lacks is then no reason to turn round, unless it is our healer. (Caldan's five of residents, 29 Dec 2026, 01:14:43 to
-- 01:56:00: landed in Auberdine for Maraudon with a priest of 49 who raises, called home and given up for a paladin
-- without Redemption, which no trainer had for it.) `lacks`: what we ourselves say.
local RAISES = { [2] = true, [5] = true, [7] = true }
function M.raiser(obs, lacks)
  if RAISES[obs.class] and type(lacks) == "string" and not string.find(lacks, "v", 1, true) then return true end
  for _, m in ipairs(obs.party or {}) do
    local h, unit = m.name and type(memory.heard) == "table" and memory.heard[string.lower(m.name)], m.unit and (obs.units or {})[m.unit]
    if type(h) == "table" and type(h.start) == "string" and not string.find(h.start, "v", 1, true) and type(h.time) == "number" and obs.time - h.time < 15 and
       type(unit) == "table" and RAISES[unit.class] then return true end
  end
  return false
end

-- Who is not fit to go in, wherever we stand: party.lua's own list knows only
-- those on the dungeon's map or its door's.
-- `lacks`: what we ourselves lack to begin; its "v", no spell to raise the
-- dead, counts too. "s": sick from a spirit healer's raising (`sick(guid)`).
function M.unfit(obs, party, me, mine, lacks, sick)
  local list = {}
  if type(mine) == "string" and mine ~= "-" then list[1] = me .. ":" .. mine end
  local raised = M.raiser(obs, lacks)
  if not raised and type(lacks) == "string" and string.find(lacks, "v", 1, true) then list[#list + 1] = me .. ":v" end
  if sick and sick(obs.guid) then list[#list + 1] = me .. ":s" end
  for _, m in ipairs(obs.party or {}) do
    local h = m.name and type(memory.heard) == "table" and memory.heard[string.lower(m.name)]
    if type(h) == "table" and (not raised or h.role == "healer") and type(h.start) == "string" and string.find(h.start, "v", 1, true) and type(h.time) == "number" and obs.time - h.time < 15 then
      list[#list + 1] = string.lower(m.name) .. ":v"
    end
    if m.name and m.guid and not m.dead and sick and sick(m.guid) then list[#list + 1] = string.lower(m.name) .. ":s" end
  end
  for _, name in ipairs(party) do
    local h = name ~= me and type(memory.heard) == "table" and memory.heard[name]
    if type(h) == "table" and type(h.unfit) == "string" and type(h.time) == "number" and obs.time - h.time < 15 then list[#list + 1] = name .. ":" .. h.unfit end
  end
  return list
end

-- True: not to be asked for now; a second true: the shops are to be asked anew. `unfit`: { "bertok:a", ... }. A lack left
-- after a round in this town: once more, by the hearthstone, in our own.
function M.hold(obs, key, unfit, me, say)
  if type(memory.shop) == "table" then
    local st = state(obs, key)
    if type(st.round) ~= "number" or obs.time < st.round then st.round = obs.time end
    return obs.time - st.round < ROUND
  end
  if #unfit == 0 then memory.ask_hold = nil return false end
  local st = state(obs, key)
  if type(st.short) ~= "number" or obs.time < st.short then st.short = obs.time end
  if obs.time - st.short >= MOST then return false end
  st.at = obs.time   -- a wait, for the standstill alarm
  if not st.said then
    st.said = true
    say(obs, string.format("SHORT %s %s: %s (a: no ammunition, b: a worn piece broken, v: no spell to raise the dead, s: sick from the spirit healer): not asking to be placed yet, ten minutes at most", me, tostring(key), table.concat(unfit, " ")))
  end
  if memory.shop == false and not st.home then
    st.home = true
    local ok, map, x, y = pcall(wb.home)
    local there = ok and type(x) == "number" and type(y) == "number" and map == obs.map and (x - obs.x) ^ 2 + (y - obs.y) ^ 2 < 300 * 300
    if ok and type(map) == "number" and not there then
      memory.shop_home = { map = obs.map, x = obs.x, y = obs.y }
      say(obs, "not to be had in this town: once more by the hearthstone, in our own")
      return true, true
    end
  end
  return true
end

-- Up at the spirit healer after a wipe, with a door nobody can walk to: a
-- town is what we need, not the door. (dg4a, Gnomeregan, 2026-12-26 02:08:
-- set down at the door with the sickness on four of them, troggs about; the
-- tank at 261 of 626, the healer dry. Thrall: "it is a town, not a door".)
function M.town(obs, unfit)
  local sick = false
  for _, u in ipairs(unfit) do if string.find(u, ":s", 1, true) then sick = true end end
  local smith = sick and wb.services and (wb.services(4096, 0, 1) or {})[1]
  return sick and not (type(smith) == "table" and type(smith.x) == "number" and (smith.x - obs.x) ^ 2 + (smith.y - obs.y) ^ 2 < 300 * 300)
end

function M.waiting(obs)
  local st = memory.ask_hold
  return type(st) == "table" and type(st.at) == "number" and obs.time >= st.at and obs.time - st.at < 2
end

-- The next round is to be made at home: from where that was settled.
function M.home(obs)
  local h = memory.shop_home
  if type(h) ~= "table" or type(h.x) ~= "number" or type(h.y) ~= "number" then return false end
  if h.map == obs.map and (h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2 < 300 * 300 then return true end
  memory.shop_home = nil
  return false
end

-- The stone is no way there (stone_shop.lua): not at home after all.
function M.not_home() memory.shop_home = nil end

-- Set down at the dungeon's door in the last three minutes.
function M.settling(obs, here)
  local t = memory.set_down
  local out = type(here) == "table" and here.outside
  if type(t) ~= "number" or obs.time < t or obs.time - t >= SETTLE or type(out) ~= "table" or out.map ~= obs.map then return false end
  for _, p in ipairs({ out.door or false, out.meet or false }) do
    if p and type(p.x) == "number" and (p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2 < 200 * 200 then return true end
  end
  return false
end

-- A walk to the dungeon's door that the planner knows no whole way for: tried
-- first, and only when it has got no nearer for a minute of walking is a
-- placement asked for; tried again ten minutes on. (dga, 2026-12-26 02:10:
-- 1,569 yards from the Armory, "not placed in a minute: walking", and all
-- five walked it to the door. Thrall: a walk first.) Called while we want to
-- go on; the time of fights and rests does not count. True: it has stopped.
function M.stopped(obs, fa, gap)
  if type(fa.stuck) == "number" then
    if obs.tick >= fa.stuck and obs.tick - fa.stuck < 2400 then return true end
    fa.stuck, fa.best, fa.said = nil, nil, nil
  end
  if type(fa.best) ~= "number" or gap < fa.best - 5 then fa.best, fa.still = gap, 0 end
  local since = type(fa.seen) == "number" and obs.tick - fa.seen or 0
  fa.seen = obs.tick
  if since > 0 then fa.still = (fa.still or 0) + math.min(since, 8) end
  if fa.still < 240 then return false end
  fa.stuck, fa.still = obs.tick, 0
  return true
end

return M
