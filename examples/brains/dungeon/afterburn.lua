-- One of ours whom a wound of the fight still kills when the fight is over:
-- healed before anybody drinks. (Ghaz'an's Acid Breath, the Underbog,
-- 2026-12-26 17:14:12 to 17:14:25, from the recording: 947 every three seconds on
-- the tank after Ghaz'an was dead; the healer sat down to drink three seconds
-- into it, at a quarter of its mana, and drank until the tank lay dead.)
-- The strike is what we saw it take: such wounds pile up, and the spell's own
-- data tells one of them (20, not 947). Until one is seen the data's stands.
-- Looked at from the fight's last blow on, before loot and any walk
-- (party.lua), and one who would not live to the end of a slow heal gets what
-- the class does for the nearly dead. (Oursyn, hunter, the Underbog, 2026-12-26
-- 18:23:33 to 18:23:36: The Black Stalker dead, her Static Charge still on,
-- 750 every two seconds; at 916 health the priest walked to the body and sat
-- down to drink. The one death of that run.)
local M = {}

local HEALS = { "Greater Heal", "Heal", "Lesser Heal", "Holy Light", "Healing Wave", "Healing Touch" }   -- as camp.care

-- Seconds between two strikes, from the spell's own data, for a client that gives no `periods` yet: Curse of the
-- Firebrand, 657 to 843 once a minute for five. (Nordan's five, the Lower Spire, 28 Dec 2026, 01:30:42 and 01:37:04:
-- reckoned at one a second, 197,100 to come where at most five strikes were, and healed before anybody drank.)
local EVERY = { [16071] = 60 }

-- A harmful aura that takes health by and by: the longest left of them, and the
-- seconds between two strikes where the client tells them.
local function wound(guid)
  local left, every, says
  for _, a in ipairs(wb.auras(guid) or {}) do
    if a.harmful and type(a.spell) == "number" and type(a.remaining) == "number" and a.remaining > 0 then
      local ok, f = pcall(wb.spell, a.spell)
      for i = 1, 3 do
        local kind = ok and type(f) == "table" and type(f.auras) == "table" and f.auras[i]
        if (kind == 3 or kind == 53 or kind == 89) and (not left or a.remaining > left) then   -- damage by and by, a leech, damage by the hundredth
          left = a.remaining
          every = type(f.periods) == "table" and type(f.periods[i]) == "number" and f.periods[i] > 0 and f.periods[i] or EVERY[a.spell]
          says = kind ~= 89 and type(f.points) == "table" and type(f.points[i]) == "number" and f.points[i] > 0 and f.points[i] or nil
        end
      end
    end
  end
  return left, every, says
end

-- What it will still take from this one, as far as we have seen it strike, and
-- in how many seconds it kills at the soonest.
local function ahead(obs, m)
  if type(memory.afterburn) ~= "table" then memory.afterburn = {} end
  local left, every, says = wound(m.guid)
  if not left then memory.afterburn[m.guid] = nil return 0 end
  local b = memory.afterburn[m.guid]
  if type(b) ~= "table" or type(b.hp) ~= "number" or type(b.time) ~= "number" or obs.time < b.time or obs.time - b.time > 1 then b = { hp = m.health, since = obs.time } memory.afterburn[m.guid] = b end
  -- Another most health than a moment ago: a shape left or a blessing gone, no strike. (Nordan, a druid, the Lower Spire,
  -- 28 Dec 2026, 01:22:04: 5,220 in bear form, 4,400 out of it, read as a wound of 820 "strikes" for five minutes.)
  if b.most ~= m.max_health then b.most, b.hp = m.max_health, m.health end
  if m.health < b.hp then
    if b.struck then b.gap = obs.time - b.struck end
    b.struck, b.takes = obs.time, b.hp - m.health
  end
  b.hp, b.time = m.health, obs.time
  local takes = b.takes or says
  if not takes then return 0 end
  -- One strike seen and the time between two not known: taken as one a second,
  -- the worst; the second strike tells it. And no less than what has gone by without one.
  local quiet = obs.time - (b.struck or type(b.since) == "number" and b.since or obs.time)
  local gap = every or b.gap or math.max(1, quiet)
  local next_one = b.struck and math.max(0, b.struck + gap - obs.time) or 0
  return takes * math.ceil(left / gap), next_one + (math.ceil(m.health / takes) - 1) * gap
end

-- Out of a fight, before the drink. True when it used the tick.
function M.step(obs, camp)
  if obs.dead or obs.ghost then return false end
  local heals
  for _, name in ipairs(HEALS) do if camp.known(name) then heals = true end end
  if not heals then return false end
  local worst, least, most, soon
  local function look(m, far)
    local takes, dies = ahead(obs, m)
    -- Whole: no heal does anything for it yet; the next strike brings it back here. (The same five healed one at full
    -- health from 01:22:04 to about 01:27, and nobody drank or went on.)
    if type(m.max_health) == "number" and m.health >= m.max_health then return end
    if takes >= m.health and (not least or m.health < least) and (far == nil or wb.sight(m.guid) ~= false) then worst, least, most, soon = m, m.health, takes, dies end
  end
  look(obs)
  for _, m in ipairs(obs.party or {}) do
    if m.in_view and not m.dead and type(m.health) == "number" and m.health > 0 then look(m, m.distance) end
  end
  if not worst then memory.afterburn.stood = nil return false end
  local last = obs.presses and obs.presses[1]
  if (obs.casting_spell or 0) > 0 or last and (last.age or 99) < 3 and (last.stage == "sent" or last.stage == "started") then return true end   -- a heal under way
  -- Sitting at our water already: up first, the server takes no spell from one who sits.
  if (camp.aura(obs.guid, "Drink") or camp.aura(obs.guid, "Food")) and memory.afterburn.stood ~= worst.guid then
    memory.afterburn.stood = worst.guid
    wb.stand()
    return true
  end
  local function said()
    if memory.afterburn_said == worst.guid then return end
    memory.afterburn_said = worst.guid
    wb.log(string.format("DG %.1f the fight is over and %s still burns: %d health, some %d still to come; healed before we drink", obs.time,
                         worst == obs and "we" or tostring(worst.name), worst.health, most))
  end
  for _, name in ipairs(HEALS) do
    local id = camp.known(name)
    local ok, f = pcall(wb.spell, id or 0)
    if id and ok and type(f) == "table" and (f.cast_time or 0) >= (soon or math.huge) then
      local class = include("class")
      if rawget(class, "support") and class.support(obs) then said() return true end
    end
    if id and ok and type(f) == "table" and (worst == obs or (worst.distance or 0) <= (f.range_friend or 0)) then
      if camp.press(obs, name, worst.guid) then
        said()
        return true
      end
    end
  end
  return false
end

return M
