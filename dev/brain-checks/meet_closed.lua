-- One alone and wary does not walk to a partner who stands in ground closed to
-- it, unless it stands there too (world/band.lua, meet).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local board
wb = setmetatable({ name = "Tolsyn", log = function() end, post = function() end,
  posters = function() local out = {} for k in pairs(board) do out[#out + 1] = k end table.sort(out) return out end,
  posted = function(_, k) return board[k] end }, { __index = function() return function() end end })
memory = {}
local band, quest = include("band"), include("quest")
local went
local function meet(x, closed_at)
  memory = { life = { leave = { till = 9999 } } }
  local obs = { tick = 8, time = 5000, guid = "x", race = 1, map = 0, x = x, y = 0, z = 0, level = 39, party = {}, units = {}, quests = {} }
  if closed_at then quest.contest(obs, closed_at, 0, 1500, 5000) end
  went = nil
  band.meet(obs, function(_, p) went = p.name return "going" end)
  return went
end
local function at(x) return { map = 0, x = x, y = 0, z = 0, level = 39, time = 5000, side = "alliance" } end
board = { ardbel = at(1400) }
expect(meet(1600) == "ardbel", "nothing closed: to the partner 200 yd off", went)
expect(meet(1600, 0) == nil, "the partner in the ground we left, we out of it: not to it", went)
expect(meet(1200, 0) == "ardbel", "both in it: to it, to leave as two", went)
board = { ardbel = at(1450), ardzin = at(1850) }
expect(meet(1600, 0) == "ardzin", "another, farther but outside: to that one", went)
if bad > 0 then error(bad .. " wrong") end
