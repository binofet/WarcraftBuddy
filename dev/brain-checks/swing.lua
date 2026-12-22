-- The server stops a swing (a Gouge, a stun) while we still name the target:
-- swing again, every two seconds at most, but not at a target a blow would
-- free, and not from stealth.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local NAMES = { [1] = "Gouge", [2] = "Stealth", [1757] = "Sinister Strike" }
local function run(how)
  inc, memory = {}, {}
  local swings = 0
  local none = function() return true end
  wb = setmetatable({
    spell_count = function() return 1 end,
    spellbook = function() return { { id = 1757, name = "Sinister Strike", level = 6 } } end,
    spell = function(i) return NAMES[i] and { name = NAMES[i], cost = 45, cost_percent = 0, power_type = 3, cooldown = 0, cast_time = 0, range = 5, range_min = 0,
                                              effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end,
    auras = function(g)
      if g == "foe" and how.gouged then return { { spell = 1, harmful = true } } end
      if g == "me" and how.stealthed then return { { spell = 2, harmful = false } } end
      return {}
    end,
    attack = function() swings = swings + 1 return true end }, { __index = function() return none end })
  local class = include("class")
  for t = 1, 40 do   -- ten seconds
    local e = { guid = "foe", hostile = true, dead = false, health = 90, max_health = 90, x = 2, y = 0, z = 0, distance = 2, bearing = 0, targeting_me = true }
    class.fight({ guid = "me", class = 4, tick = t, time = t / 4, level = 8, health = 160, max_health = 160, power = 10, max_power = 100, power_type = 3, base_mana = 0,
                  x = 0, y = 0, z = 0, in_combat = true, attack_target = "foe", attacking = how.attacking or false, units = { e }, items = {}, auras = {}, presses = {} }, e)
  end
  return swings
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local n = run({})
expect(n >= 4 and n <= 5, "swing stopped by the server: swings again, every two seconds", n)
expect(run({ attacking = true }) == 0, "still swinging: nothing sent")
expect(run({ gouged = true }) == 0, "not at a Gouged target")
expect(run({ stealthed = true }) == 0, "not from stealth")
if bad > 0 then error("failed: " .. bad) end
