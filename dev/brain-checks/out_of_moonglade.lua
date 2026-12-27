-- Out of Moonglade: it is not Teldrassil, though as far north; the hearthstone is used out of the
-- animal's form; no flight is looked for at Nighthaven (Fonmir, 26 Dec, 18:01 to 18:15).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, used, off, walked, form, up, stuck
local function start(opt)
  inc, memory, said, used, off, walked = {}, {}, {}, {}, 0, {}
  opt = opt or {}
  form, up, stuck = opt.form, opt.up, opt.stuck
  wb = setmetatable({ name = "Elnmir", log = function(t) said[#said + 1] = t end, cooldown = function() return 0 end,
    items = function() return { { entry = 6948, guid = "stone" } } end, use_item = function(g) used[#used + 1] = form and "in form" or up and "mounted" or g end,
    cancel_aura = function(id) off = off + 1 if form == id and not stuck then form = nil end end,
    mounted = function() return up and true or false end, dismount = function() off = off + 1 up = nil end,
    home = function() return 1, -900, -3700, 0 end, transports = function() return {} end, board = function() end, riding = function() return nil end, alight = function() end,
    path = function(x, y, z) return { length = 100, points = { { x, y, z } } } end, ground_levels = function() return 5, 5 end,
    move_to = function(x, y) walked[#walked + 1] = string.format("%.0f %.0f", x, y) return true end,
    taxi_nodes = function() return { { id = 62, name = "Nighthaven, Moonglade", map = 1, x = 7793, y = -2403, z = 487, alliance = true },
                                     { id = 49, name = "Moonglade", map = 1, x = 7454, y = -2491, z = 462, alliance = true },
                                     { id = 26, name = "Auberdine, Darkshore", map = 1, x = 6343, y = 561, z = 15, alliance = true } } end,
    taxi_ask = function() end, taxi_board = function() end }, { __index = function() return function() end end })
  return include("travel")
end
local function o(x, y, tick)
  return { guid = "0000000000000514", map = 1, x = x, y = y, z = 512, tick = tick or 1000, level = 23, race = 4, class = 11, money = 9000, units = {}, objects = {}, items = {}, errands = {},
           auras = form and { { spell = form } } or {} }
end
local travel = start()
expect(travel.sail(o(7992, -2680)) == false and travel.sail(o(8052, -2724)) == false and #walked == 0, "Moonglade: no way to Darnassus's portal is taken", walked[1])
expect(not travel.island(o(8052, -2724)) and travel.island(o(9945, 2617)) and travel.island(o(8553, 1020)) and not travel.island(o(6500, 500)),
       "the island is Teldrassil: Darnassus and Rut'theran, not Moonglade nor Auberdine")
expect(travel.by_portal(o(8553, 1020), { map = 1, x = 8020, y = -2679, z = 524 }) == nil, "a place in Moonglade is not up through the portal")
for _, f in ipairs({ 768, 5487, 783 }) do
  travel = start({ form = f })
  local first = travel.home(o(8052, -2724), "boxed in")
  local held = travel.homing(o(8052, -2724, 1001))
  expect(first == true and held == true and #used == 1 and used[1] == "stone", "in form " .. f .. ": out of it, held still, then the stone", tostring(used[1]) .. " of " .. #used .. ", " .. off .. " taken off")
end
travel = start({ up = true })
travel.home(o(8052, -2724), "boxed in") travel.homing(o(8052, -2724, 1001))
expect(#used == 1 and used[1] == "stone" and tostring(said[1]):find("off the mount", 1, true), "mounted: as before", used[1])
travel = start()
expect(travel.home(o(8052, -2724), "boxed in") == true and used[1] == "stone" and off == 0, "on foot: at once", used[1])
travel = start({ form = 768, stuck = true })
travel.home(o(8052, -2724), "boxed in")
local still = 0
for t = 1001, 1060 do if travel.homing(o(8052, -2724, t)) then still = still + 1 end end
expect(#used == 0 and still < 30 and travel.home(o(8052, -2724, 1061), "boxed in") == false, "a form that will not come off: given up, not held for ever", still .. " " .. #used)
travel = start()
for t = 1000, 1040 do travel.to(o(8052, -2724, t), { map = 1, x = 6400, y = 500, z = 15 }) end
local toward, master
for _, w in ipairs(walked) do if w:find("7793 -2403", 1, true) then toward = w end master = master or w:find("7454 -2491", 1, true) end
expect(not toward and master, "bound for Auberdine: to the flight master of Moonglade, not to Nighthaven", toward or walked[1])
if bad > 0 then error(bad .. " wrong") end
