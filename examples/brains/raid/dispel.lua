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
local function cure(guid, cures, only)
  for _, a in ipairs(wb.auras(guid) or {}) do
    if a.harmful and (not only or only[a.spell]) then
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

M.cures = CURES
return M
