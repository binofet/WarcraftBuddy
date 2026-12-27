-- A swarm fills the list of twenty-four: those who stand idle beyond it are counted where the
-- tank asks who stands by one of them, and are in no list to pull from. (Stratholme,
-- 2026-12-27 04:54:18: thirty Plagued Maggots; Vendan 83 yards from the anchor, into the street's packs.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function look(shown, packs)
  memory = {}
  local all, units = {}, {}
  local function put(guid, x, fights, entry)
    local u = { guid = guid, entry = entry, name = "it", level = 55, health = 100, max_health = 100, hostile = true, dead = false, is_player = false,
                x = x, y = 0, z = 0, distance = x, target = fights and "tank" or nil, unit_flags = fights and 0x80000 or 0, in_combat = fights }
    all[#all + 1] = u
    if #units < 24 then u.in_combat = nil units[#units + 1] = u end
  end
  for i = 1, shown do put("m" .. i, i, true, 10536) end
  put("far", 45, true, 10536)
  for i = 1, packs do put("p" .. i, 50 + i, false, 10391) end
  wb = setmetatable({ foes = function()
    local l = {}
    for i, u in ipairs(all) do l[i] = u if i <= #units then l[i] = setmetatable({ in_combat = u.unit_flags ~= 0 }, { __index = u }) end end
    return l
  end }, { __index = function() return function() end end })
  local obs = { tick = 1, time = 1, guid = "tank", level = 60, x = 0, y = 0, z = 0, units = units, party = {} }
  local f = include("field")
  f.crowded(obs, function() end)
  local foes = {}
  for _, u in ipairs(obs.units) do if u.unit_flags ~= 0 then foes[#foes + 1] = u end end
  return obs, foes, f
end
local obs, foes, f = look(26, 7)
local _, risky = f.come(obs, foes, { x = 0, y = 0, z = 0 }, 16)
expect(risky == 7, "one 45 yards off, seven idle beside it beyond the list: counted", risky)
expect(#f.others(obs, foes) == 7, "and among those not in the fight", #f.others(obs, foes))
local pulled = false
for _, u in ipairs(obs.units) do if u.guid:sub(1, 1) == "p" then pulled = true end end
expect(not pulled, "in the list to pull from: none of them")
local at_hand, left = include("wake").leave(obs, foes)
local far = false
for _, u in ipairs(at_hand) do if u.guid == "far" then far = true end end
expect(left and not far, "the tank does not go to that one", left and left.guid)
obs, foes = look(26, 0)
_, risky = f.come(obs, foes, { x = 0, y = 0, z = 0 }, 16)
expect(risky == 0 and #f.others(obs, foes) == 0, "nobody idle there: none", risky)
obs, foes = look(3, 7)
_, risky = f.come(obs, foes, { x = 0, y = 0, z = 0 }, 16)
expect(risky == 7 and not obs.beyond, "a list not full: as before", risky)
if bad > 0 then error("failed: " .. bad) end
