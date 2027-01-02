-- What a raid puts on before it fights: the group buffs of priests, druids and
-- mages, the paladins' blessings split by class, a flask each, a potion
-- against fire; and the potions drunk in a boss fight.
--
--   buffs.run(obs)            out of a fight: true when it pressed or drank
--   buffs.lacking(obs)        the part of those in view who lack a buff that is to be had, 0 .. 1
--   buffs.missing(obs)        in words, how many lack which
--   buffs.fight(obs, holder, last, part)  at a boss: true when it drank
--   buffs.elixir(obs)         who has no flask: one battle and one guardian elixir; true when it drank
--   buffs.shadow(obs)         the potion against shadow
--   buffs.low(obs)            what this one's group buff uses up, or a hunter shoots, when few are left: name, count
local camp = include("dungeon/camp")
local allies = include("raid/allies")
local M = {}

local GROUP = {
  [5] = { "Prayer of Fortitude", "Power Word: Fortitude" },
  [11] = { "Gift of the Wild", "Mark of the Wild" },
  [8] = { "Arcane Brilliance", "Arcane Intellect", mana = true },
}
local KINGS, MIGHT, WISDOM = "Greater Blessing of Kings", "Greater Blessing of Might", "Greater Blessing of Wisdom"
local PLAIN = { [KINGS] = "Blessing of Kings", [MIGHT] = "Blessing of Might", [WISDOM] = "Blessing of Wisdom" }
local BLOWS = { [1] = true, [3] = true, [4] = true }      -- warriors, hunters, rogues
local FLASKS = { { 13510, "Flask of the Titans" }, { 13511, "Distilled Wisdom" }, { 13512, "Supreme Power" } }
-- A flask counts as both a battle and a guardian elixir (Spell.dbc 17626 to 17628, their own words): an elixir after it
-- takes it off. So elixirs are for those who have none, one of each sort: of the Mongoose before of the Giants.
local ELIXIRS = { blows = { { 13452, 17538 }, { 9206, 11405 } }, spells = { { 13454, 17539 } }, guard = { { 13445, 11348 } } }
local SHADOW, RUNE = { 13459, 17548 }, 20520      -- 17548 bears the name of the priests' prayer: told by its number
-- An hour on the weapon (Spell.dbc 25122, 25123, 22756): oils for who casts, a stone for who strikes; rogues have poisons.
local COATS = { 20749, 20748, 18262 }
local FIRE, HEALTH, MANA, STONE = { 13457, "Fire Protection" }, 13446, 13444, { 13455, "Greater Stoneshield" }
M.paladins = {}      -- by name, in order: Kings on all; Might; Wisdom

-- What the group buff of a class uses up. A blessing refused for want of it
-- went unseen for seven tries at a boss.
local USES = {
  [4] = { 5140, "Flash Powder" },      -- for Vanish; none of the raid's five rogues had any before 27 Dec
  [2] = { 21177, "Symbol of Kings" }, [5] = { 17029, "Sacred Candle" },
  [8] = { 17020, "Arcane Powder" }, [11] = { 17026, "Wild Thornroot" },
}
local FEW = 10
local DARK = "Prayer of Shadow Protection"

local function class_of(m) return m.class or 0 end
local function has(guid, ...)
  for _, a in ipairs(wb.auras(guid) or {}) do
    local f = wb.spell(a.spell)
    for _, n in ipairs({ ... }) do if f and f.name == n then return true end end
  end
  return false
