-- One of us raises the dead: a paladin without Redemption is no reason to turn round (dungeon/ask.lua; Caldan's
-- five of residents, home from Auberdine on 29 Dec 2026). The healer's own lack still is.
local inc, bad = {}, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
wb = setmetatable({}, { __index = function() return function() end end })
local ask = include("ask")
-- Each: name, class, role, what it says it lacks to begin.
local function unfit(mates, lacks, class)
  memory = { heard = {} }
  local o = { time = 100, tick = 400, class = class or 1, guid = "1", party = {}, units = {} }
  local names = { "caldan" }
  for i, m in ipairs(mates) do
    o.party[i] = { name = m[1], guid = "g" .. i, unit = i }
    if m[2] then o.units[i] = { class = m[2] } end
    memory.heard[string.lower(m[1])] = { time = 100, role = m[3], start = m[4] }
    names[#names + 1] = string.lower(m[1])
  end
  return table.concat(ask.unfit(o, names, "caldan", "-", lacks or "-"), " ")
end
local got = unfit({ { "Calbel", 5, "healer", "t" }, { "Fenmir", 2, "dps", "tv" } })
expect(got == "", "the priest raises: the paladin's lack is no matter", got)
got = unfit({ { "Calbel", 5, "healer", "v" }, { "Fenmir", 2, "dps", "-" } })
expect(got == "calbel:v", "the healer without it: counts, though the paladin has it", got)
got = unfit({ { "Calbel", 11, "healer", "-" }, { "Fenmir", 2, "dps", "v" } })
expect(got == "fenmir:v", "a druid heals: nobody raises, so it counts", got)
got = unfit({ { "Calbel", 5, "healer", "v" }, { "Fenmir", 2, "dps", "v" } })
expect(got == "calbel:v fenmir:v", "neither has it: both count", got)
got = unfit({ { "Calbel", nil, "healer", "-" }, { "Fenmir", 2, "dps", "v" } })
expect(got == "fenmir:v", "the priest out of sight, its class unknown: as before", got)
got = unfit({ { "Calbel", 5, "healer", "-" } }, "v", 2)
expect(got == "", "we are the paladin ourselves: the same", got)
got = unfit({ { "Fenmir", 2, "dps", "v" } }, "-", 5)
expect(got == "", "we are the priest", got)
memory = { heard = "x" }
expect(pcall(ask.unfit, { time = 1, tick = 1, class = 2, party = { { name = "A", guid = "g" } } }, { "caldan" }, "caldan", "-", "-"), "memory of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
