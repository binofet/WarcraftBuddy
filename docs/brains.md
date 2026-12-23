# Brains

[Back to the front page](../README.md)

A brain turns an [observation](observation-and-actions.md) into actions. There
are three kinds, chosen by the `brain` setting or live with
`wb ctl <name> brain use ...`:

| Setting | Where it runs | Answers |
| --- | --- | --- |
| `none` | | Only `wb ctl` moves the character |
| `lua:<file>` | Inside the character | In the same tick |
| `external:<socket>` | Another process, over datagrams | Whenever it is ready |

```mermaid
flowchart LR
  O[Observation] --> L["Lua decide(obs)"]
  O -->|datagram| I[inference service]
  O -->|datagram| X[external brain]
  I -->|Advice: spell, target, confidence| L
  L --> A[actions]
  X -->|actions| A
```

## A Lua policy

A policy is one Lua 5.1 file. `decide` is required, the other callbacks are not.

| Callback | Called |
| --- | --- |
| `decide(obs)` | Every tick |
| `on_message(peer, text)` | Another character sent a message |
| `on_input(text)` | Someone ran `wb ctl <name> brain input <text>` |
| `on_invite(name)` | A group invitation arrived; `wb.accept_invite()` joins |
| `on_roll(source, slot, item, mask)` | A loot roll began |

This is the core of [`hunter.lua`](../examples/brains/hunter.lua), with its kill
counter left out:

```lua
function decide(obs)
  if obs.dead or memory.resting then return end
  if loot_nearby(obs) then return end
  local target = choose(obs)
  if not target then return end

  if target.distance > 4 then
    if not obs.moving then wb.approach(target.guid, 2.5) end
    return
  end
  if math.abs(target.bearing) > 0.3 then wb.face_unit(target.guid) end
  if not obs.attacking or obs.attack_target ~= target.guid then wb.attack(target.guid) end

  local strike = obs.bar[1]
  local last = obs.presses[1]
  local waiting = last and (last.stage == "sent" or last.stage == "started")
  if strike and strike.known and obs.power >= (strike.cost or STRIKE_POWER) and not waiting then
    wb.cast(strike.spell, target.guid, obs.tick)
  end
end
```

A policy is called again and again and never waits. Each call looks at what is
true now and takes the next step.

- Actions return `true` and a receipt number, or `nil` and a reason. `wb.cast`
  returns the press id.
- Guids are strings of 16 hex digits.
- `obs.units` is ordered nearest first.

## Editing while it plays

```mermaid
stateDiagram-v2
  running --> running: decide(obs)
  running --> compiling: brain reload
  compiling --> running: compiles, new code, same globals
  compiling --> running: does not compile, old code stays
```

`wb ctl <name> brain reload` runs the edited file in the same Lua state, so
globals survive. That is why policies begin with `memory = memory or {}`.
For notes that must outlive the process, `wb.keep(table)` saves up to 256 KB and
`wb.kept()` reads it back.

`include("name")` loads a file beside the policy, or one or two folders up. The
status shows a hash of each file in use.

### Limits

A policy gets `base`, `math`, `string` and `table`. It cannot open files, run
programs or load bytecode. One call may run five million instructions and the
state may hold 64 MB. An error or an overrun costs that tick and is counted in
`lua_errors`.

## The class library

[`class.lua`](../examples/brains/class.lua) does what every class needs: ranges,
standing still to cast, line of sight, cooldowns, interrupts and healing. A file
in [`classes/`](../examples/brains/classes) says which button comes first. There
are nine; death knights have none.

Spells are named, not numbered, and the engine picks the highest rank known. Each
helper returns true when it used the tick, so a rotation is a priority list. From
[`classes/mage.lua`](../examples/brains/classes/mage.lua):

```lua
  return c.interrupt("Counterspell")
      or (c.hp < 0.2 and (c.cast("Ice Block") or (c.known("Ice Block") and c.cast("Cold Snap"))))
      or (c.obs.in_combat and c.buff("Ice Barrier"))
      or (melee and c.cast("Frost Nova"))
      or (frozen and c.dist < 10 and c.back_off(15))
      or (dying and c.cast("Fire Blast", e))
      or (c.dist <= 9 and c.cast("Cone of Cold"))
      -- several lines left out
      or c.cast(M.nuke, e)
```

The same library serves every activity:

```mermaid
flowchart TB
  CL["classes/*.lua: which button"] --> C["class.lua: how to press it"]
  C --> CO["combat.lua: whom to fight"]
  CO --> WS["warsong, arathi, alterac"]
  CO --> D["dungeon/party.lua"]
  C --> Q["world/quest.lua"]
```

| Files | What they play |
| --- | --- |
| `hunter.lua`, `party.lua` | Small complete examples |
| `warsong.lua`, `arathi.lua`, `alterac.lua` | Battlegrounds, both sides |
| `dungeon/party.lua` | Five characters clearing an instance; `instances.lua` holds the places |
| `world/quest.lua` and its neighbours | Questing, travel, repairs, trades, professions |
| `world/resident.lua` | A character that lives in the open world |

