-- raid/raid.lua loads with include looking only where the client looks
-- (src/brain/lua_brain.cpp): beside the policy, one folder up, two up. The
-- other checks look in more places: raid.lua passed them all and would not
-- load (24 Dec 2026).
local DIR, had, kept = BRAINS .. "/raid", {}, {}
function include(name)
  if kept[name] ~= nil then return kept[name] end
  for _, up in ipairs({ "/", "/../", "/../../" }) do
    local f, why = loadfile(DIR .. up .. name .. ".lua")
    if not f and why and not string.find(why, "cannot %a+ ") then error(why) end
    if f then
      had[#had + 1] = name
      local got = f()
      kept[name] = got == nil and true or got
      return kept[name]
    end
  end
  error("include: cannot read " .. DIR .. "/" .. name .. ".lua")
end
memory = {}
wb = setmetatable({ name = "Maldan", spellbook = function() return {} end, spell_count = function() return 0 end },
  { __index = function() return function() end end })
assert(loadfile(DIR .. "/raid.lua"))()
assert(decide and on_message and on_input, "raid.lua gives no decide")
assert(kept.field == kept["dungeon/field"], "two copies of dungeon/field")
print("ok   ", #had .. " modules")
