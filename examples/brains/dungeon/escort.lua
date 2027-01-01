-- Companions to a player who leads by hand: Joel tanks, pulls and sets the
-- pace, and the companions follow, fight what is fighting the party, heal,
-- drink and roll. They never pull and never lead. Out of his party they stand
-- where they are and only defend themselves.
--
--   wb ctl <name> brain use lua:/path/to/dungeon/escort.lua
--   wb ctl <name> brain input leader <Name>   whose invitations are taken (also: leader none)
--   wb ctl <name> brain input rest | go       stop everything, stand still / carry on
--   wb ctl <name> brain input hold [N]        no move of our own for N seconds (60); still fights back and heals
--   wb ctl <name> brain input release         a dead companion lets go of the body now
--   wb ctl <name> brain input leave           out of the party
--
-- The leader's name may also be set in LEADERS below. Names are matched without
-- case. memory survives `brain reload`, not a restart.
memory = memory or {}

local LEADERS = {}   -- lower-case names whose invitations are taken, besides memory.leader

local field = include("field")
local camp = include("camp")
local combat = include("combat")
local class = include("class")
local lost = include("lost_sight")
local water = include("water")
local own_time = false     -- no leader of ours about: set each tick
-- Free time out of his party: Tirion's artisan (artisan.lua), switched on by
-- the input "artisan on". Without that file the companions only stand by.
local has_artisan, artisan = pcall(include, "artisan")
local has_data, data = pcall(include, "instances")
if not has_artisan then artisan = nil end

local SPIRIT_HEALER = 6491
local HEALERS = { [2] = true, [5] = true }   -- paladin, priest; a druid deals damage here
local me = string.lower(wb.name)

local function say(obs, text)
  wb.log(string.format("ES %.1f %s", obs.time, text))
end

-- Named once, kept over a restart: without it his invitation was declined.
-- Read at the first tick, so the log says it for whoever leads the group too.
local function recall()
  if memory.leader == nil and not memory.leader_read then
    memory.leader_read = true
    local k = wb.kept and wb.kept()
    if type(k) == "table" and type(k.leader) == "string" then
      memory.leader = k.leader
      wb.log("leader: " .. k.leader .. " (kept)")
    end
  end
end

local function trusted(name)
  if not name then return false end
  name = string.lower(name)
  recall()
  if memory.leader and name == memory.leader then return true end
  for _, n in ipairs(LEADERS) do if n == name then return true end end
  return false
end

-- The party member who leads, if it is Joel's character.
-- One who has been offline two minutes is away: free time (Tirion's artisan,
-- or standing by) while we stay in his party. A shorter gap, a disconnect or
-- a loading screen, is waited out where we are, so nobody wanders off from
-- the middle of a dungeon.
local function leader_of(obs)
  for _, m in ipairs(obs.party) do
    if m.is_leader and trusted(m.name) then
      if m.online ~= false then memory.offline_at = nil return m end
      memory.offline_at = memory.offline_at or obs.tick
      if obs.tick < memory.offline_at then memory.offline_at = obs.tick end
      if obs.tick - memory.offline_at < 480 then return m end
      return nil
    end
  end
end

-- Whether he is logged in: true, false, or nil where it is not known. While he is in our party, though offline, it is
-- never false: grouped with him nobody goes far. Outside it wb.online says it, from the server's who list: nothing at
-- first, and in an older client the word is missing. Neither counts as away. Asked anew as often as the server answers,
-- every five seconds: he is not to wait for us.
local function owner_on(obs)
  for _, m in ipairs(obs.party) do
    if trusted(m.name) then if m.online ~= false then return true end return nil end
  end
  local online = rawget(wb, "online")
  if not (online and memory.leader) then return nil end
  local known = online(memory.leader, 5)
  return known
end

local function unit_of(obs, guid)
  if not guid then return nil end
  for _, unit in ipairs(obs.units) do if unit.guid == guid then return unit end end
end

-- Whether a name or guid is one of the party (or the leader).
local function in_party(obs, guid, name)
  if name and trusted(name) then return true end
  for _, m in ipairs(obs.party) do
    if (guid and m.guid == guid) or (name and string.lower(m.name) == string.lower(name)) then return true end
  end
  return false
end

-- A living healer of the party in sight, within reach of us.
local function healer_near(obs)
  for _, m in ipairs(obs.party) do
    local u = unit_of(obs, m.guid)
    if u and not m.dead and not u.dead and HEALERS[u.class or 0] and (u.distance or 99) < 40 then return true end
  end
  return false
end

