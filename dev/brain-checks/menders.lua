-- Enemies that mend their fellows (menders.lua; the Cathedral, 2026-12-26
-- 15:25 to 15:35: 27,000 of 35,000 damage mended by two Abbots, 25 Heals begun
-- and four stopped): learned by sight, and what stops a cast is kept for them.
local inc
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local Z = { 0, 0, 0 }
local function fact(name, effects, auras, cast, range) return { name = name, effects = effects or Z, auras = auras or Z, points = Z, targets = { 6, 0, 0 }, triggers = Z, cost = 0, cost_percent = 0,
  power_type = 0, cooldown = 0, cast_time = cast or 0, range = range or 30, range_friend = 40, range_min = 0, duration = 0 } end
local FACTS = { [118] = fact("Polymorph", { 6, 0, 0 }, { 5, 0, 0 }), [1766] = fact("Kick", { 68, 0, 0 }, nil, 0, 5), [2139] = fact("Counterspell", { 68, 0, 0 }), [6064] = fact("Heal", { 10, 0, 0 }, nil, 3), [8362] = fact("Renew", { 6, 0, 0 }, { 8, 0, 0 }, 1), [9672] = fact("Frostbolt", { 2, 0, 0 }, nil, 3) }
FACTS[118].mechanic, FACTS[6064].cost_percent = 17, 32
local AURAS, CLS = {}, 8
local said, cast, kept
local function start(k)
  inc, memory, said, cast, kept = { bars = false }, {}, {}, {}, k
  wb = setmetatable({ name = "Ragtok", log = function(s) said[#said + 1] = s end, keep = function(t) kept = t return true end, kept = function() return kept end,
    spell_count = function() return 1 end, spellbook = function() return { CLS == 4 and { id = 1766, name = "Kick", level = 24, passive = false } or { id = 2139, name = "Counterspell", level = 24, passive = false } } end,
    spell = function(i) return FACTS[i] end, cooldown = function() return 0 end, auras = function(g) return AURAS[g] or {} end, mounted = function() return false end,
    combo_points = function() return 0 end, items = function() return {} end, sight = function() return true end,
    cast = function(i, g) cast[#cast + 1] = i .. "@" .. tostring(g) return true end }, { __index = function() return none end })
end
local ABBOT, WIZ = "f1300010cf000092", "f1300010cc00009a"
local function foe(guid, entry, name, d, spell)
  return { guid = guid, entry = entry, name = name, kind = "creature", hostile = true, attackable = true, is_player = false, dead = false, health = 3000, max_health = 3540, x = d, y = 0, z = 0, distance = d,
           level = 39, unit_flags = 0x80000, casting_spell = spell or 0, cast_remaining = spell and 2 or 0, power = 100, max_power = 100, power_type = 0, target = "me", in_combat = true }
end
local function fight(units)
  local class = include("class")
  local o = { guid = "me", class = CLS, tick = 1000, time = 250, level = 36, health = 1100, max_health = 1100, power = 2000, max_power = 2000, power_type = 0, base_mana = 1000, x = 0, y = 0, z = 0,
              in_combat = true, moving = false, units = units, party = {}, items = {}, auras = {}, presses = {}, facing = 0 }
  class.fight(o, units[1])
  return table.concat(cast, " ")
end
local KNOWN = function() return { menders = { ["4303"] = { name = "Scarlet Abbot", spell = 6064 } } } end

start()
local m = include("menders")
expect(m.mends(6064) and m.mends(8362) and not m.mends(9672) and not m.mends(1) and not m.mends(nil), "a heal, a heal over time; not a bolt, not one without data")
m.see(foe(ABBOT, 4303, "Scarlet Abbot", 10, 6064)) m.see(foe(ABBOT, 4303, "Scarlet Abbot", 10, 6064)) m.see(foe(WIZ, 4300, "Scarlet Wizard", 10, 9672))
expect(m.known(4303) and not m.known(4300) and #said == 1 and kept.menders["4303"].name == "Scarlet Abbot" and kept.menders["4303"].spell == 6064, "seen mending: learned once, kept", #said .. " " .. tostring(said[1]))
start() kept = { menders = "x", callers = { 1 } }
m = include("menders") m.see(foe(ABBOT, 4303, "Scarlet Abbot", 10, 6064))
expect(m.known(4303) and kept.callers, "kept of another shape: no error, the rest of the file stays")

-- What burns our mana (Ethereal Darkcaster, the Mana-Tombs, 23:17:49): learned too, second to a mend.
FACTS[34931] = fact("Mana Burn", { 62, 0, 0 }, nil, 2000)
start() m = include("menders")
local DARK = "f13000479b00002b"
expect(m.burns(34931) and not m.burns(6064) and not m.mends(34931), "a Mana Burn burns, a Heal does not")
m.see(foe(DARK, 18331, "Ethereal Darkcaster", 10, 34931)) m.see(foe(DARK, 18331, "Ethereal Darkcaster", 10, 34931))
expect(m.rank(18331) == 1 and #said == 1 and said[1]:find("burns our mana", 1, true), "learned once, and said", table.concat(said, " | "))
m.see(foe(DARK, 18331, "Ethereal Darkcaster", 10, 6064))
expect(m.rank(18331) == 2, "seen mending as well: that counts", m.rank(18331))
m.see(foe(DARK, 18331, "Ethereal Darkcaster", 10, 34931))
expect(m.rank(18331) == 2, "and stays")
start(KNOWN()) expect(include("menders").rank(4303) == 2 and include("menders").rank(1) == 0, "kept by an older version: it mends")
start() expect(fight({ foe(WIZ, 4300, "Scarlet Wizard", 5, 9672), foe(DARK, 18331, "Ethereal Darkcaster", 20, 34931) }):find("2139@" .. DARK, 1, true), "a bolt nearer, a Mana Burn further off: the Burn is stopped", table.concat(cast, " "))
start() expect(fight({ foe(DARK, 18331, "Ethereal Darkcaster", 5, 34931), foe(ABBOT, 4303, "Scarlet Abbot", 20, 6064) }):find("2139@" .. ABBOT, 1, true), "a Burn nearer, a Heal further off: the Heal", table.concat(cast, " "))

start()
local c = fight({ foe(WIZ, 4300, "Scarlet Wizard", 5, 9672), foe(ABBOT, 4303, "Scarlet Abbot", 20, 6064) })
expect(c:find("2139@" .. ABBOT, 1, true), "a bolt nearer and a Heal further off: the Heal is stopped", c)
start(KNOWN())
c = fight({ foe(WIZ, 4300, "Scarlet Wizard", 5, 9672), foe(ABBOT, 4303, "Scarlet Abbot", 20) })
expect(not c:find("2139@", 1, true), "one that mends stands by: the button is kept for it", c)
start(KNOWN())
local away = foe(ABBOT, 4303, "Scarlet Abbot", 20) away.unit_flags = 0
c = fight({ foe(WIZ, 4300, "Scarlet Wizard", 5, 9672), away })
expect(c:find("2139@" .. WIZ, 1, true), "one not in the fight: the bolt is stopped as before", c)
start()
c = fight({ foe(WIZ, 4300, "Scarlet Wizard", 5, 9672) })
expect(c:find("2139@" .. WIZ, 1, true), "nobody who mends: as before", c)
-- Where the button is not withheld (Jaina's three, and one without mana).
local function abbot(d, spell) return foe(ABBOT, 4303, "Scarlet Abbot", d, spell) end
local function bolt(d) return foe(WIZ, 4300, "Scarlet Wizard", d, 9672) end
start(KNOWN()) AURAS = { [ABBOT] = { { spell = 118, harmful = true, remaining = 15, mine = true } } }
c = fight({ bolt(5), abbot(20) })
expect(c:find("2139@" .. WIZ, 1, true), "the one that mends is asleep: the bolt is stopped", c)
AURAS, CLS = {}, 4
start(KNOWN()) c = fight({ bolt(3), abbot(25) })
expect(c:find("1766@" .. WIZ, 1, true), "a Kick, and the one that mends 25 yards off: the bolt beside us is stopped", c)
start(KNOWN()) c = fight({ bolt(3), abbot(25, 6064) })
expect(c:find("1766@" .. WIZ, 1, true), "the same while it heals out of the Kick's reach", c)
start(KNOWN()) c = fight({ bolt(3), abbot(4, 6064) })
expect(c:find("1766@" .. ABBOT, 1, true), "both beside us: the Heal is kicked", c)
CLS = 8
start(KNOWN())
local p = foe("p9", 0, "Someone", 10, 9672) p.is_player, p.entry, p.kind, p.unit_class = true, 0, "player", 8
c = fight({ p, abbot(20) })
expect(c:find("2139@p9", 1, true), "an enemy player's cast is stopped, whoever mends", c)
start(KNOWN()) c = fight({ abbot(20, 9672) })
expect(not c:find("2139@", 1, true), "its own bolt: kept for its Heal", c)
start(KNOWN())
local dry = abbot(20) dry.power = 31
c = fight({ bolt(5), dry })
expect(c:find("2139@" .. WIZ, 1, true), "no mana left for its Heal: the bolt is stopped", c)
start({ menders = { ["4303"] = "Scarlet Abbot" } }) c = fight({ bolt(5), abbot(20) })
expect(not c:find("2139@", 1, true), "kept as a bare name: no error", c)
-- A boss kept aloof from (memory.aloof): his body adds to the reach, as in c.cast.
for _, n in ipairs({ { true, "a boss kept aloof from, 32 yards off: stopped" }, { false, "anybody else 32 yards off: out of reach" } }) do
  start() local boss = bolt(32) boss.reach = 3.7
  if n[1] then memory.aloof = { out = true, guid = WIZ } end
  c = fight({ boss })
  expect((c:find("2139@" .. WIZ, 1, true) ~= nil) == n[1], n[2], c)
end
if bad > 0 then error("failed: " .. bad) end
