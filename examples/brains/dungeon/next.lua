-- After a clean full clear the party goes on to the next instance it has not
-- cleared; before this it went back into the same one until a lead named
-- another. (dg4h asked for a third Blackfathom after two clean ones,
-- 2026-12-25 22:56.) What a party has cleared is kept in its leader's file;
-- what it cleared before there was such a list stands with it in
-- instances.lua (`cleared`).
local M = {}

local HORDE = { [2] = true, [5] = true, [6] = true, [8] = true, [10] = true }

-- A run kept as out on a supply trip, and a restart since (memory.run is empty
-- then): its copy stands, and is not to be reset at the door. (Jaldan's five,
-- the Deadmines, 2026-12-25: out to mend with four bosses down, a restart in
-- town at 22:44, "the instance reset before the run" at 23:07:54, then the
-- old run taken up in the new copy: twenty minutes to stop 6 for nothing.)
function M.on_trip(party, here)
  local k = wb.kept and wb.kept()
  local d = type(k) == "table" and k.dungeon
  return memory.woke == "outside" and type(d) == "table" and d.out == true and d.instance == party.instance and d.map == here.map and
         type(d.stop) == "number" and d.stop >= 1 and d.stop <= #here.stops
end

-- A boss counted as down: one we fought in this run (`fought`: by guid, which names its
-- creature), or a body that lay there. Kept in run.slain.
function M.slain(run, fought, entry)
  if type(run) ~= "table" or type(entry) ~= "number" then return end
  for guid in pairs(type(fought) == "table" and fought or {}) do
    if type(guid) == "string" and tonumber(string.sub(guid, 5, 10), 16) == entry then
      if type(run.slain) ~= "table" then run.slain = {} end
      run.slain[entry] = true
      return
    end
  end
end

-- Begun in a copy we did not reset ourselves, but every boss that must be there fell to us
-- in this run: so all were alive in it, and it was whole. (Ragefire Chasm, Guxdan's five,
-- 2026-12-26 23:36:43 to 00:19:20: four of four, nobody dead, and "does not count".)
function M.whole(run, inst)
  if type(run) ~= "table" or type(inst) ~= "table" or type(run.slain) ~= "table" then return false end
  local any = false
  for _, stop in ipairs(inst.stops or {}) do
    if stop.boss and not stop.rare then
      if run.slain[stop.boss] ~= true then return false end
      any = true
    end
  end
  return any
end

-- Every boss down that must be there (a rare one may not be), nobody dead,
-- begun in a new copy or a whole one. A placement in the middle of a run is not seen here.
function M.clean(run, inst)
  if type(run) ~= "table" or type(inst) ~= "table" or run.used == true and not M.whole(run, inst) then return false end
  if (run.deaths or 0) > 0 or (run.wipes or 0) > 0 then return false end
  local down, any = type(run.down) == "table" and run.down or {}, false
  for _, stop in ipairs(inst.stops or {}) do
    if stop.boss and not stop.rare then
      if not down[stop.boss] then return false end
      any = true
    end
  end
  return any
end

local function kept_list()
  local k = wb.kept and wb.kept()
  return type(k) == "table" and type(k.cleared) == "table" and k.cleared or {}, type(k) == "table" and k or {}
end

-- Whom a row leaves out that a full clear has (`without`, by side): "all but
-- Ironaya" is no full clear (Thrall, 2026-12-25). Nil when it has them all.
function M.without(obs, inst)
  local w = type(inst) == "table" and inst.without
  return type(w) == "table" and w[HORDE[obs.race] and "horde" or "alliance"] or nil
end

-- `but`: whom the row left out. Written beside it: the party goes on, and once
-- the row has them such a clear counts no more and the party comes back.
function M.record(key, but)
  local list, k = kept_list()
  if list[key] == true or list[key] ~= nil and list[key] == but or not wb.keep then return end
  list[key] = but or true
  k.cleared = list
  wb.keep(k)
end

