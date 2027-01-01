-- The fight is over and a wound of it still kills one of ours: the healer heals
-- before it drinks (dungeon/afterburn.lua; Ghaz'an's Acid Breath, the Underbog,
-- 2026-12-26 17:14:12: 947 every three seconds, the healer drinking, the tank dead).
local bad, inc = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local HEAL = { id = 25314, name = "Greater Heal", level = 60, passive = false }
-- The tank at 3,705 of 6,493, struck for `hit` each `gap` seconds while the wound lasts.
local function run(opt)
  for k in pairs(inc) do inc[k] = nil end
  memory = opt.mem or {}
  local hp, said, heals, drank, cast = opt.hp or 3705, {}, 0, nil, nil
  local W = { left = opt.left or 17, sits = opt.sits }
  local book = opt.book or { HEAL }
  wb = setmetatable({ name = "Oulmir", log = function(t) said[#said + 1] = t end, keep = function() return true end,
    spellbook = function() return book end, spell_count = function() return #book end, cooldown = function() return 0 end,
    spell = function(id)
      if id == (opt.spell or 34268) then return { name = "Acid Breath", auras = { opt.kind or 3, 0, 0 }, effects = { 6, 2, 0 }, points = { opt.says or 20, 200, 0 }, periods = opt.told and { 3, 0, 0 } or nil } end
      if id == 22734 then return { name = "Drink", auras = { 85, 0, 0 }, effects = { 6, 0, 0 }, points = { 100, 0, 0 }, cost = 0, cost_percent = 0 } end
      return { name = "Greater Heal", cost = opt.cost or 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 3, range = 40, range_min = 0, range_friend = 40, effects = { 10, 0, 0 },
               points = { 2500, 0, 0 }, auras = { 0, 0, 0 }, targets = { 21, 0, 0 } }
    end,
    auras = function(g)
      if g == "T" and W.left > 0 then return { { spell = opt.spell or 34268, harmful = not opt.good, remaining = W.left, stacks = 5 } } end
      if g == "me" and W.sits then return { { spell = 22734, harmful = false, remaining = 20 } } end
      return {} end,
    stand = function() W.sits, W.stood = nil, true end,
    sight = function() return not opt.hidden end, items = function() return { { guid = "W", entry = 1, count = 20, use_spell = 22734 } } end,
    item = function() return { class = 0, subclass = 5, use_spell = 22734, required_level = 1, name = "Water" } end,
    use_item = function() drank = drank or W.t end,
    cast = function(id, g) if g == "T" and not cast and not W.sits then cast = W.t + 2.5 end return 1 end,
  }, { __index = function() return function() end end })
  local camp = include("camp")
  local quick = 0
  include("class").support = function() quick = quick + 1 hp = hp + 1500 return true end   -- the shield: no cast time
  local most = opt.shape and 7313 or 6493
  for i = 1, 80 do
    W.t = 100 + i / 4
    W.left = math.max(0, W.left - 0.25)
    if W.left > 0 and i % (4 * (opt.gap or 3)) == 2 then hp = hp - (opt.hit or 947) end
    if opt.once and i == 6 then hp = hp - opt.once end
    if opt.shape and i == 6 then hp, most = hp - 820, 6493 end
    if cast and W.t >= cast then hp, heals, cast = math.min(most, hp + 2500), heals + 1, nil end
    if hp <= 0 then break end
    local o = { tick = 1000 + i, time = W.t, guid = "me", class = 5, level = 64, x = 0, y = 0, z = 0, health = 5000, max_health = 5315, power = 1700, max_power = 6578, base_mana = 2500,
                power_type = 0, in_combat = opt.fight or false, moving = false, dead = false, ghost = false, units = {}, auras = {}, presses = {}, items = {}, free_slots = 9,
                casting_spell = cast and 25314 or nil,
                party = { { guid = "T", name = "Ouldan", in_view = true, dead = false, distance = opt.far or 7, health = hp, max_health = most } } }
    camp.consume(o, true)
  end
  return { hp = hp, heals = heals, drank = drank, said = table.concat(said, " | "), n = #said, quick = quick }
end
local function show(r) return string.format("health %d, heals %d, drank %s | %s", r.hp, r.heals, tostring(r.drank), r.said) end
local r = run({})
expect(r.hp > 0 and r.heals > 0, "the wound still kills the tank: healed, alive at its end", show(r))
expect(r.n == 1, "said once", show(r))
r = run({ sits = true })
expect(r.hp > 0 and r.heals > 0, "sitting at the drink already: up, and healed", show(r))
r = run({ told = true })
expect(r.hp > 0 and r.heals > 0, "the time between two strikes told by the client: as well", show(r))
r = run({ hit = 40 })
expect(r.heals == 0 and r.drank ~= nil, "a small wound: the drink first, as before", show(r))
r = run({ kind = 8, hit = 0 })
expect(r.heals == 0 and r.drank ~= nil, "no such wound: the drink", show(r))
r = run({ far = 60 })
expect(r.heals == 0 and r.drank ~= nil, "out of our heals' reach: the drink", show(r))
r = run({ hidden = true })
expect(r.heals == 0, "out of sight: no heal into a wall", show(r))
r = run({ cost = 9000 })
expect(r.drank ~= nil, "no mana for any heal: the drink", show(r))
r = run({ book = {} })
expect(r.heals == 0 and r.drank ~= nil, "no healer: the drink", show(r))
r = run({ mem = { afterburn = 7 } })
expect(r.hp > 0 and r.heals > 0, "memory of another shape: no error", show(r))
r = run({ mem = { afterburn = { T = 7 } } })
expect(r.hp > 0 and r.heals > 0, "nor within it", show(r))
r = run({ hp = 916, hit = 750, says = 750, left = 4, gap = 2 })
expect(r.hp > 0 and r.quick > 0, "dead before a slow heal lands, no strike seen yet: what the class does for the nearly dead", show(r) .. " quick " .. r.quick)
r = run({ told = true })
expect(r.hp > 0 and r.quick == 0, "time enough for the slow heal: that one", r.quick)
-- A druid tank out of bear form: 820 health less and as much less at most, no strike
-- (Nordan, the Lower Spire, 2026-12-28 01:22:04: healed at full health for five minutes).
r = run({ shape = true, hp = 7313, hit = 0, left = 299 })
expect(r.heals == 0 and r.drank ~= nil, "out of bear form at full health: the drink", show(r))
r = run({ shape = true, hp = 5000, hit = 0, left = 299 })
expect(r.heals == 1 and r.drank ~= nil, "hurt as well, and by the data alone it would die: one heal, then the drink", show(r))
r = run({ hp = 6493, hit = 0, once = 820, left = 299 })
expect(r.heals == 1 and r.drank ~= nil, "one strike and none after it: healed to the full, then the drink", show(r))
-- Curse of the Firebrand: 657 once a minute, and this client does not tell the minute
-- (Nortok, the Lower Spire, 2026-12-28 01:30:42: "197100 still to come").
r = run({ spell = 16071, says = 657, hit = 0, left = 300, hp = 4000 })
expect(r.heals == 0 and r.drank ~= nil, "a strike a minute, five at most: no danger, the drink", show(r))
r = run({ spell = 16071, says = 657, hit = 0, left = 300, hp = 3000 })
expect(r.heals == 1 and r.drank ~= nil, "at 3,000 those five would kill: one heal, then the drink", show(r))
r = run({ says = 100, hit = 0, left = 40, hp = 1000 })
expect(r.heals == 1 and r.drank ~= nil, "a time not known and no strike in two seconds: not one a second, one heal and the drink", show(r))
if bad > 0 then error("failed: " .. bad) end