-- A mount on a unit: an aura whose spell seats it (aura 78).
local function mounted(guid)
  for _, a in ipairs(wb.auras(guid) or {}) do
    local f = wb.spell(a.spell)
    if f and f.auras and f.auras[1] == 78 then return true end
  end
  return false
end

-- Our own fastest mount, by name, if we know one.
local function our_mount()
  local best, speed
  for _, sp in ipairs(wb.spellbook() or {}) do
    local f = not sp.passive and wb.spell(sp.id)
    if f and f.auras[1] == 78 and f.auras[2] == 32 and (not speed or f.points[2] > speed) then best, speed = sp.name, f.points[2] end
  end
  return best
end

-- A healer raises the dead of the party who lie in reach, after the fight.
local RAISE = { "Resurrection", "Redemption", "Ancestral Spirit", "Revive" }
local function raise(obs)
  memory.raised = memory.raised or {}
  for _, m in ipairs(obs.party) do
    local u = unit_of(obs, m.guid)
    local at = memory.raised[m.guid]
    if m.dead and u and (u.distance or 99) < 28 and not (at and obs.tick >= at and obs.tick - at < 60) then
      for _, name in ipairs(RAISE) do
        if camp.known(name) then
          if obs.moving then wb.stop() return true end
          if camp.press(obs, name, m.guid) then
            memory.raised[m.guid] = obs.tick
            say(obs, "raising " .. m.name)
            return true
          end
        end
      end
    end
  end
  return false
end

-- No fears in a dungeon: what runs comes back with the next room. The class
-- engine is told these are not to be had.
local SCARES = { "Psychic Scream", "Fear", "Howl of Terror", "Intimidating Shout" }
local function calm(obs)
  if memory.petless and obs.tick - memory.petless > 50 then memory.petless = obs.tick - 50 end   -- no taming trips
  memory.shy = memory.shy or {}
  for _, name in ipairs(SCARES) do
    local id = camp.known(name)
    if id then memory.shy[id] = { at = obs.tick, wait = 8 } end
  end
end

-- ------------------------------------------------------------------ dead

-- Lie still while the fight goes on; let go when it is over, or when told.
-- Nobody can bring us back where we lie: the harness cannot take a
-- resurrection. A ghost walks to the body (one inside is shown at the
-- door, and the door takes us in) and takes it back.
-- The entrance of a known instance (instances.lua) on our map within `yards`
-- of a place, or nil.
local function door_by(obs, place, yards)
  if not has_data or not place or not place.x then return nil end
  for _, inst in pairs(data.instances) do
    local out = inst.outside
    if out and out.map == obs.map and (place.x - out.door.x) ^ 2 + (place.y - out.door.y) ^ 2 < yards * yards then return out end
  end
end

-- Into an instance's portal: the area trigger fires on stepping in. Standing
-- in it with nothing happening, step back to the meeting place and try again.
local function through(obs, out)
  local d = out.door
  local close = (obs.x - d.x) ^ 2 + (obs.y - d.y) ^ 2 < 9
  memory.in_door = close and (memory.in_door or 0) + 1 or 0
  if memory.in_door > 20 then memory.door_back = obs.tick + 24 memory.in_door = 0 end
  local to = memory.door_back and obs.tick < memory.door_back and out.meet or d
  if not obs.moving or memory.going ~= to.x then
    memory.going = to.x
    wb.move_to(to.x, to.y, to.z)
  end
end

