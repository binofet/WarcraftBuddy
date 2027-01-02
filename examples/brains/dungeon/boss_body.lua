-- What becomes of a boss's body, in each one's own log: it is ours to open or
-- not, opened, or left closed and why; and whether one of ours is still on the
-- way to open one, which the leader waits for before the party leaves.
-- (Nozdormu, 2026-12-26: in the film of dg4h's Blackfathom no loot window by
-- any of the five for Gelihast, Kelris and Lady Sarevess, and no line said why.)
local camp = include("camp")
local M = {}

function M.look(obs, here)
  local kept = type(memory.boss_body) == "table" and memory.boss_body or {}
  memory.boss_body = kept
  local seen = {}
  for _, u in ipairs(obs.units or {}) do
    -- Alive: another copy's boss under the same guid, and what we know of the last
    -- one's body is not his. (Our later runs of one dungeon wrote no line of a
    -- boss's body at all: Guxdan's second Ragefire run would have been silent.)
    if u.guid and not u.dead and kept[u.guid] ~= nil then
      kept[u.guid] = nil
      for _, list in ipairs({ "loot_opened", "loot_no", "loot_far" }) do
        if type(memory[list]) == "table" then memory[list][u.guid] = nil end
      end
    end
    if u.dead and not u.is_player and u.guid then
      for _, stop in ipairs(here.stops or {}) do
        if stop.boss == u.entry then
          seen[u.guid] = true
          local b = kept[u.guid]
          if type(b) ~= "table" then b = { name = stop.name or tostring(u.entry), ours = false } kept[u.guid] = b end
          if u.lootable and not b.ours then
            b.ours = true
            wb.log(string.format("LOOT %s: the body is ours to open, %.0f yards off, %d places free", b.name, u.distance or 0, obs.free_slots or 0))
          end
          if u.lootable then
            local tried = memory.looted and memory.looted[u.guid]
            b.opened = type(memory.loot_opened) == "table" and memory.loot_opened[u.guid] and true or false
            local no = type(memory.loot_no) == "table" and memory.loot_no[u.guid]
            local try = memory.loot_try   -- still asking when we left: refused so far
            if not tried and type(try) == "table" and try.guid == u.guid and try.no then tried, no = true, try.no end
            b.why = tried and "no way to it, tried once" .. (type(no) == "string" and " (" .. no .. ")" or "") or camp.closed(obs, u) or "on the way to it"
            if camp.keep_all and obs.free_slots == 0 and not include("room").grey(obs, camp.holdings(obs), camp.drink) then b.why = "no free place in the bags, and nothing grey to throw away" end
          end
          if b.ours and not u.lootable and not b.over then
            b.over = true
            wb.log(string.format("LOOT %s: opened, nothing left for us", b.name))
          end
        end
      end
    end
  end
  -- Out of sight and back again, he is the same body: a word only when it changes.
  for guid, b in pairs(kept) do
    if type(b) ~= "table" then kept[guid] = nil
    elseif not seen[guid] and not b.over then
      -- Opened, and still marked when we left: what is rolled for stays on it
      -- until the roll is over, and goes to the winner by itself. (VanCleef,
      -- dg3h, 2026-12-26 12:34:59: opened by four, the one item on it rolled
      -- for and won 11 seconds later, and all five said "left closed".)
      local why = b.ours and (b.opened and "opened once, and not again before we left" or "left closed: " .. tostring(b.why)) or "never ours to open"
      if b.said ~= why then
        b.said = why
        wb.log(string.format("LOOT %s: %s", tostring(b.name), why))
      end
    end
  end
end

-- We are opening a boss's body, or on our way to it. It ends by itself: opened,
-- or given up by camp.loot, or not to be opened at all (camp.closed). Full bags
-- are no end while something in them may go for it (room.lua, body: it took the
-- mage of dgh seven seconds, and the party was on its way out by then).
local function grey(obs)   -- a raid's five gives a grey piece only (room.lua)
  return include("room").grey(obs, camp.holdings(obs), camp.drink) ~= nil
end
local function makes_room(obs)
  if obs.free_slots ~= 0 or obs.in_combat or not rawget(wb, "destroy") then return false end
  if camp.keep_all then return grey(obs) end
  return include("room").old(obs, camp.holdings(obs), camp.drink, camp.run_drinks or 40, math.huge) ~= nil
end
local function at_one(obs)
  local l = obs.loot
  for _, u in ipairs(obs.units or {}) do
    if u.dead and camp.boss(u) and
       (u.lootable and (not camp.closed(obs, u) or makes_room(obs)) or l and (l.stage == "opening" or l.stage == "taking") and memory.looted and memory.looted[u.guid]) then return true end
  end
  return false
end

-- Only the one whose turn it is sees that a body can be opened, so that one
-- tells the leader, at once and each second while it lasts. (Bazzalan, Ragefire Chasm,
-- 2026-12-26 21:42:40: the priest 19 yards from the body and walking to it, the
-- leader's "no stops left" a second later, and all five home by the stone.)
local SECOND = 4   -- ticks
local told, sent = {}, nil
function M.tell(obs, leader)
  if sent and obs.tick >= sent and obs.tick - sent < SECOND or not at_one(obs) then return end
  sent = obs.tick
  wb.tell(leader, "atbody")
end

function M.heard(peer, word, now)
  if word ~= "atbody" then return false end
  told[peer] = now or 0
  return true
end

-- True while one of us is at it: ourselves, or by a word no older than two of them.
function M.open(obs, now)
  if at_one(obs) then return true end
  for _, at in pairs(told) do if (now or 0) >= at and (now or 0) - at <= 2 then return true end end
  return false
end

return M
