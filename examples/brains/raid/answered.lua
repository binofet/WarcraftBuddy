-- Whether what we last asked of somebody has been answered.
-- wb.dialog() keeps the last menu the client was shown, and a creature
-- can bear the same guid in the next copy of the instance: a menu of last week looks
-- like an answer to the hello just sent, and a choice from it is nothing to the server.
-- (A five in Shadowfang Keep, 27 Dec 2026: two runs lost to a menu hours old.)
local M = {}
-- `id`: the errand's, second value of wb.quest_hello and wb.gossip_select. Returns
-- "yes", "waiting" while the answer is still out (the client itself ends that, as failed
-- or unknown), or "no" when none came.
function M.to(obs, id)
  if type(id) ~= "number" then return "yes" end
  for _, e in ipairs(obs.errands or {}) do
    if e.id == id then return e.stage == "done" and "yes" or (e.stage == "sent" or e.stage == "not_sent") and "waiting" or "no" end
  end
  return "yes"   -- no longer listed: over
end
return M
