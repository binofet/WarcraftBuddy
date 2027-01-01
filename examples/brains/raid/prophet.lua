-- One who makes images of himself, and takes our own people from us (the Prophet Skeram, Temple of Ahn'Qiraj).
--
--   prophet.pick(foes, row_of)        the true one while images of him stand beside him, or nil: `row_of(entry)` gives a
--                                     boss's row of raid/data.lua, `images` in it
--   prophet.hold(obs, act)            a mage's part: one of ours who is turned against us is made a sheep. True when it used the tick
--   prophet.turned(obs)               guid -> true: ours who are turned against us
--   prophet.fullest(foes, kinds)      of those who fill with our mana, the fullest
--   prophet.drain(obs, him, act)      a warlock's part at one whose mana must not fill up (data.mana)
--
-- act: known(name), press(obs, name, guid), aura(guid, name), mages = the living ones' guids, say(text)
-- From the guides, and so it was: at three quarters, a half and a quarter of his health he makes two images; who was
-- struck before stays the true one, and a sheep holds whom he took, whom nothing can dispel.
local M = {}

-- He is who stood alone under that name before there were three.
function M.pick(foes, row_of)
  local list = {}
  for _, u in ipairs(foes) do
    local row = not u.dead and row_of(u.entry)
    if row and row.images then list[#list + 1] = u end
  end
  if #list == 0 then return nil end
  if type(memory.prophet) ~= "table" or memory.prophet.entry ~= list[1].entry then memory.prophet = nil end
  if #list == 1 then
    -- One alone who is not he we know: an image that is left, or he of another try. Whole, he is of another try.
    if not memory.prophet or list[1].health >= (list[1].max_health or 0) * 0.99 then
      if not memory.prophet or memory.prophet.guid ~= list[1].guid then
        wb.log(string.format("PROPHET: the true one is %s, health %s of %s", list[1].guid, tostring(list[1].health), tostring(list[1].max_health)))
      end
      memory.prophet = { entry = list[1].entry, guid = list[1].guid }
    end
    return nil
  end
  local him
  for _, u in ipairs(list) do if memory.prophet and u.guid == memory.prophet.guid then him = u end end
  if memory.prophet and memory.prophet.said ~= #list then
    memory.prophet.said = #list
    local t = {}
    for _, u in ipairs(list) do t[#t + 1] = string.format("%s%s %d/%d at %.0f %.0f %.0f", u == him and "HE " or "", u.guid, u.health or 0, u.max_health or 0, u.x or 0, u.y or 0, u.z or 0) end
    wb.log("PROPHET: " .. #list .. " of him: " .. table.concat(t, "; "))
  end
  -- His images do not go away: struck alone he was at 25% after fifty-two seconds, seven of him stood there, and in
  -- seventeen seconds more all forty were dead (31 Dec 2026, 15:20:46). They have a tenth, a fifth and a half of his
  -- health in all, and his own share of it: those of the first time first, and he when none is left.
  if him then
    local one
    for _, u in ipairs(list) do
      if u ~= him then
        if u.guid == memory.target then return u end
        if not one or u.max_health < one.max_health or u.max_health == one.max_health and u.guid < one.guid then one = u end
      end
    end
    return one
  end
  -- He is not known, or out of our sight: the kill order as ever, the least health in all first, so an image.
  return nil
end

function M.turned(obs)
  local set = {}
  for _, u in ipairs(obs.units or {}) do if u.in_party and u.is_player and u.hostile and not u.dead then set[u.guid] = u end end
  return set
end

local REACH = 30      -- Polymorph (Spell.dbc)
local AGAIN = 10      -- ticks: its cast, a second and a half, and one more for the server's word
function M.hold(obs, act)
  if obs.class ~= 8 or not act.known("Polymorph") then return false end
  local turned, list = M.turned(obs), {}
  for guid in pairs(turned) do list[#list + 1] = guid end
  local was = type(memory.sheep) == "table" and memory.sheep or {}
  memory.sheep = nil
  if #list == 0 then return false end
  table.sort(list)
  local mages = {}
  for _, g in ipairs(act.mages) do if not turned[g] then mages[#mages + 1] = g end end
  table.sort(mages)
  local mine
  for i, g in ipairs(mages) do if g == obs.guid then mine = i end end
  local now = {}
  for i, guid in ipairs(list) do
    if type(was[guid]) == "number" and was[guid] <= obs.tick then now[guid] = was[guid] else now[guid] = obs.tick end
  end
  memory.sheep = now
  if not mine then return false end
  for i, guid in ipairs(list) do
    local u = turned[guid]
    -- Each has a mage of its own; one that is no sheep after a cast's time has the next one too.
    local turn = (i - 1 + math.floor((obs.tick - now[guid]) / AGAIN)) % #mages + 1
    if turn == mine and not act.aura(guid, "Polymorph") then
      if (obs.casting_spell or 0) ~= 0 then
        local s = wb.spell(obs.casting_spell)
        if s and s.name == "Polymorph" then return true end
        wb.cancel(obs.casting_spell)
      end
      if (u.distance or 99) > REACH - 1 then
        if not obs.moving then wb.approach(guid, REACH - 5) end
        return true
      end
      if act.press(obs, "Polymorph", guid) then act.say(string.format("SHEEP: %s is turned against us", u.name or guid)) return true end
    end
  end
  return false
end

-- Of several who fill up, the one nearest to bursting: only the first in the list was looked at, the second stood at 96%
-- when that one died, and six were dead five seconds later (31 Dec 2026, 15:06:12).
function M.fullest(foes, kinds)
  local most
  for _, u in ipairs(foes) do
    if kinds[u.entry] and not u.dead and (u.max_power or 0) > 0 and (not most or u.power / u.max_power > most.power / most.max_power) then most = u end
  end
  return most
end

-- Mana taken from us fills him, and full he bursts on all about him. A warlock takes it out again.
function M.drain(obs, him, act)
  if obs.class ~= 9 or (him.max_power or 0) <= 0 or (him.power or 0) <= 0 or not act.known("Drain Mana") then return false end
  if (him.distance or 99) > 29 then return false end      -- its reach (Spell.dbc)
  if wb.channeling and (wb.channeling(obs.guid) or 0) ~= 0 then return true end
  -- Pressed twice and his mana never lower: nothing of ours takes from this one (Moam, 24 Dec), and we strike him instead.
  local d = type(memory.drained) == "table" and memory.drained.guid == him.guid and memory.drained or { guid = him.guid, n = 0 }
  memory.drained = d
  if d.last and him.power < d.last then d.took = true end
  d.last = him.power
  for _, p in ipairs(obs.presses or {}) do
    if p.id ~= d.seen and p.stage == "launched" and p.spell == act.known("Drain Mana") and (p.age or 9) < 0.6 then
      d.seen, d.n = p.id, d.n + 1
      if d.n <= 3 then act.say(string.format("DRAIN %d: his mana %d of %d", d.n, him.power, him.max_power)) end
    end
  end
  if d.n >= 2 and not d.took then return false end
  if obs.moving then return false end
  return act.press(obs, "Drain Mana", him.guid) or false
end

return M
