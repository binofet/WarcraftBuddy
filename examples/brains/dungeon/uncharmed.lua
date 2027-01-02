-- Kinds a Seduction does nothing to, learned from our own warlock's demon, as wakeful.lua
-- learns those that a Polymorph does nothing to; another list, for the two are not the same.
-- (dg5a-bf-charm1, the Blood Furnace, 27 Dec 2026, 01:30: the first two ordered went on
-- Nascent Fel Orcs. The cast finished and nothing came on them; a sheep holds on those.)
-- A pet's miss is told to nobody but by its cast: it went off (wb.casts), no Seduction is on that
-- one, it was not struck in that moment (a blow would have ended it), and she began again or
-- it was given up. The leader looks, each tick. A warlock's Banish is looked at in the same way
-- and kept in the same list: no kind is taken by both (humanoids; demons and elementals).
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
  -- It was held before in this fight: its kind can be, and that one no more now. (A Vault Warder, 1 January 2027, 14:31 to 14:33, from the
  -- warlock's presses: three Banishes in a row held, then three in a row came to nothing.) Given up at once, and nothing learned of its kind.
  if memory.charm_held == c.guid then
    memory.sleepless = type(memory.sleepless) == "table" and memory.sleepless or {}
    memory.sleepless[c.guid] = true
    say(obs, string.format("%s no more holds %s, which it held before: fought now", tostring(c.what), c.name))
    return
  end
  memory.uncharmed_missed = type(memory.uncharmed_missed) == "table" and memory.uncharmed_missed or {}
  local n = (tonumber(memory.uncharmed_missed[c.entry]) or 0) + 1
  memory.uncharmed_missed[c.entry] = n
  say(obs, string.format("%s did nothing to %s, %d times now", tostring(c.what), c.name, n))
  if n < SURE or M.known(c.entry) then return end
  kinds()[c.entry] = c.name
  say(obs, string.format("%s: its kind is not held so from now on", c.name))
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  if type(k) ~= "table" then k = {} end
  if type(k.uncharmed) ~= "table" then k.uncharmed = {} end
  k.uncharmed[tostring(c.entry)] = c.name
  wb.keep(k)   -- it replaces the whole table: read first, then written
end

-- Whether the cast we saw begin went off: one that failed at its very end did not.
local function went(obs, c)
  for _, k in ipairs(wb.casts and wb.casts(c.her, obs.time - c.began) or {}) do
    if k.went and k.spell == c.spell then return true end
  end
  return false
end

function M.watch(obs, say)
  local c = memory.charm_cast
  if type(c) ~= "table" or type(c.began) ~= "number" or type(c.health) ~= "number" or not c.her or not c.entry then c = nil end
  if not c and type(memory.charmed) ~= "string" then return end
  local on, her, at, what
  for _, u in ipairs(obs.units) do
    if c and u.guid == c.guid then on = u end
    if not u.hostile and (u.casting_spell or 0) > 0 then
      local f = wb.spell(u.casting_spell)
      -- The demon casts at her target; a warlock need not: his goes at the one named, and
      -- stays with that one though another be named before it is done.
      if f and f.name == "Seduction" and not u.is_player and u.target then her, at, what = u, u.target, f.name
      elseif f and f.name == "Banish" and u.is_player then
        her, at, what = u, c and not c.done and c.her == u.guid and c.guid or memory.charmed, f.name
      end
    end
  end
  if c then
    if not on or on.dead then c = nil
    elseif camp.aura(c.guid, "Seduction") or camp.aura(c.guid, "Banish") then
      if type(memory.uncharmed_missed) == "table" then memory.uncharmed_missed[c.entry] = nil end
      memory.charm_held = c.guid
      c, her = nil, nil
    elseif c.done then
      if her or memory.charmed ~= c.guid then missed(obs, c, say) c = nil end
    elseif not her then
      -- The client shows a cast no longer than its own clock says; the server's word that it went
      -- off may come a tick later, so it is waited for while this one is still ours to charm.
      -- Struck meanwhile: held or not, nobody can say.
      if (on.health or 0) < c.health then c = nil
      elseif went(obs, c) then c.done = true
      elseif memory.charmed ~= c.guid then c = nil end
    end
  end
  if her then
    for _, u in ipairs(obs.units) do
      if u.guid == at and u.hostile and not u.is_player and u.entry then
        c = { guid = u.guid, entry = u.entry, name = u.name or tostring(u.entry), health = u.health or 0, her = her.guid, what = what, spell = her.casting_spell, began = c and c.guid == u.guid and c.began or obs.time }
      end
    end
  end
  memory.charm_cast = c
end

return M
