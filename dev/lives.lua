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
  local file, line = genes.child(all, { guid = MORE[3], name = MORE[4], faction = MORE[5], at = tonumber(MORE[6]) })
  if not file then error("no child: " .. line, 0) end
  print("-- " .. line)
  print("return " .. text(file))
elseif what == "worst" then
  -- The worst tenth of each band of levels, with what pulls each down and where it
  -- died most: for people to read, and to find our own faults by.
  local judged = {}
  for _, l in ipairs(all) do if genes.hours(l) >= genes.LEAST_HOURS then judged[#judged + 1] = l end end
  print(string.format("%d lives with a record, %d of them %d hours or more on record; %d files without one", #all, #judged, genes.LEAST_HOURS, without))
  local fit, parts, band = genes.fitness(judged)
  local names = { "under 20", "20 to 39", "40 to 59", "60 and over" }
  for b = 1, 4 do
    local of = {}
    for i in ipairs(judged) do if band[i] == b then of[#of + 1] = i end end
    table.sort(of, function(x, y) if fit[x] ~= fit[y] then return fit[x] < fit[y] end return x < y end)
    if #of > 0 then print(string.format("\nLevel %s: %d lives, the worst %d", names[b], #of, math.ceil(#of / 10))) end
    for n = 1, math.ceil(#of / 10) do
      local l, low, most = judged[of[n]], {}, nil
      for m, at in pairs(parts[of[n]]) do if at <= 0.25 then low[#low + 1] = string.format("%s %d%%", m, at * 100) end end
      table.sort(low)
      for cell, times in pairs(l.record.died_at or {}) do if not most or times > l.record.died_at[most] or times == l.record.died_at[most] and cell < most then most = cell end end
      print(string.format("  %-14s level %d, %.0f h (%.0f in the world), race %s class %s: %s; idle %.0f%%%s", l.life.name or l.life.guid, l.record.level or 0, genes.hours(l), genes.world_hours(l), tostring(l.life.race), tostring(l.life.class),
        #low > 0 and "among the lowest in " .. table.concat(low, ", ") or "low in nothing by itself", 100 * (l.record.idle or 0) / (genes.world_hours(l) * 3600),
        most and string.format("; died most at %s (%d)", most, l.record.died_at[most]) or ""))
    end
  end
else error("child or worst", 0) end
