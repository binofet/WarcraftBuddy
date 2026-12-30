-- Which bosses of the place are dead: the leader's word for all forty, on each of his order lines.
-- Told by hand to the leader alone, "stop 5" left Broodlord alive for the other thirty-nine, and the rule that
-- wakes no neighbour took Firemaw, 27 yards from him, off their list: lost at 88 % (27 Dec 2026).
local M = {}

function M.told(here, run)
  local down, list = run and run.down or {}, {}
  for _, s in ipairs(here.stops or {}) do
    if (s.boss or 0) > 0 and down[s.boss] then list[#list + 1] = string.format("%d", s.boss) end
  end
  return #list > 0 and table.concat(list, ",") or "none"
end

-- For the bosses of this place his word is the whole truth: one he counts alive again is alive for us.
-- Heard from another map it says nothing: he may not know yet where he is.
function M.heard(here, word, map)
  if map ~= here.map then return end
  local dead = {}
  for id in string.gmatch(word, "%d+") do dead[tonumber(id)] = true end
  memory.run = type(memory.run) == "table" and memory.run or {}
  memory.run.down = memory.run.down or {}
  for _, s in ipairs(here.stops or {}) do
    if (s.boss or 0) > 0 then memory.run.down[s.boss] = dead[s.boss] or nil end
  end
end

-- The boss of a stop, alive, among all the client knows of, not only the nearest twenty-four; the nearest first.
function M.seen(obs, stop)
  if (stop.boss or 0) <= 0 or not rawget(wb, "foes") then return nil end
  local best
  for _, u in ipairs(wb.foes(150) or {}) do      -- 150: he stood 105 yards off that evening
    if u.entry == stop.boss and not u.dead and u.x and (not best or (u.distance or 999) < (best.distance or 999)) then best = u end
  end
  return best
end

-- The other way round: one of us sees the body of a boss whom our leader does not count dead. Told once a
-- second until his order line counts him: Ossirian died 175 yards from our dead leader, who never knew it,
-- and began a new run at the door (30 Dec 2026 03:39:54 to 03:47:49). Not in a fight: some rise again in it.
function M.tell(obs, here, leader)
  if obs.in_combat or obs.map ~= here.map or obs.tick % 4 ~= 0 or not rawget(wb, "foes") then return end
  local run = type(memory.run) == "table" and memory.run or {}
  local found
  for _, u in ipairs(wb.foes(400) or {}) do      -- 400: all the client knows of
    for _, s in ipairs(u.dead and here.stops or {}) do
      if (s.boss or 0) > 0 and s.boss == u.entry and not (run.down and run.down[u.entry]) then found = u.entry end
    end
  end
  if found then wb.tell(leader, string.format("rfell %d %d", found, obs.map)) end
end

function M.word(peer, w)
  if type(memory.body_word) ~= "table" then memory.body_word = {} end
  local id = tonumber(w[2])
  if id then memory.body_word[id] = { by = peer, map = tonumber(w[3]) } end
end

-- To the leader: those told of whom he did not know, each once; they are dead from now on.
function M.news(here)
  local out, words = {}, memory.body_word
  if type(words) ~= "table" or type(memory.run) ~= "table" then return out end
  memory.body_word = nil
  memory.run.down = memory.run.down or {}
  for _, s in ipairs(here.stops or {}) do
    local w = (s.boss or 0) > 0 and words[s.boss]
    if w and w.map == here.map and not memory.run.down[s.boss] then
      memory.run.down[s.boss] = true
      out[#out + 1] = { name = s.name or tostring(s.boss), by = w.by, entry = s.boss }
    end
  end
  return out
end

-- One who walks a round is waited for at his place as long as he walks: true. Not seen walking for two of his
-- rounds (Firemaw's is 200 s, measured on 27 Dec 2026) he lies dead or is stuck: false, and he himself if he
-- is in sight, to be gone to. `ticks`: four a second.
local ROUNDS = 2 * 200 * 4
function M.walks(obs, stop, say)
  local w = memory.passer_wait
  if type(w) ~= "table" or w.boss ~= stop.boss or obs.tick < w.last or obs.tick - w.last > 40 then      -- a new wait: after a fight, or a walk
    w = { boss = stop.boss, since = obs.tick, last = obs.tick }
    memory.passer_wait = w
  end
  w.last = obs.tick
  local u = M.seen(obs, stop)
  if u and (not w.x or (u.x - w.x) ^ 2 + (u.y - w.y) ^ 2 > 25) then w.x, w.y, w.since = u.x, u.y, obs.tick end
  if obs.tick - w.since < ROUNDS then return true end
  if not w.said then
    w.said = true
    say(string.format("%s not seen walking for %d s, two of his rounds: %s", stop.name or "he", (obs.tick - w.since) / 4,
      u and string.format("he stands at %.0f %.0f, %.0f yards from me", u.x, u.y, u.distance or 0) or "nowhere within 150 yards"))
  end
  return false, u
end

return M
