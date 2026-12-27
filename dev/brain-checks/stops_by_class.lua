-- bolt.lua finds what stops a cast by what the spell does. Tried here on every spell of
-- every class that interrupts or stuns, from the client's own tables (data/stops.lua, made
-- by dev/tools/gen_stops.py), and the whole of what it picks is written out: a stranger in
-- a list shows before it is loaded. (Grovel, which stuns its caster, went out unseen on
-- 2026-12-27; everybody knows it.)
local DATA = "dev/brain-checks/data/stops.lua"
local BOOKS = assert(loadfile(BRAINS .. "/../../" .. DATA) or loadfile(DATA), DATA)()
local WANT = {   -- interrupts first, then stuns; each by name in the order of the alphabet
  [1] = "Pummel, Shield Bash; Concussion Blow, Revenge Stun",
  [2] = "; Hammer of Justice, Repentance",
  [3] = "; Freezing Arrow Effect, Wyvern Sting",
  [4] = "Kick, Throwing Specialization; Cheap Shot, Gouge, Kidney Shot, Sap",
  [5] = "; Psychic Horror",
  [6] = "Mind Freeze; ",
  [7] = "Wind Shear; ",
  [8] = "Counterspell; Deep Freeze, Impact",
  [9] = "; ",
  [11] = "; Bash, Maim, Pounce",
}
local bad = 0
for class = 1, 11 do
  local book = BOOKS[class]
  if book then
    local by_id, inc = {}, {}
    for _, s in ipairs(book) do by_id[s.id] = s end
    memory, party = {}, {}
    wb = setmetatable({ spellbook = function() return book end, spell_count = function() return class * 100 end,
                        spell = function(id) return by_id[id] end }, { __index = function() return function() end end })
    function include(n)
      if inc[n] == nil then
        local f = loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua")
        inc[n] = assert(f, n)()
      end
      return inc[n]
    end
    local all, stuns = include("bolt").own()
    local first = {}
    for i = 1, #all - #stuns do first[i] = all[i] end
    local got = table.concat(first, ", ") .. "; " .. table.concat(stuns, ", ")
    local ok = got == WANT[class]
    print(ok and "ok" or "WRONG", "class " .. class .. " stops a cast with", got)
    if not ok then bad = bad + 1 end
  end
end
if bad > 0 then error(bad .. " wrong") end
