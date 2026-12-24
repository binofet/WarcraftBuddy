-- Taking curses, magic, disease and poison off the raid. Which spell takes
-- off what, by class; the kinds are the client's dispel types.
local camp = include("dungeon/camp")
local allies = include("raid/allies")
local M = {}

local MAGIC, CURSE, DISEASE, POISON = 1, 2, 3, 4
local CURES = {
  [2] = { { "Cleanse", { [MAGIC] = true, [DISEASE] = true, [POISON] = true } } },
  [5] = { { "Dispel Magic", { [MAGIC] = true } }, { "Abolish Disease", { [DISEASE] = true } } },
  [8] = { { "Remove Curse", { [CURSE] = true } } },
  [11] = { { "Remove Curse", { [CURSE] = true } }, { "Abolish Poison", { [POISON] = true } } },
}

-- What is on this one that `cures` takes off: the spell to press, or nil.
M.keep = {}      -- never taken off, by spell (raid/data.lua)
local function cure(guid, cures, only)
  for _, a in ipairs(wb.auras(guid) or {}) do
    if a.harmful and not M.keep[a.spell] and (not only or only[a.spell]) then
      local f = wb.spell(a.spell)
      for _, c in ipairs(cures) do
        if f and c[2][f.dispel] and camp.known(c[1]) then return c[1] end
      end
    end
  end
end

-- `rank`: this one's place among those who can; each starts looking at a
-- different member, so eight do not take off the same curse. `first`: guids
-- looked at before anyone (the tanks). True when it pressed.
function M.run(obs, rank, first, only)   -- `only`: these spells and no other
  local cures = CURES[obs.class]
  if not cures then return false end
  local list = {}
  for _, u in ipairs(allies.list(obs, 30)) do
    if not u.dead then
      if first and first[u.guid] then table.insert(list, 1, u.guid) else list[#list + 1] = u.guid end
    end
  end
  list[#list + 1] = obs.guid
  local n = #list
  for i = 0, n - 1 do
    local guid = list[(i + (rank or 0) * 5) % n + 1]
    local spell = cure(guid, cures, only)
    if spell and camp.press(obs, spell, guid) then return true end
  end
  return false
end

-- Those within `reach` of a boss first, the nearest of them foremost: what he
-- does about him falls on them. Shazzrah's curse doubled half of his bursts
-- (28 of 56, 13:59) while it was taken off whoever stood by the mage.
function M.beside(obs, boss, rank, reach)
  local cures = CURES[obs.class]
  if not cures or obs.casting_spell then return false end
  local list = {}
  local function look(u)
    if u.dead or u.ghost or not u.x then return end
    local d = math.sqrt((u.x - boss.x) ^ 2 + (u.y - boss.y) ^ 2)
    local spell = d < reach and cure(u.guid, cures)
    if spell then list[#list + 1] = { guid = u.guid, spell = spell, d = d } end
  end
  for _, u in ipairs(allies.list(obs, 40)) do if u.guid ~= obs.guid then look(u) end end
  look(obs)
  if #list == 0 then return false end
  table.sort(list, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.guid < b.guid end)
  local pick = list[(rank or 0) % math.min(#list, 4) + 1]        -- not all of us at the same one
  return camp.press(obs, pick.spell, pick.guid)
end

M.cures = CURES
return M
