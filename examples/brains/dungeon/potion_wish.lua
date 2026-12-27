-- A healer who wants mana potions, has the money and finds none on offer says so:
-- once an hour in the log, to be counted, and on the board our alchemists read
-- (supply.wish). stock_up.lua did that at the stops of a shopping round only.
-- (Ourmir, 65, 2026-12-27: one potion drunk at 01:26:21, "no mana potion to drink"
-- at 01:50:48, 82 gold in the purse, nothing ordered, and no line that said why.)
local M = {}

local HOUR = 3600      -- supply.lua's own hour between two of its lines
local AGAIN = 300      -- supply.wish writes the time in steps of five minutes: sooner tells nobody anything new

-- After supply.want has had its try. `want`: how many we would carry; `most`: what may be spent now.
function M.step(obs, supply, want, most)
  if obs.power_type ~= 0 or not (supply.wish and supply.ranks and supply.counted and supply.awaited) then return end
  local deep = (obs.level or 0) >= 55 and 4 or 3       -- as deep as stock_up.lua orders
  local ranks = supply.ranks(obs, "mana", deep)
  if #ranks == 0 then return end
  local w = type(memory.potion_wish) == "table" and memory.potion_wish or {}
  local least = ranks[#ranks].level
  -- One on its way is not nine: the rest stays wished for (Malfurion; one Greater Mana ordered of nine wanted, 02:18:17).
  local lack = want - supply.counted(obs, "mana", least) - (supply.coming and supply.coming("mana", least) or 0)
  local waits = supply.awaited(obs, "mana", deep)
  if lack <= 0 or most <= 0 or waits and not supply.coming then
    if w.posted then supply.wish(obs, nil) w.posted, w.n = nil, nil memory.potion_wish = w end
    return
  end
  local function since(at) return type(at) == "number" and obs.time >= at and obs.time - at or math.huge end
  if w.n ~= lack or since(w.posted) >= AGAIN then
    supply.wish(obs, "mana", lack, deep)
    w.n, w.posted = lack, obs.time
  end
  if not waits and since(w.said) >= HOUR then
    w.said = obs.time
    wb.log(string.format("supply: %d mana potions wanted, %dc to spend, and none that fits us on offer", lack, most))
  end
  memory.potion_wish = w
end

return M
