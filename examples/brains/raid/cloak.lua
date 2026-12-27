-- A cloak worn in one instance and nowhere else, and what it does against the burn it is meant for.
--
--   cloak.dress(obs, entry)   out of a fight: puts on the cloak `entry` (nil: none asked for here), and
--                             our own again where none is. True when it changed one
--   cloak.watch(obs, boss, his)   every tick: what each breath of his did to us, in the log
--
-- In Blackwing Lair the Onyxia Scale Cloak (15138) keeps Shadow Flame's burn off its wearer (Spell.dbc
-- 22683: "Protects the wearer from being fully engulfed by Shadow Flame"). Everywhere else it is worse
-- than what the tanks have. Who carries one wears it: no name and no role is asked.
local camp = include("camp")
local breath = include("raid/breath")
local M = {}
local CLOAK, BACK = 16, 14      -- the kind of thing, and the place it is worn in
local ENDS = 40                 -- ticks: the burn lasts ten seconds (Spell.dbc 22682)
M.ENTRY = 15138

-- Our own is the one we took off; not known any more (another policy ran between), the best we hold.
local function own(list)
  local most
  for _, item in ipairs(list) do
    if item.inventory_type == CLOAK and not item.worn and item.entry ~= M.ENTRY then
      if item.guid == memory.cloak_own then return item end
      local a, b = wb.item(item.entry) or {}, most and wb.item(most.entry) or {}
      if not most or (item.quality or 0) > (most.quality or 0) or
         (item.quality or 0) == (most.quality or 0) and (a.item_level or 0) > (b.item_level or 0) then most = item end
    end
  end
  return most
end

function M.dress(obs, entry)
  if obs.in_combat or obs.dead or obs.ghost or obs.tick % 8 ~= 5 then return false end
  local on, there
  local list = camp.holdings(obs)
  for _, item in ipairs(list) do
    if item.worn and item.slot == BACK then on = item elseif entry and item.entry == entry then there = item end
  end
  memory.cloak_kept = entry and (there or on and on.entry == entry) and true or nil      -- combat.gear_up leaves it on
  local to
  if there and not (on and on.entry == entry) then
    if on then memory.cloak_own = on.guid end
    to = there
  elseif not entry and on and on.entry == M.ENTRY then to = own(list) end
  if not to then memory.cloak_asked = nil return false end
  if memory.cloak_asked ~= to.guid then      -- said once; asked again until it is on
    memory.cloak_asked = to.guid
    wb.log(string.format("CLOAK %s goes on, %s comes off", to.name or to.entry, on and (on.name or on.entry) or "nothing"))
  end
  wb.equip(to.guid, BACK)
  return true
end

-- His breath seen drawn, then for as long as its burn could last: whether it took hold of us.
function M.watch(obs, boss, his)
  local f = memory.flame
  if boss and his and his.breath and boss.casting_spell == his.breath then
    if not f or not f.drawn then
      f = { drawn = true, breath = his.breath, burn = his.flame, health = obs.health, low = obs.health, held = boss.target == obs.guid }
      memory.flame = f
    end
    f.at = obs.tick
    if boss.x and obs.x then f.off, f.far = breath.off(obs, boss, obs.x, obs.y), math.sqrt((boss.x - obs.x) ^ 2 + (boss.y - obs.y) ^ 2) end
  elseif f then f.drawn = nil end
  if not f then return end
  f.low = math.min(f.low, obs.health)
  for _, a in ipairs(not (f.burnt and f.aura) and wb.auras(obs.guid) or {}) do
    if a.spell == f.burn then f.burnt = true elseif a.spell == 22683 then f.aura = true end
  end
  if not obs.dead and obs.tick >= f.at and obs.tick - f.at < ENDS then return end
  memory.flame = nil
  if f.aura or f.burnt or f.off or obs.dead then      -- the missed as well: how wide it is shows only beside them
    wb.log(string.format("BREATH %d: cloak=%s burn=%s dead=%s held=%s health %d, lowest %d of %d%s", f.breath, f.aura and "on" or "none",
                         f.burnt and "yes" or "no", obs.dead and "yes" or "no", f.held and "yes" or "no", f.health, f.low, obs.max_health,
                         f.off and string.format("; %.0f degrees off him, %.0f yards", f.off, f.far) or ""))
  end
end

return M
