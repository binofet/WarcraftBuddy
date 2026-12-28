-- The tank's part for the classes dungeon/party.lua has no buttons for: a
-- druid in bear form and a paladin with Righteous Fury. A warrior's stays in
-- party.lua. Spells by name; one not known is passed over, so a druid
-- without a bear form falls back to the class file.
--
--   local tank = include("raid/tank")
--   if tank.fight(obs, target) then return end   -- true: it used the tick
--   tank.rest(obs)                                -- out of a fight: leave the bear, to drink and mend
local camp = include("dungeon/camp")
local M = {}

local DRUID, PALADIN = 11, 2
local BEARS = { "Dire Bear Form", "Bear Form" }

-- A press by name, unless it is still cooling down: half of a warrior's
-- presses came back "not ready" (Gardan, 09:23). The server does not always
-- say what is left, so our own launches are remembered, and the second and a
-- half all abilities share, but for these:
local FREE = { ["Taunt"] = true, ["Shield Block"] = true, ["Last Stand"] = true, ["Shield Wall"] = true, ["Growl"] = true, ["Hand of Reckoning"] = true,
  ["Maul"] = true, ["Heroic Strike"] = true, ["Barkskin"] = true, ["Survival Instincts"] = true, ["Frenzied Regeneration"] = true }
