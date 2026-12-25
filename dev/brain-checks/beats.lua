-- Kinds of creature that walk a beat (dungeon/field.lua, M.track and
-- M.patrols): learned at peace, kept over a restart, not where the same kind
-- also stands.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local kept
wb = setmetatable({ keep = function(k) kept = k return true end, kept = function() return kept end }, { __index = function() return function() end end })
memory = {}
local field = assert(loadfile(BRAINS .. "/dungeon/field.lua"))()
local function mob(guid, x, extra)
  local u = { guid = guid, entry = 17306, name = "Watchkeeper Gargolmar", hostile = true, dead = false, is_player = false, unit_flags = 0, level = 62,
              x = x, y = 0, z = 0, distance = 30, moving = true, health = 100, max_health = 100, target = nil }
  for k, v in pairs(extra or {}) do u[k] = v end
  return u
end
local function see(from, to, at, extra, more)
  for sec = from, to do
    local o = { guid = "01", time = sec, tick = sec * 4, x = 0, y = 0, z = 0, party = {}, in_combat = false, units = { mob("b", at(sec), extra) } }
    for k, v in pairs(more or {}) do o[k] = v end
    field.track(o)
  end
end
local function walk(sec) return 40 + (sec % 30) end
local function stand() return 40 end
local NEW = mob("new", 40)
local function fresh() memory = {} end

kept = { own_bars = 7 }
see(1, 5, walk) expect(not field.patrols(NEW), "five yards of walking: not yet")
see(6, 20, walk) expect(field.patrols(NEW), "one walks its beat: another of its kind is known for a walker at first sight")
expect(kept.own_bars == 7 and kept.beats["17306"] == "walks", "kept, what else is kept left alone")
fresh() expect(field.patrols(NEW), "known after a restart")
see(1, 20, walk) see(21, 120, stand) expect(field.patrols(NEW), "it halts on its beat: still a walker")
see(400, 470, stand, { guid = "c" }) expect(not field.patrols(NEW), "another of the kind stands a minute: told one by one again")
see(471, 500, walk) expect(not field.patrols(NEW), "and stays so, however many walk")
local function not_learned(what, extra, more) kept = nil fresh() see(1, 29, walk, extra, more) expect(not field.patrols(NEW), what) end
not_learned("one that runs at somebody: no beat", { target = "0A" })
not_learned("in a fight of ours: no beat", nil, { in_combat = true })
kept = nil fresh() see(1, 80, stand, { target = "0A" }) expect(not (kept and kept.beats), "one that fights on the spot: does not stand at peace")
for _, shape in ipairs({ 3, "x", { ["17306"] = 9, q = "walks" } }) do
  kept = { beats = shape } memory = { beats = shape ~= 3 and "y" or 4, seen = { b = { x = 1, y = 1, z = 0, far = 0, tick = 1, calm = shape } } }
  local ok, e = pcall(function() see(1, 20, walk) return field.patrols(NEW) end)
  expect(ok, "memory of another shape: no error", e)
end
if bad > 0 then error("failed: " .. bad) end
