-- Creatures that sit quiet beside a fight, enemies of nobody till they are
-- struck: no blow of ours at everything around may reach them, and we do not
-- choose our ground beside them. (The Slave Pens, Ourdan's five, 2026-12-26
-- 10:30:42, by the recording: on the ground at -113 -751, back from the pull,
-- two resting Wastewalker Workers sat two and eight yards off. The mage's
-- Frost Nova struck both, with seven Bogstroks on the five; all five dead by
-- 10:32:06. The same seven had been beaten three times that morning on ground
-- fifteen yards farther on.)
local camp = include("camp")
local neutral = include("neutral")
local M = {}

-- About us, or before us.
local ABOUT = { "Frost Nova", "Arcane Explosion", "Cone of Cold", "Blast Wave", "Dragon's Breath", "Thunder Clap", "Whirlwind", "Bladestorm", "Consecration",
                "Holy Nova", "Hellfire", "Shadowflame", "Swipe", "Swipe (Bear)", "Swipe (Cat)", "Thunderstorm", "Fire Nova", "Fan of Knives", "Demoralizing Shout",
                "Demoralizing Roar", "Explosive Trap", "Shockwave" }
-- About one we fight.
local THERE = { "Blizzard", "Flamestrike", "Rain of Fire", "Volley", "Hurricane", "Multi-Shot", "Seed of Corruption" }

-- Alive, neutral and in no fight. Not what a player leads (0x8), nor the
-- toads and rats of level one.
function M.is(u)
  if u.is_player or u.dead or u.hostile or not u.x or (u.level or 1) <= 1 or (u.health or 0) <= 1 or not neutral[u.faction or 0] then return false end
  local f = u.unit_flags
  return type(f) == "number" and math.floor(f / 0x80000) % 2 == 0 and math.floor(f / 0x8) % 2 == 0
end

function M.list(obs)
  local out = {}
  for _, u in ipairs(obs.units or {}) do if M.is(u) then out[#out + 1] = u end end
  return out
end

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- Every tick of a fight, for everyone: what would reach one of them is not to
-- be had just now (memory.shy, as party.lua's calm() does). How far each
-- reaches is the spell's own, and the creature's girth.
function M.calm(obs, foes)
  local by = M.list(obs)
  if #by == 0 then return end
  if type(memory.shy) ~= "table" then memory.shy = {} end
  local function bar(names, near)
    for _, name in ipairs(names) do
      local id = camp.known(name)
      local f = id and wb.spell(id)
      local radius = type(f) == "table" and type(f.radius) == "number" and f.radius or 0
      if radius > 0 and near(radius) then memory.shy[id] = { at = obs.tick, wait = 8 } end
    end
  end
  bar(ABOUT, function(r) for _, u in ipairs(by) do if gap(obs, u) <= r + (u.reach or 0) then return true end end end)
  bar(THERE, function(r)
    for _, u in ipairs(by) do
      for _, foe in ipairs(foes or {}) do if foe.x and gap(foe, u) <= r + (u.reach or 0) then return true end end
    end
  end)
end

-- Yards of room `at` leaves to the nearest of them: Frost Nova's ten, the
-- widest of those above that a party of ours has, and ten more, as far as the
-- tank ends from the ground at the median of 7,724 fights (field.lua, plan).
local ROOM = 10 + 10
function M.room(obs, at)
  local least = 99
  for _, u in ipairs(obs.units or {}) do
    if M.is(u) and math.abs((u.z or at.z or 0) - (at.z or u.z or 0)) < 10 then least = math.min(least, gap(u, at) - ROOM) end
  end
  return least
end

return M