-- One laid on the next swing waits for it up to three seconds, and nothing else
-- was pressed meanwhile: seven Shield Slams a minute (Maldan, 17:32). They are
-- looked past, and are not laid on twice.
local SWING = { ["Heroic Strike"] = true, ["Cleave"] = true, ["Maul"] = true }
local function press_past(obs, name, guid)
  local all, kept, laid = obs.presses, {}, false
  for _, p in ipairs(all) do
    local f = p.spell and wb.spell(p.spell)
    if f and SWING[f.name] and (p.stage == "sent" or p.stage == "started") then laid = laid or (p.age or 9) < 3 else kept[#kept + 1] = p end
  end
  if laid and SWING[name] then return false end
  obs.presses = kept
  local pressed = camp.press(obs, name, guid)
  obs.presses = all
  return pressed
end

local function press(obs, name, guid)
  local id = camp.known(name)
  if not id or (wb.cooldown and wb.cooldown(id) or 0) > 0 then return false end
  local seen = memory.launched
  if not seen or obs.tick < seen.tick then seen = { tick = obs.tick, at = {} } memory.launched = seen end
  if seen.tick ~= obs.tick or not seen.read then
    seen.tick, seen.read = obs.tick, true
    for _, p in ipairs(obs.presses) do
      if p.stage == "launched" and p.spell and p.age then
        local at = obs.tick - math.floor(p.age * 4)
        seen.at[p.spell] = math.max(seen.at[p.spell] or at, at)
        local f = wb.spell(p.spell)
        if f and not FREE[f.name] then seen.shared = math.max(seen.shared or at, at) end
      end
    end
  end
  if not FREE[name] and seen.shared and obs.tick - seen.shared < 6 then return false end
  local at, wait = seen.at[id], (wb.spell(id) or {}).cooldown or 0
  if name == "Mangle (Bear)" and camp.aura(obs.guid, "Berserk") then wait = 0 end      -- no cooldown while it lasts
  if at and wait > 1.5 and obs.tick - at < wait * 4 then return false end
  return press_past(obs, name, guid)
end

local function bear(obs)
  for _, name in ipairs(BEARS) do
    local a = camp.aura(obs.guid, name)
    if a then return a end
  end
end

-- A druid who tanks, not yet a bear and able to be one.
function M.unready(obs)
  return obs.class == DRUID and not bear(obs) and (camp.known(BEARS[1]) or camp.known(BEARS[2])) and true or false
end

-- Into the bear before the first blow and on the way back with a pull, not only
-- at the first press of a fight that has come to its place. True on the tick it is
-- pressed. (Sevdan and Nordan, Stratholme, 2026-12-27, five recordings: 196 of 201
-- fights took their first blow in caster form; the bear came 3 to 5 s later at the
-- median, in 72 not at all. All three deaths, 07:12:52, 08:24:40 and 09:03:15, were
-- on the way back with a pack, never a bear: 4,207 health in place of 5,017 and
-- none of its armour.)
function M.ready(obs)
  if not M.unready(obs) then return false end
  for _, name in ipairs(BEARS) do if camp.known(name) then return camp.press(obs, name) end end
  return false
end

-- How many enemies stand close enough for a blow at everything around.
local function close(obs, yards)
  local n = 0
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and not u.is_player and u.distance < yards and u.target and (tonumber(u.target, 16) or 0) ~= 0 then n = n + 1 end
  end
  return n
end

-- Is one of those a roar would reach without it, or a warrior's shout? One who comes late is
-- roared at too. One the last roar left without it (immune, or it missed) is not asked for
-- again until it has had it or has been away: else the roaring would have no end.
local function unroared(obs)
  local was, now, any = type(memory.roared) == "table" and memory.roared or {}, {}, false
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and not u.is_player and u.distance < 8 and u.target and (tonumber(u.target, 16) or 0) ~= 0 then
      local has = camp.aura(u.guid, "Demoralizing Roar") or camp.aura(u.guid, "Demoralizing Shout")
      now[u.guid] = not has and was[u.guid] or nil
      any = any or not has and not now[u.guid]
      if not has then now[#now + 1] = u.guid end
    end
  end
  memory.roared = now
  return any
end
local function roar(obs)
  if not unroared(obs) or not press(obs, "Demoralizing Roar") then return false end
  for _, guid in ipairs(memory.roared) do memory.roared[guid] = true end
  return true
end

-- One that strikes us and is in a rage: something on it makes it strike faster or harder (the auras for
-- attack speed, 138, and for damage in hundredths, 79; Enrage 8599 has both). Timmy the Cruel does it in every
-- fight, 55 of 55 films, and his blows on us go from 293 to 714 health a second.
local FASTER, HARDER = 138, 79
local function raging(obs)
  for _, u in ipairs(obs.units) do
    if u.hostile and not u.dead and not u.is_player and u.target == obs.guid and u.distance < 8 then
      for _, a in ipairs(wb.auras(u.guid) or {}) do
        local f = wb.spell(a.spell)
        for i, kind in ipairs(f and f.auras or {}) do
          if (kind == FASTER or kind == HARDER) and (f.points and f.points[i] or 0) > 0 then return u, a, f end
        end
      end
    end
  end
  return false
end

local function close_in(obs, target)
  if obs.attack_target ~= target.guid then wb.attack(target.guid) end
  if target.distance > 4.5 then
    if not obs.moving then wb.approach(target.guid, 2.5) end
  elseif target.middle and obs.moving and target.distance < 3.5 then wb.stop()      -- not on to the middle of a big one
  elseif not obs.moving and math.abs(target.bearing or 0) > 0.3 then
    wb.face_unit(target.guid)
  end
end

-- The server refuses the bear from inside another form (reason 68: Sevdan,
-- 08:52, 34 refusals in Moonkin Form, and the healer and she died): the other
-- form goes first, the bear on the next tick.
local OTHERS = { "Moonkin Form", "Travel Form", "Cat Form", "Aquatic Form" }
local function as_bear(obs, target)
  if not bear(obs) and (camp.known(BEARS[1]) or camp.known(BEARS[2])) then
    for _, name in ipairs(OTHERS) do
      local a = camp.aura(obs.guid, name)
      if a and wb.cancel_aura then
        wb.cancel_aura(a.spell)
        close_in(obs, target)
        return true
      end
    end
  end
  if not bear(obs) then
    for _, name in ipairs(BEARS) do
      if camp.known(name) then
        press(obs, name)
        close_in(obs, target)
        return true
      end
    end
    return false
  end
  close_in(obs, target)
  if not M.spare and target.target ~= obs.guid and target.distance < 28 and press(obs, "Growl", target.guid) then return true end
  if not M.spare and target.target ~= obs.guid and press(obs, "Faerie Fire (Feral)", target.guid) then return true end
  -- Barkskin at once against one in a rage, not only when low: Nordan went from full health to nothing in 2.4
  -- seconds (27 Dec 13:56:56), and between two decisions there was no time below a third.
  -- Each rage is written down once, with what makes it and for how long: what lasts for ever, like an aura of the
  -- pack's, is not to draw it, and whether it does was in no log (27 Dec, asked for by the raid's count).
  if camp.known("Barkskin") then
    local u, a, f = raging(obs)
    if u then
      local pressed = press(obs, "Barkskin")
      local key, said = u.guid .. ":" .. a.spell, type(memory.rage_said) == "table" and memory.rage_said or {}
      if pressed or said.key ~= key then
        memory.rage_said = { key = key }
        wb.log(string.format("RAGE %s by %s %d, %s left: Barkskin %s", u.name or tostring(u.entry), f.name or "?", a.spell,
          a.remaining and string.format("%.0f s", a.remaining) or "no end", pressed and "pressed" or "not ready"))
      end
      if pressed then return true end
    end
  end
  if obs.health < obs.max_health * 0.35 and (press(obs, "Survival Instincts") or press(obs, "Barkskin") or press(obs, "Frenzied Regeneration")) then return true end
  if target.distance > 5 then return true end
  -- The roar only where it is not: with two beside it a bear roared at every chance, for the roar has
  -- no cooldown, and had no rage and no time for more. Two bears in 5,710 seconds of fights: 730
  -- roars, 208 Swipes, 63 Mangles (the logs of Sevdan and Nordan up to 27 Dec 09:40).
  local crowd = close(obs, 8) >= 2
  if crowd and roar(obs) then return true end
  -- Berserk: for fifteen seconds Mangle strikes three and has no cooldown, so for two or more.
  if crowd and camp.known("Mangle (Bear)") and press(obs, "Berserk") then return true end
  if press(obs, "Mangle (Bear)", target.guid) then return true end
  if crowd and (press(obs, "Swipe (Bear)") or press(obs, "Swipe")) then return true end
  if press(obs, "Maul", target.guid) or press(obs, "Swipe (Bear)") then return true end
  return true
end

local function as_paladin(obs, target)
  if camp.known("Righteous Fury") and not camp.aura(obs.guid, "Righteous Fury") and press(obs, "Righteous Fury") then return true end
  if not M.spare and target.target ~= obs.guid and target.distance < 28 and press(obs, "Hand of Reckoning", target.guid) then return true end
  if not memory.no_bounce and target.distance > 6 and target.distance < 28 and press(obs, "Avenger's Shield", target.guid) then return true end
  if obs.health < obs.max_health * 0.3 and press(obs, "Divine Protection") then return true end
  if target.target == obs.guid and target.distance < 8 and not camp.aura(obs.guid, "Holy Shield") and press(obs, "Holy Shield") then return true end
  if target.distance < 5 and press(obs, "Hammer of the Righteous", target.guid) then return true end
  if close(obs, 8) >= 2 and obs.power > obs.max_power * 0.3 and press(obs, "Consecration") then return true end
  return false   -- the rest is the class file's
end

function M.fight(obs, target)
  if obs.class == DRUID then return as_bear(obs, target) end
  if obs.class == PALADIN then return as_paladin(obs, target) end
  return false
end

-- A warrior's, for the raid (party.lua has its own): stance, taunt, the
-- shield up while something hits us, then threat with every point of rage.
-- He met Broodlord with no rage at all, one blow of 145, and lost him in two seconds (25 Dec 18:09:55).
function M.rage(obs, target)
  return obs.class == 1 and target.distance < 20 and obs.power < 200 and obs.health > obs.max_health * 0.6 and press(obs, "Bloodrage")
end

local function as_warrior(obs, target)
  if camp.known("Defensive Stance") and not camp.aura(obs.guid, "Defensive Stance") and press(obs, "Defensive Stance") then return true end
  close_in(obs, target)
  if M.rage(obs, target) then return true end
  if not M.spare and target.target ~= obs.guid and target.distance < 5 and press(obs, "Taunt", target.guid) then return true end
  if obs.health < obs.max_health * 0.35 and press(obs, "Last Stand") then return true end
  -- Fourteen imps killed the first tank in three seconds (10:18): against a crowd it does not wait.
  if not M.keep_wall and obs.health < obs.max_health * (close(obs, 10) >= 6 and 0.85 or 0.25) and press(obs, "Shield Wall") then return true end
  if target.distance > 5 then return true end
  if target.target == obs.guid and press(obs, "Shield Block") then return true end
  if close(obs, 8) >= 2 and press(obs, "Shockwave", target.guid) then return true end
  if press(obs, "Shield Slam", target.guid) or press(obs, "Revenge", target.guid) then return true end
  if close(obs, 8) >= 3 and press(obs, "Thunder Clap") then return true end
  if not camp.aura(target.guid, "Demoralizing Shout") and press(obs, "Demoralizing Shout") then return true end
  if press(obs, "Concussion Blow", target.guid) or press(obs, "Devastate", target.guid) or press(obs, "Sunder Armor", target.guid) then return true end
  if obs.power >= 500 then press(obs, "Heroic Strike", target.guid) end
  return true
end

-- For the raid: true when it used the tick, whatever the class.
-- `spare`: another tank holds this one, so no taunt; a warrior is left to its
-- class file, which deals damage and draws less. `next_up`: no taunt holds
-- this one, so every tank makes all the threat it can, to be next in turn.
function M.raid(obs, target, spare, next_up)
  M.spare = spare
  if spare and obs.class == 1 and not next_up then return false end
  if obs.class == 1 and camp.known("Defensive Stance") then return as_warrior(obs, target) end
  return M.fight(obs, target)
end

-- For the raid, every tick in its place, before anything else is done: `soon` is true from the
-- pull's call until the fight is over. The bear went on only with the first press at a target
-- within reach, and came off after every fight, so each fight could begin without it. True on
-- the tick a form is changed. And what the form was at the first blow of each fight is written,
-- for nothing told it: no raid was recorded, and the raid's log named no form (27 Dec).
function M.guard(obs, soon)
  if obs.class ~= DRUID or obs.dead or obs.ghost then M.on, M.was = nil, nil return false end
  if not obs.in_combat then M.struck = nil
  elseif not M.struck and M.was and obs.health < M.was then
    M.struck = true
    wb.log(string.format("FORM at the first blow: %s, %d of %d health", bear(obs) and "a bear" or "no bear", obs.health, obs.max_health or 0))
  end
  M.was = obs.health
  M.on = soon or nil
  if not soon or not M.unready(obs) or obs.casting_spell and obs.casting_spell ~= 0 then return false end
  for _, name in ipairs(OTHERS) do      -- refused from inside another form, as in as_bear
    local a = camp.aura(obs.guid, name)
    if a and wb.cancel_aura then wb.cancel_aura(a.spell) return true end
  end
  return M.ready(obs)
end

function M.rest(obs)
  if obs.class ~= DRUID or obs.in_combat or M.on or not wb.cancel_aura then return false end
  local a = bear(obs)
  if not a then return false end
  wb.cancel_aura(a.spell)
  return true
end

return M
