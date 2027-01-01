-- raid/ring.lua and raid/last_third.lua: apart from one another, and the strong things kept for the end (Princess Huhuran).
local bad, inc = 0, {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/raid/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
local names = { [1] = "Icy Veins", [2] = "Frostbolt" }
wb = { log = function() end, spell = function(id) return { name = names[id] } end, cooldown = function() return 0 end }
memory = {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local late = include("raid/last_third")
late.wrap()
local s = { boss = 15509, draught = { at = 0.33 } }
expect(wb.cooldown(1) == 0, "no such boss: all is free")
late.look({ tick = 100 }, s, 0.9)
expect(wb.cooldown(1) > 0 and wb.cooldown(2) == 0, "before his last third Icy Veins is kept, Frostbolt is not", wb.cooldown(1))
late.look({ tick = 200 }, s, 0.33)
expect(wb.cooldown(1) == 0 and memory.burn_until == 380, "then all of it at once", memory.burn_until)
late.look({ tick = 204 }, s, 0.32)
expect(memory.burn_until == 380, "and called once", memory.burn_until)
late.look({ tick = 300 }, s, 1)
late.look({ tick = 900 }, s, 0.3)
expect(memory.burn_until == 1080, "at the next try again", memory.burn_until)
late.look({ tick = 901 }, nil, 1)
expect(wb.cooldown(1) == 0, "he is gone: free")
expect(late.wearer({ { name = "b", class = 3 }, { name = "C", class = 3 }, { name = "A", class = 3, dead = true }, { name = "0", class = 8 } }) == "b", "one living hunter wears the aspect")
local ring = include("raid/ring")
local who = ring.list({ { name = "Malmir", class = 5 }, { name = "Maltok", class = 8 }, { name = "Ventok", class = 4 }, { name = "Maldan", class = 1 } }, "malsyn", 9,
  { "maldan", "malmir", "maltok", "malsyn", "ventok", "venmir" }, { maldan = "tank", malmir = "healer", venmir = "healer" }, { [1] = true, [4] = true })
expect(#who == 3 and who[2].name == "maltok" and who[3].name == "malsyn", "the roster's capital letters are ours", #who)
local all = {}
for i = 1, 24 do all[i] = { name = "p" .. i, healer = i <= 9 } end
local b, apart = { guid = "h", x = 0, y = 0, z = 5 }, { healers = 18, others = 25 }
local least, at = 99, {}
for i = 1, 24 do at[i] = ring.spot(all, "p" .. i, b, apart) end
for i = 1, 24 do for j = 1, i - 1 do least = math.min(least, math.sqrt((at[i].x - at[j].x) ^ 2 + (at[i].y - at[j].y) ^ 2)) end end
expect(least > 6.9, "nobody within seven yards of another", least)
local me = { tick = 10, x = 0, y = 0 }
local to = ring.go(me, b, apart, all, "p10")
expect(to and math.abs(math.sqrt(to.x ^ 2 + to.y ^ 2) - 25) < 0.1, "one who shoots goes out to 25")
me = { tick = 20, x = to.x, y = to.y }
expect(ring.go(me, b, apart, all, "p10") == nil, "there, it stands")
expect(ring.go({ tick = 21, x = to.x - 4, y = to.y }, b, apart, all, "p10") == nil, "four yards off for a spell: not sent back")
b.x = 8
expect(ring.go({ tick = 24, x = to.x, y = to.y }, b, apart, all, "p10") == nil, "a few yards of her do not move us")
b.x = 20
expect(ring.go({ tick = 28, x = to.x, y = to.y }, b, apart, all, "p10") ~= nil, "twenty do")
memory.apart_ring, b.x = nil, 0
local stuck = { tick = 10, x = 5, y = 5 }
for t = 10, 200 do stuck.tick = t to = ring.go(stuck, b, apart, all, "p10") or to end
expect(math.abs(math.sqrt(to.x ^ 2 + to.y ^ 2) - 12.5) < 0.1, "a wall there: drawn in, to half at most", to.x)
if bad > 0 then error("failed: " .. bad) end
