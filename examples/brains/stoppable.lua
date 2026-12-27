-- Casts that an interrupt does not stop, so that Counterspell, Kick and the like are kept for one
-- that it does. (Counted from 120 recordings of the dungeon parties, 23 to 27 Dec 2026: of 2,257
-- interrupts that landed on a cast 356 were thrown at such ones, Throw Dynamite 110 times. The
-- spell data tell them apart by the prevention type: 102 spells were stopped at once and never went
-- through, every one of type 1; of the others that went through, all but four are of type 0 or 2.)
-- wb.spell does not give that type yet (`prevention`, read here once it does). Until then, and for
-- the four, which creatures immune to it cast: learned from our own. One landed, by the server's
-- word, and the same cast ran on: no interrupt at that spell again. Once is enough: of the
-- 1,901 landed on casts of type 1 only those creatures' went on. One that missed says nothing (Arcanist
-- Doan, dg4a-smlib-pk1: both Counterspells missed); one it was immune to does (Pandemonius's Void
-- Blast and Dark Shell, 12 Counterspells), unless it wears an immunity just then. Kept over a restart, by the cast's spell id.
-- A stun stops any of them; this is not for stuns.
local M = {}

local function known()
  if type(memory.unstoppable) ~= "table" then
    local set, k = {}, wb.kept and wb.kept()
    for id, name in pairs(type(k) == "table" and type(k.unstoppable) == "table" and k.unstoppable or {}) do
      if tonumber(id) then set[tonumber(id)] = type(name) == "string" and name or "?" end
    end
    memory.unstoppable = set
  end
  return memory.unstoppable
end

-- Whether an interrupt stops that spell, as far as we know.
function M.can(spell)
  if type(spell) ~= "number" or spell <= 0 then return false end
  if known()[spell] then return false end
  local f = wb.spell(spell)
  return not (type(f) == "table" and type(f.prevention) == "number" and f.prevention ~= 1)
end

-- An interrupt of ours, spell id `by`, has just been pressed at `unit`.
function M.pressed(obs, unit, by)
  memory.stopping = { guid = unit.guid, spell = unit.casting_spell, left = unit.cast_remaining, by = by, at = obs.tick }
end

-- Each tick: what became of it.
function M.watch(obs)
  local s = memory.stopping
  if s == nil then return end
  if type(s) ~= "table" or type(s.at) ~= "number" or type(s.left) ~= "number" or type(s.spell) ~= "number" or obs.tick < s.at then memory.stopping = nil return end
  if obs.tick - s.at < 2 then return end   -- the stop, where it comes, comes with the launch: 95 of 100 in the same packet
  memory.stopping = nil
  local landed, immune = false, false
  for _, p in ipairs(obs.presses or {}) do
    if p.spell == s.by then
      landed, immune = p.stage == "launched" and not p.miss, p.stage == "launched" and p.miss == "immune"
      break
    end
  end
  if immune then
    for _, a in ipairs(wb.auras(s.guid) or {}) do
      local f = wb.spell(a.spell)
      for i = 1, 3 do if type(f) == "table" and type(f.auras) == "table" and (f.auras[i] == 39 or f.auras[i] == 40) then return end end
    end
  end
  if not landed and not immune then return end
  for _, u in ipairs(obs.units) do
    -- The same cast, further on; one begun anew would have more left.
    if u.guid == s.guid and not u.dead and u.casting_spell == s.spell and (u.cast_remaining or 0) > 0 and u.cast_remaining < s.left then
      local f = wb.spell(s.spell)
      local name = type(f) == "table" and f.name or tostring(s.spell)
      known()[s.spell] = name
      wb.log(string.format("%s of %s ran on after our interrupt: kept for others from now on", name, u.name or tostring(u.entry)))
      if wb.keep and wb.kept then
        local k = wb.kept()
        if type(k) ~= "table" then k = {} end
        if type(k.unstoppable) ~= "table" then k.unstoppable = {} end
        k.unstoppable[tostring(s.spell)] = name
        wb.keep(k)   -- it replaces the whole table: read first, then written
      end
      return
    end
  end
end

return M
