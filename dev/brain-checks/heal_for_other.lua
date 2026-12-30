-- A heal refused for sight that was for another than the tank: up to that one, not to the tank beside us.
-- (Tuldan's five, Zul'Farrak, 30 Dec 2026, 14:16:58 to 14:17:16; dungeon/heal_for.lua.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local LEAD, OTHER, FOE = "000000000000015B", "000000000000015D", "F130000600000031"
local place, to, said, target
local none = function() end
wb = setmetatable({
  name = "Degmir",
  log = function(t) said[#said + 1] = t end,
  keep = function() return true end, kept = function() return nil end,
  spellbook = function() return { { id = 2054, name = "Heal", level = 16 }, { id = 2053, name = "Lesser Heal", level = 10 } } end,
  spell_count = function() return 2 end,
  spell = function(id) return { name = id == 2054 and "Heal" or "Lesser Heal", cost = 50, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 2500,
                                range = 40, range_min = 0, range_friend = 40, effects = { 10, 0, 0 }, points = { 300, 0, 0 }, auras = { 0, 0, 0 }, targets = { 21, 0, 0 } } end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, uses = function() return {} end,
  combo_points = function() return 0 end, cooldown = function() return 0 end,
  approach = function(guid) to = place[string.upper(guid)] return true end,
  move_to = function(x, y) to = { x = x, y = y } return true end, stop = function() to = nil end,
  cast = function(_, guid) target = guid return true end, press = function(_, guid) target = guid return true end,
}, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
memory.woke, memory.inside = "used", true
local base = 5000

-- We at 0 0, the tank at 3 0, the other at 0 -14. `hurt`: who needs the heal. It is refused as long as `blind(x, y)`.
local function run(hurt, blind)
  base = base + 2000
  place = { [LEAD] = { x = 3, y = 0 }, [OTHER] = { x = 0, y = -14 } }
  to, said, target = nil, {}, nil
  memory.sight_until, memory.sight_at, memory.heal_for, memory.blind = nil, nil, nil, nil
  local x, y, id, press, healed = 0, 0, 0, nil, nil
  for tick = 1, 60 do
    local t = base + tick
    if to then
      local d = math.sqrt((to.x - x) ^ 2 + (to.y - y) ^ 2)
      if d <= 1.75 then x, y, to = to.x, to.y, nil else x, y = x + (to.x - x) / d * 1.75, y + (to.y - y) / d * 1.75 end
    end
    local function gap(g) return math.sqrt((place[g].x - x) ^ 2 + (place[g].y - y) ^ 2) end
    local function hp(g) return g == hurt and 300 or 900 end
    local function unit(g, name, class) return { guid = g, name = name, class = class, is_player = true, hostile = false, dead = false, x = place[g].x, y = place[g].y, z = 0,
                                                 distance = gap(g), health = hp(g), max_health = 900 } end
    local function mate(g, name, i) return { name = name, guid = g, unit = i, in_view = true, online = true, distance = gap(g), x = place[g].x, y = place[g].y, z = 0,
                                             health = hp(g), max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false } end
    local o = { tick = t, time = t / 4, guid = "000000000000015C", map = 209, x = x, y = y, z = 0, facing = 0, health = 800, max_health = 800,
                power = 1500, max_power = 1600, power_type = 0, base_mana = 400, level = 25, class = 5, money = 10000, free_slots = 20, items = {}, errands = {},
                presses = {}, auras = {}, objects = {}, in_combat = true, moving = to ~= nil, move_remaining = 0, dead = false, ghost = false }
    if press then o.presses[1] = { id = id, spell = press.spell, stage = "failed", reason = 47, age = (t - press.at) / 4 } end
    o.units = { { guid = FOE, entry = 7267, name = "Velratha", hostile = true, dead = false, is_player = false, health = 1400, max_health = 1400,
                  x = 0, y = -20, z = 0, distance = math.sqrt(x * x + (y + 20) ^ 2), unit_flags = 0x80000, target = hurt },
                unit(LEAD, "Degdan", 1), unit(OTHER, "Degzan", 8) }
    o.party = { mate(LEAD, "Degdan", 2), mate(OTHER, "Degzan", 3) }
    memory.now = o.time
    on_message("Degdan", string.format("st fight 209 3.0 0.0 0.0 %s 3.0 0.0 0.0 none 0 0", FOE))
    target = nil
    decide(o)
    if target then
      if blind(x, y) then id = id + 1 press = { at = t, spell = memory.pressed_spell }
      elseif string.upper(target) == hurt then healed = tick break end
    end
  end
  return healed, x, y, table.concat(said, " | ")
end

local when, x, y, words = run(OTHER, function(_, y) return y > -4 end)
expect(when and when <= 24, "a heal for one fourteen yards out, refused: up to that one, and it lands within six seconds", tostring(when) .. " at " .. x .. " " .. y .. ": " .. words)
expect(string.find(words, "out of sight of Degzan", 1, true) ~= nil and not string.find(words, "sight of the tank", 1, true), "and said so, of that one and not of the tank", words)
when, x, y, words = run(LEAD, function(x) return x < 2 end)
expect(when and when <= 24 and y == 0, "a heal for the tank, refused three yards off: to the tank's place, as before", tostring(when) .. " at " .. x .. " " .. y .. ": " .. words)
expect(string.find(words, "out of sight of the tank", 1, true) ~= nil, "and said so", words)
when, x, y, words = run(OTHER, function() return true end)
expect(when == nil and math.abs(y) <= 14.5, "never in sight: no farther than that one's own place", x .. " " .. y .. ": " .. words)
if bad > 0 then error("failed: " .. bad) end