local function recover(obs, foes)
  if not memory.died then
    memory.died = { tick = obs.tick }
    say(obs, "died")
  end
  for _, errand in ipairs(obs.errands) do
    if errand.stage == "sent" and errand.age < 5 then return end
  end
  if not obs.ghost then
    -- One of the party offers to raise us: yes.
    if wb.resurrect_offer then
      local guid, who = wb.resurrect_offer()
      if guid and in_party(obs, guid, who) then
        if memory.died.offer ~= guid then memory.died.offer = guid say(obs, "accepting a resurrection from " .. tostring(who)) end
        wb.accept_resurrect()
        return
      end
    end
    -- Lie still while the fight goes on, then let go; with a living healer of
    -- the party near, wait two minutes after it for a resurrection first.
    local waited = obs.tick - memory.died.tick
    local quiet = #foes == 0
    if quiet then memory.died.quiet = memory.died.quiet or obs.tick else memory.died.quiet = nil end
    local still = memory.died.quiet and obs.tick - memory.died.quiet or 0
    local healer = healer_near(obs)
    if memory.release or (not healer and ((quiet and waited > 40) or waited > 480)) or (healer and still > 480) then
      memory.release = nil
      say(obs, "releasing")
      wb.release()
    end
    return
  end
  local corpse = obs.corpse
  if not corpse then return end
  -- A minute and a half with the body no nearer (or not to be taken back):
  -- the spirit healer instead. Arlen and Rook stood thirty yards off a body
  -- in Dire Maul, at a door the ground there does not lead to.
  local d = memory.died
  -- A body inside an instance is shown lying at its door outside: in through
  -- the portal, five minutes at most, before anything else.
  local out = corpse.same_map and door_by(obs, corpse, 45)
  if out and (d.knocks or 0) < 1200 then
    d.knocks = (d.knocks or 0) + 1
    if d.knocks == 1 then say(obs, "the body is inside: through the door") end
    d.best_at = obs.tick
    return through(obs, out)
  end
  local far = corpse.same_map and corpse.distance or 9999
  if d.map ~= obs.map or not d.best or far < d.best - 2 then d.map, d.best, d.best_at = obs.map, far, obs.tick end
  if not d.healer and obs.tick - d.best_at > 360 then
    d.healer = obs.tick
    say(obs, string.format("the body is out of reach (%.0f yards): to the spirit healer", math.min(far, corpse.distance or far)))
  end
  if d.healer then
    for _, unit in ipairs(obs.units) do
      if unit.spirit_healer then
        if unit.distance > 4 then
          if not obs.moving then wb.approach(unit.guid, 3) end
        elseif obs.tick - (d.asked or -99) > 20 then
          d.asked = obs.tick
          wb.spirit_healer(unit.guid)
        end
        return
      end
    end
    local spot = wb.spawns and (wb.spawns(SPIRIT_HEALER, 1) or {})[1]
    if spot and include("unseen").step(obs, d, spot, function(text) say(obs, text) end) then return end
    if spot and not obs.moving then wb.move_to(spot.x, spot.y, spot.z) end
    return
  end
  if not corpse.same_map or corpse.distance > 30 then
    -- In the doorway with nothing happening: step back out and in again.
    if corpse.distance < 3 then
      memory.died.door = (memory.died.door or 0) + 1
      if memory.died.door > 20 then memory.died.door = -12 end
    end
    if (memory.died.door or 0) < 0 then
      memory.died.door = memory.died.door + 1
      if not obs.moving then wb.move_to(corpse.x + 8, corpse.y, corpse.z) end
      return
    end
    if not obs.moving or memory.died.going ~= corpse.x then
      memory.died.going = corpse.x
      wb.move_to(corpse.x, corpse.y, corpse.z)
    end
    return
  end
  if corpse.wait <= 0 then
    if obs.moving then wb.stop() end
    wb.reclaim()
  end
end

-- -------------------------------------------------------------- fighting

-- What has us. One given up for want of sight (lost_sight.lua) only when no other has us.
local function on_us(obs, foes)
  local on
  for _, f in ipairs(foes) do
    if f.target == obs.guid and (not on or lost.here(obs, on) and not lost.here(obs, f)) then on = f end
  end
  return on
end

-- Whom to hit: the leader's target when it is fighting us; else what is on
-- us; else what is on the healer; else what is on anyone. Nothing that is not
-- already fighting the party, ever: the leader pulls.
local function choose(obs, foes, leader)
  local lead = leader and unit_of(obs, leader.guid)
  local his = lead and unit_of(obs, lead.target)
  for _, f in ipairs(foes) do if his and f.guid == his.guid then return his, lead end end
  local on = on_us(obs, foes)
  if on then return on, lead end
  local healer
  for _, m in ipairs(obs.party) do
    local u = unit_of(obs, m.guid)
    if u and HEALERS[u.class or 0] then healer = u.guid end
  end
  for _, f in ipairs(foes) do if healer and f.target == healer then return f, lead end end
  return foes[1], lead
end

local function fight(obs, foes, leader, healer)
  local target, lead = choose(obs, foes, leader)
  local on_me = target and target.target == obs.guid
  if healer then
    if combat.support(obs) then return end
    -- With mana to spare the leader is mended early.
    if lead and lead.distance < 36 and lead.health < lead.max_health * 0.75 and obs.power > obs.max_power * 0.4 then
      for _, name in ipairs({ "Flash Heal", "Greater Heal", "Heal", "Lesser Heal", "Holy Light" }) do
        if camp.press(obs, name, lead.guid) then return end
      end
    end
    -- Never lose sight of him.
    if lead and lead.distance > 28 then
      if not obs.moving then wb.approach(lead.guid, 18) end
      return
    end
    if not on_me and obs.power < obs.max_power * 0.6 then return end
  end
  if not target then return end
  -- Let the leader have it first: a fresh one he has not touched waits.
  local fresh = target.target ~= obs.guid and lead and target.target ~= lead.guid and
                target.health > target.max_health * 0.95
  if fresh and not on_me then return end
  if memory.going then memory.going = nil if obs.moving then wb.stop() end end
  -- Alone with one behind a wall: not from where we stand. With him in view we stay: he comes for it.
  if on_me and not lead and lost.step(obs, target) then return end
  combat.fight(obs, target)
