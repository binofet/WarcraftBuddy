-- Out of a cone. One that sprays before him for some seconds turns to whom he
-- sprays at and stays so: all who stand that way are struck again and again.
-- (Quagmirran's Acid Spray 38153, the Slave Pens, dg5h, 2026-12-26 07:06:19 to
-- 07:07:33: 126 strikes for 25,949 on the five and their pets, who stood in one
-- lot 13 to 14 yards before him; all five dead.)
-- Known by the spell's own data: its target, or that of what it triggers, is
-- the enemies in a cone. The width is the server's by that kind of target
-- (Spell.cpp, SelectImplicitConeTargets), and so is whom he faces: while he
-- casts, his target is the one he sprays at (Creature::FocusTarget).
-- All but the tank step to the nearer side, at fourteen yards three yards.
local field = include("field")
local M = {}

local WIDE = { [24] = 24, [54] = 54, [104] = 104 }   -- kind of target -> degrees, the whole width
local STEP = 7 / 4                                   -- the game's: 7 yards a second on foot, four looks a second

local function width(id)
  local f = id and wb.spell(id)
  if not f then return nil end
  for i = 1, 3 do
    local w = WIDE[(f.targets or {})[i]]
    if w then return w, f.name end
    local t = (f.triggers or {})[i]
    local g = type(t) == "number" and t > 0 and wb.spell(t)
    for k = 1, g and 3 or 0 do
      w = WIDE[(g.targets or {})[k]]
      if w then return w, f.name end
    end
  end
end

local function at(obs, guid)
  if guid == obs.guid then return obs end
  for _, m in ipairs(obs.party or {}) do if m.guid == guid and m.in_view and type(m.x) == "number" then return m end end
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
  -- The way he faces is that of its beginning: he does not follow one who walks.
  if not seen or seen.guid ~= by.guid or seen.spell ~= id or type(seen.way) ~= "number" then
    local whom = at(obs, by.target)
    if not whom and type(by.facing) ~= "number" then return false end
    seen = { guid = by.guid, spell = id, way = whom and math.atan2(whom.y - by.y, whom.x - by.x) or by.facing }
    memory.cone = seen
  end
  local dx, dy = obs.x - by.x, obs.y - by.y
  local cx, cy = math.cos(seen.way), math.sin(seen.way)
  local ahead, aside = dx * cx + dy * cy, dy * cx - dx * cy     -- along his line; left of it
  if ahead <= 0 then return false end
  local edge = ahead * math.tan(math.rad(wide / 2))
  if math.abs(aside) >= edge + STEP then
    if seen.going then seen.going = nil if obs.moving then wb.stop() end end
    return false
  end
  if not seen.to then
    if seen.none then return false end
    local others = field.others and field.others(obs, foes) or {}
    local near = aside >= 0 and 1 or -1
    for _, side in ipairs({ near, -near }) do
      local off = side * (edge + 2 * STEP)
      local p = { x = by.x + cx * ahead - cy * off, y = by.y + cy * ahead + cx * off, z = obs.z }
      local way, no = wb.path(p.x, p.y, p.z)
      if way == nil and no and string.find(no, "planning", 1, true) then return false end   -- asked again next look
      -- On ground we can walk to straight, as a place by the anchor is chosen.
      if type(way) == "table" and not way.partial and (way.length or 0) <= 2 * field.gap(obs, p) + 5 and
         (not field.aside or field.aside(obs, others, obs, p)) then seen.to = p break end
    end
    if not seen.to then seen.none = true return false end
    say(obs, string.format("out of %s's %s: %.0f yards aside", by.name or tostring(by.entry), name or tostring(id), field.gap(obs, seen.to)))
  end
  seen.going = true
  go(obs, seen.to, "out of a cone")
  return true
end

return M
