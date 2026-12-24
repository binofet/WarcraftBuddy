-- ONCE ONLY: gold kept in these four's own mailboxes, which a fault in
-- supply.lua took out on 24 Dec (#444), goes back as it was. Nobody can write
-- to itself, so each sends its exact sum to a partner, and the partner posts
-- the same sum back; there it lies unopened. When all four say "in our mailbox
-- again", this file goes, with its callers in artisan.lua and artisan_work.lua.
--
--   local mailed = include("mailed")
--   mailed.copper()            -- what in our purse is not ours to spend just now
--   mailed.step(obs, a, post)  -- true while on the way to a mailbox, or at it, for this;
--                              -- post() -> a mailbox's guid beside us, true while going, nil when there is none
--
-- Never twice: each move is written down (wb.keep) before the letter goes, with
-- the purse as it was; after a lost answer or a restart the purse says whether it went.
local M = {}

M.LIST = {
  arlen = { copper = 1212778, with = "mira" },
  mira = { copper = 1168471, with = "arlen" },
  rook = { copper = 1165722, with = "nixwick" },
  nixwick = { copper = 375494, with = "rook" },
}
local OUT, HOME = "Held for you", "Sold bag clutter"     -- the way there, and back under its old name
local POSTAGE = 30
local LOOK = 600             -- seconds between two looks into the box
local WAIT = 12              -- seconds for the server's answer
local WRITTEN = 12           -- seconds from wb.keep until it is surely on the disk (it is written every ten)
local OLD_WORLD = { [0] = true, [1] = true }

local function capital(name) return string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2) end
local function ours() return type(wb.name) == "string" and M.LIST[string.lower(wb.name)] or nil end

-- g.mine: nil (still in our purse), "out" (posted to the partner), "home" (seen in our box).
-- g.theirs: nil (not here yet), "here" (in our purse), "back" (posted to its owner).
-- g.move: the letter under way: { what =, copper =, purse = }.
local function state()
  local g = memory.mailed
  if not g then
    local k = wb.kept and wb.kept()
    g = type(k) == "table" and type(k.mailed) == "table" and k.mailed or {}
    memory.mailed = g
  end
  return g
end
local function keep(g)
  local k = wb.kept and wb.kept()
  if type(k) ~= "table" then k = {} end
  k.mailed = { mine = g.mine, theirs = g.theirs, move = g.move }
  return wb.keep and wb.keep(k)
end

function M.copper()
  local m = ours()
  if not m then return 0 end
  local g = state()
  local partner = M.LIST[m.with]
  local taking = g.move and g.move.what == "take"
  return (g.mine and 0 or m.copper) + (partner and (g.theirs == "here" or taking) and partner.copper or 0)
end

local function went(g, what)
  local m = ours()
  local partner = M.LIST[m.with]
  if what == "out" then
    g.mine = "out"
    wb.log(string.format("gold back: our %dc posted to %s", m.copper, m.with))
  elseif what == "take" then
    g.theirs = "here"
    wb.log(string.format("gold back: %s's %dc taken, to be posted back", m.with, partner.copper))
  else
    g.theirs = "back"
    wb.log(string.format("gold back: %s's %dc posted back", m.with, partner.copper))
  end
end

-- The move under way: "wait" for its answer, "rest" after one that came to
-- nothing, nil when there is none. The server's yes, or else the purse, says
-- whether it went: it moved by about the sum, or it did not. Asked once more
-- before a new try, in case the server was only slow.
local function settle(obs, g)
  local v = g.move
  if not v then return nil end
  if (obs.money or 0) == 0 then return "wait" end          -- just logged in: the purse is not known yet
  local plan = g.plan
  if plan then                                             -- written down, not asked for yet
    if obs.time >= plan.at and obs.time - plan.at < WRITTEN then return "wait" end
    g.plan, g.at = nil, obs.time
    local ok, id
    if v.what == "take" then ok, id = wb.mail_take(plan.box, plan.mail)
    else ok, id = wb.mail_send(plan.box, plan.to, plan.subject, "", v.copper) end
    g.id = ok and id or nil
    if not ok then g.at = obs.time - WAIT end
    return "wait"
  end
  if not g.at then g.at = obs.time end                     -- after a restart
  local stage
  for _, e in ipairs(obs.errands or {}) do if g.id and e.id == g.id then stage = e.stage end end
  local moved = v.what == "take" and obs.money - v.purse or v.purse - obs.money
  if stage == "done" or moved > v.copper / 2 then
    went(g, v.what)
    g.move, g.id, g.at, g.listed, g.again = nil, nil, nil, nil, nil
    keep(g)
    return "wait"
  end
  if (not stage or stage == "sent") and obs.time >= g.at and obs.time - g.at < WAIT then return "wait" end
  if not g.again then
    g.again = obs.time + LOOK
    wb.log(string.format("gold back: %s of %dc came to nothing (%s), again in ten minutes", v.what, v.copper, tostring(stage or "no answer")))
  end
  if obs.time < g.again and g.again - obs.time <= LOOK then return "rest" end
  g.move, g.id, g.at, g.listed, g.again = nil, nil, nil, nil, nil
  keep(g)
  return nil
