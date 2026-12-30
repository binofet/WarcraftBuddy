-- Somebody we walk with (a stop with `follow`) is a friend with health: the
-- healer mends him like one of the party once the party is safe. (The
-- Disciple of Naralex, the Horde 19s, 2026-12-25 15:26:52 to 15:27:50: 1,299
-- health gone in 58 seconds with no heal on him; the healing rules read
-- players only.) Every member knows the dungeon's stops, so no word is needed.
-- So are those of the place who fight beside us (the row's `beside`): the one whose death ends the event ("ends") before
-- the others. (Zul'Farrak's captives, 30 Dec 2026; the owner: "We have to protect them.")
-- Not every friend can be healed: the server takes a player's heal only on a creature marked for it, by the published data
-- Sergeant Bly and the Disciple, not Bly's four nor Emi Shortfuse. Any other is refused as a bad target (12): tried once.
local M = {}
local field = include("field")
local BAD_TARGET = 12

local HURT = 0.7     -- of his health: under it he is mended
local TANK = 0.75    -- of the tank's: under it the tank comes first
local OURS = 0.6     -- of another of ours: under it that one comes first
local MANA = 0.25    -- of ours: under it what is left is the party's
local REACH = 36     -- yards
-- Slow and cheap before quick and dear; the first one known is used.
local HEALS = { "Greater Heal", "Heal", "Lesser Heal", "Healing Wave", "Healing Touch", "Holy Light" }

local function part(u) return (u.max_health or 0) > 0 and (u.health or 0) / u.max_health or 1 end

local function named(name)
  for _, h in ipairs(HEALS) do if h == name then return true end end
  return false
end
-- What became of our last heal on one of them: refused as a bad target, no more of them on that kind.
local function answered(obs, say)
  local w = memory.ward_press
  if type(w) ~= "table" or type(w.tick) ~= "number" then return end
  if obs.tick < w.tick or obs.tick - w.tick > 40 then memory.ward_press = nil return end
  local him   -- alive: a dead one is a bad target too
  for _, u in ipairs(obs.units or {}) do if u.guid == w.guid and not u.dead and (u.health or 0) > 0 then him = u end end
  for _, p in ipairs(him and obs.presses or {}) do
    local went = p.stage == "launched"   -- the server's word that the cast went off
    local f = (went or p.stage == "failed" and p.reason == BAD_TARGET) and p.spell and wb.spell(p.spell)
    if type(f) == "table" and named(f.name) and math.abs(obs.tick - (p.age or 0) * 4 - w.tick) <= 2 then   -- that very press
      if went then
        if memory.ward_yes ~= w.guid and say then   -- the first on each of them
          memory.ward_yes = w.guid
          say(obs, string.format("our %s on %s went through: %.0f%% health at the press, %.0f%% now", f.name, w.name, 100 * (w.part or 0), 100 * part(him)))
        end
        memory.ward_press = nil
        return
      end
      if type(memory.ward_no) ~= "table" then memory.ward_no = {} end
      memory.ward_no[w.entry], memory.ward_press = true, nil
      if say then say(obs, string.format("%s cannot be healed by us: the server refuses it", w.name)) end
      return
    end
  end
end

-- Him, alive, a friend, in reach, in sight and hurt; or nil. `below`: under that part of his health.
function M.hurt(obs, stops, below)
  local with, no = {}, type(memory.ward_no) == "table" and memory.ward_no or {}
  for _, st in ipairs(stops or {}) do
    if type(st) == "table" and st.follow and type(st.talk) == "number" then with[st.talk] = true end
  end
  for entry, how in pairs(type(field.beside) == "table" and field.beside or {}) do with[entry] = how end
  local best
  for _, u in ipairs(obs.units or {}) do
    if with[u.entry] and not no[u.entry] and u.hostile == false and not u.is_player and not u.dead and (u.health or 0) > 0 and part(u) < (below or HURT) and
       (u.distance or 999) <= REACH and not (rawget(wb, "sight") and wb.sight(u.guid) == false) then
      local first, was = with[u.entry] == "ends", best and with[best.entry] == "ends"
      if not best or first and not was or first == was and part(u) < part(best) then best = u end
    end
  end
  return best
end

function M.safe(obs, lead)
  if type(lead) ~= "table" or lead.dead or part(lead) < TANK then return false end
  if (obs.max_power or 0) <= 0 or (obs.power or 0) < obs.max_power * MANA or part(obs) < OURS then return false end
  for _, m in ipairs(obs.party or {}) do
    if not m.dead and m.in_view ~= false and (m.health or 0) > 1 and part(m) < OURS then return false end
  end
  return true
end

-- True when a heal on him was pressed. `first`: before the party's own scratches, so only where he is worse off than each of us.
function M.mend(obs, stops, lead, press, say, first)
  answered(obs, say)
  local him = M.hurt(obs, stops)
  if not him or not M.safe(obs, lead) then return false end
  if first then
    local his = part(him)
    if part(obs) <= his or part(lead) <= his then return false end
    for _, m in ipairs(obs.party or {}) do
      if not m.dead and m.in_view ~= false and (m.health or 0) > 1 and part(m) <= his then return false end
    end
  end
  return M.press(obs, him, press, say)
end

-- Between two fights, the party mended: he is no worse kept than one of us (camp.lua, care).
function M.rest(obs, below, press)
  answered(obs)
  local him = field.beside and M.hurt(obs, nil, below)
  return him and M.press(obs, him, press) or false
end

function M.press(obs, him, press, say)
  for _, name in ipairs(HEALS) do
    if press(obs, name, him.guid) then
      -- A cast that waits for our halt has not gone out yet (camp.press).
      if not obs.moving then memory.ward_press = { tick = obs.tick, guid = him.guid, entry = him.entry, name = him.name or tostring(him.entry), part = part(him) } end
      if say and memory.ward_heal ~= him.guid then
        memory.ward_heal = him.guid
        say(obs, string.format("mending %s, who walks with us: %.0f%% health", him.name or tostring(him.entry), 100 * part(him)))
      end
      return true
    end
  end
  return false
end

return M
