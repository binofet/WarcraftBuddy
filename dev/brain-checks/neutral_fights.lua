-- A fight with a creature that is neutral until struck is a fight: won or lost, it counts
-- (world/life.lua, witness).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, fought, dreaded = {}, {}, {}
memory = {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, spell = function() return nil end }, { __index = function() return function() end end })
local life, quest = include("life"), include("quest")
quest.fought = function(_, won, n) fought[#fought + 1] = (won and "won " or "lost ") .. n end
quest.dreaded = function(_, entry) dreaded[#dreaded + 1] = entry end
local tick = 100
local function wolf(more)
  local u = { guid = "w", entry = 299, name = "Young Wolf", level = 2, hostile = false, targeting_me = true, dead = false, is_player = false, unit_flags = 0x80000,
              distance = 3, x = 3, y = 0, z = 0, health = 40, max_health = 40 }
  for k, v in pairs(more or {}) do u[k] = v end
  return u
end
local function fight(unit, dies)
  memory, said, fought, dreaded = { quest = {}, life = {} }, {}, {}, {}
  local function step(more)
    tick = tick + 1
    local o = { tick = tick, map = 0, x = 0, y = 0, z = 0, level = 3, health = 60, max_health = 60, power = 50, max_power = 50, in_combat = true, dead = false, ghost = false,
                units = { unit }, presses = {}, quests = {}, objects = {}, items = {}, party = {}, auras = {} }
    for k, v in pairs(more or {}) do o[k] = v end
    life.witness(o)
  end
  step() step()
  step(dies and { dead = true, in_combat = false, units = {} } or { in_combat = false, units = {} })
  return table.concat(fought, ",")
end
local function killed() for _, l in ipairs(said) do if l:find("killed", 1, true) then return l end end end
expect(fight(wolf()) == "won 1", "a neutral wolf in the fight with us: won", table.concat(fought, ","))
expect(fight(wolf(), true) == "lost 1" and killed(), "and lost, with a line that says who", table.concat(fought, ","))
expect(fight(wolf({ hostile = true, unit_flags = 0 })) == "won 1", "a hostile one, as before")
expect(fight(wolf({ unit_flags = 0 })) == "", "one that looks at us and fights nobody: no fight", table.concat(fought, ","))
expect(fight(wolf({ targeting_me = false })) == "", "one that fights another: not ours")
expect(fight(wolf({ is_player = true }), true) == "" and not killed(), "a player who is no enemy: never")
fight(wolf({ level = 9 }), true)
expect(dreaded[1] == 299, "a neutral one far over us that killed us: dreaded", dreaded[1])
if bad > 0 then error(bad .. " wrong") end
