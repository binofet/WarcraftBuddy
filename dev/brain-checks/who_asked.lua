-- "two goals in turn" says who asked for each (world/travel.lua, asker), also where the client cuts a long path short.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said
wb = setmetatable({ log = function(t) said[#said + 1] = t end, cooldown = function() return 1 end, kept = function() return {} end, xp = function() return 5 end, move_to = function() return true end },
                  { __index = function() return function() end end })
-- The two askers, each in a file of its own; every file under the name the client would give it.
local function play(folder, pace)
  local function load(path, text)
    local chunk, why = loadstring(text, "=" .. folder .. path)
    return assert(chunk, why)()
  end
  local inc = {}
  function include(n)
    if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
    return inc[n]
  end
  said, memory = {}, { travel = pace and { pace = pace } or nil }
  local travel = SOURCE and load("travel.lua", SOURCE) or include("travel")        -- (SOURCE: by hand only, the runner reads no text)
  local band = load("band.lua", "return function(travel, o, to)\n  local how = travel.to(o, to, 5)\n  return how\nend")
  local quest = load("quest.lua", "return function(travel, o, to)\n\n\n  local how = travel.to(o, to, 5)\n  return how\nend")
  for t = 1000, 1040 do
    local o = { tick = t, time = t / 4, guid = "0000000000000279", map = 0, x = t % 10, y = 0, z = 0, level = 26, race = 1, class = 1, health = 100, max_health = 100, moving = true, in_combat = false,
                units = {}, objects = {}, quests = {}, party = {}, items = {}, errands = {}, presses = {}, auras = {} }
    if t % 2 == 0 then band(travel, o, { map = 0, x = -260, y = -260, z = 0 }) else quest(travel, o, { map = 0, x = 158, y = 450, z = 0 }) end
  end
  for _, l in ipairs(said) do if l:find("two goals in turn", 1, true) then return l end end
  return ""
end
local l = play("/home/x/examples/brains/world/")
expect(l:find("band:2", 1, true) and l:find("quest:4", 1, true), "both askers named, file and line", l)
expect(l:find("band:2", 1, true) and l:find("band:2", 1, true) < (l:find("quest:4", 1, true) or 0), "the nearer, kept one first", l)
expect(not l:find("travel:", 1, true), "travel.lua itself is not named", l)
l = play("/home/somebody/dev/a-folder/a-lead/examples/brains/world/")
expect(l:find("(ba:2 ", 1, true) and l:find("(qu:4 ", 1, true), "a path the client cuts short: the lines all the same", l)
l = play("/home/x/examples/brains/world/", { map = 0, x = 0, y = 0, at = 990, xp = 5, n = 4, goals = { { x = -260, y = -260, n = 2 }, { x = 158, y = 450, n = 2, by = 7 } } })
expect(l:find("asked by and", 1, true) or l:find("asked by", 1, true), "goals kept by an older policy: said without names, no error", l)
if bad > 0 then error(bad .. " wrong") end
