-- What a quest in our log collects: by item entry, of any kind. Many such
-- pieces are plain trade goods or odds and ends to the client, not quest
-- things, so keep.lua cannot know them. Asked before a thing is handed back
-- in a trade (share.lua) or thrown away (room.lua) (Thrall, 2026-12-26).
local M = {}

function M.by_quests(obs)
  local set = {}
  for _, q in ipairs(type(obs.quests) == "table" and obs.quests or {}) do
    for _, o in ipairs(type(q.objectives) == "table" and q.objectives or {}) do
      if o.kind == "item" and o.id then set[o.id] = true end
    end
  end
  return set
end

return M
