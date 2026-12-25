-- world/raider.lua with the protected list (keep.lua): while life ticks, a free raider may sell, post, trade
-- and auction what it made or picked, and nothing the list keeps: worn things, the second gear set from
-- raid/data, raid consumables, epics. With no gear set to read, nothing leaves a bag, as before.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local out, log = {}, {}
local FACTS = { [118] = { class = 0, subclass = 1, quality = 1, required_level = 1 },      -- Minor Healing Potion, brewed for residents
                [13446] = { class = 0, subclass = 1, quality = 1, required_level = 45 },   -- Major Healing Potion
                [16309] = { class = 4, subclass = 1, quality = 3, inventory_type = 1 },    -- a piece of the fire set
                [2447] = { class = 7, subclass = 9, quality = 1 },                         -- Peacebloom
                [16922] = { class = 4, subclass = 1, quality = 4, inventory_type = 5 },    -- an epic
                [4000] = { class = 4, subclass = 2, quality = 1, inventory_type = 5 } }    -- a plain piece, worn
local function harness()
  out, log = {}, {}
  wb = {
    log = function(t) log[#log + 1] = t end,
    sell = function(g) out[#out + 1] = "sell " .. g return true end,
    auction_sell = function(npc, g) out[#out + 1] = "auction " .. g return true end,
    trade_put = function(g) out[#out + 1] = "trade " .. tostring(g) return true end,
    destroy = function(g) out[#out + 1] = "destroy " .. g return true end,
    mail_send = function(box, to, s, b, money, items) out[#out + 1] = "mail " .. table.concat(items or {}, "+") return true end,
    use_item = function() return true end, equip = function() return true end, trade_gold = function() return true end,
    mail_return = function() return true end, mail_delete = function() return true end,
    item = function(entry) return FACTS[entry] end,
  }
end
local function files_with(data)
  local files = {}
  files["keep"] = function() return assert(loadfile(BRAINS .. "/keep.lua"))() end
  files["raid/data"] = function() return data end
  files["brains/raid/raid"] = function()
    memory.free = true
    function decide() return "raid" end
    function on_input() end
  end
  files["resident"] = function()
    local keep = include("keep")
    return { decide = function(obs)
      memory.set_known = keep.set ~= nil and keep.set(obs, { entry = 16309 }) or false
      memory.did = { potion = wb.sell("potion"), major = wb.sell("major"), fire = wb.sell("fire"), herb = wb.destroy("herb"), epic = wb.auction_sell("npc", "epic"),
                     worn = wb.sell("worn"), gone = wb.sell("nowhere"), by_entry = wb.trade_put(118), kept_entry = wb.trade_put(13446),
                     parcel = wb.mail_send(1, "X", "s", "", 0, { "potion", "herb" }), mixed = wb.mail_send(1, "X", "s", "", 0, { "potion", "fire" }),
                     rich = wb.mail_send(1, "X", "s", "", 10001, { "potion" }) }
      return "life"
    end, on_input = function() end }
  end
  return files
end
local function start(data)
  harness()
  local files, inc = files_with(data), {}
  function include(name)
    if inc[name] == nil then
      if not files[name] then error("include: cannot read " .. name .. ".lua", 0) end
      inc[name] = files[name]() or true
    end
    return inc[name]
  end
  memory, raider_base = nil, nil
  assert(loadfile(BRAINS .. "/world/raider.lua"))()
  decide({ tick = 1, map = 0, in_combat = false, class = 8, level = 60, items = {
    { guid = "potion", entry = 118 }, { guid = "major", entry = 13446 }, { guid = "fire", entry = 16309 }, { guid = "herb", entry = 2447 },
    { guid = "epic", entry = 16922 }, { guid = "worn", entry = 4000, worn = true } } })
  return memory.life_side.did, memory.life_side
end
local function went(what) for _, o in ipairs(out) do if o == what then return true end end return false end

local did, life = start({ role = {}, fire_gear = { { 16309, 1 } }, cool_gear = { { 19871, 1 } }, fire_potion = 13457 })
expect(did.potion == true and went("sell potion") and did.herb == true and went("destroy herb"), "a brewed potion is sold and a herb thrown away", tostring(did.potion))
expect(did.major == nil and did.epic == nil and not went("sell major") and not went("auction epic"), "a raid potion and an epic stay", tostring(did.major))
expect(did.fire == nil and not went("sell fire"), "a piece of the second gear set stays, by the raid's own list", tostring(did.fire))
expect(did.worn == nil and did.gone == nil, "what is worn stays, and what is not in the bags is not touched", tostring(did.worn))
expect(did.by_entry == true and went("trade 118") and did.kept_entry == nil, "a trade by item entry: the brewed potion goes, the raid's does not", tostring(did.by_entry))
expect(did.parcel == true and went("mail potion+herb") and did.mixed == nil and did.rich == nil, "a parcel of free goods goes; one with a kept thing or over 1 gold does not", tostring(did.parcel))
expect(life.set_known == true, "life's own copy of the list knows the second gear set", tostring(life.set_known))

-- No gear set to read (a raid/data without the two tables): nothing leaves a bag.
did = start({ role = {} })
expect(did.potion == nil and did.herb == nil and did.by_entry == nil and did.parcel == nil and #out == 0, "with no gear set to read nothing leaves a bag", #out)
if bad > 0 then error(bad .. " wrong") end