end
local function people(obs, yards)
  local list = { obs }
  for _, m in ipairs(allies.list(obs, yards)) do if not m.dead and (m.health or 0) > 1 then list[#list + 1] = m end end
  return list
end

-- Which buff goes on `m` from this one, or nil.
local function wanted(obs, m)
  local g = GROUP[obs.class]
  if g then
    if g.mana and BLOWS[class_of(m)] then return nil end
    if has(m.guid, g[1], g[2]) then
      -- Where they breathe shadow, that prayer as well: 60 against it (Spell.dbc 27683). His breath was the last blow of
      -- most who died in ten tries at Nefarian, one priest knew the prayer, and nothing asked for it (31 Dec).
      if obs.class == 5 and memory.dark and camp.known(DARK) and not has(m.guid, DARK) and select(2, M.low(obs)) ~= 0 then return DARK end
      return nil
    end
    -- Without the reagent left the single one, which needs none: both priests of a half had no
    -- Sacred Candle, five stood without Fortitude and the raid waited seven minutes (25 Dec 03:20).
    local _, left = M.low(obs)
    if left == 0 and camp.known(g[2]) then return g[2] end
    return camp.known(g[1]) and g[1] or g[2]
  end
  if obs.class ~= 2 then return nil end
  -- Without a symbol left the plain one, which needs none: five stood without
  -- Kings and the raid waited four minutes at the door (24 Dec 12:14).
  local function mine(name)
    if has(m.guid, name, PLAIN[name]) then return nil end
    local _, left = M.low(obs)
    return left == 0 and camp.known(PLAIN[name]) and PLAIN[name] or name
  end
  local place = 0
  for i, n in ipairs(M.paladins) do if n == string.lower(wb.name) then place = i end end
  if place == 1 then return mine(KINGS) end
  if place == 2 and BLOWS[class_of(m)] then return not has(m.guid, "Battle Shout") and mine(MIGHT) or nil end
  if place == 3 and not BLOWS[class_of(m)] then return mine(WISDOM) end
end

-- Which casts were refused, and why: once a minute each, in the log.
local function complain(obs)
  memory.buff_told = memory.buff_told or {}
  for _, p in ipairs(obs.presses or {}) do
    if p.stage == "failed" and p.age and p.age < 1 then
      local f = wb.spell(p.spell)
      local n = f and f.name
      if n and (string.find(n, "^Prayer of") or string.find(n, "^Gift of") or string.find(n, "^Arcane Bril") or string.find(n, "^Greater Blessing")) then
        local key = n .. tostring(p.reason)
        local at = memory.buff_told[key]
        if not at or obs.tick < at or obs.tick - at > 240 then
          memory.buff_told[key] = obs.tick
          wb.log(string.format("BUFF %s refused: %s %s", n, tostring(p.reason), tostring(p.reason_name or "")))
        end
      end
    end
  end
end

-- What a hunter can shoot: only what fits the weapon counts, bullets for a gun,
-- arrows for a bow. Eight hundred of the other kind hid that there were none
-- (24 Dec 08:33, before a boss).
local AMMO, GUN, BULLET = 400, 3, 3
local function shots(obs)
  local gun
  for _, item in ipairs(camp.holdings(obs)) do
    local f = item.worn and item.slot == 17 and wb.item(item.entry)
    if f then gun = f.subclass == GUN end
  end
  if gun == nil then return nil end
  local n = 0
  for _, item in ipairs(camp.holdings(obs)) do
    local f = not item.worn and wb.item(item.entry)
    if f and f.class == 6 and (f.subclass == BULLET) == gun and (f.required_level or 0) <= obs.level then n = n + (item.count or 1) end
  end
  if n < AMMO then return gun and "bullets" or "arrows", n end
end

function M.low(obs)
  if obs.class == 3 then return shots(obs) end
  local use = USES[obs.class]
  if not use then return nil end
  local n = M.held(obs, use[1])
  if n < FEW then return use[2], n end
end

function M.held(obs, entry)
  local n = 0
  for _, item in ipairs(camp.holdings(obs)) do if item.entry == entry then n = n + (item.count or 1) end end
  return n
end

-- Everybody but a hunter asks aloud at half of the last filling, or below ten, while there are some; once,
-- until there are more again. Only the nothing was said aloud: a mage went from nine to none in twenty-eight
-- minutes, and one round of blessings took a paladin's last nine (27 Dec 03:02 to 04:00).
local function half_gone(obs)
  local use = obs.class ~= 3 and USES[obs.class]
  if not use then return end
  local n, f = M.held(obs, use[1]), memory.reagent_fill
  if type(f) ~= "table" or n > f.last then f = { full = n } memory.reagent_fill = f end
  f.last = n
  if n > 0 and not f.told and (n * 2 <= f.full or n < FEW) and M.few then f.told = true M.few(use[2], n) end
end

-- Said once a minute for as long as it lasts.
local function warn(obs)
  local at = memory.reagents_told
  if at and obs.tick >= at and obs.tick - at < 240 then return end
  if not memory.half_seen or obs.tick < memory.half_seen or obs.tick - memory.half_seen >= 240 then
    memory.half_seen = obs.tick
    half_gone(obs)
  end
  local name, n = M.low(obs)
  if not name then memory.few_told = nil return end
  memory.reagents_told = obs.tick
  wb.log(string.format("REAGENTS restock: %s %d", name, n))
  if n == 0 and M.out then M.out(name) end      -- none at all: whoever leads says it aloud
  -- A hunter's are asked for aloud while there are some: two shot from 701 and 396 to nothing between
  -- 23:19 and 00:01 (26 Dec), and only the nothing was said aloud. The most one try took that night:
  -- 153 in 128 s (Mar'li), so AMMO is two tries and a half. Once, until there are more again.
  if obs.class == 3 and n > 0 and M.few and not memory.few_told then memory.few_told = true M.few(name, n) end
end

local function drink(obs, entry, wait)
  memory.drunk = memory.drunk or {}
  local at = memory.drunk[entry]
  if at and obs.tick >= at and obs.tick - at < wait then return false end
  for _, item in ipairs(camp.holdings(obs)) do
    if item.entry == entry then
      memory.drunk[entry] = obs.tick
      wb.use_item(item.guid)
      return true
    end
  end
  return false
end

-- The one we asked for last was refused for want of sight: over to them, ten
-- seconds at most, asking again on the way. Three stood behind the wall of the
-- entrance and Kings was asked for from one spot, until somebody outside walked
-- the paladin over (Zul'Gurub, 24 Dec 08:24).
local function come_to(obs)
  local last = memory.buff_last
  if not last then return false end
  if obs.tick < last.tick or obs.tick - last.tick > 40 then memory.buff_last = nil return false end
  if not last.blind then
    for _, p in ipairs(obs.presses or {}) do
      local f = p.stage == "failed" and p.reason == 47 and (p.age or 9) < 2 and wb.spell(p.spell)
      if f and f.name == last.buff then last.blind, last.tick = true, obs.tick end
    end
    if not last.blind then return false end
  end
  for _, m in ipairs(people(obs, 40)) do
    if m.guid == last.guid and m.guid ~= obs.guid and wanted(obs, m) == last.buff then
      if not camp.press(obs, last.buff, m.guid) and obs.tick % 4 == 0 then wb.approach(m.guid, 3) end
      return true
    end
  end
  memory.buff_last = nil
  wb.stop()
  return false
end

function M.flask(obs) return has(obs.guid, FLASKS[1][2], FLASKS[2][2], FLASKS[3][2]) end
local function under(obs, spell)
  for _, a in ipairs(wb.auras(obs.guid) or {}) do if a.spell == spell then return true end end
  return false
end
-- The class's own hour of all it has (class.lua) drinks a battle elixir too: not over a flask.
function M.elixir(obs)
  if obs.dead or obs.ghost then return false end
  if M.flask(obs) then
    if type(memory.burn) == "table" then memory.burn.elixir = true end
    return false
  end
  local sorts = { BLOWS[obs.class] and "blows" or obs.class ~= 2 and "spells" or nil, "guard" }
  for _, sort in pairs(sorts) do
    local on = false
    for _, e in ipairs(ELIXIRS[sort]) do on = on or under(obs, e[2]) end
    for _, e in ipairs(on and {} or ELIXIRS[sort]) do if drink(obs, e[1], 40) then wb.log("ELIXIR " .. e[1]) return true end end
  end
  return false
end
function M.shadow(obs)
  if obs.dead or obs.ghost or under(obs, SHADOW[2]) then return false end
  return drink(obs, SHADOW[1], 8)
end

-- A mage's own mana stone (agate, jade, citrine, ruby): one is made whenever
-- there is none, and used in a fight below seven tenths.
local GEMS, CONJURE = { 8008, 8007, 5513, 5514 }, "Conjure Mana Gem"
local function gem(obs)
  for _, item in ipairs(camp.holdings(obs)) do
    for _, entry in ipairs(GEMS) do if item.entry == entry then return entry end end
  end
end
local function conjure(obs)
  if obs.class ~= 8 or not camp.known(CONJURE) or gem(obs) then return false end
  local at = memory.gem_at
  if at and obs.tick >= at and obs.tick - at < 60 then return false end
  if not camp.press(obs, CONJURE) then return false end
  if not obs.moving then memory.gem_at = obs.tick end      -- moving, it only stood still
  return true
end

-- A rogue's poisons: Instant on the main hand, Deadly on the off hand where that is a blade.
-- The client does not show what is on a weapon, so the time each was put on is kept, by the
-- weapon: again after fifty-five minutes of their hour, and on a new blade at once.
local POISONS = { [15] = 8928, [16] = 20844 }
local BLADE = { [13] = true, [21] = true, [22] = true }
local HOLD = 55 * 60 * 4
local function coat(obs)
  if obs.class == 4 or obs.class == 7 or obs.moving then return false end
  memory.coated = type(memory.coated) == "table" and memory.coated or {}
  local held = camp.holdings(obs)
  for _, w in ipairs(held) do
    local f = w.worn and w.bag == 255 and w.slot == 15 and wb.item(w.entry)
    local at = f and memory.coated[w.guid]
    if f and f.class == 2 and (not at or obs.tick < at or obs.tick - at > HOLD) then
      for _, entry in ipairs(COATS) do
        if entry ~= 18262 or obs.class == 1 or obs.class == 2 then
          for _, item in ipairs(held) do
            if item.entry == entry and not item.worn then
              memory.coated[w.guid] = obs.tick
              wb.log(string.format("COAT asked for: %s on %s", item.name or entry, w.name or w.entry))
              wb.use_item(item.guid, w.guid)
              return true
            end
          end
        end
      end
    end
  end
  return false
end
local function poison(obs)
  if obs.class ~= 4 or obs.moving then return false end
  memory.poisoned = type(memory.poisoned) == "table" and memory.poisoned or {}
  local held = camp.holdings(obs)
  for _, w in ipairs(held) do
    local want = w.worn and w.bag == 255 and BLADE[w.inventory_type or 0] and POISONS[w.slot]
    local at = want and memory.poisoned[w.guid]
    if want and (not at or obs.tick < at or obs.tick - at > HOLD) then
      for _, item in ipairs(held) do
        if item.entry == want and not item.worn then
          memory.poisoned[w.guid] = obs.tick
          wb.log(string.format("POISON asked for: %s on %s", item.name or want, w.name or w.entry))
          wb.use_item(item.guid, w.guid)
          return true
        end
      end
    end
  end
  return false
end

-- Of one class the later ones start later (by guid), so that three priests do
-- not press for the same forty.
function M.run(obs, fire)
  if obs.in_combat or obs.casting_spell or obs.dead or obs.ghost then return false end
  complain(obs)
  warn(obs)
  -- Only in there: twenty stood in Stormwind and drank theirs waiting (24 Dec 15:14).
  local flask = M.flask(obs)
  if not flask and memory.blessed ~= false then for _, f in ipairs(FLASKS) do if drink(obs, f[1], 240) then return true end end end
  if fire and not has(obs.guid, FIRE[2]) and drink(obs, FIRE[1], 520) then return true end
  if memory.blessed ~= false and (poison(obs) or coat(obs)) then return true end
  if come_to(obs) or conjure(obs) then return true end
  if obs.tick % 4 ~= 0 then return false end
  local need, rank = nil, 0
  for _, m in ipairs(people(obs, 30)) do
    need = need or wanted(obs, m)
    if class_of(m) == obs.class and m.guid < obs.guid then rank = rank + 1 end
  end
  if not need then memory.buff_since = nil return false end
  memory.buff_since = memory.buff_since and obs.tick >= memory.buff_since and memory.buff_since or obs.tick
  if obs.class ~= 2 and obs.tick - memory.buff_since < rank * 12 then return false end
  -- No druid gives it as the animal he walked here as (refused: 68): two stood at the way in for
  -- minutes, the whole half waiting for the Gift (29 Dec 21:00). A bear's own form is raid/tank.lua's.
  if obs.class == 11 and wb.cancel_aura then
    for _, name in ipairs({ "Travel Form", "Cat Form", "Aquatic Form" }) do
      local a = camp.aura(obs.guid, name)
      if a then
        wb.cancel_aura(a.spell)
        return true
      end
    end
  end
  -- One that will not take it is not asked again for a while.
  memory.buffed = memory.buffed or {}
  for _, m in ipairs(people(obs, 30)) do
    local w = wanted(obs, m)
    local at = w and memory.buffed[m.guid .. w]
    if w and not (at and obs.tick >= at and obs.tick - at < 60) and camp.press(obs, w, m.guid) then
      memory.buffed[m.guid .. w] = obs.tick
      memory.buff_last = { guid = m.guid, buff = w, tick = obs.tick }
      return true
    end
  end
  return false
end

-- Kings by itself, while the paladin who gives it is here: Might or Wisdom in
-- its place hid that nobody had it (24 Dec 04:53, "0% lack a buff").
local function lacks(obs, list)
  local kings, n = false, { fortitude = 0, gift = 0, blessing = 0 }
  for _, m in ipairs(list) do
    local name = string.lower(m == obs and wb.name or m.name or "")
    kings = kings or name ~= "" and name == M.paladins[1]
  end
  -- A buff nobody here can give is not lacked: a half without a druid stood seventeen minutes
  -- at the door for the Gift (24 Dec 21:33 to 21:51).
  local priest, druid = false, false
  for _, m in ipairs(list) do
    local c = m == obs and obs.class or m.class
    priest, druid = priest or c == 5, druid or c == 11
  end
  local without = 0
  for _, m in ipairs(list) do
    local f = not priest or has(m.guid, "Prayer of Fortitude", "Power Word: Fortitude")
    local g = not druid or has(m.guid, "Gift of the Wild", "Mark of the Wild")
    local b
    if kings then b = has(m.guid, KINGS, PLAIN[KINGS])
    else b = has(m.guid, KINGS, MIGHT, WISDOM, PLAIN[KINGS], PLAIN[MIGHT], PLAIN[WISDOM]) end
    if not f then n.fortitude = n.fortitude + 1 end
    if not g then n.gift = n.gift + 1 end
    if not b then n.blessing = n.blessing + 1 end
    if not (f and g and b) then without = without + 1 end
  end
  return without, n, kings
end
function M.lacking(obs)
  local list = people(obs, 45)
  return lacks(obs, list) / #list
end
-- Each tank within sixty yards: its health, and which of Fortitude, Kings and the Mark it lacks.
-- A tank with 5,159 health died in two seconds (24 Dec 18:05): before a boss it is in the log.
function M.tanks(obs, is_tank)
  local lines, short = {}, false
  for _, m in ipairs(people(obs, 60)) do
    local name = string.lower(m == obs and wb.name or m.name or "")
    if name ~= "" and is_tank(name) then
      local lack = {}
      if not has(m.guid, "Prayer of Fortitude", "Power Word: Fortitude") then lack[#lack + 1] = "Fortitude" end
      if not has(m.guid, KINGS, PLAIN[KINGS]) then lack[#lack + 1] = "Kings" end
      if not has(m.guid, "Gift of the Wild", "Mark of the Wild") then lack[#lack + 1] = "Mark" end
      short = short or #lack > 0
      lines[#lines + 1] = string.format("%s health=%d/%d lacks=%s", name, m.health or 0, m.max_health or 0, #lack > 0 and table.concat(lack, ",") or "nothing")
    end
  end
  return lines, short
end
-- Each buff somebody within 45 yards is without: who of those here should be giving it, and to
-- whom. No giver named: nobody alive and near can give it.
function M.stuck(obs)
  local list, out = people(obs, 45), {}
  local function name(m) return string.lower(m == obs and wb.name or m.name or "?") end
  local function row(buff, gives, got)
    local r = { buff = buff, givers = {}, to = {} }
    for _, m in ipairs(list) do
      if gives(m) then r.givers[#r.givers + 1] = name(m) end
      if not got(m) then r.to[#r.to + 1] = name(m) end
    end
    if #r.to > 0 then out[#out + 1] = r end
  end
  local function class(c) return function(m) return (m == obs and obs.class or m.class) == c end end
  row("Fortitude", class(5), function(m) return has(m.guid, "Prayer of Fortitude", "Power Word: Fortitude") end)
  row("Gift of the Wild", class(11), function(m) return has(m.guid, "Gift of the Wild", "Mark of the Wild") end)
  row("Kings", function(m) return name(m) == M.paladins[1] end, function(m) return has(m.guid, KINGS, PLAIN[KINGS]) end)
  return out
end
-- In words: how many are without which.
function M.missing(obs)
  local _, n, kings = lacks(obs, people(obs, 45))
  return string.format("Fortitude %d, Gift of the Wild %d, %s %d", n.fortitude, n.gift, kings and "Kings" or "a blessing", n.blessing)
end

-- One potion a fight is all the server gives: what is needed first takes it.
-- `last` (a boss's `draught`, raid/data.lua): the potion kept for his end, `part` what he has left of his health.
local function carries(obs, entry)
  for _, item in ipairs(camp.holdings(obs)) do if item.entry == entry then return true end end
  return false
end
function M.fight(obs, holder, last, part)
  if last and obs.in_combat and (part or 1) > last.at and carries(obs, last.item) then memory.potion_kept = obs.tick end      -- while casting too
  if not obs.in_combat or obs.dead or obs.casting_spell then return false end
  if M.elixir(obs) then return true end
  if last and not under(obs, last.aura) and carries(obs, last.item) then
    if (part or 1) <= last.at then
      if drink(obs, last.item, 240) then wb.log(string.format("DRAUGHT %d at %.0f%% of him", last.item, part * 100)) return true end
    else
      return false
    end
  end
  if holder and not has(obs.guid, STONE[2]) and drink(obs, STONE[1], 480) then return true end
  -- (`frost_kept`: nine of forty had drunk theirs for health and had none against the second Frost Burn, 2 Jan 2027 02:30:26.)
  local spared = memory.frost_kept and obs.tick >= memory.frost_kept and obs.tick - memory.frost_kept < 8      -- the one potion is against his next Frost Burn
  if obs.health < obs.max_health * 0.35 and not spared and drink(obs, HEALTH, 240) then return true end
  if memory.no_mana == obs.tick then return false end      -- raid.lua, spare_mana
  if rawget(wb, "channeling") and (wb.channeling() or 0) ~= 0 then return false end      -- it would cut the channel off
  local stone = obs.class == 8 and obs.power < obs.max_power * 0.7 and gem(obs)
  if stone and drink(obs, stone, 480) then return true end
  if obs.power_type == 0 and obs.power < obs.max_power * 0.3 and not spared and drink(obs, MANA, 240) then return true end
  -- A rune beside it, for it is no potion: it costs up to a thousand of our health (Spell.dbc 27869).
  if obs.power_type == 0 and obs.power < obs.max_power * 0.3 and obs.health > obs.max_health * 0.6 and drink(obs, RUNE, 480) then return true end
  return false
end

return M