-- Cleared: itself, and the second visit in the same copy where it has one.
local function cleared(instances, party, key)
  local list = kept_list()
  local function has(name)
    local row = instances[name]
    local but = list[name] or type(party.but) == "table" and party.but[name]
    if but == true then return true end
    -- All but some: enough while the row still leaves out those same ones.
    local w = type(row) == "table" and row.without
    if but and type(w) == "table" and (w.alliance == but or w.horde == but) then return true end
    for _, c in ipairs(party.cleared or {}) do if c == name then return true end end
    return false
  end
  if not has(key) then return false end
  for name, row in pairs(instances) do
    if type(row) == "table" and row.keep_copy and row.after == key and not has(name) then return false end
  end
  return true
end
M.cleared = cleared

-- The level from which one is entered: the middle level of the creatures we fought
-- there on film (creature_levels.lua), and never below the row's own first number,
-- for no recording shows a party that was. Never filmed: the row's number alone.
-- (Guxdan's five, all 32, the Scarlet Armory, 2026-12-27 14:02: a wipe against
-- creatures of 35 and 36. The row let them in from 32.)
local seen
function M.from(key, inst)
  local first = inst.levels[1]
  if not seen then seen = include("creature_levels") end
  local row = seen[key]
  return type(row) == "table" and type(row.middle) == "number" and row.middle > first and row.middle or first
end

-- The next one: suits the lowest and the highest of us, not cleared. One whose
-- door stands on the other side's land (`land`) comes after all others: it is
-- open to us, by a long way on foot. Of several the one that begins at the
-- highest level.
function M.pick(obs, instances, party)
  local low, high = obs.level, obs.level
  for _, m in ipairs(obs.party or {}) do
    if type(m.level) == "number" and m.level > 0 then low, high = math.min(low, m.level), math.max(high, m.level) end
  end
  local side = HORDE[obs.race] and "horde" or "alliance"
  local best
  for key, inst in pairs(instances) do
    local lv = type(inst) == "table" and inst.levels
    if type(lv) == "table" and inst.outside and not inst.outside.untried and not inst.raid and low >= M.from(key, inst) and high <= lv[2] and
       not cleared(instances, party, key) then
      local far = inst.land ~= nil and inst.land ~= side
      local b = best and instances[best]
      local b_far = b and b.land ~= nil and b.land ~= side
      if not b or b_far and not far or far == b_far and (M.from(key, inst) > M.from(best, b) or M.from(key, inst) == M.from(best, b) and key < best) then best = key end
    end
  end
  return best
end

-- In the meantime, for a party whose healer carries no mana potion to a place
-- where that has lost the last fight (`mana_potions` in its row): another on the
-- same side of the sea that we are all high enough for, begun at the highest
-- level, cleared or not. Nil: there is none, or the healer has some, or has not
-- said lately (share.lua: how many, every twenty seconds while under five).
local LATELY = 40   -- share.lua's FRESH: seconds such a word is good for
function M.instead(obs, instances, key)
  local here = instances[key]
  local a = memory.potion_ask
  if type(here) ~= "table" or not here.mana_potions or type(a) ~= "table" or a.have ~= 0 or type(a.time) ~= "number" or
     (memory.now or 0) - a.time > LATELY or (memory.now or 0) < a.time then return nil end
  return M.other(obs, instances, key), a.name
end

-- Another than `key`, on the same side of the sea and with no such want, that all
-- of us are high enough for: the one begun at the highest level, cleared or not.
function M.other(obs, instances, key)
  local here = instances[key]
  local low = obs.level
  for _, m in ipairs(obs.party or {}) do if type(m.level) == "number" and m.level > 0 then low = math.min(low, m.level) end end
  local side, best = HORDE[obs.race] and "horde" or "alliance", nil
  for other, inst in pairs(instances) do
    local lv = type(inst) == "table" and inst.levels
    if other ~= key and type(lv) == "table" and inst.outside and not inst.outside.untried and not inst.raid and not inst.mana_potions and low >= M.from(other, inst) and
       inst.outside.map == here.outside.map and (inst.land == nil or inst.land == side) then
      local b, from = best and M.from(best, instances[best]), M.from(other, inst)
      if not b or from > b or from == b and other < best then best = other end
    end
  end
  return best
end

return M
