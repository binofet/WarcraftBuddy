-- Zul'Gurub's coins and bijous handed in: whole sets to the one who takes them, bijous at the altar, one at a time.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bag, said, given, burnt, me, takes, answers, blocked = {}, {}, {}, 0, nil, true, {}, false
memory = {}
local function list()
  local l = {}
  for entry, n in pairs(bag) do if n > 0 then l[#l + 1] = { entry = entry, count = n, guid = "i" .. entry } end end
  table.sort(l, function(a, b) return a.entry < b.entry end)
  return l
end
local SETS = { [8195] = 19698, [8238] = 19701, [8239] = 19704 }
wb = setmetatable({
  items = list,
  log = function(s) said[#said + 1] = s end,
  mounted = function() return false end,
  stop = function() me.moving = false end,
  move_to = function(x, y) if not blocked then me.to = { x = x, y = y } me.moving = true end return true end,
  quest_turn_in = function(guid, quest)
    given[#given + 1] = quest
    answers[#answers + 1] = { at = me.tick + 6, quest = quest }      -- the answer takes a second and a half
    return guid == "vin"
  end,
  use_item = function(guid)
    local e = tonumber(string.sub(guid, 2))
    if takes and (me.x + 11809.9) ^ 2 + (me.y - 1367) ^ 2 < 25 then bag[e] = bag[e] - 1 burnt = burnt + 1 end
    return true
  end,
}, { __index = function() return function() end end })
local bad = false
local function expect(ok, what, got) bad = bad or not ok print(ok and "ok   " or "WRONG", what, ok and "" or got) end
local coins = include("raid/coins")
local function play(things, more)
  bag, said, given, burnt, answers, memory = things, {}, {}, 0, {}, {}
  me = { tick = 0, map = 0, x = -11850, y = 1280, z = 1, free_slots = 3, moving = false, in_combat = false, presses = {} }
  for k, v in pairs(more or {}) do me[k] = v end
  assert(coins.order("handin"))
  for tick = 1, 2000 do
    me.tick = tick
    if me.moving and me.to then
      local dx, dy = me.to.x - me.x, me.to.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 2 then me.moving = false else me.x, me.y = me.x + dx / d * 1.75, me.y + dy / d * 1.75 end
    end
    me.errands, me.units = {}, {}
    if (me.x + 11842.3) ^ 2 + (me.y - 1295.5) ^ 2 < 900 and not (more or {}).gone then me.units[1] = { entry = 15070, guid = "vin" } end
    for i = #answers, 1, -1 do
      if tick >= answers[i].at then
        local a = SETS[answers[i].quest]
        if takes then for e = a, a + 2 do bag[e] = bag[e] - 1 end bag[19858] = (bag[19858] or 0) + 1 end
        table.remove(answers, i)
      else me.errands[1] = { stage = "sent" } end
    end
    local seen = {}      -- a new observation each tick, as the client gives
    for k, v in pairs(me) do seen[k] = v end
    if not coins.run(seen) and not memory.handin then return tick end
  end
end
play({ [19698] = 3, [19699] = 2, [19700] = 5, [19701] = 1, [19702] = 0, [19704] = 1, [19705] = 1, [19706] = 1, [19707] = 2, [19715] = 1, [2589] = 7 })
expect(table.concat(given, " ") == "8195 8195 8239", "whole sets only, each asked once", table.concat(given, " "))
expect(burnt == 3 and bag[2589] == 7, "every bijou at the altar, nothing else", burnt)
expect(string.find(said[#said], "nothing more to give: 9 coins and 3 bijous given, 5 and 0 left, 3 tokens", 1, true), "and what came of it is said", said[#said])
play({ [19698] = 1, [19699] = 4 })
expect(#given == 0 and string.find(said[#said], "nothing more", 1, true), "no whole set, no bijou: over at once", said[#said])
takes = false
play({ [19698] = 2, [19699] = 2, [19700] = 2 })
expect(#given == 2 and string.find(said[#said], "did not take them", 1, true), "refused: asked once more, then over", #given .. " " .. said[#said])
play({ [19710] = 2 })
expect(string.find(said[#said], "the altar did not take it: 0 coins and 0 bijous given, 0 and 2 left", 1, true), "the altar too", said[#said])
takes = true
play({ [19698] = 1, [19699] = 1, [19700] = 1 }, { gone = true })
expect(string.find(said[#said], "Vinchaxa is not here", 1, true), "he is not there", said[#said])
play({ [19710] = 1 }, { map = 1 })
expect(string.find(said[#said], "not on the isle's map", 1, true), "elsewhere it is not begun", said[#said])
blocked = true
play({ [19710] = 1 })
expect(string.find(said[#said], "no way to the Altar of Zanza", 1, true), "no way there: over", said[#said])
memory.handin = {}
expect(not coins.run({ tick = 1, map = 0, x = 0, y = 0, in_combat = true }) and memory.handin, "nothing in a fight, and it waits")
assert(not bad, "raid_coins failed")
