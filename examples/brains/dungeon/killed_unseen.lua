-- A boss that goes out of our sight and is killed in that moment: no body, no loot,
-- and nobody to see it lie. By the server's blows it is dead all the same: what struck
-- it after we saw it last is no less than the health it had then.
-- (Jandice Barov, Vendan's five, Scholomance, 28 Dec 2026, from Venbel's recording: at
-- 742 of 30,180 she cast her images, 02:33:55.073, and was gone; at 55.391 a Frostbolt
-- for 882, and the server's word that she was killed. No "boss down": sought for four
-- minutes then, for three more at the end of the run, and nine bosses counted of ten.
-- Uther's finding.)
local M = {}

-- The leader's, every tick inside. The stop whose boss died so, or nil.
function M.step(obs, here, down)
  local kept = memory.boss_life
  if type(kept) ~= "table" then kept = {} memory.boss_life = kept end
  local seen = {}
  for _, u in ipairs(obs.units or {}) do
    if u.guid and not u.is_player then
      for _, s in ipairs(here.stops or {}) do
        if s.boss == u.entry then
          seen[u.guid] = true
          kept[u.guid] = not u.dead and (u.health or 0) > 0 and { entry = u.entry, health = u.health, at = obs.time } or nil
        end
      end
    end
  end
  local blows, longest = nil, 0
  for guid, b in pairs(kept) do
    if type(b) ~= "table" or type(b.health) ~= "number" or type(b.at) ~= "number" or obs.time < b.at or down[b.entry] then kept[guid] = nil
    elseif not seen[guid] then longest = math.max(longest, obs.time - b.at) end
  end
  if longest <= 0 or not rawget(wb, "blows") then return nil end
  blows = wb.blows(longest) or {}
  for guid, b in pairs(kept) do
    if not seen[guid] then
      for _, x in ipairs(blows) do
        if x.to == guid and type(x.amount) == "number" and type(x.age) == "number" and x.age < obs.time - b.at then
          b.health = b.health + (x.kind == "heal" and x.amount or -x.amount)
          if b.health <= 0 then
            kept[guid] = nil
            for _, s in ipairs(here.stops) do if s.boss == b.entry then return s, guid end end
          end
        end
      end
      b.at = obs.time   -- counted up to here
    end
  end
  return nil
end

return M
