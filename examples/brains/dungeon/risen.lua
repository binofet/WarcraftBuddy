-- What a kind of enemy leaves behind or calls while we fight it, learned from our
-- own fights: how many of it we fought, and how many rose beside one of them.
-- (Stratholme, our recordings of 26 and 27 December 2026: 880 Mangled and Ravaged
-- Cadavers, and 879 Broken ones that got up where they had fallen. In all the
-- recordings 1,225 of 10,780 fights brought more in the end than those who stood
-- there; with this told beforehand 832, and the number named was right in 9,854
-- instead of 9,555, each fight judged by the other recordings only.)
-- Those that come from farther off are no kind's own and are not counted here:
-- riflemen at a gate, a crowd let loose by a word.
-- What our recordings show is in risen_seen.lua; a party adds what it sees itself,
-- and keeps that over a restart.
local M = {}

local SOON = 5     -- seconds from first in view to in the fight, for one that rose (dev/tools/gen_risen.py counts so)
local BESIDE = 5   -- yards from one of them: of 3, 5, 10 and 20, tried on those fights, the one that named the right number
                   -- most often
local MOST = 24    -- obs.units holds the nearest 24: with that many in view, one new to us may have stood there before

local seen, own                -- by kind { fought, risen }: from the recordings, and this party's own
local met, met_map = {}, nil   -- by guid: when and where first in view on this map; `old`: it may have stood there before
local fight                    -- the one under way: { at, who = { guid = { e, x, y, z } }, risen = { guid = true } }
local full = false             -- as many in view as fit, the look before

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + ((a.z or 0) - (b.z or 0)) ^ 2) end

local function read(text)
  local t = {}
  if type(text) == "string" then
    for e, n, r in string.gmatch(text, "(%d+) (%d+) (%d+);") do t[tonumber(e)] = { tonumber(n), tonumber(r) } end
  end
  return t
end

local function load()
  if seen then return end
  seen = read(include("risen_seen"))
  local k = rawget(wb, "kept") and wb.kept()
  own = read(type(k) == "table" and k.risen or nil)
end

-- How many rise or are called beside one of this kind, on average; 0 where none was seen to.
function M.rate(entry)
  load()
  local a, b = seen[entry], own[entry]
  local n, r = (a and a[1] or 0) + (b and b[1] or 0), (a and a[2] or 0) + (b and b[2] or 0)
  if n == 0 then return r end
  return r / n
end

-- How many more `units` will bring, to the nearest whole one.
function M.more(units)
  local sum = 0
  for _, u in ipairs(units) do if type(u.entry) == "number" then sum = sum + M.rate(u.entry) end end
  return math.floor(sum + 0.5)
end

local function over(obs, say)
  local f = fight
  fight = nil
  if not f then return end
  load()
  local any
  for _, w in pairs(f.who) do
    own[w.e] = own[w.e] or { 0, 0 }
    own[w.e][1], own[w.e][2] = own[w.e][1] + 1, own[w.e][2] + w.n
    any = true
    if w.n > 0 then f.by = f.by or {} f.by[w.name] = (f.by[w.name] or 0) + w.n end
  end
  if f.by then
    local list = {}
    for name, n in pairs(f.by) do list[#list + 1] = string.format("%d beside %s", n, name) end
    table.sort(list)
    say(obs, "rose or were called in this fight: " .. table.concat(list, ", "))
  end
  if not any or not (rawget(wb, "keep") and rawget(wb, "kept")) then return end
  local out = {}
  for e, t in pairs(own) do out[#out + 1] = string.format("%d %d %d;", e, t[1], t[2]) end
  local k = wb.kept()   -- it replaces the whole table: read first, then written
  if type(k) ~= "table" then k = {} end
  local was = k.risen
  k.risen = table.concat(out)
  if not pcall(wb.keep, k) then k.risen = was end   -- the file is full: what was in it stays
end

local function look(obs, first)
  local n = 0
  for _, u in ipairs(obs.units or {}) do
    if not met[u.guid] then met[u.guid] = { t = obs.time, x = u.x, y = u.y, z = u.z, old = first or full or type(u.x) ~= "number" or nil } end
    n = n + 1
  end
  full = n >= MOST
end
local function begin(obs)
  if met_map == obs.map then return end
  met, met_map, fight, full = {}, obs.map, nil, false
  look(obs, true)
end

-- Every tick out of a fight.
function M.track(obs, say)
  begin(obs)
  if fight and memory.fighting ~= fight.at then over(obs, say) end
  look(obs)
end

-- Every tick of a fight.
function M.fight(obs, foes, say)
  local at = memory.fighting
  if type(at) ~= "number" then return end
  begin(obs)
  look(obs)
  if fight and fight.at ~= at then over(obs, say) end
  fight = fight or { at = at, who = {}, risen = {} }
  -- Where those of the fight are now, dead ones too: one gets up where another fell.
  for _, u in ipairs(obs.units or {}) do
    local w = fight.who[u.guid]
    if w and type(u.x) == "number" then w.x, w.y, w.z = u.x, u.y, u.z end
  end
  for _, u in ipairs(foes) do
    if not fight.who[u.guid] and not fight.risen[u.guid] and type(u.entry) == "number" and type(u.x) == "number" and not u.is_player then
      local m = met[u.guid]
      if not m or m.old or m.t <= at or obs.time - m.t > SOON then
        fight.who[u.guid] = { e = u.entry, name = u.name or tostring(u.entry), x = u.x, y = u.y, z = u.z, n = 0 }
      else
        fight.risen[u.guid] = true
        local best, off
        for _, w in pairs(fight.who) do
          local d = gap(w, m)
          if d <= BESIDE and (not off or d < off) then best, off = w, d end
        end
        if best then best.n = best.n + 1 end
      end
    end
  end
end

return M
