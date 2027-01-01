# WarcraftBuddy

WarcraftBuddy runs AI companions on a World of Warcraft 3.3.5a (build 12340)
AzerothCore realm you operate or have permission to use. Each character runs
as a native Linux process called `wb`. You can follow a single character,
coordinate a party, or run opposing teams in a battleground.

The client maintains a world model and reports what happened after each
action. A Lua policy or an external inference service makes decisions.
A spectator can follow the same events without taking control.

## Start here

- [Build and run](#build-and-run) a character on your own realm.
- Explore [Lua policies](examples/brains), the [brain interface](src/brain/contract.h)
  and [recording for training](docs/recording.md).
- Read the [design](#design), install the [optional addon](#the-addon)
  or browse the [source layout](#layout).

You supply the realm, an account and any required game data. The repository
does not include a realm or a graphical game client. Use a separate test
account. The ignore rules exclude private key formats by default. Check
`git status --ignored` if an intentional public fixture is missing.
Keep credentials and recordings outside the checkout.

## Status

Verified against a live AzerothCore realm (20 Dec 2026):

- SRP6 authserver login, realm list, world authentication and header
  encryption, character list, character creation with readback, world entry,
  ping and time-sync keepalive, chat, clean logout, the peer bus and the
  control commands.
- The world model: in Northshire it tracked 90 objects and 216 movement
  updates in a minute with no decode errors.
- Movement and navigation: a character planned a 123-yard, 12-waypoint route
  over the realm's own navigation mesh and ran it. A second `wb` character
  watched it recede through the server (28, 54, 82 yards, then out of view),
  the server saved the new position across a relog, and the second character
  then walked to it and measured the expected 20.7 yards.

- Spells, auras and melee: a paladin cast Seal of Righteousness and saw the
  aura appear with its 30-minute timer; three rapid Holy Light presses from
  behind a wall came back as three separate line-of-sight rejections; from
  4 yards the cast started (2.5 s), launched, and both characters logged the
  heal. A warrior walked to a wolf, auto-attacked it to death, and on a second
  wolf landed Heroic Strike on the next swing. Presses made too early came
  back with the server's own reasons (not enough power, bad target).

- The brain interface: an out-of-process brain service was attached to a
  running character with one command. Over about two minutes it found, walked
  to and killed five wolves, pressed Heroic Strike 84 times and got a separate
  result for each, with a 3 to 8 ms observation-to-action round trip. Pausing
  the brain stopped the character within one tick; resuming carried on.

- The Lua brain: the same hunt as a 70-line Lua policy, running inside the
  character. Seven wolves in about 80 seconds; a typical tick cost 0.1 to
  0.2 ms and the Lua state held 71 KB. `brain input rest` stood it down,
  and an edited file was reloaded into the running character with its memory
  (the kill count) intact.

- The spectator stream: `wb watch` followed a hunting character for 30
  seconds from a separate process: a 103-entity snapshot, then 375 live
  records (220 of them movement) with no lost batches. A recording of the
  same 30 seconds was 65 KB and replayed with no gaps.

- Party play: a warrior and a paladin ran the same Lua policy. The warrior
  invited, the paladin's policy accepted, and the group survived both of
  them logging out and back in. The paladin healed the warrior and herself
  with Holy Light, hit the warrior's target after being told which it was
  over the peer bus, and kept up with him between fights.

- Names, spell data and loot: creatures and items show by name, spells by
  name and rank with cost, cast time and range read from the client's own
  data files (Holy Light's computed 17 mana matches what the server
  charged). A hunting policy looted nine corpses between fights and the
  items appeared in the bags.

- Items, vendors and quests: a character wore a looted belt, sold loot,
  bought bread and ate it, was refused a purchase it could not afford, and
  took and handed in quests. Left alone with `examples/brains/quester.lua`
  it finished a kill quest, handed in three quests and took five more from
  four different quest givers, with nothing in the policy naming a quest.

An in-world character is one thread with about 1.5 MB of private memory and
no measurable CPU time while standing or walking. Its resident size reads
higher (15 MB, or about 60 MB with spell data) because that figure counts
shared libraries, navigation tiles and the spell file, which are file-backed
pages every `wb` process shares.

- Death, trainers and chasing: a character that died released its spirit,
  ran back from the graveyard as a ghost and took its body back; it learned
  a spell from its class trainer and was refused one it could not afford;
  and `approach` caught a wandering creature by planning again as it moved.

- Objects: game objects show by name with the server's quest mark, and
  `open` works a crate the way the game client does, choosing the spell that
  opens its lock from the client's own lock table. Opening a crate without
  its quest launched and showed an empty crate; a crate with its quest has
  not been tried.

- Battlegrounds: a 10v10 Warsong Gulch, a 15v15 Arathi Basin and a 40v40
  Alterac Valley ran at the same time, every one of the 130 players a `wb`
  character on a Lua policy (`examples/brains/warsong.lua`, `arathi.lua`,
  `alterac.lua`). Queueing, invitations, entering, the scoreboard, world
  states, spirit guides, flag pickups and captures (through area triggers)
  and banner assaults all worked; Warsong Gulch and Arathi Basin matches
  played to a result and the characters queued again unprompted. The six
  processes (one thread each) together used about 116 ms of CPU per second,
  about 0.9 ms per character,
  and 0.7 MB of private memory per character. The Alterac Valley match had
  not finished when this was written. Its policy reads who holds each
  graveyard and tower from the world states and works down the valley one
  objective at a time, with a fifth of each side holding assaulted banners
  and a fifth defending; nobody goes for the general until the enemy's four
  towers have burned.
- **Focus fire, talents and spacing** live in the shared policy files.
  `combat.pick` scores the enemies in reach the same way for everyone (most
  teammates already on it, then most hurt, then nearest), so a side lands on
  one target without talking. `examples/brains/talents.lua` spends talent
  points down one tree per class, five a row, through `wb.talents()`,
  `wb.talent_points()` and `wb.learn_talent(id)` (`wb ctl <name> talents`,
  `talent <id>`); the server is silent about talents, so the ranks are the
  outcome. `combat.spot` gives each character its own place to wait, melee
  step to their own side of a standing target, and gear from the bags only
  goes into an empty slot.
- **Exact ground height.** Reported positions take their height from the
  server's own terrain grids (`maps/` beside the mmaps, `src/nav/terrain.h`)
  wherever the mesh agrees to within a yard; the mesh alone is up to 0.8
  yards off, which a game client shows as a hitch in the run.
- **Equip into a slot.** `wb.equip(item, slot)` and `wb ctl <name> equip <item> <slot>` put an
  item in a named worn slot (16 off hand, 11/12 rings, 13/14 trinkets); without a slot the server chooses.
- **For questing.** `wb.quest_poi(id)` gives the areas the server marks for a quest (per objective, and
  -1 for the hand-in), `wb.quest(id)` adds `needs`, `rewards`, `choices` and the quest's map point,
  `wb.creature(entry)` and `wb.object(entry)` give type, rank and the quest items that kind can yield.
  `wb ctl <name> poi <quest>` and `creature <entry>` show the same. `include("name")` also looks one
  folder up, so a policy in `world/` or `dungeon/` loads `class.lua` and `classes/`.
- **Spawn index.** `wb.spawns(entry[, max])` and `wb ctl <name> spawns <entry>` give where a kind of
  creature stands on the current map, nearest first. It is reference data built once by
  `tools/spawns.py` from AzerothCore's public `creature.sql` into `~/.local/share/wb/spawns.bin`
  (or `WB_SPAWNS`), mapped read-only and shared by every process; nil when not installed.
- **Quest givers and objects.** `wb.quest_givers(quest)` lists who starts and ends a quest,
  `wb.quests_of(entry[, "object"])` what a giver starts and ends, and `wb.object_spawns(entry)` where a
  kind of game object stands. Built by `tools/quests.py` and `tools/spawns.py --objects` from
  AzerothCore's public data; `wb ctl <name> givers <quest>` and `ospawns <entry>` show the same.
- **Service NPCs.** `wb.services(flags[, class[, max]])` gives the nearest vendors, repairers,
  innkeepers, trainers, flight masters and so on on the current map that are not our enemies, from
  `tools/services.py`'s index of the same public data.
- **Vendor stock.** `wb.vendor_stock(entry)` lists what a vendor sells for money and
  `wb.sellers(item[, max])` the nearest friendly vendors selling an item (`tools/vendors.py`).
- **Abandoning a quest.** `wb.quest_drop(id)` removes a quest from the log.
- **Item sources.** `wb.item_sources(item)` lists the creatures and objects that yield an item, likeliest
  first (`tools/loot.py`, from AzerothCore's public loot tables); `wb ctl <name> sources <item>` shows it.
- **Action bars.** `wb.button(slot)`, `wb.set_button(slot, id[, "item"])` and `wb.uses()` read and set the
  server-side action bars and say how often each spell has gone off. `examples/brains/bars.lua` (called by
  `class.lua` out of combat) keeps the most-used spells first on the main bar, for whoever watches the
  character in a game client; the policy itself never reads the bars. `wb ctl <name> bars` shows them.
- **Full bags.** `wb.destroy(item guid[, count])` throws an item away.
- **The bank.** `wb.bank(banker guid)` opens it; `wb.bank_items()` lists what lies there and how many
  places are free, from anywhere and apart from what is carried; `wb.deposit(item guid)` and
  `wb.withdraw(item guid)` move one stack. `wb ctl <name> bank`, `deposit` and `withdraw` do the same.
  Its third and fourth values are how many of the seven places for a bag are bought and what the next one
  costs in copper. `wb.buy_bank_slot()` buys it, and `wb.bank_bag(item guid[, slot 67-73])` hangs a bag
  there; `wb ctl <name> buy_bank_slot` and `bank_bag <item> [slot]` do the same.
- **Repairs.** `wb.repair(npc[, item guid])` mends everything or one item; `obs.items[i].durability` and
  `max_durability` say how worn each piece is.
- **For the class files.** `wb.cast(spell, item guid)` casts at an item held (weapon imbues, poisons);
  `wb.cancel_aura(spell)` drops one of our own auras; `wb.channeling([guid])` is the spell a unit is
  channelling and the seconds it has left (-1 when no end is known); `wb.aura_state([guid])` is the
  aura states the server reports for a unit (state n is bit n-1 of the mask) and `wb.lit_up(spell)`
  says whether the state a spell asks of its caster is lit now — Riposte lights when a parry
  or block lights the defense state; a spell that asks of its target reports through `wb.spell`
  and `wb.aura_state(guid)`; `wb.totems()` lists the totems that stand, each with its slot, the
  spell that placed it, the seconds left and, once the server has shown the totem's object, where
  it stands (x, y, z) — a totem destroyed or replaced leaves the list; `wb.group()` lists every other
  member of the party or raid and `wb.tell_party` reaches all of them; `wb.spell(id)` adds `dispel`
  (1 magic, 2 curse, 3 disease, 4 poison), `mechanic`, and the aura states a spell asks for
  (`caster_aura_state`, `target_aura_state`, and the `*Not` columns — states the spell forbids).
  `item_class` and `item_kinds` say what must be worn for it to do anything: 2 a weapon, 4 armor, -1
  nothing, and bit n for each subclass that will do (a talent for maces: 2 and 16).
- **Mounts.** `wb.mounted()` and `wb.dismount()`; `wb.spell(id).points` gives
  each effect's amount. The class engine rides the fastest mount a character
  knows on runs over 70 yards with no enemy near, and gets off to fight.
- **Routes a brain can see and steer.** `wb.path(x, y, z)` returns the planned
  waypoints and length without moving anyone (`nil, "planning"` while the
  planner works); `wb.path_from(fx, fy, fz, x, y, z)` does the same from a
  point of your choice. `wb.avoid({{x, y, radius}, ...})` makes every later route go
  round those circles where a way round exists. `wb.xp()` gives experience and
  what the next level takes. Each press records our facing, the direction to
  its target and the distance, when pressed and again when refused
  (`wb ctl <name> presses`).
- **Pets.** `wb.pet()` and `wb.companion()` give the guid of our pet or demon
  and of our vanity pet; `wb.pet_attack(guid)`, `wb.pet_follow()`,
  `wb.pet_stay()` and `wb.pet_mode("passive" | "defensive" | "aggressive")`
  press the pet bar. `wb.creature(entry).tameable` and `wb.spell(id).companion`
  say what can be tamed and what brings out a vanity pet. The class engine
  keeps a warlock's demon and a hunter's beast out (calling, reviving, or
  taming the nearest beast when a hunter has none) and sends it at the
  master's target; everyone brings out a favourite companion when idle.
- **Agents in chat.** `wb ctl <name> chat [since]` is what others said in a
  character's earshot (say, party, raid, yell, whisper, battleground).
  `tools/wb_agent.py agents.json` serves any number of characters from any
  OpenAI-compatible endpoint: when one is whispered to or named, the model can
  look at the game, answer in chat, keep notes that survive restarts, message
  its policy, and edit its own copy of the policy (`_agent/<name>.lua` beside
  it), undone automatically when the edit does not load. Only people listed as
  owners can make it change policy or notes.
- **Owner in view.** List the owner's own characters (played from a real game
  client) as `guid name` lines in `~/.config/wb/owners` (or `$WB_OWNERS`). A
  character that can see one adds `owner`, `owner_guid`, `owner_yards`,
  `owner_position`, `owner_health` and `owner_in_combat` to its discovery line,
  so a director can give those cameras more time.
- **Spectator discovery.** `wb discover` prints one JSON line per running
  character (`wb ctl <name> discover` for one, as key=value): a `scene` id
  shared by everyone in the same battleground instance or group, guid, group
  members, the socket to subscribe to for its spectator stream, a `session`
  that changes when the character reconnects, and counters that only grow
  (combat events, damage and healing done, taken and seen, deaths, objective
  events) with how long ago each last happened. A director polls it, takes
  differences, and subscribes only to the cameras it picks. It needs no brain.
- **Position reports every 100 ms.** A moving character reports its position
  ten times a second (`heartbeat_ms` in the config, `wb ctl <name> heartbeat
  <ms>` live). At 500 ms a real game client watching it showed a hitch on
  every report; at 100 ms the run looks smooth.
- **The class library.** `examples/brains/class.lua` is the engine and
  `examples/brains/classes/<class>.lua` holds one rotation per class (nine so
  far, no death knight). A class file names spells, never ids: the engine
  finds the highest rank known, so one file serves every level and an
  unlearned spell is skipped. It reads top to bottom as a priority list:
  `return c.interrupt("Kick") or (c.hp < 0.5 and c.cast("Evasion")) or c.cast("Sinister Strike", c.enemy)`.
  The engine handles the global cooldown, cooldowns, refusals (a passing one
  waits two seconds, any other doubles its wait), standing still to cast,
  closing in when there is no line of sight and giving up on a unit it cannot
  reach, interrupts, heals for teammates, and where melee and ranged stand.
  `combat.lua` calls it for every class that has a file. Outside the
  observation it uses `wb.spellbook()`, `wb.spell_count()`, `wb.cooldown(id)`,
  `wb.auras(guid)`, `wb.combo_points(guid)` and `wb.set_ammo(item)`.
- **Talent abilities on the bar.** `talents.arm` reads each learned talent's
  spell from the client data (`wb.spell(id)` now gives `passive`, `effects`,
  `auras` and `targets`), decides what it is for (attack, dot, a cooldown to
  press on ourselves, damage around us) and puts it on the bar with
  `wb.watch(spell)`. `combat.fight` presses those before the trained kit and
  counts their cooldowns from the launch. Shapeshifts, summons, crowd
  control and spells for a friend are left off.
- **Route lanes.** Each character's routes keep its own distance (0.4 to 2.5
  yards) from the corners they turn around, where the mesh has the room, so
  a crowd does not run one line, and long straight legs get a waypoint off to
  the character's own side. A cast at a unit also selects it, as the
  game client does, which is how teammates see whom a caster is on.
- The three battleground policies share `examples/brains/combat.lua`, which
  plays whatever is on the character's bar: it keeps buffs up, applies each
  damage-over-time spell once per target, heals itself under half health,
  waits out the global cooldown, leaves a refused spell alone for a few
  seconds, and puts on any green-or-better gear found in the bags. With
  trained spells and level-appropriate gear on all 130 characters the three
  battles together cost about 147 ms of CPU per second.

A brain tick is the main running cost. In a tight loop a Lua tick takes about
0.06 ms, but a character sleeps between ticks and wakes to cold caches, and
then the same tick takes about 2.5 ms (`WB_BENCH=1 build/wb_selftest`). At
the default four ticks a second on this machine under heavy load that
measured about 28 ms of CPU a second per character, against 8 ms with no
brain. Shrinking what a tick touches is the next efficiency work.

Covered only by offline self-tests so far: speed-change, root and knockback
acknowledgements, the Warden exchange beyond what the realm asked during those
sessions, teleport acknowledgements, name queries and reconnect after a
server-side drop. The addon is untested in a client.

Not built yet: swimming, jumping and falling, transports, following a moving
target, ground-targeted and channelled spells beyond the wire encoding, item
use, vendors, quests, chat in the spectator stream, and a renderer to consume
it.

## Build and run

On Linux, install a C++20 compiler, CMake, Ninja, OpenSSL development
headers and zlib development headers. Detour and Lua are vendored in
`third_party`. On Ubuntu you can use the following commands.

```sh
sudo apt install build-essential cmake ninja-build libssl-dev zlib1g-dev
cmake -S . -B build -G Ninja
cmake --build build
ctest --test-dir build --output-on-failure --no-tests=error
```

Copy the [example configuration](examples/character.conf) once. Choose a
new filename if you already have a configuration. Set the realm host,
account, password and character name in the private copy.

```sh
mkdir -p "$HOME/.config/warcraftbuddy"
cfg="$HOME/.config/warcraftbuddy/thrall.conf"
(umask 077 && set -C && cat examples/character.conf > "$cfg")
${EDITOR:-vi} "$cfg"
build/wb chars "$cfg"
```

Create a character only if needed. Run the character in one terminal
and use the control commands in another. Run both from the repository
root. Substitute your own character name for Thrall.

```sh
build/wb create "$cfg" Thrall orc shaman male
build/wb run "$cfg"                 # play one
build/wb ps                              # every running character
build/wb ctl thrall status
build/wb ctl thrall status | grep disk_  # what still waits to be written, and the slowest write so far
build/wb ctl thrall world                # what the character knows about
build/wb ctl thrall near 30              # units within 30 yards, nearest first
build/wb ctl thrall path -8854 -193 82   # plan a route without moving
build/wb ctl thrall goto -8854 -193 82   # run it; `stop` halts
build/wb ctl thrall approach <guid> 3    # walk to 3 yards from a unit
build/wb ctl thrall attack <guid>        # auto-attack; `stopattack` ends it
build/wb ctl thrall cast 635 <guid>      # press a spell (id) on a unit, or `self`
build/wb ctl thrall presses              # each press and what the server said
build/wb ctl thrall auras [guid]         # auras on self or a unit
build/wb ctl thrall combat               # recent damage and healing in view
build/wb ctl thrall obs                  # what the brain is shown this tick
build/wb ctl thrall brain                # which brain, its counters, route-planning cost
build/wb ctl thrall brain use external:/run/user/1000/wb/brains/hunter.sock
build/wb ctl thrall brain use lua:/path/to/hunter.lua
build/wb ctl thrall brain reload         # re-run the edited Lua file; globals survive
build/wb ctl thrall brain input rest     # structured input to the policy's on_input
build/wb ctl thrall brain input advice /path/service.sock   # ask an inference service what to press; `advice off` ends it
build/wb ctl thrall spell 635            # what the client data says about a spell
build/wb ctl thrall loot <guid>          # open a corpse, take everything, close it
build/wb ctl thrall loots                # each loot attempt and what came of it
build/wb ctl thrall inventory            # money and items, with what each is worth and does
build/wb ctl thrall use 4540             # use an item (by item id held, or by guid)
build/wb ctl thrall equip <item>
build/wb ctl thrall vendor <guid>        # ask a vendor for its list; `vendor` alone shows it
build/wb ctl thrall sell <item> [count]  # to the vendor last listed
build/wb ctl thrall buy 4540 2
build/wb ctl thrall repair <guid>
build/wb ctl thrall bank <guid>          # ask a banker to open the bank; `bank` alone shows what lies there
build/wb ctl thrall deposit <item>       # one stack we hold into the bank; `withdraw <item>` takes one out
build/wb ctl thrall quests               # the quest log with progress
build/wb ctl thrall quest hello <guid>   # then `dialog` shows what the giver said
build/wb ctl thrall quest accept <guid> <quest id>
build/wb ctl thrall quest turnin <guid> <quest id> [reward]
build/wb ctl thrall objects [yards]      # game objects nearby, by name, with the server's quest mark
build/wb ctl thrall open <guid>          # open or click one; what it holds is taken
build/wb ctl thrall use <item> <guid>    # an item used on a unit or an object
build/wb ctl thrall bg join 2            # queue: 1 Alterac Valley, 2 Warsong Gulch, 3 Arathi Basin, 32 random
build/wb ctl thrall bg                   # queue slots: queued, invited, in progress
build/wb ctl thrall bg enter             # take the invitation
build/wb ctl thrall bg leave             # decline, drop the queue, or leave the battle
build/wb ctl thrall bg score             # the scoreboard
build/wb ctl thrall bg states            # what the map publishes: scores, who holds what
build/wb ctl thrall trainer <guid>       # ask a trainer for its list; `trainer` alone shows it
build/wb ctl thrall learn 6673
build/wb ctl thrall release              # dead: leave the body for the graveyard
build/wb ctl thrall corpse               # where the body lies and how long until it can be taken back
build/wb ctl thrall reclaim              # take the body back when near it
build/wb ctl thrall spirit <guid>        # or have a spirit healer do it
build/wb ctl thrall errands              # each of the above and what came of it
build/wb ctl thrall invite Jaina         # group up; jaina: `accept`, `decline`, `leave`
build/wb ctl thrall group                # who is in the group and how they are
build/wb watch thrall 30                 # print thrall's spectator stream for 30 s
build/wb ctl thrall spectate record /path/run.wbspec   # record it; `spectate stop` ends
build/wb dump /path/run.wbspec           # print a recording
build/wb ctl thrall record /path/run.wbrec 30 256   # observations, actions and outcomes for training (docs/recording.md)
build/wb ctl thrall brain off            # human pause: halts and ignores the brain; `on` resumes
build/wb ctl thrall say hello
build/wb ctl thrall quit                 # clean logout
```

Navigation needs the realm's `mmaps` directory (the files AzerothCore itself
uses): set `nav_dir` in the config or `WB_NAV_DIR`. Without it `goto` walks a
straight line. `WB_NAV_DIR=... build/wb_selftest` also checks the meshes.

Spell names, costs, cast times and ranges come from the client's DBC files:
set `dbc_dir` or `WB_DBC_DIR`; the default is the `dbc` directory beside
`nav_dir`. Without them spells are numbers and the brain is told no costs.

`wb run a.conf b.conf ...` hosts several characters on one loop in one
process. Companions you care about get a process each; a background
population can be packed many to a process.

## Design

```
            +--------------------------- wb process ---------------------------+
 authserver |  AuthClient ─┐                                                    |
 worldserver|  WorldSocket ┼─ Character ── world model ── Brain (Lua | NN | …)  |
            |  Warden ─────┘       │                                            |
            +----------------------┼--------------------------------------------+
                                   │ Unix datagrams, <runtime>/<name>.sock
                     other wb processes · wb ctl · tools · the WoW addon (in game)
```

- **One loop.** `src/base/loop` is an epoll reactor with timers. Sockets, the
  bus and (later) the brain tick all run on it. No locks anywhere.
- **Decode once.** Packets are parsed in-process into the character's own
  state. Nothing is re-serialised and forwarded to another process.
- **One world model, three readers.** `src/game/world` keeps every object the
  server has described in a flat store with its raw update fields, position
  and server-driven path. The brain's observations, the action layer and a
  spectator stream all read that store; `WorldListener` reports each create,
  field change, move and removal in order, so a renderer can replay a fight
  without a game client per participant.
- **Peer bus.** Each character binds one Unix datagram socket. Discovery is a
  directory listing; a message is one `sendto`. There is no broker and no
  heartbeat, because all-to-all presence grows with the square of the
  population. Messages are a 20-byte header plus body (`src/bus/bus.h`).
- **Shared read-only data.** Navigation tiles are mapped copy-on-write from
  the server's own files and loaded on demand. Detour rewrites only the link
  tables, so the geometry stays in the page cache, shared by every `wb`
  process. Spell and map tables will follow the same pattern.
- **A press is a command.** `src/game/caster` sends every spell press exactly
  as asked and never refuses, delays or merges one for cooldown, range,
  resources, movement or a cast already in flight. Each press keeps its own
  identity and an outcome built only from what the server said: sent,
  started, launched, failed with the server's reason, or unknown when no
  answer came. A launch is not proof of effect; effects are read from the
  combat log and auras. Cooldowns are recorded as observations for the brain.
- **The body is event-driven too.** `src/game/mover` walks a path at the
  current speed and wakes only when there is something to tell the server: a
  heartbeat every 500 ms, a turn at a waypoint, the stop on arrival. It
  answers forced speed changes, roots and knockbacks.
- **The harness presses buttons, the brain decides.** The harness transmits
  every press the brain makes and reports what the server did. It does not
  veto presses for cooldown, range, mana or anything else.
- **Brains are pluggable.** `src/brain/contract.h` is the whole contract: a
  fixed 8400-byte `Observation` (self, 12 watched spells, the last 4 presses,
  the last loot attempt, the last 4 errands, 12 quests with their objectives,
  64 items, 16 objects, 16 auras, 4 party members, the 24 nearest units) and a 48-byte
  `Action` (move, approach, stop, face, cast, cancel, attack, loot, use, equip,
  vendor list, sell, buy, repair, quest hello, accept and turn-in, trainer
  list, learn, release, reclaim, spirit healer, and the group actions). Both are packed, little-endian and free
  of pointers, so the same bytes are a C++ struct, a datagram, a training-log
  row and a tensor. Observations state what the server said (raw flags,
  faction and entry ids) and leave judgement to the brain.
- **Lua runs in-process.** A policy is one Lua 5.1 file defining
  `decide(obs)`, where `obs` mirrors the observation field for field, and it
  acts through `wb.cast`, `wb.attack`, `wb.approach`, `wb.move_to` and the
  rest, each returning what happened. The sandbox has base, math, string and
  table and nothing that touches files or bytecode; `include("name")` loads
  a sibling file, with the text it had at the last load or reload: all files
  are read then, so a character runs one revision until it is reloaded.
  `wb ctl <name> brain` shows which (`files_sha1`) and how many files have
  changed on disk since (`files_changed_on_disk`). A tick is bounded in instructions and the state in memory,
  and an error costs that tick only. Reloading re-runs the file in the same
  state, and a file that does not compile leaves the running policy alone.
  Lua 5.1.5 is vendored unmodified; LuaJIT has the same API and can replace
  it for speed. `examples/brains/hunter.lua` is a complete policy.
- **Facts come from where the game keeps them.** Spell facts are read in
  place from the client's `Spell.dbc`, mapped read-only and binary-searched,
  so every process shares one copy and none builds an index. Creature and
  item names are asked of the server once per process and cached. The
  observation's watched spells carry cost (for this character), cast time
  and range, so a brain can know the price before pressing.
- **Loot is an attempt with an outcome.** `loot` opens a corpse, takes the
  money and every free item, and closes it. Each attempt records what the
  server offered, what actually left the window, what the bags refused, and
  the server's error if it said no; silence becomes unknown.
- **Errands have outcomes too.** Wearing an item, a vendor's list, a sale, a
  purchase, a repair and each step of the quest dialogue is an errand with
  its own identity. It is done when the server says so or when the
  character's own fields show it (the item is worn, the stack is gone, the
  quest is in the log), failed with the server's code when refused, and
  unknown after silence. Inventory and the quest log are not stored
  anywhere: they are read from the character's update fields when asked.
