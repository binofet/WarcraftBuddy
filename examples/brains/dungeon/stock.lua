-- A caster's five mana potions at a stop of the shopping round, before a run
-- (Thrall, 2026-12-25: five for each healer, then for each caster, with their
-- own money). What is bought, and where, is supply.stock_up's (Malfurion);
-- here is when: the leader stands at a stop, we have traded, drunk and
-- trained, and what we want is within 150 yards of the leader. The healer
-- first: vendors have one to three. We say so in "hi", and the leader holds
-- the stop while we are at it, inside its three minutes.
local field = include("field")
local M = {}

local STILL = 12       -- ticks the leader has stood: at the stop, not on the way to it
local AFTER = 40       -- ... before anyone but the healer begins (the healer's word has come by then)
local LIMIT = 720      -- ticks at one stop; the leader waits no longer
local NEAR = 150       -- yards from the leader; none of a dungeon party goes off alone
local NO_NEARER = 160  -- ticks of walking that brings us no nearer

-- What stays in the purse: the silver a repair may want, less at a low level.
-- (Nusbel, 25, 2026-12-25 18:15:20: two lessons bought, some 2,500c left,
-- 3,000 to be kept, and five potions for 570c not bought. Malfurion.)
function M.keep(level)
  local l = type(level) == "number" and level or 60
  return math.min(3000, 2 * l * l)
end

-- party.lua's go() says nothing about how it went; stock_up asks.
local function walker(go)
  return function(obs, place, within)
    local d = field.gap(obs, place)
    if d <= within then
      if obs.moving then wb.stop() end
      memory.stock_walk = nil
      return "there"
    end
    local key = string.format("%.0f:%.0f", place.x, place.y)
    local w = memory.stock_walk
    if type(w) ~= "table" or w.key ~= key or type(w.best) ~= "number" or type(w.at) ~= "number" or obs.tick < w.at or obs.tick - w.at > 2 * NO_NEARER then
      w = { key = key, best = d, at = obs.tick }
      memory.stock_walk = w
    end
    if d < w.best - 1 then w.best, w.at = d, obs.tick end
    if obs.tick - w.at > NO_NEARER then return nil end
    go(obs, place, "to stock up")
    return "going"
  end
end

-- True while it has the tick. `orders`: the leader's last word ("st").
function M.step(obs, role, orders, inside_map, go)
  if obs.power_type ~= 0 or obs.map == inside_map or obs.in_combat or obs.dead or obs.ghost or type(orders) ~= "table" then return false end
  local now = memory.now or 0
  if orders.phase ~= "shop" or orders.map ~= obs.map or type(orders.x) ~= "number" or type(orders.y) ~= "number" or
     type(orders.time) ~= "number" or now - orders.time > 5 then memory.stock_at = nil return false end
  local a = memory.stock_at
  if type(a) ~= "table" or type(a.x) ~= "number" or type(a.y) ~= "number" or type(a.tick) ~= "number" or obs.tick < a.tick or field.gap(a, orders) > 3 then
    a = { x = orders.x, y = orders.y, tick = obs.tick }
    memory.stock_at = a
  end
  if obs.tick - a.tick < (role == "healer" and STILL or AFTER) then return false end
  if role ~= "healer" then
    for _, h in pairs(memory.heard or {}) do
      if type(h) == "table" and h.role == "healer" and h.stocking and type(h.time) == "number" and now - h.time < 8 then return false end
    end
  end
  local has, supply = pcall(include, "supply")
  if not has or type(supply) ~= "table" or not supply.stock_up then return false end
  -- mana: the most one healer drank in a run (party.lua, camp.potions)
  local ok, busy = pcall(supply.stock_up, obs, { mana = 9, keep = M.keep(obs.level), share = 0.25, near = NEAR, limit = LIMIT, at = { x = a.x, y = a.y } }, walker(go))
  if not ok then
    if memory.stock_err ~= tostring(busy) then
      memory.stock_err = tostring(busy)
      wb.log("stock up: failed: " .. memory.stock_err)
    end
    return false
  end
  if busy then memory.stocking = obs.tick return true end
  return false
end

-- For "hi": at it in the last five seconds.
function M.at_it(obs)
  local t = memory.stocking
  return type(t) == "number" and obs.tick >= t and obs.tick - t < 20
end

return M
