-- Kinds our sheep does nothing to. (The Slave Pens, dg5h, 2026-12-26 04:41:34
-- to 04:42:01: six Bogstroks on us, each Polymorph answered "immune", the
-- leader naming one after another "to sleep"; the mage cast it nine times and
-- struck nobody for it, tank and healer dead.) So:
--   learned: the mage's own spell answered "immune" twice on one kind (once
--     may be a shield it wore); kept by its kind (entry), over a restart too;
--   told: to the leader, who names no such one again.
local M = {}
local SURE = 2

local function kinds()
  if type(memory.wakeful_kinds) ~= "table" then
    local set = {}
    local k = wb.kept and wb.kept()
    if type(k) == "table" and type(k.wakeful) == "table" then
      for entry, name in pairs(k.wakeful) do
        if tonumber(entry) then set[tonumber(entry)] = type(name) == "string" and name or "?" end
      end
    end
    memory.wakeful_kinds = set
  end
  return memory.wakeful_kinds
end

local function learn(entry, name)
  kinds()[entry] = name
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  if type(k) ~= "table" then k = {} end
  if type(k.wakeful) ~= "table" then k.wakeful = {} end
  k.wakeful[tostring(entry)] = name
  wb.keep(k)   -- it replaces the whole table: read first, then written
end

function M.known(entry) return entry ~= nil and kinds()[entry] ~= nil end

-- The mage's, before the spell is pressed on `unit` again: what became of the
-- presses before. True when the kind is known not to sleep.
function M.watch(obs, spell, unit, leader, say)
  local w = memory.wakeful
  if type(w) ~= "table" or type(w.seen) ~= "number" or type(w.n) ~= "table" then w = { seen = 0, n = {} } memory.wakeful = w end
  local top = w.seen
  for _, p in ipairs(obs.presses or {}) do
    if p.spell == spell and type(p.id) == "number" and p.id > w.seen and (p.stage == "launched" or p.stage == "failed") then
      if p.miss == "immune" and w.entry then
        w.n[w.entry] = (tonumber(w.n[w.entry]) or 0) + 1
        if w.n[w.entry] >= SURE and not M.known(w.entry) then
          learn(w.entry, w.name)
          say(obs, string.format("%s is immune to our sleep, twice: its kind is not put to sleep from now on", w.name))
          if leader then wb.tell(leader, string.format("wakeful %d %s", w.entry, w.name)) end
        end
      end
      if p.id > top then top = p.id end
    end
  end
  w.seen = top
  return M.known(unit.entry)
end

-- The spell went out at this one.
function M.pressed(unit)
  local w = memory.wakeful
  if type(w) == "table" and unit.entry then w.entry, w.name = unit.entry, unit.name or tostring(unit.entry) end
end

-- A mage's word of one: true when the message was that.
function M.heard(text)
  local entry, name = string.match(text or "", "^wakeful (%d+) (.+)$")
  if not entry then return false end
  if not M.known(tonumber(entry)) then learn(tonumber(entry), name) end
  return true
end

return M