- **Quest givers are marked by the server.** The character asks which
  creatures in view have quest business with it, when the view or its quest
  log changes, so a brain sees `offer`, `reward` or `unfinished` on a unit
  and needs no quest database.
- **Parties are observed, coordination is the brains' own.** The observation
  carries the group: leader, up to four other members with health, power,
  position and name, and a pending invitation. A member the character can
  see always has a unit slot, however far away. Members out of sight are
  filled from the server's party stats. Brains coordinate by talking:
  `wb.tell_party("target <guid>")` reaches each member's `on_message` over
  the peer bus, off the game server. The harness has no idea what a tank or
  a healer is; `examples/brains/party.lua` is where that lives.
- **Neural nets are a service, not a library.** The `external:` brain sends
  each observation as one datagram to an inference process and applies the
  actions it sends back whenever they arrive. One service can serve every
  character on the machine and batch them into one forward pass. A character
  never waits on it: with the service slow or gone it keeps its connection,
  its body and its counters. Only the configured service may drive a body.
  `examples/brains/hunter.py` is a complete service in about 100 lines.
- **A net can advise a Lua policy** instead of replacing it. With `brain input
  advice <socket>` the character sends that service what an external brain
  would get and keeps the newest `Advice` it answers (spell, target, the tick
  it was computed for, a confidence). `wb.advice()` reads it as `{ spell,
  target, age_ticks, confidence }` or nil. `class.fight` presses advice under
  four ticks old through `c.cast` and leaves every other tick to the class
  rotation. `wb ctl <name> brain` counts advised presses and their refusals,
  ticks where advice could not be used, and the rotation's own presses and
  refusals; an advised press carries tag 1 in `presses` and in recordings.
