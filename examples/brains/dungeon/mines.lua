-- No walk over a mine that lies armed. party.lua's off_planted steps off one
-- already within ten yards; nothing kept us from walking back onto it. (dg4a,
-- Gnomeregan, 2026-12-25 23:42:50 to 23:43:34: the Dark Iron Agents' mines
-- were stepped off, the party fell back round a corner, and twenty seconds
-- later ran in again after an Agent; four mines, 405 to 497 each on all
-- within ten yards, and healer, mage and tank were dead.)
-- A mine is what the row calls no foe (`not_foes`), or a trap among the
-- objects that is no hunter's. It bursts with one of us within six yards and
-- lies a minute: a walk whose straight way comes within eight is not begun
-- until it is gone, and after seventy-five seconds one is taken for a part of
-- the place. Where it was is kept while it is out of sight.
local M = { free = false }      -- free: the step off one, never held

local NEAR, LIES, LOST = 8, 75, 3

local function store()
  if type(memory.mines) ~= "table" then memory.mines = {} end
  return memory.mines
end

function M.note(obs, here)
  local s, nf = store(), here and type(here.not_foes) == "table" and here.not_foes or {}
  local function mark(u)
    local m = s[u.guid]
    if type(m) ~= "table" or type(m.first) ~= "number" or obs.time < m.first then m = { first = obs.time } s[u.guid] = m end
    m.x, m.y, m.seen, m.map, m.name = u.x, u.y, obs.time, obs.map, u.name
  end
  for _, u in ipairs(obs.units or {}) do
    if nf[u.entry] and u.hostile and not u.dead and type(u.x) == "number" then mark(u) end
  end
  for _, g in ipairs(obs.objects or {}) do
    if g.type == 6 and type(g.x) == "number" and not string.find(g.name or "", "Trap", 1, true) then mark(g) end
  end
  for guid, m in pairs(s) do
    local gone = type(m) ~= "table" or type(m.x) ~= "number" or type(m.seen) ~= "number" or m.map ~= obs.map or obs.time < m.seen
    -- One of a place's own is known by its age while it is in sight; one gone
    -- from close by has burst.
    if gone or obs.time - m.seen > LIES or
       (obs.time - m.seen > LOST and (m.x - obs.x) ^ 2 + (m.y - obs.y) ^ 2 < 900) then s[guid] = nil end
  end
  M.at = { x = obs.x, y = obs.y, time = obs.time, moving = obs.moving }
end

-- The mine a straight walk from where we are to x, y would come upon, or nil.
-- One we stand by already holds no step that takes us no nearer to it.
function M.over(x, y)
  local a = M.at
  if M.free or not a or type(x) ~= "number" or type(y) ~= "number" or type(memory.mines) ~= "table" then return nil end
  local dx, dy = x - a.x, y - a.y
  local len = dx * dx + dy * dy
  for _, m in pairs(memory.mines) do
    if a.time - m.first < LIES then
      local t = len > 0 and math.max(0, math.min(1, ((m.x - a.x) * dx + (m.y - a.y) * dy) / len)) or 0
      local d = math.sqrt((a.x + t * dx - m.x) ^ 2 + (a.y + t * dy - m.y) ^ 2)
      if d < NEAR and d < math.sqrt((a.x - m.x) ^ 2 + (a.y - m.y) ^ 2) - 0.5 then return m end
    end
  end
  return nil
end

-- True when the walk is not to be begun: we stand, and it is said once a mine.
function M.hold(x, y)
  local m = M.over(x, y)
  if not m then return false end
  if not m.said then
    m.said = true
    wb.log(string.format("DG %.1f %s lies in the way at %.0f %.0f: not over it, %.0f s at most", M.at.time, m.name or "a mine", m.x, m.y, LIES - (M.at.time - m.first)))
  end
  if M.at.moving and wb.stop then wb.stop() end
  memory.waited = memory.last_tick
  return true
end

return M
