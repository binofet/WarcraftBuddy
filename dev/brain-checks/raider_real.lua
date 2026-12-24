-- world/raider.lua with the real raid/raid.lua and world/resident.lua under it
-- (Uther, #584: the stand-in check never tried the real include names). The
-- harness's include is stood in for with its own search: beside the policy, one
-- folder up, two up. Every name any file of the raid's tree includes must come,
-- through raider.lua, to the very file it comes to when raid/raid.lua is the policy.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local none = function() end
wb = setmetatable({ name = "Sordan", log = none, services = function() return {} end, spellbook = function() return {} end,
                    spell_count = function() return 0 end, sellers = function() return {} end, spawns = function() return {} end },
                  { __index = function() return none end })

local function norm(path)                 -- "a/b/../c" -> "a/c"
  local parts = {}
  for part in string.gmatch(path, "[^/]+") do
    if part == ".." then parts[#parts] = nil else parts[#parts + 1] = part end
  end
  return (string.sub(path, 1, 1) == "/" and "/" or "") .. table.concat(parts, "/")
end
local function find(dir, name)            -- As l_include does, from a policy in `dir`. (The runner has no io.)
  for _, up in ipairs({ "", "../", "../../" }) do
    local path = BRAINS .. "/" .. dir .. "/" .. up .. name .. ".lua"
    if loadfile(path) then return norm(path) end
  end
end

local inc, file_of = {}, {}
function include(name)
  if inc[name] == nil then
    local path = find("world", name)
    if not path then error("include: cannot read " .. name .. ".lua", 0) end
    file_of[name] = path
    inc[name] = assert(loadfile(path))() or true
  end
  return inc[name]
end

memory = nil
local ok, err = pcall(assert(loadfile(BRAINS .. "/world/raider.lua")))
expect(ok, "raider.lua loads with the real raid.lua and resident.lua under it", err)
if not ok then error("1 wrong") end

-- Every name the raid half asked for while loading, and every name written in an
-- include("...") anywhere in its tree (read on 24 Dec; some are asked for only
-- later, inside a function).
local LATER = { "bars", "class", "combat", "data", "dispel", "dungeon/camp", "dungeon/field", "dungeon/instances", "field", "gift", "petfood", "raid/allies", "raid/blood", "raid/buffs", "raid/mend", "raid/orb", "raid/ruins", "raid/tank", "raise", "talents", "tank", "training_order", "water" }
local seen, wrong, n = {}, {}, 0
for name in pairs(raider_base.raid_asked) do seen[name] = true end
for _, name in ipairs(LATER) do seen[name] = true end
for name in pairs(seen) do
  n = n + 1
  local as_policy = find("raid", name)
  local got, why = pcall(raider_base.raid_include, name)
  local mapped
  for mapped_name, path in pairs(file_of) do
    if path == as_policy and (mapped_name == "raid/" .. name or mapped_name == "brains/" .. name) then mapped = mapped_name end
  end
  if not as_policy or not got or not mapped then wrong[#wrong + 1] = name .. " (from raid/: " .. tostring(as_policy) .. (got and "" or ", " .. tostring(why)) .. ")" end
end
expect(#wrong == 0, "each of the raid half's " .. n .. " include names comes to the same file as from raid/", table.concat(wrong, "; "))

-- And none of them is a module instance life holds.
local shared = {}
for name in pairs(seen) do
  local ok2, m = pcall(raider_base.raid_include, name)
  if ok2 and type(m) == "table" and inc[name] == m and not string.find(name, "^raid/") then shared[#shared + 1] = name end
end
expect(#shared == 0, "no module instance is held by both halves", table.concat(shared, ", "))

if bad > 0 then error(bad .. " wrong") end
