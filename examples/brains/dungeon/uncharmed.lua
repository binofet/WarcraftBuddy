-- Kinds a Seduction does nothing to, learned from our own warlock's demon, as wakeful.lua
-- learns those that a Polymorph does nothing to; another list, for the two are not the same.
-- (dg5a-bf-charm1, the Blood Furnace, 27 Dec 2026, 01:30: the first two ordered went on
-- Nascent Fel Orcs. The cast finished and nothing came on them; a sheep holds on those.)
-- A pet's miss is told to nobody but by its cast: it ran to its end, no Seduction is on that
-- one, it was not struck in that moment (a blow would have ended it), and she began again or
-- it was given up. The leader looks, each tick.
local M = {}
local SURE = 2   -- as in wakeful.lua: once may be a miss like any other
local camp = include("camp")

local function kinds()
  if type(memory.uncharmed_kinds) ~= "table" then
    local set = {}
    local k = wb.kept and wb.kept()
    for entry, name in pairs(type(k) == "table" and type(k.uncharmed) == "table" and k.uncharmed or {}) do
      if tonumber(entry) then set[tonumber(entry)] = type(name) == "string" and name or "?" end
    end
    memory.uncharmed_kinds = set
  end
  return memory.uncharmed_kinds
end

function M.known(entry) return entry ~= nil and kinds()[entry] ~= nil end

local function missed(obs, c, say)
  memory.uncharmed_missed = type(memory.uncharmed_missed) == "table" and memory.uncharmed_missed or {}
  local n = (tonumber(memory.uncharmed_missed[c.entry]) or 0) + 1
  memory.uncharmed_missed[c.entry] = n
  say(obs, string.format("Seduction did nothing to %s, %d times now", c.name, n))
  if n < SURE or M.known(c.entry) then return end
  kinds()[c.entry] = c.name
  say(obs, string.format("%s: its kind is not charmed from now on", c.name))
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  if type(k) ~= "table" then k = {} end
  if type(k.uncharmed) ~= "table" then k.uncharmed = {} end
  k.uncharmed[tostring(c.entry)] = c.name
  wb.keep(k)   -- it replaces the whole table: read first, then written
end

function M.watch(obs, say)
  local c = memory.charm_cast
  if type(c) ~= "table" or type(c.time) ~= "number" or type(c.left) ~= "number" or not c.entry then c = nil end
  if not c and type(memory.charmed) ~= "string" then return end
  local on, her
  for _, u in ipairs(obs.units) do
    if c and u.guid == c.guid then on = u end
    if not u.hostile and not u.is_player and (u.casting_spell or 0) > 0 and u.target then
      local f = wb.spell(u.casting_spell)
      if f and f.name == "Seduction" then her = u end
    end
  end
  if c then
    if not on or on.dead then c = nil
    elseif camp.aura(c.guid, "Seduction") then
      if type(memory.uncharmed_missed) == "table" then memory.uncharmed_missed[c.entry] = nil end
      c, her = nil, nil
    elseif c.done then
      if her or memory.charmed ~= c.guid then missed(obs, c, say) c = nil end
    elseif not her then
      -- Gone before its end: stopped. Struck in that moment: held or not, nobody can say.
      if c.left > obs.time - c.time or (on.health or 0) < c.health then c = nil else c.done = true end
    end
  end
  if her then
    for _, u in ipairs(obs.units) do
      if u.guid == her.target and u.hostile and not u.is_player and u.entry then
        c = { guid = u.guid, entry = u.entry, name = u.name or tostring(u.entry), health = u.health or 0, left = her.cast_remaining or 0, time = obs.time }
      end
    end
  end
  memory.charm_cast = c
end

return M
