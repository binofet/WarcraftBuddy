-- One memory for all the files a dungeon party runs: a name two of them write
-- is one value to both. (dungeon/quiet.lua kept a table in memory.quiet, where
-- party.lua keeps a time: every tick after a fight failed in all seven
-- parties, 2026-12-25, 21:36 to 21:53, every check green.)
-- A name written by a second file fails here until it stands in SHARED with
-- the kind of value all of them keep in it. Better: a name of the file's own.
-- Not seen: memory[key], and a write through another name for memory.
local SHARED = {
  unsaddled = { "tick: no mount called for thirty seconds after it", "class", "dungeon/saddle" },
  avoid = { "by guid, the tick until which it is passed over", "class", "dungeon/held_back" },
  changed = { "true, a tick, or a guid to mark; nil", "dungeon/asleep", "dungeon/hold", "dungeon/party" },
  charmed = { "guid; nil", "dungeon/hold", "dungeon/party" },
  charmed_at = { "tick; nil", "dungeon/hold", "dungeon/party" },
  charm_kept = { "guid; nil", "dungeon/hold", "dungeon/party" },
  channel = { "tick, one class each", "classes/mage", "classes/warlock" },
  chore = { "table: name, tries, walk", "dungeon/challenge", "dungeon/lever", "dungeon/party", "dungeon/round_of_ale" },
  cool = { "table by spell", "class", "combat" },
  dots = { "table", "class", "combat" },
  drew = { "tick", "dungeon/camp", "dungeon/party" },
  fails = { "table by spell", "class", "combat" },
  funding = { "table: guid, name", "dungeon/camp", "dungeon/party" },
  ground = { "table: x, y, z, map; nil", "dungeon/over_jump", "dungeon/party" },
  hand = { "table: a trade under way", "dungeon/camp", "water" },
  instance = { "key of instances.lua", "dungeon/chance", "dungeon/party" },
  ordered = { "key of instances.lua", "dungeon/chance", "dungeon/party" },
  pet_on = { "guid", "class", "classes/hunter", "dungeon/party" },
  petless = { "tick", "class", "dungeon/party" },
  pressed = { "tick", "class", "combat" },
  pressed_spell = { "spell id", "class", "combat" },
  progress = { "table: sig, time, n", "dungeon/party", "dungeon/whole" },
  resupply = { "nil from chance", "dungeon/chance", "dungeon/party" },
  ring = { "guid", "class", "combat" },
  rolls = { "list of offers", "combat", "dungeon/chance", "dungeon/party", "dungeon/ponder", "dungeon/room" },
  seek = { "nil from chance", "dungeon/chance", "dungeon/party" },
  seen = { "table by guid", "dungeon/field", "dungeon/party" },
  shy = { "table", "class", "dungeon/bystander", "dungeon/fend", "dungeon/party" },
  sight_until = { "tick", "dungeon/haul", "dungeon/party" },
  sleeper = { "guid", "dungeon/asleep", "dungeon/hold", "dungeon/party" },
  sleepless = { "table by guid", "dungeon/hold", "dungeon/party", "dungeon/uncharmed" },
  still = { "table: x, y, z, map, tick, said, placed; nil", "dungeon/chance", "dungeon/party" },
  still_wait = { "table: tick, said, placed; nil", "dungeon/chance", "dungeon/party" },
  stone = { "tick of the Healthstone; the party clears what it once kept there", "class", "dungeon/party" },
  stop = { "number of a stop", "dungeon/chance", "dungeon/party", "dungeon/stand_off" },
  swung = { "tick, one class each", "classes/hunter", "classes/warrior" },
  target = { "guid", "dungeon/asleep", "dungeon/party" },
  taunt_at = { "tick: the warrior's, or a pet's", "classes/warrior", "dungeon/party" },
  traded = { "tick", "classes/warlock", "dungeon/camp", "dungeon/party" },
  trail = { "list of places", "dungeon/field", "dungeon/party" },
  unshaped = { "tick we left a form", "class", "classes/druid" },
  waited = { "tick", "dungeon/ashore", "dungeon/burst", "dungeon/challenge", "dungeon/crossing", "dungeon/lever", "dungeon/mines", "dungeon/other", "dungeon/party", "dungeon/round_of_ale", "dungeon/saddle" },
  mount_pressed = { "tick our mount was pressed", "class", "dungeon/saddle" },
  waking = { "table: guid, at", "dungeon/asleep", "dungeon/party" },
  water_full = { "table: free, at", "dungeon/camp", "water" },
  water_got = { "tick", "dungeon/camp", "water" },
  water_tries = { "table: n, at", "dungeon/camp", "water" },
  water_wanted = { "tick", "dungeon/camp", "water" },
}

