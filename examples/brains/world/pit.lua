-- The last one standing, in the pit of the Gurubashi Arena: everybody on a list against everybody else on it, whatever
-- side they are of, until one is left.
--
--   local pit = include("world/pit")
--   pit.step(obs)        -- every tick; true while a round has us (on its list, from its call to its end, or for the fallen
--                        -- till it stands on the north stand again)
--   pit.standing(round)  -- the names still in, by everybody's own notes
--   pit.rise(obs)        -- dead with no round on: back into the body; true while at it
--
-- A round is a note on the board "pit", put up by whoever calls it (a referee, or `on_input` of world/pit_fight.lua):
--   { id = "steel", names = { "Saldor", ... }, bell = obs.time when it starts, gone = { names that are out by the caller's word } }
-- Taken down, the round is over for all at once: that is the word to stop. Everybody on the list keeps a note of its own on
-- the board "pitmen": { round = id, state = "ready" | "in" | "out" | "won", at = time, seen = time, by = name of who felled it },
-- written anew every second while it is in, so that a client that is gone can be told from one that fights (referee.lua).
--
-- The server makes two of one side enemies only where the ground is free for all and both of us carry its mark, and not in one
-- party (Player::UpdateArea, Unit::_IsValidAttackTarget). obs.ffa says we carry it; without it no blow is struck.
-- We strike nobody who is not on the list, and show the class files nobody else: whoever looks on from the rim is neither
-- counted for a spell around us nor healed.
--
-- The ring needs no clock. It is as large as those left need, each as much ground as each of thirty-six has in the whole
-- pit, so it closes with every one who falls. Between the last two nobody mends: two healers would never end.
local combat = include("combat")
local M = {}

local MIDDLE = { map = 0, x = -13210.4, y = 276, z = 21.9 }
local FLOOR = 36          -- yards level about the middle in every direction (our navigation map, 24 directions, 26 Dec 2026)
local FULL = 36           -- who fills it: the guests of the first party. No measured best; the first rounds are to show it
local RECLAIM = 39        -- yards from the body where the server lets us back into it (Corpse.h, CORPSE_RECLAIM_RADIUS)
local STAND = { { x = -13230, y = 345, z = 43 }, { x = -13184, y = 345, z = 43 } }        -- along the north stand, outside the free-for-all ground
local HEAL, HEAL_MAX, HEAL_OVER_TIME = 10, 67, 8          -- the client's spell effects and aura
local MENDS = { ["Holy Shock"] = true, ["Penance"] = true, ["Swiftmend"] = true, ["Lifebloom"] = true }      -- their data does not say so

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function low(name) return string.lower(name or "") end

local function call()
  for _, who in ipairs(wb.posters and wb.posters("pit") or {}) do
    local r = wb.posted("pit", who)
    if type(r) == "table" and type(r.id) == "string" and type(r.names) == "table" and type(r.bell) == "number" then return r end
  end
  return nil
end
M.round = call            -- the round that is called or on: { id, names, bell, gone }, or nil

local names = {}          -- guid -> name: the server tells it once
local function name_of(u)
  if not names[u.guid] then names[u.guid] = u.name or wb.player_name(u.guid) end
  return names[u.guid] and low(names[u.guid])
end

-- Whose blow was the last to land on us, by name; nil when the server told us of none.
local function felled_by(obs)
  local last
  for _, b in ipairs(wb.blows and wb.blows(10) or {}) do
    if b.to == obs.guid and b.landed and b.kind ~= "heal" and b.by and b.by ~= obs.guid then last = b.by end      -- oldest first
  end
  return last and name_of({ guid = last })
end

local function note(p, obs, state)
  if p.state ~= state then
    p.state, p.at = state, obs.time
    if state == "out" and (obs.dead or obs.ghost) then p.by = felled_by(obs) end
    wb.log("pit: " .. p.id .. ": " .. state .. (p.by and " by " .. p.by or ""))
  elseif state == "out" or state == "won" or obs.tick % 4 ~= 0 then return end
  wb.post("pitmen", { round = p.id, state = state, at = p.at or obs.time, seen = obs.time, by = p.by })
end

function M.standing(r)
  local out, left = {}, {}
  for _, name in ipairs(type(r.gone) == "table" and r.gone or {}) do out[low(name)] = true end
  for _, name in ipairs(wb.posters("pitmen") or {}) do
    local n = wb.posted("pitmen", name)
    if type(n) == "table" and n.round == r.id and n.state == "out" then out[low(name)] = true end
  end
  for _, name in ipairs(r.names) do if not out[low(name)] then left[#left + 1] = low(name) end end
  return left
end

function M.radius(left) return FLOOR * math.min(1, math.sqrt(left / FULL)) end

-- The end, for whatever reason: nothing of ours strikes on.
local function over(p)
  if p.fought then
    wb.stop_attack()
    if wb.pet_follow then wb.pet_follow() end
  end
  if wb.post then wb.post("pitmen", nil) end
  memory.pit = nil
end

-- The spells that mend, held back by the class files' own memory of what is not ready: a second at a time, so it ends by itself.
local mends
local function hold_mending(obs)
  if not mends then
    mends = {}
    for _, s in ipairs(wb.spellbook() or {}) do
      local f, yes = wb.spell(s.id), MENDS[s.name]
      for i = 1, 3 do
        local e, a = f and f.effects and f.effects[i], f and f.auras and f.auras[i]
        if e == HEAL or e == HEAL_MAX or a == HEAL_OVER_TIME then yes = true end
      end
      if yes then mends[#mends + 1] = s.id end
    end
  end
  memory.cool = memory.cool or {}
  for _, id in ipairs(mends) do memory.cool[id] = math.max(memory.cool[id] or 0, obs.tick + 4) end
end

-- Our own place at the rim, by our place on the list.
local function place(p)
  local a = 2 * math.pi * p.mine / p.of
  return { x = MIDDLE.x + FLOOR * math.cos(a), y = MIDDLE.y + FLOOR * math.sin(a), z = MIDDLE.z }
end

-- The server keeps a hunter's Auto Shot on through a fall, and shoots on by itself as soon as its target is alive and in reach again,
-- in the middle of the peace: 28 December 2026, 36 shots at a guest on the stand and two deaths by them. Leaving the attack does
-- not end it (CMSG_ATTACKSTOP leaves the repeating spell alone); Feign Death does (SpellAuraEffects.cpp, HandleFeignDeath), standing
-- or walking. Pressed once we are alive and no longer in the round, until its cooldown says that it was taken.
local FEIGN = 5384
local function hold_fire(obs)
  if not memory.hold_fire then return false end
  if memory.hold_fire == "asked" and wb.cooldown(FEIGN) > 0 then
    memory.hold_fire = nil
    if wb.cancel_aura then wb.cancel_aura(FEIGN) end      -- up again
    wb.log("pit: holds fire")
    return false
  end
  if obs.tick % 4 ~= 0 or obs.casting_spell or wb.cooldown(FEIGN) > 0 then return false end
  local knows = false
  for _, s in ipairs(wb.spellbook() or {}) do knows = knows or s.id == FEIGN end
  if not knows then memory.hold_fire = nil return false end
  memory.hold_fire = "asked"
  wb.cast(FEIGN)
  return true
end

-- The fallen gets up and goes to the north stand: into the body as soon as the server allows, but outside the ring of those
-- who still fight. True while at it.
function M.rise(obs, p)
  if obs.dead and not obs.ghost then
    if obs.tick % 12 == 0 then wb.release() end
    return true
  end
  if obs.ghost then
    local body = obs.corpse
    if obs.tick % 4 ~= 0 or not body or not body.same_map then return true end
    if body.distance < RECLAIM and (not p or flat(obs, MIDDLE) > M.radius(#p.left)) then
      if obs.moving then wb.stop() end
      if (body.wait or 0) <= 0 then wb.reclaim() end
    elseif not obs.moving then wb.move_to(body.x, body.y, body.z) end
    return true
  end
  if hold_fire(obs) then return true end
  if not p or p.up then return false end
  local k = p.mine / p.of
  local at = { x = STAND[1].x + k * (STAND[2].x - STAND[1].x), y = STAND[1].y, z = STAND[1].z }
  if flat(obs, at) <= 3 then
    if not p.up then p.up = true wb.log("pit: " .. p.id .. ": at the stand " .. math.floor(obs.time - (p.at or obs.time)) .. " s after the fall") end
    return false
  end
  if not obs.moving then wb.move_to(at.x, at.y, at.z) end
  return true
end

-- What we hold to eat and to drink, by what it does: aura 84 gives health back, 85 mana (the client's spell data); the one
-- for the highest level first. True while something is missing and being had. (26 Dec 2026: of four who had just risen, two
-- were at 72 and 79% health at the next bell, 75 seconds on.)
local FOOD, DRINK = 84, 85
local function meal(obs)
  local hungry = obs.health < obs.max_health
  local thirsty = obs.power_type == 0 and obs.power < obs.max_power
  if obs.in_combat or not (hungry or thirsty) then return false end
  local on = {}
  for _, a in ipairs(wb.auras(obs.guid) or {}) do
    local f = wb.spell(a.spell)
    for i = 1, 3 do if f and f.auras and f.auras[i] then on[f.auras[i]] = true end end
  end
  local at_it = hungry and on[FOOD] or thirsty and on[DRINK] or false
  if obs.tick % 8 ~= 0 then return at_it end
  local best = {}
  for _, item in ipairs(wb.items and wb.items() or obs.items or {}) do
    local facts = not item.worn and wb.item(item.entry)
    local f = facts and facts.class == 0 and facts.use_spell and (facts.required_level or 0) <= obs.level and wb.spell(facts.use_spell)
    for i = 1, 3 do
      local a = f and f.auras and f.auras[i]
      if (a == FOOD or a == DRINK) and (not best[a] or (facts.required_level or 0) > best[a].level) then best[a] = { guid = item.guid, level = facts.required_level or 0 } end
    end
  end
  local want = hungry and not on[FOOD] and best[FOOD] or thirsty and not on[DRINK] and best[DRINK]
  if want then wb.use_item(want.guid) return true end
  return at_it
end

local function before(obs, p)
  if obs.party and #obs.party > 0 then                    -- one party is no rival to itself
    if obs.tick % 20 == 0 then wb.leave_party() end
    return
  end
  local at = place(p)
  if flat(obs, at) > 3 then
    -- At once, and again when it stands short of it. Whoever is called may be on another walk (26 Dec 2026, the first round:
    -- all four were off to an inn, went on to it, and were out at the bell for not being there).
    if not p.sent or not obs.moving then p.sent = true wb.move_to(at.x, at.y, at.z) end
    return
  end
  if obs.moving or obs.casting_spell then return end
  if meal(obs) or combat.upkeep(obs) then p.faced = nil return end
  note(p, obs, "ready")                                  -- at its place, fed and buffed: the referee may ring
  if not p.faced then p.faced = true wb.face(math.atan2(MIDDLE.y - obs.y, MIDDLE.x - obs.x)) end
end

local function fight(obs, p)
  if obs.ffa ~= true then
    if not p.unmarked then p.unmarked = true wb.log("pit: " .. p.id .. ": the bell, but no free-for-all mark on us: no blow") end
    if flat(obs, MIDDLE) > FLOOR and (not p.sent or not obs.moving) then p.sent = true wb.move_to(MIDDLE.x, MIDDLE.y, MIDDLE.z) end
    return
  end
  if p.state ~= "in" then wb.log(string.format("pit: %s: in with %d%% health", p.id, 100 * (obs.health or 0) / math.max(obs.max_health or 1, 1))) end
  note(p, obs, "in")
  p.fought = true
  if obs.class == 3 then memory.hold_fire = true end
  local left, count = {}, #p.left
  for _, name in ipairs(p.left) do left[name] = true end
  local ring = M.radius(count)
  local shown, inside, any = {}, false, false
  for _, u in ipairs(obs.units or {}) do
    if u.is_player then
      if u.hostile and not u.dead and left[name_of(u) or ""] then
        shown[#shown + 1], any = u, true
        inside = inside or flat(u, MIDDLE) <= ring
      end
    elseif not u.hostile or u.ffa or u.targeting_me then shown[#shown + 1] = u end        -- our own pet, theirs, a beast at us
  end
  obs.units = shown
  if count <= 2 then hold_mending(obs) end
  -- Outside the ring: in, before anything else. Whoever cannot move just now fights where it stands.
  if flat(obs, MIDDLE) > ring and not obs.casting_spell then
    if obs.moving and p.inward then return end
    if obs.tick % 4 == 0 then p.inward = true wb.move_to(MIDDLE.x, MIDDLE.y, MIDDLE.z) return end
  elseif p.inward then
    p.inward = nil
    wb.stop()
  end
  if not any then return end
  local foe = combat.pick(obs, function(u) return u.is_player and u.hostile and (not inside or flat(u, MIDDLE) <= ring) end, 2 * FLOOR)
  if foe then combat.fight(obs, foe) end
end

function M.step(obs)
  local p = memory.pit
  if p ~= nil and (type(p) ~= "table" or type(p.id) ~= "string" or type(p.left) ~= "table") then p, memory.pit = nil, nil end
  if obs.tick % 4 == 0 or not p then
    if not p and obs.tick % 4 ~= 0 then return false end
    local r = call()
    if p and (not r or r.id ~= p.id) then over(p) p = nil end
    if not r then return false end
    if not p then
      local me = low(wb.player_name(obs.guid))
      for i, name in ipairs(r.names) do
        if low(name) == me then p = { id = r.id, mine = i, of = #r.names, me = me, left = {} } end
      end
      if not p then return false end
      -- A load in the middle of a round: what we had written of ourselves stands.
      local was = wb.posted("pitmen", me)
      if type(was) == "table" and was.round == r.id then p.state, p.at, p.by = was.state, was.at, was.by end
      memory.pit = p
    end
    p.bell, p.left = r.bell, M.standing(r)
  end
  if p.state == "out" then return M.rise(obs, p) end
  if p.state == "won" then hold_fire(obs) return true end
  if obs.time < p.bell then
    if obs.dead or obs.ghost then M.rise(obs) else before(obs, p) end
    return true
  end
  if obs.dead or obs.ghost then note(p, obs, "out") return true end
  local still = false
  for _, name in ipairs(p.left) do still = still or name == p.me end
  if not still or #p.left == 1 then                       -- out by the caller's word, or the last
    if p.fought then wb.stop_attack() if wb.pet_follow then wb.pet_follow() end end
    if still then wb.stop() wb.emote("victory") end
    note(p, obs, still and "won" or "out")
    return true
  end
  fight(obs, p)
  return true
end

return M
