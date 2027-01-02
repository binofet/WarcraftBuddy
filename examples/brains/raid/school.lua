-- One who shrugs off all magic but one school, and that one changes: each who has a spell of it casts that.
--
--   school.of(row, auras)                 the school his auras name (`weak` in his row of raid/data.lua), or nil
--   school.run(obs, him, row, act)        true when it pressed one
--
-- act: known(name), ready(name), press(obs, name, guid), say(text)
-- Chromaggus' Elemental Shield takes 75% off every school and puts 1,100% on one (Spell.dbc, 22277 to 22281). In four
-- tries the same Frostbolts struck him for 245 to 340 at most times and for 3,000 to 4,200 in his frost ones, and
-- nobody looked which it was (30 and 31 Dec, 2% to 20% of him left).
local ruins = include("raid/ruins")
local M = {}
local GLOBAL = 6      -- ticks of the global cooldown (Spell.dbc, 1,500 ms)

function M.of(row, auras)
  for _, a in ipairs(auras or {}) do if row.weak[a.spell] then return row.weak[a.spell] end end
end

function M.run(obs, him, row, act)
  local school = M.of(row, wb.auras(him.guid))
  local s = ruins.schools
  local mine = school and s.of[school][obs.class or 0]
  if memory.weak_said ~= school then
    memory.weak_said = school
    local have
    for _, name in ipairs(mine or {}) do have = have or act.known(name) and name end
    if s.of.casts[obs.class or 0] then act.say(string.format("WEAK to %s: I cast %s", school or "nothing I can read", have or "what I have")) end
  end
  -- A channel runs to its end, while it is still of his school: five Arcane Missiles of some 685 each, and a barrier, the wand
  -- or the next press cut them off after one or two (2 Jan 2027, 03:18:25 to 03:18:42).
  local now = rawget(wb, "channeling") and wb.channeling() or 0
  local f = now ~= 0 and wb.spell(now)
  if f then
    if f.name == "Evocation" then return true end
    for _, name in ipairs(mine or {}) do if f.name == name then return true end end
  end
  if school ~= "nature" and include("raid/pour").chain(obs, act) then return true end
  if not mine and school and (obs.class == 8 or obs.class == 9) then
    -- Not his school: what is left of our mana is for the times that are, once more is gone than left. Five warlocks
    -- had put 25 to 32 Shadow Bolts into him at some 210 each, and wanded from half way on.
    if (obs.power or 0) >= (obs.max_power or 0) / 2 or not act.known("Shoot") then return false end
    if act.ready("Evocation") and not obs.moving and act.press(obs, "Evocation") then return true end
    if not obs.casting_spell and obs.tick % 8 == 0 then act.press(obs, "Shoot", him.guid) end
    return true
  end
  if not mine or obs.moving or not him.distance or him.distance > 30 then return false end
  if type(memory.school_at) ~= "table" then memory.school_at = {} end
  for _, name in ipairs(mine) do
    local id = act.known(name)
    local at = memory.school_at[name]
    if id and s.fits(id, school) and not (at and obs.tick >= at and obs.tick - at < (s.every[name] or 0)) then
      -- camp.press rests a spell for two seconds, some of these take less.
      local last = memory.camp_at and memory.camp_at[id]
      if last and obs.tick - last >= GLOBAL then memory.camp_at[id] = nil end
      if not obs.casting_spell and rawget(wb, "face_unit") then wb.face_unit(him.guid) end
      if act.press(obs, name, him.guid) then memory.school_at[name] = obs.tick return true end
    end
  end
  return false
end

-- One curse from each warlock: the first of them lays the one by which all magic but holy and nature strikes a boss for a
-- tenth more (Spell.dbc, 11722), and leaves Agony to the others (classes/warlock.lua). All five had laid Agony, and five
-- mages, five warlocks and the hunters' shots went without (2 Jan 2027, 03:17 to 03:19). True when it pressed it.
local ELEMENTS = "Curse of the Elements"
function M.curse(obs, him, act)
  local id = act.known(ELEMENTS)
  if obs.class ~= 9 or not id then return false end
  for _, u in ipairs(include("raid/allies").list(obs, 60)) do
    if u.class == 9 and not u.dead and not u.ghost and (u.health or 0) > 1 and u.guid < obs.guid then return false end
  end
  memory.keeps_curse = obs.tick
  for _, a in ipairs(wb.auras(him.guid) or {}) do
    local f = wb.spell(a.spell)
    if f and f.name == ELEMENTS then return false end
  end
  if obs.moving or obs.casting_spell or not him.distance or him.distance > 30 then return false end
  return act.press(obs, ELEMENTS, him.guid) and true or false
end

return M
