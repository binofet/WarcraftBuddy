-- WarcraftBuddy: the human side of the wb companion link.
--
-- Companions are headless `wb` processes. This addon talks to them over the
-- hidden addon channel, so nothing appears in anyone's chat frame:
--
--   client -> companion   SendAddonMessage("WB", "<command>", "PARTY" | "RAID" | "WHISPER")
--   companion -> client   an addon whisper, prefix "WB", tab-separated fields
--
-- Commands understood by wb today: ping.
-- Replies: "pong\t<name>\t<level>\t<class>\t<latency ms>".

local PREFIX = "WB"
local companions = {}   -- name -> { level, class, latency, seen }

local function say(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffWarcraftBuddy|r " .. text)
end

local function channel()
  if GetNumRaidMembers() > 0 then return "RAID" end
  if GetNumPartyMembers() > 0 then return "PARTY" end
  return nil
end

local function send(command, target)
  if target and target ~= "" then
    SendAddonMessage(PREFIX, command, "WHISPER", target)
  else
    local where = channel()
    if not where then
      say("not in a group; use /wb " .. command .. " <name>")
      return
    end
    SendAddonMessage(PREFIX, command, where)
  end
end

local function on_reply(message, sender)
  local kind, name, level, class, latency = strsplit("\t", message)
  if kind ~= "pong" then return end
  local known = companions[sender]
  companions[sender] = {
    level = tonumber(level), class = class, latency = tonumber(latency), seen = GetTime(),
  }
  if not known then
    say(string.format("%s is a companion: level %s %s, %s ms", name or sender, level or "?",
        class or "?", latency or "?"))
  end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:RegisterEvent("PARTY_MEMBERS_CHANGED")
frame:SetScript("OnEvent", function(_, event, prefix, message, _, sender)
  if event == "CHAT_MSG_ADDON" then
    if prefix == PREFIX and sender ~= UnitName("player") then on_reply(message, sender) end
  elseif event == "PARTY_MEMBERS_CHANGED" then
    -- Find out which of the new group members are companions.
    if channel() then send("ping") end
  end
end)

SLASH_WARCRAFTBUDDY1 = "/wb"
SlashCmdList["WARCRAFTBUDDY"] = function(input)
  local command, target = strsplit(" ", input or "", 2)
  if command == "ping" then
    send("ping", target)
  elseif command == "list" or command == "" then
    local any = false
    for name, c in pairs(companions) do
      any = true
      say(string.format("%s  level %s %s  %s ms  seen %ds ago", name, c.level or "?",
          c.class or "?", c.latency or "?", GetTime() - c.seen))
    end
    if not any then say("no companions seen yet; try /wb ping") end
  else
    say("usage: /wb [list] | /wb ping [name]")
  end
end