end

-- --------------------------------------------------------------- keeping up

local function keep_up(obs, leader)
  local lead = unit_of(obs, leader.guid)
  -- He rides: so do we, if we can. He is down from the saddle: so are we.
  if lead and not obs.in_combat then
    local riding = wb.mounted and wb.mounted()
    if mounted(lead.guid) then
      local mount = not riding and our_mount()
      if mount and camp.press(obs, mount) then return end
    elseif riding and lead.distance < 15 then
      wb.dismount()
      return
    end
  end
  if lead then
    memory.last = { x = lead.x, y = lead.y, z = lead.z, map = obs.map }
    if lead.distance > 10 and not obs.moving then
      local spot = combat.spot(obs, lead, 4)
      wb.move_to(spot.x, spot.y, spot.z)
    end
    return
  end
  -- Out of sight. Gone off gathering before he asked us in: back to where
  -- that free time began (artisan.back, #130), which is near where we left him.
  if artisan and artisan.back and artisan.back(obs) then return end
  -- Last seen by the door of an instance: he has gone in, and so do we.
  local last = memory.last
  local out = last and last.map == obs.map and door_by(obs, last, 40)
  if out then
    if memory.door_said ~= out.door.x then memory.door_said = out.door.x say(obs, "after " .. leader.name .. " through the door") end
    return through(obs, out)
  end
  memory.door_said = nil
  -- Then to where we last saw him, and wait for him to show.
  if last and leader.x and field.gap(obs, last) > 4 and not obs.moving then
    memory.going = last.x
    wb.move_to(last.x, last.y, last.z)
  end
end

-- ---------------------------------------------------------- entry points

function decide(obs)
  recall()
  memory.now = obs.time
  if artisan and artisan.guard then artisan.guard(obs) end      -- the fishing pole is no weapon
  if memory.resting then return end
  -- Held by hand: no move of our own for a while. Rolls are still answered,
  -- what attacks us is still fought, and a healer still heals.
  if memory.hold_for then memory.hold_until, memory.hold_for = obs.time + memory.hold_for, nil end
  if memory.hold_until and obs.time < memory.hold_until then
    combat.rolls(obs)
    if obs.dead or obs.ghost then return end
    local on = on_us(obs, field.engaged(obs, field.ours(obs)))
    if on then return combat.fight(obs, on) end      -- behind a wall too: a hold ends by itself, and is no walk of ours
    if HEALERS[obs.class] then combat.support(obs) end
    return
  end
  memory.hold_until = nil
  -- Rolls every tick. With the bags nearly full, pass.
  if obs.free_slots < 3 and memory.rolls then
    for i = #memory.rolls, 1, -1 do
      local r = memory.rolls[i]
      wb.roll(r.source, r.slot, "pass")
      wb.log("roll: pass on " .. (wb.item_name(r.item) or tostring(r.item)) .. ", bags full")
      table.remove(memory.rolls, i)
    end
  end
  combat.rolls(obs)
  if artisan and artisan.hand and artisan.hand(obs) then return end   -- potions sold by hand; any other trade is left to camp.hand
  -- A trade of water under way. In our own free time to whoever asks, from what we hold beyond our own need, as a
  -- resident mage does: Mira turned 174 asks away in a day with 640 water in the bags (25 Dec).
  own_time = leader_of(obs) == nil
  if (own_time and water or camp).hand(obs) then return end
  if camp.pick(obs) then return end   -- a lock the leader asked us to pick
  if camp.carry(obs) then return end   -- a torch for a brazier, and the like
  local leader = leader_of(obs)
  local foes = field.engaged(obs, field.ours(obs))
  if obs.dead or obs.ghost then return recover(obs, foes) end
  if memory.died then memory.died = nil say(obs, "back on our feet") end
  -- A summons from one of the party, out of a fight: yes. From anyone else: no.
  if wb.summon_offer then
    local guid = wb.summon_offer()
    if guid then
      local name = wb.player_name and wb.player_name(guid)
      if name and in_party(obs, guid, name) then
        if not obs.in_combat then
          say(obs, "accepting a summons from " .. name)
          wb.accept_summon()
          return
        end
      elseif name then
        say(obs, "declining a summons from " .. name)
        wb.decline_summon()
      end
    end
  end
  if not leader then
    -- Its own free time has to eat and drink too: artisan.step does not rest us, and Arlen went from node to node
    -- until 13 of 2,770 mana were left, with 34 waters in the bags (25 Dec).
    if artisan and memory.artisan and memory.artisan.on and #foes == 0 and not (artisan.busy and artisan.busy(obs)) and
       (camp.consume(obs) or combat.upkeep(obs)) then return end
    -- One with leave to go far for the healers' potions (artisan.lua) drops that the moment he logs in: to him where he
    -- is in sight, else back to where we parted, for his invitation.
    local leave = artisan and memory.artisan and memory.artisan.leave
    local on = leave and owner_on(obs)
    if on and #foes == 0 then
      if not memory.called then memory.called = true say(obs, "he is here: the errand is dropped") end
      for _, u in ipairs(obs.units) do
        local name = u.is_player and wb.player_name and wb.player_name(u.guid)
        if name and trusted(name) then
          if (u.distance or 0) > 8 then if not obs.moving then wb.approach(u.guid, 6) end elseif obs.moving then wb.stop() end
          return
        end
      end
      if artisan.back and artisan.back(obs) then return end
    end
    if not on then memory.called = nil end
    if artisan and not on and artisan.step(obs, foes, nil, leave and on == false or nil) then return end
    -- Not in his party: stand where we are; only defend ourselves.
    if memory.with then memory.with = nil say(obs, "not in the leader's party: standing by") end
    local on_me = on_us(obs, foes)
    if on_me then
      if not lost.step(obs, on_me) then combat.fight(obs, on_me) end
      return
    end
    if obs.moving then wb.stop() end
    if not camp.consume(obs) then combat.upkeep(obs) end
    return
  end
  if not memory.with then memory.with = leader.name say(obs, "with " .. leader.name) end
  calm(obs)
  local healer = HEALERS[obs.class] == true
  if leader.dead then
    -- He is down: hold here, mend, and wait for him.
    if #foes > 0 then return fight(obs, foes, nil, healer) end
    if obs.moving and memory.going then memory.going = nil wb.stop() end
    if healer and raise(obs) then return end
    if not camp.consume(obs) and not camp.care(obs, healer and "healer" or "damage") then combat.upkeep(obs) end
    return
  end
  if #foes > 0 then return fight(obs, foes, leader, healer) end
  if obs.in_combat then return end   -- something about us not yet seen: stay put
  if healer and (combat.support(obs) or raise(obs)) then return end
  local lead = unit_of(obs, leader.guid)
  -- He is going: keep up first, drink when he stops.
  local going = lead and lead.moving
  if not going then
    if lead and lead.distance < 30 and (camp.dress(obs) or camp.loot(obs)) then return end
    if camp.consume(obs) or camp.care(obs, healer and "healer" or "damage") or combat.upkeep(obs) then return end
  end
  keep_up(obs, leader)
end

-- The leader's requests over the peer bus (a lock to pick).
function on_message(peer, text)
  if artisan and artisan.heard and artisan.heard(peer, text) then return end   -- an order for potions; nothing else is claimed
  if own_time and water.heard(peer, text) then return end
  camp.heard(peer, text)
end

function on_invite(name)
  if trusted(name) and not memory.resting then
    wb.log("joining " .. name)
    wb.accept_invite()
  else
    wb.log("declining an invitation from " .. tostring(name))
    wb.decline_invite()
  end
end

function on_input(text)
  if artisan and artisan.input(text) then return end
  local words = {}
  for w in string.gmatch(text, "%S+") do words[#words + 1] = w end
  if words[1] == "leader" and words[2] then
    memory.leader = words[2] ~= "none" and string.lower(words[2]) or nil
    memory.leader_read = true
    local k = wb.kept and wb.kept()
    if type(k) ~= "table" then k = {} end
    k.leader = memory.leader
    if wb.keep then wb.keep(k) end
    wb.log("leader: " .. (memory.leader or "none"))
  elseif words[1] == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif words[1] == "go" then memory.resting, memory.hold_until = nil, nil
  elseif words[1] == "hold" then   -- hold N: no move of our own for N seconds (default 60); hold 0 ends it
    local n = tonumber(words[2] or "60") or 60
    if n <= 0 then memory.hold_until, memory.hold_for = nil, nil else memory.hold_for = n end
    wb.log("hold: " .. n .. " s")
  elseif words[1] == "release" then memory.release = true
  elseif words[1] == "leave" then wb.leave_party()
  end
end
