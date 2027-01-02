-- A boss whose breaths change from week to week (`breaths` in raid/data.lua): which potion is drunk against him.
-- Frost Burn (Spell.dbc 23187) strikes for 1,750 to 2,250 and burns as much mana, which wounds as much again. At Chromaggus
-- it killed nine of forty at 61 seconds, five of eight healers among them, all worn by Ignite Flesh (2 Jan 2027 02:17:46).
-- The potion keeps 1,950 to 3,250 of it off for two minutes (17544). Once seen it is this week's, until he is dead.
local M = {}
local BURN = 23187
local FROST = { 13456, "Frost Protection" }

function M.note(obs)
  if memory.frost_breath then return end
  for _, a in ipairs(wb.auras(obs.guid) or {}) do
    if a.spell == BURN then memory.frost_breath = true wb.log("BREATH Frost Burn is one of his: the frost potion from now on") return end
  end
end
-- The owner's word, for who came new or was started anew: "breath frost", "breath fire".
function M.input(text)
  local what = string.match(text, "^breath (%a+)$")
  if what ~= "frost" and what ~= "fire" then return false end
  memory.frost_breath = what == "frost" or nil
  wb.log("BREATH " .. what .. ": told")
  return true
end
-- Item and mark of the potion against boss `s`, or nil where it is the fire one.
function M.potion(s)
  if s and s.breaths and memory.frost_breath then return FROST[1], FROST[2] end
end
-- Whom an order to pull means while his gate is shut and no target has a name yet: by the tank's place. No such word reached
-- anybody at Chromaggus; twenty-four drank a second before the first blow, in the fight, and had no second potion (02:16:43).
function M.meant(stops, anchor)
  if not anchor then return nil end
  for _, s in ipairs(stops) do
    if s.hot and s.stand and s.lever and (s.stand.x - anchor.x) ^ 2 + (s.stand.y - anchor.y) ^ 2 < 3 ^ 2 then return s end
  end
end

return M
