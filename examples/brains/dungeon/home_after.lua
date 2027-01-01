-- Every stop of the run is done, those not down gone back for once, the last body
-- opened: home by the hearthstone, all five, as a player would. All by the stone or
-- all on foot: with one stone not ready, one of us dead or not with us, on foot as before.
-- (The Lower Spire, 28 Dec 2026, from the leaders' logs: after Overlord Wyrmthalak
-- Nordan's five took 26 minutes and 30 fights to the door, Maldan's had 26 fights in 31
-- minutes and Tibdan's 24 in 20 and were inside still. Uther's question, Thrall's yes.)
-- A home over the sea, or farther from the door than a party walks to it by itself, would
-- have us ask to be placed for the next run: not from there. The raid's fives go home by
-- the stone after each run anyway.
-- Asked and answered as in by_home.lua ("homes", "home …"), used at the word "hs".
local homes, by_home = include("homes"), include("by_home")
local M = {}

local HEARTH = 8690
local WAIT, SAY = 40, 12   -- ticks for the answers, and between two askings: homes.lua's
local HS = 8               -- ticks between two "hs", as for the shopping by the stone
local TRIES = 360          -- ticks a member tries its stone at that word (party.lua, stone_home)

local function frame(obs, name)
  for _, m in ipairs(obs.party or {}) do if string.lower(m.name or "") == name then return m end end
end

local function casts(obs, m)
  local u = m and m.unit and obs.units[m.unit]
  return type(u) == "table" and u.guid == m.guid and u.casting_spell == HEARTH
end

-- Why not by the stone; the second value: that may pass in a moment.
local function against(obs, u, mine)
  if not u.raid and not u.back(mine) then return "our home is not where we walk back from" end
  local waits
  for _, n in ipairs(u.party) do
    if n ~= u.me then
      local h, m, said = homes.of(n, u.now), frame(obs, n), type(memory.heard) == "table" and memory.heard[n]
      if h and not homes.one(h, mine) then return "the hearthstones lead apart: " .. n end
      if h and type(h.cd) == "number" and h.cd < 0 then return n .. " has no hearthstone" end
      if h and type(h.cd) == "number" and h.cd > 1.5 then return string.format("%s's hearthstone is ready in %.0f minutes", n, h.cd / 60) end
      if not h or type(h.cd) ~= "number" then waits = waits or "no word of " .. n .. "'s stone" end
      if type(said) ~= "table" or said.map ~= obs.map or not m or not m.in_view then waits = waits or n .. " is not with us"
      elseif m.dead or said.dead then waits = waits or n .. " is dead"
      elseif said.busy then waits = waits or n .. " is busy" end
    end
  end
  if mine.cd < 0 then return "no hearthstone of our own" end
  if mine.cd > 1.5 then return string.format("our own hearthstone is ready in %.0f minutes", mine.cd / 60) end
  return waits, waits ~= nil
end

-- The four at the word; the leader when each of them is gone or at it, and not on if one
-- of them stops: nobody stays behind alone.
local function going(obs, u, s)
  local left
  for _, n in ipairs(u.party) do
    if n ~= u.me then
      local m, said = frame(obs, n), type(memory.heard) == "table" and memory.heard[n]
      local at_it = casts(obs, m)
      if at_it then s.seen[n] = true end
      local gone = type(said) == "table" and said.map ~= obs.map or s.seen[n] and not (m and m.in_view)
      if not at_it and not gone then left = left or n end
    end
  end
  local mine = type(memory.home_by) == "table" and not memory.home_by.failed and memory.home_by or nil
  if not left then
    s.idle = 0
    if not mine and s.begun then   -- three tries, or its time over
      s.way = "foot"
      u.say(obs, "our own stone did not take us: to the exit on foot")
      return false
    end
    if not mine then s.begun = true u.begin(obs) end
    return u.stone(obs) or type(memory.home_by) == "table" and not memory.home_by.failed
  end
  s.idle = (tonumber(s.idle) or 0) + 1
  if mine and s.idle < HS then return u.stone(obs) or true end   -- the moment between a cast's end and the way home
  if mine then
    if obs.casting_spell == HEARTH and rawget(wb, "cancel") then wb.cancel(HEARTH) end
    u.over()
    s.begun = nil
    u.say(obs, left .. " is still here: our own stone waits")
  end
  if obs.tick - s.at > TRIES then
    s.way = "foot"
    u.say(obs, left .. " did not get away by the hearthstone: on foot, with whoever is here")
    return false
  end
  if obs.tick % HS == 0 then u.tell_all(u.word or "hs") end
  if obs.moving then wb.stop() end
  return true
end
M.going = going   -- stand_off.lua, out of a fight nobody can end

-- A second visit to this copy comes after it, by another door outside: that one is walked to.
function M.second(rows, key)
  for _, row in pairs(rows) do if type(row) == "table" and row.keep_copy and row.after == key then return true end end
  return false
end

-- The leader's, when the run is done and nobody fights. True when the tick is ours.
-- `u.back(home)`: do we walk to this door from there by ourselves?
function M.step(obs, u)
  local s = memory.home_after
  if type(s) ~= "table" or s.run ~= u.run or type(s.since) ~= "number" or type(s.seen) ~= "table" or obs.tick < s.since then
    s = { run = u.run, since = obs.tick, seen = {} }
    memory.home_after = s
  end
  if s.way == "foot" or obs.dead or obs.ghost then return false end
  if obs.in_combat then
    if not s.way then s.since = obs.tick end
    return false
  end
  if s.way == "stone" and type(s.at) == "number" then return going(obs, u, s) end
  local mine = by_home.mine(u.holdings(obs))
  if not mine then return false end
  local no, passes = against(obs, u, mine)
  if no and passes and obs.tick - s.since < WAIT then
    if type(s.asked) ~= "number" or obs.tick - s.asked >= SAY then s.asked = obs.tick u.tell_all("homes") end
    if obs.moving then wb.stop() end
    return true
  end
  if no then
    s.way = "foot"
    u.say(obs, "the run is done, not home by the hearthstone: " .. no .. "; to the exit on foot, all of us")
    return false
  end
  s.way, s.at = "stone", obs.tick
  u.say(obs, "the run is done: home by the hearthstone, all of us")
  return going(obs, u, s)
end

return M