## Talking to each other

`wb.tell_party(text)` reaches the policy of every group member over the
[bus](architecture.md#the-bus), without going through the game server. The harness
gives the text no meaning. In [`party.lua`](../examples/brains/party.lua) the
fighter names its target:

```lua
  if guid ~= memory.told then
    wb.tell_party("target " .. (guid or "none"))
    memory.told = guid
  end
```

and the others follow it:

```lua
function on_message(peer, text)
  local guid = string.match(text, "^target (%x+)$")
  if guid then memory.assist = guid
  elseif text == "target none" then memory.assist = nil end
end
```

Often no message is needed. `combat.pick` scores enemies the same way for
everyone, so a side tends to settle on one target.

## Neural nets

A net is a separate service, so one process can batch many characters into one
forward pass. It can take part in two ways.

**Driving.** An `external:` brain gets each observation and sends actions back.
[`hunter.py`](../examples/brains/hunter.py) is a full example in about 100 lines.
If the service stops, the character stays connected and simply gets no orders.

**Advising.** `wb ctl <name> brain input advice <socket>` leaves Lua in charge and
asks the service which spell it would press. `wb.advice()` returns the newest
answer. [`class.lua`](../examples/brains/class.lua) uses it only while it is
fresh:

```lua
  local a = c.free and wb.advice and wb.advice()
  if type(a) ~= "table" or a.age_ticks >= FRESH_TICKS then return false end   -- FRESH_TICKS = 4
```

Advice that is old, unusable or missing leaves the tick to the class file.
Advised presses carry tag 1, so their outcomes can be compared with Lua's.

The current model has about 720,000 parameters and was trained to copy Lua. On
held-out matches it picks Lua's spell 76% of the time; the version that was
served live managed 63%. In two live runs on four mages its presses were refused
slightly less often than Lua's, and its damage was 24% lower in one and 2% higher
in the other. Neither damage difference is beyond chance.
[Stage 3](neural-stage3.md) is the plan for going further, and
[`tools/neural`](../tools/neural/README.md) has the code.

## The `wb.*` functions

All are registered in [`src/brain/lua_brain.cpp`](../src/brain/lua_brain.cpp),
where comments give the arguments. `wb.name` is the character's own name.

| Topic | Functions |
| --- | --- |
| Moving | `move_to` `approach` `stop` `face` `face_unit` `path` `avoid` `outdoors` `sight` `swimming` `mounted` `dismount` |
| Transports | `transports` `board` `alight` `riding` |
| Fighting | `cast` `cast_at` `attack` `stop_attack` `cancel` `cancel_aura` `watch` `unwatch` `set_pvp` |
| Reading a fight | `auras` `cooldown` `channeling` `combo_points` `friendly` `advice` `advised` |
| Spells and talents | `spell` `spellbook` `spell_count` `talents` `talent_points` `learn_talent` `button` `set_button` `uses` `skills` `recipe` `recipes` |
| Pets | `pet` `companion` `pet_attack` `pet_cast` `pet_autocast` `pet_spells` `pet_follow` `pet_stay` `pet_mode` |
| Items | `items` `item` `item_name` `use_item` `equip` `set_ammo` `destroy` `loot` `roll` `item_sources` |
| Objects | `object` `use_object` `lock` `object_spawns` |
| Vendors and trainers | `vendor` `vendor_items` `vendor_stock` `sellers` `sell` `buy` `repair` `trainer` `trainer_spells` `learn` `bind` `home` `services` |
| Trade | `trade` `trade_ask` `trade_agree` `trade_put` `trade_accept` `trade_cancel` `trade_last` |
| Quests | `quest` `quest_hello` `quest_accept` `quest_turn_in` `quest_drop` `quest_poi` `quest_givers` `quests_of` `dialog` |
| Creatures and places | `creature` `creature_name` `player_name` `spawns` `ground_levels` |
| Group and messages | `invite` `accept_invite` `decline_invite` `leave_party` `group` `is_ours` `tell` `tell_party` |
| Battlegrounds | `bg_join` `bg_enter` `bg_leave` `scores` `match_ended` `world_state` |
| Death and summons | `release` `reclaim` `spirit_healer` `spirit_queue` `resurrect_offer` `accept_resurrect` `decline_resurrect` `summon_offer` `accept_summon` `decline_summon` |
| Mail | `mail_check` `mail_waiting` `mail_list` `mail` `mail_send` `mail_take` `mail_return` `mail_delete` |
| Auction house | `auction_hello` `auction_search` `auctions` `auction_mine` `auction_bids` `auction_bid` `auction_sell` `auction_cancel` `auction_notices` |
| Memory and logging | `log` `keep` `kept` `kept_list` `keep_shared` `kept_shared` `played` `xp` |

## Testing a policy

`dev/brain-checks/run.sh` runs the policies offline against a scripted `wb`. A
check names a situation and asserts what the policy asks for. Many began as
something that went wrong in play, such as
[`drink.lua`](../dev/brain-checks/drink.lua): a character with full bags asked a
mage for water without end.
