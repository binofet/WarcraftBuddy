-- The kept lives, looked at from outside the game (dev/lives.sh). Reads the
-- kept files and prints; writes nothing, touches no character.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"), "no file " .. n)() end
  return inc[n]
end
memory = {}
wb = setmetatable({}, { __index = function() return function() end end })
local genes = include("genes")

local function lives(list)
  local out, without = {}, 0
  for path in string.gmatch(source(list), "[^\n]+") do
    local read = loadstring(source(path))
    if read then setfenv(read, {}) end                     -- data only: it can call nothing
    local ok, k = pcall(read or error)
    if ok and type(k) == "table" and genes.sound(k.lineage) then out[#out + 1] = k.lineage else without = without + 1 end
  end
  return out, without
end

local function text(v, pad)
  if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or type(v) == "number" and string.format("%.17g", v) or tostring(v) end
  local keys, out = {}, {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for _, k in ipairs(keys) do out[#out + 1] = "[" .. text(k) .. "]=" .. text(v[k]) end
  return "{" .. table.concat(out, ",") .. "}"
end

local what, list = MORE[1], MORE[2]
local all, without = lives(list)
if what == "child" then
  local file, line = genes.child(all, { guid = MORE[3], name = MORE[4], faction = MORE[5], at = tonumber(MORE[6]), steps = MORE[7] })
  if not file then error("no child: " .. line, 0) end
  print("-- " .. line)
  print("return " .. text(file))
elseif what == "worst" then
  -- Every life that has others of its level beside it, the worst first, with what pulls it
  -- down and where it died most: for people to read, and to find our own faults by.
  -- How many hours on record a life must have is the reader's to say: after one hour all is luck.
  local least, enough = tonumber(MORE[3]) or 0, {}
  for _, l in ipairs(all) do if genes.hours(l) >= least then enough[#enough + 1] = l end end
  local total = #all
  all = enough
  local mean, parts = genes.places(all)
  local of = {}
  for i in ipairs(all) do if mean[i] then of[#of + 1] = i end end
  table.sort(of, function(x, y) if mean[x] ~= mean[y] then return mean[x] < mean[y] end return x < y end)
  print(string.format("%d lives with a record, %d of them over %g hours or more, %d of those with others of their own level; %d files without one. The worst first:", total, #all, least, #of, without))
  for _, i in ipairs(of) do
    local l, most, by = all[i], nil, {}
    for m, at in pairs(parts[i]) do by[#by + 1] = string.format("%s %.0f%%", m, at * 100) end
    table.sort(by)
    for cell, times in pairs(l.record.died_at or {}) do if not most or times > l.record.died_at[most] or times == l.record.died_at[most] and cell < most then most = cell end end
    print(string.format("  %-14s level %d, %.0f h (%.0f in the world), race %s class %s: better than %s%s", l.life.name or l.life.guid, l.record.level or 0, genes.hours(l), genes.world_hours(l),
      tostring(l.life.race), tostring(l.life.class), table.concat(by, ", "), most and string.format("; died most at %s (%d)", most, l.record.died_at[most]) or ""))
  end
else error("child or worst", 0) end
