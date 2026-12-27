-- Who turns on us together.
-- A pull was counted by distance: ten yards from one to the next, fifteen beside
-- them. Many groups stand wider and turn as one all the same. (Nordan's five in
-- Stratholme, 27 December 2026, 08:58:02: "big pull: 5 (pack 2, 3 near it)", and
-- seven came in the same instant.) So who came with whom is remembered, by kind and
-- by where each stood, and counted whole when we stand before one of them again.
-- What our recordings show is in turned_seen.lua; what a party sees besides, it
-- keeps for itself, over a restart too.
local M = {}

local CALL = 2.5   -- seconds from the first: the rest of a group turns with it, those it calls 1.8 to 2.1 s after
                   -- (our recordings of 26 and 27 December 2026)
local NEAR = 4     -- yards from where it was seen: of 4, 6 and 10, tried on 3,780 fights of those recordings, the one
                   -- that named the right number most often
local IN_FIGHT = 0x80000

local stood, stood_map = {}, nil   -- by guid, where each was seen last out of a fight
local fight                        -- the one under way: { at, map, who = { guid = place } }
local known = {}                   -- by map: { list = groups, by = { kind = groups } }

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + ((a.z or 0) - (b.z or 0)) ^ 2) end

local function read(text, into)
  if type(text) ~= "string" then return end
  for line in string.gmatch(text, "[^;]+") do
    local g = {}
    for e, x, y, z in string.gmatch(line, "(%d+) (%-?%d+) (%-?%d+) (%-?%d+)") do g[#g + 1] = { e = tonumber(e), x = tonumber(x), y = tonumber(y), z = tonumber(z) } end
    if #g > 0 then into(g) end
  end
end

local function groups(map)
  if known[map] then return known[map] end
  local b = { list = {}, by = {} }
  known[map] = b
  function b.add(g)
    b.list[#b.list + 1] = g
    local had = {}
    for _, m in ipairs(g) do
      if not had[m.e] then
        had[m.e] = true
        b.by[m.e] = b.by[m.e] or {}
        table.insert(b.by[m.e], g)
      end
    end
  end
  read(include("turned_seen")[map], b.add)
  local k = rawget(wb, "kept") and wb.kept()
  if type(k) == "table" and type(k.turned) == "table" then read(k.turned[tostring(map)], b.add) end
  return b
end

-- Each of the group beside one of `there` (kind and place), nobody twice. How many found one, and whom.
local function match(g, there)
  local n, taken = 0, {}
  for _, m in ipairs(g) do
    local best, off
    for i, u in ipairs(there) do
      if u.e == m.e and not taken[i] then
        local d = gap(u, m)
        if d <= NEAR and (not off or d < off) then best, off = i, d end
      end
    end
    if best then n, taken[best] = n + 1, true end
  end
  return n, taken
end

local function learn(map, list, say, obs)
  local b = groups(map)
  for _, g in ipairs(b.by[list[1].e] or {}) do if #g == #list and match(g, list) == #list then return end end
  b.add(list)
  if #list > 1 then say(obs, string.format("%d turned on us together: remembered, %d such groups and single ones known on this map", #list, #b.list)) end
  if not (rawget(wb, "keep") and rawget(wb, "kept")) then return end
  local out = {}
  for _, m in ipairs(list) do out[#out + 1] = string.format("%d %.0f %.0f %.0f", m.e, m.x, m.y, m.z or 0) end
  local k = wb.kept()   -- it replaces the whole table: read first, then written
  if type(k) ~= "table" then k = {} end
  if type(k.turned) ~= "table" then k.turned = {} end
  local key = tostring(map)
  k.turned[key] = (type(k.turned[key]) == "string" and k.turned[key] or "") .. table.concat(out, " ") .. ";"
  if pcall(wb.keep, k) then return end
  -- The client refuses a file beyond its size: what the others keep in it goes before this.
  local size = 0
  for _, t in pairs(k.turned) do size = size + (type(t) == "string" and #t or 0) end
  k.turned = nil
  pcall(wb.keep, k)
  say(obs, string.format("what turned together is no longer kept: %d bytes of it, and the file is full", size))
end

local function over(say, obs)
  local f = fight
  fight = nil
  if not f then return end
  local list = {}
  for _, p in pairs(f.who) do list[#list + 1] = p end
  if #list > 0 then learn(f.map, list, say, obs) end
end

-- Every tick: where each stands that is in no fight.
function M.track(obs, say)
  if stood_map ~= obs.map then stood, stood_map = {}, obs.map end
  if fight and not (memory.fighting == fight.at and fight.map == obs.map) then over(say, obs) end
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and not u.is_player and type(u.entry) == "number" and type(u.x) == "number" and
       math.floor((tonumber(u.unit_flags) or 0) / IN_FIGHT) % 2 == 0 then
      local p = stood[u.guid]
      if not p then p = {} stood[u.guid] = p end
      p.e, p.x, p.y, p.z = u.entry, u.x, u.y, u.z
    end
  end
end

-- Every tick of a fight: who has come so far.
function M.fight(obs, foes, say)
  local at = memory.fighting
  if type(at) ~= "number" then return end
  if fight and fight.at ~= at then over(say, obs) end
  if M.told == at then return end
  if obs.time - at > CALL then M.told = at return over(say, obs) end
  fight = fight or { at = at, map = obs.map, who = {} }
  for _, u in ipairs(foes) do
    local p = stood[u.guid]
    if p and not fight.who[u.guid] then fight.who[u.guid] = { e = p.e, x = p.x, y = p.y, z = p.z } end
  end
end

-- Those in view who once turned on us together with one of its kind from where `first`
-- stands, by guid; nil: none was ever seen to turn there.
function M.with(obs, first)
  if type(obs.map) ~= "number" or type(first) ~= "table" or type(first.entry) ~= "number" or type(first.x) ~= "number" then return nil end
  local here, out, there = { e = first.entry, x = first.x, y = first.y, z = first.z }, nil, nil
  for _, g in ipairs(groups(obs.map).by[first.entry] or {}) do
    local one
    for _, m in ipairs(g) do if m.e == here.e and gap(m, here) <= NEAR then one = true break end end
    if one then
      if not there then
        there, out = {}, {}
        for _, u in ipairs(obs.units or {}) do
          if u.hostile and not u.dead and type(u.entry) == "number" and type(u.x) == "number" then there[#there + 1] = { e = u.entry, x = u.x, y = u.y, z = u.z, guid = u.guid } end
        end
      end
      local _, taken = match(g, there)
      for i in pairs(taken) do out[there[i].guid] = true end
    end
  end
  return out
end

return M
