-- Those that sneak and stand by our way. Nobody sees one from the way, so it
-- is on no list of what is still to be killed, and it takes the first of ours
-- who comes by alone. (dg5h, the Blood Furnace, 2026-12-26: a Laughing Skull
-- Rogue beside the way in, passed by five, killed the priest coming back
-- alone at 01:26:07 and again at 01:30:54.) So:
--   learned: a creature seen in stealth, by any of us; kept by its kind
--     (entry), over a restart too;
--   gone to: where that kind stands (wb.spawns), when it is close to our way
--     and nothing else is seen there: it wakes, and is fought like any other.
local field = include("field")
local M = {}

local NAMES = { "Stealth", "Sneak", "Prowl" }
local LOOK = 30       -- yards: whom we look at for it
local CLOSE = 45      -- yards from us to where one stands
local LEVEL = 14      -- yards above or below
local WAY = 70        -- yards of walking to it, at most
local THERE = 5       -- yards: it would have seen us
local ALONE = 25      -- yards round it with nothing else seen
local BOSS = 45       -- yards from a boss still up: not there
local MOST = 160      -- ticks for one: forty seconds

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local function kinds()
  if type(memory.sneak_kinds) ~= "table" then
    local set = {}
    local k = wb.kept and wb.kept()
    if type(k) == "table" and type(k.sneakers) == "table" then
      for entry, name in pairs(k.sneakers) do
        if tonumber(entry) then set[tonumber(entry)] = type(name) == "string" and name or "?" end
      end
    end
    memory.sneak_kinds = set
  end
  return memory.sneak_kinds
end

local function learn(entry, name)
  kinds()[entry] = name
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  if type(k) ~= "table" then k = {} end
  if type(k.sneakers) ~= "table" then k.sneakers = {} end
  k.sneakers[tostring(entry)] = name
  wb.keep(k)   -- it replaces the whole table: read first, then written
end

-- Everyone's, once a second: who near us is in stealth? A member tells the
-- leader, who does the going.
function M.watch(obs, here, aura, leader, say)
  if not here or obs.map ~= here.map or obs.tick % 4 ~= 0 then return end
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and u.entry and not kinds()[u.entry] and (u.distance or 999) <= LOOK and field.real(u) then
      for _, n in ipairs(NAMES) do
        if aura(u.guid, n) then
          local name = u.name or tostring(u.entry)
          learn(u.entry, name)
          say(obs, string.format("%s sneaks: where that kind stands by our way we look for it from now on", name))
          if leader then wb.tell(leader, string.format("sneaks %d %s", u.entry, name)) end
          break
        end
      end
    end
  end
end

-- A member's word of one: true when the message was that.
function M.heard(text)
  local entry, name = string.match(text or "", "^sneaks (%d+) (.+)$")
  if not entry then return false end
  if not kinds()[tonumber(entry)] then learn(tonumber(entry), name) end
  return true
end

local function key(p) return string.format("%.0f %.0f %.0f", p.x, p.y, p.z) end

-- Is anything alive seen by it, or a boss still up?
local function taken(obs, here, p, down)
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and type(u.x) == "number" and gap(u, p) < ALONE and field.real(u) then return true end
  end
  for _, s in ipairs(here.stops or {}) do
    if s.boss and not (down and down[s.boss]) and type(s.x) == "number" and gap(s, p) < BOSS then return true end
  end
  return false
end

-- The leader's, on its way to the next stop. True when it walked.
function M.step(obs, here, go, say)
  if not here or obs.map ~= here.map or obs.in_combat or not next(kinds()) or not rawget(wb, "spawns") then return false end
  local run = type(memory.run) == "table" and memory.run or {}
  local s = memory.sneak_hunt
  if type(s) ~= "table" or type(s.done) ~= "table" or s.run ~= run.n then s = { run = run.n, done = {} } memory.sneak_hunt = s end
  if type(s.left) ~= "table" then s.left = {} end   -- places given up, by the number of fights then
  local to = s.to
  if to and (type(s.since) ~= "number" or obs.tick < s.since) then to, s.to = nil, nil end
  if to then
    local there = gap(obs, to) < THERE and math.abs(obs.z - to.z) < LEVEL
    if there or obs.tick - s.since > MOST then
      s.done[key(to)], s.to = true, nil
      say(obs, string.format("where %s may sneak: %s", to.name, there and "been there, on" or "not reached in forty seconds, on"))
      return false
    end
    -- Somebody stands there: it is fought first, and this place looked at again after the
    -- next fight, not at the next look. (Nordan's five, the Upper Spire, 2026-12-28 04:29:35
    -- to 04:32:12: one in view from the one spot and not from the next, the place at 100
    -- -479 chosen anew every two seconds, 38 times to it and 37 on to the stop.)
    if taken(obs, here, to, run.down) then
      s.left[key(to)], s.to = run.pulls or 0, nil
      return false
    end
    go(to)
    return true
  end
  if obs.tick % 8 ~= 0 then return false end
  for entry, name in pairs(kinds()) do
    for _, p in ipairs(wb.spawns(entry, 16) or {}) do
      if type(p.x) == "number" and type(p.z) == "number" and not s.done[key(p)] and s.left[key(p)] ~= (run.pulls or 0) and gap(obs, p) <= CLOSE and math.abs(obs.z - p.z) <= LEVEL then
        if gap(obs, p) < THERE then
          s.done[key(p)] = true
        elseif not taken(obs, here, p, run.down) then
          local route = rawget(wb, "path") and wb.path(p.x, p.y, p.z)
          if type(route) == "table" and not route.partial and type(route.length) == "number" and route.length <= WAY then
            s.to, s.since = { x = p.x, y = p.y, z = p.z, name = name }, obs.tick
            say(obs, string.format("%s may sneak at %.0f %.0f, %.0f yards off: there first", name, p.x, p.y, route.length))
            go(s.to)
            return true
          end
        end
      end
    end
  end
  return false
end

return M
