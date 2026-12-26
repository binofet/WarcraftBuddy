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

-- Who is not fit to go in, wherever we stand: party.lua's own list knows only
-- those on the dungeon's map or its door's.
function M.unfit(obs, party, me, mine)
  local list = {}
  if type(mine) == "string" and mine ~= "-" then list[1] = me .. ":" .. mine end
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
    say(obs, string.format("SHORT %s %s: %s (a: no ammunition, b: a worn piece broken): not asking to be placed yet, ten minutes at most", me, tostring(key), table.concat(unfit, " ")))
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

return M
