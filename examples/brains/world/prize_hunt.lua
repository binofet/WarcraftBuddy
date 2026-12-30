-- The cloth or the hides a prize still wants, fetched by its maker (Malfurion, 29 Dec): the best tailor had eight orders of
-- two or three linen in four hours, and some hundred were wanting. The hunt is artisan_hunt.lua's, as the companions' tailor
-- has it: only creatures so far below us that they give no experience. All other errands, lessons and the sewing come first.
--
--   prize_hunt.step(obs, go, open)   -- true while it hunts; open(obs, place): may one go there. errands.lua, in free time
--
-- memory.prize_hunt: artisan_hunt.lua's store; want: { item, ... }, looked: the tick it was asked.
local M = {}
local prize, workshop, hunt = include("prize"), include("workshop"), include("artisan_hunt")
local LOOK = 40

function M.step(obs, go, open)
  local p = prize.order()
  if not p then memory.prize_hunt = nil return false end
  local life = type(memory.life) == "table" and memory.life or {}
  if obs.in_combat or life.ride or life.landed or life.leave or life.leaving or life.retreat or wb.riding and wb.riding() or
     (wb.map_kind and wb.map_kind(obs.map) or "world") ~= "world" then return false end
  local s = type(memory.prize_hunt) == "table" and memory.prize_hunt or {}
  memory.prize_hunt = s
  s.stat = type(s.stat) == "table" and s.stat or {}
  if type(s.want) ~= "table" or type(s.looked) ~= "number" or obs.tick < s.looked or obs.tick - s.looked >= LOOK then
    s.want, s.looked = {}, obs.tick
    if not workshop.prized(obs) then
      for _, m in ipairs(workshop.missing(obs)) do if m.item and m.count > 0 then s.want[#s.want + 1] = m.item end end
    end
  end
  if #s.want == 0 then return false end
  local on = hunt.step(obs, s, go, { want = s.want, open = open })
  if on and not s.on then wb.log("prize: out for what it still wants") end
  s.on = on or nil
  return on == true
end
return M
