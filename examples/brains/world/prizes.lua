-- The prizes of the arena, for world/party.lua. What they are is in world/prize_list.lua alone.
--
--   prizes.mine(obs, has)    -- { steel = { items }, fire = ..., all = ... }: what we would win, by our class, side and skills; without
--                            -- what has(item) says we hold already
--   prizes.wear(items)       -- those of them that are put on
--   prizes.horse(race)       -- { item =, spell = }: what the last winner rides
--   prizes.said(stage)       -- what the hosts say a round is for; "feast": all of it
--   prizes.names(items)      -- "the Titanium Razorplate and the Titansteel Destroyer", or nil
local M = {}
local list = include("world/prize_list")

local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local ROUNDS = { "steel", "fire", "all" }
M.CROWN = list.crown

local function side(race) return ALLIANCE[race] and 1 or 2 end
function M.horse(race) return list.horse[side(race)] end

function M.mine(obs, has)
  local skill, mine = {}, {}
  for _, s in ipairs(wb.skills and wb.skills() or {}) do skill[s.id] = true end
  for _, round in ipairs(ROUNDS) do
    local items = {}
    local function put(item) if item and not has(item) then items[#items + 1] = item end end
    for _, p in ipairs(list[round][obs.class] or {}) do
      if type(p) == "number" then put(p)
      elseif not p.skill then put(p[side(obs.race)])
      elseif skill[p.skill] then put(p[1]) end
    end
    if round == "all" and list.all[obs.class] then put(list.crown) put(M.horse(obs.race).item) end
    if #items > 0 then mine[round] = items end
  end
  return mine
end

function M.wear(items)
  local worn = {}
  for _, i in ipairs(items or {}) do if i ~= list.horse[1].item and i ~= list.horse[2].item then worn[#worn + 1] = i end end
  return worn
end

function M.said(stage)
  if stage == "feast" then return list.opening end
  return type(list[stage]) == "table" and list[stage].said or nil
end

function M.names(items)
  local said = {}
  for _, i in ipairs(items or {}) do said[#said + 1] = list.names[i] end
  return #said > 0 and table.concat(said, " and ") or nil
end

return M