local function bare(text) return (string.gsub(string.gsub(text, "%-%-%[%[.-%]%]", ""), "%-%-[^\n]*", "")) end

-- The names of memory a text assigns, those in "memory.a, memory.b = 1, 2" too.
local function written(text)
  local out = {}
  for line in string.gmatch(bare(text), "[^\n]+") do
    local from = 1
    while true do
      local s, e, name = string.find(line, "memory%.([%a_][%w_]*)", from)
      if not s then break end
      from = e + 1
      local front, before = string.sub(line, s - 1, s - 1), string.match(string.sub(line, 1, s - 1), "(%S)%s*$")
      -- What stands before a target: no "=", "(" or "{" (that is a value), and
      -- before a comma only other targets.
      local head = string.sub(line, 1, s - 1)
      while before == "," do
        local cut = string.match(head, "^(.-)[%w_%.%[%]\"]+%s*,%s*$")
        if not cut then break end
        head, before = cut, string.match(cut, "(%S)%s*$")
      end
      local value = before == "=" or before == "(" or before == "{" or before == ","
      local rest = string.sub(line, e + 1)
      while true do
        local more = string.match(rest, "^%s*,%s*[%a_][%w_%.%[%]\"]*(.*)$")
        if not more then break end
        rest = more
      end
      if not value and not string.find(front, "[%w_%.]") and string.find(rest, "^%s*=[^=]") then out[name] = true end
    end
  end
  return out
end

local bad = 0
local function expect(ok, what) print(ok and "ok   " or "WRONG", what) if not ok then bad = bad + 1 end end
local function names(text) local l = {} for n in pairs(written(text)) do l[#l + 1] = n end table.sort(l) return table.concat(l, " ") end
expect(names("memory.a = 1") == "a", "one name")
expect(names("if x then memory.a, memory.b = nil, 2 end") == "a b", "two at once")
expect(names("q = { fight = memory.a, since = 3 }") == "", "a value in a table is no write")
expect(names("if memory.a == 2 then f(memory.b) end -- memory.c = 1") == "", "nor a question, nor a comment")
expect(names("memory.a.x = 1") == "", "nor a field of what is kept")

-- Every file party.lua includes, and those they include.
-- And the class files, loaded by a name put together (combat.lua): each runs
-- beside all the rest. (memory.stone, 2026-12-26: a hearthstone here, the
-- Healthstone's tick in the warlock's.)
local texts, order, queue = {}, {}, { "dungeon/party" }
for _, c in ipairs({ "druid", "hunter", "mage", "paladin", "priest", "rogue", "shaman", "warlock", "warrior" }) do queue[#queue + 1] = "classes/" .. c end
while #queue > 0 do
  local f = table.remove(queue)
  if not texts[f] then
    local text = source(BRAINS .. "/" .. f .. ".lua")
    texts[f], order[#order + 1] = text, f
    for n in string.gmatch(bare(text), 'include%(?%s*"([%w_/]+)"') do
      local beside = loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") and "dungeon/" .. n or n
      queue[#queue + 1] = beside
    end
  end
end
expect(#order > 40, "the party's files are found: " .. #order)
table.sort(order)
local by = {}
for _, f in ipairs(order) do
  for n in pairs(written(texts[f])) do by[n] = by[n] or {} table.insert(by[n], f) end
end
local shared = {}
for n, files in pairs(by) do if #files > 1 then shared[#shared + 1] = n end end
table.sort(shared)
expect(#shared > 20, "names shared are found: " .. #shared)
for _, n in ipairs(shared) do
  local known = {}
  for i, f in ipairs(SHARED[n] or {}) do if i > 1 then known[f] = true end end
  for _, f in ipairs(by[n]) do
    if not known[f] then
      expect(false, "memory." .. n .. " is written by " .. table.concat(by[n], ", ") .. ": give yours a name of its own, or name them all in SHARED " ..
             "(memory_names.lua) if all keep the same kind of value")
      break
    end
  end
end
if bad > 0 then error("failed: " .. bad) end