- **Spectators watch without touching.** `src/spectator` turns everything a
  character's world model learns into timestamped records: a snapshot of
  every entity in view, then each creation, movement and path, raw field
  change, aura set, cast start and end, combat line and removal. A consumer
  subscribes with a socket path, or the character records to a file. The
  stream is lossless with respect to the world model: the reference consumer
  (`SpectatorMirror`) rebuilds identical entities, and the self-tests hold
  the two equal for both the live stream and a replayed recording. Batches
  are numbered, so a consumer that falls behind sees the gap and asks for a
  fresh snapshot; the character never waits for it. With nobody watching,
  nothing is encoded. The format is documented at the top of
  `src/spectator/spectator.h`.
- **Route planning runs off the loop**, on one worker thread per process
  (`Router` in `src/nav/nav.h`). A route over tiles already mapped takes
  about 0.15 ms and is answered inside the call, exactly as before. Anything
  slower (the first query in an area maps tiles and has measured 30 to 116
  ms) comes back later on the loop, and nothing else in the process waits
  for it. Until it arrives `goto` and `approach` answer `planning: ...`
  instead of `moving: ...`, and the character counts as moving. `path`
  (a dry run) still plans in the call. Ground heights never map a tile and
  never wait for the mesh.

## The addon

`addon/WarcraftBuddy` is a 3.3.5a client addon for the human player. It talks
to companions over the hidden addon channel (prefix `WB`), so nothing shows in
chat. Copy the folder into `Interface/AddOns`. `/wb ping` finds the companions
in your group; `/wb list` shows them.

## Layout

| Path | What |
| --- | --- |
| `src/base` | Byte reader/writer, logging, the event loop |
| `src/crypto` | SHA-1, HMAC, RC4, SRP6 |
| `src/net` | TCP stream, authserver client, world framing, Warden, opcodes |
| `src/bus` | The peer bus and `wb ctl` client |
| `src/game` | Config, the character state machine, the world model, the mover, the spell-press ledger |
| `src/brain` | The observation and action contract, the brain seam, the Lua and external brains |
| `src/spectator` | The spectator stream, its recorder and the reference consumer |
| `src/data` | Spell facts from the client's DBC files |
| `src/nav` | Detour navigation over AzerothCore mmaps |
| `third_party` | Vendored Detour and Lua 5.1.5 |
| `addon/WarcraftBuddy` | The in-game addon |

## Next

1. Cheaper brain ticks: a smaller working set per tick, tables built only
   when a policy reads them, ticks driven by events instead of a clock.
   Then a merged view of where quest creatures and objects are.
2. Swimming, falling, transports.
3. A renderer for the spectator stream; chat and emotes in the stream; one
   merged stream from many characters' overlapping views.
4. Larger groups: raids, a battleground played end to end, resurrection, loot rules.
