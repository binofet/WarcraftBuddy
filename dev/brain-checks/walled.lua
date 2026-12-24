-- Up to level 5, a character whose walks are all refused for ground over its
-- level goes home by hearthstone on the third refusal in half an hour (Tuszin,
-- 1, by Kharanos after two deaths, every way back to Coldridge over level 5-11
-- ground: thirty minutes without experience, 23 December). Not at home, not
-- above level 5, not twice in two minutes.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local used, home = 0, { 0, -6230, 330 }
wb = setmetatable({
  log = function() end, name = "Tuszin",
  path = function(x, y) return { points = { { -5300, -10, 390 }, { -5600, 100, 390 }, { -5900, 200, 390 }, { x, y, 390 } } } end,
  ground_levels = function() return 7, 9 end,
  use_item = function() used = used + 1 return true end,
  cooldown = function() return 0 end,
  home = function() return home[1], home[2], home[3] end,
}, { __index = function() return function() end end })
local travel = include("travel")
travel.faction = "horde"         -- the observations here carry no race

local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function obs(tick, level, x, y)
  return { map = 0, x = x or -5272, y = y or -17, z = 389, tick = tick, level = level or 1, units = {}, objects = {},
           items = { { entry = 6948, guid = 9 } } }
end
-- Walk to a goal until refused; returns the last answer.
local function refuse(tick, level, goal, x, y)
  local how
  for i = 0, 40 do
    how = travel.to(obs(tick + i, level, x, y), goal, 5)
    if how ~= "going" or used > 0 then break end
  end
  return how
end
local coldridge = { map = 0, x = -6140, y = 300, z = 400 }
local anvilmar = { map = 0, x = -6100, y = 380, z = 400 }

expect(refuse(1000, 1, coldridge) == "stuck" and used == 0, "first refusal: stuck, no hearth", used)
expect(refuse(1100, 1, anvilmar) == "stuck" and used == 0, "a second goal 25 s on: counts once, no hearth", used)
expect(refuse(1500, 1, coldridge) == "stuck" and used == 0, "second counted refusal, two minutes on: no hearth", used)
refuse(2000, 1, anvilmar)
expect(used == 1, "third counted refusal: the hearthstone", used)

memory, used = {}, 0
wb.ground_levels = function() return 9, 11 end
local hows = {}
for i, t in ipairs({ 1000, 1500, 2000, 2500 }) do hows[i] = refuse(t, 6, i % 2 == 0 and coldridge or anvilmar) end
expect(hows[4] == "stuck" and used == 0, "level 6, refused four times: never the hearthstone", used)
wb.ground_levels = function() return 7, 9 end

memory, used, home = {}, 0, { 0, -5300, 0 }
for i, t in ipairs({ 1000, 1500, 2000, 2500 }) do refuse(t, 1, i % 2 == 0 and coldridge or anvilmar) end
expect(used == 0, "home within 500 yd: no hearthstone", used)

memory, used, home = {}, 0, { 0, -6230, 330 }
for i, t in ipairs({ 1000, 1500, 9500 }) do refuse(t, 1, i % 2 == 0 and coldridge or anvilmar) end
expect(used == 0, "refusals over half an hour apart: no hearthstone", used)
if bad > 0 then error("failed: " .. bad) end
