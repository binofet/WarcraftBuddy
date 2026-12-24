-- Keeps a character's action bars the way a player would: what it presses
-- most sits first on the main bar, the rest of its spellbook on the side bars.
--
--   local bars = include("bars")
--   bars.arrange(obs, book, mount)   -- book: name -> { id = ... }, mount: a name or nil
--
-- The policy never reads the bars: they exist so that a game client showing
-- this character (a stream, a video, a person taking it over) looks right.
-- The server keeps them, so they outlive this process; the use counts do not,
-- which is why nothing moves until a spell has really been used this run.
-- Called out of combat; a few buttons change at most each time, so a viewer
-- never sees the whole bar jump.

local M = {}

local EVERY = 60        -- ticks between looks (15 s)
local SEEN = 8          -- uses before a spell may claim or change a place
local MAIN = 12
-- Where the rest goes, in order: what is free on the main bar, then the
-- bottom-left bar, the bottom-right bar, and the main bar's second page.
local SIDE = { { 1, 12 }, { 61, 72 }, { 49, 60 }, { 13, 24 } }

-- The game shows another page in place of the main bar in a stance, a form
-- or stealth. Those pages mirror the main bar, so it looks the same in each.
local PAGES = { [1] = { 73, 85, 97 }, [11] = { 73, 85, 97, 109 }, [4] = { 73 }, [5] = { 73 } }   -- warrior, druid, rogue, priest
-- In the book, but an effect or a thing the game never shows as a button.
local HIDDEN = { ["Opening"] = true, ["Opening - No Text"] = true, ["Chilled"] = true }

local last = -EVERY

local function free_slot()
  for _, range in ipairs(SIDE) do
    for slot = range[1], range[2] do
      if not wb.button(slot) then return slot end
    end
  end
end

function M.arrange(obs, book, mount)
  if not (wb.set_button and wb.button and wb.uses) then return end   -- an older harness
  if obs.in_combat or obs.dead or obs.tick - last < EVERY then return end
  -- A person's own character keeps the bars that person set: its kept file
  -- carries own_bars = true (written by hand, never by a policy).
  if M.own == nil then M.own = (wb.kept and (wb.kept() or {}).own_bars) and true or false end
  if M.own then return end
  last = obs.tick
  local uses = wb.uses()
  local budget = 6      -- buttons changed in one look

  local function put(slot, id)
    wb.set_button(slot, id)
    budget = budget - 1
  end

  -- What the book says we press, by id.
  local wanted, at = {}, {}
  for name, s in pairs(book) do
    if not HIDDEN[name] and not s.passive then wanted[s.id] = true end
  end

  -- Read the bars: note where each spell sits, drop doubles, and swap an
  -- outgrown rank for the one we cast now.
  for slot = 1, 72 do
    local id, kind = wb.button(slot)
    if id and kind == "spell" and budget > 0 then
      if not wanted[id] then
        local f = wb.spell(id)
        if f and (HIDDEN[f.name] or f.passive) then put(slot, 0); id = nil end
        local now = id and f and book[f.name]
        if now and now.id ~= id then id = now.id; put(slot, at[id] and 0 or id) end
      end
      if id and wanted[id] then
        if at[id] and at[id] ~= slot then put(slot, 0) else at[id] = slot end
      end
    end
  end

  local function count(slot)
    local id, kind = wb.button(slot)
    if not id then return -1 end                   -- empty: anything beats it
    if kind ~= "spell" then return nil end         -- an item or a macro stays
    return uses[id] or 0, id
  end

  -- The most used spell that is not on the main bar takes the place of the
  -- least used one there, if it is clearly used more.
  local best, best_uses = nil, SEEN - 1
  for id in pairs(wanted) do
    local n = uses[id] or 0
    if n > best_uses and not (at[id] and at[id] <= MAIN) then best, best_uses = id, n end
  end
  if best and budget > 1 then
    local low_slot, low = nil, nil
    for slot = 1, MAIN do
      local n = count(slot)
      if n and (not low or n < low) then low_slot, low = slot, n end
    end
    if low_slot and best_uses > low * 1.5 then
      local _, old = count(low_slot)
      local from = at[best]
      put(low_slot, best)
      at[best] = low_slot
      if old then
        local to = from or free_slot()
        if to then put(to, old); at[old] = to else at[old] = nil end
      elseif from then
        put(from, 0)
      end
    end
  end

  -- On the main bar, a spell used clearly more than its left neighbour
  -- changes places with it. Repeated looks sort the bar.
  local swaps = 0
  for slot = 1, MAIN - 1 do
    local a, a_id = count(slot)
    local b, b_id = count(slot + 1)
    if swaps < 2 and budget > 1 and a and b and b_id and b >= SEEN and b > a * 1.3 and (a_id or a == -1) then
      put(slot, b_id)
      put(slot + 1, a_id or 0)
      at[b_id] = slot
      if a_id then at[a_id] = slot + 1 end
      swaps = swaps + 1
    end
  end

  -- Whatever the book holds that has no button yet gets the next free one:
  -- spells a trainer teaches (they have a level), the mount, and anything
  -- else once it has been used. That leaves out what the game keeps in the
  -- book but never shows (Duel, Stuck, Grovel).
  for name, s in pairs(book) do
    if budget <= 0 then break end
    if wanted[s.id] and not at[s.id] and ((s.level or 0) > 0 or name == mount or (uses[s.id] or 0) > 0) then
      local slot = free_slot()
      if not slot then break end
      put(slot, s.id)
      at[s.id] = slot
    end
  end

  -- The stance, form and stealth pages follow the main bar, a few buttons a look.
  local pages = PAGES[obs.class]
  local copies = 6
  for _, first in ipairs(pages or {}) do
    for i = 0, MAIN - 1 do
      local id, kind = wb.button(1 + i)
      local there, there_kind = wb.button(first + i)
      if copies > 0 and (id or 0) ~= (there or 0) and (kind == "spell" or not id) and (there_kind == "spell" or not there) then
        wb.set_button(first + i, id or 0)
        copies = copies - 1
      end
    end
  end
end

return M
