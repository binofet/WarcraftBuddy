-- A fighting place beside something planted is no place to go back to.
--
-- The tank steps off what is planted near him, and then the walk back to the
-- anchor takes him onto it again. (The Underbog, the Alliance 65s, 2026-12-26
-- 14:48:18 to 14:48:33, by our recording: the anchor had come to lie three and
-- six yards from two of Hungarfen's mushrooms. The tank went back there, and
-- each cloud he stood in stayed on him for its twenty seconds: three on him,
-- 1,184 to 1,344 every two seconds, 5,176 in all, and he died.)
-- So: where he has stepped off one that reaches our anchor and stands clear of
-- them all, his own place is the anchor.
local M = {}

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- What we stepped off, remembered while it is there to be seen.
function M.saw(found, reach)
  local ground = type(memory.planted_ground) == "table" and memory.planted_ground or {}
  memory.planted_ground = ground
  for _, u in ipairs(found) do
    if u.guid and type(u.x) == "number" and type(u.y) == "number" then ground[u.guid] = { x = u.x, y = u.y, reach = (reach(u)) } end
  end
end

-- The new fighting place, or nil.
function M.place(obs, say)
  local ground, anchor = memory.planted_ground, memory.anchor
  if type(ground) ~= "table" or next(ground) == nil then return nil end
  local there = {}
  for _, list in ipairs({ obs.units or {}, obs.objects or {} }) do
    for _, u in ipairs(list) do if u.guid and not u.dead then there[u.guid] = u end end
  end
  local on, clear
  clear = true
  for guid, p in pairs(ground) do
    if not there[guid] or type(p) ~= "table" or type(p.x) ~= "number" or type(p.y) ~= "number" or type(p.reach) ~= "number" then
      ground[guid] = nil
    else
      if type(anchor) == "table" and gap(anchor, p) < p.reach then on = there[guid] end
      if gap(obs, p) < p.reach then clear = false end
    end
  end
  if not on or not clear then return nil end
  say(obs, string.format("our fighting place lies in the reach of %s: we fight here, %.0f yards from it", on.name or tostring(on.entry or "?"), gap(obs, anchor)))
  return { x = obs.x, y = obs.y, z = obs.z }
end

return M
