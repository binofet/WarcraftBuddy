-- Two pieces that only together are of use, and stops that are one side's alone.
-- (Uldaman: the Shaft of Tsol from Revelosh and the medallion in Baelog's Chest
-- make the staff that opens the way to Ironaya. Baelog and his two fight the
-- Horde and are the Alliance's own people.)
-- A row says `pieces = { { a, b, makes = c } }`, and a stop `side = "horde"`; or
-- `alliance = { ... }`, what is other in that stop for the Alliance.
local M = {}

local HORDE = { [2] = true, [5] = true, [6] = true, [8] = true, [10] = true }

-- The row as our side walks it: the other side's stops are taken out. Asked each
-- tick, done once for a row.
function M.sides(obs, row)
  if type(row) ~= "table" or row.sided or type(row.stops) ~= "table" or type(obs.race) ~= "number" then return end
  row.sided = true
  local mine = HORDE[obs.race] and "horde" or "alliance"
  for i = #row.stops, 1, -1 do
    local s = row.stops[i].side
    if s and s ~= mine then table.remove(row.stops, i) end
    -- One stop, and for our side somebody else in it: `alliance = { ... }`.
    local own = row.stops[i] and row.stops[i][mine]
    if type(own) == "table" then for k, v in pairs(own) do row.stops[i][k] = v end end
  end
end

local function pair_of(row, item)
  for _, p in ipairs(type(row) == "table" and row.pieces or {}) do
    if p[1] == item or p[2] == item then return p end
  end
end

-- Rolled for by the leader alone, who opens the chest too: so both come to one
-- of us, and nothing has to be handed over. The others pass.
function M.rolls(row, leading, log)
  local list = memory.rolls
  if type(list) ~= "table" or type(row) ~= "table" or not row.pieces then return end
  for i = #list, 1, -1 do
    local r = list[i]
    if pair_of(row, r.item) then
      local vote = not leading and "pass" or math.floor((r.mask or 0) / 2) % 2 == 1 and "need" or "greed"
      wb.roll(r.source, r.slot, vote)
      log(string.format("roll: %s on %s: a piece, the leader's", vote, wb.item_name and wb.item_name(r.item) or tostring(r.item)))
      table.remove(list, i)
    end
  end
end

-- One step of the making, asked while nobody fights: true while at it. Casting
-- stands still. Each try is told by what lies in the bags after it.
local WAIT = 32       -- ticks from one try to the next, as with the other things done at a stop (chore in party.lua)
local TRIES = 5       -- the same
function M.make(obs, row, held, say)
  if type(row) ~= "table" or not row.pieces or obs.in_combat or obs.dead or obs.ghost then return false end
  for _, p in ipairs(row.pieces) do
    local one, two, whole = held[p[1]], held[p[2]], held[p.makes]
    if one and two and not whole then
      local t = memory.making
      if type(t) ~= "table" or t.makes ~= p.makes or type(t.n) ~= "number" or type(t.at) ~= "number" or obs.tick < t.at then t = { makes = p.makes, n = 0, at = obs.tick - WAIT } end
      memory.making = t
      if obs.tick - t.at < WAIT then return true end
      if t.n < TRIES then
        if obs.moving then wb.stop() return true end
        t.n, t.at = t.n + 1, obs.tick
        say(obs, string.format("putting %s and %s together", one.name or p[1], two.name or p[2]))
        wb.use_item(one.guid)
        return true
      elseif not t.said then
        t.said = true
        say(obs, string.format("%s and %s do not go together: %d tries", one.name or p[1], two.name or p[2], TRIES))
      end
    elseif type(memory.making) == "table" and memory.making.makes == p.makes then
      if whole then say(obs, "made: " .. (whole.name or p.makes)) end
      memory.making = nil
    end
  end
  return false
end

return M
