-- Out of a cone. One that sprays before him for some seconds turns to whom he
-- sprays at and stays so: all who stand that way are struck again and again.
-- (Quagmirran's Acid Spray 38153, the Slave Pens, dg5h, 2026-12-26 07:06:19 to
-- 07:07:33: 126 strikes for 25,949 on the five and their pets, who stood in one
-- lot 13 to 14 yards before him; all five dead.)
-- Known by the spell's own data: its target, or that of what it triggers, is
-- the enemies in a cone. The width is the server's own table's (cones.lua), and
-- only without a row there that of the kind of target (Spell.cpp,
-- SelectImplicitConeTargets). While he casts, his target is the one he sprays
-- at (Creature::FocusTarget), and he is turned to that one again and again
-- (Unit::SelectVictim). So that one stands still, or the cone comes along to
-- where the others went; all others, the tank too, go out of it by the shortest
-- way. (dg5a, 2026-12-26 11:40:07 to 11:40:41: taken for 24 degrees wide and
-- for one who does not turn, 82 wide in truth; the four went thirteen degrees
-- aside all together, he sprayed at one of them, and each of ten strikes of
-- both sprays hit all four. All five dead.)
local field = include("field")
local CONES = include("cones")
local M = {}

local WIDE = { [24] = 24, [54] = 54, [104] = 104 }   -- kind of target -> degrees, the whole width
local STEP = 7 / 4                                   -- the game's: 7 yards a second on foot, four looks a second

local function width(id)
  local f = id and wb.spell(id)
  if not f then return nil end
  if CONES[id] then return CONES[id], f.name end
  for i = 1, 3 do
    local w = WIDE[(f.targets or {})[i]]
    if w then return w, f.name end
    local t = (f.triggers or {})[i]
    local g = type(t) == "number" and t > 0 and wb.spell(t)
    if g and CONES[t] then return CONES[t], f.name end
    for k = 1, g and 3 or 0 do
      w = WIDE[(g.targets or {})[k]]
      if w then return w, f.name end
    end
  end
end

local function at(obs, guid)
  if guid == obs.guid then return obs end
  for _, m in ipairs(obs.party or {}) do if m.guid == guid and m.in_view and type(m.x) == "number" then return m end end
  for _, u in ipairs(obs.units or {}) do if u.guid == guid and type(u.x) == "number" then return u end end   -- a pet of ours
end

-- True while we walk out of one.
function M.step(obs, foes, go, say)
  local seen = type(memory.cone) == "table" and memory.cone or nil
  local by, id, wide, name
  for _, u in ipairs(foes) do
    if not u.dead and type(u.x) == "number" then
      local s = rawget(wb, "channeling") and wb.channeling(u.guid) or u.casting_spell
      if type(s) == "number" and s > 0 then
        local w, n = width(s)
        if w then by, id, wide, name = u, s, w, n break end
      end
    end
  end
  if not by then memory.cone = nil return false end
  if not seen or seen.guid ~= by.guid or seen.spell ~= id then
    seen = { guid = by.guid, spell = id }
    memory.cone = seen
  end
  -- The one he sprays at: every step of ours turns him.
  if by.target and by.target == obs.guid then
    if seen.stood ~= true then
      seen.stood = true
      say(obs, string.format("%s's %s at us: standing still, the others go out of it", by.name or tostring(by.entry), name or tostring(id)))
      if obs.moving then wb.stop() end
    end
    return false
  end
  local whom = at(obs, by.target)
  local way = whom and math.atan2(whom.y - by.y, whom.x - by.x) or by.facing
  if type(way) ~= "number" or wide >= 180 then return false end   -- so wide: no "aside" near by
  local half = math.rad(wide / 2)
  -- How far a place is outside the edge on that side (1: left of his line);
  -- below nothing: inside.
  local function outside(p, side)
    local off = side * (math.atan2(p.y - by.y, p.x - by.x) - way)
    off = (off + math.pi) % (2 * math.pi) - math.pi
    local d = math.sqrt((p.x - by.x) ^ 2 + (p.y - by.y) ^ 2)
    if off < half then return d * math.sin(math.max(off, half - math.pi / 2) - half) end
    return off - half < math.pi / 2 and d * math.sin(off - half) or d
  end
  local left, right = outside(obs, 1), outside(obs, -1)
  if left >= STEP or right >= STEP then
    if seen.going then seen.going, seen.to = nil, nil if obs.moving then wb.stop() end end
    return false
  end
  if seen.to and math.max(outside(seen.to, 1), outside(seen.to, -1)) < STEP then seen.to = nil end   -- he has turned since
  if not seen.to then
    if type(seen.none) == "number" and math.abs(seen.none - way) < half then return false end
    local others = field.others and field.others(obs, foes) or {}
    local near = left >= right and 1 or -1
    for _, side in ipairs({ near, -near }) do
      local out = way + side * (half + math.pi / 2)       -- straight over the edge
      local far = 2 * STEP - (side == 1 and left or right)
      local p = { x = obs.x + math.cos(out) * far, y = obs.y + math.sin(out) * far, z = obs.z }
      local road, no = wb.path(p.x, p.y, p.z)
      if road == nil and no and string.find(no, "planning", 1, true) then return false end   -- asked again next look
      -- On ground we can walk to straight, as a place by the anchor is chosen.
      if type(road) == "table" and not road.partial and (road.length or 0) <= 2 * field.gap(obs, p) + 5 and
         (not field.aside or field.aside(obs, others, obs, p)) then seen.to = p break end
    end
    if not seen.to then seen.none = way return false end
    if not seen.going then
      say(obs, string.format("out of %s's %s: %.0f yards aside", by.name or tostring(by.entry), name or tostring(id), field.gap(obs, seen.to)))
    end
  end
  seen.going = true
  go(obs, seen.to, "out of a cone")
  return true
end

return M
