-- world/rally.lua, the plan when defenders are under the attackers (Thrall, 24 Dec).
-- Two scenes: five level 30s on one 38 (fight), two 30s on three 38s (run); and the
-- cases that were decided before the weighing come out as they did.
local inc = {}
local fights = {}
inc.combat = { fight = function(obs, enemy) fights[#fights + 1] = { who = wb.name, enemy = enemy.guid } end }
inc.travel = { to = function(obs, place, within) moves = (moves or 0) + 1 return "going" end }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- Each character: its own memory, kept table and name; one rally module each (as in separate processes).
local kept, shared, chars, queue, said = {}, {}, {}, {}, {}
local big_reads = 0
local none = function() end
local function make(name, race, level, x, y, defends)
  local c = { name = name, memory = {}, race = race, level = level, x = x, y = y }
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = name .. ": " .. t end }, { __index = function() return none end })
  memory = c.memory
  c.rally = assert(loadfile(BRAINS .. "/world/rally.lua"))()
  c.rally.defends = defends
  chars[name] = c
  return c
end
local function enter(c)
  memory = c.memory
  wb = setmetatable({
    name = c.name,
    log = function(t) said[#said + 1] = c.name .. ": " .. t end,
    tell = function(peer, text) queue[#queue + 1] = { from = c.name, to = peer, text = text } return true end,
    keep = function(t) kept[c.name] = t return true end,
    kept = function(n) if n then big_reads = big_reads + 1 end local t = kept[n or c.name] or {} local copy = {} for k, v in pairs(t) do copy[k] = v end return copy end,
    keep_shared = function(t) shared[c.name] = t return true end,
    kept_shared = function(n) local t = shared[n or c.name] or {} local copy = {} for k, v in pairs(t) do copy[k] = v end return copy end,
    kept_list = function() local l = {} for n in pairs(kept) do l[#l + 1] = n end return l end,
    is_ours = function() return true end,
    player_name = function(guid) if guid == "g1" then return "Dunfay" end end,
  }, { __index = function() return none end })
end
local tick = 0
local function obs(c, extra)
  local o = { tick = tick, guid = c.name, race = c.race, level = c.level, map = 0, x = c.x, y = c.y, z = 0,
              health = 1000, max_health = 1000, dead = false, ghost = false, in_combat = false, units = {}, party = {} }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
local function step(c, extra) enter(c) return c.rally.step(obs(c, extra)) end
local function deliver()
  while #queue > 0 do
    local m = table.remove(queue, 1)
    local c = chars[m.to]
    if c then enter(c) c.rally.heard(m.from, m.text) end
  end
end

local function scene(levels, foe_levels, where, old_call)
  kept, shared, chars, queue, said = {}, {}, {}, {}, {}
  local caller = make("caller", 2, levels[1], 0, 0, false)
  caller.rally.refuge = function() return { x = -300, y = 0, name = "the inn" } end
  for i = 2, #levels do make("d" .. i, 2, levels[i], where and where[i] or 20 * i, 0, true) end
  tick = -3000
  for _, c in pairs(chars) do step(c) end
  for t = -12, -1 do tick = t for _, c in pairs(chars) do step(c) end end
  deliver()
  local foes = {}
  for i, l in ipairs(foe_levels) do
    foes[i] = { guid = "f" .. i, is_player = true, hostile = true, targeting_me = true, dead = false, level = l, x = i, y = 0, distance = i }
  end
  tick = 1
  step(caller, { units = foes, in_combat = true, health = 400 })
  for _, c in pairs(chars) do if c ~= caller then step(c) end end
  deliver()
  if old_call then caller.memory.rally.call.high = nil end       -- A call begun before the weighing was loaded.
  for t = 2, 10 do tick = t step(caller, { units = foes, in_combat = true, health = 400 }) end
  local call = caller.memory.rally.call
  local line
  for _, l in ipairs(said) do if string.find(l, "caller: rally: call ", 1, true) then line = l end end
  print("      " .. tostring(line))
  return call.plan, #call.chosen, call
end

-- Scene one (Joel's): five 30s on one 38. Each alone is eight levels under; together they have him.
local plan, coming = scene({ 30, 30, 30, 30, 30 }, { 38 })
expect(plan == "fight" and coming == 4, "five level 30s on one 38: fight, all four who offered come", tostring(plan) .. " " .. tostring(coming))
-- Scene two: two 30s against three 38s: run.
plan, coming = scene({ 30, 30 }, { 38, 38, 38 })
expect(plan == "run", "two level 30s against three 38s: run", tostring(plan) .. " " .. tostring(coming))
-- Between them: three 30s on one 38 do not outweigh him (36 against 47.5); four do, barely (48).
plan = scene({ 30, 30, 30 }, { 38 })
expect(plan == "run", "three 30s on one 38: run", tostring(plan))
plan = scene({ 30, 30, 30, 30 }, { 38 })
expect(plan == "fight", "four 30s on one 38: fight", tostring(plan))
-- A 41 is beyond 30s altogether: more than nine under, nobody offers.
plan, coming = scene({ 30, 30, 30, 30, 30 }, { 41 })
expect(plan == "run" and coming == 0, "five 30s on one 41: nobody offers, run", tostring(plan) .. " " .. tostring(coming))

-- As before the weighing, where every defender is a match alone:
plan, coming = scene({ 40, 40, 40 }, { 41 })                    -- need = attackers + 1 = 2
expect(plan == "fight" and coming == 2, "two 40s for a 40 against one 41: fight with two, as before", tostring(plan) .. " " .. tostring(coming))
plan, coming = scene({ 35, 40, 40 }, { 41, 41 })                -- the caller six under: its level counted whole, as before
expect(plan == "fight" and coming == 2, "a 35 with two 40s against two 41s: fight, as before", tostring(plan) .. " " .. tostring(coming))
plan = scene({ 30, 32 }, { 32, 32, 33 })
expect(plan == "run", "one 32 for a 30 against three of 32 and 33: run, as before", tostring(plan))
-- Matches come first: with two 40s at hand the 33 further off is not taken in their place.
local _, _, call = scene({ 40, 33, 40, 40 }, { 41 }, { 0, 30, 60, 90 })
expect(call.plan == "fight" and #call.chosen == 2 and call.chosen[1] ~= "d2" and call.chosen[2] ~= "d2",
       "a defender under the attacker is not taken where matches suffice", table.concat(call.chosen, ","))
-- A call kept from before the weighing has no `high`: no error, decided by the rule as it was.
local ok, old_plan = pcall(scene, { 40, 40, 40 }, { 41 }, nil, true)
expect(ok and old_plan == "fight", "a call from before the weighing (no high): no error, the old rule", tostring(old_plan))
if bad > 0 then error(bad .. " wrong") end
