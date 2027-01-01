-- A boss who is worst at the end (`draught` in raid/data.lua): what we press once in minutes is kept until then, and
-- one hunter wears the aspect against what he does (`aspect`). First try at Princess Huhuran, 1 Jan 2027: every Rapid
-- Fire, Icy Veins and Adrenaline Rush was gone in the first eighteen seconds, and she was left with 19%.
--
--   late.look(obs, stop, part)   each look: the boss's row (or nil) and what he has left of his health
--   late.kept(id)                is this spell held back now
--   late.wrap()                  wb.cooldown says "not ready" of what is held back: the class files ask it before every press
local M = {}
local KEPT = { ["Rapid Fire"] = true, ["Bestial Wrath"] = true, ["Readiness"] = true, ["Icy Veins"] = true, ["Arcane Power"] = true,
  ["Combustion"] = true, ["Cold Snap"] = true, ["Summon Water Elemental"] = true, ["Adrenaline Rush"] = true, ["Blade Flurry"] = true,
  ["Killing Spree"] = true, ["Death Wish"] = true, ["Recklessness"] = true, ["Elemental Mastery"] = true, ["Bloodlust"] = true,
  ["Heroism"] = true, ["Feral Spirit"] = true, ["Power Infusion"] = true, ["Berserking"] = true, ["Blood Fury"] = true }
local holding = false

function M.look(obs, stop, part)
  local d = stop and stop.draught
  holding = d ~= nil and part > d.at
  if d and part <= d.at and part > 0 and memory.last_third ~= stop.boss then
    memory.last_third = stop.boss
    -- Her last third took 45 seconds at our pace of the two before (7,500 a second).
    memory.burn_until = obs.tick + 45 * 4
    wb.log(string.format("LAST THIRD at %.0f%%: all we have", part * 100))
  elseif holding then memory.last_third = nil end
end

function M.kept(id)
  if not holding then return false end
  local s = wb.spell(id)
  return s ~= nil and KEPT[s.name or ""] == true
end

function M.wrap()
  local real = wb.cooldown
  if not real then return end
  wb.cooldown = function(id) if holding and M.kept(id) then return 600 end return real(id) end
end

-- Who of the hunters wears it: the first by name of those alive. They do not add up.
function M.wearer(people)
  local best
  for _, m in ipairs(people) do 
    local name = m.class == 3 and not m.dead and m.name and string.lower(m.name)      -- the roster writes a capital letter
    if name and (not best or name < best) then best = name end
  end
  return best
end
return M
