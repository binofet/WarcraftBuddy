-- Our warlock keeps a soulstone on the healer (class.lay_stone, Jaina's):
-- who gets up can raise the other four. At a rest inside the dungeon, before
-- the drinking, since making one takes two thirds of the base mana. Only with
-- a client that can use a stone (wb.self_raise), or it is a shard for nothing.
-- What cannot be is said once and holds nothing up: no shard, no room, too far.
local class = include("class")
local M = {}

function M.step(obs, here, party, say)
  if obs.class ~= 9 or not here or obs.map ~= here.map or obs.in_combat or obs.dead or obs.ghost then return false end
  if type(party) ~= "table" or party.raid or not class.lay_stone or not rawget(wb, "self_raise") then return false end
  if obs.moving or (obs.move_remaining or 0) > 0.5 then return false end
  local at_it = memory.stone_at_it == true
  if not at_it and obs.tick % 4 ~= 0 then return false end
  local healer
  for _, m in ipairs(obs.party or {}) do
    local h = type(memory.heard) == "table" and memory.heard[string.lower(m.name or "")]   -- each says its role itself
    if type(h) == "table" and h.role == "healer" and not m.dead and m.in_view ~= false then healer = m end
  end
  if not healer then memory.stone_at_it = nil return false end
  local busy, why = class.lay_stone(obs, healer.guid)
  memory.stone_at_it = busy or nil
  if busy then return true end
  if why ~= "busy" and why ~= "held" and why ~= "fight" and memory.stone_word ~= why then
    memory.stone_word = why
    if why ~= "done" and why ~= "cooldown" then say(obs, string.format("no soulstone on %s: %s", healer.name, tostring(why))) end
  end
  return false
end

return M
