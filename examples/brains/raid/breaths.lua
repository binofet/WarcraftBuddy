-- A boss whose breaths change from week to week (`breaths` in raid/data.lua): which potion is drunk against him.
-- Frost Burn (Spell.dbc 23187) strikes for 1,750 to 2,250 and burns as much mana, which wounds as much again. At Chromaggus
-- it killed nine of forty at 61 seconds, five of eight healers among them, all worn by Ignite Flesh (2 Jan 2027 02:17:46).
-- The potion keeps 1,950 to 3,250 of it off for two minutes (17544). Once seen it is this week's, until he is dead.
local M = {}
local BURN = 23187
local FROST = { 13456, "Frost Protection" }

function M.note(obs)
  for _, a in ipairs(wb.auras(obs.guid) or {}) do
    if a.spell == BURN then
      -- Its mark stays fifteen seconds (Spell.dbc): seen anew, he has just breathed it.
      if not memory.frost_at or obs.tick < memory.frost_at or obs.tick - memory.frost_at > 80 then memory.frost_at = obs.tick end
      if not memory.frost_breath then memory.frost_breath = true wb.log("BREATH Frost Burn is one of his: the frost potion from now on") end
      return
    end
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
-- He breathes every thirty seconds, his two by turns, and either may be the first: Frost Burn at 61 and 121 seconds in one fight,
-- at 30 and 90 in another (2 Jan 2027, 02:16:44 and 02:50:33). The potion works two minutes and is ready again after two: drunk
-- ten seconds before the first blow it left the blow at ninety to nobody's potion, and eight fell. Forty-five before, the
-- first covers thirty and sixty and the second is there at seventy-seven. Three to five of those go by once he is fetched.
local EARLY = 168
function M.early(obs, s)
  local from = memory.staging
  return s and M.potion(s) and from and obs.tick >= from and obs.tick - from < EARLY or false
end
-- His tank loses little to him, some 100 a second, and five healers kept topping that one up through the first minute: a tenth
-- to a quarter of it was wanted, and the first priest was under half his mana before the fire began (2 Jan 2027, 03:33:21 to
-- 03:34:21). He is mended from 0.8 on, as at those where mana is spared (ruins.thrift).
function M.calm(obs, boss)
  for _, u in ipairs(obs.units or {}) do
    if u.in_combat ~= false and not u.dead and u.target and u.target ~= "" and M.potion(boss(u.entry)) then return true end
  end
  return false
end
-- A priest: a shield on who has mana and no potion on, healers first, in the seconds before he breathes frost. It takes 942
-- and more (Spell.dbc 10901); Ignite Flesh eats at it, so not long before.
local SHIELD, SOUL = "Power Word: Shield", "Weakened Soul"
local MANA = { [2] = true, [3] = true, [5] = true, [7] = true, [8] = true, [9] = true, [11] = true }
local function marked(guid)
  for _, a in ipairs(wb.auras(guid) or {}) do
    local f = wb.spell(a.spell)
    if f and (f.name == SHIELD or f.name == SOUL or f.name == FROST[2]) then return true end
  end
  return false
end
function M.shield(obs, foes, act)
  local him
  for _, u in ipairs(foes) do if M.potion(act.boss(u.entry)) then him = u end end
  if not him or not obs.in_combat then memory.breath_from = nil return false end
  local from = memory.breath_from
  if not from or obs.tick < from then from = obs.tick memory.breath_from = from end
  if obs.dead or obs.casting_spell then return false end
  local seen = memory.frost_at and memory.frost_at >= from and memory.frost_at
  local due = seen and seen + 240 or obs.tick <= from + 124 and from + 120 or from + 240
  memory.breath_due = due
  if obs.tick < due - 32 or obs.tick > due + 8 then return false end
  local id = act.known(SHIELD)
  if not id or (wb.cooldown(id) or 0) > 0 then return false end
  local list = {}
  for _, m in ipairs(act.list(obs, 38)) do
    if m.guid == him.target and (m.health or 0) < (m.max_health or 0) * 0.5 then return false end      -- his tank first
    if not m.dead and (m.health or 0) > 1 and MANA[m.class or 0] and not marked(m.guid) then
      list[#list + 1] = { guid = m.guid, first = act.role[string.lower(m.name or "")] == "healer" and 0 or 1 }
    end
  end
  if not marked(obs.guid) then list[#list + 1] = { guid = obs.guid, first = 0 } end
  if #list == 0 then return false end
  table.sort(list, function(a, b) if a.first ~= b.first then return a.first < b.first end return a.guid < b.guid end)
  local turn = 1
  for i, name in ipairs(act.priests) do if name == act.me then turn = i end end
  return act.press(obs, SHIELD, list[(turn - 1) % #list + 1].guid) and true or false
end
-- His frost is due within ten seconds: everybody full for it (pour.lua).
function M.brim(obs)
  local due = memory.breath_due
  if not (memory.breath_from and due and obs.tick >= due - 40 and obs.tick <= due) then return false end
  -- Not while the potion stands between: it took 40,800 off forty of us together, and filling everybody up for that cost
  -- 115,000 of healing, half of it on nobody's wound (2 Jan 2027, 03:34:41 to 03:35:01).
  for _, a in ipairs(wb.auras(obs.guid) or {}) do
    local f = wb.spell(a.spell)
    if f and f.name == FROST[2] then return false end
  end
  return true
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
