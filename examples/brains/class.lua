-- The class engine: what every class file is written against. One library
-- for battlegrounds, questing and dungeons; a class file only says which
-- button to press when.
--
--   local class = include("class")
--   class.fight(obs, enemy)   -- position and press; false if this class has no file
--   class.rest(obs)           -- out of a fight: buffs, ammunition; true if it acted
--   class.support(obs)        -- heal or shield a teammate; true if it acted
--   class.raise_in_fight(obs, guid)   -- a druid's Rebirth on that body: true while at it, or false and why not
--   class.lay_stone(obs, guid)        -- a warlock's soulstone made and laid on that one: the same way of answering
--   class.tend(obs)           -- before eating or drinking: true while a wound is being healed shut
--   class.control(obs, unit)  -- put that one enemy out of the fight: "busy", "held" or nil
--   class.can_control(obs, unit)  -- whether this character could do that now
--   class.held(guid)          -- asleep, sapped or frozen: any damage would wake it
--   class.travel(obs, how)    -- running: speed, freedom; true: order no move this tick
--
-- A policy may set memory.decider to the guid of a creature whose death ends the
-- match (a battleground's general): a healer then spends its spare mana on it.
--
-- A class file (classes/<name>.lua) returns a table:
--
--   ranged   true, or a function(c) -> boolean: fights from a distance
--   nuke     the spell whose range sets where a ranged class stands
--   fight    function(c) -> true when it pressed something
--   rest     function(c), optional
--   support  function(c), optional
--   close    function(c, who, missing), optional: heals `who` to full, `missing`
--            health short of it (see M.tend)
--   control  function(c, unit), optional: see M.control; can_control goes with it
--   evade    function(c), optional: called first in a fight; true when it is
--            getting away, and then nothing else is ordered
--   travel   function(c), optional: speed on the way somewhere (see M.travel)
--   ride_to  how close it rides to an enemy before getting off (14 yards)
--
-- and is handed `c`, the helpers below. Spells are named, never numbered:
-- the engine finds the highest rank the character knows, so one file serves
-- every level, and a spell not yet learned is simply skipped. Each helper
-- returns true when it used the tick, so a rotation reads top to bottom:
--
--   return c.interrupt("Kick")
--       or (c.hp < 0.4 and c.cast("Evasion"))
--       or c.cast("Sinister Strike", c.enemy)
--
-- Nothing here vetoes a press for the server's sake; the checks only stop
-- the policy from asking for what it already knows will be refused.

-- Everything held: wb.items() has no limit; obs.items stops at 64. Once a tick,
-- by whichever file asks first: the list is left on the observation (obs.held).
local holdings_obs, holdings_list
local function holdings(obs)
  if obs.held then return obs.held end     -- another file asked this tick: its list
  if not wb.items then return obs.items or {} end
  if holdings_obs ~= obs then
    local all = wb.items()
    if type(all) ~= "table" then return obs.items or {} end
    holdings_obs, holdings_list = obs, all
  end
  obs.held = holdings_list
  return holdings_list
end

local M = {}

-- What the client says of an item, by entry. wb.item builds a table with three
-- lists on each call, and the gear rules ask it for every piece compared (24
-- Dec: 40 to 155 calls a tick on a quiet character). The facts do not change
-- once the server has described the piece in full (sell_price is there), so
-- they are kept from then on; until then, asked again.
local item_facts = {}
function M.item(entry)
  local f = entry and item_facts[entry]
  if f then return f end
  f = wb.item and wb.item(entry)
  if f and f.sell_price and entry then item_facts[entry] = f end
  return f
end
local bars = include("bars")
local petfood = include("petfood")

local GCD_TICKS = 6          -- 1.5 s at four ticks a second
local NAMES = { [1] = "warrior", [2] = "paladin", [3] = "hunter", [4] = "rogue", [5] = "priest",
                [7] = "shaman", [8] = "mage", [9] = "warlock", [11] = "druid" }
-- Refusals that say "not this instant" and nothing about the spell: out of
-- power, moving, line of sight, range, facing, another spell in progress.
-- Dead (23), pacified (98), silenced (104) and stunned (108) say nothing about the spell either.
local PASSING = { [23] = true, [26] = true, [34] = true, [40] = true, [47] = true, [51] = true, [62] = true,
                  [85] = true, [93] = true, [97] = true, [98] = true, [104] = true, [105] = true, [108] = true, [128] = true,
                  [134] = true, [64] = true, [128] = true }   -- 64: not while mounted; settle dismounts

local c = {}                 -- The helpers; the same table every tick.
local obs, enemy             -- This tick's observation and target.
local facts, book, book_count = {}, {}, -1
local classes, aura_cache, sight_cache = {}, {}, {}
local casting_still, holding, hold_for   -- Defined below M.fight and M.support's callers.
local beside             -- Defined with M.pressed_beside, used by settle.
local pet_heel           -- Defined with it, used by begin and M.taming.
local pet_fight          -- Defined further down, used by M.fight above it.
local pet_free           -- So too, used by pet_heel.
local companions = {}   -- Names of the vanity pets it knows how to bring out.
local mount             -- This character's own pick among the fastest mounts it knows, or nil.
-- A build from before mounts has neither call; such a character never rides.
local is_mounted = wb.mounted or function() return false end
-- Under a roof by the server's own reckoning: wb.outdoors reads the realm's vmaps with the
-- rule the server applies to every outdoors-only spell, so a mount or a travel form asked for
-- here would be refused (reason 93). False where that is not known: a build without
-- wb.outdoors, or vmaps not at hand. Then the refusal itself is the only teacher, in settle().
-- Swimming counts the same: nobody rides in deep water (wb.swimming, 23 Dec 2026).
local function roofed() return (wb.outdoors ~= nil and wb.outdoors() == false) or (wb.swimming ~= nil and wb.swimming()) end

-- Down from the saddle, and no mounting again for thirty seconds: time to
-- eat, drink or call the pet before the next ride.
local function unsaddle()
  memory.unsaddled, memory.mounting = obs.tick, nil
  wb.dismount()
end

local function fact(id)
  local f = facts[id]
  if f == nil then
    f = wb.spell(id) or false
    facts[id] = f
  end
  return f or nil
end

-- name -> the highest rank known. Rebuilt when the spellbook's size changes,
-- and every half minute: a new rank replaces the old one without changing the
-- size, and the server does not answer a press of a spell we no longer know.
local book_tick
local function refresh()
  local n = wb.spell_count()
  if n == book_count and obs.tick >= book_tick and obs.tick - book_tick < 120 then return end
  book_count, book_tick, book, mount = n, obs.tick, {}, nil
  local fastest, mounts = -1, {}
  companions = {}
  for _, s in ipairs(wb.spellbook() or {}) do
    if not s.passive then
      -- A mount: its first effect seats us (aura 78), its second is the speed.
      local f = fact(s.id)
      if f and f.companion then companions[#companions + 1] = s.name end
      if f and f.auras[1] == 78 and f.auras[2] == 32 then
        if f.points[2] > fastest then fastest, mounts = f.points[2], {} end
        if f.points[2] == fastest then mounts[#mounts + 1] = s.name end
      end
      local have = book[s.name]
      -- Two of one rank: the one that costs something is the button. The free
      -- one is what a talent or the server fires (45284, a Lightning Bolt that
      -- draws no threat, sits beside 403 in a shaman's book from level 1).
      -- Both free: the lower id is the button (Lightning Shield 10431, beside
      -- 26370, the bolt it throws).
      local better = not have or s.level > have.level
      if have and s.level == have.level then
        local g = fact(have.id)
        local pays, paid = f and f.cost + f.cost_percent > 0, g and g.cost + g.cost_percent > 0
        if pays ~= paid then better = pays else better = s.id < have.id end
      end
      if better then book[s.name] = s end
    end
  end
  -- Among equals each character keeps one favourite, so a team does not ride twenty of the same horse.
  if #mounts > 0 then mount = mounts[(tonumber(string.sub(obs.guid, -4), 16) or 0) % #mounts + 1] end
end

local function cost(f)
  return f.cost + f.cost_percent * obs.base_mana / 100
end

local function busy()
  -- A repeating shot (Auto Shot) stays "started" for as long as it runs: it
  -- does not hold anything else back.
  local last = obs.presses[1]
  if last and last.spell == memory.repeating then last = nil end
  local casting = obs.casting_spell
  if casting == memory.repeating then casting = nil end
  -- A press the server has not answered within two seconds no longer holds us up.
  if last and last.stage == "sent" and memory.pressed_at and obs.tick - memory.pressed_at > 8 then last = nil end
  return casting ~= nil or (last and (last.stage == "sent" or last.stage == "started")) or false
end

-- Reads what came of the last press: a refusal puts the spell aside for a
-- while (twice as long each time in a row, unless the reason was passing), a
-- launch starts its cooldown. Sets c.free: the global cooldown has run out.

-- No line of sight to `on` from here (the server's refusal, or wb.sight
-- before the press): close in on it for a few seconds. Still none after
-- closing in: it is somewhere we cannot get to (another floor, a ledge).
-- Leave it alone for a minute, and for twice as long each time it happens
-- again, up to ten. Enemies only: a teammate behind a corner is still ours
-- to heal, and we keep closing in on them (a healer that gave up on her tank
-- let him die).
-- `from`: where the refused spell was pressed. The refusal is read when we are
-- next asked for a spell, and that can be a walk later: noted for the place
-- we had come to, it kept every heal from a tank four yards off (Ragmir,
-- Razorfen Downs, 26 Dec 23:13:26; the tank died).
local function went_blind(on, from)
  local n = memory.blind and memory.blind.guid == on and memory.blind.n or 0
  memory.blind = { guid = on, tick = obs.tick, n = n + 1, x = (from or obs).x, y = (from or obs).y }
  local enemy = false
  for _, unit in ipairs(obs.units) do
    if unit.guid == on then enemy = unit.hostile ~= false end
  end
  if n >= 2 and not enemy then memory.blind.n = 2 end
  if n >= 2 and enemy then
    memory.avoid, memory.avoided = memory.avoid or {}, memory.avoided or {}
    local times = math.min((memory.avoided[on] or 0) + 1, 4)
    memory.avoided[on] = times
    memory.avoid[on] = obs.tick + 120 * 2 ^ times
    memory.blind = nil
    memory.sight_lost = { guid = on, x = obs.x, y = obs.y }
  end
end

-- An enemy given up on for sight that a policy still has us fight (warsong's
-- flag thief): nothing pressed at it until we have walked 5 yards from where
-- it was last refused, or the map says it is in sight. Each refusal starts the
-- 5 yards again (wsg at 60, 24 Dec: a warlock stood twelve minutes casting at a
-- carrier behind a wall, 439 refusals for sight).
local function unseen(unit)
  local u = memory.sight_lost
  if not u or u.guid ~= unit.guid then return false end
  if not M.avoided(obs, unit.guid) then memory.sight_lost = nil return false end
  return (obs.x - u.x) ^ 2 + (obs.y - u.y) ^ 2 < 25 and c.sees(unit) ~= true
end

-- What the server said became of a press that launched and did not land
-- (obs.presses[i].miss; absent on a client that does not tell, and then the
-- gone-twice count below is all there is). Immune: that spell is not pressed
-- on that unit again. Reflected: it comes back at us, so nothing of its school
-- (wb.spell's `school`; where the facts name none, that spell alone). At once,
-- no second try, for twelve seconds: it may be a Divine Shield or a phase that
-- passes. A creature that does it again after those twelve seconds is made
-- that way, and is left for the fight. A player always for ten seconds (an Ice
-- Block, a Spell Reflection). Never for an evade. (Gnomeregan, 24 Dec: 13
-- of a warlock's 25 spells at Arcane Nullifier X-21s three levels below him
-- did not land.)
-- A creature that wears an effect that does it (SHIELDS, by the spell data's aura
-- types) is not made that way: barred only while that is on it. (Pandemonius, the
-- Mana-Tombs, 27 Dec 2026, 03:30: his Dark Shell reflects for 6 seconds, every 20
-- to 22; after the second one mage and warlock had nothing left to cast at him for
-- the rest of the fight. Bolvar's find.)
local function auras_of(guid)
  local list = aura_cache[guid]
  if not list then
    list = wb.auras(guid) or {}
    aura_cache[guid] = list
  end
  return list
end

-- The stance or form we are in (aura 36): its spell, or 0 for none.
local function form()
  for _, a in ipairs(auras_of(obs.guid)) do
    local f = fact(a.spell)
    for i = 1, 3 do if f and f.auras and f.auras[i] == 36 then return a.spell end end
  end
  return 0
end

local SHIELDS = { reflect = { [28] = true, [74] = true }, immune = { [39] = true, [40] = true } }
local function shield(guid, kind, full)
  for _, a in ipairs(auras_of(guid)) do
    local f = fact(a.spell)
    for i = 1, 3 do
      if f and f.auras and SHIELDS[kind][f.auras[i]] and
         (not full or f.auras[i] == 28 and f.points and (f.points[i] or 0) >= 99) then   -- 28: spells of every school; the data's 99 is a chance of 100
        memory.shielded = memory.shielded or {}
        memory.shielded[guid .. kind] = true
        return a
      end
    end
  end
  return nil
end
-- Warrior, hunter, rogue: theirs are blows and shots, of whatever school, which nothing reflects.
local BLOWS = { [1] = true, [3] = true, [4] = true }
-- (A wand's Shoot is named physical in the spell data, but goes as a spell: its damage class is magic.)
-- Still up when a spell of ours pressed now has been cast.
local function covers(a, f)
  return type(a.remaining) ~= "number" or a.remaining < 0 or a.remaining > (f and f.cast_time or 0)
end

local function bar_key(id, kind)
  local f = fact(id)
  if kind == "reflect" and f and f.school then return "school:" .. f.school end
  return id
end
local function bar(id, on, kind)
  if not on or on == obs.guid then return end
  local player, hostile = false, false
  for _, unit in ipairs(obs.units) do
    if unit.guid == on then player, hostile = unit.is_player == true, unit.hostile ~= false end
  end
  if not hostile then return end
  memory.barred = memory.barred or {}
  memory.barred[on] = memory.barred[on] or {}
  local key = bar_key(id, kind)
  if not player and shield(on, kind) then memory.barred[on][key] = { at = obs.tick, worn = kind } return end
  local was = memory.barred[on][key]
  -- One seen in such an effect this fight, off again by now: twelve seconds each time, never for good.
  local again = not player and was ~= nil and obs.tick - was.at >= 48 and not (memory.shielded and memory.shielded[on .. kind])
  if again and was.lasts then
    local f = fact(id)
    wb.log((f and f.name or tostring(id)) .. " " .. (kind == "reflect" and "reflected by " or "met immunity on ") .. tostring(on) ..
           " again: " .. (type(key) == "string" and "nothing of its school" or "not") .. " on it for the rest of this fight")
  end
  memory.barred[on][key] = { at = obs.tick, lasts = player and 40 or (not again and 48) or nil }
end
local function barred(id, unit)
  local f = fact(id)
  -- A creature that reflects every spell just now: nothing but blows and shots until it is off,
  -- save what will land after it.
  if not unit.is_player and f and (f.school ~= 1 or f.name == "Shoot") and not BLOWS[obs.class] then
    local a = shield(unit.guid, "reflect", true)
    if a and covers(a, f) then return true end
  end
  local b = memory.barred and memory.barred[unit.guid]
  if not b then return false end
  for _, key in ipairs({ id, f and f.school and ("school:" .. f.school) or false }) do
    local e = key and b[key]
    if e and e.worn then
      local a = shield(unit.guid, e.worn)
      if a and covers(a, f) then return true end
    elseif e and obs.tick >= e.at and (not e.lasts or obs.tick - e.at < e.lasts) then return true end
  end
  return false
end

-- Dead, or out of our view.
local function gone(guid)
  if not guid or guid == obs.guid then return false end
  for _, unit in ipairs(obs.units) do
    if unit.guid == guid then return unit.dead == true or (unit.health or 1) <= 0 end
  end
  return true
end

local function settle()
  include("stoppable").watch(obs)
  beside(obs)
  if not obs.in_combat then
    memory.barred, memory.shielded = nil, nil
    local b = memory.behind_shield
    if b then
      memory.behind_shield = nil
      wb.log(string.format("its shield reflects: %.1f s of the fight with nothing to press, %d presses of our own meanwhile", b.stood / 4, b.pressed))
    end
  end
  local last = obs.presses[1]
  -- Out from under the roof that refused a mount: those spells may be asked for again.
  local roof = memory.roof
  if roof and ((obs.x - roof.x) ^ 2 + (obs.y - roof.y) ^ 2 > 900 or obs.tick < roof.at or obs.tick - roof.at > 1200) then
    for spell in pairs(roof.spells) do memory.shy[spell] = nil end
    memory.roof = nil
  end
  -- Refused for being in the saddle (reason 64), whoever pressed it (the
  -- policy's food and drink too): get down, and the next press can land.
  if last and last.stage == "failed" and last.reason == 64 and last.id ~= memory.saddle_seen then
    memory.saddle_seen = last.id
    if is_mounted() then unsaddle() end
  end
  memory.shy, memory.cool, memory.fails = memory.shy or {}, memory.cool or {}, memory.fails or {}
  if last and last.spell == memory.pressed_spell and memory.settled ~= memory.pressed_at then
    if last.stage == "failed" then
      memory.settled = memory.pressed_at
      if wb.advised then wb.advised(memory.advised_at == memory.pressed_at and "refused" or "rotation_refused") end
      local f, wait, stance = fact(last.spell), 8, nil
      -- A cast of ours broken off by our own walk: said, with who ordered the walk (the dungeon party
      -- keeps both). (Dungeon parties, recordings of 25 to 27 Dec 2026: 733 casts of the mages and 461 of the
      -- warlocks, 1,832 s of casting thrown away, and no line said by what.)
      local stood = memory.pressed_from
      if last.reason == 40 and f and f.cast_time > 0 and type(stood) == "table" and stood.tick == memory.pressed_at and
         (obs.moving or (obs.x - stood.x) ^ 2 + (obs.y - stood.y) ^ 2 > 0.25) then
        local by = memory.go_any
        by = type(by) == "table" and type(memory.gone) == "number" and memory.gone >= memory.pressed_at and memory.gone <= obs.tick and by.why or nil
        wb.log(string.format("cast broken by our own walk: %s, %.1f s after the press; %s%s", tostring(f.name), (obs.tick - memory.pressed_at) / 4,
                             type(memory.asked) == "string" and memory.asked or "not known who asked", by and ", " .. tostring(by) or ""))
      end
      if last.reason == 67 then               -- not ready: wait out what is left of its cooldown, as far as we know it
        -- Up to its whole cooldown: Sprint (five minutes) was refused nine
        -- times in a quarter of an hour on wsg when this stopped at one.
        wait = f and f.cooldown > 4 and math.min(f.cooldown, 300) * 4 or 8
      elseif last.reason == 22 then           -- its moment has not come (Overpower without a dodge): ask again soon
        wait = 40
      elseif last.reason == 9 then            -- aura bounced: a stronger one is there (Battle Shout, a higher rank)
        wait = 1200
      elseif last.reason == 29 then           -- no weapon for it: disarmed. Every strike in arm's reach waits it out,
        -- not only those already refused: warriors were refused once for each
        -- of five strikes in turn (wsg, 22 Dec).
        for _, s in pairs(book) do
          local g = fact(s.id)
          if g and g.range > 0 and g.range <= 6 then memory.shy[s.id] = { at = obs.tick, wait = 40 } end
        end
        wait = 40
      elseif last.reason == 40 or last.reason == 12 and gone(memory.pressed_on) then
        -- Broken off, or its target died before it was done: nothing about the spell, which goes at the
        -- next one at once. (Two parties of level 62 to 66, 29 recordings of 25 to 27 Dec 2026: held back
        -- four seconds and twice as long each time after, the mages stood 1,032 s of 46,977 s in fights
        -- with an enemy in reach and only Frostbolt so refused.)
        wait = 0
      elseif last.reason == 61 or last.reason == 78 then
        -- It does not face us (Gouge), no combo points (Kidney Shot): over by itself, so the ordinary wait,
        -- never a doubled one. (Three rogues, 55,120 s in fights, recordings of 25 to 27 Dec 2026, Varian's
        -- count: Gouge held back 416 s, Kidney Shot 325 s.) Not in PASSING: it costs no global cooldown.
      elseif not PASSING[last.reason] then
        -- The wrong stance (94): held back in that one only, and counted anew in another. (Ten warriors,
        -- 191,480 s in fights, same count: Hamstring 679 s, Pummel 637 s.)
        if last.reason == 94 and type(memory.pressed_from) == "table" and memory.pressed_from.tick == memory.pressed_at then
          stance = memory.pressed_from.form
          local r = memory.shy[last.spell]
          if r and r.form ~= stance then memory.fails[last.spell] = nil end
        end
        local n = math.min((memory.fails[last.spell] or 0) + 1, 7)
        memory.fails[last.spell] = n
        wait = math.min(8 * 2 ^ n, 1200)
      end
      -- Only outdoors (93): a mount or a travel form under a roof. roofed() keeps
      -- those presses from being made at all; this is what is left for a build
      -- or a realm where it cannot tell, and for a spot where the server knows
      -- better (a building that is a game object). Asking again every two
      -- seconds is the refusal a watcher hears over and over: not again until
      -- we are 30 yards from here, or five minutes have gone.
      if last.reason == 93 then
        wait = 1200
        memory.roof = memory.roof or { spells = {} }
        memory.roof.x, memory.roof.y, memory.roof.at = obs.x, obs.y, obs.tick
        memory.roof.spells[last.spell] = true
      end
      -- No line of sight, and three yards from where it was pressed (as in
      -- c.cast): another place, the spell may go again.
      local from = memory.pressed_from
      if type(from) ~= "table" or from.tick ~= memory.pressed_at then from = nil end
      if last.reason == 47 and from and (obs.x - from.x) ^ 2 + (obs.y - from.y) ^ 2 >= 9 then wait = 0 end
      memory.shy[last.spell] = { at = obs.tick, wait = wait, form = stance }
      local on = memory.pressed_on   -- whom that press was at; this tick's target may be nobody
      if last.reason == 134 and on then wb.face_unit(on) end
      -- No line of sight from here: close in on it for a few seconds.
      -- No target of ours at all, says the server (a mount on show at a vendor,
      -- a creature that cannot be attacked): class.avoided reports it to the
      -- policy for ten minutes.
      -- Not a player, and refused at the press: a player is a bad target for
      -- a moment (an Ice Block, a Divine Shield, dead mid-cast), and a refusal
      -- after the cast started says the target changed, not what it is (wsg,
      -- 22 Dec: 12s were mostly "after it started", and the player was then
      -- left alone for the rest of the match).
      local player = false
      for _, unit in ipairs(obs.units) do
        if unit.guid == on then player = unit.is_player == true end
      end
      if last.reason == 12 and on and on ~= obs.guid then memory.untargetable = { guid = on, tick = obs.tick } end
      if last.reason == 12 and on and on ~= obs.guid and not player and not last.interrupted then
        memory.avoid = memory.avoid or {}
        memory.avoid[on] = obs.tick + 2400
      end
      if last.reason == 47 and on then
        local u = memory.sight_lost
        if u and u.guid == on then u.x, u.y = (from or obs).x, (from or obs).y else went_blind(on, from) end
      end
      -- A refusal costs no global cooldown, but the one from the press before
      -- it still runs: back to that, not to none (wsg, 22 Dec: a priest
      -- refused "not ready" pressed every spell it had into the same global
      -- cooldown, a refusal a tick).
      if not PASSING[last.reason] or last.reason == 85 then memory.pressed = memory.pressed_before end
      -- Not ready, for a spell with no cooldown of its own, twice within two
      -- seconds or with no global cooldown running: the school is locked (a
      -- Kick, a Counterspell, a Pummel). No spell that costs mana for three
      -- seconds (wsg, 22 Dec: priests pressed Flash Heal, Renew, Lesser Heal
      -- and Shield one after another into the same lockout).
      if last.reason == 67 and f and f.cooldown <= 1.5 then
        local again = memory.not_ready and obs.tick >= memory.not_ready and obs.tick - memory.not_ready < 8
        local gcd = memory.pressed_before and obs.tick >= memory.pressed_before and obs.tick - memory.pressed_before < GCD_TICKS + 2
        if again or not gcd then memory.locked = obs.tick end
        memory.not_ready = obs.tick
      end
    elseif last.stage == "launched" then
      memory.settled = memory.pressed_at
      memory.fails[last.spell] = nil
      if last.miss == "immune" or last.miss == "reflect" then bar(last.spell, memory.pressed_on, last.miss) end
      local f = fact(last.spell)
      if f and f.cooldown > 1.5 then memory.cool[last.spell] = memory.pressed_at + f.cooldown * 4 end
    end
  end
  c.waiting = busy()
  c.free = not memory.pressed or obs.tick - memory.pressed >= GCD_TICKS or obs.tick < memory.pressed
end

-- Line of sight to a unit by the server's own geometry (wb.sight): true,
-- false, or nil when there is no map data or the unit is not in view. Asked
-- once a tick per unit. (wsg, 22 Dec 21:37-21:47: it said blocked at the press
-- for 18 of 22 sight refusals, and for 18 of some 780 presses that landed.)
function c.sees(unit)
  if not wb.sight or not unit or not unit.guid or unit.guid == obs.guid then return nil end
  local a = sight_cache[unit.guid]
  if a == nil then
    a = wb.sight(unit.guid)
    if a == nil then a = "?" end
    sight_cache[unit.guid] = a
  end
  if a == "?" then return nil end
  return a
end

-- Where a moving player will be in `seconds`, at the pace it went last tick
-- (at most 8 yd/s); nil when we did not see it last tick.
function c.ahead(unit, seconds)
  local was = memory.pos_was and memory.pos_was[unit.guid]
  if not was or not unit.x then return nil end
  local dx, dy, dz = unit.x - was[1], unit.y - was[2], unit.z - was[3]
  local step = math.sqrt(dx * dx + dy * dy)
  if step < 0.05 then return nil end
  local scale = math.min(step * 4, 8) / step * seconds   -- yards a second, over the cast
  return { unit.x + dx * scale, unit.y + dy * scale, unit.z + dz * scale }
end

-- A cast held back for where its target is going (range, the edge of reach):
-- noted, so that a tick with nothing pressed closes in on it instead of
-- standing (wsg, 22 Dec 23:15-23:30: casters stood 2-3 points more of the time
-- after these holds came in). Always false, for c.cast to return.
local function lately_walked()
  return memory.walked ~= nil and obs.tick >= memory.walked and obs.tick - memory.walked < 4
end

function hold_for(unit, reach)
  if not memory.held or memory.held.tick ~= obs.tick then
    memory.held = { tick = obs.tick, guid = unit.guid, reach = reach, hostile = unit.hostile ~= false }
  end
  return false
end

local function begin(o, e)
  obs, enemy = o, e
  for k in pairs(aura_cache) do aura_cache[k] = nil end
  for k in pairs(sight_cache) do sight_cache[k] = nil end
  refresh()
  c.obs, c.enemy = o, e
  c.hp = o.health / math.max(o.max_health, 1)
  c.power = o.power
  c.mana = o.power_type == 0 and o.power / math.max(o.max_power, 1) or 1
  c.dist = e and e.distance or 999
  c.moving = o.moving
  c.mount = mount or false   -- the riding spell this character knows, if any
  c.indoors = roofed         -- c.indoors(): the server would refuse an outdoors-only spell here
  -- Hostile players' distances last tick, to tell who is running away.
  if memory.dist_tick ~= o.tick then
    memory.dist_was, memory.dist_now, memory.dist_tick = memory.dist_tick == o.tick - 1 and memory.dist_now or {}, {}, o.tick
    for _, u in ipairs(o.units) do
      if u.is_player then memory.dist_now[u.guid] = u.distance end
    end
    -- Where every moving player was last tick, to tell where it will be.
    memory.pos_was, memory.pos_now = memory.pos_tick == o.tick - 1 and memory.pos_now or {}, {}
    memory.pos_tick = o.tick
    for _, u in ipairs(o.units) do
      if u.is_player and u.moving and u.x then memory.pos_now[u.guid] = { u.x, u.y, u.z } end
    end
  end
  settle()
  pet_heel()
end

local function class_of()
  local name = NAMES[obs.class]
  if not name then return nil end
  if classes[name] == nil then
    local ok, cls = pcall(include, "classes/" .. name)
    if not ok then wb.log("class file " .. name .. ": " .. tostring(cls)) end
    classes[name] = ok and cls or false
  end
  return classes[name] or nil
end

local function guid_of(unit)
  if unit == nil or unit == "self" then return obs.guid end
  return type(unit) == "table" and unit.guid or unit
end

-- What makes our next spell cheaper or free: our own aura, by spell id, and
-- the spells it is for (`all` of ours, or `only` those named). From the
-- class masks of the client's spell data, which wb.spell does not give; how
-- much it takes off is read from the aura itself.
local CHEAPER = {
  [14751] = { all = true },                                                                                          -- Inner Focus
  [33151] = { only = { ["Flash Heal"] = true, ["Smite"] = true } },                                                 -- Surge of Light
  [16870] = { only = { ["Healing Touch"] = true, ["Regrowth"] = true, ["Rejuvenation"] = true, ["Nourish"] = true, ["Lifebloom"] = true, ["Wild Growth"] = true,   -- Clearcasting, druid
                       ["Tranquility"] = true, ["Wrath"] = true, ["Starfire"] = true, ["Moonfire"] = true, ["Insect Swarm"] = true, ["Hurricane"] = true,
                       ["Starfall"] = true, ["Typhoon"] = true, ["Entangling Roots"] = true, ["Force of Nature"] = true, ["Thorns"] = true } },
}
local COST_LESS = 108   -- the aura: a share more or less, here of the price
-- What the spell takes from us now: its cost, less what an aura of ours takes off.
local function price_of(f)
  local price = cost(f)
  if price <= 0 or f.power_type ~= 0 then return price end
  for _, a in ipairs(auras_of(obs.guid)) do
    local cheap = CHEAPER[a.spell]
    if cheap and (cheap.all or cheap.only and cheap.only[f.name]) then
      local g = fact(a.spell)
      for i = 1, 3 do if g and g.auras[i] == COST_LESS and (g.points[i] or 0) < 0 then price = price * math.max(0, 1 + g.points[i] / 100) end end
    end
  end
  return price
end

-- Whether we have given up on a unit for now: no line of sight to it from
-- anywhere we could reach. Policies choosing a target should pass it over.
-- Control that any damage ends.
local BRITTLE = { "Sap", "Freezing Trap Effect", "Freezing Arrow Effect", "Polymorph", "Wyvern Sting", "Repentance",
                  "Hibernate", "Shackle Undead", "Blind", "Gouge", "Seduction" }
local function brittle(guid)
  for _, name in ipairs(BRITTLE) do
    if c.aura(guid, name) then return true end
  end
  return false
end

-- For the policies, which may ask on a tick the engine has not run: read afresh.
function M.held(guid)
  aura_cache[guid] = nil
  return brittle(guid)
end

-- One of our own group turned against us (charmed, possessed): it reads as a
-- hostile player, and dies of our damage like any other (Baxbel, a healer,
-- under Arugal's curse in Shadowfang Keep, 25 Dec 13:27: 517 of its 595
-- health went to our own dots, demon, Thunder Clap and Multi-Shot). It comes
-- back by itself, so it is never harmed, only held.
local function turned(u)
  return type(u) == "table" and u.in_party and u.is_player and u.hostile and not u.dead or false
end
-- What may still be pressed at such a one: it holds, and does no harm to speak of.
local HOLDS = { ["Polymorph"] = true, ["Fear"] = true, ["Hibernate"] = true, ["Cyclone"] = true, ["Hex"] = true, ["Repentance"] = true,
                ["Wyvern Sting"] = true, ["Sap"] = true, ["Blind"] = true, ["Hammer of Justice"] = true, ["Seduction"] = true,
                ["Silence"] = true, ["Counterspell"] = true, ["Spell Lock"] = true }

-- Blows that land on everything around: not pressed next to somebody asleep.
local AREA = { ["Thunder Clap"] = true, ["Cleave"] = true, ["Whirlwind"] = true, ["Sweeping Strikes"] = true,
               ["Bladestorm"] = true, ["Blade Flurry"] = true, ["Fan of Knives"] = true, ["Consecration"] = true,
               ["Multi-Shot"] = true, ["Explosive Trap"] = true, ["Volley"] = true }
-- And these too beside one of ours turned against us.
local WIDE = { ["Arcane Explosion"] = true, ["Cone of Cold"] = true, ["Blizzard"] = true, ["Flamestrike"] = true, ["Dragon's Breath"] = true,
               ["Blast Wave"] = true, ["Hellfire"] = true, ["Rain of Fire"] = true, ["Seed of Corruption"] = true, ["Shadowflame"] = true,
               ["Chain Lightning"] = true, ["Thunderstorm"] = true, ["Fire Nova"] = true, ["Magma Totem"] = true, ["Hurricane"] = true,
               ["Starfall"] = true, ["Typhoon"] = true, ["Swipe (Bear)"] = true, ["Swipe (Cat)"] = true, ["Holy Nova"] = true,
               ["Mind Sear"] = true, ["Divine Storm"] = true, ["Holy Wrath"] = true, ["Avenger's Shield"] = true, ["Shockwave"] = true,
               ["Retaliation"] = true, ["Death and Decay"] = true, ["Blood Boil"] = true, ["Pestilence"] = true, ["Howling Blast"] = true }
local function turned_near(target)
  for _, u in ipairs(obs.units) do
    if turned(u) and (u.distance < 12 or target and target.x and (u.x - target.x) ^ 2 + (u.y - target.y) ^ 2 < 144) then return true end
  end
  return false
end
local function sleeper_near(target)
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and (not target or u.guid ~= target.guid) and
       (u.distance < 10 or target and (u.x - target.x) ^ 2 + (u.y - target.y) ^ 2 < 100) and brittle(u.guid) then
      return true
    end
  end
  return false
end

-- What a point of each stat is worth to whom, by the item's own numbers (the
-- server's stat types), `heal`, `spell` and `ap` from the spells on it while
-- worn, `armor`, `fire` (resistance) and `dps`. A policy that knows our job sets
-- memory.job; else the class tells it, where one class does one thing.
local WORTH = {
  caster = { [45] = 1, spell = 1, [5] = 0.4, [6] = 0.1, [7] = 0.1, [43] = 0.4, [18] = 0.8, [31] = 0.8, [21] = 0.6, [32] = 0.6, [36] = 0.6, crit = 0.6 },
  healer = { [45] = 1, heal = 1, [5] = 0.6, [6] = 0.4, [7] = 0.1, [43] = 2, [21] = 0.4, [32] = 0.4, [36] = 0.6, crit = 0.4 },
  melee = { [4] = 1.6, [3] = 1.4, [38] = 1, ap = 1, [7] = 0.2, [31] = 1.5, [32] = 1.2, [37] = 1.5, [44] = 1, [36] = 1, crit = 1.2, dps = 6 },
  ranged = { [3] = 2.2, [38] = 1, ap = 1, [7] = 0.2, [5] = 0.2, [31] = 1.2, [32] = 1, [44] = 1, [36] = 1, crit = 1 },
  tank = { [7] = 1.5, [12] = 1.5, [13] = 1, [14] = 1, [15] = 0.5, [4] = 0.6, [3] = 0.6, [31] = 0.6, [37] = 0.8, ap = 0.2, armor = 0.08, fire = 0.3, dps = 3 },
}
local JOB = { [3] = "ranged", [4] = "melee", [8] = "caster", [9] = "caster" }
local function class_bit(facts, class)
  return not facts.classes or math.floor(facts.classes / 2 ^ (class - 1)) % 2 == 1
end
-- nil: we cannot tell (no job, no stats from this client, or none it names, as
-- on a green "of the Bear"). 0: made for others (spell power for a warrior).
local function worth(o, entry)
  local job, facts = memory.job or JOB[o.class], M.item(entry)
  local w = job and WORTH[job]
  if not w or not facts or not facts.stats then return nil end
  if not class_bit(facts, o.class) then return 0 end
  local sum, any, magic, body = 0, false, false, false
  local function add(kind, n)
    any = true
    sum = sum + (w[kind] or 0) * n
    if kind == 5 or kind == 6 or kind == 43 or kind == 45 or kind == "spell" or kind == "heal" then magic = true end
    if kind == 3 or kind == 4 or kind == 38 or kind == "ap" or kind == 12 or kind == 13 or kind == 14 then body = true end
  end
  for kind, n in pairs(facts.stats) do if n ~= 0 then add(kind, n) end end
  for _, id in ipairs(facts.worn_spells or {}) do
    local s = wb.spell and wb.spell(id)
    for i, aura in ipairs(s and s.auras or {}) do
      local n = s.points and s.points[i] or 0
      if aura == 13 then add("spell", n) elseif aura == 135 then add("heal", n)
      elseif aura == 85 then add(43, n) elseif aura == 99 or aura == 124 then add("ap", n)
      elseif aura == 189 then add("crit", n) end
    end
  end
  if not any then return nil end
  local caster = job == "caster" or job == "healer"
  if caster and body and not magic or not caster and magic and not body then return 0 end
  if w.armor and facts.class == 4 then sum = sum + (facts.armor or 0) * w.armor end
  if w.fire and facts.resist then sum = sum + (facts.resist[2] or 0) * w.fire end
  local shoots = facts.inventory_type == 15 or facts.inventory_type == 26
  if facts.class == 2 then sum = sum + (facts.dps or 0) * (w.dps or job == "ranged" and shoots and 6 or 0) end
  return sum
end
M.worth, M.JOB, M.class_bit = worth, JOB, class_bit

-- Where stats are not known: item level and quality stand in for them, with
-- armour, and a weapon's damage for whoever swings or shoots it.
local CASTS = { [5] = true, [8] = true, [9] = true }
-- A piece worn to nothing (durability 0 of some): it counts as nothing until
-- mended, neither put on nor held against a better one (24 Dec: a Scout's
-- Blade at 0 of 65 was put on again and again).
function M.broken(item)
  return item ~= nil and (item.max_durability or 0) > 0 and (item.durability or 1) == 0
end

function M.value(o, facts)
  local base = (facts.item_level or 0) * 2 + (facts.quality or 0) * 6
  if facts.class == 2 then
    local ranged = facts.inventory_type == 15 or facts.inventory_type == 26 or facts.inventory_type == 25
    if CASTS[o.class] and not (ranged and facts.subclass == 19) then return base + (facts.dps or 0) end
    if o.class == 3 and not ranged then return base + (facts.dps or 0) end
    return base * 0.2 + (facts.dps or 0) * 10
  end
  return base + (facts.armor or 0) * (CASTS[o.class] and 0.3 or 0.6)
end

-- The one rule for what is better to wear (combat.upgrade, errands' wear,
-- sell and buy, artisan orders): how much `new` betters `old` (an entry, or
-- nil for an empty place); above 0 when it does, nil when we cannot tell yet.
-- A piece made for others (worth 0) never betters anything. Where both are
-- scored, the score decides, by more than 3%; else value(). (24 Dec: rogues
-- put a Shepherd's Girdle on by item level and a Deviate Scale Belt back by
-- the score, every five minutes.)
function M.gain(o, new, old, off)
  local nf = M.item(new)
  if not nf then return nil end
  -- The server said we can never use it (errands, equip refusal 10 or 11).
  if memory.never_wear and memory.never_wear[new] then return -1 end
  local nw = worth(o, new)
  if nw == 0 then return -1 end
  if not old and not off then return M.value(o, nf) end
  -- What it takes off: one piece, or a two-hander's two (`off`, the other hand).
  local was, scored, made_for_others = 0, nw ~= nil, false
  local vals = 0
  for _, e in ipairs({ old or false, off or false }) do
    if e then
      local f = M.item(e)
      if not f then return nil end
      local w = worth(o, e)
      if w == 0 then made_for_others = true end
      if w then was = was + w else scored = false end
      vals = vals + M.value(o, f)
    end
  end
  local by_value = M.value(o, nf) - vals
  if made_for_others and not off then return math.max(by_value, 0) + 1 end   -- it took off a piece made for others
  -- By the score: a win by more than 3% is 0.6 and what it wins by in points
  -- (errands asks for more than 0.5), anything less is no gain.
  if scored then return nw > was * 1.03 and 0.6 + nw - was or 0 end
  return by_value
end

-- One of ours turned against us is passed over by every policy that asks.
function M.avoided(o, guid)
  for _, u in ipairs(o.units or {}) do if u.guid == guid then if turned(u) then return true end break end end
  local till = memory.avoid and memory.avoid[guid]
  return till ~= nil and o.tick < till and till - o.tick < 5000
end

-- ---------------------------------------------------------------- helpers

-- The spell id of the highest rank known, or nil.
function c.known(name)
  local s = book[name]
  return s and s.id
end

-- The aura of that name on a unit (nil: ourselves), or nil. `mine`: only one we cast.
function c.aura(unit, name, mine)
  for _, a in ipairs(auras_of(guid_of(unit))) do
    local f = fact(a.spell)
    if f and f.name == name and (not mine or a.mine) then return a end
  end
  return nil
end

function c.has(name)
  return c.aura(nil, name) ~= nil
end

-- Magic (the client's dispel type 1) on one of ours that keeps them from
-- acting: confused (5), feared (7), stunned (12), rooted (26), silenced
-- (aura 27, mechanic 9). Not a slow: it is laid again with every bolt.
local MAGIC = 1
local HOLDS_US = { [5] = true, [7] = true, [12] = true, [26] = true, [27] = true }
local GLOBAL = 1.5      -- seconds: the global cooldown (Spell.dbc). What ends sooner is not worth the press.
local function magic_hold(guid)
  local found
  for _, a in ipairs(auras_of(guid)) do
    local f = a.harmful and fact(a.spell)
    if f then
      -- Taking this off silences whoever does it, and which magic goes is chance.
      if f.name == "Unstable Affliction" then return nil end
      local left = a.remaining or 0
      if f.dispel == MAGIC and not (left > 0 and left <= GLOBAL) then
        local holds = f.mechanic == 9
        for i = 1, 3 do if HOLDS_US[f.auras[i]] then holds = true end end
        if holds then found = f.name end
      end
    end
  end
  return found
end
-- Takes such magic off one of ours with `name`: who matters most to the match
-- first (c.favour), then the nearest; ourselves when nobody else is held.
function c.free_friend(name)
  if not c.ready(name) then return false end
  local best, why, most
  for _, u in ipairs(obs.units) do
    if u.is_player and u.hostile == false and not u.dead and u.health > 1 and u.distance <= c.range(name, true) and c.sees(u) ~= false then
      local held_by = magic_hold(u.guid)
      local worth = held_by and c.favour(u)
      if held_by and (not best or worth > most or (worth == most and u.distance < best.distance)) then best, why, most = u, held_by, worth end
    end
  end
  if not best then why = magic_hold(obs.guid) end
  if not why or not c.cast(name, best or "self") then return false end
  if memory.pressed_at == obs.tick then wb.log(string.format("dispel: %s off one of ours, mana %d%%", why, c.mana * 100)) end
  return true
end

-- Magic on an enemy worth taking off: what swallows damage (69), makes immune
-- (39, 40), or heals over time (8). Not Divine Shield: under it nothing of ours
-- lands. Which magic goes is chance (the server picks), so among many buffs a
-- press may take another.
-- Once for each time it is put up: a press resisted is not made again until the
-- enemy lays it anew. (26 Dec, 07:53 to 08:58: 180 of 518 presses were at what
-- had just been pressed at; a shaman of 21 pressed Purge eleven times in fifteen
-- seconds, 77% to 45% mana, at a Wild Regeneration that heals 380 in all.)
local SHELTERS = { [8] = true, [39] = true, [40] = true, [69] = true }
function c.strip(name, unit)
  if not unit or not unit.hostile or not c.ready(name) then return false end
  if not obs.in_combat or type(memory.stripped) ~= "table" then memory.stripped = {} end
  local tried = memory.stripped
  local why, key, ends
  for _, a in ipairs(auras_of(unit.guid)) do
    local f = not a.harmful and fact(a.spell)
    if f and f.name == "Divine Shield" then return false end
    if f and f.dispel == MAGIC and not ((a.remaining or 0) > 0 and a.remaining <= GLOBAL) then
      -- When this laying of it runs out (untimed: 0). A later end than the one
      -- we pressed at is a new laying; the global cooldown lies between any two
      -- presses of ours, so less than that is only the clock's grain.
      local k = unit.guid .. ":" .. a.spell
      local stops = (a.remaining or 0) > 0 and obs.tick / 4 + a.remaining or 0
      if not (tried[k] and stops <= tried[k] + GLOBAL) then
        for i = 1, 3 do if SHELTERS[f.auras[i]] then why, key, ends = f.name, k, stops end end
      end
    end
  end
  if not why or not c.cast(name, unit) then return false end
  if memory.pressed_at == obs.tick then
    tried[key] = ends
    wb.log(string.format("strip: %s off the enemy, mana %d%%", why, c.mana * 100))
  end
  return true
end

-- Known, off cooldown, affordable and not just refused.
function c.ready(name)
  local s = book[name]
  local f = s and fact(s.id)
  if not f then return false end
  local price = price_of(f)
  if price > 0 and (f.power_type ~= obs.power_type or price > obs.power) then return false end
  if wb.cooldown(s.id) > 0 then return false end
  local cool = memory.cool[s.id]
  if cool and obs.tick < cool and cool - obs.tick < 4000 then return false end
  local r = memory.shy[s.id]
  return not (r and obs.tick >= r.at and obs.tick - r.at < r.wait and (not r.form or r.form == form()))
end

-- How far the named spell reaches (on a friend when `friend`), or nil if unknown.
-- What two bodies add to a spell's reach, for one we keep out of the reach of
-- (dungeon/aloof.lua, memory.aloof): the server measures from edge to edge,
-- the boss's strike about him from his middle. Thirty yards of ours are 33.7
-- to Broggok, his Poison Bolt ends at thirty. (dg5a, 2026-12-26 04:16:54:
-- three stepped in to 26 for their spells, three bolts each on them, 1,500
-- every three seconds; the warlock dead of it after him.) Nobody else: there
-- the four yards kept in hand are for foes on the move.
-- And for one our way leads no nearer to (M.fight, below), while we stand there. (Ghaz'an, the
-- Underbog, dg5a-ubog-pk5, 26 Dec 2026, 21:30:20 to 21:31:50: mage and warlock 34.3 yards off,
-- hunter 34.9, where the walkway ended for them, asking for the way each tick; the tank took him
-- from 98% to 47% without a spell of theirs. His reach is 4.2 and ours 1.5: a bolt went to 35.7.)
local function girth_of(unit)
  local n = memory.no_nearer
  if type(n) == "table" and unit and n.guid == unit.guid and type(unit.reach) == "number" and not obs.moving and
     (obs.x - n.x) ^ 2 + (obs.y - n.y) ^ 2 < 1 then return math.max(0, math.min(unit.reach, 8)) + 1.5 end
  local a = memory.aloof
  if type(a) ~= "table" or a.out ~= true or a.guid == nil or not unit or a.guid ~= unit.guid or type(unit.reach) ~= "number" then return 0 end
  return math.max(0, math.min(unit.reach, 8)) + 1.5
end

function c.range(name, friend)
  local s = book[name]
  local f = s and fact(s.id)
  if not f then return nil end
  return friend and f.range_friend > 0 and f.range_friend or f.range
end

-- Presses the named spell: on `target` (a unit from obs.units, "self", or
-- nil for a spell that needs none). opts.off_gcd: not held back by the
-- global cooldown (interrupts). opts.still: must stand still although it
-- has no cast time (channels). opts.repeating: it keeps firing by itself
-- (Auto Shot) and never reports a launch. Returns true when it used the tick.
local press_tag   -- On the presses an adviser asked for, so the press ledger and recordings tell them apart.
-- What holds us this tick, from our own auras: "stun" (stunned, feared,
-- confused, charmed: nothing can be cast), "silence" (no spell that costs
-- mana), or nil. A press then is a refusal the stream hears (108 stunned, 104
-- silenced: 38 of some 1,300 caster presses on lab3, 22 Dec).
local HOLD = { [5] = "stun", [6] = "fear", [7] = "fear", [12] = "stun", [60] = "stun", [27] = "silence" }
-- Made to be pressed while held: these under any hold, and the ones that
-- break a fear only under a fear (Will of the Forsaken under a stun was
-- refused four times on wsg, 22 Dec).
local FREE = { ["Every Man for Himself"] = true, ["Ice Block"] = true,
               ["Divine Shield"] = true, ["Divine Protection"] = true, ["Hand of Protection"] = true,
               ["Barkskin"] = true, ["Pain Suppression"] = true, ["Dispersion"] = true }
local FREE_FEAR = { ["Will of the Forsaken"] = true, ["Berserker Rage"] = true }
local held_tick, held_now
local function held()
  if held_tick == obs.tick then return held_now end
  held_tick, held_now = obs.tick, nil
  local rank = { silence = 1, fear = 2, stun = 3 }
  for _, a in ipairs(auras_of(obs.guid)) do
    local f = a.harmful ~= false and fact(a.spell)
    for _, aura in ipairs(f and f.auras or {}) do
      local h = HOLD[aura]
      if h and (not held_now or rank[h] > rank[held_now]) then held_now = h end
    end
  end
  return held_now
end

-- Whether a policy finds us unable to act this tick: confused (5), feared (7), stunned (12, 60), or in an
-- Ice Block of our own, which the server counts as a stun though it is no harm.
local HELPLESS = { [5] = true, [7] = true, [12] = true, [60] = true }
function M.helpless(o)
  for _, a in ipairs(wb.auras(o.guid) or {}) do
    local f = wb.spell(a.spell)
    for _, aura in ipairs(f and f.auras or {}) do if HELPLESS[aura] then return true end end
  end
  return false
end

-- Whether our class, as it last fought, does so in arm's reach: M.fight then keeps the weapon swinging and closes in
-- by itself. False as well before the first fight, when it is not known yet.
function M.at_hand() return c.ranged == false end

-- A spell that stops whom it hits: an aura of confuse (5), fear (7), stun
-- (12), root (26) or snare (33).
local STOPS = { [5] = true, [7] = true, [12] = true, [26] = true, [33] = true }
local function stops_it(f)
  for i = 1, 3 do if f and f.auras and STOPS[f.auras[i]] then return true end end
  return false
end

-- An effect pressed on a unit and gone from it before its time (missed,
-- resisted, dispelled, the unit immune) twice is not pressed on that unit
-- again in this fight. (Gnomeregan, 24 Dec: a warlock pressed Curse of Agony
-- 11 times and Corruption 8 times on Arcane Nullifier X-21s.) For what c.dot
-- keeps up, and for any spell that only lays an effect on an enemy (a curse,
-- a mark), however it is pressed. Not control (a mechanic): that breaks on
-- damage by design. Not a strike in arm's reach (Wing Clip, Sunder Armor).
local function lays_effect(f)
  if not f or (f.duration or 0) <= 0 or (f.mechanic or 0) ~= 0 then return false end
  local any = false
  for _, e in ipairs(f.effects or {}) do
    if e == 6 then any = true elseif e ~= 0 then return false end
  end
  return any
end
-- True: leave it (shown within three seconds of the press, or shed twice).
local function shed(name, s, unit)
  if not obs.in_combat then memory.fell = nil end
  local was = memory.fell and memory.fell[unit.guid] and memory.fell[unit.guid][s.id]
  if not was then return false end
  if was.at and obs.tick >= was.at and obs.tick - was.at < 12 then return true end
  if was.at and not c.aura(unit, name, true) then
    local f = fact(s.id)
    local lasts = f and (f.duration or 0) > 0 and f.duration * 4 or 0
    if obs.tick >= was.at and obs.tick - was.at < lasts - 4 then
      was.n = was.n + 1
      if was.n == 2 then wb.log(name .. " gone from " .. tostring(unit.guid) .. " before its time twice: not on it again this fight") end
    end
    was.at = nil
  end
  return was.n >= 2
end

-- The casters' presses that cost no global cooldown by the spell data (Spell.dbc, field 206 is 0),
-- whoever presses them: the next spell need not wait. (Mages of the dungeon parties, recordings of 25 to 27
-- Dec 2026: after 695 Icy Veins the next spell began 1.5 s later in the middle, all of it for nothing.)
-- The client says it for every spell (wb.spell's `gcd`, seconds, 0 for none); these names are for one that does not yet.
local NO_GCD = { ["Icy Veins"] = true, ["Cold Snap"] = true, ["Elemental Mastery"] = true, ["Power Infusion"] = true,
                 ["Barkskin"] = true, ["Blood Fury"] = true }

function c.cast(name, target, opts)
  if obs.dead or obs.ghost or obs.health <= 0 then return false end   -- 23: the dead cast nothing
  if not FREE[name] then
    local h = held()
    if h == "stun" or (h == "fear" and not FREE_FEAR[name]) then return false end
    local locked = memory.locked and obs.tick >= memory.locked and obs.tick - memory.locked < 12
    if h == "silence" or locked then
      local s = book[name]
      local f = s and fact(s.id)
      if f and f.power_type == 0 and (f.cost > 0 or f.cost_percent > 0) then return false end
    end
  end
  if AREA[name] and sleeper_near(type(target) == "table" and target or nil) then return false end
  if not HOLDS[name] and turned(target) then return false end
  if (AREA[name] or WIDE[name]) and turned_near(type(target) == "table" and target or nil) then return false end
  if c.waiting or not c.ready(name) then return false end
  local s = book[name]
  local f = fact(s.id)
  if M.spared and type(target) == "table" and M.spared(target.guid, f) then return false end   -- a policy holds it back (dungeon/held_back.lua)
  local no_gcd = opts and opts.off_gcd
  if type(f.gcd) == "number" then no_gcd = no_gcd or f.gcd == 0 else no_gcd = no_gcd or NO_GCD[name] end
  if not c.free and not no_gcd then return false end
  local unit = type(target) == "table" and target or nil
  -- Not a strike in arm's reach: a dodge or a parry is everyday there.
  local kept = unit and unit.hostile ~= false and unit.guid ~= obs.guid and f and (f.range or 0) > 6 and
               ((opts and opts.kept) or lays_effect(f))
  if unit and unit.hostile ~= false and barred(s.id, unit) then return false end
  if kept and shed(name, s, unit) then return false end
  if unit then
    local reach = math.max(unit.hostile == false and f.range_friend > 0 and f.range_friend or f.range, 5) - 0.5 + (unit.hostile ~= false and (f.range or 0) > 6 and girth_of(unit) or 0)
    -- The server measures a least range between the two bodies' edges, about
    -- three yards less than between centres: Charge, Multi-Shot and Arcane
    -- Shot were refused as too close (128) on wsg, 22 Dec.
    if unit.distance > reach or (f.range_min > 0 and unit.distance < f.range_min + 3) then return false end
  end
  -- A player running away: a cast that takes time lands out of range (97: on
  -- wsg, 22 Dec, Lightning Bolt, Immolate, Starfire and Frostbolt pressed at
  -- 18-25 yards were refused at 40). Leave it to what is instant.
  if unit and unit.hostile and unit.is_player and unit.moving and f.cast_time > 0 then
    local was = memory.dist_was and memory.dist_was[unit.guid]
    local reach = math.max(f.range, 5) - 0.5
    if was and unit.distance > was + 0.2 and unit.distance + 5 * f.cast_time > reach then return hold_for(unit, reach) end
  end
  -- A long cast at a player on the move near the edge of reach and not
  -- coming our way: a step or two more and it lands out of range (wsg, 22
  -- Dec 22:46-23:01: 11 casts refused 97 after they started, most at targets
  -- that began to run after the press).
  if unit and unit.is_player and unit.moving and f.cast_time >= 1.5 then
    local reach = math.max(unit.hostile == false and f.range_friend > 0 and f.range_friend or f.range, 5)
    local was = memory.dist_was and memory.dist_was[unit.guid]
    if unit.distance > 0.8 * reach and not (was and unit.distance < was - 0.1) then return hold_for(unit, reach) end
  end
  -- Where any player on the move will be when the cast ends, at the pace it
  -- went last tick (wsg, 22 Dec 22:18-22:33: casts and heals pressed at 16-33
  -- yd were refused at 39-48, the target going 8-10 yd/s, mounted or in a
  -- form; heals at teammates as well as bolts at enemies).
  if unit and unit.is_player and unit.moving and f.cast_time > 0 and unit.x then
    local spot = c.ahead(unit, f.cast_time)
    local reach = math.max(unit.hostile == false and f.range_friend > 0 and f.range_friend or f.range, 5) - 0.5
    if spot and (spot[1] - obs.x) ^ 2 + (spot[2] - obs.y) ^ 2 > reach * reach then return hold_for(unit, reach) end
  end
  -- No line of sight to this unit in the last three seconds, and we have not
  -- moved since: nothing else at it either (47: heals went at the same
  -- teammate behind a pillar one spell after another, a global cooldown apart).
  if unit and unit.hostile ~= false and unseen(unit) then return false end
  local blind = memory.blind
  if unit and blind and blind.guid == unit.guid and obs.tick >= blind.tick and obs.tick - blind.tick < 12 and
     blind.x and (obs.x - blind.x) ^ 2 + (obs.y - blind.y) ^ 2 < 9 then return false end
  -- The server called it no target of ours a moment ago (an Ice Block, a
  -- Divine Shield, dead): nothing more at it for two seconds.
  local bad = memory.untargetable
  if unit and bad and bad.guid == unit.guid and obs.tick >= bad.tick and obs.tick - bad.tick < 8 then return false end
  -- No line of sight now, by the map: not pressed, and treated as the
  -- server's refusal would be (close in; an enemy we cannot reach is left).
  if unit and c.sees(unit) == false then
    local b = memory.blind
    if not (b and b.guid == unit.guid and obs.tick >= b.tick and obs.tick - b.tick < 12) then went_blind(unit.guid) end
    return false
  end
  -- A cast that takes time at a player on the move: the server asks for
  -- sight again when it ends. Where the player will be by then, at the pace
  -- of the last tick (at most 8 yd/s), must be in sight too (wsg, 22 Dec
  -- 21:54-22:09: 10 of 25 sight refusals were clear at the press and
  -- blocked by its end).
  if unit and f.cast_time > 0 and unit.moving and wb.sight then
    local spot = c.ahead(unit, f.cast_time)
    if spot and wb.sight(spot[1], spot[2], spot[3]) == false then return false end
  end
  -- Behind us: the server refuses nearly everything at what we do not face. On
  -- the run it has to wait; standing, turn first and press on the next tick.
  -- An escape's press at the chaser ({ turn = true }, class files' escape),
  -- only one that stops it (a snare, root, stun, fear or daze-like confuse),
  -- never damage (Thrall, 23 Dec):
  -- stop and turn even on the run, and press on the next tick (Varian, 23 Dec:
  -- in flight the chaser is behind us, so a stun or snare never fired).
  -- A press that needs no facing ({ any_facing = true }: a taunt) goes as it
  -- is (dga run 11, 23 Dec: what went for the healer stood behind the tank,
  -- and Taunt was pressed in none of 7 tank stories).
  if unit and unit.hostile and not (opts and opts.any_facing) and math.abs(unit.bearing or 0) > 1.4 then
    if obs.moving and not (opts and opts.turn and stops_it(f)) then return false end
    if obs.moving then wb.stop() memory.halted = obs.tick end
    wb.face_unit(unit.guid)
    return true
  end
  if (f.cast_time > 0 or (opts and opts.still)) and memory.walked == obs.tick then return false end
  -- On the move, or, for a spell at someone, a walk ordered that has not
  -- started yet (a route left): stop first, or the step breaks the cast. A
  -- mount or a form on the way is cast with the route still to walk.
  if (f.cast_time > 0 or (opts and opts.still)) and (obs.moving or (unit and (obs.move_remaining or 0) > 0.5)) then
    if c.closing and unit and unit.hostile ~= false then return false end   -- keep running; cast on arrival
    wb.stop()
    memory.halted = obs.tick
    return true
  end
  if opts and opts.repeating then
    memory.repeating, memory.repeated_at = s.id, obs.tick
    wb.cast(s.id, unit and unit.guid or obs.guid)
    return true
  end
  memory.pressed_spell, memory.pressed_at = s.id, obs.tick
  memory.pressed_on = unit and unit.guid or nil
  memory.pressed_from = { tick = obs.tick, x = obs.x, y = obs.y, form = form() }
  if kept then
    memory.fell = memory.fell or {}
    memory.fell[unit.guid] = memory.fell[unit.guid] or {}
    local was = memory.fell[unit.guid][s.id] or { n = 0 }
    was.at = obs.tick
    memory.fell[unit.guid][s.id] = was
  end
  if not no_gcd then memory.pressed_before, memory.pressed = memory.pressed, obs.tick end
  if target == "self" then wb.cast(s.id, obs.guid, press_tag)
  elseif unit then wb.cast(s.id, unit.guid, press_tag)
  else wb.cast(s.id, nil, press_tag) end
  c.waiting = true
  return true
end

-- Keeps a buff on ourselves.
function c.buff(name, opts)
  local s = book[name]
  if not s or c.has(name) then return false end
  -- Not asked twice within half a minute: an aura we cannot see (a stronger
  -- one in its place, a gap in what the server showed us) must not drain us.
  memory.buffed = memory.buffed or {}
  local at = memory.buffed[s.id]
  if at and obs.tick >= at and obs.tick - at < 120 then return false end
  -- On ourselves by name: with no target the server takes whatever is
  -- selected, a teammate out of range or behind a wall (97 and 47 on wsg).
  if not c.cast(name, "self", opts) then return false end
  if memory.pressed_spell == s.id and memory.pressed_at == obs.tick then memory.buffed[s.id] = obs.tick end
  return true
end

-- Keeps our own damage-over-time or curse on a unit. Remembers the press for
-- three seconds, to cover the time it takes to land and show. One gone from
-- the unit before its time twice is left off it for the fight (c.cast, kept).
local KEPT = { kept = true }
function c.dot(name, unit)
  unit = unit or enemy
  local s = book[name]
  if not s or not unit or c.aura(unit, name, true) then return false end
  memory.dots = memory.dots or {}
  local mine = memory.dots[s.id]
  if mine and mine.guid == unit.guid and obs.tick >= mine.tick and obs.tick - mine.tick < 12 then return false end
  if not c.cast(name, unit, KEPT) then return false end
  if memory.pressed_spell == s.id and memory.pressed_at == obs.tick then
    memory.dots[s.id] = { guid = unit.guid, tick = obs.tick }
  end
  return true
end

-- A creature immune to a school or to all (aura 39) for longer than its cast has left: an
-- interrupt is lost on it. (Arcanist Doan casts Detonation, five seconds, inside Arcane Bubble,
-- eight; Bolvar's and Varian's find.) Creatures only: wb.spell does not say which schools an aura is
-- against, and a player under a Hand of Protection, blows only, can be stopped by a spell.
local function safe(unit)
  if unit.is_player then return false end
  for _, a in ipairs(auras_of(unit.guid)) do
    local f = fact(a.spell)
    for i = 1, 3 do
      if f and f.auras and f.auras[i] == 39 and (type(a.remaining) ~= "number" or a.remaining < 0 or a.remaining >= (unit.cast_remaining or 0)) then return true end
    end
  end
  return false
end

-- Stops an enemy's cast with the first of the named spells that can. Each
-- within its own reach: a cast that mends first, then one that burns our mana; with one in the fight there
-- that mends its fellows, no other creature's (menders.lua: the button is
-- kept for its mends, not spent on its bolts); else the nearest.
-- A boss we keep aloof from is reached a little further off, as in c.cast.
function c.interrupt(...)
  local menders, stoppable = include("menders"), include("stoppable")
  for _, unit in ipairs(obs.units) do menders.see(unit) end
  for _, name in ipairs({ ... }) do
    if c.ready(name) then
      local reach = math.max(c.range(name) or 0, 5)
      local mending, player, nearest
      local most = 0
      for _, unit in ipairs(obs.units) do
        if unit.hostile and not unit.dead and unit.casting_spell and (unit.cast_remaining or 0) > 0.3 and unit.distance <= reach + (reach > 6 and girth_of(unit) or 0) and
           stoppable.can(unit.casting_spell) and not safe(unit) then
          local what = menders.casting(unit)
          if what and (what > most or what == most and unit.distance < mending.distance) then mending, most = unit, what end
          if unit.is_player and (not player or unit.distance < player.distance) then player = unit end
          if not nearest or unit.distance < nearest.distance then nearest = unit end
        end
      end
      local who = mending or nearest
      if who and not mending and not who.is_player and menders.about(obs, reach, M.held) then who = player end
      if who and c.cast(name, who, { off_gcd = true }) then
        if memory.pressed_at == obs.tick then stoppable.pressed(obs, who, memory.pressed_spell) end
        return true
      end
    end
  end
  return false
end

-- Whether the named spell kills it for certain: its least damage by the spell data (effect 2),
-- without spell power, is all the health it has left.
function c.kills(name, unit)
  local s = book[name]
  local f = s and fact(s.id)
  if not f or not unit or (unit.health or 0) <= 0 then return false end
  for i = 1, 3 do
    if f.effects and f.effects[i] == 2 and f.points and (f.points[i] or 0) >= unit.health then return true end
  end
  return false
end

-- How many living enemies stand within `yards` of us.
function c.enemies(yards)
  local n = 0
  for _, unit in ipairs(obs.units) do
    if unit.hostile and not unit.dead and unit.health > 1 and unit.distance <= yards then n = n + 1 end
  end
  return n
end

-- Whether a creature that looks at us is another's by the server's own threat list: for the length
-- of a cast it turns to whom the spell is for (Varian's find). False where the list is not known.
function c.only_looks(unit)
  local t = not unit.is_player and wb.threat and wb.threat(unit.guid)
  return type(t) == "table" and type(t.holder) == "string" and string.lower(t.holder) ~= string.lower(obs.guid)
end

-- Whether any enemy within `yards` is on us in melee. One that only turned to cast at us is not.
-- (Mages in the dungeon parties, recordings of 25 to 27 Dec 2026: 27 of 317 Frost Novas at such.)
function c.pressed_by_melee(yards)
  for _, unit in ipairs(obs.units) do
    if unit.hostile and not unit.dead and unit.targeting_me and unit.distance <= (yards or 8) and
       not (unit.casting_spell and c.only_looks(unit)) then return unit end
  end
  return nil
end

-- The nearest enemy player on us at least `levels` above us (default four),
-- and how many such are on us; nil when there is none. Such a player kills a
-- resident in a median 17 s, before any slow lands (Tirion, 23 Dec: 80 deaths
-- 17:51-20:15): the class files' evade answers it at the first hit.
function c.outclassed(levels)
  local near, n = nil, 0
  for _, u in ipairs(obs.units) do
    if u.hostile and u.is_player and not u.dead and u.targeting_me and (u.distance or 99) <= 40 and
       (u.level or 0) >= obs.level + (levels or 4) then
      n = n + 1
      if not near or u.distance < near.distance then near = u end
    end
  end
  return near, n
end

-- Whether a friendly unit is a person at a keyboard: in our group, and not one
-- of our own clients. Looked up again every five seconds.
function c.human(unit)
  if type(unit) ~= "table" or not wb.is_ours then return false end
  local seen = memory.humans
  if not seen or obs.tick < seen.tick or obs.tick - seen.tick >= 20 then
    seen = { tick = obs.tick, guids = {} }
    for _, m in ipairs(wb.group and wb.group() or obs.party or {}) do
      if m.guid and m.name and m.name ~= "" and not wb.is_ours(m.name) then seen.guids[m.guid] = true end
    end
    memory.humans = seen
  end
  return seen.guids[unit.guid] == true
end

-- How much more hurt than it is a friend counts, as a share of health: a tenth
-- for a human, to break near ties. Nothing for one more than five levels above
-- us, whose health would empty us; nor while any of ours is below half, or has
-- more enemies on it.
local friends = {}
function c.favour(unit)
  if not c.human(unit) or (unit.level or 0) > obs.level + 5 then return 0 end
  if friends.o ~= obs then
    local on = {}
    friends = { o = obs, on = on, most = 0, low = c.hp < 0.5 }
    for _, u in ipairs(obs.units) do
      if u.hostile and not u.dead and u.target then on[u.target] = (on[u.target] or 0) + 1 end
    end
    friends.most = on[obs.guid] or 0
    for _, u in ipairs(obs.units) do
      if u.is_player and u.hostile == false and not u.dead and u.health > 1 and u.max_health > 0 and
         u.distance <= 38 and not c.human(u) then
        friends.most = math.max(friends.most, on[u.guid] or 0)
        if u.health < u.max_health * 0.5 then friends.low = true end
      end
    end
  end
  if friends.low or friends.most > (friends.on[unit.guid] or 0) then return 0 end
  return 0.1
end

-- The worst-hurt friendly player within `yards` under `below` (a fraction of
-- health), ourselves included ("self"), or nil. A human wins near ties
-- (see c.favour).
function c.hurt(below, yards)
  local worst, least = nil, below
  local hidden, hidden_least = nil, below   -- out of sight or slipping out of reach: only when nobody else needs it
  if c.hp < least then worst, least = "self", c.hp end
  for _, unit in ipairs(obs.units) do
    if unit.is_player and unit.hostile == false and not unit.dead and unit.health > 1 and unit.max_health > 0 and
       unit.distance <= (yards or 38) then
      local part = unit.health / unit.max_health
      if part < below then
        part = part - c.favour(unit)
        -- Out of sight, or on the move past 80% of reach and not coming our
        -- way (a heal at them is held for range): only when nobody we can heal
        -- now needs it.
        local was = memory.dist_was and memory.dist_was[unit.guid]
        local edge = unit.moving and unit.distance > 0.8 * (yards or 38) and not (was and unit.distance < was - 0.1)
        if c.sees(unit) == false or edge then
          if part < hidden_least then hidden, hidden_least = unit, part end
        elseif part < least then worst, least = unit, part end
      end
    end
  end
  return worst or hidden
end

-- Wounds with no end by time: the server takes them off only when a tick finds
-- their bearer at full health (SpellAuraEffects.cpp, the periodic damage tick,
-- lists these ids; 38772 ends at a share of health, so full ends it too).
-- (Slave Pens, 26 Dec: 31956 does 685 to 815 every two seconds; two tanks at 17
-- and 22% when Rokmar fell died of it 14 and 16 s later, the healer drinking.)
local TO_FULL = { [31956] = true, [38801] = true, [43093] = true, [35321] = true, [38363] = true, [39215] = true, [38772] = true }
-- The worst-hurt of our party (ourselves: "self") with such a wound, in reach
-- and in sight, and the health it is short of full; or nil.
function c.wounded()
  local worst, least, missing
  local function look(who, u, part)
    if part >= 1 or least and part >= least then return end
    for _, a in ipairs(auras_of(u.guid)) do
      if TO_FULL[a.spell] then worst, least, missing = who, part, u.max_health - u.health return end
    end
  end
  look("self", obs, c.hp)
  for _, u in ipairs(obs.units) do
    if u.in_party and u.is_player and u.hostile == false and not u.dead and u.health > 1 and u.max_health > 0 and
       u.distance <= 38 and c.sees(u) ~= false then look(u, u, u.health / u.max_health) end
  end
  return worst, missing
end

-- Whether the named heal, at its least, gives `missing` health.
function c.fills(name, missing)
  local s = book[name]
  local f = s and fact(s.id)
  if not f then return false end
  for i = 1, 3 do if f.effects[i] == 10 and (f.points[i] or 0) >= missing then return true end end
  return false
end

-- What a heal gives at its least, and what it costs, by the rank we know. A
-- free one counts as one mana: then the one that gives most is worth most.
local function heal_facts(name)
  local s = book[name]
  local f = s and fact(s.id)
  if not f then return 0, 0 end
  local gives = 0
  for i = 1, 3 do if f.effects[i] == 10 then gives = math.max(gives, f.points[i] or 0) end end
  return gives, math.max(price_of(f), 1), f
end

-- The living of our own five that we see, ourselves first: { guid, unit (or
-- "self"), missing, x, y, z }. A raid's other parties are not of it: a group
-- heal does not reach them.
local function our_five()
  local list = { { guid = obs.guid, unit = "self", missing = obs.max_health - obs.health, x = obs.x, y = obs.y, z = obs.z } }
  local r = wb.roster and wb.roster()
  if type(r) ~= "table" or not r.members then return list end
  local ours = {}
  for _, m in ipairs(r.members) do if m.guid and m.subgroup == r.subgroup then ours[m.guid] = true end end
  for _, u in ipairs(obs.units) do
    if ours[u.guid] and u.is_player and u.hostile == false and not u.dead and u.health > 1 and u.max_health > 0 and u.x then
      list[#list + 1] = { guid = u.guid, unit = u, missing = u.max_health - u.health, x = u.x, y = u.y, z = u.z or obs.z }
    end
  end
  return list
end

-- Casts the group heal `name` when it mends more for its mana than the best of
-- `singles` would on the worst hurt: only health that is missing counts, for
-- both. No number of hurt is asked for; it follows from the ranks known and
-- from what each is missing (at rank 5 beside Greater Heal, three who each miss
-- a whole one; more of them where they miss less).
-- On whoever has the most missing health within the spell's radius.
function c.group_heal(name, singles)
  local gives, price, f = heal_facts(name)
  if gives <= 0 or price <= 0 or not c.ready(name) then return false end
  local five = our_five()
  local worst = 0
  for _, m in ipairs(five) do worst = math.max(worst, m.missing) end
  if worst <= 0 then return false end
  local single = 0
  for _, one in ipairs(singles) do
    local g, p = heal_facts(one)
    if g > 0 and p > 0 then single = math.max(single, math.min(g, worst) / p) end
  end
  local reach = (f.radius or 0) ^ 2
  local best, most, hurt = nil, 0, 0
  for _, at in ipairs(five) do
    local sum, n = 0, 0
    for _, m in ipairs(five) do
      if m.missing > 0 and (m.x - at.x) ^ 2 + (m.y - at.y) ^ 2 + (m.z - at.z) ^ 2 <= reach then sum, n = sum + math.min(m.missing, gives), n + 1 end
    end
    if sum > most and (at.unit == "self" or c.sees(at.unit) ~= false) then best, most, hurt = at.unit, sum, n end
  end
  if not best or most / price <= single then return false end
  if not c.cast(name, best) then return false end
  if memory.pressed_at == obs.tick then
    wb.log(string.format("group heal: %s, %d hurt, %d to mend, mana %d%%", name, hurt, most, c.mana * 100))
  end
  return true
end

-- Casts one of these heals on `target`: the ranks we know, most health for
-- their mana first; in the order given where that is equal or not known. By
-- rank, not by name: Greater Heal gives more for its mana than Flash Heal at
-- the same level, but the level 80 Alterac priests know its rank 5 beside
-- Flash Heal's rank 11: 65 health against 113 for each 1% of base mana, in
-- twice the time (Vanndar, 26 Dec; the client's spell data).
function c.thrifty(names, target)
  local order = {}
  for _, name in ipairs(names) do
    local s = book[name]
    local f = s and fact(s.id)
    if f then
      local gives, price = heal_facts(name)
      local worth = gives / price
      local at = #order + 1
      while at > 1 and order[at - 1].worth < worth do at = at - 1 end
      table.insert(order, at, { name = name, worth = worth })
    end
  end
  for _, h in ipairs(order) do if c.cast(h.name, target) then return true end end
  return false
end

-- Combo points held on a unit.
function c.combo(unit)
  return wb.combo_points(guid_of(unit or enemy))
end

-- Whether a step to x, y brings us nearer than 25 yards to a creature that
-- is hostile and not yet fighting: it would come too.
local function wakes_more(x, y)
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and not u.is_player and math.floor((u.unit_flags or 0) / 0x80000) % 2 == 0 and u.guid ~= enemy.guid and u.x and u.y and
       (not u.z or math.abs(u.z - obs.z) < 15) then
      local then_ = (u.x - x) ^ 2 + (u.y - y) ^ 2
      if then_ < 25 * 25 and then_ < (u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2 then return true end
    end
  end
  return false
end
-- Whose spells go as well at arm's length: mage and druid (a hunter's shots do not).
local AT_HAND = { [8] = true, [11] = true }
-- The turns tried, in degrees, when straight away leads to others.
local TURNS = { 0, 45, -45, 90, -90 }

-- Steps `yards` straight away from the target, at most once every three
-- seconds. For a ranged class with something rooted or slowed at its feet.
-- Not toward creatures that are not in the fight: aside then, or, with none
-- of the ways clear, no step at all. (Oultok in the Ramparts, 25 Dec
-- 14:10:05: off a frozen Darkcaster to within 23 yards of two packs; both
-- came, and the tank died.)
-- Nor to where we no longer see the target; and, a mage or druid with others of ours in the party, not at
-- all from a creature that has mana: it casts at whom it likes from where it stands. (Oultok at Shaffar and his Beacon, the
-- Mana-Tombs, 27 Dec 2026, 04:52:26: sixteen yards off behind a corner, "blocked by Ethereal_Wing.wmo",
-- and back again: the first Frostbolt twelve seconds after the Frost Nova. Bolvar's find.)
-- `flee`: for a getaway, where standing is worse: with no way clear, straight away.
function c.back_off(yards, flee)
  if not enemy or (memory.backed and obs.tick >= memory.backed and obs.tick - memory.backed < 12) then return false end
  if not flee and AT_HAND[obs.class] and not enemy.is_player and enemy.power_type == 0 and (enemy.max_power or 0) > 0 and #(obs.party or {}) > 0 then return false end
  local dx, dy = obs.x - enemy.x, obs.y - enemy.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d < 0.1 then return false end
  dx, dy = dx / d, dy / d
  for _, turn in ipairs(TURNS) do
    local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
    local x, y = obs.x + (dx * cos - dy * sin) * yards, obs.y + (dx * sin + dy * cos) * yards
    if not wakes_more(x, y) and (flee or not wb.sight or type(enemy.z) ~= "number" or
                                 wb.sight(x, y, obs.z, enemy.x, enemy.y, enemy.z) ~= false) then
      memory.backed = obs.tick
      wb.move_to(x, y, obs.z)
      return true
    end
  end
  if not flee then return false end
  memory.backed = obs.tick
  wb.move_to(obs.x + dx * yards, obs.y + dy * yards, obs.z)
  return true
end

-- Shoots the wand at `unit` (the enemy by default), if one is worn: it costs no
-- mana, for a caster that has run out. Pressed once, it repeats by itself until
-- another press or a new target; until then this only says it is shooting.
function c.wand(unit)
  unit = unit or enemy
  if not unit or not unit.hostile or not c.known("Shoot") then return false end
  local worn = false
  for _, it in ipairs(obs.items or {}) do
    if it.worn and it.slot == 17 and it.inventory_type == 26 then worn = true end
  end
  if not worn then return false end
  local w = memory.wand
  -- Still shooting: same target, nothing pressed since (a press stops it), and not long ago.
  -- A step stops a wand (wsg, 22 Dec 21:17-21:32: Shoot was 27 of 138
  -- interrupted casts, 20 of them with us moving): moving, it is not still
  -- shooting, and it is pressed only standing.
  if w and w.guid == unit.guid and obs.tick >= w.tick and obs.tick - w.tick < 40 and memory.pressed_at == w.after and
     not obs.moving then return true end
  local after = memory.pressed_at
  if not c.cast("Shoot", unit, { repeating = true, still = true }) then return false end
  if memory.repeated_at == obs.tick then memory.wand = { guid = unit.guid, tick = obs.tick, after = after } end
  return true
end

-- With no wand and no mana, the weapon: swings at `unit` once it is at our feet
-- and has us as its target, rather than standing there (21 Dec, hw: a priest
-- at 17% mana pressed nothing for 20 s and died). At most every two seconds.
function c.swing(unit)
  unit = unit or enemy
  if not unit or not unit.hostile or unit.distance > 5 or not unit.targeting_me then return false end
  if obs.attacking and obs.attack_target == unit.guid then return true end
  local at = memory.swing
  if at and obs.tick >= at and obs.tick - at < 8 then return true end
  memory.swing = obs.tick
  wb.attack(unit.guid)
  return true
end

-- Whether a step c.back_off ordered is still under way: two ticks (we turn the
-- way we walk at once, but the walk shows a tick later), then for as long as
-- we walk, at most three seconds.
local function stepping_now()
  local at, t = memory.backed, obs.tick
  return at ~= nil and t >= at and t - at < 12 and (t - at < 2 or obs.moving)
end

-- Holds still for a step c.back_off ordered: true while it runs, so the caller
-- presses nothing. A press in that time goes off facing away, is refused (134)
-- and stops the step where it began (21 Dec, hw: a mage of 14 lost every other
-- Frostbolt this way). Then once more, turning back to the target, unless
-- opts.face is false (a getaway).
function c.stepping(opts)
  local at = memory.backed
  if stepping_now() then memory.turn_back = at return true end
  local turn = at ~= nil and memory.turn_back == at
  memory.turn_back = nil
  if turn and enemy and not (opts and opts.face == false) then
    wb.face_unit(enemy.guid)
    return true
  end
  return false
end

-- ---------------------------------------------------------------- entry points

local function own_angle()
  return (tonumber(string.sub(obs.guid, -4), 16) or 0) * 2.39996
end

-- Spells whose class file keeps notes when it presses them, or that press in
-- a way of their own (on the next swing, repeating, channelled): never taken
-- from an adviser. Totems likewise.
local OURS = { ["Auto Shot"] = true, ["Shoot"] = true, ["Raptor Strike"] = true, ["Heroic Strike"] = true,
               ["Evocation"] = true, ["Drain Life"] = true, ["Drain Soul"] = true, ["Health Funnel"] = true, ["Fear"] = true, ["Summon Imp"] = true,
               ["Entangling Roots"] = true, ["Earth Shock"] = true, ["Flame Shock"] = true, ["Frost Shock"] = true }
local STILL = { ["Penance"] = { still = true }, ["Multi-Shot"] = { still = true } }
local FRESH_TICKS = 4

-- A service that leads (serve.py --lead) also says when to wait: its newest
-- answer, still fresh, is "press nothing now". Then the rotation and the
-- support presses stand back for this tick; the walk, the facing, the swing,
-- evasion, a burn and what a class must cut stay ours. Nothing waits unless
-- such a service was switched on for this character: from one that only
-- advises, and with none, this is false. (With advice on the net's own press
-- ticks only, 83% of 15,947 answers came inside the global cooldown of a press
-- the rotation had just made itself: nn, 1 Jan 2027, 45 matches.)
local function net_waits()
  local age = wb.advice_waits and wb.advice_waits()
  return type(age) == "number" and age < FRESH_TICKS
end

-- What an inference service would press now, pressed like any other: true
-- when it used the tick. There is no advice unless someone switched it on
-- (`wb ctl <name> brain input advice <socket>`), and advice that is old, not
-- in our book, at somebody we cannot see or not ready leaves the tick to the rotation.
local function advised()
  local a = c.free and wb.advice and wb.advice()
  if type(a) ~= "table" or a.age_ticks >= FRESH_TICKS then return false end
  local f = fact(a.spell)
  local s = f and book[f.name]
  local target
  if a.target == obs.guid then target = "self"
  elseif a.target then
    for _, unit in ipairs(obs.units) do
      if unit.guid == a.target and not unit.dead then target = unit end
    end
  end
  -- Masked: the net named somebody the map says we cannot see. The rotation
  -- chooses instead, and the service's count keeps these apart (nn, 24 Dec:
  -- an advised priest had 16 sight refusals in one match, its twin none).
  if type(target) == "table" and c.sees(target) == false then
    if not wb.advised("masked") then wb.advised("fell_back") end
    return false
  end
  local used = false
  if s and s.id == a.spell and (target or not a.target) and not OURS[f.name] and not string.find(f.name, "Totem", 1, true) then
    press_tag = 1
    used = c.cast(f.name, target, STILL[f.name])
    press_tag = nil
  end
  if not used then wb.advised("fell_back") return false end
  if memory.pressed_at == obs.tick then
    memory.advised_at = obs.tick
    wb.advised("pressed")
    -- The notes c.dot and c.buff would have kept.
    memory.dots, memory.buffed = memory.dots or {}, memory.buffed or {}
    if type(target) == "table" then memory.dots[a.spell] = { guid = target.guid, tick = obs.tick }
    else memory.buffed[a.spell] = obs.tick end
  end
  return true
end

-- Out of a fight: sits down to drink under `below` (a share of mana), and
-- stays down until nearly full or disturbed. True while drinking.
function c.drink(below)
  if obs.power_type ~= 0 or obs.in_combat or not wb.use_item or c.enemies(45) > 0 then return false end
  if c.has("Drink") then return c.mana < 0.95 end
  if c.mana >= below or c.has("Warsong Flag") or c.has("Silverwing Flag") or c.has("Netherstorm Flag") then return false end
  if memory.drank and obs.tick >= memory.drank and obs.tick - memory.drank < 20 then return false end
  local best
  for _, item in ipairs(holdings(obs)) do
    local f = not item.worn and (item.use_spell or 0) ~= 0 and (item.required_level or 0) <= obs.level and fact(item.use_spell)
    if f and f.name == "Drink" and (not best or (item.required_level or 0) > (best.required_level or 0)) then best = item end
  end
  if not best then return false end
  if obs.moving then wb.stop() return true end
  memory.drank = obs.tick
  wb.use_item(best.guid)
  return true
end

-- Something is being cast, or was stopped for a moment ago, that a step would
-- cancel.
function holding()
  local at = memory.halted
  if at and obs.tick >= at and obs.tick - at < 3 then return true end
  return (wb.channeling and wb.channeling() and true) or (c.waiting and casting_still()) or false
end

-- Positions for the class and runs its rotation. Returns false when the
-- class has no file, so the caller can fall back.
-- The healing potion that heals most among those we carry and may drink: told
-- by its use spell (effect 10 heals), not by its name.
local function best_potion()
  local best, most
  for _, item in ipairs(holdings(obs)) do
    local kind = not item.worn and item.entry and M.item(item.entry)
    if kind and kind.class == 0 and kind.subclass == 1 and kind.use_spell and (kind.required_level or 0) <= obs.level then
      local f = wb.spell(kind.use_spell)
      local heals = 0
      for i = 1, 3 do if f and f.effects[i] == 10 then heals = heals + math.max(f.points[i], 1) end end
      if heals > 0 and (not best or heals > most) then best, most = { guid = item.guid, spell = kind.use_spell }, heals end
    end
  end
  return best
end

-- Badly hurt in a fight: a healing potion. All potions share one cooldown, and
-- the server holds it until we are out of combat: what it refuses as not ready
-- is asked for again half a minute later. Never from stealth.
local HIDDEN = { "Stealth", "Vanish", "Prowl", "Shadowmeld" }
local function hidden()
  for _, name in ipairs(HIDDEN) do if c.has(name) then return true end end
  return false
end
-- A Healthstone, before any potion: it has a lock of its own (item_template: category 1153, two
-- minutes; every potion is in category 4), so a healer who eats one still has the fight's one potion
-- for mana. (Venmir at General Drakkisath, 2026-12-28 01:22:17: a healing potion at 30% health, the
-- mana potion refused at 34% mana, 12% mana when the boss fell.)
local STONE_LOCK = 480       -- ticks: those two minutes
local function eat_stone()
  local o, at = obs, memory.stone
  if not wb.use_item or type(at) == "number" and o.tick >= at and o.tick - at < STONE_LOCK then return false end
  local s = memory.stone_press
  if type(s) == "table" and s.next and o.tick < s.next and s.next - o.tick <= 8 then return false end
  for _, item in ipairs(holdings(o)) do
    local kind = item.entry and M.item(item.entry) or {}
    local name = item.name or kind.name
    if not item.worn and name and string.find(name, "Healthstone", 1, true) and (kind.required_level or 0) <= o.level and
       not (kind.use_spell and wb.cooldown(kind.use_spell) > 0) then
      s = { spell = kind.use_spell, tick = o.tick, hp = c.hp, again = type(s) == "table" and s.next ~= nil }
      for _, press in ipairs(o.presses) do if press.spell == s.spell then s.before = press.id break end end
      memory.stone, memory.stone_press = o.tick, s
      wb.use_item(item.guid)
      return true
    end
  end
  return false
end
c.eat_stone = eat_stone
-- True while its answer is out, and on the tick it comes: no potion on top before the health shows it.
local function stone_out()
  local s = memory.stone_press
  if type(s) ~= "table" then return false end
  -- Refused once (stunned, say): the potion waits those two seconds with it. Refused again: it does not.
  if s.next then return s.first and obs.tick < s.next and s.next - obs.tick <= 8 end
  if not s.spell then return false end
  if obs.tick < s.tick or obs.tick - s.tick > 12 then memory.stone_press = nil return false end   -- as long as a potion's
  for _, press in ipairs(obs.presses) do
    if press.spell == s.spell and press.id ~= s.before and (press.stage == "launched" or press.stage == "failed") then
      local took = press.stage == "launched"
      memory.stone_press = nil
      -- Refused for another reason than its lock (67): asked again after two seconds, as a potion is.
      if not took and press.reason ~= 67 then memory.stone, memory.stone_press = nil, { next = obs.tick + 8, first = not s.again } end
      wb.log(string.format("healthstone %s, pressed at %d%% health (reason %s)", took and "eaten" or "refused", s.hp * 100, tostring(press.reason or 0)))
      return took or memory.stone_press ~= nil and memory.stone_press.first == true
    end
  end
  return true
end

local function drink()
  local out = stone_out()
  local p = memory.potion
  if p and p.sent then
    for _, press in ipairs(obs.presses) do
      if press.spell == p.sent and press.id ~= p.before and (press.stage == "launched" or press.stage == "failed") then
        local took = press.stage == "launched"
        p.used, p.refused = p.used + (took and 1 or 0), p.refused + (took and 0 or 1)
        p.next = obs.tick + (took and 240 or press.reason == 67 and 120 or 8)
        p.sent = nil
        wb.log(string.format("potion %s, pressed at %d%% health (reason %s): %d drunk, %d refused", took and "drunk" or "refused", p.hp * 100,
                             tostring(press.reason or 0), p.used, p.refused))
        break
      end
    end
    if p.sent and obs.tick - p.tick > 12 then p.sent = nil end
  end
  if c.hp > 0.35 or not obs.in_combat or c.waiting or not wb.use_item or is_mounted() then return false end
  if out or hidden() then return false end
  if eat_stone() then return true end
  if p and (p.sent or p.next and obs.tick < p.next and p.next - obs.tick < 1000) then return false end
  -- Kept for a boss's last third by the raid (raid/last_third.lua): the server gives one a fight, and seven of 39 had drunk
  -- theirs for health before it (Princess Huhuran, 1 Jan 2027).
  if memory.potion_kept and obs.tick >= memory.potion_kept and obs.tick - memory.potion_kept < 4 then return false end
  local best = best_potion()
  if not best or wb.cooldown(best.spell) > 0 then return false end
  p = p or { used = 0, refused = 0 }
  memory.potion = p
  p.sent, p.tick, p.before, p.hp = best.spell, obs.tick, nil, c.hp
  for _, press in ipairs(obs.presses) do if press.spell == best.spell then p.before = press.id break end end
  wb.use_item(best.guid)
  return true
end

-- Taming: channelling a spell whose name begins with "Tame" (a channel shows
-- in wb.channeling(), not in obs.casting_spell), or one pressed in the last
-- second whose channel is not shown yet.
local function tames(id)
  local f = type(id) == "number" and id > 0 and fact(id)
  return f ~= nil and f ~= false and string.sub(f.name, 1, 4) == "Tame"
end
local function taming()
  -- Tame Beast, or a quest's Taming Rod (Tame Large Crag Boar, Tame Webwood Lurker...).
  if (wb.channeling and tames(wb.channeling())) or tames(obs.casting_spell) then return true end
  local last = obs.presses[1]
  return last ~= nil and tames(last.spell) and last.stage ~= "failed" and last.stage ~= "unknown" and (last.age or 99) < 1.2
end

-- Measured on three held meals (Buxtok, Jeltok, Rextok, 24 Dec): the ten
-- ticks come about one a second and the whole 350,000 is in 5 to 8 s after
-- "eaten", which falls with the press's result. Twelve seconds, not twenty.
-- (As first written:) A pet's meal lasts twenty seconds, ten ticks of happiness, and a fight ends
-- it: Zishil's pet ate, gained one tick (659,745 to 694,075), was in melee
-- nine seconds later and gained no more; Baxtok's ate four times in three
-- hours and stood at 0 (24 Dec, 23 of 56 pets at the lowest mood). After a
-- food is eaten: twenty seconds out of combat in which we begin nothing. A
-- fight that comes to us is fought at once (in combat this is false).
local MEAL = 48
local function feeding()
  local f = memory.feed
  if not f or not f.at or obs.in_combat or obs.dead or obs.ghost then return false end
  if obs.tick < f.at or obs.tick - f.at >= MEAL then return false end
  return rawget(wb, "pet") ~= nil and wb.pet() == f.pet
end

-- For a policy: whether this character is taming a beast, so that it takes no
-- step and presses nothing of its own until the channel is over.
-- Every policy asks this each tick, on the walk too: the pet is held back
-- from what is far above us here as well.
function M.taming(o)
  obs = o
  pet_heel()
  return taming()
end

-- Never a fight with ourselves, our own pet, or any pet that is not hostile:
-- a pet replaced after a boat crossing left its old guid in view, and the
-- hunter pressed Wing Clip on it (21 Dec, aw). Pet guids begin f140; an
-- enemy's pet is hostile, ours is not. Avoided, so the policy passes it over.
local function own(e)
  if e.guid == obs.guid then return true end
  if wb.pet and e.guid == wb.pet() then return true end
  return type(e.guid) == "string" and string.sub(e.guid, 1, 4) == "f140" and not e.hostile
end

-- A burn: for some seconds every damage cooldown is pressed as it comes ready
-- (the owner, 25 Dec: Ayamiss lands at 70% and the landing kills more the
-- longer she was in the air, so the first 30% is a race; until then no policy
-- pressed a damage cooldown at all). The caller starts it with
-- class.burn(obs, seconds): a leader's word passed down, or a policy's own
-- judgment at a boss pull. It ends by time. Outside a burn nothing changes.
--
-- BURN[class id] lists what a class presses, in order, one a tick, each only
-- if the spellbook has it (never assumed from a talent):
--   name  the spell
--   on    whom: nil ourselves, "enemy", or a function(c, e) giving the unit
--         (nil: not now)
--   when  a function(c, e): only when true
--   gcd   true for one that takes the global cooldown (the rest are pressed
--         between two casts)
--   healing  true for one a healer presses too, between heals (class.support)
-- Before the rows, a class file's own M.burn(c, e) is asked, where it has one:
-- true when it pressed something (a stance first, a press that reads combo
-- points: what a row cannot say). Its presses are its own to log.
-- After the class's own, for everyone: the racials, both trinkets with a use
-- effect, one damage elixir if carried, and under 30% mana a mana potion,
-- gem or rune rather than slowing down.
local function cooling(name, over)
  local id = c.known(name)
  return id ~= nil and wb.cooldown(id) > over
end
-- For Power Infusion: a mage or warlock of ours in reach, and the same one
-- each time (memory.burn_pi) while it is there. One of our own group before
-- one of the raid's other groups (Thrall, 25 Dec: four raid priests, each
-- gives it to a caster of its own group), then the one with the most mana,
-- then the lower guid. Ourselves when there is none.
local function top_caster(c)
  local best, kept
  local function before(u, v)
    if (u.in_party and true or false) ~= (v.in_party and true or false) then return u.in_party and true or false end
    if (u.max_power or 0) ~= (v.max_power or 0) then return (u.max_power or 0) > (v.max_power or 0) end
    return tostring(u.guid) < tostring(v.guid)
  end
  for _, u in ipairs(obs.units) do
    if u.is_player and u.hostile == false and not u.dead and (u.class == 8 or u.class == 9) and u.distance <= 30 and (u.in_party or u.in_raid) then
      if u.guid == memory.burn_pi then kept = u end
      if not best or before(u, best) then best = u end
    end
  end
  best = kept or best
  if best then memory.burn_pi = best.guid end
  return best or "self"
end
local function pet_out() return wb.pet and wb.pet() ~= nil end
-- Standing in front for a group: nothing that makes the blows land harder.
local function not_tanking() return not c.has("Defensive Stance") end
local BURN = {
  -- Warrior. Death Wish raises the damage taken by a fifth: never on a tank.
  -- Recklessness wants Berserker Stance first: warrior.lua's M.burn presses it.
  [1] = { { name = "Bloodrage", when = function() return c.hp > 0.35 and c.power < 500 end }, { name = "Berserker Rage", gcd = true },
          { name = "Death Wish", gcd = true, when = not_tanking } },
  [2] = { { name = "Avenging Wrath" } },                                                                         -- paladin: costs a tank nothing
  -- Rogue. Cold Blood waits for a full Eviscerate: rogue.lua's M.burn presses it.
  [4] = { { name = "Adrenaline Rush", gcd = true, when = function() return c.power < 60 end }, { name = "Blade Flurry", gcd = true },
          { name = "Killing Spree", on = "enemy", gcd = true } },
  [3] = { { name = "Rapid Fire" }, { name = "Bestial Wrath", when = pet_out },                                   -- hunter
          { name = "Readiness", when = function() return cooling("Rapid Fire", 30) and not c.has("Rapid Fire") end } },
  [5] = { { name = "Power Infusion", on = top_caster, gcd = true, healing = true }, { name = "Inner Focus" },                     -- priest
          { name = "Shadowfiend", on = "enemy", gcd = true } },
  [7] = { { name = "Bloodlust", when = function() return not c.has("Sated") end },                                -- shaman
          { name = "Heroism", when = function() return not c.has("Exhaustion") end },
          { name = "Elemental Mastery" }, { name = "Feral Spirit", gcd = true } },
  [8] = { { name = "Arcane Power" }, { name = "Icy Veins" }, { name = "Combustion" }, { name = "Presence of Mind" },   -- mage
          { name = "Mirror Image", gcd = true },
          { name = "Cold Snap", when = function() return cooling("Icy Veins", 20) and not c.has("Icy Veins") end } },
  [9] = { { name = "Amplify Curse" }, { name = "Metamorphosis", gcd = true },                                    -- warlock
          { name = "Demonic Empowerment", when = pet_out } },
  [11] = { { name = "Berserk" } },                                                                               -- druid: and no shifting out (druid.lua)
}
local RACIALS = { "Berserking", "Blood Fury" }
-- Damage elixirs, by item, the first carried one a class may use: Greater
-- Arcane Elixir 13454, Elixir of Shadow Power 9264, of Frost Power 17708, of
-- Greater Firepower 21546, of the Mongoose 13452.
-- Melee: of the Mongoose, then of Giants 9206.
local ELIXIRS = { [1] = { 13452, 9206 }, [2] = { 9206 }, [4] = { 13452 }, [3] = { 13452 }, [5] = { 13454, 9264 }, [7] = { 13454 }, [8] = { 13454, 17708, 21546 }, [9] = { 9264, 13454, 21546 }, [11] = { 13454 } }
-- A trinket whose use is a way out, not damage, is left for its own moment.
local function way_out(f)
  local n = f and f.name or ""
  return n == "PvP Trinket" or n == "Every Man for Himself" or string.find(n, "Insignia", 1, true) ~= nil or string.find(n, "Medallion", 1, true) ~= nil
end
local function burn_state()
  local b = memory.burn
  if type(b) ~= "table" or type(b.on) ~= "number" or type(b.till) ~= "number" then return nil end
  if obs.tick < b.on or obs.tick >= b.till then return nil end
  return b
end
-- What restores the most mana among what we carry and may use now: a potion,
-- a mage's gem, a rune; told by its use spell (effect 30 gives power).
local function mana_item()
  local best, most
  for _, item in ipairs(holdings(obs)) do
    local kind = not item.worn and item.entry and M.item(item.entry)
    if kind and kind.class == 0 and kind.use_spell and (kind.required_level or 0) <= obs.level then
      local f = wb.spell(kind.use_spell)
      local gives = 0
      for i = 1, 3 do if f and f.effects[i] == 30 then gives = gives + math.max(f.points[i], 1) end end
      if gives > 0 and wb.cooldown(kind.use_spell) <= 0 and (not best or gives > most) then best, most = item, gives end
    end
  end
  return best
end
-- `healing`: a healer between heals takes the mana only; its trinkets are its own.
local function burn_items(b, healing)
  if not wb.use_item then return false end
  b.used = type(b.used) == "table" and b.used or {}
  local function use(item, what)
    local at = b.used[item.guid]
    if at and obs.tick >= at and obs.tick - at < 80 then return false end   -- pressed lately: refused, or on its way
    b.used[item.guid] = obs.tick
    wb.use_item(item.guid)
    wb.log("BURN: " .. what)
    return true
  end
  local all = holdings(obs)
  for _, item in ipairs(healing and {} or all) do
    if item.worn and item.inventory_type == 12 and (item.use_spell or 0) ~= 0 and wb.cooldown(item.use_spell) <= 0 and
       not way_out(fact(item.use_spell)) and use(item, (item.entry and wb.item_name and wb.item_name(item.entry)) or "a trinket") then return true end
  end
  if not b.elixir and not healing then
    for _, entry in ipairs(ELIXIRS[obs.class] or {}) do
      for _, item in ipairs(all) do
        if not item.worn and item.entry == entry then
          local kind = M.item(entry)
          local f = kind and kind.use_spell and fact(kind.use_spell)
          b.elixir = true                           -- one a burn, taken or not
          if f and not c.has(f.name) and use(item, f.name) then return true end
        end
      end
    end
  end
  -- One at a time: three seconds for the first to show in our mana.
  if obs.power_type == 0 and c.mana < 0.3 and not (b.drank and obs.tick >= b.drank and obs.tick - b.drank < 12) then
    local item = mana_item()
    if item then b.drank = obs.tick end
    if item and use(item, "mana at " .. math.floor(c.mana * 100) .. "%: " .. ((item.entry and wb.item_name and wb.item_name(item.entry)) or "a potion")) then return true end
  end
  return false
end
-- One press of a burn, if there is one to make now. True when this tick is spent.
local function burn_press(e)
  local b = burn_state()
  c.burn = b ~= nil
  if not b or c.waiting or is_mounted() or hidden() then return false end
  local cls = e and class_of()
  if cls and type(cls.burn) == "function" and cls.burn(c, e) then return true end
  for _, row in ipairs(BURN[obs.class] or {}) do
    if (e or row.healing) and c.known(row.name) and not c.has(row.name) and (not row.when or row.when(c, e)) then
      local on = row.on
      if on == "enemy" then on = e elseif type(on) == "function" then on = on(c, e) end
      if (row.on == nil or on ~= nil) and c.cast(row.name, on, row.gcd and nil or { off_gcd = true }) then
        wb.log("BURN: " .. row.name)
        return true
      end
    end
  end
  for _, name in ipairs(RACIALS) do
    if e and c.known(name) and not c.has(name) and c.cast(name, nil, { off_gcd = true }) then
      wb.log("BURN: " .. name)
      return true
    end
  end
  return burn_items(b, e == nil)
end
-- Starts a burn of that many seconds, or lengthens the one that is on.
function M.burn(o, seconds)
  if type(o) ~= "table" or type(seconds) ~= "number" or seconds <= 0 then return false end
  local till = o.tick + math.floor(math.min(seconds, 600) * 4)
  -- One that is on: lengthened, and no more (a raid calls this on every tick
  -- of a burn with the seconds left; the presses are class.fight's).
  local b = memory.burn
  if type(b) == "table" and type(b.on) == "number" and type(b.till) == "number" and o.tick >= b.on and o.tick < b.till then
    if till > b.till then b.till = till end
    return true
  end
  begin(o, nil)
  memory.burn = { on = o.tick, till = till }
  local list = {}
  for _, row in ipairs(BURN[o.class] or {}) do if c.known(row.name) then list[#list + 1] = row.name end end
  for _, name in ipairs(RACIALS) do if c.known(name) then list[#list + 1] = name end end
  for _, item in ipairs(holdings(o)) do
    if item.worn and item.inventory_type == 12 and (item.use_spell or 0) ~= 0 and not way_out(fact(item.use_spell)) then
      list[#list + 1] = (item.entry and wb.item_name and wb.item_name(item.entry)) or "a trinket"
    end
  end
  for _, entry in ipairs(ELIXIRS[o.class] or {}) do
    for _, item in ipairs(holdings(o)) do if not item.worn and item.entry == entry then list[#list + 1] = (wb.item_name and wb.item_name(entry)) or "an elixir" end end
  end
  wb.log(string.format("BURN on %d s: pressing %s", math.floor(seconds), #list > 0 and table.concat(list, ", ") or "nothing we have"))
  return true
end
-- The seconds of a burn left, or nil.
function M.burning(o)
  local b = memory.burn
  if type(o) ~= "table" or type(b) ~= "table" or type(b.on) ~= "number" or type(b.till) ~= "number" or o.tick < b.on or o.tick >= b.till then return nil end
  return (b.till - o.tick) / 4
end

function M.fight(o, e)
  begin(o, e)
  c.burn = burn_state() ~= nil
  if turned(e) then return true end   -- begin has stopped our swing and called the pet
  if own(e) then
    memory.avoid = memory.avoid or {}
    if not memory.avoid[e.guid] then wb.log("fight: " .. tostring(e.guid) .. " is ours or a friendly pet, not a foe; avoided") end
    memory.avoid[e.guid] = obs.tick + 2400
    if obs.attack_target == e.guid and obs.attacking then wb.stop_attack() end
    return true
  end
  local cls = class_of()
  if not cls then return false end
  -- Taming: the beast hits us for the whole channel, and a turn, a swing or a
  -- shot of ours would break it. Let it run.
  if taming() then return true end
  if drink() then return true end
  local ranged = cls.ranged
  if type(ranged) == "function" then ranged = ranged(c) end
  c.ranged = ranged and true or false
  local reach = 4
  if ranged then reach = math.max((cls.nuke and c.range(cls.nuke) or 30) - 4, 8) end
  local girth = ranged and girth_of(e) or 0
  if girth > 0 then reach = math.max((cls.nuke and c.range(cls.nuke) or 30) + girth - 0.5, 8) end
  local blind = memory.blind
  if blind and blind.guid == e.guid and obs.tick >= blind.tick and obs.tick - blind.tick < 24 or unseen(e) then
    reach = math.min(reach, 8)
  end
  c.closing = e.distance > reach
  -- Coming at us and already in reach of our spell: stand and cast. A walk
  -- ordered now would carry the next cast, which the server refuses (51) (21 Dec,
  -- hw: a mage lost its second Frostbolt on every pull this way).
  if c.closing and ranged and e.moving and e.targeting_me and e.distance <= reach + 3.5 then c.closing = false end
  if cls.evade and not c.waiting and not is_mounted() and cls.evade(c) then return true end
  pet_fight(e)
  -- A burn's cooldowns, once the enemy is in reach.
  if not c.closing and burn_press(e) then return true end
  if not ranged then
    if obs.attack_target ~= e.guid then wb.attack(e.guid)
    -- The server stopped our swing (after a Gouge, a stun, a stealth) and we
    -- still name the target: swing again, at most every two seconds, unless
    -- what holds it breaks on a blow.
    elseif not obs.attacking and e.distance <= 6 and not (memory.swing and obs.tick >= memory.swing and obs.tick - memory.swing < 8)
           and not brittle(e.guid) and not hidden() then
      memory.swing = obs.tick
      wb.attack(e.guid)
    end
  end
  local backing = stepping_now()
  -- Advice, then friends, before the next step: a step ordered now would cancel
  -- the cast. Not while closing on something out of reach: the walk comes
  -- first, as for the rotation, or an advised character stands and casts
  -- where it should be walking in (21 Dec on ab: advised mages fought 21% of
  -- the time against 28%).
  local hush = not c.waiting and not is_mounted() and net_waits()
  if not c.waiting and not is_mounted() then
    if not c.closing and advised() then return true end
    -- Support is offered every other tick so the rotation gets its turn; not when we
    -- are below half health ourselves, where a heal a tick late is another bolt cast
    -- first (Dungor, shaman 15 on hw, 22 Dec: 4 heals in 130 presses, dead from full).
    if not hush and cls.support and (obs.tick % 2 == 0 or c.closing or holding() or (c.hp or 1) < 0.5) and cls.support(c) then
      if wb.advised and memory.pressed_at == obs.tick then wb.advised("rotation") end
      return true
    end
  end
  if holding() then   -- stand still
  elseif c.closing then
    -- From a standstill, or when a walk begun before the fight is carrying us away
    -- from it (the enemy follows, and its neighbours join): at most once a second.
    local was = memory.closing_on
    local away = obs.moving and was and was.guid == e.guid and e.distance > was.d + 0.5 and
                 obs.tick >= was.asked and obs.tick - was.asked >= 4
    local asked = was and was.guid == e.guid and was.asked or -100
    -- Asked for the way a second ago from this very place and still on it: no nearer than here.
    local from = was and was.guid == e.guid and was.from
    if obs.moving or type(from) ~= "table" or obs.tick < from.tick or (obs.x - from.x) ^ 2 + (obs.y - from.y) ^ 2 >= 1 then
      from = { x = obs.x, y = obs.y, tick = obs.tick }
    elseif obs.tick - from.tick >= 4 then
      memory.no_nearer = { guid = e.guid, x = obs.x, y = obs.y }
    end
    if not obs.moving or away then
      wb.approach(e.guid, ranged and reach - (girth > 0 and 0.5 or 4) or 2.5)
      memory.walked = obs.tick   -- the walk shows from the next tick: no cast before then
      asked = obs.tick
    end
    memory.closing_on = { guid = e.guid, d = e.distance, asked = asked, from = from }
    memory.ring = nil
  elseif not ranged and not c.closing and not obs.moving and not e.moving and memory.ring ~= e.guid then
    -- In reach of something standing still: step once to our own side of it,
    -- so the melee surround it instead of standing in one pile.
    memory.ring = e.guid
    local a = own_angle()
    local x, y = e.x + 2.2 * math.cos(a), e.y + 2.2 * math.sin(a)
    if (x - obs.x) ^ 2 + (y - obs.y) ^ 2 > 2.25 then wb.move_to(x, y, e.z) end
  end
  -- Our cast under way: keep what it is at in front of us, whoever the fight
  -- is about now; the server asks again at the end (134, wsg 22 Dec
  -- 22:18-22:33: 9 casts refused "not facing" after they started, the target
  -- come round to our side, our facing never moved).
  local at = c.waiting and memory.pressed_on
  local aim
  if at and at ~= obs.guid then
    for _, u in ipairs(obs.units) do
      if u.guid == at and u.hostile ~= false and not u.dead then aim = u end
    end
  end
  if aim then
    if math.abs(aim.bearing or 0) > 1.0 then wb.face_unit(aim.guid) end
  -- Turn only when it has got out of the arc in front of us.
  elseif not c.closing and not obs.moving and not backing and math.abs(e.bearing or 1) > 0.3 then wb.face_unit(e.guid) end
  if is_mounted() then
    -- Ride up to it, then get off: nothing can be pressed from the saddle.
    if not c.closing or e.distance < (cls.ride_to or 14) then wb.dismount() end
    return true
  end
  if c.waiting then
    if cls.cut then cls.cut(c) end   -- a cast of ours given up for what cannot wait
    return true
  end
  if not hush then cls.fight(c)
  elseif c.free and wb.advised then wb.advised("waited") end   -- the net says wait: a tick the rotation would have had
  -- Nothing to cast at one whose shield reflects every spell: what the class has to do for
  -- itself (its `meanwhile`), and a count of what is left to stand through. (Eight fights with
  -- Pandemonius, 26 and 27 Dec 2026: his shell is up 6 s in every 20 to 22.)
  if memory.pressed_at ~= obs.tick and c.free and obs.in_combat and not e.is_player and not BLOWS[obs.class] and
     not (wb.channeling and wb.channeling()) and shield(e.guid, "reflect", true) then
    if cls.meanwhile then cls.meanwhile(c) end
    local b = memory.behind_shield or { stood = 0, pressed = 0 }
    memory.behind_shield = b
    if memory.pressed_at == obs.tick then b.pressed = b.pressed + 1 else b.stood = b.stood + 1 end
  end
  if wb.advised and memory.pressed_at == obs.tick then wb.advised("rotation") end
  -- Nothing pressed because a cast was held for where its target is going:
  -- the wand at an enemy in its reach, or walk in, never stand.
  local h = memory.held
  if h and h.tick == obs.tick and memory.pressed_at ~= obs.tick and not obs.moving then
    local u
    for _, x in ipairs(obs.units) do if x.guid == h.guid then u = x end end
    if u and not (h.hostile and c.wand(u)) and not lately_walked() then
      wb.approach(u.guid, math.max(h.reach * 0.6, 5))
      memory.walked = obs.tick
    end
  end
  return true
end

-- Whether that one reflects every spell just now (dungeon/party.lua: another is shot meanwhile).
function M.reflects(o, guid)
  if obs ~= o then aura_cache[guid] = nil end
  return shield(guid, "reflect", true) ~= nil
end

-- A press made beside the class (dungeon/camp.lua) starts the global cooldown too: noted, so that neither it nor
-- the class presses the next one into it. (Blackwing Lair, 31 Dec 2026, eight healers, 07:49 to 11:27: the raid's
-- pairs, Rejuvenation then Regrowth and Renew then Flash Heal, a quarter of a second apart: 1,850 refused "not
-- ready"; the next heal came 2.0 to 2.7 s after the first, by the refused one's rest, and in the druid's fights read closely it was Rejuvenation again.)
function M.pressed_beside(o, id)
  local f = wb.spell(id)
  if not f or type(f.gcd) ~= "number" or f.gcd <= 0 then return end
  local last = o.presses[1]
  memory.side_press = { spell = id, tick = o.tick, before = memory.pressed, seen = last and last.id }
  memory.pressed = o.tick
end
-- Refused at once, it started none: back to the one that ran before it. Broken off later, it did.
function beside(o)
  local b, last = memory.side_press, o.presses[1]
  if type(b) ~= "table" or not last or last.spell ~= b.spell or last.id == b.seen or last.stage ~= "failed" and last.stage ~= "launched" then return end
  memory.side_press = nil
  if last.stage == "failed" and not last.interrupted and memory.pressed == b.tick then memory.pressed = b.before end
end

-- Whether the global cooldown of our last press still runs and that spell costs one, by the client's word
-- (wb.spell's `gcd`): pressed now it is refused for certain. For who presses beside the class (dungeon/camp.lua).
function M.too_soon(o, id)
  local f = wb.spell(id)
  if not f or type(f.gcd) ~= "number" or f.gcd <= 0 then return false end
  beside(o)
  return memory.pressed ~= nil and o.tick >= memory.pressed and o.tick - memory.pressed < GCD_TICKS
end

-- Whether this character's class has a file.
function M.known(o)
  obs = o
  return class_of() ~= nil
end

-- Gets on the fastest mount known when a long run lies ahead and no enemy is
-- near. The decision is remembered for a few seconds, because we have to
-- stop to cast it and the run it was made for is then no longer under way.
local upkeep_due   -- below, with the pets

local FORMS = { "Ghost Wolf", "Travel Form", "Cat Form", "Bear Form", "Dire Bear Form", "Aquatic Form", "Moonkin Form",
                "Tree of Life", "Flight Form", "Swift Flight Form" }
local function mount_up()
  if not mount or obs.in_combat or is_mounted() or upkeep_due() then return false end
  -- Eating or drinking, or just got down to: mounting would end it.
  if c.has("Food") or c.has("Drink") then return false end
  if memory.unsaddled and obs.tick >= memory.unsaddled and obs.tick - memory.unsaddled < 120 then return false end
  -- In a form the server refuses a mount (68, wsg 22 Dec 22:18-22:33: 11
  -- Brown Wolf and Hawkstrider presses from a druid and a shaman in form).
  -- Pressed a moment ago, its aura not shown yet, counts too.
  local just = memory.pressed_spell and memory.pressed_at and obs.tick >= memory.pressed_at and obs.tick - memory.pressed_at < 8 and
               fact(memory.pressed_spell)
  for _, form in ipairs(FORMS) do
    if c.has(form) or (just and just.name == form) then return false end
  end
  -- Mounting drops a battleground flag.
  if c.has("Warsong Flag") or c.has("Silverwing Flag") or c.has("Netherstorm Flag") then return false end
  -- Under a roof the server refuses it: no press, and no stopping for one.
  if roofed() then memory.mounting = nil return false end
  -- Just mounted: the saddle shows a moment after the cast lands, and a press
  -- before then is refused (64, wsg 22 Dec: 12 mounts pressed in the saddle).
  local mp = memory.mount_pressed
  if mp and obs.tick >= mp and obs.tick - mp < 14 then return false end
  local wanted = memory.mounting and obs.tick >= memory.mounting and obs.tick - memory.mounting < 16
  if not wanted then
    if (obs.move_remaining or 0) < 70 or c.enemies(45) > 0 then return false end
    memory.mounting = obs.tick
  end
  if not c.cast(mount) then return false end
  if memory.pressed_at == obs.tick then memory.mount_pressed = obs.tick end
  return true
end

-- Pets. A companion for show; a demon or a beast to fight beside its master.
-- The class files decide what the master presses; keeping a pet out and on
-- the master's target is the same for everyone, so it lives here.
local DEMONS = { "Summon Felguard", "Summon Felhunter", "Summon Succubus", "Summon Imp", "Summon Voidwalker" }

-- Beasts of the starting zones a hunter can tame: boars, wolves, cats, striders, scorpids, bats, moths.
local BEASTS = { 3098, 3124, 705, 708, 2031, 1984, 2955, 2961, 1512, 299, 69, 113, 16520, 15366 }

local function lately(key, ticks)
  local t = memory[key]
  return t ~= nil and obs.tick >= t and obs.tick - t < ticks
end

-- Presses it and notes when under `key`; true when this tick is spent on it.
local function press(name, target, key, opts)
  if not c.known(name) or not c.cast(name, target, opts) then return false end
  -- Pressed this tick, whichever rank or copy of the name the book resolved to.
  if memory.pressed_at == obs.tick then memory[key] = obs.tick end
  return true
end

local function own_number()
  return tonumber(string.sub(obs.guid, -4), 16) or 0
end

-- Never with a foe about: a fight can run without the combat flag, and a
-- warrior summoned Netherwhelp four times while a whelp killed it (22 Dec, aw).
-- Once a minute at most, whatever the press did.
local function companion_up()
  if not wb.companion or #companions == 0 or obs.in_combat or obs.attacking or wb.companion() or lately("companion", 240) then return false end
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and (u.targeting_me or u.distance < 10) then return false end
  end
  if not press(companions[own_number() % #companions + 1], nil, "companion") then return false end
  memory.companion = obs.tick
  return true
end

-- Another creature within `yards` of this one, that would join the fight while we tame it.
local function crowded(u, yards)
  for _, o in ipairs(obs.units) do
    if o ~= u and not o.is_player and not o.dead and o.hostile and (o.x - u.x) ^ 2 + (o.y - u.y) ^ 2 < yards * yards then return true end
  end
  return false
end

-- The families of exotic beasts: chimaera, devilsaur, silithid, worm, rhino, core hound, spirit beast. Only
-- a hunter with the talent Beast Mastery, which none of ours takes, may tame one; wb.creature says "tameable" of
-- them all the same. (AzerothCore's public creature_template: each tameable beast of these seven, 93 kinds, is flagged
-- exotic, and none of any other family. Three hunters at Cenarion Hold, 27 Dec 2026: four Tame Beasts at Dredge
-- Strikers, a worm, each refused; Uther's find.)
local EXOTIC = { [38] = true, [39] = true, [41] = true, [42] = true, [43] = true, [45] = true, [46] = true }

-- A beast this hunter may tame: its kind allows it, no higher than we are
-- and no more than five below, not elite, alone, within some 150 yards and
-- reachable on foot. The highest such level, then the nearest (Thrall,
-- 2026-12-24 11:58: Ragsyn, level 27, petless all day with Tame Beast
-- known; 24 such hunters online). Within five levels is a preference, not
-- a bar: with none such in sight, any lower one within 60 yards, as before
-- (a poor pet beats none, and one far below its hunter gains levels up to
-- five below by itself). One the way to which is not whole is left alone;
-- "wait" while the way is still being planned.
local function wild_beast()
  local best
  local skip = memory.tame_skip or {}
  for pass = 1, 2 do
    for _, u in ipairs(obs.units) do
      local fits = pass == 1 and u.level and u.level >= obs.level - 5 and u.distance < 150 or pass == 2 and u.distance < 60
      if fits and not u.is_player and not u.dead and u.entry > 0 and u.level <= obs.level and
         not skip[u.guid] and (not best or u.level > best.level or u.level == best.level and u.distance < best.distance) then
        local kind = wb.creature(u.entry)
        if kind and kind.tameable and kind.type == 1 and not EXOTIC[kind.family] and (kind.rank or 0) == 0 and not crowded(u, 10) then best = u end
      end
    end
    if best then break end
  end
  if best and best.distance > 24 and rawget(wb, "path") and type(best.x) == "number" then
    local way, why = wb.path(best.x, best.y, best.z)
    if way == nil and why == "planning" then return "wait" end
    if type(way) ~= "table" or way.partial or (type(way.length) == "number" and way.length > 2 * best.distance + 20) then
      memory.tame_skip = skip
      skip[best.guid] = true
      return nil
    end
  end
  return best
end

-- No beast in sight (a hunter at a dungeon's door, 25 Dec: Ragsyn, level 30,
-- went into the Scarlet Monastery bare; Thrall: "widen the search for a
-- petless hunter to what he can walk to and back in three minutes"). Where
-- beasts a hunter may tame stand, from the reference spawn data
-- (wb.tameable(yards, max): { entry, x, y, z, distance, level, min_level },
-- nearest first), the nearest place within TAME_WALK yards on foot: of our
-- level or up to five below first, any lower one else. A place the way to
-- which is not whole or too long, or that we stand on and see no beast at, is
-- set aside (memory.tame_far, by place). "wait" while the way is planned.
local TAME_WALK = 250
local function place_key(at) return math.floor(at.x / 10) .. ":" .. math.floor(at.y / 10) end
-- The nearest place in `list` of beasts a hunter of `level` may tame, none of
-- them set aside: of that level or up to five below first, a lower one else,
-- never a higher one.
local function beast_place(list, level, yards, aside)
  local near
  for pass = 1, 2 do
    for _, at in ipairs(list) do
      if type(at) == "table" and type(at.x) == "number" and type(at.y) == "number" and type(at.distance) == "number" and
         type(at.level) == "number" and (at.min_level or at.level) <= level and (pass == 2 or at.level >= level - 5) and
         at.distance <= yards and not (aside and aside[place_key(at)]) and (not near or at.distance < near.distance) then near = at end
    end
    if near then break end
  end
  return near
end

-- For a policy that plans on a hunter's behalf (a party's leader on its shop
-- round, Thrall 25 Dec): the places on our map, within `yards` in a straight
-- line, of beasts a hunter of `level` (ours when not given) may tame: three at
-- most, each { x, y, z, level, distance }, those within five levels below
-- first and the nearest first among them, no two within 60 yards of each
-- other (one herd is one place). No way is planned here: the caller takes the
-- first it has a whole way to. Nothing when there is none, or the client
-- cannot say.
function M.beasts_near(o, yards, level)
  if type(o) ~= "table" or type(yards) ~= "number" then return nil end
  local list = rawget(wb, "tameable") and wb.tameable(yards, 64)   -- the most the client gives: the nearest may all be of the wrong level
  if type(list) ~= "table" then return nil end
  level = type(level) == "number" and level or o.level
  local out, taken = {}, {}
  while #out < 3 do
    local at = beast_place(list, level, yards, taken)
    if not at then break end
    out[#out + 1] = { x = at.x, y = at.y, z = at.z, level = at.level, distance = at.distance }
    -- That place and the rest of its herd are taken.
    for _, other in ipairs(list) do
      if type(other) == "table" and type(other.x) == "number" and type(other.y) == "number" and
         (other.x - at.x) ^ 2 + (other.y - at.y) ^ 2 < 3600 then taken[place_key(other)] = true end
    end
  end
  return #out > 0 and out or nil
end

local function beast_ground()
  local list = rawget(wb, "tameable") and wb.tameable(TAME_WALK, 16)
  if type(list) ~= "table" then return nil end
  local aside = type(memory.tame_far) == "table" and memory.tame_far or {}
  local near = beast_place(list, obs.level, TAME_WALK, aside)
  if not near then return nil, "none" end   -- none at all, or all of them set aside
  local function set_aside()
    local n = 0
    for _ in pairs(aside) do n = n + 1 end
    if n >= 24 then aside = {} end
    aside[place_key(near)] = true
    memory.tame_far = aside
  end
  -- There already, and nothing to tame in sight: the place is empty today.
  if near.distance < 20 then set_aside() return nil end
  if rawget(wb, "path") then
    local way, why = wb.path(near.x, near.y, near.z)
    if way == nil and why == "planning" then return "wait" end
    if type(way) ~= "table" or way.partial or (type(way.length) == "number" and way.length > TAME_WALK) then set_aside() return nil end
  end
  return near
end

-- Feed Pet, out of a fight with the pet out and alive. Its happiness comes as
-- wb.pet()'s second value (1 unhappy, 2 content, 3 happy): fed while below
-- happy, half a minute apart (it eats for ten seconds), the hunter's own best
-- food kept back unless the pet is unhappy. A binary too old to say: at most
-- every five minutes, the best food first. A food the server refuses (the
-- wrong kind for this pet, or too poor for its level) is not offered to it again.
local function feed_pet(pet)
  if obs.in_combat or obs.moving or not c.known("Feed Pet") or not c.free or c.waiting then return false end
  local f = memory.feed
  -- A pet called again comes back with a new guid but the same tastes: what
  -- it refused stays refused (one pet refused the same food four times in a
  -- minute, 22 Dec). Forgotten after half an hour, or with a new kind of pet.
  local kind
  for _, u in ipairs(obs.units) do if u.guid == pet then kind = u.entry end end
  if not f or (kind and f.kind and f.kind ~= kind) or obs.tick < (f.since or 0) or obs.tick - (f.since or 0) > 7200 then
    f = { bad = {}, fed = 0, refused = 0, since = obs.tick }
    memory.feed = f
  end
  if f.pet ~= pet then f.pet, f.at, f.sent = pet, nil, nil end
  f.kind = kind or f.kind
  if f.sent then
    for _, p in ipairs(obs.presses) do
      if p.spell == f.sent and p.id ~= f.before and (p.stage == "launched" or p.stage == "failed") then
        local took = p.stage == "launched"
        if took then f.at, f.fed = obs.tick, f.fed + 1 else f.bad[f.entry], f.refused = true, f.refused + 1 end
        wb.log(string.format("pet: fed item %d %s (reason %s): %d fed, %d refused", f.entry, took and "eaten" or "refused",
                             tostring(p.reason or 0), f.fed, f.refused))
        f.sent = nil
        break
      end
    end
    if f.sent and obs.tick - f.tick > 12 then f.sent = nil end
    if f.sent then return false end
  end
  local _, mood = wb.pet()
  if mood and mood >= 3 then return false end
  if f.at and obs.tick >= f.at and obs.tick - f.at < (mood and 120 or 1200) then return false end
  if f.tick and obs.tick >= f.tick and obs.tick - f.tick < 8 then return false end
  local alive = false
  for _, u in ipairs(obs.units) do if u.guid == pet and not u.dead and u.health > 0 then alive = true end end
  if not alive then return false end
  local foods = {}
  for _, item in ipairs(holdings(obs)) do
    local kind = not item.worn and item.entry and M.item(item.entry)
    if kind and kind.class == 0 and kind.subclass == 5 then foods[#foods + 1] = { item = item, level = kind.item_level or 0 } end
  end
  table.sort(foods, function(a, b) return a.level > b.level end)
  -- Only what this kind of pet eats: water, juice and cheese were offered to
  -- cats and bears, one a minute, and every pet but the newcomers' stood at
  -- happiness 0, a quarter of its damage gone (24 Dec).
  local family, level
  for _, u in ipairs(obs.units) do
    if u.guid == pet then
      local k = u.entry and wb.creature(u.entry)
      family, level = k and k.family, u.level
    end
  end
  -- The food that gives the most a tick (petfood.benefit: the item level
  -- against the pet's level), the highest item level among those. Content,
  -- not unhappy: the hunter's own best food stays for the hunter, where
  -- another gives the pet as much.
  local can = {}
  for i = 1, #foods do
    if not f.bad[foods[i].item.entry] and petfood.eats(family, level, foods[i].item.entry, foods[i].level) ~= false then
      can[#can + 1] = { item = foods[i].item, gives = petfood.benefit(level, foods[i].level), top = foods[i].item.entry == foods[1].item.entry }
    end
  end
  local best
  for _, x in ipairs(can) do                       -- in order of item level: the first of the most wins
    if x.gives > 0 and (not best or x.gives > best.gives) then best = x end
  end
  if best and best.top and mood == 2 then
    for _, x in ipairs(can) do
      if not x.top and x.gives == best.gives then best = x break end
    end
  end
  best = best and best.item
  if not best then return false end
  local id = c.known("Feed Pet")
  f.before = nil
  for _, p in ipairs(obs.presses) do if p.spell == id then f.before = p.id break end end
  if not c.cast("Feed Pet", { guid = best.guid, distance = 0, bearing = 0, hostile = false }) then return false end
  f.sent, f.tick, f.entry = id, obs.tick, best.entry
  return true
end

local function pet_resting()
  local at = memory.pet_rest
  return at ~= nil and obs.tick >= at and obs.tick - at < 2400
end

-- Something to see to before riding on, none of it possible from the saddle:
-- hurt, short of mana, or a hunter or warlock without its pet. Hunters stood
-- mounted in town, petless, their food refused (22 Dec, brawl).
-- Mounting stows the pet: in the saddle wb.pet() is nil though the pet is
-- there, so the answer is what we saw last on foot. Nine hunters mounted and
-- got down again for it, round and round (22 Dec, brawl).
local function pet_missing()
  if not is_mounted() then memory.pet_on_foot = wb.pet() ~= nil end
  return memory.pet_on_foot ~= true   -- never seen on foot: get down once and look
end

upkeep_due = function()
  if c.hp < 0.6 then return true end
  if obs.power_type == 0 and (obs.max_power or 0) > 0 and obs.power / obs.max_power < 0.5 then return true end
  -- Two minutes to bring one out; after that a hunter without one may ride.
  local fresh = not memory.petless or obs.tick < memory.petless or obs.tick - memory.petless < 480
  if (obs.class == 3 or obs.class == 9) and wb.pet and memory.pet_away ~= true and pet_missing() and fresh and not pet_resting() then
    if c.known("Call Pet") or c.known("Revive Pet") then return true end
    for _, name in ipairs(DEMONS) do if c.known(name) then return true end end
  end
  return false
end

-- Out of a fight: bring the class pet out or back to life.
-- `tame`: a hunter with none tames one, in sight or up to TAME_WALK yards off.
-- Only the pet errand asks for that, which a policy calls when there is time
-- for it; the upkeep between fights never does (Sevsyn and Paxsyn, home from a
-- dungeon, 26 Dec 04:00:42 and 04:04:06: off alone to beasts 206 and 208 yards
-- away within four seconds, before food, vendor or smith; and a tame is a
-- minute's fight, Paxsyn left at 1,235 of 4,233 health).
local function pet_up(tame)
  -- A hunter goes on in a fight: the beast it is taming is hitting it.
  if not wb.pet or (obs.in_combat and obs.class ~= 3) then return false end
  local pet = wb.pet()
  if not pet and memory.pet_away == true then return false end   -- the policy wants none now (M.pet_away)
  if obs.class == 9 then
    if pet then return false end
    -- The better demons cost a Soul Shard; a refused one is left for two minutes and the next is tried.
    for i = 1, #DEMONS do
      if c.known(DEMONS[i]) and not lately("demon" .. i, 480) and press(DEMONS[i], nil, "demon" .. i) then return true end
    end
    return false
  end
  if obs.class ~= 3 or not c.known("Call Pet") then return false end
  if pet then
    memory.petless, memory.pet_fails, memory.no_call, memory.no_pet, memory.no_pet84 = nil, 0, nil, nil, nil   -- no_pet84: a count kept until 25 Dec, cleared
    -- A pet newly out (a tame, a call): on defensive, as in a fight.
    if memory.pet_mode ~= pet and rawget(wb, "pet_mode") then
      wb.pet_mode("defensive")
      memory.pet_mode = pet
    end
    for _, u in ipairs(obs.units) do
      if u.guid == pet and u.dead and not lately("revived", 120) then return press("Revive Pet", nil, "revived") end
    end
    return feed_pet(pet)
  end
  memory.petless = memory.petless or obs.tick
  -- What the server refused: Call Pet once is enough to know there is none to
  -- call; a beast whose taming is refused is not tried again; six refusals in
  -- a row and the errand rests ten minutes (a hunter stood fifteen minutes
  -- pressing refused tames and calls, 21 Dec, aw).
  local last = obs.presses[1]
  local f = last and last.stage == "failed" and last.id ~= memory.pet_seen and fact(last.spell)
  if f and (f.name == "Call Pet" or f.name == "Revive Pet" or f.name == "Tame Beast") then
    memory.pet_seen = last.id
    memory.pet_fails = (memory.pet_fails or 0) + 1
    if f.name == "Call Pet" then memory.no_call = true end
    if f.name == "Tame Beast" and memory.taming then
      memory.tame_skip = memory.tame_skip or {}
      memory.tame_skip[memory.taming.guid] = true
      memory.taming = nil
    end
    -- The server says there is no pet at all (84, SPELL_FAILED_NO_PET):
    -- calling and reviving are over until a tame takes; straight to taming,
    -- no rest (Thrall, 2026-12-24 11:58: Ragsyn pressed six refused calls
    -- and rested ten minutes 106 times in a day). The first such refusal is
    -- enough: the server has said it. Six were waited for until 25 Dec, and
    -- after each restart (memory is new) the six in a row rested the errand
    -- ten minutes first, through the leader's wait at the door (Thrall: "he
    -- keeps pressing Call Pet or Revive Pet with no pet to call").
    if last.reason == 84 and f.name ~= "Tame Beast" and not memory.no_pet then
      memory.no_pet, memory.no_call, memory.pet_fails, memory.pet_rest = true, true, 0, nil
      wb.log("pet: " .. f.name .. " refused for no pet (reason 84): there is none; taming one, no more calling")
    elseif memory.pet_fails >= 6 and not memory.no_pet then
      memory.pet_rest, memory.pet_fails = obs.tick, 0
      wb.log("pet: six refusals in a row (last reason " .. tostring(last.reason) .. "), resting the errand ten minutes")
    end
  end
  if pet_resting() and not memory.no_pet then return false end
  if not memory.no_pet then
    if not memory.no_call and not lately("called", 120) and press("Call Pet", nil, "called") then return true end
    if not lately("revived", 240) and obs.tick - memory.petless > 12 and press("Revive Pet", nil, "revived") then return true end
  end
  -- Called and revived, and still nothing: there is no pet. Tame the nearest beast.
  if not tame then return false end
  if (obs.tick - memory.petless < 60 and not memory.no_pet) or not c.known("Tame Beast") then return false end
  -- Not inside a dungeon or a raid: its beasts are in packs, and the walk to
  -- one leaves the party (Oulsyn in Hellfire Ramparts, 25 Dec 09:28 to 09:39:
  -- off to the Warhounds every twenty seconds, the party held still for it).
  local kind = rawget(wb, "map_kind") and obs.map and wb.map_kind(obs.map)
  if kind == "dungeon" or kind == "raid" then return false end
  local taming = memory.taming
  if taming and obs.tick - taming.tick > 120 then   -- that one did not take
    memory.tame_skip = memory.tame_skip or {}
    memory.tame_skip[taming.guid] = true
    memory.taming = nil
  end
  local beast = wild_beast()
  if beast == "wait" then return true end
  if not beast then
    -- Nothing tameable in sight (a hunter waiting in a town): walk to where the
    -- nearest starting-zone beasts stand, from the reference spawn data.
    if obs.moving or lately("beast_walk", 80) then return obs.moving end
    -- Beasts of about our level a short walk away, before the starting zones'.
    local ground, none = beast_ground()
    if ground == "wait" then return true end
    if ground then
      memory.beast_walk = obs.tick
      wb.log(string.format("pet: no beast in sight; walking %.0f yards to where level %d ones stand", ground.distance, ground.level))
      wb.move_to(ground.x, ground.y, ground.z)
      return true
    end
    -- Nothing within the walk: said every ten minutes, or a hunter waited for
    -- at a door stands there with no word why (Oulsyn at the Ramparts, 25 Dec
    -- 09:23: a minute's wait, no taming line).
    if none and not lately("no_beast_said", 2400) then
      memory.no_beast_said = obs.tick
      wb.log(string.format("pet: nothing to tame in sight, and no place for our level %d within %d yards with a way to it", obs.level, TAME_WALK))
    end
    if not wb.spawns then return false end
    local near
    for i = 1, #BEASTS do
      local at = wb.spawns(BEASTS[i], 1)
      at = at and at[1]
      if at and at.distance < 700 and (not near or at.distance < near.distance) then near = at end
    end
    if not near then return false end
    memory.beast_walk = obs.tick
    wb.move_to(near.x, near.y, near.z)
    return true
  end
  -- From outside its notice: one of our level comes at us from some twenty
  -- yards, and then it is a fight and no tame (Oulsyn's stop at Honor Hold,
  -- 25 Dec 12:16: sent to eighteen yards of Buzzards, then fighting one).
  -- Tame Beast reaches thirty.
  if beast.distance > 28 then
    if not obs.moving then wb.approach(beast.guid, 25) end
    return true
  end
  if press("Tame Beast", beast, "tamed", { still = true }) and memory.tamed == obs.tick then memory.taming = { guid = beast.guid, tick = obs.tick } end
  return true
end

-- A creature far above us (eight levels or more, or of no level we can read:
-- the party's own measure, #832), alive and hostile. Not a player.
local FAR_ABOVE = 8
local function far_above(u)
  return u.hostile and not u.dead and not u.is_player and (u.health or 0) > 1 and
         (type(u.level) ~= "number" or u.level <= 0 or u.level >= obs.level + FAR_ABOVE) or false
end

-- Whether it already has one of ours for its target: us, our pet, one of the
-- party, or a player on our side in view (a raid's tank is not in obs.party).
local function fights_us(u, pet)
  if u.targeting_me then return true end
  local at = u.target
  if at == nil then return false end
  if at == obs.guid or at == pet then return true end
  for _, m in ipairs(obs.party or {}) do if m.guid == at then return true end end
  for _, o in ipairs(obs.units) do if o.guid == at then return o.is_player and not o.hostile or false end end
  return false
end

local function outside()
  return rawget(wb, "map_kind") ~= nil and obs.map ~= nil and wb.map_kind(obs.map) == "world"
end

-- In a raid the pet is on passive for good: it goes at what we send it at and
-- at nothing by itself, is sent only at what a tank has, and is called back
-- once we have not fought for two seconds (a retreat, a walk). A pet left at
-- its foe holds its hunter in combat, on foot and away from food (Paxsyn, 26
-- Dec 04:11:33 to about 04:13, the pet and a scorpion 258 yards behind).
-- Uther asks for it for the raid; dungeons and the open world stay as they are.
local function in_raid()
  return rawget(wb, "map_kind") ~= nil and obs.map ~= nil and wb.map_kind(obs.map) == "raid"
end

local PET_BACK = 8     -- ticks without a fight, and the pet is called
local LOOKS_OFF = 12   -- ticks a tank's foe may look at another (a cast at somebody) before the pet leaves it

-- Whether a living warrior, paladin, death knight or bear of our group, not us,
-- is what it looks at. obs.units holds the nearest 24 only: the roster knows the rest.
local function tanked(e)
  if not e.target or e.target == obs.guid then return false end
  local function tank(m)
    return not m.dead and (m.class == 1 or m.class == 2 or m.class == 6 or m.class == 11 and m.power_type == 1)
  end
  for _, u in ipairs(obs.units) do
    if u.guid == e.target then return u.is_player and u.in_party and u.hostile == false and tank(u) or false end
  end
  local all = rawget(wb, "roster") and wb.roster()
  for _, m in ipairs(type(all) == "table" and type(all.members) == "table" and all.members or {}) do
    if m.guid == e.target then return tank(m) end
  end
  return false
end

-- For a policy, at a retreat: the pet leaves its foe and comes, now, wherever
-- we are. The next M.fight sends it again.
function M.pet_back(o)
  local pet = rawget(wb, "pet") and rawget(wb, "pet_follow") and wb.pet()
  if not pet then return false end
  local b = memory.pet_back
  if memory.pet_on == nil and type(b) == "table" and b.pet == pet and o.tick >= b.tick and o.tick - b.tick < 20 then return false end
  wb.pet_follow()
  memory.pet_on, memory.pet_back = nil, { pet = pet, tick = o.tick }
  return true
end

-- Outside an instance, with one far above us within a hundred yards that does
-- not fight us yet, the pet is on passive and at our side: it cannot be the
-- one that brings it (Thrall, 25 Dec: High Executor Derrington, level 61, on a
-- party of 32 at the Bulwark, four dead). An order to attack something else
-- still goes through. Back on defensive when it fights us, or five seconds
-- after the last such was seen (one at the edge of sight comes and goes).
-- memory.pet_heel = { pet, at, tick }: the pet on passive, when last needed,
-- and the last tick looked at (begin and M.taming both ask).
-- So too, anywhere, while one of our own group is turned against us: a pet on
-- defensive bites whoever strikes its master. Our own swing at it ends as well.
function pet_heel()
  local ours
  for _, u in ipairs(obs.units) do if turned(u) and (u.distance or 999) < 60 then ours = u break end end
  if ours and obs.attacking then
    for _, u in ipairs(obs.units) do if u.guid == obs.attack_target and turned(u) then wb.stop_attack() break end end
  end
  local pet = rawget(wb, "pet") and rawget(wb, "pet_mode") and wb.pet()
  if not pet then return end
  local s = memory.pet_stays
  if s ~= nil and (type(s) ~= "table" or type(s.tick) ~= "number" or obs.tick < s.tick or obs.tick - s.tick >= 20) then pet_free() end
  local h = type(memory.pet_heel) == "table" and memory.pet_heel or nil
  if h and h.tick == obs.tick then return end
  local near, fought
  if ours then
    if not h or h.pet ~= pet then
      wb.pet_mode("passive")
      memory.pet_mode = pet
      wb.log("pet: " .. (ours.name or tostring(ours.guid)) .. " of our group is turned against us: the pet on passive")
    end
    if not h or h.pet ~= pet or not h.ours then wb.pet_follow() memory.pet_on = nil end   -- whatever it was at; sent again at our target
    memory.pet_heel = { pet = pet, at = obs.tick, tick = obs.tick, ours = true }
    return
  end
  if in_raid() then
    if memory.pet_leash ~= pet or h then   -- h: one of ours was turned, and is ours again
      wb.pet_mode("passive")
      memory.pet_leash, memory.pet_mode, memory.pet_heel = pet, pet, nil
    end
    local last = memory.pet_fought
    if memory.pet_on and (type(last) ~= "number" or obs.tick < last or obs.tick - last >= PET_BACK) then M.pet_back(obs) end
    return
  elseif memory.pet_leash then   -- out of the raid
    if memory.pet_leash == pet then wb.pet_mode("defensive") end
    memory.pet_leash = nil
  end
  if outside() then
    for _, u in ipairs(obs.units) do
      if (u.distance or 999) < 100 and far_above(u) then
        if fights_us(u, pet) then fought = true else near = u end
      end
    end
  end
  if near and not fought then
    if not h or h.pet ~= pet then
      wb.pet_mode("passive")
      memory.pet_mode = pet
      if not obs.in_combat or memory.pet_on == near.guid then wb.pet_follow() memory.pet_on = nil end
      wb.log(string.format("pet: %s (level %s) %.0f yards off, far above our %d: the pet at heel, on passive", near.name or tostring(near.entry),
                           type(near.level) == "number" and near.level > 0 and tostring(near.level) or "?", near.distance, obs.level))
    end
    memory.pet_heel = { pet = pet, at = obs.tick, tick = obs.tick }
  elseif h then
    if h.pet ~= pet then memory.pet_heel = nil   -- another pet: its own mode is set when it is first out
    elseif fought or type(h.at) ~= "number" or obs.tick < h.at or obs.tick - h.at >= 20 then
      wb.pet_mode("defensive")
      memory.pet_heel = nil
    else h.tick = obs.tick end
  end
end

-- A Succubus casts Seduction by herself only at whom she is fighting, and so
-- are we: our next blow ends it. (Eight recordings of one warlock, dg5h-*: 226
-- finished casts, and after 192 she was at something else within two
-- seconds; each is 1.5 s of casting in place of her blows. At 23:35 one also took the
-- target from the tank, who died.) So never by herself. In company neither the
-- two that eat her mana: Soothing Kiss takes threat off her, 165 at this rank, and the
-- enemy is the tank's there; Lesser Invisibility goes at the next blow. (dg5a-bf-charm1,
-- the Blood Furnace, 27 Dec 2026, 00:55 to 01:27: 150 kisses, 52 times unseen, 100
-- mana each, 48 Lashes of 160; under the price of a Seduction, 755 of her 3,147,
-- in 73% of that time.) Told once for each demon and each change of company;
-- looked at again until the client shows it so. Alone she gets back what we took.
local NEVER, ALONE = { ["Seduction"] = true }, { ["Soothing Kiss"] = true, ["Lesser Invisibility"] = true }
local function no_charm(pet)
  if obs.class ~= 9 or not rawget(wb, "pet_spells") or not rawget(wb, "pet_autocast") then return end
  local company = #(obs.party or {}) > 0
  local key = tostring(pet) .. (company and " company" or " alone")
  if memory.uncharmed == key then return end
  local told = memory.charm_told
  if type(told) ~= "table" or told.pet ~= pet then told = { pet = pet, took = {} } memory.charm_told = told end
  if told.key ~= key then told.key, told.said = key, {} end
  local spells, waits = wb.pet_spells() or {}, false
  for _, s in ipairs(spells) do
    local on
    if NEVER[s.name] or company and ALONE[s.name] then on = false
    elseif told.took[s.name] then on = true end
    if on ~= nil and on ~= (s.autocast and true or false) then
      waits = true
      if not told.said[s.name] then
        told.said[s.name] = true
        if ALONE[s.name] then told.took[s.name] = not on or nil end
        wb.pet_autocast(s.id, on)
        wb.log(string.format("pet: %s %s by itself", s.name, on and "cast again" or "no longer cast"))
      end
    end
  end
  if #spells > 0 and not waits then memory.uncharmed = key end
end

-- Our Succubus out and alive, and the id of her Seduction; nil without, and
-- nil while she has not the mana for it, unless she holds one now. Its price is
-- a share of her base mana, which the client is not told: taken of her whole
-- mana, as in menders.lua, so a little early. (lab3, 27 Dec: 24% by the spell
-- data; three that landed took 474 to 559 of 2,738. With less than that she was
-- told 28 times, and none came.) The third: what she has and what it takes, when that is why.
function M.charmer(o)
  if o.class ~= 9 or not rawget(wb, "pet_spells") or not rawget(wb, "pet_cast") then return nil end
  local pet = wb.pet and wb.pet()
  if not pet then return nil end
  local id, her
  for _, s in ipairs(wb.pet_spells() or {}) do if s.name == "Seduction" then id = s.id end end
  for _, u in ipairs(id and o.units or {}) do if u.guid == pet then her = u end end
  if not id or her and (her.dead or (her.health or 1) <= 0) then return nil end
  local f = her and (her.max_power or 0) > 0 and her.power_type == 0 and wb.spell(id)
  if f and (her.power or 0) < (f.cost or 0) + (f.cost_percent or 0) * her.max_power / 100 and (her.casting_spell or 0) ~= id then
    local h, holds = memory.pet_holds, false
    for _, a in ipairs(type(h) == "table" and h.pet == pet and wb.auras(h.guid) or {}) do if a.spell == id then holds = true end end
    if not holds then return nil, nil, string.format("%d of %d mana", her.power or 0, math.ceil((f.cost or 0) + (f.cost_percent or 0) * her.max_power / 100)) end
  end
  return id, pet
end

-- For a policy, asked every tick while it wants this one held by our Succubus:
-- she is told to cast Seduction on it, and again whenever it is off, and is
-- sent at nobody else meanwhile (pet_fight). She walks into reach by herself
-- and takes it as her own target (the server, HandlePetActionHelper), so the
-- first call without this order sends her back to ours. True: told this tick.
function M.pet_hold(o, guid)
  local id, pet = M.charmer(o)
  local unit
  for _, u in ipairs(id and o.units or {}) do if u.guid == guid and not u.dead then unit = u end end
  if not unit then memory.pet_holds = nil return false end
  local h = memory.pet_holds
  if type(h) ~= "table" or h.guid ~= guid or h.pet ~= pet then h = { guid = guid, pet = pet } memory.pet_holds = h end
  h.tick = o.tick
  memory.pet_on = nil
  for _, a in ipairs(wb.auras(guid) or {}) do if a.spell == id then return false end end
  for _, u in ipairs(o.units) do if u.guid == pet and (u.casting_spell or 0) == id then return false end end
  -- Told already: what the cast takes and a global cooldown go by first.
  local f = wb.spell(id)
  if type(h.told) == "number" and o.tick >= h.told and o.tick - h.told < ((f and f.cast_time or 0) + GLOBAL) * 4 then return false end
  h.told = o.tick
  wb.pet_cast(id, guid)
  return true
end

-- For a policy, asked every tick while our pet is to go after nobody: at our side, and on passive, for on
-- defensive it goes by itself at whom we shoot and at who strikes us (the server, PetAI). Back on defensive when
-- we fight another without this, or five seconds after the last such tick (pet_heel).
function M.pet_stay(o)
  local pet = rawget(wb, "pet") and rawget(wb, "pet_mode") and rawget(wb, "pet_follow") and wb.pet()
  if not pet then return false end
  local h = memory.pet_holds   -- she holds one, or is casting at it: "follow" would end the cast
  if type(h) == "table" and h.tick == o.tick and h.pet == pet then return false end
  local s = memory.pet_stays
  if type(s) ~= "table" or s.pet ~= pet then
    wb.pet_mode("passive")
    wb.pet_follow()
  end
  memory.pet_stays, memory.pet_on, memory.pet_mode = { pet = pet, tick = o.tick }, nil, pet
  return true
end
function pet_free()
  local s = memory.pet_stays
  memory.pet_stays = nil
  -- Not while another rule has it on passive: pet_heel and let_be (held_by.lua) put it back themselves.
  local function passive(by) return type(by) == "table" and by.pet == s.pet end
  if type(s) == "table" and s.pet == wb.pet() and memory.pet_mode == s.pet and not passive(memory.pet_heel) and not passive(memory.let_be) then wb.pet_mode("defensive") end
end

-- In a fight: the pet goes where its master's target is.
function pet_fight(e)
  local pet = wb.pet and wb.pet()
  if not pet then return end
  no_charm(pet)
  local h = memory.pet_holds
  if type(h) == "table" and h.tick == obs.tick and h.pet == pet then return end   -- she holds one (M.pet_hold)
  local s = memory.pet_stays
  if type(s) == "table" and s.tick == obs.tick and s.pet == pet then return end   -- M.pet_stay
  if s ~= nil then pet_free() end
  -- Not at what is far above us and leaves us alone, outside an instance.
  if far_above(e) and outside() and not fights_us(e, pet) then
    if memory.pet_on then wb.pet_follow() memory.pet_on = nil end
    return
  end
  -- Not now, says the policy (memory.pet_stays, the tick it was last said): five demons went ahead of all tanks at two
  -- of three guards and led both into the raid (30 Dec 21:30:28).
  local stays = memory.pet_stays
  if type(stays) == "number" and obs.tick >= stays and obs.tick - stays < 8 then
    if memory.pet_on then M.pet_back(obs) end
    return
  end
  if in_raid() then
    memory.pet_fought = obs.tick
    local t = memory.pet_tanked
    if tanked(e) then
      memory.pet_tanked = { guid = e.guid, tick = obs.tick }
    elseif not (type(t) == "table" and t.guid == e.guid and obs.tick >= t.tick and obs.tick - t.tick < LOOKS_OFF) then
      if memory.pet_on then M.pet_back(obs) end
      return
    end
  elseif memory.pet_mode ~= pet then
    wb.pet_mode("defensive")
    memory.pet_mode = pet
  end
  if brittle(e.guid) then      -- asleep or frozen: a bite would wake it
    if memory.pet_on then wb.pet_follow() memory.pet_on = nil end
    return
  end
  if memory.pet_on ~= e.guid or obs.tick % 40 == 0 then
    wb.pet_attack(e.guid)
    memory.pet_on = e.guid
  end
end

function casting_still()
  local last = obs.presses[1]
  local f = fact(obs.casting_spell or last and last.spell or 0)
  return f ~= nil and f.cast_time > 0
end

-- Out of combat, before a rest: getting away, when a press to get away (a
-- Vanish, a Blind) has just ended the fight. The class file's evade runs in a
-- fight only, and that press ends it: residents sat down to eat two to ten
-- yards from what they had fled (Tirion, 26 Dec: rogues died within 30 s of
-- beginning a rest 20 times in 1,000, every other class 0.3 to 3.5).
-- True while it uses the tick.
function M.slip(o)
  local at = memory.fled
  if not at or o.tick < at or o.tick - at > 60 or o.in_combat then return false end
  -- Those it fled count though no list calls them hostile, and where they stood
  -- when they are out of sight: 12 of 22 rogues dead in a rest right after a
  -- Vanish were killed by Kurzen Commandos, who sneak, and 4 by Dalaran's and their elementals,
  -- who are not hostile to us: nothing in the list, so they ate on the spot.
  local from, seen, near = type(memory.fled_from) == "table" and memory.fled_from or {}, {}, nil
  for _, u in ipairs(o.units) do
    seen[u.guid] = true
    if (u.hostile or from[u.guid]) and not u.dead and u.x and u.health > 1 and u.distance <= 25 and (not near or u.distance < near.distance) then near = u end
  end
  for guid, p in pairs(from) do
    local d = math.sqrt((o.x - p.x) ^ 2 + (o.y - p.y) ^ 2)
    if not seen[guid] and d <= 25 and (not near or d < near.distance) then
      near = { guid = guid, x = p.x, y = p.y, z = p.z, distance = d, bearing = 0, health = 1, max_health = 1, hostile = true, unit_flags = 0 }
    end
  end
  if not near then return false end
  begin(o, near)
  local cls = class_of()
  return cls ~= nil and cls.evade ~= nil and not is_mounted() and cls.evade(c) or false
end

-- Heals a wound shut (c.wounded). Another of ours nearly dead goes first, by
-- the class's own support (0.35: what the class files call low already). Not
-- the bearer by support: a paladin's small heals there give less than the
-- wound takes. In a fight only one who is there to heal; out of it whoever
-- can. True when it used the tick.
local function shut(cls)
  if not cls.close or obs.in_combat and obs.class ~= 5 and include("talents").role ~= "healer" and not memory.healing then return false end
  local who, missing = c.wounded()
  if not who then memory.wound_on = nil return false end
  local low = c.hurt(0.35)
  if low and low ~= who and cls.support and cls.support(c) then return true end
  if not cls.close(c, who, missing) then return false end
  local guid = guid_of(who)
  if memory.wound_on ~= guid then
    memory.wound_on = guid
    wb.log(string.format("wound: healing %s to full, %d short, mana %d%%", who == "self" and "ourselves" or who.name or guid, missing, c.mana * 100))
  end
  return true
end

-- For a policy, before it eats or drinks: true while somebody of ours in reach
-- has a wound only full health ends and we are healing it, the moments between
-- two heals included: do not sit down. False when there is none, or nothing
-- we can press for it (no mana, no heal): drink then.
function M.tend(o)
  begin(o, nil)
  local cls = class_of()
  if not cls or not cls.close or o.dead or o.ghost or is_mounted() then return false end
  if not c.wounded() then memory.wound_on = nil return false end
  if c.waiting or not c.free or (wb.channeling and wb.channeling()) then return true end
  c.closing, c.ranged = false, false
  return shut(cls)
end

function M.rest(o)
  begin(o, nil)
  if bars then bars.arrange(o, book, mount) end   -- for whoever watches this character in a game client
  local cls = class_of()
  if not cls then return false end
  -- A cast under way (a mount, a heal, a ten-second summoning): hold still
  -- until it is done. Taming too: true, so the policy holds still.
  if taming() then return true end
  if feeding() then return true end           -- the pet's meal: nothing begun for twenty seconds
  if c.waiting then return casting_still() end
  if not c.free then return false end
  c.closing, c.ranged = false, false
  -- Nothing can be cast from the saddle: get down when something needs seeing to.
  if is_mounted() then
    if upkeep_due() and not obs.moving then
      unsaddle()
      return true
    end
    return false
  end
  return shut(cls) or (cls.support and cls.support(c)) or pet_up() or (cls.rest and cls.rest(c)) or companion_up() or mount_up() or false
end

-- For any policy (a battleground's, a raid's, a lab's), out of combat: one
-- call a tick. It feeds the pet when its mood is under 3 and there is food
-- it eats, and returns true for the twenty seconds of the meal: begin
-- nothing then (no pull, no charge, no mount). False otherwise, and at once
-- when a fight comes to us.
function M.feed(o)
  begin(o, nil)
  if o.class ~= 3 or not rawget(wb, "pet") or o.in_combat or o.dead or o.ghost then return false end
  if feeding() then return true end
  local pet = wb.pet()
  if pet and not is_mounted() and class_of() then feed_pet(pet) end
  return false
end

-- For a policy: no pet now (`on` true), until it says otherwise (`on` false) or
-- its memory is cleared. None is called, revived, summoned or tamed, and nobody
-- gets off a mount for one. A pet that is out stays out: dismissing it is the
-- policy's. (Uther, 26 Dec: a pet dismissed before a raid was called again at once.)
function M.pet_away(on)
  memory.pet_away = on and true or nil
end

-- A hunter with no pet, somewhere quiet (between battles, in town): true while
-- it is busy getting one, so the policy can hold off joining the next battle.
-- It gives up after three minutes and tries again twenty minutes later.
function M.pet_errand(o)
  begin(o, nil)
  if o.class ~= 3 or not wb.pet then return false end
  if not pet_missing() then   -- out, or stowed while we ride
    memory.pet_hold = nil
    if feeding() then return true end                 -- the meal: held for its twenty seconds
    if not is_mounted() then feed_pet(wb.pet()) end   -- the press itself is a moment
    return false
  end
  if memory.pet_away == true then return false end   -- the policy wants none now
  if not c.known("Tame Beast") then
    -- Taught by the hunter's level 10 quests, not by a trainer.
    if not memory.no_tame_said then
      memory.no_tame_said = true
      wb.log("pet: none, and Tame Beast is not known: this hunter cannot get one")
    end
    return false
  end
  if pet_resting() and not memory.no_pet then return false end
  -- Asked again after a pause (a match was played in between): a fresh window,
  -- or the time spent in the match uses the whole hold up.
  if memory.pet_asked and (o.tick - memory.pet_asked > 40 or o.tick < memory.pet_asked) then memory.pet_hold = nil end
  memory.pet_asked = o.tick
  memory.pet_hold = memory.pet_hold or o.tick
  local held = o.tick - memory.pet_hold
  if held > 4800 or held < 0 then memory.pet_hold = o.tick end
  if taming() then return true end
  if held > 720 then return false end
  if c.waiting then
    casting_still()
    return true
  end
  if is_mounted() then unsaddle()   -- nothing to call or tame from the saddle
  elseif c.free then
    -- No pet to call, and nothing to tame or walk to: not busy. It said so for
    -- three minutes all the same, and a party waited at a door for it.
    if not pet_up(true) and memory.no_pet and not obs.moving and not lately("beast_walk", 80) then return false end
  end
  return true
end

-- On the way somewhere: speed and ways out of roots, in or out of a fight.
-- The policy calls it on any tick it is running and has nothing better to
-- press. `how`: carrying (a flag), chasing (somebody getting away), remaining
-- (yards still to run; the current route's when left out). The class file
-- reads them as c.carrying, c.chasing and c.run. True when the character must
-- stand still this tick (Ghost Wolf has a cast time, and a step cancels it):
-- the policy then orders no move. False for anything instant: run on.
function M.travel(o, how)
  begin(o, nil)
  local cls = class_of()
  if not cls or not cls.travel or is_mounted() then return false end
  if c.waiting then return casting_still() end
  if drink() then return false end     -- instant: run on
  c.closing, c.ranged = false, false
  c.carrying, c.chasing = how and how.carrying or false, how and how.chasing or false
  c.run = how and how.remaining or o.move_remaining or 0
  if not cls.travel(c) then return false end
  if memory.pressed_at ~= o.tick then return true end   -- it stopped us, to cast next tick
  local f = fact(memory.pressed_spell)
  return f ~= nil and f.cast_time > 0
end

-- Getting away: the policy calls this only while it flees and is slowed,
-- dazed or rooted (world/life.lua's flight); never from fight(). `why` says
-- which: { rooted, dazed, slowed, foes } (slowed: run speed under a walker's,
-- dazed included). One press a call. A potion when badly hurt (drink(), as in
-- a fight); a racial when rooted, or slowed by more than a daze alone (no
-- long cooldown on a daze, which most of these do not break: Thrall, 23 Dec);
-- Will of the Forsaken or Every Man for Himself when feared; then the class's
-- own escape(c, chaser, why), if it has one. True when this tick went to it.
local FEARS = { "Fear", "Psychic Scream", "Howl of Terror", "Intimidating Shout", "Scare Beast", "Seduction" }
function M.escape(o, chaser, why)
  begin(o, chaser)
  if is_mounted() then return false end
  if c.waiting then return casting_still() end
  why = why or {}
  if drink() then return true end
  if why.rooted or (why.slowed and not why.dazed) then
    if press("Escape Artist", nil, "escape_racial") or press("Every Man for Himself", nil, "escape_racial") then return true end
  end
  for _, name in ipairs(FEARS) do
    if c.aura(nil, name) then
      if press("Will of the Forsaken", nil, "escape_racial") or press("Every Man for Himself", nil, "escape_racial") then return true end
      break
    end
  end
  local cls = class_of()
  if not cls or not cls.escape then return false end
  -- The class files read the chaser: none in range, nothing to break from
  -- (9 errors "attempt to index local 'chaser'" after 17:47, 23 Dec). The
  -- racials above need no attacker and stay.
  if not chaser then return false end
  c.closing, c.ranged = false, false
  return cls.escape(c, chaser, why) and true or false
end

-- Takes one chosen enemy out of the fight: a rogue saps it, a hunter freezes
-- it in a trap. The policy says whom, and calls this every tick before it does
-- anything else. "busy": working on it, order nothing else this tick. "held":
-- it is out of the fight, hit something else. nil: not possible now, go on.
function M.control(o, unit)
  begin(o, unit)
  local cls = class_of()
  if not cls or not cls.control or unit.dead then return nil end
  if brittle(unit.guid) then return "held" end
  if not cls.can_control(c, unit) then return nil end
  if c.waiting then return "busy" end
  if is_mounted() then wb.dismount() return "busy" end
  c.closing, c.ranged = false, false
  return cls.control(c, unit) and "busy" or nil
end

function M.can_control(o, unit)
  begin(o, unit)
  local cls = class_of()
  return cls ~= nil and cls.can_control ~= nil and cls.can_control(c, unit) or false
end

-- Rebirth: one of the dead raised in the middle of a fight (agreed with the
-- dungeons' and the raids' leads, 26 Dec). Whom and when is the caller's; this
-- is the press, the seed and the form. True while at it (leaving a form,
-- pressed, casting): nothing else that tick. Else false and one word why:
--   "unknown"   no Rebirth in the book       "cooldown"  its ten minutes are running
--   "no seed"   none for the rank we know    "no mana"
--   "no body"   not in view, or not dead     "far"       beyond the spell's reach (the body's distance is the third answer)
--   "unseen"    no line of sight to it       "held"      stunned, silenced, in the air or in the saddle
--   "busy"      another cast or the global cooldown: ask again next tick
-- Without a guid: whether it could be pressed at all (true, or false and why).
-- The seed by rank, from the client's Spell.dbc.
local SEED = { [20484] = 17034, [20739] = 17035, [20742] = 17036, [20747] = 17037, [20748] = 17038, [26994] = 22147, [48477] = 44614 }
local SHAPED = 36      -- the aura of a changed shape
function M.raise_in_fight(o, guid)
  begin(o, nil)
  local s = book["Rebirth"]
  local f = s and fact(s.id)
  if not f then return false, "unknown" end
  if o.dead or o.ghost or is_mounted() then return false, "held" end
  local h = held()
  if h == "stun" or h == "fear" or h == "silence" then return false, "held" end
  if guid and o.casting_spell == s.id then return true end
  -- The global cooldown shows on every spell; what is longer is its own.
  local left = wb.cooldown(s.id)
  if left > GLOBAL then return false, "cooldown" end
  local seed, have = SEED[s.id], false
  for _, it in ipairs(seed and holdings(o) or {}) do if it.entry == seed and (it.count or 1) > 0 then have = true end end
  if seed and not have then return false, "no seed" end
  local shape
  for _, a in ipairs(auras_of(o.guid)) do
    local g = fact(a.spell)
    for i = 1, 3 do if g and g.auras[i] == SHAPED and g.name ~= "Tree of Life" then shape = a.spell end end
  end
  -- In a bear's or a cat's shape the mana is not to be read.
  if o.power_type == 0 and cost(f) > o.power then return false, "no mana" end
  if not guid then return true end
  local body = include("raid/allies").find(o, guid)
  if not body or not body.dead or body.ghost or not body.distance then return false, "no body" end
  local reach = f.range_friend > 0 and f.range_friend or f.range
  if body.distance > reach - 0.5 then return false, "far", body.distance end
  local unit = { guid = guid, hostile = false, is_player = true, distance = body.distance, x = body.x, y = body.y, z = body.z }
  if c.sees(unit) == false then return false, "unseen" end
  if c.waiting or left > 0 or not c.free then return false, "busy" end
  -- The server refuses it in a shape (but Tree of Life): out of it first.
  if shape then
    if not wb.cancel_aura then return false, "held" end
    wb.cancel_aura(shape)
    memory.unshaped = o.tick
    return true
  end
  if not c.cast("Rebirth", unit) then return false, "busy" end
  if memory.pressed_at == o.tick then wb.log(string.format("rebirth: pressed on %s, %.0f yards, mana %d%%", tostring(body.name or guid), body.distance, c.mana * 100)) end
  return true
end

-- A soulstone, made when none is held and laid on one of ours, who can then
-- get up by themselves after dying (wb.self_raise). Whom and when is the
-- caller's (agreed with the dungeons' and the raids' leads, 26 Dec: a healer,
-- out of a fight). Called every tick: true while at it (making, laying), and
-- nothing else that tick. Else false and one word:
--   "done"      that one carries a soulstone, anybody's (third answer: seconds it has left)
--               `needs`: seconds it must still last; one with less left, by the client's word, counts as none.
--               (A stone lies fifteen minutes and rests as long: only another warlock's can go over it.)
--   "ready"     no guid was given, and a stone is held that can be laid now
--   "cooldown"  one was laid less than fifteen minutes ago (third answer: seconds left)
--   "unknown"   no stone held and none can be made    "no shard"  "no mana"  "no room" (in the bags)
--   "fight"  "held"  "no body" (not in view, or dead)  "far" (third answer: yards)  "unseen"  "busy", as for Rebirth
-- By item, from the realm's item table (item_template): what each stone casts.
local STONES = { [5232] = 20707, [16892] = 20762, [16893] = 20763, [16895] = 20764, [16896] = 20765, [22116] = 27239, [36895] = 47883 }
local STONE_REST = 900      -- seconds, all stones together: item_template, spellcategorycooldown_1 of the same seven
local SHARD = 6265
function M.lay_stone(o, guid, needs)
  begin(o, nil)
  local lays = {}
  for _, spell in pairs(STONES) do lays[spell] = true end
  -- When ours last went on: the client is told nothing of an item's cooldown.
  for _, p in ipairs(o.presses or {}) do
    if lays[p.spell] and p.stage == "launched" and p.id ~= memory.stone_seen then
      memory.stone_seen, memory.stone_laid = p.id, o.tick - math.floor((p.age or 0) * 4)
      wb.log("soulstone: laid, it holds fifteen minutes")      -- 900 s: SpellDuration.dbc 347; Ourmir's showed 894.6 s, 26 Dec
      break
    end
  end
  if guid then
    for _, a in ipairs(auras_of(guid)) do if lays[a.spell] and not (needs and a.remaining and a.remaining < needs) then return false, "done", a.remaining end end
  end
  local s = book["Create Soulstone"]
  if o.casting_spell and (lays[o.casting_spell] or s and o.casting_spell == s.id) then return true end
  if o.dead or o.ghost or is_mounted() or held() then return false, "held" end
  if o.in_combat then return false, "fight" end
  local at = memory.stone_laid
  local left = at and o.tick >= at and STONE_REST - (o.tick - at) / 4 or 0
  if left > 0 then return false, "cooldown", left end
  local stone, shards = nil, 0
  for _, it in ipairs(holdings(o)) do
    if STONES[it.entry] then stone = it elseif it.entry == SHARD then shards = shards + (it.count or 1) end
  end
  if not stone then
    local f = s and fact(s.id)
    if not f then return false, "unknown" end
    if shards == 0 then return false, "no shard" end
    if o.free_slots == 0 then return false, "no room" end      -- the server looks for room before it takes the shard (Spell.cpp, CheckItems)
    if cost(f) > o.power then return false, "no mana" end
    if c.cast("Create Soulstone") then return true end
    return false, "busy"
  end
  if not guid then return false, "ready" end
  local body = include("raid/allies").find(o, guid)
  if not body or body.dead or body.ghost or not body.distance then return false, "no body" end
  local spell = STONES[stone.entry]
  local f = fact(spell)
  local reach = f and (f.range_friend > 0 and f.range_friend or f.range) or 0
  if body.distance > reach - 0.5 then return false, "far", body.distance end
  if c.sees({ guid = guid }) == false then return false, "unseen" end
  local r = memory.shy[spell]
  -- One just made: until the server has described it, the client sends the
  -- press without its spell. (Degvar, 26 Dec 08:11:39: pressed as the making
  -- ended, no cast came of it; pressed again two seconds later, it did.)
  local kind = M.item(stone.entry)
  if not (kind and (kind.use_spell or 0) ~= 0) then return false, "busy" end
  if c.waiting or not c.free or (r and o.tick >= r.at and o.tick - r.at < r.wait) then return false, "busy" end
  if o.moving or (o.move_remaining or 0) > 0.5 then
    wb.stop()
    memory.halted = o.tick
    return true
  end
  -- Kept as any press of ours is, so that a refusal is waited out like one.
  memory.pressed_spell, memory.pressed_at, memory.pressed_on = spell, o.tick, guid
  memory.pressed_before, memory.pressed = memory.pressed, o.tick
  c.waiting = true
  wb.use_item(stone.guid, guid)
  wb.log(string.format("soulstone: pressed on %s, %.0f yards", tostring(body.name or guid), body.distance))
  return true
end

function M.support(o)
  begin(o, nil)
  local cls = class_of()
  if not cls or not cls.support or is_mounted() then return false end
  -- Our own heal is on its way: a step would cancel it, so hold still.
  if c.waiting or (wb.channeling and wb.channeling()) then return holding() end
  -- Badly hurt: a healing potion, as in M.fight. (Oulmir, the Black Stalker,
  -- 2026-12-26 17:36:44 to 17:36:54: at 27% health and 4% mana, too little for
  -- any heal, and dead with twenty healing potions in the bags: a healer at
  -- the heals never came to M.fight.)
  if drink() then return true end
  -- A burn on: a healer's part of it (Power Infusion, a mana potion) between heals.
  c.burn = burn_state() ~= nil
  if burn_press(nil) then return true end
  if not c.free then return false end
  c.closing = false
  return shut(cls) or cls.support(c) or false
end

return M