end

-- Written down first; settle() asks for it once that is on the disk.
local function move(obs, g, what, copper, plan)
  g.move = { what = what, copper = copper, purse = obs.money or 0 }
  if not keep(g) then
    g.move, g.rest = nil, obs.time + LOOK
    wb.log("gold back: cannot write it down, so nothing is sent")
    return
  end
  plan.at = obs.time
  g.plan = plan
end

function M.step(obs, a, post)
  local m = ours()
  if not (m and wb.mail_send and wb.mail_list and wb.mail and wb.mail_take) then return false end
  if obs.dead or obs.ghost or obs.in_combat or not OLD_WORLD[obs.map] then return false end
  local g = state()
  local under_way = settle(obs, g)
  if under_way then return under_way == "wait" end
  if g.mine == "home" and g.theirs == "back" then return false end
  if g.rest and obs.time < g.rest and g.rest - obs.time <= LOOK then return false end
  local partner = M.LIST[m.with]
  local purse = obs.money or 0
  local send = not g.mine and "out" or g.theirs == "here" and "back" or nil
  if not send then
    -- Only the box can tell now: looked into when the server says that mail waits.
    if not (g.look or wb.mail_waiting and wb.mail_waiting()) then
      if wb.mail_check and not (g.checked and obs.time >= g.checked and obs.time - g.checked < 120) then g.checked = obs.time wb.mail_check() end
      return false
    end
    g.look = true
  end
  a.doing = "gold back"
  local box = post()
  if box == true then return true end
  if not box then g.rest = obs.time + 60 return false end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  if send then
    local copper = send == "out" and m.copper or partner.copper
    if purse < copper + POSTAGE then
      wb.log(string.format("gold back: purse %dc is short of %dc, nothing sent", purse, copper))
      g.rest = obs.time + LOOK
      return false
    end
    move(obs, g, send, copper, { box = box, to = capital(m.with), subject = send == "out" and OUT or HOME })
    return true
  end
  if not g.listed then
    if g.asked then
      local stage
      for _, e in ipairs(obs.errands or {}) do if e.id == g.asked.id then stage = e.stage end end
      if stage == "done" then g.listed, g.asked = true, nil
      elseif (not stage or stage == "sent") and obs.time >= g.asked.at and obs.time - g.asked.at < WAIT then return true
      else g.asked, g.look, g.rest = nil, nil, obs.time + 60 return false end
    else
      local ok, id = wb.mail_list(box)
      if not ok then g.look, g.rest = nil, obs.time + 60 return false end
      g.asked = { id = id, at = obs.time }
      return true
    end
  end
  for _, mail in ipairs(wb.mail() or {}) do
    if mail.type == 0 and (mail.cod or 0) == 0 and #(mail.items or {}) == 0 then
      -- Ours, home again: seen, said, and not touched.
      if g.mine == "out" and mail.subject == HOME and mail.money == m.copper then
        g.mine = "home"
        keep(g)
        wb.log(string.format("gold back: our %dc is in our mailbox again, unopened", m.copper))
      elseif not g.theirs and partner and mail.subject == OUT and mail.money == partner.copper then
        move(obs, g, "take", partner.copper, { box = box, mail = mail.id })
        return true
      end
    end
  end
  g.listed, g.look, g.rest = nil, nil, obs.time + LOOK
  return false
end

return M
