-- A warrior's Pummel is not thrown again at a cast that ran on through one, and a change of stance on the
-- way to it teaches nothing (warrior.lua with stoppable.lua).
local inc
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local Z = { 0, 0, 0 }
local function fact(name, effects, range, cost) return { name = name, effects = effects, auras = Z, points = Z, targets = { 6, 0, 0 }, triggers = Z, cost = cost or 0, cost_percent = 0,
  power_type = 1, cooldown = 0, cast_time = 0, range = range or 0, range_friend = 0, range_min = 0, duration = 0 } end
local FACTS = { [6552] = fact("Pummel", { 68, 0, 0 }, 5, 100), [2458] = fact("Berserker Stance", { 6, 0, 0 }), [2457] = fact("Battle Stance", { 6, 0, 0 }),
                [12678] = fact("Stance Mastery", { 6, 0, 0 }), [40062] = fact("Throw Dynamite", { 2, 0, 0 }, 30), [9672] = fact("Frostbolt", { 2, 0, 0 }, 30) }
local FOE = "f1300010cf000092"
-- One foe that begins `spell`, three seconds, over and over; `stops`: a Pummel ends it. Pummels in five casts, what was said, stance changes.
local function play(spell, stops, stance, miss)
  inc, memory = { bars = false }, {}
  local n, changes, said, presses, dead, kept, ready_at, tick = 0, 0, {}, {}, false, {}, 0, 0
  local BOOK = {}
  for id, f in pairs(FACTS) do if id ~= 40062 and id ~= 9672 then BOOK[#BOOK + 1] = { id = id, name = f.name, level = 1, passive = id == 12678 } end end
  wb = setmetatable({ name = "Ragdan", log = function(s) said[#said + 1] = s end, kept = function() return kept end, keep = function(t) kept = t return true end,
    spell_count = function() return #BOOK end, spellbook = function() return BOOK end, spell = function(i) return FACTS[i] end, mounted = function() return false end,
    items = function() return {} end, sight = function() return true end, combo_points = function() return 0 end,
    cooldown = function(i) return i == 6552 and tick < ready_at and 1 or 0 end,
    auras = function(g) return g == "me" and { { spell = stance, remaining = -1, mine = true } } or {} end,
    cast = function(i)
      if i == 6552 then n, ready_at = n + 1, tick + 30 if stops and not miss then dead = true end
      elseif i == 2458 then changes, stance = changes + 1, 2458 end
      table.insert(presses, 1, { id = tick, spell = i, stage = "launched", miss = i == 6552 and miss or nil })
      return true
    end }, { __index = function() return none end })
  local class = include("class")
  for i = 0, 199 do
    tick = 1000 + i
    local at = i % 40
    if at == 0 then dead = false end
    local casting = at < 12 and not dead
    local foe = { guid = FOE, entry = 4303, name = "Foe", kind = "creature", hostile = true, attackable = true, is_player = false, dead = false, health = 900, max_health = 1000, x = 2, y = 0, z = 0, distance = 2,
                  bearing = 0, level = 36, unit_flags = 0x80000, casting_spell = casting and spell or 0, cast_remaining = casting and 3 - at / 4 or 0, power = 0, max_power = 0, power_type = 1, target = "me", in_combat = true }
    local o = { guid = "me", class = 1, tick = tick, time = tick / 4, level = 36, health = 1000, max_health = 1000, power = 200, max_power = 1000, power_type = 1, base_mana = 0, x = 0, y = 0, z = 0, facing = 0,
                in_combat = true, moving = false, move_remaining = 0, units = { foe }, party = {}, items = {}, auras = { { spell = stance, remaining = -1 } }, presses = presses }
    class.fight(o, foe)
  end
  return n, table.concat(said, " | "), changes
end
local n, said, changes = play(40062, false, 2458)
expect(n == 1 and said:find("Throw Dynamite", 1, true), "ran on through ours: once, and said", n .. " " .. said)
n, said = play(9672, true, 2458)
expect(n == 5 and said == "", "stopped: every time again", n .. " " .. said)
n, said = play(9672, false, 2458, "dodge")
expect(n == 5 and said == "", "ours was dodged: nothing learned", n .. " " .. said)
n, said, changes = play(9672, true, 2457)
expect(n == 5 and changes == 1 and said == "", "from Battle Stance: the change teaches nothing", n .. " " .. changes .. " " .. said)
if bad > 0 then error(bad .. " wrong") end
